import Foundation
import GigSurCore

// gigsur — command-line access to the Gig Sur database. Built for you AND for AI agents (Claude, ChatGPT).

let usage = """
gigsur — job pipeline + application tracker (same data as Gig Sur.app)

FETCH
  gigsur fetch [--notify]                      Pull fresh jobs from every source now
JOBS (prospects)
  gigsur jobs [--days N] [--search TEXT] [--region spain|netherlands|bayarea|newyork] [--min-fit okay|good|excellent] [--json]
  gigsur job <job-id> [--json]                Requirements, fit and full description
  gigsur enrich [--limit N]                    Read descriptions for jobs that don't have one yet
  gigsur cv-add <slot> <file.pdf>              Store a CV (slots: fulltime-es fulltime-nl fulltime-us intern-es intern-nl intern-us)
  gigsur rescore                               Re-apply filters and re-rate all jobs (after editing config.json)
  gigsur job-skip <job-id>
  gigsur job-apply <job-id> [--by NAME]       Mark a prospect as applied (creates an application)
APPLICATIONS
  gigsur apps [--status S] [--company TEXT] [--search TEXT] [--open] [--json]
  gigsur app <id> [--json]                     One application with its history and contacts
  gigsur app-set <id> <status> [--note TEXT] [--by NAME] [--date YYYY-MM-DD]
        status: applied | assessment | interviewing | offer | rejected | ghosted | withdrawn
  gigsur app-add --company C --title T [--url U] [--location L] [--date YYYY-MM-DD]
                  [--status S] [--note TEXT] [--by NAME]
  gigsur app-note <id> <text> [--by NAME]
  gigsur apps-import <file.json> [--by NAME] [--dry-run]
                  Add/update many from an email sweep (format in AGENTS.md). Matches existing ones, never downgrades.
  gigsur app-delete <id>
  gigsur find <text> [--json]                  Search applications by company/title (for matching emails)
CONTACTS
  gigsur contacts [<company>] [--json]
  gigsur contacts-needed [--limit N] [--json]  Best-fit jobs with nobody on the hiring team yet (what to research next)
  gigsur contact-add --company C --name N [--role R] [--job JOB-ID] [--relation hiring manager|team lead|senior engineer]
                      [--confidence high|medium|low] [--evidence URL] [--email E] [--linkedin URL] [--source S] [--note TEXT]
  gigsur contact-import <file.json>            Add many at once (format in AGENTS.md)
  gigsur email-pattern <company> <domain> <pattern> [--confidence C] [--evidence URL]
                                                pattern: first.last | first | flast | firstlast | first_last | firstl | f.last
  gigsur email-patterns-import <file.json>     [{"company","domain","pattern","confidence","evidence"}]
  gigsur contact-set <id> [--linkedin URL] [--confidence C] [--relation R] [--role R] [--email E] [--evidence URL] [--note TEXT]
  gigsur contact-delete <id>
  gigsur domain <company> <domain>             Set a company's email domain (used for email guesses)
COVER LETTERS (one body per job type + an opening you write per job)
  gigsur cover <job-id> [--pdf] [--json]       The assembled letter (--pdf writes the PDF and prints its path)
  gigsur cover-opening <job-id> <text>         Set this job's opening paragraph
  gigsur cover-type <job-id> <type>            Override which body it uses: software | ai | data | customer | systems | games
  gigsur cover-body <type> <text|@file>        Set the reusable body for a job type
  gigsur cover-templates [--json]              Show name, greeting, closing and all bodies
LIMITS
  gigsur limit <company> <max> [--days N]      e.g. gigsur limit Google 3 --days 30
  gigsur limit <company> none
ANSWERS (saved application questions)
  gigsur qa [search words] [--json]
  gigsur qa-add --question Q --answer A [--tags T]
OTHER
  gigsur setup [--remove]                      Link this CLI into ~/.local/bin and fetch every 3 hours (07–22h)
  gigsur stats | gigsur paths

Data lives in ~/Library/Application Support/GigSur/gigsur.sqlite (plain SQLite; see AGENTS.md).
"""

var argv = Array(CommandLine.arguments.dropFirst())
guard let cmd = argv.first else { print(usage); exit(0) }
argv.removeFirst()

func flag(_ name: String) -> Bool {
    if let i = argv.firstIndex(of: name) { argv.remove(at: i); return true }
    return false
}
func opt(_ name: String) -> String? {
    guard let i = argv.firstIndex(of: name), i + 1 < argv.count else { return nil }
    let v = argv[i + 1]; argv.removeSubrange(i...(i + 1)); return v
}
func die(_ msg: String) -> Never { FileHandle.standardError.write((msg + "\n").data(using: .utf8)!); exit(1) }
func printJSON(_ obj: Any) {
    let data = try! JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    print(String(data: data, encoding: .utf8)!)
}
func day(_ d: Date?) -> String { d.map(ISO.day) ?? "" }
func parseDate(_ s: String?) -> Date? {
    guard let s else { return nil }
    return ISO.parse(s) ?? ISO.parse(s + "T12:00:00")
}
func pad(_ s: String, _ n: Int) -> String {
    s.count >= n ? String(s.prefix(n - 1)) + "…" : s + String(repeating: " ", count: n - s.count)
}

Paths.installBundledResources()

if cmd == "setup" {
    let fm = FileManager.default
    let exe = (Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])).resolvingSymlinksInPath()
    let link = fm.homeDirectoryForCurrentUser.appendingPathComponent(".local/bin/gigsur")
    let plist = fm.homeDirectoryForCurrentUser.appendingPathComponent("Library/LaunchAgents/com.gigsur.fetch.plist")
    func launchctl(_ args: [String]) {
        let p = Process(); p.executableURL = URL(fileURLWithPath: "/bin/launchctl"); p.arguments = args
        p.standardOutput = FileHandle.nullDevice; p.standardError = FileHandle.nullDevice
        try? p.run(); p.waitUntilExit()
    }
    let domain = "gui/\(getuid())"
    launchctl(["bootout", domain + "/com.gigsur.fetch"])
    if flag("--remove") {
        try? fm.removeItem(at: plist)
        if link.resolvingSymlinksInPath() == exe { try? fm.removeItem(at: link) }
        print("✓ Removed the fetch schedule and the ~/.local/bin/gigsur link. Your data is untouched.")
        exit(0)
    }
    try? fm.createDirectory(at: link.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? fm.removeItem(at: link)
    do { try fm.createSymbolicLink(at: link, withDestinationURL: exe) } catch { die("Couldn't link \(link.path): \(error)") }
    let hours = [7, 10, 13, 16, 19, 22].map { ["Hour": $0, "Minute": 0] }
    let job: [String: Any] = [
        "Label": "com.gigsur.fetch",
        "ProgramArguments": [exe.path, "fetch", "--notify"],
        "StartCalendarInterval": hours,
        "StandardOutPath": Paths.home.appendingPathComponent("launchd.out.log").path,
        "StandardErrorPath": Paths.home.appendingPathComponent("launchd.err.log").path,
        "ProcessType": "Background",
    ]
    try? fm.createDirectory(at: plist.deletingLastPathComponent(), withIntermediateDirectories: true)
    do {
        let data = try PropertyListSerialization.data(fromPropertyList: job, format: .xml, options: 0)
        try data.write(to: plist)
    } catch { die("Couldn't write \(plist.path): \(error)") }
    launchctl(["bootstrap", domain, plist.path])
    print("✓ CLI linked at ~/.local/bin/gigsur (add ~/.local/bin to your PATH if it isn't)")
    print("✓ Jobs are fetched every 3 hours from 07:00 to 22:00. Undo with: gigsur setup --remove")
    exit(0)
}

let store: JobStore
do { store = try JobStore() } catch { die("Cannot open database: \(error)") }

func appJSON(_ a: Application) -> [String: Any] {
    ["id": a.id, "company": a.company, "title": a.title, "location": a.location, "url": a.url,
     "applied_at": ISO.string(a.appliedAt), "status": a.status, "status_updated_at": ISO.string(a.statusUpdatedAt),
     "notes": a.notes, "updated_by": a.updatedBy, "job_id": a.jobId ?? NSNull()]
}
func contactJSON(_ c: Contact) -> [String: Any] {
    let co = store.company(c.companyKey)
    let likely = c.email.isEmpty ? co.flatMap { ContactFinder.email(name: c.name, domain: $0.domain, pattern: $0.emailPattern) } ?? "" : ""
    return ["id": c.id, "company": c.company, "name": c.name, "role": c.role, "email": c.email, "likely_email": likely,
            "linkedin": c.linkedin, "source": c.source, "notes": c.notes, "job_id": c.jobId, "relation": c.relation,
            "confidence": c.confidence, "evidence": c.evidence]
}
func printApps(_ apps: [Application], json: Bool) {
    if json { printJSON(apps.map(appJSON)); return }
    print(pad("ID", 6) + pad("APPLIED", 12) + pad("STATUS", 13) + pad("COMPANY", 24) + "TITLE")
    for a in apps {
        print(pad(String(a.id), 6) + pad(day(a.appliedAt), 12) + pad(a.status, 13) + pad(a.company, 24) + a.title)
    }
    print("\(apps.count) application(s)")
}
func status(_ s: String) -> AppStatus {
    guard let st = AppStatus(rawValue: s.lowercased()) else {
        die("Unknown status '\(s)'. Use: " + AppStatus.allCases.map(\.rawValue).joined(separator: ", "))
    }
    return st
}

switch cmd {
case "fetch":
    let notify = flag("--notify")
    let sem = DispatchSemaphore(value: 0)
    Task {
        let r = await Fetcher.run(store: store) { done, total, name in
            if done % 25 == 0 || done == total { print("  \(done)/\(total) sources… (\(name))") }
        }
        print(r.summary)
        if !r.failed.isEmpty { print("Failed: " + r.failed.prefix(30).joined(separator: ", ")) }
        if notify && r.newJobs > 0 {
            let fresh = store.jobs(states: ["new"], sinceDays: 1).count
            let msg = "\(r.newJobs) new jobs found · \(fresh) posted in the last 24h"
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", "display notification \"\(msg)\" with title \"Gig Sur\" sound name \"Glass\""]
            try? p.run(); p.waitUntilExit()
        }
        sem.signal()
    }
    sem.wait()

case "jobs":
    let days = opt("--days").flatMap(Int.init)
    let search = opt("--search")?.lowercased()
    let region = opt("--region").flatMap(Region.init(rawValue:))
    let minFit = opt("--min-fit").flatMap(FitLabel.init(rawValue:))
    let json = flag("--json")
    var js = store.jobs(states: ["new", "saved"], sinceDays: days)
    if let q = search { js = js.filter { "\($0.company) \($0.title) \($0.location)".lowercased().contains(q) } }
    if let region { js = js.filter { $0.regions.contains(region) } }
    if let minFit { js = js.filter { ($0.fit?.label.rank ?? 0) >= minFit.rank } }
    if json {
        printJSON(js.map { (j: Job) -> [String: Any] in
            ["id": j.id, "company": j.company, "title": j.title, "location": j.location, "url": j.url,
             "posted_at": j.postedAt.map { ISO.string($0) } ?? "", "first_seen": ISO.string(j.firstSeen),
             "source": j.sourceName, "state": j.state, "aggregator_link": j.isAggregator,
             "category": j.family.rawValue, "level": j.level.rawValue, "regions": j.regions.map(\.rawValue).sorted(),
             "fit": j.fit?.label.rawValue ?? "", "fit_score": j.fit?.score ?? -1, "fit_reasons": j.fit?.reasons ?? [],
             "years_required": j.analysis?.yearsMin ?? -1, "languages_required": j.analysis?.languages ?? [],
             "language_levels_required": j.analysis?.languageLevels ?? [:]] })
    } else {
        for j in js { print(pad(day(j.freshDate), 12) + pad(j.fit?.label.label ?? "?", 10) + pad(j.company, 22) + pad(j.title, 48) + j.location.prefix(28) + "  " + j.url) }
        print("\(js.count) open prospect(s)")
    }

case "job":
    let json = flag("--json")
    guard let id = argv.first, let j = store.job(id: id) else { die("usage: gigsur job <job-id>") }
    let desc = store.description(jobId: id)
    if json {
        printJSON(["id": j.id, "company": j.company, "title": j.title, "location": j.location, "url": j.url,
                   "fit": j.fit?.label.rawValue ?? "", "fit_reasons": j.fit?.reasons ?? [],
                   "years_required": j.analysis?.yearsMin ?? -1, "languages_required": j.analysis?.languages ?? [],
                   "language_levels_required": j.analysis?.languageLevels ?? [:],
                   "degree": j.analysis?.degree ?? "", "no_sponsorship": j.analysis?.noSponsorship ?? false,
                   "requirements": j.analysis?.requirements ?? [], "description": desc,
                   "team": j.analysis?.team ?? "", "reports_to": j.analysis?.reportsTo ?? "",
                   "contact_roles": ContactFinder.targetRoles(for: j.title), "contact_city": ContactFinder.city(j.location),
                   "cv": cvFor(j).map { CVLibrary.pdfURL($0).path } ?? ""] as [String: Any])
    } else {
        print("\(j.company) — \(j.title)\n\(j.location)\n\(j.url)\nFit: \(j.fit?.label.label ?? "?")")
        if let cv = cvFor(j) { print("CV: \(cv.label) — \(CVLibrary.pdfURL(cv).path)") }
        for r in j.fit?.reasons ?? [] { print("  \(r)") }
        print("Requirements:"); for r in j.analysis?.requirements ?? [] { print("  • \(r)") }
        print("\n" + desc)
    }

case "enrich":
    let limit = opt("--limit").flatMap(Int.init) ?? 600
    let sem = DispatchSemaphore(value: 0)
    Task {
        let n = await Enricher.run(store: store, config: Config.load(), limit: limit) { done, total, _ in
            if done % 50 == 0 || done == total { print("  \(done)/\(total)") }
        }
        print("\(n) descriptions read")
        sem.signal()
    }
    sem.wait()

case "cv-add":
    guard argv.count >= 2, let slot = CVSlot(rawValue: argv[0]) else { die("usage: gigsur cv-add <\(CVSlot.allCases.map(\.rawValue).joined(separator: "|"))> <file.pdf>") }
    var c = Config.load()
    do { c.profile.cvFiles[slot.rawValue] = try CVLibrary.importPDF(from: URL(fileURLWithPath: argv[1]), into: slot) }
    catch { die("\(error)") }
    c.save()
    let r = store.rescoreAll(config: c)
    print("Saved \(slot.label) CV · \(CVLibrary.text(slot).count) characters of text · \(r.hidden) hidden, jobs re-rated")

case "rescore":
    let r = store.rescoreAll(config: Config.load())
    print("\(r.hidden) hidden, \(r.restored) brought back, all jobs re-rated")

case "job-skip":
    guard let id = argv.first else { die("usage: gigsur job-skip <job-id>") }
    store.setJobState(id, "skipped"); print("skipped")

case "job-apply":
    let by = opt("--by") ?? "me"
    guard let id = argv.first else { die("usage: gigsur job-apply <job-id>") }
    do { print("application #\(try store.apply(jobId: id, by: by))") } catch { die("\(error)") }

case "apps":
    let st = opt("--status"); let co = opt("--company")?.lowercased(); let q = opt("--search")?.lowercased()
    let open = flag("--open"); let json = flag("--json")
    var apps = store.applications()
    if let st { apps = apps.filter { $0.status == st.lowercased() } }
    if let co { apps = apps.filter { $0.company.lowercased().contains(co) } }
    if let q { apps = apps.filter { "\($0.company) \($0.title)".lowercased().contains(q) } }
    if open { apps = apps.filter { !(AppStatus(rawValue: $0.status)?.isClosed ?? false) && $0.status != "offer" } }
    printApps(apps, json: json)

case "find":
    let json = flag("--json")
    let q = argv.joined(separator: " ").lowercased()
    guard !q.isEmpty else { die("usage: gigsur find <text>") }
    let key = Norm.company(q)
    let apps = store.applications().filter {
        "\($0.company) \($0.title)".lowercased().contains(q) || (!key.isEmpty && ($0.companyKey.contains(key) || key.contains($0.companyKey)))
    }
    printApps(apps, json: json)

case "app":
    let json = flag("--json")
    guard let id = argv.first.flatMap(Int64.init), let a = store.application(id: id) else { die("usage: gigsur app <id>") }
    let evs = store.events(appId: id); let cs = store.contacts(companyKey: a.companyKey)
    if json {
        var o = appJSON(a)
        o["history"] = evs.map { (e: AppEvent) -> [String: Any] in ["at": ISO.string(e.at), "status": e.status, "note": e.note, "source": e.source] }
        o["contacts"] = cs.map(contactJSON)
        printJSON(o)
    } else {
        print("#\(a.id) \(a.company) — \(a.title)\n  status: \(a.status)   applied: \(day(a.appliedAt))   \(a.url)")
        if !a.notes.isEmpty { print("  notes: \(a.notes)") }
        for e in evs { print("  \(day(e.at))  \(e.status)  \(e.note)  (\(e.source))") }
        for c in cs { print("  contact: \(c.name) · \(c.role) · \(c.email) [\(c.source)]") }
    }

case "app-set":
    let note = opt("--note") ?? ""; let by = opt("--by") ?? "agent"; let date = parseDate(opt("--date")) ?? Date()
    guard argv.count >= 2, let id = Int64(argv[0]) else { die("usage: gigsur app-set <id> <status> [--note TEXT] [--by NAME]") }
    do { try store.setStatus(appId: id, status: status(argv[1]), note: note, by: by, at: date); print("#\(id) → \(argv[1])") }
    catch { die("\(error)") }

case "app-add":
    guard let c = opt("--company"), let t = opt("--title") else { die("usage: gigsur app-add --company C --title T [...]") }
    let st = status(opt("--status") ?? "applied")
    do {
        let id = try store.addApplication(company: c, title: t, url: opt("--url") ?? "", location: opt("--location") ?? "",
                                          appliedAt: parseDate(opt("--date")) ?? Date(), status: st,
                                          notes: opt("--note") ?? "", by: opt("--by") ?? "agent")
        print("application #\(id)")
    } catch { die("\(error)") }

case "app-note":
    let by = opt("--by") ?? "agent"
    guard argv.count >= 2, let id = Int64(argv[0]), let a = store.application(id: id) else { die("usage: gigsur app-note <id> <text>") }
    let line = "[\(ISO.day(Date())) \(by)] " + argv.dropFirst().joined(separator: " ")
    store.setNotes(appId: id, notes: a.notes.isEmpty ? line : a.notes + "\n" + line); print("noted")

case "apps-import":
    let by = opt("--by") ?? "agent"
    let dry = flag("--dry-run")
    guard let path = argv.first, let data = FileManager.default.contents(atPath: path) else { die("usage: gigsur apps-import <file.json> [--dry-run]") }
    guard let arr = AppImport.parse(data) else { die("couldn't read \(path): expected a JSON array of applications") }
    let r = AppImport.run(arr, store: store, by: by, dryRun: dry)
    r.lines.forEach { print($0) }
    print(r.summary(dryRun: dry))

case "app-delete":
    guard let id = argv.first.flatMap(Int64.init) else { die("usage: gigsur app-delete <id>") }
    store.deleteApplication(id); print("deleted #\(id)")

case "contacts":
    let json = flag("--json")
    let cs = argv.first.map { store.contacts(companyKey: Norm.company($0)) } ?? store.contacts()
    if json { printJSON(cs.map(contactJSON)) }
    else {
        for c in cs {
            let co = store.company(c.companyKey)
            let likely = c.email.isEmpty ? co.flatMap { ContactFinder.email(name: c.name, domain: $0.domain, pattern: $0.emailPattern) }.map { "~" + $0 } ?? "" : c.email
            print(pad(String(c.id), 5) + pad(c.company, 18) + pad(c.name, 24) + pad(c.relation, 16) + pad(c.confidence, 8) + pad(likely, 34) + (c.linkedin.isEmpty ? "" : "in"))
        }
    }

case "email-pattern":
    guard argv.count >= 3, ContactFinder.patterns.contains(argv[2]) else { die("usage: gigsur email-pattern <company> <domain> <pattern>") }
    store.setDomain(company: argv[0], domain: argv[1])
    store.setEmailPattern(company: argv[0], pattern: argv[2], confidence: opt("--confidence") ?? "", evidence: opt("--evidence") ?? "")
    print("ok")

case "email-patterns-import":
    guard let path = argv.first, let data = FileManager.default.contents(atPath: path),
          let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { die("usage: gigsur email-patterns-import <file.json>") }
    var n = 0
    for e in arr {
        guard let co = e["company"] as? String else { continue }
        if let d = e["domain"] as? String, !d.isEmpty { store.setDomain(company: co, domain: d) }
        if let p = e["pattern"] as? String, ContactFinder.patterns.contains(p) {
            store.setEmailPattern(company: co, pattern: p, confidence: e["confidence"] as? String ?? "", evidence: e["evidence"] as? String ?? "")
            n += 1
        }
    }
    print("\(n) email format(s) saved")

case "cover":
    let json = flag("--json"), pdf = flag("--pdf")
    guard let id = argv.first, let j = store.job(id: id) else { die("usage: gigsur cover <job-id> [--pdf] [--json]") }
    let l = CoverLetter.compose(job: j, store: store, templates: .load())
    var path = ""
    if pdf { do { path = try l.writePDF(for: j).path } catch { die("\(error)") } }
    if json {
        printJSON(["job_id": j.id, "company": j.company, "title": j.title, "type": l.type.rawValue, "greeting": l.greeting,
                   "opening": l.opening, "body": l.body, "closing": l.closing, "text": l.text, "missing": l.missing, "pdf": path] as [String: Any])
    } else {
        print("[\(l.type.label) body]\n")
        print(l.text)
        if !l.missing.isEmpty { print("\n⚠︎ missing: " + l.missing.joined(separator: ", ")) }
        if !path.isEmpty { print("\nPDF: " + path) }
    }

case "cover-opening":
    guard argv.count >= 2, store.job(id: argv[0]) != nil else { die("usage: gigsur cover-opening <job-id> <text>") }
    store.setCoverOpening(jobId: argv[0], opening: argv.dropFirst().joined(separator: " ")); print("ok")

case "cover-type":
    guard argv.count == 2, CoverType(rawValue: argv[1]) != nil || argv[1] == "auto" else { die("usage: gigsur cover-type <job-id> <software|ai|data|customer|systems|games|auto>") }
    store.setCoverOpening(jobId: argv[0], type: argv[1] == "auto" ? "" : argv[1]); print("ok")

case "cover-body":
    guard argv.count >= 2, let t = CoverType(rawValue: argv[0]) else { die("usage: gigsur cover-body <type> <text|@file>") }
    var text = argv.dropFirst().joined(separator: " ")
    if text.hasPrefix("@") { text = (try? String(contentsOfFile: String(text.dropFirst()), encoding: .utf8)) ?? "" }
    var tpl = CoverTemplates.load(); tpl.bodies[t.rawValue] = text.trimmingCharacters(in: .whitespacesAndNewlines); tpl.save(); print("ok")

case "cover-templates":
    let tpl = CoverTemplates.load()
    if flag("--json") { printJSON(["name": tpl.name, "greeting": tpl.greeting, "fallback_greeting": tpl.fallbackGreeting, "closing": tpl.closing,
                                    "signoff": tpl.signoff, "bodies": tpl.bodies] as [String: Any]) }
    else {
        print("Name: \(tpl.name)\nGreeting: \(tpl.greeting) / \(tpl.fallbackGreeting)\nClosing: \(tpl.closing)\n")
        for t in CoverType.allCases { print("[\(t.rawValue)] \(t.label)\n\(tpl.body(t).isEmpty ? "(empty)" : tpl.body(t))\n") }
    }

case "contacts-needed":
    let limit = opt("--limit").flatMap(Int.init) ?? 25
    let json = flag("--json")
    let all = store.contacts()
    _ = all
    let isCovered = { (j: Job) in store.teamContacts(for: j).contains { $0.confidence != "low" } }
    let coveredCo = Set(all.filter { $0.isOnHiringTeam && $0.confidence != "low" && $0.jobId.isEmpty }.map(\.companyKey))
    let applied = Set(store.applications().compactMap(\.jobId))
    var js = store.jobs(states: ["new", "saved", "applied"]).filter { $0.family != .sales && $0.family != .other }
    js = js.filter { !coveredCo.contains($0.companyKey) && !isCovered($0) }
    js.sort { (applied.contains($0.id) ? 1 : 0, $0.state == "saved" ? 1 : 0, $0.fit?.score ?? 0) > (applied.contains($1.id) ? 1 : 0, $1.state == "saved" ? 1 : 0, $1.fit?.score ?? 0) }
    var seen = Set<String>(); js = js.filter { seen.insert($0.companyKey).inserted }
    let pick = Array(js.prefix(limit))
    if json {
        printJSON(pick.map { j -> [String: Any] in
            ["job_id": j.id, "company": j.company, "title": j.title, "location": j.location, "url": j.url,
             "state": applied.contains(j.id) ? "applied" : j.state, "fit_score": j.fit?.score ?? -1,
             "team": j.analysis?.team ?? "", "reports_to": j.analysis?.reportsTo ?? "", "city": ContactFinder.city(j.location),
             "look_for": ContactFinder.targetRoles(for: j.title),
             "linkedin_search": ContactFinder.linkedInSearch(company: j.company, title: j.title, team: j.analysis?.team, location: j.location).absoluteString] })
    } else {
        for j in pick {
            var extra = ""
            if let t = j.analysis?.team { extra += "  team: \(t)" }
            if let r = j.analysis?.reportsTo { extra += "  reports to: \(r)" }
            print(pad(j.company, 20) + pad(j.title, 46) + pad(String(j.location.prefix(22)), 24) + extra + "\n    id: " + j.id)
        }
        print("\(pick.count) job(s) with no one on the hiring team yet")
    }

case "contact-add":
    guard let c = opt("--company"), let n = opt("--name") else { die("usage: gigsur contact-add --company C --name N [...]") }
    do {
        let id = try store.addContact(company: c, name: n, role: opt("--role") ?? "", email: opt("--email") ?? "",
                                      linkedin: opt("--linkedin") ?? "", source: opt("--source") ?? "agent", notes: opt("--note") ?? "",
                                      jobId: opt("--job") ?? "", relation: opt("--relation") ?? "",
                                      confidence: opt("--confidence") ?? "", evidence: opt("--evidence") ?? "")
        print(id == 0 ? "already have that person" : "contact #\(id)")
    } catch { die("\(error)") }

case "contact-import":
    guard let path = argv.first, let data = FileManager.default.contents(atPath: path),
          let arr = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else { die("usage: gigsur contact-import <file.json>") }
    var added = 0
    for entry in arr {
        guard let company = entry["company"] as? String else { continue }
        let jobId = entry["job_id"] as? String ?? ""
        if let d = entry["domain"] as? String, !d.isEmpty { store.setDomain(company: company, domain: d) }
        for c in entry["contacts"] as? [[String: Any]] ?? [] {
            guard let name = c["name"] as? String, !name.isEmpty else { continue }
            let s = { (k: String) in (c[k] as? String) ?? "" }
            let rel = s("relation").isEmpty ? ContactFinder.relation(forRole: s("role")) : s("relation")
            if let id = try? store.addContact(company: company, name: name, role: s("role"), email: s("email"), linkedin: s("linkedin"),
                                              source: entry["source"] as? String ?? "agent", notes: s("why"), jobId: jobId, relation: rel,
                                              confidence: s("confidence"), evidence: s("evidence")), id > 0 { added += 1 }
        }
    }
    print("added \(added) contact(s)")

case "contact-set":
    guard let id = argv.first.flatMap(Int64.init), var c = store.contacts().first(where: { $0.id == id }) else { die("usage: gigsur contact-set <id> [--linkedin URL] ...") }
    if let v = opt("--linkedin") { c.linkedin = v }
    if let v = opt("--confidence") { c.confidence = v }
    if let v = opt("--relation") { c.relation = v }
    if let v = opt("--role") { c.role = v }
    if let v = opt("--email") { c.email = v }
    if let v = opt("--evidence") { c.evidence = v }
    if let v = opt("--note") { c.notes = v }
    store.updateContact(c); print("updated #\(id)")

case "contact-delete":
    guard let id = argv.first.flatMap(Int64.init) else { die("usage: gigsur contact-delete <id>") }
    store.deleteContact(id); print("deleted")

case "domain":
    guard argv.count >= 2 else { die("usage: gigsur domain <company> <domain>") }
    store.setDomain(company: argv[0], domain: argv[1]); print("ok")

case "limit":
    let days = opt("--days").flatMap(Int.init)
    guard argv.count >= 2 else { die("usage: gigsur limit <company> <max|none> [--days N]") }
    let max = argv[1] == "none" ? nil : Int(argv[1])
    store.setLimit(company: argv[0], max: max, windowDays: max == nil ? nil : (days ?? Config.load().limitWindowDays))
    print("ok")

case "qa":
    let json = flag("--json")
    let qs = store.qas(search: argv.joined(separator: " "))
    if json { printJSON(qs.map { (q: QA) -> [String: Any] in ["id": q.id, "question": q.question, "answer": q.answer, "tags": q.tags] }) }
    else { for q in qs { print("#\(q.id) Q: \(q.question)\n     A: \(q.answer)\n") } ; print("\(qs.count) saved answer(s)") }

case "qa-add":
    guard let q = opt("--question"), let a = opt("--answer") else { die("usage: gigsur qa-add --question Q --answer A [--tags T]") }
    do { print("qa #\(try store.addQA(question: q, answer: a, tags: opt("--tags") ?? ""))") } catch { die("\(error)") }

case "stats":
    let c = store.counts()
    print("Applications: \(c.values.reduce(0, +))")
    for s in AppStatus.allCases { print("  \(pad(s.label, 14))\(c[s.rawValue] ?? 0)") }
    print("Open prospects: \(store.jobs(states: ["new"]).count)  (last 24h: \(store.jobs(states: ["new"], sinceDays: 1).count))")
    print("Last fetch: \(store.meta("last_fetch_at") ?? "never") — \(store.meta("last_fetch_summary") ?? "")")

case "paths":
    print("data:    \(Paths.home.path)\ndb:      \(Paths.database.path)\nconfig:  \(Paths.config.path)\nsources: \(Paths.defaultSources.path)\ncustom:  \(Paths.customSources.path)\nlog:     \(Paths.log.path)")

case "help", "-h", "--help":
    print(usage)

default:
    die("Unknown command '\(cmd)'.\n\n" + usage)
}


func cvFor(_ j: Job) -> CVSlot? {
    CVSlot.best(for: j, available: Set(Config.load().profile.cvFiles.keys.compactMap(CVSlot.init(rawValue:))))
}
