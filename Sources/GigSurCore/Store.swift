import Foundation

public struct Job: Identifiable, Hashable {
    public var id: String
    public var company: String
    public var companyKey: String
    public var title: String
    public var location: String
    public var url: String
    public var sourceName: String
    public var category: String
    public var postedAt: Date?
    public var firstSeen: Date
    public var state: String
    public var isAggregator: Bool
    public var family: RoleFamily = .other
    public var level: Level = .unspecified
    public var regions: Set<Region> = []
    public var analysis: JobAnalysis?
    public var fit: Fit?
    public var enriched = false
    public var fitScore: Int { fit?.score ?? -1 }
    public var yearsSort: Int { analysis?.yearsMin ?? -1 }
    /// Best guess at when this went up: posting date if known, else when we first saw it.
    public var freshDate: Date { postedAt.map { min($0, firstSeen) } ?? firstSeen }

    // Cheap equality: the table compares rows a lot, and the analysis only changes along with these.
    public static func == (a: Job, b: Job) -> Bool {
        a.id == b.id && a.state == b.state && a.enriched == b.enriched && a.fit?.score == b.fit?.score
            && a.location == b.location && a.title == b.title && a.analysis?.yearsMin == b.analysis?.yearsMin
    }
    public func hash(into h: inout Hasher) { h.combine(id) }
}

public enum AppStatus: String, CaseIterable, Identifiable {
    case applied, assessment, interviewing, offer, rejected, ghosted, withdrawn
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
    public var isClosed: Bool { [.rejected, .ghosted, .withdrawn].contains(self) }
}

public struct Application: Identifiable, Hashable {
    public var id: Int64
    public var jobId: String?
    public var company: String
    public var companyKey: String
    public var title: String
    public var location: String
    public var url: String
    public var appliedAt: Date
    public var status: String
    public var statusUpdatedAt: Date
    public var notes: String
    public var updatedBy: String

    public init(id: Int64, jobId: String?, company: String, companyKey: String, title: String, location: String, url: String,
                appliedAt: Date, status: String, statusUpdatedAt: Date, notes: String, updatedBy: String) {
        self.id = id; self.jobId = jobId; self.company = company; self.companyKey = companyKey; self.title = title
        self.location = location; self.url = url; self.appliedAt = appliedAt; self.status = status
        self.statusUpdatedAt = statusUpdatedAt; self.notes = notes; self.updatedBy = updatedBy
    }
}

public struct AppEvent: Identifiable, Hashable {
    public var id: Int64
    public var at: Date
    public var status: String
    public var note: String
    public var source: String
}

public struct QA: Identifiable, Hashable {
    public var id: Int64
    public var question: String
    public var answer: String
    public var tags: String
    public var updatedAt: Date
}

public struct Contact: Identifiable, Hashable {
    public var id: Int64
    public var companyKey: String
    public var company: String
    public var name: String
    public var role: String
    public var email: String
    public var linkedin: String
    /// manual | hunter | guess | claude
    public var source: String
    public var notes: String
    /// The job this person was found for ("" = the company in general).
    public var jobId: String = ""
    /// hiring manager | team lead | senior engineer | other
    public var relation: String = ""
    /// high | medium | low
    public var confidence: String = ""
    /// Where they were found (URLs).
    public var evidence: String = ""

    public var isOnHiringTeam: Bool { ["hiring manager", "team lead", "senior engineer"].contains(relation) }
    static func rank(_ relation: String) -> Int { ["hiring manager": 0, "team lead": 1, "senior engineer": 2][relation] ?? 3 }
}

public struct CompanyInfo: Hashable {
    public var key: String
    public var name: String
    public var domain: String
    public var limitMax: Int?
    public var limitWindowDays: Int?
    /// How addresses are built here, e.g. "first.last" (see ContactFinder.email).
    public var emailPattern: String = ""
    public var patternConfidence: String = ""
    public var patternEvidence: String = ""
}

public struct LimitUsage: Hashable {
    public var used: Int
    public var max: Int?
    public var windowDays: Int
    public var atLimit: Bool { max.map { used >= $0 } ?? false }
}

/// All reads and writes go through here (shared by the app and the CLI).
public final class JobStore: @unchecked Sendable {
    public let db: Database

    public init(path: String = Paths.database.path) throws {
        db = try Database(path: path)
        try migrate()
    }

    private func migrate() throws {
        try db.exec("""
        CREATE TABLE IF NOT EXISTS jobs(
          id TEXT PRIMARY KEY, source_key TEXT, source_name TEXT,
          company TEXT, company_key TEXT, title TEXT, dedupe_key TEXT,
          location TEXT DEFAULT '', url TEXT, category TEXT DEFAULT '',
          posted_at TEXT, first_seen TEXT, last_seen TEXT,
          closed INTEGER DEFAULT 0,
          state TEXT DEFAULT 'new',          -- new | saved | skipped | applied
          state_at TEXT);
        CREATE INDEX IF NOT EXISTS jobs_dedupe ON jobs(dedupe_key);
        CREATE INDEX IF NOT EXISTS jobs_state ON jobs(state, closed);
        CREATE INDEX IF NOT EXISTS jobs_source ON jobs(source_key);

        CREATE TABLE IF NOT EXISTS applications(
          id INTEGER PRIMARY KEY AUTOINCREMENT, job_id TEXT,
          company TEXT, company_key TEXT, title TEXT, dedupe_key TEXT,
          location TEXT DEFAULT '', url TEXT DEFAULT '',
          applied_at TEXT,
          status TEXT DEFAULT 'applied',     -- applied | assessment | interviewing | offer | rejected | ghosted | withdrawn
          status_updated_at TEXT,
          notes TEXT DEFAULT '',
          updated_by TEXT DEFAULT 'me');
        CREATE INDEX IF NOT EXISTS apps_company ON applications(company_key);

        CREATE TABLE IF NOT EXISTS application_events(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          application_id INTEGER REFERENCES applications(id) ON DELETE CASCADE,
          at TEXT, status TEXT, note TEXT DEFAULT '', source TEXT DEFAULT 'me');

        CREATE TABLE IF NOT EXISTS qa(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          question TEXT DEFAULT '', answer TEXT DEFAULT '', tags TEXT DEFAULT '',
          created_at TEXT, updated_at TEXT);

        CREATE TABLE IF NOT EXISTS companies(
          key TEXT PRIMARY KEY, name TEXT, domain TEXT DEFAULT '',
          limit_max INTEGER, limit_window_days INTEGER);

        CREATE TABLE IF NOT EXISTS contacts(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          company_key TEXT, company TEXT,
          name TEXT DEFAULT '', role TEXT DEFAULT '', email TEXT DEFAULT '', linkedin TEXT DEFAULT '',
          source TEXT DEFAULT 'manual',      -- manual | hunter | guess | claude
          notes TEXT DEFAULT '', created_at TEXT);
        CREATE INDEX IF NOT EXISTS contacts_company ON contacts(company_key);

        CREATE TABLE IF NOT EXISTS meta(key TEXT PRIMARY KEY, value TEXT);
        """)
        let cols = Set(try db.query("PRAGMA table_info(jobs)").map { $0.str("name") })
        for (c, def) in [("description", "TEXT DEFAULT ''"), ("family", "TEXT DEFAULT 'other'"), ("level", "TEXT DEFAULT 'unspecified'"),
                         ("regions", "TEXT DEFAULT ''"), ("analysis", "TEXT"), ("fit_score", "INTEGER"), ("fit_label", "TEXT"),
                         ("fit_reasons", "TEXT"), ("enriched", "INTEGER DEFAULT 0")] where !cols.contains(c) {
            try db.exec("ALTER TABLE jobs ADD COLUMN \(c) \(def)")
        }
        try db.exec("CREATE TABLE IF NOT EXISTS cover_openings(job_id TEXT PRIMARY KEY, opening TEXT DEFAULT '', type TEXT DEFAULT '', updated_at TEXT)")
        let cocols = Set(try db.query("PRAGMA table_info(companies)").map { $0.str("name") })
        for c in ["email_pattern", "pattern_confidence", "pattern_evidence"] where !cocols.contains(c) {
            try db.exec("ALTER TABLE companies ADD COLUMN \(c) TEXT DEFAULT ''")
        }
        let ccols = Set(try db.query("PRAGMA table_info(contacts)").map { $0.str("name") })
        for c in ["job_id", "relation", "confidence", "evidence"] where !ccols.contains(c) {
            try db.exec("ALTER TABLE contacts ADD COLUMN \(c) TEXT DEFAULT ''")
        }
    }

    static let jobCols = "id,source_key,source_name,company,company_key,title,location,url,category,posted_at,first_seen,state,family,level,regions,analysis,fit_score,fit_label,fit_reasons,enriched"

    static func json<T: Encodable>(_ v: T) -> String { (try? String(data: JSONEncoder().encode(v), encoding: .utf8)) ?? nil ?? "" }
    static func decode<T: Decodable>(_ t: T.Type, _ s: String?) -> T? {
        guard let s, !s.isEmpty else { return nil }
        return try? JSONDecoder().decode(t, from: Data(s.utf8))
    }

    /// Analysis + fit for one job, ready to store.
    static func score(title: String, location: String, c: Classification, description: String, config: Config) -> (JobAnalysis, Fit) {
        let a = Analyzer.analyze(title: title, description: description)
        let f = FitScorer.score(title: title, location: location, family: c.family, level: c.level, regions: c.regions,
                                analysis: a, profile: config.profile, wantedRegions: config.wantedRegions)
        return (a, f)
    }

    static func plain(_ d: String) -> String {
        let t = d.contains("<") || d.contains("&lt;") ? TextUtil.htmlToText(d) : d
        return String(t.prefix(16000))
    }

    // MARK: meta
    public func meta(_ key: String) -> String? {
        try? db.query("SELECT value FROM meta WHERE key=?", key).first?.string("value")
    }
    public func setMeta(_ key: String, _ value: String) {
        _ = try? db.run("INSERT INTO meta(key,value) VALUES(?,?) ON CONFLICT(key) DO UPDATE SET value=excluded.value", key, value)
    }

    // MARK: jobs
    public func ingest(sourceKey: String, sourceName: String, postings: [(Posting, Classification)], runStart: Date, config: Config) throws -> Int {
        let now = Date()
        let cutoff = now.addingTimeInterval(-Double(config.maxAgeDays) * 86400)
        return try db.transaction {
            var added = 0
            for (p, c) in postings {
                let id = sourceKey + "#" + p.externalId
                let url = Norm.cleanURL(p.url)
                if try db.run("UPDATE jobs SET last_seen=?, closed=0, title=?, location=?, url=? WHERE id=?",
                              now, p.title, p.location, url, id) > 0 {
                    // Fill in the description for jobs we saw before we read descriptions.
                    if !p.description.isEmpty, try db.query("SELECT enriched FROM jobs WHERE id=?", id).first?.int("enriched") == 0 {
                        let desc = JobStore.plain(p.description)
                        let (a, f) = JobStore.score(title: p.title, location: p.location, c: c, description: desc, config: config)
                        try db.run("UPDATE jobs SET description=?, analysis=?, fit_score=?, fit_label=?, fit_reasons=?, enriched=1 WHERE id=?",
                                   desc, JobStore.json(a), f.score, f.label.rawValue, JobStore.json(f.reasons), id)
                    }
                    continue
                }
                if let posted = p.postedAt, posted < cutoff { continue }
                let ck = Norm.company(p.company)
                // Same role in different regions stays separate (so the Madrid copy isn't hidden behind New York).
                let dk = Norm.dedupeKey(company: p.company, title: p.title) + "|" + c.regions.map(\.rawValue).sorted().joined(separator: ",")
                // Already have this role from another board, or already applied to it? Keep the existing one.
                if try db.run("UPDATE jobs SET last_seen=? WHERE dedupe_key=? AND closed=0", now, dk) > 0 { continue }
                if try !db.query("SELECT 1 FROM applications WHERE dedupe_key=? LIMIT 1", dk).isEmpty { continue }
                let desc = JobStore.plain(p.description)
                let (a, f) = JobStore.score(title: p.title, location: p.location, c: c, description: desc, config: config)
                try db.run("""
                    INSERT INTO jobs(id,source_key,source_name,company,company_key,title,dedupe_key,location,url,category,posted_at,first_seen,last_seen,
                                     description,family,level,regions,analysis,fit_score,fit_label,fit_reasons,enriched)
                    VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)
                    """, id, sourceKey, sourceName, p.company, ck, p.title, dk, p.location, url, p.category ?? "",
                       p.postedAt, now, now, desc, c.family.rawValue, c.level.rawValue,
                       c.regions.map(\.rawValue).sorted().joined(separator: ","), JobStore.json(a), f.score, f.label.rawValue,
                       JobStore.json(f.reasons), desc.count > 200 ? 1 : 0)
                try ensureCompany(key: ck, name: p.company, url: url)
                added += 1
            }
            // Anything this board no longer lists is closed.
            try db.run("UPDATE jobs SET closed=1 WHERE source_key=? AND last_seen < ? AND closed=0", sourceKey, runStart)
            return added
        }
    }

    private func job(_ r: Row) -> Job {
        let url = r.str("url")
        var j = Job(id: r.str("id"), company: r.str("company"), companyKey: r.str("company_key"), title: r.str("title"),
                    location: r.str("location"), url: url, sourceName: r.str("source_name"), category: r.str("category"),
                    postedAt: r.date("posted_at"), firstSeen: r.date("first_seen") ?? Date(), state: r.str("state"),
                    isAggregator: Norm.isAggregator(url))
        j.family = RoleFamily(rawValue: r.str("family")) ?? .other
        j.level = Level(rawValue: r.str("level")) ?? .unspecified
        j.regions = Set(r.str("regions").split(separator: ",").compactMap { Region(rawValue: String($0)) })
        j.analysis = JobStore.decode(JobAnalysis.self, r.string("analysis"))
        if let score = r.int("fit_score"), let label = FitLabel(rawValue: r.str("fit_label")) {
            j.fit = Fit(score: Int(score), label: label, reasons: JobStore.decode([String].self, r.string("fit_reasons")) ?? [])
        }
        j.enriched = (r.int("enriched") ?? 0) == 1
        return j
    }

    public func description(jobId: String) -> String {
        (try? db.query("SELECT description FROM jobs WHERE id=?", jobId).first?.str("description")) ?? ""
    }

    public struct DetailTodo { public var id, url, sourceKey, externalId: String }

    /// Open jobs we have no description for yet, in your regions first, freshest first.
    public func jobsNeedingDetails(limit: Int, regions: Set<Region>) -> [DetailTodo] {
        let rows = (try? db.query("SELECT id,url,source_key,regions,posted_at,first_seen FROM jobs WHERE closed=0 AND state IN ('new','saved') AND enriched=0")) ?? []
        let wanted = Set(regions.map(\.rawValue))
        return rows.sorted { a, b in
            let ra = !wanted.isDisjoint(with: a.str("regions").split(separator: ",").map(String.init))
            let rb = !wanted.isDisjoint(with: b.str("regions").split(separator: ",").map(String.init))
            if ra != rb { return ra }
            return (a.date("posted_at") ?? a.date("first_seen") ?? .distantPast) > (b.date("posted_at") ?? b.date("first_seen") ?? .distantPast)
        }
        .prefix(limit)
        .map { r in
            let id = r.str("id")
            let ext = id.split(separator: "#", maxSplits: 1).last.map(String.init) ?? ""
            return DetailTodo(id: id, url: r.str("url"), sourceKey: r.str("source_key"), externalId: ext)
        }
    }

    /// Store a fetched description (and better location), then re-analyze and re-rate the job.
    public func setDetails(jobId: String, description: String, location: String?, config: Config) {
        guard let row = try? db.query("SELECT title, location FROM jobs WHERE id=?", jobId).first else { return }
        let title = row.str("title")
        var loc = row.str("location")
        if let l = location, !l.isEmpty, Region.isUnknown(loc) || loc.lowercased().contains("more") { loc = l }
        let c = Classifier.classify(title: title, location: loc)
        let desc = JobStore.plain(description)
        let (a, f) = JobStore.score(title: title, location: loc, c: c, description: desc, config: config)
        _ = try? db.run("UPDATE jobs SET description=?, location=?, regions=?, analysis=?, fit_score=?, fit_label=?, fit_reasons=?, enriched=1 WHERE id=?",
                        desc, loc, c.regions.map(\.rawValue).sorted().joined(separator: ","), JobStore.json(a), f.score,
                        f.label.rawValue, JobStore.json(f.reasons), jobId)
        // Now that the real city is known, drop it if it's outside your places.
        if JobFilter(config).check(title: title, location: loc, trusted: false) == nil {
            _ = try? db.run("UPDATE jobs SET state='filtered' WHERE id=? AND state='new'", jobId)
        }
    }

    /// Re-apply filters and re-rate every open job (after you change your profile or search settings).
    @discardableResult
    public func rescoreAll(config: Config) -> (hidden: Int, restored: Int) {
        let filter = JobFilter(config)
        var hidden = 0, restored = 0
        _ = try? db.transaction {
            let rows = try db.query("SELECT id,title,location,state,source_key,analysis,description FROM jobs WHERE closed=0 AND state IN ('new','saved','filtered','applied')")
            for r in rows {
                let title = r.str("title"), loc = r.str("location"), state = r.str("state")
                let trusted = r.str("source_key").hasPrefix("simplify:")
                let c = filter.check(title: title, location: loc, trusted: trusted)
                var newState = state
                if state == "applied" { }
                else if c == nil && state == "new" { newState = "filtered"; hidden += 1 }
                if c != nil && state == "filtered" { newState = "new"; restored += 1 }
                let cls = c ?? Classifier.classify(title: title, location: loc)
                var a = JobStore.decode(JobAnalysis.self, r.string("analysis")) ?? Analyzer.analyze(title: title, description: "")
                let desc = r.str("description")
                a.team = TeamFinder.team(title: title, description: desc)
                if !desc.isEmpty {
                    let (langs, alts) = Analyzer.requiredLanguages(title: title, description: desc)
                    a.languages = langs; a.languageAlternatives = alts.isEmpty ? nil : alts
                }
                a.languageLevels = Analyzer.requiredLevels(a.languages, title: title, description: desc)
                a.reportsTo = TeamFinder.reportsTo(description: desc)
                let f = FitScorer.score(title: title, location: loc, family: cls.family, level: cls.level, regions: cls.regions,
                                        analysis: a, profile: config.profile, wantedRegions: config.wantedRegions)
                try db.run("UPDATE jobs SET state=?, family=?, level=?, regions=?, analysis=?, fit_score=?, fit_label=?, fit_reasons=? WHERE id=?",
                           newState, cls.family.rawValue, cls.level.rawValue, cls.regions.map(\.rawValue).sorted().joined(separator: ","),
                           JobStore.json(a), f.score, f.label.rawValue, JobStore.json(f.reasons), r.str("id"))
            }
        }
        return (hidden, restored)
    }

    /// Open jobs in the given states, freshest first.
    public func jobs(states: [String] = ["new"], sinceDays: Int? = nil) -> [Job] {
        let ph = states.map { _ in "?" }.joined(separator: ",")
        let rows = (try? db.queryArgs("SELECT \(JobStore.jobCols) FROM jobs WHERE closed=0 AND state IN (\(ph))", states)) ?? []
        var js = rows.map(job)
        if let d = sinceDays {
            let cutoff = Date().addingTimeInterval(-Double(d) * 86400)
            js = js.filter { $0.freshDate >= cutoff }
        }
        return js.sorted { $0.freshDate > $1.freshDate }
    }

    public func job(id: String) -> Job? {
        (try? db.query("SELECT \(JobStore.jobCols) FROM jobs WHERE id=?", id))?.first.map(job)
    }

    public func setJobState(_ id: String, _ state: String) {
        _ = try? db.run("UPDATE jobs SET state=?, state_at=? WHERE id=?", state, Date(), id)
    }

    // MARK: applications
    @discardableResult
    public func apply(jobId: String, by: String = "me") throws -> Int64 {
        guard let j = job(id: jobId) else { throw DBError(description: "No job \(jobId)") }
        let id = try addApplication(company: j.company, title: j.title, url: j.url, location: j.location,
                                    appliedAt: Date(), status: .applied, notes: "", by: by, jobId: j.id)
        setJobState(jobId, "applied")
        return id
    }

    @discardableResult
    public func addApplication(company: String, title: String, url: String = "", location: String = "",
                               appliedAt: Date = Date(), status: AppStatus = .applied, notes: String = "",
                               by: String = "me", jobId: String? = nil) throws -> Int64 {
        try db.transaction {
            try db.run("""
                INSERT INTO applications(job_id,company,company_key,title,dedupe_key,location,url,applied_at,status,status_updated_at,notes,updated_by)
                VALUES(?,?,?,?,?,?,?,?,?,?,?,?)
                """, jobId, company, Norm.company(company), title, Norm.dedupeKey(company: company, title: title),
                   location, url, appliedAt, status.rawValue, Date(), notes, by)
            let id = db.lastInsertID
            try db.run("INSERT INTO application_events(application_id,at,status,note,source) VALUES(?,?,?,?,?)",
                       id, appliedAt, status.rawValue, "Applied", by)
            try ensureCompany(key: Norm.company(company), name: company, url: url)
            return id
        }
    }

    private func app(_ r: Row) -> Application {
        Application(id: r.int("id") ?? 0, jobId: r.string("job_id"), company: r.str("company"),
                    companyKey: r.str("company_key"), title: r.str("title"), location: r.str("location"),
                    url: r.str("url"), appliedAt: r.date("applied_at") ?? Date(), status: r.str("status"),
                    statusUpdatedAt: r.date("status_updated_at") ?? Date(), notes: r.str("notes"),
                    updatedBy: r.str("updated_by"))
    }

    public func applications() -> [Application] {
        ((try? db.query("SELECT * FROM applications ORDER BY applied_at DESC, id DESC")) ?? []).map(app)
    }

    public func application(id: Int64) -> Application? {
        (try? db.query("SELECT * FROM applications WHERE id=?", id))?.first.map(app)
    }

    public func setStatus(appId: Int64, status: AppStatus, note: String = "", by: String = "me", at: Date = Date()) throws {
        try db.transaction {
            guard try db.run("UPDATE applications SET status=?, status_updated_at=?, updated_by=? WHERE id=?",
                             status.rawValue, at, by, appId) > 0 else { throw DBError(description: "No application \(appId)") }
            try db.run("INSERT INTO application_events(application_id,at,status,note,source) VALUES(?,?,?,?,?)",
                       appId, at, status.rawValue, note, by)
            if !note.isEmpty {
                let line = "[\(ISO.day(at)) \(by)] \(note)"
                try db.run("UPDATE applications SET notes = CASE WHEN notes IS NULL OR notes='' THEN ? ELSE notes || char(10) || ? END WHERE id=?",
                           line, line, appId)
            }
        }
    }

    public func setNotes(appId: Int64, notes: String) {
        _ = try? db.run("UPDATE applications SET notes=? WHERE id=?", notes, appId)
    }

    /// Removes the application; if it came from a prospect, that prospect goes back to the Fresh list.
    public func deleteApplication(_ id: Int64) {
        if let a = application(id: id), let jid = a.jobId { setJobState(jid, "new") }
        _ = try? db.run("DELETE FROM applications WHERE id=?", id)
    }

    public func events(appId: Int64) -> [AppEvent] {
        ((try? db.query("SELECT * FROM application_events WHERE application_id=? ORDER BY at DESC, id DESC", appId)) ?? []).map {
            AppEvent(id: $0.int("id") ?? 0, at: $0.date("at") ?? Date(), status: $0.str("status"),
                     note: $0.str("note"), source: $0.str("source"))
        }
    }

    /// How many applications per company inside each company's limit window.
    public func limitUsage(defaultWindow: Int) -> [String: LimitUsage] {
        let companies = Dictionary(uniqueKeysWithValues: allCompanies().map { ($0.key, $0) })
        var out: [String: LimitUsage] = [:]
        let rows = (try? db.query("SELECT company_key, applied_at FROM applications")) ?? []
        let now = Date()
        for r in rows {
            let k = r.str("company_key")
            let c = companies[k]
            let window = c?.limitWindowDays ?? defaultWindow
            var u = out[k] ?? LimitUsage(used: 0, max: c?.limitMax, windowDays: window)
            if let d = r.date("applied_at"), now.timeIntervalSince(d) <= Double(window) * 86400 { u.used += 1 }
            out[k] = u
        }
        for (k, c) in companies where out[k] == nil && c.limitMax != nil {
            out[k] = LimitUsage(used: 0, max: c.limitMax, windowDays: c.limitWindowDays ?? defaultWindow)
        }
        return out
    }

    // MARK: companies
    private func ensureCompany(key: String, name: String, url: String) throws {
        try db.run("INSERT OR IGNORE INTO companies(key,name,domain) VALUES(?,?,?)", key, name, Domain.guess(fromURL: url) ?? "")
        if let d = Domain.guess(fromURL: url) {
            try db.run("UPDATE companies SET domain=? WHERE key=? AND (domain IS NULL OR domain='')", d, key)
        }
    }

    public func allCompanies() -> [CompanyInfo] {
        ((try? db.query("SELECT * FROM companies")) ?? []).map(companyInfo)
    }

    private func companyInfo(_ r: Row) -> CompanyInfo {
        CompanyInfo(key: r.str("key"), name: r.str("name"), domain: r.str("domain"),
                    limitMax: r.int("limit_max").map { Int($0) }, limitWindowDays: r.int("limit_window_days").map { Int($0) },
                    emailPattern: r.str("email_pattern"), patternConfidence: r.str("pattern_confidence"), patternEvidence: r.str("pattern_evidence"))
    }

    public func company(key: String) -> CompanyInfo? {
        (try? db.query("SELECT * FROM companies WHERE key=?", key))?.first.map(companyInfo)
    }

    public func setLimit(company: String, max: Int?, windowDays: Int?) {
        let k = Norm.company(company)
        _ = try? db.run("INSERT OR IGNORE INTO companies(key,name) VALUES(?,?)", k, company)
        _ = try? db.run("UPDATE companies SET limit_max=?, limit_window_days=? WHERE key=?", max, windowDays, k)
    }

    public func setDomain(company: String, domain: String) {
        let k = Norm.company(company)
        _ = try? db.run("INSERT OR IGNORE INTO companies(key,name) VALUES(?,?)", k, company)
        _ = try? db.run("UPDATE companies SET domain=? WHERE key=?", domain.lowercased(), k)
    }

    public func setEmailPattern(company: String, pattern: String, confidence: String, evidence: String) {
        let k = Norm.company(company)
        _ = try? db.run("INSERT OR IGNORE INTO companies(key,name) VALUES(?,?)", k, company)
        _ = try? db.run("UPDATE companies SET email_pattern=?, pattern_confidence=?, pattern_evidence=? WHERE key=?", pattern, confidence, evidence, k)
    }

    public func company(_ key: String) -> CompanyInfo? {
        (try? db.query("SELECT * FROM companies WHERE key=?", key).first).flatMap { $0 }.map(companyInfo)
    }

    /// People on this job's hiring team: found for this job, or for another posting at the company with the same team or title.
    public func teamContacts(for job: Job) -> [Contact] {
        contacts(companyKey: job.companyKey).filter { c in
            if c.jobId == job.id { return true }
            if c.jobId.isEmpty { return c.isOnHiringTeam }
            guard c.isOnHiringTeam, let other = self.job(id: c.jobId) else { return false }
            if let t = job.analysis?.team, let t2 = other.analysis?.team, t.lowercased() == t2.lowercased() { return true }
            return TeamFinder.baseTitle(other.title) == TeamFinder.baseTitle(job.title)
        }
    }

    // MARK: cover letters
    public func coverOpening(jobId: String) -> (opening: String, type: String) {
        guard let r = try? db.query("SELECT opening, type FROM cover_openings WHERE job_id=?", jobId).first else { return ("", "") }
        return (r.str("opening"), r.str("type"))
    }

    public func setCoverOpening(jobId: String, opening: String? = nil, type: String? = nil) {
        let cur = coverOpening(jobId: jobId)
        _ = try? db.run("INSERT OR REPLACE INTO cover_openings(job_id, opening, type, updated_at) VALUES(?,?,?,?)",
                        jobId, opening ?? cur.opening, type ?? cur.type, Date())
    }

    // MARK: contacts
    public func contacts(companyKey: String? = nil) -> [Contact] {
        let rows: [Row]
        if let k = companyKey {
            rows = (try? db.query("SELECT * FROM contacts WHERE company_key=? ORDER BY id", k)) ?? []
        } else {
            rows = (try? db.query("SELECT * FROM contacts ORDER BY company, id")) ?? []
        }
        return rows.map {
            Contact(id: $0.int("id") ?? 0, companyKey: $0.str("company_key"), company: $0.str("company"),
                    name: $0.str("name"), role: $0.str("role"), email: $0.str("email"), linkedin: $0.str("linkedin"),
                    source: $0.str("source"), notes: $0.str("notes"), jobId: $0.str("job_id"), relation: $0.str("relation"),
                    confidence: $0.str("confidence"), evidence: $0.str("evidence"))
        }
        .sorted { (Contact.rank($0.relation), $0.confidence == "low" ? 1 : 0, $0.id) < (Contact.rank($1.relation), $1.confidence == "low" ? 1 : 0, $1.id) }
    }

    @discardableResult
    public func addContact(company: String, name: String, role: String = "", email: String = "",
                           linkedin: String = "", source: String = "manual", notes: String = "",
                           jobId: String = "", relation: String = "", confidence: String = "", evidence: String = "") throws -> Int64 {
        let k = Norm.company(company)
        if !email.isEmpty, try !db.query("SELECT 1 FROM contacts WHERE company_key=? AND lower(email)=lower(?)", k, email).isEmpty {
            return 0
        }
        if !name.isEmpty, try !db.query("SELECT 1 FROM contacts WHERE company_key=? AND lower(name)=lower(?)", k, name).isEmpty {
            return 0
        }
        try db.run("""
            INSERT INTO contacts(company_key,company,name,role,email,linkedin,source,notes,created_at,job_id,relation,confidence,evidence)
            VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?)
            """, k, company, name, role, email, linkedin, source, notes, Date(), jobId, relation, confidence, evidence)
        return db.lastInsertID
    }

    public func updateContact(_ c: Contact) {
        _ = try? db.run("UPDATE contacts SET name=?, role=?, email=?, linkedin=?, source=?, notes=?, relation=?, confidence=?, evidence=?, job_id=? WHERE id=?",
                        c.name, c.role, c.email, c.linkedin, c.source, c.notes, c.relation, c.confidence, c.evidence, c.jobId, c.id)
    }

    public func deleteContact(_ id: Int64) { _ = try? db.run("DELETE FROM contacts WHERE id=?", id) }

    // MARK: Q&A
    public func qas(search: String = "") -> [QA] {
        let terms = search.split(separator: " ").map { "%\($0)%" }
        var sql = "SELECT * FROM qa"
        var args: [Any?] = []
        if !terms.isEmpty {
            sql += " WHERE " + terms.map { _ in "(question LIKE ? OR answer LIKE ? OR tags LIKE ?)" }.joined(separator: " AND ")
            for t in terms { args += [t, t, t] }
        }
        sql += " ORDER BY updated_at DESC"
        return ((try? db.queryArgs(sql, args)) ?? []).map {
            QA(id: $0.int("id") ?? 0, question: $0.str("question"), answer: $0.str("answer"), tags: $0.str("tags"),
               updatedAt: $0.date("updated_at") ?? Date())
        }
    }

    @discardableResult
    public func addQA(question: String, answer: String, tags: String = "") throws -> Int64 {
        try db.run("INSERT INTO qa(question,answer,tags,created_at,updated_at) VALUES(?,?,?,?,?)", question, answer, tags, Date(), Date())
        return db.lastInsertID
    }

    public func updateQA(_ q: QA) {
        _ = try? db.run("UPDATE qa SET question=?, answer=?, tags=?, updated_at=? WHERE id=?", q.question, q.answer, q.tags, Date(), q.id)
    }

    public func deleteQA(_ id: Int64) { _ = try? db.run("DELETE FROM qa WHERE id=?", id) }

    // MARK: stats
    public func counts() -> [String: Int] {
        var out: [String: Int] = [:]
        for r in (try? db.query("SELECT status, COUNT(*) n FROM applications GROUP BY status")) ?? [] {
            out[r.str("status")] = Int(r.int("n") ?? 0)
        }
        return out
    }
}
