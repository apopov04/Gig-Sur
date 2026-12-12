import SwiftUI
import AppKit
import GigSurCore

@MainActor
@Observable
final class AppModel {
    let store: JobStore
    var config: Config
    /// Reusable cover-letter parts (coverletters.json).
    var cover = CoverTemplates.load()
    func saveCover() { cover.save() }
    var jobs: [Job] = []
    var applications: [Application] = []
    var qas: [QA] = []
    var contactsByCompany: [String: [Contact]] = [:]
    var companies: [String: CompanyInfo] = [:]
    var usage: [String: LimitUsage] = [:]
    var lastFetch: Date?
    var lastSummary = ""
    var fetching = false
    var fetchProgress = 0.0
    var fetchStatus = ""
    var toast: String?
    var enriching = Set<String>()
    var rescoring = false
    /// Bumped on every reload so views can cache derived lists.
    var revision = 0

    @ObservationIgnored private var dataVersion: Int64 = 0
    @ObservationIgnored private var timer: Timer?

    init() {
        Paths.installBundledResources()
        do { store = try JobStore() } catch { fatalError("Cannot open Gig Sur database: \(error)") }
        config = Config.load()
        reload()
        timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.reloadIfChangedElsewhere(); self?.importFromDownloads() }
        }
        // Fetch on launch if the last run is older than 6 hours.
        if lastFetch.map({ Date().timeIntervalSince($0) > 6 * 3600 }) ?? true {
            Task { await refresh() }
        }
    }

    // MARK: importing applications (e.g. a file ChatGPT made from your email)

    /// Any `gigsur-applications*.json` that lands in Downloads is imported, then moved to Gig Sur/Imported.
    func importFromDownloads() {
        let fm = FileManager.default
        guard let dl = fm.urls(for: .downloadsDirectory, in: .userDomainMask).first,
              let names = try? fm.contentsOfDirectory(atPath: dl.path) else { return }
        for n in names where n.lowercased().hasPrefix("gigsur-applications") && n.lowercased().hasSuffix(".json") {
            importApplications(from: dl.appendingPathComponent(n))
        }
    }

    func importApplications(from url: URL) {
        let fm = FileManager.default
        guard let data = fm.contents(atPath: url.path) else { return }
        let done = Paths.home.appendingPathComponent("Imported")
        try? fm.createDirectory(at: done, withIntermediateDirectories: true)
        let stamp = ISO.day(Date()) + "-" + String(Int(Date().timeIntervalSince1970) % 100000)
        let dest = done.appendingPathComponent(url.deletingPathExtension().lastPathComponent + "-" + stamp + ".json")
        guard let arr = AppImport.parse(data) else {
            try? fm.moveItem(at: url, to: dest.deletingPathExtension().appendingPathExtension("unreadable.json"))
            flash("Couldn't read \(url.lastPathComponent)")
            return
        }
        let r = AppImport.run(arr, store: store, by: "chatgpt", dryRun: false)
        try? (r.lines.joined(separator: "\n") + "\n" + r.summary(dryRun: false)).write(to: dest.appendingPathExtension("log"), atomically: true, encoding: .utf8)
        try? fm.moveItem(at: url, to: dest)
        reload()
        flash("Imported applications: \(r.added) new, \(r.updated) updated")
    }

    // MARK: loading
    func reload() {
        revision += 1
        jobs = store.jobs(states: ["new", "saved"])
        applications = store.applications()
        qas = store.qas().sorted { $0.id > $1.id }
        contactsByCompany = Dictionary(grouping: store.contacts(), by: \.companyKey)
        companies = Dictionary(uniqueKeysWithValues: store.allCompanies().map { ($0.key, $0) })
        usage = store.limitUsage(defaultWindow: config.limitWindowDays)
        lastFetch = ISO.parse(store.meta("last_fetch_at"))
        lastSummary = store.meta("last_fetch_summary") ?? ""
        dataVersion = store.db.dataVersion()
    }

    private func reloadIfChangedElsewhere() {
        let v = store.db.dataVersion()
        if v != dataVersion { reload() }
    }

    func flash(_ s: String) {
        toast = s
        Task { try? await Task.sleep(nanoseconds: 2_500_000_000); if toast == s { toast = nil } }
    }

    // MARK: fetching
    func refresh() async {
        guard !fetching else { return }
        fetching = true; fetchProgress = 0; fetchStatus = "Starting…"
        let store = self.store
        let config = self.config
        let report = await Fetcher.run(store: store, config: config) { done, total, name in
            Task { @MainActor [weak self] in
                self?.fetchProgress = Double(done) / Double(max(total, 1))
                self?.fetchStatus = "\(done)/\(total) · \(name)"
            }
        }
        fetching = false
        reload()
        flash(report.summary)
    }

    // MARK: prospects
    var freshCount24h: Int {
        let cutoff = Date().addingTimeInterval(-86400)
        return jobs.filter { $0.state == "new" && $0.freshDate >= cutoff }.count
    }

    func usage(for companyKey: String) -> LimitUsage? { usage[companyKey] }

    func atLimit(_ js: [Job]) -> [Job] { js.filter { usage[$0.companyKey]?.atLimit ?? false } }

    /// Opens each posting in the browser and records it as applied.
    func apply(_ js: [Job], open: Bool = true) {
        for j in js {
            if open {
                // Job-board links: go to the company's own careers search instead.
                if j.isAggregator { NSWorkspace.shared.open(ContactFinder.companySiteSearch(company: j.company, title: j.title)) }
                else if let u = URL(string: j.url) { NSWorkspace.shared.open(u) }
            }
            _ = try? store.apply(jobId: j.id)
        }
        reload()
        flash(js.count == 1 ? "Applied: \(js[0].company)" : "Marked \(js.count) as applied")
    }

    func skip(_ js: [Job]) {
        for j in js { store.setJobState(j.id, "skipped") }
        reload()
    }

    func toggleSaved(_ j: Job) {
        store.setJobState(j.id, j.state == "saved" ? "new" : "saved")
        reload()
    }

    func open(_ s: String) { if let u = URL(string: s) { NSWorkspace.shared.open(u) } }
    func open(_ u: URL) { NSWorkspace.shared.open(u) }

    func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
        flash("Copied")
    }

    func setLimit(companyKey: String, company: String, max: Int?, days: Int?) {
        store.setLimit(company: company, max: max, windowDays: days)
        reload()
    }

    // MARK: applications
    func setStatus(_ a: Application, _ s: AppStatus) {
        guard a.status != s.rawValue else { return }
        try? store.setStatus(appId: a.id, status: s, note: "", by: "me")
        reload()
    }

    func saveNotes(_ id: Int64, _ notes: String) {
        store.setNotes(appId: id, notes: notes)
        if let i = applications.firstIndex(where: { $0.id == id }) { applications[i].notes = notes }
    }

    func deleteApplication(_ a: Application) {
        store.deleteApplication(a.id)
        reload()
    }

    func addApplication(company: String, title: String, url: String, date: Date, status: AppStatus) {
        _ = try? store.addApplication(company: company, title: title, url: url, appliedAt: date, status: status, by: "me")
        reload()
    }

    // MARK: Q&A
    func newQA() -> Int64? {
        let id = try? store.addQA(question: "", answer: "")
        reload()
        return id
    }

    func updateQA(_ q: QA) {
        store.updateQA(q)
        if let i = qas.firstIndex(where: { $0.id == q.id }) { qas[i] = q }
    }

    func deleteQA(_ id: Int64) {
        store.deleteQA(id)
        reload()
    }

    // MARK: contacts
    func contacts(_ companyKey: String) -> [Contact] { contactsByCompany[companyKey] ?? [] }

    func domain(_ companyKey: String) -> String { companies[companyKey]?.domain ?? "" }

    func setDomain(company: String, _ d: String) {
        store.setDomain(company: company, domain: d.trimmingCharacters(in: .whitespaces))
        companies = Dictionary(uniqueKeysWithValues: store.allCompanies().map { ($0.key, $0) })
    }

    func addContact(company: String, name: String, role: String, email: String, linkedin: String, source: String,
                    jobId: String = "", relation: String = "") {
        _ = try? store.addContact(company: company, name: name, role: role, email: email, linkedin: linkedin, source: source,
                                  jobId: jobId, relation: relation.isEmpty ? ContactFinder.relation(forRole: role) : relation,
                                  confidence: source == "manual" ? "high" : "")
        reload()
    }

    func deleteContact(_ c: Contact) {
        store.deleteContact(c.id)
        reload()
    }

    func findWithHunter(company: String, companyKey: String, title: String) async {
        guard !config.hunterApiKey.isEmpty else { return }
        do {
            let found = try await ContactFinder.hunterDomainSearch(company: company, domain: domain(companyKey),
                                                                   title: title, apiKey: config.hunterApiKey)
            for f in found {
                _ = try? store.addContact(company: company, name: f.name, role: f.role, email: f.email, linkedin: f.linkedin,
                                          source: "hunter", notes: f.confidence.map { "confidence \($0)%" } ?? "")
            }
            reload()
            flash(found.isEmpty ? "Hunter found nobody for \(company)" : "Hunter found \(found.count) contact(s)")
        } catch {
            flash("Hunter error: \(error)")
        }
    }

    func emailURL(contact: Contact, company: String, title: String, url: String) -> URL? {
        let first = contact.name.split(separator: " ").first.map(String.init) ?? ""
        let subj = ContactFinder.fill(config.emailSubject, first: first, name: contact.name, company: company, title: title, url: url)
        let body = ContactFinder.fill(config.emailBody, first: first, name: contact.name, company: company, title: title, url: url)
        return ContactFinder.mailto(to: contact.email, subject: subj, body: body)
    }

    /// Fetch and analyze one job's description right now (when you click it).
    func enrich(_ j: Job) async {
        guard !enriching.contains(j.id) else { return }
        enriching.insert(j.id)
        let ext = j.id.split(separator: "#", maxSplits: 1).last.map(String.init) ?? ""
        let sourceKey = String(j.id.split(separator: "#", maxSplits: 1).first ?? "")
        let r = try? await Details.fetch(url: j.url, sourceKey: sourceKey, externalId: ext)
        store.setDetails(jobId: j.id, description: r?.text ?? "", location: r?.location, config: config)
        enriching.remove(j.id)
        reload()
    }

    // MARK: settings
    /// Save settings; with `rescore`, re-apply filters and re-rate every job.
    func saveConfig(_ c: Config, rescore: Bool = false) {
        config = c
        c.save()
        guard rescore else { reload(); return }
        rescoring = true
        let store = self.store
        Task {
            let r = await Task.detached { store.rescoreAll(config: c) }.value
            rescoring = false
            reload()
            flash("Updated: \(r.hidden) hidden, \(r.restored) brought back · fit re-rated")
        }
    }
}

func ago(_ d: Date) -> String {
    let s = Date().timeIntervalSince(d)
    if s < 3600 { return "\(max(1, Int(s / 60)))m" }
    if s < 86400 { return "\(Int(s / 3600))h" }
    if s < 86400 * 60 { return "\(Int(s / 86400))d" }
    return "\(Int(s / 86400 / 30))mo"
}

func shortDate(_ d: Date) -> String { d.formatted(.dateTime.month(.abbreviated).day()) }
