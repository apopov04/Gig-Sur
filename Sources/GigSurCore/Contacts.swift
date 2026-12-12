import Foundation

public enum Domain {
    /// Hosts that belong to applicant-tracking systems or job sites, not the employer.
    static let atsHosts = ["greenhouse.io", "lever.co", "ashbyhq.com", "smartrecruiters.com", "workable.com", "teamtailor.com",
                           "myworkdayjobs.com", "myworkdaysite.com", "oraclecloud.com", "icims.com", "jobvite.com", "taleo.net",
                           "successfactors.com", "successfactors.eu", "bamboohr.com", "recruitee.com", "breezy.hr", "applytojob.com",
                           "personio.de", "personio.com", "rippling.com", "rippling-ats.com", "eightfold.ai", "gem.com", "dover.com",
                           "paylocity.com", "ultipro.com", "adp.com", "jazzhr.com", "pinpointhq.com", "join.com", "github.com",
                           "googleusercontent.com", "careers-page.com", "hire.trakstar.com", "avature.net", "phenompeople.com",
                           "simplify.jobs", "arbeitnow.com", "arbeitnow.fr", "arbeitnow.de", "brassring.com", "csod.com", "wd1.myworkdaysite.com"] + Norm.aggregatorHosts
    static let twoPartTLDs = ["co.uk", "com.au", "co.jp", "com.br", "co.in", "co.kr", "com.sg", "co.nz", "com.mx", "com.cn"]

    /// The employer's domain if the link is on the employer's own site (e.g. stripe.com/jobs → stripe.com).
    public static func guess(fromURL s: String) -> String? {
        guard let host = URL(string: s)?.host?.lowercased() else { return nil }
        if atsHosts.contains(where: { host == $0 || host.hasSuffix("." + $0) }) { return nil }
        let parts = host.split(separator: ".").map(String.init)
        guard parts.count >= 2 else { return nil }
        let last2 = parts.suffix(2).joined(separator: ".")
        if twoPartTLDs.contains(last2), parts.count >= 3 { return parts.suffix(3).joined(separator: ".") }
        return last2
    }
}

public struct FoundContact: Hashable {
    public var name: String
    public var role: String
    public var email: String
    public var linkedin: String
    public var confidence: Int?
}

public enum ContactFinder {
    public enum Track { case sales, engineering, hardware, intern }

    public static func track(for title: String) -> Track {
        let t = title.lowercased()
        if t.contains("intern") || t.contains("graduate") || t.contains("new grad") || t.contains("early career") || t.contains("university") { return .intern }
        if ["sales", "account executive", "solutions", "pre-sales", "presales", "business development", "sdr", "bdr", "customer success"].contains(where: t.contains) { return .sales }
        if ["field application", "fae", "hardware", "embedded", "firmware", "silicon", "asic", "fpga"].contains(where: t.contains) { return .hardware }
        return .engineering
    }

    /// Who to look for: the person who'd manage you, then people senior on that same team. Never recruiters.
    public static func targetRoles(for title: String) -> [String] {
        let t = title.lowercased()
        if t.contains("forward deployed") { return ["Forward Deployed Engineering Manager", "Lead Forward Deployed Engineer", "Senior Forward Deployed Engineer"] }
        if t.contains("data scien") { return ["Data Science Manager", "Data Science Lead", "Senior Data Scientist"] }
        if t.contains("machine learning") || t.contains(" ml ") || t.contains("ai engineer") || t.contains("applied ai") { return ["Machine Learning Engineering Manager", "ML Tech Lead", "Senior Machine Learning Engineer"] }
        if t.contains("frontend") || t.contains("front-end") { return ["Frontend Engineering Manager", "Frontend Lead", "Senior Frontend Engineer"] }
        if t.contains("support engineer") || t.contains("it support") { return ["Support Engineering Manager", "Support Team Lead", "Senior Support Engineer"] }
        switch track(for: title) {
        case .sales:
            return ["Solutions Engineering Manager", "Lead Solutions Engineer", "Senior Solutions Engineer"]
        case .hardware: return ["Hardware Engineering Manager", "Lead Engineer", "Senior Engineer"]
        case .intern, .engineering: return ["Engineering Manager", "Tech Lead", "Senior Software Engineer"]
        }
    }

    /// Guesses how a person relates to the hiring team from their job title.
    public static func relation(forRole role: String) -> String {
        let r = role.lowercased()
        if r.contains("recruit") || r.contains("talent") || r.contains("people") || r.hasPrefix("hr") { return "other" }
        if ["manager", "head of", "director", "vp ", "vice president", "cto", "chief", "founder"].contains(where: r.contains) { return "hiring manager" }
        if ["lead", "principal", "staff"].contains(where: r.contains) { return "team lead" }
        if ["senior", "sr.", "sr ", "engineer", "scientist", "developer"].contains(where: r.contains) { return "senior engineer" }
        return "other"
    }

    /// The city to search in: the first place in the job's location ("SF; San Jose, CA" → "San Francisco").
    public static func city(_ location: String) -> String {
        let first = location.components(separatedBy: CharacterSet(charactersIn: ";·/|")).first ?? location
        let c = (first.components(separatedBy: ",").first ?? first).trimmingCharacters(in: .whitespaces)
        let expand = ["SF": "San Francisco", "NYC": "New York", "NY": "New York", "LA": "Los Angeles"]
        if ["hibrido", "híbrido", "remote", "hybrid", ""].contains(c.lowercased()) { return "" }
        return expand[c] ?? c
    }

    static func enc(_ s: String) -> String { s.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed.subtracting(CharacterSet(charactersIn: "&+=?#"))) ?? s }

    /// LinkedIn people search for one kind of person on the hiring team (current company + team words + city).
    public static func linkedInSearch(company: String, title: String, team: String? = nil, location: String = "", role: String? = nil) -> URL {
        let r = role ?? targetRoles(for: title).first ?? "Engineering Manager"
        let q = [company, team ?? "", r, city(location)].filter { !$0.isEmpty }.joined(separator: " ")
        return URL(string: "https://www.linkedin.com/search/results/people/?keywords=\(enc(q))")!
    }

    public static func googleSearch(company: String, title: String, team: String? = nil, location: String = "") -> URL {
        let roles = targetRoles(for: title).map { "\"\($0)\"" }.joined(separator: " OR ")
        var q = "site:linkedin.com/in \"\(company)\" (\(roles))"
        if let team, !team.isEmpty { q += " \"\(team)\"" }
        let c = city(location)
        if !c.isEmpty { q += " \"\(c)\"" }
        return URL(string: "https://www.google.com/search?q=\(enc(q))")!
    }

    /// The company's own pages about the team (engineering blog, team page, talks).
    public static func teamPageSearch(company: String, team: String?) -> URL {
        let q = "\"\(company)\" \(team.map { "\"\($0)\"" } ?? "engineering") (team OR blog OR \"engineering manager\" OR \"tech lead\") -site:linkedin.com -jobs"
        return URL(string: "https://www.google.com/search?q=\(enc(q))")!
    }

    public static func companySiteSearch(company: String, title: String) -> URL {
        let q = "\(company) careers \"\(title)\""
        return URL(string: "https://www.google.com/search?q=\(enc(q))")!
    }

    public static let patterns = ["first.last", "first", "flast", "firstlast", "first_last", "firstl", "f.last", "last"]

    /// The address for this person under a company's known format ("first.last" → jane.doe@x.com).
    public static func email(name: String, domain: String, pattern: String) -> String? {
        let parts = name.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .replacingOccurrences(of: #"[^a-z ]"#, with: "", options: .regularExpression)
            .split(separator: " ").map(String.init)
        guard let first = parts.first, let last = parts.dropFirst().last, !domain.isEmpty, last.count > 1 else { return nil }
        let local: String
        switch pattern {
        case "first.last": local = "\(first).\(last)"
        case "first": local = first
        case "flast": local = "\(first.prefix(1))\(last)"
        case "firstlast": local = "\(first)\(last)"
        case "first_last": local = "\(first)_\(last)"
        case "firstl": local = "\(first)\(last.prefix(1))"
        case "f.last": local = "\(first.prefix(1)).\(last)"
        case "last": local = last
        default: return nil
        }
        return "\(local)@\(domain)"
    }

    /// Common corporate email patterns, most common first. These are GUESSES.
    public static func guessEmails(name: String, domain: String) -> [String] {
        let parts = name.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .replacingOccurrences(of: #"[^a-z ]"#, with: "", options: .regularExpression)
            .split(separator: " ").map(String.init)
        guard let first = parts.first, let last = parts.dropFirst().last, !domain.isEmpty else { return [] }
        return ["\(first).\(last)", "\(first)", "\(first.prefix(1))\(last)", "\(first)\(last)", "\(first)_\(last)", "\(first)\(last.prefix(1))"]
            .map { "\($0)@\(domain)" }
    }

    public static func fill(_ template: String, first: String, name: String, company: String, title: String, url: String) -> String {
        template.replacingOccurrences(of: "{first}", with: first.isEmpty ? "there" : first)
            .replacingOccurrences(of: "{name}", with: name)
            .replacingOccurrences(of: "{company}", with: company)
            .replacingOccurrences(of: "{title}", with: title)
            .replacingOccurrences(of: "{url}", with: url)
    }

    public static func mailto(to: String, subject: String, body: String) -> URL? {
        var c = URLComponents()
        c.scheme = "mailto"; c.path = to
        c.queryItems = [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)]
        return c.url
    }

    // MARK: hunter.io (optional, needs a free API key in Settings)
    public static func hunterDepartments(for title: String) -> String {
        switch track(for: title) {
        case .sales: return "sales,executive,management"
        case .intern: return "it,management"
        default: return "it,management"
        }
    }

    /// People at the company with emails, filtered to the departments relevant to the role.
    public static func hunterDomainSearch(company: String, domain: String, title: String, apiKey: String) async throws -> [FoundContact] {
        var c = URLComponents(string: "https://api.hunter.io/v2/domain-search")!
        var items = [URLQueryItem(name: "api_key", value: apiKey), URLQueryItem(name: "limit", value: "10"),
                     URLQueryItem(name: "department", value: hunterDepartments(for: title)),
                     URLQueryItem(name: "type", value: "personal")]
        items.append(domain.isEmpty ? URLQueryItem(name: "company", value: company) : URLQueryItem(name: "domain", value: domain))
        c.queryItems = items
        let data = try await HTTP.get(c.url!.absoluteString)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let d = root["data"] as? [String: Any], let emails = d["emails"] as? [[String: Any]] else { return [] }
        return emails.compactMap { e in
            guard let email = e["value"] as? String else { return nil }
            let name = [e["first_name"] as? String, e["last_name"] as? String].compactMap { $0 }.joined(separator: " ")
            return FoundContact(name: name, role: e["position"] as? String ?? "", email: email,
                                linkedin: e["linkedin"] as? String ?? "", confidence: e["confidence"] as? Int)
        }
    }

    /// Verified-ish email for a specific person.
    public static func hunterEmailFinder(name: String, domain: String, company: String, apiKey: String) async throws -> FoundContact? {
        let parts = name.split(separator: " ").map(String.init)
        guard let first = parts.first, let last = parts.dropFirst().last else { return nil }
        var c = URLComponents(string: "https://api.hunter.io/v2/email-finder")!
        c.queryItems = [URLQueryItem(name: "api_key", value: apiKey), URLQueryItem(name: "first_name", value: first),
                        URLQueryItem(name: "last_name", value: last),
                        domain.isEmpty ? URLQueryItem(name: "company", value: company) : URLQueryItem(name: "domain", value: domain)]
        let data = try await HTTP.get(c.url!.absoluteString)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let d = root["data"] as? [String: Any], let email = d["email"] as? String else { return nil }
        return FoundContact(name: name, role: d["position"] as? String ?? "", email: email,
                            linkedin: d["linkedin_url"] as? String ?? "", confidence: d["score"] as? Int)
    }
}
