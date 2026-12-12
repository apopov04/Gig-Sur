import Foundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public struct Source: Codable, Hashable {
    public var type: String          // greenhouse | lever | ashby | smartrecruiters | workable | teamtailor | workday | simplify | remotive | arbeitnow
    public var name: String
    public var slug: String?
    public var url: String?
    public var host: String?
    public var tenant: String?
    public var site: String?
    public var enabled: Bool?
    /// Extra searches for feeds that support them (Tecnoempleo).
    public var queries: [String]?
    public var key: String { "\(type):\(slug ?? tenant ?? url ?? name)" }

    public static func loadAll() -> [Source] {
        struct File: Codable { var sources: [Source] }
        var out: [Source] = []
        var seen = Set<String>()
        for url in [Paths.customSources, Paths.defaultSources] {
            guard let data = try? Data(contentsOf: url),
                  let f = try? JSONDecoder().decode(File.self, from: data) else { continue }
            for s in f.sources where s.enabled != false && !seen.contains(s.key) {
                seen.insert(s.key); out.append(s)
            }
        }
        if !FileManager.default.fileExists(atPath: Paths.customSources.path) {
            let sample = #"""
            {
              "sources": [
                {"type": "greenhouse", "slug": "example-company", "name": "Example Co", "enabled": false}
              ]
            }
            """#
            try? sample.write(to: Paths.customSources, atomically: true, encoding: .utf8)
        }
        return out
    }
}

public struct Posting {
    public var externalId: String
    public var title: String
    public var company: String
    public var location: String
    public var url: String
    public var postedAt: Date?
    public var category: String?
    public var trusted = false
    public var description = ""
}

struct HTTPError: Error, CustomStringConvertible {
    let code: Int; let url: String
    var description: String { "HTTP \(code)" }
}

enum HTTP {
    static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 40
        c.timeoutIntervalForResource = 180
        c.httpAdditionalHeaders = ["User-Agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 14_0) Gig Sur/1.0 (personal job tracker)"]
        c.httpMaximumConnectionsPerHost = 4
        return URLSession(configuration: c)
    }()

    static func get(_ url: String) async throws -> Data {
        var req = URLRequest(url: URL(string: url)!)
        req.setValue("application/json, application/rss+xml, */*", forHTTPHeaderField: "Accept")
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw HTTPError(code: code, url: url) }
        return data
    }

    static func postJSON(_ url: String, _ body: [String: Any]) async throws -> Data {
        var req = URLRequest(url: URL(string: url)!)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        guard (200..<300).contains(code) else { throw HTTPError(code: code, url: url) }
        return data
    }

    static func json(_ url: String) async throws -> Any { try JSONSerialization.jsonObject(with: try await get(url)) }
}

func s(_ v: Any?) -> String {
    switch v {
    case let x as String: return x
    case let x as NSNumber: return x.stringValue
    default: return ""
    }
}
private func dict(_ v: Any?) -> [String: Any] { v as? [String: Any] ?? [:] }
func arr(_ v: Any?) -> [[String: Any]] { v as? [[String: Any]] ?? [] }
private func epoch(_ v: Any?, ms: Bool = false) -> Date? {
    guard let n = v as? NSNumber else { return nil }
    return Date(timeIntervalSince1970: n.doubleValue / (ms ? 1000 : 1))
}

public struct FetchReport {
    public var sources = 0
    public var failed: [String] = []
    public var newJobs = 0
    public var described = 0
    public var seen = 0
    public var duration: TimeInterval = 0
    public var summary: String {
        "\(newJobs) new jobs · \(described) descriptions read · \(sources - failed.count)/\(sources) sources OK · \(Int(duration))s"
    }
}

public enum Fetcher {
    public typealias Progress = @Sendable (_ done: Int, _ total: Int, _ current: String) -> Void

    public static func run(store: JobStore, config: Config = .load(), sources: [Source] = Source.loadAll(),
                           concurrency: Int = 12, progress: Progress? = nil) async -> FetchReport {
        let start = Date()
        let filter = JobFilter(config)
        var report = FetchReport()
        report.sources = sources.count
        var log: [String] = ["== \(ISO.string(start)) fetching \(sources.count) sources"]

        await withTaskGroup(of: (Source, Result<[Posting], Error>).self) { group in
            var it = sources.makeIterator()
            func addNext() {
                guard let src = it.next() else { return }
                group.addTask {
                    do { return (src, .success(try await fetch(src, config: config))) }
                    catch { return (src, .failure(error)) }
                }
            }
            for _ in 0..<concurrency { addNext() }
            var done = 0
            while let (src, result) = await group.next() {
                done += 1
                switch result {
                case .success(let postings):
                    let kept = postings.compactMap { p in filter.check(title: p.title, location: p.location, trusted: p.trusted).map { (p, $0) } }
                    report.seen += postings.count
                    do {
                        let n = try store.ingest(sourceKey: src.key, sourceName: src.name, postings: kept,
                                                 runStart: start, config: config)
                        report.newJobs += n
                        log.append("ok   \(src.name): \(postings.count) listed, \(kept.count) match, \(n) new")
                    } catch {
                        report.failed.append(src.name); log.append("ERR  \(src.name): db \(error)")
                    }
                case .failure(let e):
                    report.failed.append(src.name); log.append("FAIL \(src.name) [\(src.type)]: \(e)")
                }
                progress?(done, sources.count, src.name)
                addNext()
            }
        }
        // Read full descriptions for jobs that arrived without one, so they can be rated.
        report.described = await Enricher.run(store: store, config: config, progress: progress)
        report.duration = Date().timeIntervalSince(start)
        log.append("== done: \(report.summary)")
        store.setMeta("last_fetch_at", ISO.string(Date()))
        store.setMeta("last_fetch_summary", report.summary)
        appendLog(log.joined(separator: "\n") + "\n")
        return report
    }

    static func appendLog(_ text: String) {
        let url = Paths.log
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(text.data(using: .utf8)!); try? h.close()
            // keep the log small
            if let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int, size > 2_000_000,
               let all = try? String(contentsOf: url) {
                try? String(all.suffix(500_000)).write(to: url, atomically: true, encoding: .utf8)
            }
        } else {
            try? text.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    public static func fetch(_ src: Source, config: Config) async throws -> [Posting] {
        switch src.type {
        case "greenhouse": return try await greenhouse(src)
        case "lever": return try await lever(src)
        case "ashby": return try await ashby(src)
        case "smartrecruiters": return try await smartrecruiters(src)
        case "workable": return try await workable(src)
        case "teamtailor": return try await teamtailor(src)
        case "workday": return try await workday(src, queries: config.workdayQueries)
        case "simplify": return try await simplify(src, maxAgeDays: config.maxAgeDays)
        case "remotive": return try await remotive(src)
        case "arbeitnow": return try await arbeitnow(src)
        case "personio": return try await personio(src)
        case "tecnoempleo": return try await tecnoempleo(src)
        case "manfred": return try await manfred(src)
        case "landingjobs": return try await landingjobs(src)
        case "recruitee": return try await recruitee(src)
        default: throw HTTPError(code: -1, url: "unknown source type \(src.type)")
        }
    }

    // MARK: providers

    static func greenhouse(_ src: Source) async throws -> [Posting] {
        let root = dict(try await HTTP.json("https://boards-api.greenhouse.io/v1/boards/\(src.slug ?? "")/jobs?content=true"))
        return arr(root["jobs"]).map { j in
            var p = Posting(externalId: s(j["id"]), title: s(j["title"]),
                            company: s(j["company_name"]).isEmpty ? src.name : s(j["company_name"]),
                            location: s(dict(j["location"])["name"]), url: s(j["absolute_url"]),
                            postedAt: ISO.parse(s(j["first_published"])) ?? ISO.parse(s(j["updated_at"])))
            p.description = s(j["content"])
            return p
        }
    }

    static func lever(_ src: Source) async throws -> [Posting] {
        let list = arr(try await HTTP.json("https://api.lever.co/v0/postings/\(src.slug ?? "")?mode=json"))
        return list.map { j in
            let cats = dict(j["categories"])
            var p = Posting(externalId: s(j["id"]), title: s(j["text"]), company: src.name,
                            location: s(cats["location"]), url: s(j["hostedUrl"]),
                            postedAt: epoch(j["createdAt"], ms: true), category: s(cats["team"]))
            p.description = leverText(j)
            return p
        }
    }

    /// Lever splits a posting into description, lists (requirements etc.) and closing text.
    public static func leverText(_ j: [String: Any]) -> String {
        var parts = [s(j["descriptionPlain"])]
        for l in arr(j["lists"]) {
            parts.append(s(l["text"]) + "\n" + TextUtil.htmlToText(s(l["content"]).replacingOccurrences(of: "<li>", with: "<li>")))
        }
        parts.append(s(j["additionalPlain"]))
        return parts.filter { !$0.isEmpty }.joined(separator: "\n\n")
    }

    static func ashby(_ src: Source) async throws -> [Posting] {
        let root = dict(try await HTTP.json("https://api.ashbyhq.com/posting-api/job-board/\(src.slug ?? "")"))
        return arr(root["jobs"]).filter { ($0["isListed"] as? Bool) != false }.map { j in
            var loc = s(j["location"])
            if (j["isRemote"] as? Bool) == true && !loc.lowercased().contains("remote") { loc += loc.isEmpty ? "Remote" : " · Remote" }
            var p = Posting(externalId: s(j["id"]), title: s(j["title"]), company: src.name, location: loc,
                            url: s(j["jobUrl"]), postedAt: ISO.parse(s(j["publishedAt"])), category: s(j["department"]))
            p.description = s(j["descriptionPlain"]).isEmpty ? s(j["descriptionHtml"]) : s(j["descriptionPlain"])
            return p
        }
    }

    static func smartrecruiters(_ src: Source) async throws -> [Posting] {
        let slug = src.slug ?? ""
        var out: [Posting] = []
        var offset = 0
        while offset < 2000 {
            let root = dict(try await HTTP.json("https://api.smartrecruiters.com/v1/companies/\(slug)/postings?limit=100&offset=\(offset)"))
            let content = arr(root["content"])
            for j in content {
                let l = dict(j["location"])
                var loc = s(l["fullLocation"])
                if loc.isEmpty { loc = [s(l["city"]), s(l["country"]).uppercased()].filter { !$0.isEmpty }.joined(separator: ", ") }
                if (l["remote"] as? Bool) == true { loc += " · Remote" }
                let company = s(dict(j["company"])["name"])
                out.append(Posting(externalId: s(j["id"]), title: s(j["name"]), company: company.isEmpty ? src.name : company,
                                   location: loc, url: "https://jobs.smartrecruiters.com/\(slug)/\(s(j["id"]))",
                                   postedAt: ISO.parse(s(j["releasedDate"])), category: s(dict(j["department"])["label"])))
            }
            let total = (root["totalFound"] as? Int) ?? 0
            offset += 100
            if content.isEmpty || offset >= total { break }
        }
        return out
    }

    static func workable(_ src: Source) async throws -> [Posting] {
        let root = dict(try await HTTP.json("https://apply.workable.com/api/v1/widget/accounts/\(src.slug ?? "")?details=true"))
        let company = s(root["name"]).isEmpty ? src.name : s(root["name"])
        return arr(root["jobs"]).map { j in
            let loc = [s(j["city"]), s(j["country"])].filter { !$0.isEmpty }.joined(separator: ", ")
            var p = Posting(externalId: s(j["shortcode"]), title: s(j["title"]), company: company,
                            location: (j["telecommuting"] as? Bool) == true ? loc + " · Remote" : loc,
                            url: s(j["url"]).isEmpty ? s(j["application_url"]) : s(j["url"]),
                            postedAt: ISO.parse(s(j["published_on"])) ?? ISO.parse(s(j["created_at"])), category: s(j["department"]))
            p.description = s(j["description"])
            return p
        }
    }

    static func teamtailor(_ src: Source) async throws -> [Posting] {
        let url = src.url ?? "https://\(src.slug ?? "").teamtailor.com/jobs.rss"
        let items = RSSParser.parse(try await HTTP.get(url))
        return items.map { i in
            var p = Posting(externalId: i["guid"] ?? i["link"] ?? "", title: i["title"] ?? "", company: src.name,
                            location: i["locations"] ?? "", url: i["link"] ?? "", postedAt: ISO.parse(i["pubDate"]),
                            category: i["tt:department"])
            p.description = i["description"] ?? ""
            return p
        }
    }

    static func workday(_ src: Source, queries: [String]) async throws -> [Posting] {
        guard let host = src.host, let tenant = src.tenant, let site = src.site else { return [] }
        let endpoint = "https://\(host)/wday/cxs/\(tenant)/\(site)/jobs"
        var out: [String: Posting] = [:]
        var anySuccess = false
        var lastError: Error?
        for q in queries {
            do {
                let data = try await HTTP.postJSON(endpoint, ["appliedFacets": [String: Any](), "limit": 20, "offset": 0, "searchText": q])
                anySuccess = true
                let root = dict(try JSONSerialization.jsonObject(with: data))
                for j in arr(root["jobPostings"]) {
                    let path = s(j["externalPath"])
                    guard !path.isEmpty else { continue }
                    out[path] = Posting(externalId: path, title: s(j["title"]), company: src.name,
                                        location: s(j["locationsText"]), url: "https://\(host)/en-US/\(site)\(path)",
                                        postedAt: workdayDate(s(j["postedOn"])))
                }
            } catch { lastError = error }
            try? await Task.sleep(nanoseconds: 400_000_000)  // be gentle, Workday rate-limits
        }
        if !anySuccess, let e = lastError { throw e }
        return Array(out.values)
    }

    static func workdayDate(_ s: String) -> Date? {
        // Workday only gives "Posted Today / Yesterday / N Days Ago": use the start of that day,
        // so these don't jump ahead of jobs with exact timestamps.
        let t = s.lowercased()
        let today = Calendar.current.startOfDay(for: Date())
        if t.contains("today") { return today }
        if t.contains("yesterday") { return today.addingTimeInterval(-86400) }
        if let r = t.range(of: #"\d+"#, options: .regularExpression), let n = Double(t[r]) {
            return today.addingTimeInterval(-n * 86400)
        }
        return nil
    }

    static func simplify(_ src: Source, maxAgeDays: Int) async throws -> [Posting] {
        let list = arr(try await HTTP.json(src.url ?? ""))
        let cutoff = Date().addingTimeInterval(-Double(maxAgeDays) * 86400)
        return list.compactMap { j in
            guard (j["active"] as? Bool) == true, (j["is_visible"] as? Bool) != false,
                  let posted = epoch(j["date_posted"]), posted >= cutoff else { return nil }
            let locs = (j["locations"] as? [String] ?? []).joined(separator: "; ")
            var p = Posting(externalId: s(j["id"]), title: s(j["title"]), company: s(j["company_name"]),
                            location: locs, url: s(j["url"]), postedAt: posted, category: s(j["category"]))
            p.trusted = true
            return p
        }
    }

    static func remotive(_ src: Source) async throws -> [Posting] {
        let root = dict(try await HTTP.json(src.url ?? "https://remotive.com/api/remote-jobs"))
        return arr(root["jobs"]).map { j in
            var p = Posting(externalId: s(j["id"]), title: s(j["title"]), company: s(j["company_name"]),
                            location: "Remote · " + s(j["candidate_required_location"]), url: s(j["url"]),
                            postedAt: ISO.parse(s(j["publication_date"])), category: s(j["category"]))
            p.description = s(j["description"])
            return p
        }
    }

    static func arbeitnow(_ src: Source) async throws -> [Posting] {
        var out: [Posting] = []
        for page in 1...3 {
            let root = dict(try await HTTP.json("\(src.url ?? "https://www.arbeitnow.com/api/job-board-api")?page=\(page)"))
            let data = arr(root["data"])
            for j in data {
                var loc = s(j["location"])
                if (j["remote"] as? Bool) == true { loc += " · Remote" }
                var p = Posting(externalId: s(j["slug"]), title: s(j["title"]), company: s(j["company_name"]),
                                location: loc, url: s(j["url"]), postedAt: epoch(j["created_at"]))
                p.description = s(j["description"])
                out.append(p)
            }
            if data.isEmpty { break }
        }
        return out
    }
}

extension Fetcher {
    static func personio(_ src: Source) async throws -> [Posting] {
        let host = src.url ?? "https://\(src.slug ?? "").jobs.personio.de"
        let data = try await HTTP.get("\(host)/xml?language=en")
        return PersonioParser.parse(data).map { j in
            var p = Posting(externalId: j["id"] ?? "", title: j["name"] ?? "", company: src.name,
                            location: j["office"] ?? "", url: "\(host)/job/\(j["id"] ?? "")",
                            postedAt: ISO.parse(j["createdAt"]), category: j["department"])
            p.description = j["description"] ?? ""
            return p
        }
    }

    /// Tecnoempleo (Spain's main tech job board): RSS of the newest postings.
    static func tecnoempleo(_ src: Source) async throws -> [Posting] {
        let base = src.url ?? "https://www.tecnoempleo.com/alertas-empleo-rss.php"
        var items: [[String: String]] = []
        var seen = Set<String>()
        for q in [""] + (src.queries ?? []) {
            let url = q.isEmpty ? base : base + "?te=" + (q.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? q)
            guard let data = try? await HTTP.get(url) else { continue }
            for i in RSSParser.parse(data) where !seen.contains(i["link"] ?? "") {
                seen.insert(i["link"] ?? ""); items.append(i)
            }
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        if items.isEmpty { throw HTTPError(code: 0, url: base) }
        func field(_ html: String, _ name: String) -> String {
            guard let r = html.range(of: "<b>\(name):</b>") else { return "" }
            let rest = html[r.upperBound...]
            let end = rest.range(of: "<br")?.lowerBound ?? rest.endIndex
            return TextUtil.htmlToText(String(rest[..<end])).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return items.map { i in
            let d = i["description"] ?? ""
            let city = field(d, "Población"), prov = field(d, "Provincia")
            let loc = ([city, prov].filter { !$0.isEmpty }.reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } } + ["Spain"]).joined(separator: ", ")
            var p = Posting(externalId: i["guid"] ?? i["link"] ?? "", title: i["title"] ?? "", company: field(d, "Empresa"),
                            location: loc, url: i["link"] ?? "", postedAt: ISO.parse(i["pubDate"]))
            p.description = d
            return p
        }
    }

    /// Manfred: curated Spanish tech offers.
    static func manfred(_ src: Source) async throws -> [Posting] {
        let list = arr(try await HTTP.json(src.url ?? ""))
        return list.map { j in
            var loc = (j["locations"] as? [String] ?? []).joined(separator: "; ")
            if (j["remotePercentage"] as? Int) == 100 { loc += (loc.isEmpty ? "" : " · ") + "Remote (Spain)" }
            if !loc.lowercased().contains("spain") { loc += ", Spain" }
            let company = s(dict(j["company"])["name"])
            return Posting(externalId: s(j["id"]), title: s(j["position"]).trimmingCharacters(in: .whitespaces), company: company,
                           location: loc, url: "https://www.getmanfred.com/en/job-offers/\(s(j["id"]))/\(s(j["slug"]))",
                           postedAt: ISO.parse(s(j["updatedAt"])))
        }
    }

    /// Landing.jobs: European tech jobs (Portugal, Spain, remote).
    static func landingjobs(_ src: Source) async throws -> [Posting] {
        var out: [Posting] = []
        let base = src.url ?? "https://landing.jobs/api/v1/jobs"
        let countries = ["ES": "Spain", "PT": "Portugal", "DE": "Germany", "NL": "Netherlands", "FR": "France", "GB": "United Kingdom"]
        for offset in stride(from: 0, to: 600, by: 50) {
            let list = arr(try await HTTP.json("\(base)?limit=50&offset=\(offset)"))
            for j in list {
                let locs = arr(j["locations"]).map { l in [s(l["city"]), countries[s(l["country_code"])] ?? s(l["country_code"])].filter { !$0.isEmpty }.joined(separator: ", ") }
                var loc = locs.joined(separator: "; ")
                if (j["remote"] as? Bool) == true { loc += (loc.isEmpty ? "" : " · ") + "Remote" }
                let url = s(j["url"])
                var company = ""
                if let r = url.range(of: "/at/") { company = String(url[r.upperBound...].split(separator: "/").first ?? "").replacingOccurrences(of: "-", with: " ").capitalized }
                var p = Posting(externalId: s(j["id"]), title: s(j["title"]), company: company, location: loc, url: url,
                                postedAt: ISO.parse(s(j["published_at"])))
                p.description = [s(j["role_description"]), "<h3>Requirements</h3>" + s(j["main_requirements"]), s(j["nice_to_have"])].joined(separator: "\n")
                out.append(p)
            }
            if list.count < 50 { break }
        }
        return out
    }

    static func recruitee(_ src: Source) async throws -> [Posting] {
        let root = dict(try await HTTP.json("https://\(src.slug ?? "").recruitee.com/api/offers/"))
        return arr(root["offers"]).map { j in
            var loc = s(j["location"])
            if loc.isEmpty { loc = [s(j["city"]), s(j["country"])].filter { !$0.isEmpty }.joined(separator: ", ") }
            if (j["remote"] as? Bool) == true { loc += " · Remote" }
            var p = Posting(externalId: s(j["id"]), title: s(j["title"]), company: s(j["company_name"]).isEmpty ? src.name : s(j["company_name"]),
                            location: loc, url: s(j["careers_url"]),
                            postedAt: ISO.parse(s(j["published_at"]).replacingOccurrences(of: " UTC", with: "")),
                            category: s(j["department"]))
            p.description = s(j["description"]) + "\n" + s(j["requirements"])
            return p
        }
    }
}

/// Personio's XML job feed.
final class PersonioParser: NSObject, XMLParserDelegate {
    var items: [[String: String]] = []
    var cur: [String: String]?
    var text = ""
    var inDescriptions = false
    var descName = ""

    static func parse(_ data: Data) -> [[String: String]] {
        let p = PersonioParser()
        let x = XMLParser(data: data)
        x.delegate = p
        x.parse()
        return p.items
    }
    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "position" { cur = [:] }
        if name == "jobDescriptions" { inDescriptions = true }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) { text += String(data: CDATABlock, encoding: .utf8) ?? "" }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if name == "position", let c = cur { items.append(c); cur = nil }
        else if name == "jobDescriptions" { inDescriptions = false }
        else if inDescriptions {
            if name == "name" { descName = t }
            if name == "value" { cur?["description", default: ""] += "<h3>\(descName)</h3>" + t }
        } else if cur != nil, cur?[name] == nil, !t.isEmpty {
            cur?[name] = t
        }
        text = ""
    }
}

/// Minimal RSS reader (Teamtailor feeds).
final class RSSParser: NSObject, XMLParserDelegate {
    var items: [[String: String]] = []
    var cur: [String: String]?
    var text = ""
    var locs: [String] = []
    var locParts: [String] = []

    static func parse(_ data: Data) -> [[String: String]] {
        let p = RSSParser()
        let x = XMLParser(data: data)
        x.delegate = p
        x.parse()
        return p.items
    }

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?, qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if name == "item" { cur = [:]; locs = [] }
        if name == "tt:location" { locParts = [] }
    }
    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) { text += String(data: CDATABlock, encoding: .utf8) ?? "" }
    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if name == "item", var c = cur {
            c["locations"] = locs.joined(separator: "; ")
            items.append(c); cur = nil
        } else if name == "tt:city" || name == "tt:country" {
            if !t.isEmpty { locParts.append(t) }
        } else if name == "tt:location" {
            if !locParts.isEmpty { locs.append(locParts.joined(separator: ", ")) }
        } else if cur != nil, cur?[name] == nil {
            cur?[name] = t
        }
        text = ""
    }
}
