import SwiftUI
import GigSurCore

enum Window: Int, CaseIterable, Identifiable {
    case day = 1, three = 3, week = 7, month = 30, all = 0
    var id: Int { rawValue }
    var label: String {
        switch self {
        case .day: return "24h"
        case .three: return "3 days"
        case .week: return "Week"
        case .month: return "Month"
        case .all: return "All"
        }
    }
}

enum LevelFilter: String, CaseIterable, Identifiable {
    case any, intern, entry, stated
    var id: String { rawValue }
    var label: String {
        switch self {
        case .any: return "Any level"
        case .intern: return "Internships"
        case .entry: return "New grad / Junior"
        case .stated: return "Intern + New grad"
        }
    }
}

struct ProspectsView: View {
    let savedOnly: Bool
    @Environment(AppModel.self) private var model
    @AppStorage("viewRegions") private var viewRegionsRaw = ""
    @State private var search = ""
    @State private var selection = Set<Job.ID>()
    @State private var sortOrder = [KeyPathComparator(\Job.fitScore, order: .reverse), KeyPathComparator(\Job.freshDate, order: .reverse)]
    @State private var pendingLimitConfirm: [Job]?
    // Cached results: recomputed only when an input changes, not on every click or hover.
    @State private var base: [Job] = []
    @State private var rows: [Job] = []
    @State private var regionCounts: [Region: Int] = [:]

    /// Pre-tuned: the last 30 days, Okay fit or better, nothing needing a language you don't speak or far more experience.
    static let windowDays = 30

    private struct Inputs: Hashable {
        var revision: Int, savedOnly: Bool, regions: String, search: String
        var sort: [KeyPathComparator<Job>]
    }
    private var inputs: Inputs {
        Inputs(revision: model.revision, savedOnly: savedOnly, regions: viewRegionsRaw, search: search, sort: sortOrder)
    }
    private func recompute(_ old: Inputs?, _ new: Inputs) {
        var b = base
        if old == nil || old.map({ var o = $0; o.sort = new.sort; return o != new }) ?? true {
            b = computeBase()
            base = b
            var rc: [Region: Int] = [:]
            for j in b { for r in j.regions { rc[r, default: 0] += 1 } }
            regionCounts = rc
        }
        let vr = viewRegions
        let filtered = vr.isEmpty ? b : b.filter { !$0.regions.isDisjoint(with: vr) }
        rows = filtered.sorted(using: sortOrder)
        if selection.isEmpty, let f = rows.first { selection = [f.id] }
    }

    private var viewRegions: Set<Region> {
        Set(viewRegionsRaw.split(separator: ",").compactMap { Region(rawValue: String($0)) })
    }

    private func computeBase() -> [Job] {
        var js = model.jobs.filter { savedOnly ? $0.state == "saved" : $0.state == "new" }
        if !savedOnly {
            let cutoff = Date().addingTimeInterval(-Double(Self.windowDays) * 86400)
            js = js.filter { $0.freshDate >= cutoff }
            js = js.filter { ($0.fit?.label.rank ?? 2) >= FitLabel.okay.rank }
            js = js.filter { ($0.analysis?.yearsMin ?? 0) <= model.config.maxYearsRequired }
            js = js.filter { model.config.profile.blockingLanguages($0.analysis).isEmpty }
        }
        let terms = search.lowercased().split(separator: " ")
        if !terms.isEmpty {
            js = js.filter { j in
                let hay = "\(j.company) \(j.title) \(j.location) \(j.category) \(j.family.label) \(j.level.label)".lowercased()
                return terms.allSatisfy { hay.contains($0) }
            }
        }
        return js
    }

    private var selectedJobs: [Job] { rows.filter { selection.contains($0.id) } }

    var body: some View {
        VStack(spacing: 0) {
            header
            table(rows)
        }
        .onChange(of: inputs, initial: true) { old, new in recompute(old == new ? nil : old, new) }
        .toolbar(removing: .title)
        .inspector(isPresented: .constant(true)) {
            Group {
                if selectedJobs.count == 1, let j = selectedJobs.first {
                    JobInspector(job: j, onApply: { tryApply([j]) }).id(j.id)
                } else if selection.count > 1 {
                    ContentUnavailableView {
                        Label("\(selection.count) jobs", systemImage: "briefcase")
                    } actions: {
                        Button("Apply to All") { tryApply(selectedJobs) }.buttonStyle(.borderedProminent)
                        Button("Skip All") { model.skip(selectedJobs); selection.removeAll() }
                    }
                } else {
                    ContentUnavailableView("Select a job", systemImage: "briefcase")
                }
            }
            .detailsColumnWidth()
            .environment(model)
        }
        .alert("Application limit reached", isPresented: Binding(get: { pendingLimitConfirm != nil }, set: { if !$0 { pendingLimitConfirm = nil } })) {
            Button("Apply Anyway") { if let js = pendingLimitConfirm { model.apply(js) }; pendingLimitConfirm = nil }
            Button("Cancel", role: .cancel) { pendingLimitConfirm = nil }
        } message: {
            let names = Set((pendingLimitConfirm ?? []).filter { model.usage[$0.companyKey]?.atLimit ?? false }.map(\.company))
            Text("You've hit your limit at \(names.sorted().joined(separator: ", ")). Applying again may count against you.")
        }
    }

    // MARK: header

    private var header: some View {
        PageHeader(title: savedOnly ? "Saved" : "Jobs", subtitle: "\(rows.count)") {
            ExpandingSearch(text: $search, prompt: "Company, role, place")
        } filters: {
            if !savedOnly {
                Chip(label: "All", count: base.count, selected: viewRegionsRaw.isEmpty) { viewRegionsRaw = "" }
                ForEach(Region.allCases.filter { model.config.wantedRegions.contains($0) }) { r in
                    Chip(label: r.label, count: regionCounts[r] ?? 0, selected: viewRegionsRaw == r.rawValue) {
                        viewRegionsRaw = viewRegionsRaw == r.rawValue ? "" : r.rawValue
                    }
                }
            }
        }
    }

    // MARK: table

    @ViewBuilder
    private func table(_ rows: [Job]) -> some View {
        Table(rows, selection: $selection, sortOrder: $sortOrder) {
            TableColumn("Fit", value: \.fitScore) { j in
                FitPill(fit: j.fit).fixedSize().opacity(j.enriched ? 1 : 0.55)
            }
            .width(min: 70, ideal: 74, max: 84)
            TableColumn("Company", value: \.company, comparator: String.Comparator(options: .caseInsensitive, locale: nil)) { j in
                CompanyCell(job: j).environment(model)
            }
            .width(min: 110, ideal: 170)
            TableColumn("Role", value: \.title, comparator: String.Comparator(options: .caseInsensitive, locale: nil)) { j in
                VStack(alignment: .leading, spacing: 1) {
                    Text(j.title).lineLimit(1).font(.body.weight(.medium))
                    Text(j.location.isEmpty ? "—" : j.location).lineLimit(1)
                        .font(.caption).foregroundStyle(.secondary)
                }
                .help("\(j.title)\n\(j.location)\n\(j.family.label) · \(j.level.label)")
            }
            .width(min: 240, ideal: 420)
            TableColumn("Posted", value: \.freshDate) { j in
                Text(ago(j.freshDate)).font(.callout).monospacedDigit().foregroundStyle(.secondary)
                .help(j.postedAt.map { "Posted \($0.formatted())" } ?? "First seen \(j.firstSeen.formatted())")
            }
            .width(min: 50, ideal: 60, max: 72)
            TableColumn("") { j in
                RowActions(job: j).environment(model)
            }
            .width(52)
        }
        .contextMenu(forSelectionType: Job.ID.self) { ids in
            let js = rows.filter { ids.contains($0.id) }
            Button(js.count > 1 ? "Apply to \(js.count)" : "Apply") { tryApply(js) }
            Button("Mark as Applied") { model.apply(js, open: false) }
            if js.count == 1, let j = js.first {
                Button(j.state == "saved" ? "Unsave" : "Save") { model.toggleSaved(j) }
                Button("Copy Link") { model.copy(j.url) }
            }
            Divider()
            Button("Skip", role: .destructive) { model.skip(js) }
        } primaryAction: { ids in
            rows.filter { ids.contains($0.id) }.forEach { model.open($0.url) }
        }
        .onDeleteCommand { model.skip(selectedJobs) }
        .overlay {
            if rows.isEmpty {
                if model.fetching {
                    ProgressView("Fetching jobs…")
                } else {
                    ContentUnavailableView(savedOnly ? "Nothing saved" : "No jobs match",
                                           systemImage: savedOnly ? "star" : "sparkles",
                                           description: Text(savedOnly ? "Star a job to keep it here." : "New jobs arrive every few hours."))
                }
            }
        }
    }

    private func tryApply(_ js: [Job]) {
        guard !js.isEmpty else { return }
        if !model.atLimit(js).isEmpty { pendingLimitConfirm = js } else { model.apply(js) }
        selection.subtract(js.map(\.id))
    }
}

struct CompanyCell: View {
    let job: Job
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 6) {
            Text(job.company).fontWeight(.semibold).lineLimit(1)
            if let u = model.usage[job.companyKey], u.used > 0 || u.max != nil {
                LimitBadge(usage: u)
            }
            if model.contacts(job.companyKey).contains(where: { $0.isOnHiringTeam && $0.confidence != "low" }) {
                Image(systemName: "person.fill").foregroundStyle(.purple.opacity(0.8)).font(.caption2)
                    .help("You have someone on the hiring team")
            }
        }
    }
}

struct LimitBadge: View {
    let usage: LimitUsage
    var body: some View {
        let text = usage.max.map { "\(usage.used)/\($0)" } ?? "\(usage.used)"
        Text(text)
            .font(.caption2.monospacedDigit().weight(.semibold))
            .padding(.horizontal, 5).padding(.vertical, 1)
            .background(usage.atLimit ? Color.red.opacity(0.2) : Color.secondary.opacity(0.15), in: Capsule())
            .foregroundStyle(usage.atLimit ? .red : .secondary)
            .help(usage.max.map { "\(usage.used) of \($0) applications used in the last \(usage.windowDays) days" }
                  ?? "\(usage.used) application(s) here in the last \(usage.windowDays) days")
    }
}

struct RowActions: View {
    let job: Job
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 2) {
            HoverIconButton(systemName: "star", activeName: "star.fill", color: .yellow, active: job.state == "saved",
                            help: job.state == "saved" ? "Unsave" : "Save") { model.toggleSaved(job) }
            HoverIconButton(systemName: "xmark", color: .red, help: "Skip") { model.skip([job]) }
        }
    }
}

// MARK: - Inspector

struct JobInspector: View {
    let job: Job
    let onApply: () -> Void
    @Environment(AppModel.self) private var model
    @State private var showLimit = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(job.company).font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                    Text(job.title).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                    Text([job.location, job.postedAt.map { "Posted \(shortDate($0))" }]
                            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption).foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let u = model.usage[job.companyKey], u.used > 0 {
                        Text(u.max.map { "\(u.used) of \($0) applications used here" } ?? "You've applied here \(u.used)×")
                            .font(.caption).foregroundStyle(u.atLimit ? .red : .secondary)
                    }
                }

                HStack(spacing: 8) {
                    Button(action: onApply) { Text("Apply").frame(maxWidth: .infinity) }
                        .buttonStyle(.borderedProminent)
                        .help(job.isAggregator ? "Opens the company's own careers search and marks it applied"
                                               : "Opens the posting and marks it applied")
                    Menu {
                        Button("Open Posting") { model.open(job.url) }
                        Button("Find on Company Site") { model.open(ContactFinder.companySiteSearch(company: job.company, title: job.title)) }
                        Button("Copy Link") { model.copy(job.url) }
                        Divider()
                        Button("Mark as Applied") { model.apply([job], open: false) }
                        Button("Application Limit…") { showLimit = true }
                    } label: { Image(systemName: "ellipsis") }
                    .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
                    .popover(isPresented: $showLimit, arrowEdge: .bottom) {
                        LimitEditor(company: job.company, companyKey: job.companyKey).padding(8).frame(width: 280)
                    }
                    HoverIconButton(systemName: "star", activeName: "star.fill", color: .yellow, active: job.state == "saved",
                                    help: "Save") { model.toggleSaved(job) }
                    HoverIconButton(systemName: "xmark", color: .red, help: "Skip") { model.skip([job]) }
                }
                .controlSize(.regular)

                CVCard(job: job)
                CoverLetterCard(job: job)
                ContactsPanel(company: job.company, companyKey: job.companyKey, title: job.title, url: job.url, jobId: job.id,
                              location: job.location, team: job.analysis?.team, reportsTo: job.analysis?.reportsTo)
                FitCard(job: job)
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .task { if !job.enriched { await model.enrich(job) } }
    }
}

struct FitCard: View {
    let job: Job
    @Environment(AppModel.self) private var model
    @State private var showDescription = false
    @State private var showDetails = false

    var body: some View {
        Card(title: "Fit", trailing: AnyView(HStack(spacing: 6) {
            if model.enriching.contains(job.id) { ProgressView().controlSize(.mini) }
            FitPill(fit: job.fit, large: true)
        })) {
            if let f = job.fit {
                ProgressView(value: Double(f.score), total: 100).tint(f.label.color).controlSize(.mini)
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(f.reasons, id: \.self) { r in
                        HStack(alignment: .firstTextBaseline, spacing: 5) {
                            let mark = r.first
                            Image(systemName: mark == "+" ? "checkmark" : mark == "-" ? "xmark" : "info.circle")
                                .font(.caption2.weight(.bold))
                                .foregroundStyle(mark == "+" ? .green : mark == "-" ? .red : .secondary)
                                .frame(width: 12)
                            Text(String(r.dropFirst(2))).font(.callout).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            } else if model.enriching.contains(job.id) {
                Text("Reading the posting…").font(.caption).foregroundStyle(.secondary)
            }
            DisclosureGroup("Requirements", isExpanded: $showDetails) {
                RequirementsCard(job: job, showDescription: $showDescription).padding(.top, 4)
            }
            .font(.callout)
        }
    }
}

struct RequirementsCard: View {
    let job: Job
    @Binding var showDescription: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        let a = job.analysis
        VStack(alignment: .leading, spacing: 7) {
            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 5) {
                row("Experience", a?.yearsMin.map { "\($0)+ years" } ?? (job.level == .intern ? "Internship" : "Not stated"),
                    warn: (a?.yearsMin ?? 0) > model.config.maxYearsRequired)
                let langs = a?.languages ?? []
                row("Languages", langs.isEmpty ? "English" : (["English"] + langs.map { l in
                        let need = a?.requiredLevel(l) ?? .b2
                        return "\(l) \(need.code) (you: \(model.config.profile.level(l)?.code ?? "none"))"
                    }).joined(separator: ", "),
                    warn: !model.config.profile.blockingLanguages(a).isEmpty)
                row("Degree", a?.degree ?? "Not stated", warn: false)
                if a?.noSponsorship == true { row("Visa", "No sponsorship / must be authorized", warn: !model.config.profile.authorizedUS) }
                if a?.clearance == true { row("Clearance", "Security clearance required", warn: true) }
                if let sk = a?.skills, !sk.isEmpty { row("Mentions", sk.prefix(14).joined(separator: ", "), warn: false) }
            }
            if let reqs = a?.requirements, !reqs.isEmpty {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(reqs, id: \.self) { r in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("•").foregroundStyle(.secondary)
                            Text(r).font(.callout).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 2)
            } else if !job.enriched {
                Text(model.enriching.contains(job.id) ? "Reading the posting…" : "No description yet.")
                    .font(.caption).foregroundStyle(.secondary)
            }
            if job.enriched {
                DisclosureGroup("Full description", isExpanded: $showDescription) {
                    let d = model.store.description(jobId: job.id)
                    Text(d.isEmpty ? "Couldn't read the description from this site. Open the posting instead." : d)
                        .font(.callout).textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 4)
                }
                .font(.callout)
            }
        }
    }

    @ViewBuilder
    private func row(_ k: String, _ v: String, warn: Bool) -> some View {
        GridRow {
            Text(k).font(.caption).foregroundStyle(.secondary).gridColumnAlignment(.trailing)
            Text(v).font(.callout).foregroundStyle(warn ? .orange : .primary).fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct LimitEditor: View {
    let company: String
    let companyKey: String
    @Environment(AppModel.self) private var model
    @State private var maxText = ""
    @State private var daysText = ""

    var body: some View {
        let u = model.usage[companyKey]
        Card(title: "Application limit") {
            Text(u.map { use in
                use.max.map { "\(use.used) of \($0) used in the last \(use.windowDays) days" } ?? "\(use.used) applied in the last \(use.windowDays) days · no limit set"
            } ?? "No applications here yet · no limit set")
            .font(.caption).foregroundStyle(u?.atLimit == true ? .red : .secondary)
            HStack(spacing: 5) {
                TextField("Max", text: $maxText).frame(width: 42)
                Text("per").foregroundStyle(.secondary)
                TextField("\(model.config.limitWindowDays)", text: $daysText).frame(width: 42)
                Text("days").foregroundStyle(.secondary)
                Spacer()
                Button("Set") {
                    let m = Int(maxText)
                    model.setLimit(companyKey: companyKey, company: company, max: m, days: m == nil ? nil : (Int(daysText) ?? model.config.limitWindowDays))
                }
            }
            .textFieldStyle(.roundedBorder)
            .controlSize(.small)
        }
        .onAppear(perform: load)
        .onChange(of: companyKey) { load() }
    }

    private func load() {
        let c = model.companies[companyKey]
        maxText = c?.limitMax.map(String.init) ?? ""
        daysText = c?.limitWindowDays.map(String.init) ?? ""
    }
}


/// Which of your CVs to send, draggable straight into the application form.
struct CVCard: View {
    let job: Job
    @Environment(AppModel.self) private var model

    var body: some View {
        let files = model.config.profile.cvFiles
        let available = Set(files.keys.compactMap(CVSlot.init(rawValue:)))
        let ideal = CVSlot.slot(intern: job.level == .intern, market: CVSlot.market(for: job))
        HStack(spacing: 8) {
            if let slot = CVSlot.best(for: job, available: available) {
                Image(systemName: "doc.richtext.fill").font(.title3).foregroundStyle(.red.opacity(0.85))
                    .onDrag { NSItemProvider(contentsOf: CVLibrary.pdfURL(slot)) ?? NSItemProvider() }
                VStack(alignment: .leading, spacing: 1) {
                    Text("\(slot.label) CV").font(.callout.weight(.medium))
                    Text(slot == ideal ? "Drag into the upload box · click to open" : "Closest match — no \(ideal.label) CV yet")
                        .font(.caption).foregroundStyle(slot == ideal ? Color.secondary : Color.orange)
                }
                Spacer()
            } else {
                Image(systemName: "doc.badge.plus").font(.title3).foregroundStyle(.secondary)
                Text("Add your CVs in My Profile and the right one shows here.").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
        }
        .padding(.horizontal, 10).padding(.vertical, 7)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
        .contentShape(Rectangle())
        .onTapGesture {
            if let slot = CVSlot.best(for: job, available: Set(model.config.profile.cvFiles.keys.compactMap(CVSlot.init(rawValue:)))) {
                model.open(CVLibrary.pdfURL(slot))
            }
        }
        .onDrag {
            guard let slot = CVSlot.best(for: job, available: Set(model.config.profile.cvFiles.keys.compactMap(CVSlot.init(rawValue:)))) else { return NSItemProvider() }
            return NSItemProvider(contentsOf: CVLibrary.pdfURL(slot)) ?? NSItemProvider()
        }
    }
}


/// The cover letter for this job: your reusable body for its type, plus an opening you write here.
struct CoverLetterCard: View {
    let job: Job
    @Environment(AppModel.self) private var model
    @State private var opening = ""
    @State private var type = ""
    @State private var showPreview = false

    var body: some View {
        let letter = CoverLetter.compose(job: job, store: model.store, templates: model.cover)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "doc.text.fill").font(.title3).foregroundStyle(.blue.opacity(0.85))
                VStack(alignment: .leading, spacing: 1) {
                    Text("Cover letter").font(.callout.weight(.medium))
                    if letter.missing.isEmpty {
                        Text("\(letter.type.short) body · drag into the upload box").font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("Needs: " + letter.missing.joined(separator: ", ")).font(.caption).foregroundStyle(.orange)
                    }
                }
                Spacer()
                Menu {
                    Button("Copy Text") { model.copy(letter.text) }
                    Button("Open PDF") { if let u = try? letter.writePDF(for: job) { model.open(u) } }
                    Divider()
                    Picker("Body", selection: $type) {
                        Text("Automatic (\(CoverType.guess(title: job.title, family: job.family).short))").tag("")
                        ForEach(CoverType.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                } label: { Image(systemName: "ellipsis") }
                .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
            }
            .contentShape(Rectangle())
            .onDrag {
                guard let u = try? CoverLetter.compose(job: job, store: model.store, templates: model.cover).writePDF(for: job) else { return NSItemProvider() }
                return NSItemProvider(contentsOf: u) ?? NSItemProvider()
            }
            TextField("Opening", text: $opening,
                      prompt: Text("Opening: why \(job.company) and this role, in 2–3 sentences. The rest is filled in for you."),
                      axis: .vertical)
                .lineLimit(3...10)
                .textFieldStyle(.roundedBorder)
                .font(.callout)
            DisclosureGroup("Preview", isExpanded: $showPreview) {
                Text(letter.text).font(.callout).textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading).padding(.top, 4)
            }
            .font(.callout)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color.secondary.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
        .onAppear {
            let saved = model.store.coverOpening(jobId: job.id)
            opening = saved.opening; type = saved.type
        }
        .onChange(of: opening) { _, v in model.store.setCoverOpening(jobId: job.id, opening: v) }
        .onChange(of: type) { _, v in model.store.setCoverOpening(jobId: job.id, type: v) }
    }
}
