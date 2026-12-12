import Foundation

/// Bulk add/update of applications from an email sweep (e.g. a JSON file ChatGPT produced).
/// Matches existing applications by company and title, merges duplicates, never moves a status backwards.
public enum AppImport {
    public struct Report {
        public var lines: [String] = []
        public var added = 0, updated = 0, same = 0, skipped = 0
        public func summary(dryRun: Bool) -> String {
            "\(dryRun ? "[dry run] would add" : "added") \(added), \(dryRun ? "update" : "updated") \(updated), unchanged \(same), skipped \(skipped)"
        }
    }

    /// Accepts a bare array, {"applications": [...]}, or the JSON inside a ```json code block.
    public static func parse(_ data: Data) -> [[String: Any]]? {
        var d = data
        if let s = String(data: data, encoding: .utf8), let a = s.firstIndex(where: { $0 == "{" || $0 == "[" }),
           let b = s.lastIndex(where: { $0 == "}" || $0 == "]" }), a < b {
            d = Data(s[a...b].utf8)
        }
        let parsed = try? JSONSerialization.jsonObject(with: d)
        return (parsed as? [[String: Any]]) ?? ((parsed as? [String: Any])?["applications"] as? [[String: Any]])
    }

    static func date(_ s: String) -> Date? {
        s.isEmpty ? nil : (ISO.parse(s) ?? ISO.parse(s + "T12:00:00"))
    }

    public static func run(_ arr: [[String: Any]], store: JobStore, by: String, dryRun dry: Bool) -> Report {
        var r = Report()
        let rank: [AppStatus: Int] = [.applied: 0, .assessment: 1, .interviewing: 2, .offer: 3, .withdrawn: 4, .rejected: 4, .ghosted: 4]
        var apps = store.applications()
        let openJobs = store.jobs(states: ["new", "saved", "skipped", "filtered"])
        for e in arr {
            let str = { (k: String) in ((e[k] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
            let company = str("company")
            guard !company.isEmpty else { r.skipped += 1; continue }
            let title = str("title").isEmpty ? "Unknown role" : str("title")
            let raw = str("status").lowercased()
            guard let st = AppStatus(rawValue: raw.isEmpty ? "applied" : raw), st != .ghosted else {
                r.lines.append("skip  \(company) — \(title): unknown status '\(str("status"))'"); r.skipped += 1; continue
            }
            let appliedAt = date(str("applied_date")) ?? date(str("status_date")) ?? Date()
            let statusAt = date(str("status_date")) ?? appliedAt
            let note = [str("note"), str("evidence")].filter { !$0.isEmpty }.joined(separator: " — ")
            let key = Norm.company(company), base = TeamFinder.baseTitle(title)
            let atCompany = apps.filter { $0.companyKey == key }
            let match = atCompany.first { TeamFinder.baseTitle($0.title) == base }
                ?? atCompany.first { a in let t = a.title.lowercased(), u = title.lowercased(); return t.contains(u) || u.contains(t) }
                ?? (title == "Unknown role" && atCompany.count == 1 ? atCompany.first : nil)
                ?? atCompany.first { $0.title == "Unknown role" }
            if let m = match {
                let cur = AppStatus(rawValue: m.status) ?? .applied
                let label = m.id < 0 ? "(new)" : "#\(m.id)"
                if st == cur || (rank[st] ?? 0) < (rank[cur] ?? 0) || cur.isClosed {
                    r.lines.append("same  \(label) \(company) — \(m.title) stays \(cur.rawValue)"); r.same += 1; continue
                }
                r.lines.append("update \(label) \(company) — \(m.title): \(cur.rawValue) → \(st.rawValue)")
                if !dry { try? store.setStatus(appId: m.id, status: st, note: note, by: by, at: statusAt) }
                if let i = apps.firstIndex(where: { $0.id == m.id }) { apps[i].status = st.rawValue }
                r.updated += 1
            } else {
                let job = openJobs.first { $0.companyKey == key && TeamFinder.baseTitle($0.title) == base }
                r.lines.append("add   \(company) — \(title) (\(st.rawValue), applied \(ISO.day(appliedAt)))\(job == nil ? "" : " · linked to job")")
                var newId = -Int64(r.added + 1)
                if !dry, let id = try? store.addApplication(company: company, title: title, url: str("url").isEmpty ? (job?.url ?? "") : str("url"),
                                                             location: str("location").isEmpty ? (job?.location ?? "") : str("location"),
                                                             appliedAt: appliedAt, status: .applied, notes: note, by: by, jobId: job?.id) {
                    newId = id
                    if st != .applied { try? store.setStatus(appId: id, status: st, note: note, by: by, at: statusAt) }
                    if let j = job { store.setJobState(j.id, "applied") }
                }
                apps.append(Application(id: newId, jobId: job?.id, company: company, companyKey: key, title: title, location: "",
                                        url: "", appliedAt: appliedAt, status: st.rawValue, statusUpdatedAt: statusAt, notes: "", updatedBy: by))
                r.added += 1
            }
        }
        return r
    }
}
