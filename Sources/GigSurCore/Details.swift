import Foundation

/// Fetches the full description of a single posting, from the employer's ATS API where possible.
public enum Details {
    public struct Result {
        public var text: String
        public var location: String?
    }

    public static func fetch(url: String, sourceKey: String, externalId: String) async throws -> Result {
        guard let u = URL(string: url), let host = u.host?.lowercased() else { throw HTTPError(code: -2, url: url) }
        let parts = u.pathComponents.filter { $0 != "/" }

        // Greenhouse: board slug + job id (from our source key, or from the URL)
        if sourceKey.hasPrefix("greenhouse:") {
            let slug = String(sourceKey.dropFirst("greenhouse:".count))
            return try await greenhouse(slug: slug, id: externalId)
        }
        if host.hasSuffix("greenhouse.io"), let i = parts.firstIndex(of: "jobs"), i > 0, i + 1 < parts.count {
            return try await greenhouse(slug: parts[i - 1], id: parts[i + 1])
        }
        // Workday
        if host.contains("myworkdayjobs.com") || host.contains("myworkdaysite.com") {
            var p = parts
            if let f = p.first, f.range(of: #"^[a-z]{2}-[A-Z]{2}$"#, options: .regularExpression) != nil { p.removeFirst() }
            guard p.count >= 2 else { throw HTTPError(code: -2, url: url) }
            let tenant = String(host.split(separator: ".")[0])
            let site = p[0]
            let rest = p.dropFirst().joined(separator: "/")
            let api = "https://\(host)/wday/cxs/\(tenant)/\(site)/\(rest)"
            let root = try JSONSerialization.jsonObject(with: try await HTTP.get(api)) as? [String: Any] ?? [:]
            let info = root["jobPostingInfo"] as? [String: Any] ?? [:]
            var loc = info["location"] as? String
            if let more = info["additionalLocations"] as? [String], !more.isEmpty { loc = ([loc].compactMap { $0 } + more).joined(separator: "; ") }
            return Result(text: TextUtil.htmlToText(info["jobDescription"] as? String ?? ""), location: loc)
        }
        // Lever
        if host == "jobs.lever.co" || host == "jobs.eu.lever.co", parts.count >= 2 {
            let api = host == "jobs.lever.co" ? "https://api.lever.co" : "https://api.eu.lever.co"
            let j = try JSONSerialization.jsonObject(with: try await HTTP.get("\(api)/v0/postings/\(parts[0])/\(parts[1])")) as? [String: Any] ?? [:]
            return Result(text: Fetcher.leverText(j), location: (j["categories"] as? [String: Any])?["location"] as? String)
        }
        // SmartRecruiters
        if host == "jobs.smartrecruiters.com", parts.count >= 2 {
            let id = parts[1].split(separator: "-").first.map(String.init) ?? parts[1]
            let j = try JSONSerialization.jsonObject(with: try await HTTP.get("https://api.smartrecruiters.com/v1/companies/\(parts[0])/postings/\(id)")) as? [String: Any] ?? [:]
            let sections = ((j["jobAd"] as? [String: Any])?["sections"] as? [String: Any]) ?? [:]
            let text = ["jobDescription", "qualifications", "additionalInformation"].compactMap { k -> String? in
                guard let sec = sections[k] as? [String: Any], let t = sec["text"] as? String else { return nil }
                let title = sec["title"] as? String ?? ""
                return (title.isEmpty ? "" : title + "\n") + TextUtil.htmlToText(t)
            }.joined(separator: "\n\n")
            return Result(text: text, location: nil)
        }
        // Workable
        if host == "apply.workable.com", parts.count >= 3, parts[1] == "j" {
            if let data = try? await HTTP.get("https://apply.workable.com/api/v2/accounts/\(parts[0])/jobs/\(parts[2])"),
               let j = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                let text = ["description", "requirements", "benefits"].compactMap { j[$0] as? String }.map(TextUtil.htmlToText).joined(separator: "\n\n")
                if text.count > 200 { return Result(text: text, location: nil) }
            }
        }
        // Anything else: the page's JobPosting JSON-LD, or the page text.
        return try await genericPage(url)
    }

    static func greenhouse(slug: String, id: String) async throws -> Result {
        let j = try JSONSerialization.jsonObject(with: try await HTTP.get("https://boards-api.greenhouse.io/v1/boards/\(slug)/jobs/\(id)")) as? [String: Any] ?? [:]
        return Result(text: TextUtil.htmlToText(j["content"] as? String ?? ""), location: (j["location"] as? [String: Any])?["name"] as? String)
    }

    static func genericPage(_ url: String) async throws -> Result {
        let data = try await HTTP.get(url)
        let html = String(decoding: data.prefix(3_000_000), as: UTF8.self)
        // JSON-LD JobPosting (used by Ashby, Oracle, iCIMS, many career sites)
        if let re = try? NSRegularExpression(pattern: #"<script[^>]*application/ld\+json[^>]*>(.*?)</script>"#, options: [.dotMatchesLineSeparators, .caseInsensitive]) {
            let ns = html as NSString
            for m in re.matches(in: html, range: NSRange(location: 0, length: ns.length)) {
                let json = ns.substring(with: m.range(at: 1))
                guard let obj = try? JSONSerialization.jsonObject(with: Data(json.utf8)) else { continue }
                let items: [[String: Any]] = (obj as? [[String: Any]]) ?? [(obj as? [String: Any]) ?? [:]] + (((obj as? [String: Any])?["@graph"] as? [[String: Any]]) ?? [])
                for it in items where (it["@type"] as? String) == "JobPosting" {
                    if let d = it["description"] as? String, d.count > 100 {
                        return Result(text: TextUtil.htmlToText(d), location: nil)
                    }
                }
            }
        }
        // Fallback: visible text of the page body.
        var body = html
        if let r = body.range(of: "<body", options: .caseInsensitive) { body = String(body[r.lowerBound...]) }
        let text = TextUtil.htmlToText(body)
        return Result(text: text.count > 300 ? String(text.prefix(15000)) : "", location: nil)
    }
}

/// Fetches descriptions for jobs that came without one, so they can be analyzed and rated.
public enum Enricher {
    public static func run(store: JobStore, config: Config, limit: Int = 600, progress: Fetcher.Progress? = nil) async -> Int {
        let todo = store.jobsNeedingDetails(limit: limit, regions: config.wantedRegions)
        guard !todo.isEmpty else { return 0 }
        let workday = todo.filter { $0.url.contains("myworkday") }
        let other = todo.filter { !$0.url.contains("myworkday") }
        let counter = Counter()
        let total = todo.count
        async let a = process(other, concurrency: 8, store: store, config: config, counter: counter, total: total, progress: progress)
        async let b = process(workday, concurrency: 2, store: store, config: config, counter: counter, total: total, progress: progress)
        return await a + b
    }

    actor Counter {
        var n = 0
        func next() -> Int { n += 1; return n }
    }

    static func process(_ items: [JobStore.DetailTodo], concurrency: Int, store: JobStore, config: Config,
                        counter: Counter, total: Int, progress: Fetcher.Progress?) async -> Int {
        var ok = 0
        await withTaskGroup(of: Bool.self) { group in
            var it = items.makeIterator()
            func addNext() {
                guard let j = it.next() else { return }
                group.addTask {
                    let r = try? await Details.fetch(url: j.url, sourceKey: j.sourceKey, externalId: j.externalId)
                    store.setDetails(jobId: j.id, description: r?.text ?? "", location: r?.location, config: config)
                    if j.url.contains("myworkday") { try? await Task.sleep(nanoseconds: 300_000_000) }
                    return (r?.text.count ?? 0) > 200
                }
            }
            for _ in 0..<concurrency { addNext() }
            while let success = await group.next() {
                if success { ok += 1 }
                let n = await counter.next()
                progress?(n, total, "Reading job descriptions")
                addNext()
            }
        }
        return ok
    }
}
