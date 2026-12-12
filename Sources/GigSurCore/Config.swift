import Foundation

public enum Paths {
    /// ~/Library/Application Support/GigSur (override with GIGSUR_HOME for testing)
    public static var home: URL {
        let url: URL
        if let h = ProcessInfo.processInfo.environment["GIGSUR_HOME"], !h.isEmpty {
            url = URL(fileURLWithPath: h)
        } else {
            url = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent("Library/Application Support/GigSur")
        }
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }
    public static var database: URL { home.appendingPathComponent("gigsur.sqlite") }
    public static var config: URL { home.appendingPathComponent("config.json") }
    /// Shipped list of company job boards (replaced on every install).
    public static var defaultSources: URL { home.appendingPathComponent("sources.default.json") }
    /// Your own additions; never overwritten. Same format as sources.default.json.
    public static var customSources: URL { home.appendingPathComponent("sources.custom.json") }
    public static var log: URL { home.appendingPathComponent("fetch.log") }

    /// The running Gig Sur.app's Contents/Resources folder (works for the app and for the CLI, even through a symlink).
    public static var bundledResources: URL? {
        let exe = (Bundle.main.executableURL ?? URL(fileURLWithPath: CommandLine.arguments[0])).resolvingSymlinksInPath()
        let res = exe.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("Resources")
        return FileManager.default.fileExists(atPath: res.appendingPathComponent("sources.json").path) ? res : nil
    }

    /// Copies the job-source list and AGENTS.md shipped inside the app into the data folder, so a downloaded
    /// app works without install.sh. Only the shipped files are replaced; sources.custom.json is never touched.
    public static func installBundledResources() {
        guard let res = bundledResources else { return }
        for (from, to) in [("sources.json", defaultSources), ("AGENTS.md", home.appendingPathComponent("AGENTS.md"))] {
            let src = res.appendingPathComponent(from)
            guard let new = try? Data(contentsOf: src), (try? Data(contentsOf: to)) != new else { continue }
            try? new.write(to: to, options: .atomic)
        }
    }
}

/// Filters and preferences. Stored as config.json; every key is optional in the file.
public struct Config: Codable, Equatable {
    public static let currentVersion = 5
    public var configVersion: Int
    /// Role categories to keep (RoleFamily raw values).
    public var families: [String]
    /// Keep intern/new-grad list entries that fit no category (e.g. "Real Estate Analyst Intern").
    public var includeOtherEntryLevel: Bool
    /// Regions you want (Region raw values).
    public var regions: [String]
    /// Drop jobs located outside `regions` at fetch time (jobs with unknown location are kept).
    public var onlyMyRegions: Bool
    /// Hide jobs that ask for more years of experience than this.
    public var maxYearsRequired: Int
    /// Plain words: a title containing one is always kept / always dropped.
    public var includeKeywords: [String]
    public var excludeKeywords: [String]
    /// Advanced: regexes (case-insensitive); a title matching any is dropped.
    public var excludeTitle: [String]
    /// Ignore postings older than this when first seen.
    public var maxAgeDays: Int
    /// Default window for counting applications per company (the "limit" period).
    public var limitWindowDays: Int
    /// Search terms used for Workday career sites (they have no full listing API).
    public var workdayQueries: [String]
    /// Optional hunter.io API key for finding real hiring-contact emails.
    public var hunterApiKey: String
    /// Template for the "Email contact" button. Placeholders: {first} {name} {company} {title} {url}
    public var emailSubject: String
    public var emailBody: String
    /// You: used to rate how well each job fits.
    public var profile: Profile

    public var wantedRegions: Set<Region> { Set(regions.compactMap(Region.init(rawValue:))) }
    public var wantedFamilies: Set<RoleFamily> { Set(families.compactMap(RoleFamily.init(rawValue:))) }

    public static let defaultExcludeTitle = [
        #"\b(senior|sr\.?|staff|principal|lead|director|head|vp|vice president|chief|distinguished|expert|architect ii)\b"#,
        #"\b(?<!account )manager\b"#,
        #"\b(ii|iii|iv|level [2-9])\b|(engineer|developer|programmer|scientist|analyst)\s*(2|3|4|5)\b|\b(l[4-9]|e[4-9]|ic[3-9])\b"#,
        #"\b(enterprise|strategic|mid[- ]?market|major|global|named|key|commercial|field|regional|territory|federal)\b.*\b(account (executive|manager)|sales|solutions? (engineer|architect|consultant))"#,
        #"\b(phd|ph\.d|postdoc|post-doc)\b"#,
        #"\b(jef[ea]|responsable|director[a]?|gerente|l[ií]der|coordinador[a]?|s[eé]nior)\b"#,
        #"\b(instalador[a]?|instalaciones|t[eé]cnic[oa](/a)? (de )?(instalaci|mantenimiento|campo)|operari[oa]|electricista|mozo|repartidor)"#,
        #"\b(nurse|physician|driver|technician|mechanic|warehouse|attorney|lawyer|counsel|paralegal|accountant|recruiter|sourcer|veterinar\w*|artist|animator)\b"#,
    ]

    public static let `default` = Config(
        configVersion: currentVersion,
        families: RoleFamily.allCases.filter { $0 != .other && $0 != .sales }.map(\.rawValue),
        includeOtherEntryLevel: false,
        regions: [Region.spain, .netherlands, .bayarea, .newyork].map(\.rawValue),
        onlyMyRegions: true,
        maxYearsRequired: 2,
        includeKeywords: [],
        excludeKeywords: [],
        excludeTitle: defaultExcludeTitle,
        maxAgeDays: 60,
        limitWindowDays: 90,
        workdayQueries: ["intern", "graduate", "new grad", "early career", "entry level", "associate", "junior",
                         "solutions engineer", "sales engineer", "forward deployed", "field application",
                         "customer engineer", "software engineer", "sales development"],
        hunterApiKey: "",
        emailSubject: "{title} application – quick note",
        emailBody: """
        Hi {first},

        I just applied for the {title} role at {company} ({url}) and wanted to reach out directly.

        [One or two lines on why you fit this team.]

        I'd love to chat if you have 15 minutes. My resume is attached.

        Thanks,
        """,
        profile: Profile()
    )

    public init(configVersion: Int, families: [String], includeOtherEntryLevel: Bool, regions: [String], onlyMyRegions: Bool,
                maxYearsRequired: Int, includeKeywords: [String], excludeKeywords: [String], excludeTitle: [String],
                maxAgeDays: Int, limitWindowDays: Int, workdayQueries: [String], hunterApiKey: String,
                emailSubject: String, emailBody: String, profile: Profile) {
        self.configVersion = configVersion; self.families = families; self.includeOtherEntryLevel = includeOtherEntryLevel
        self.regions = regions; self.onlyMyRegions = onlyMyRegions; self.maxYearsRequired = maxYearsRequired
        self.includeKeywords = includeKeywords; self.excludeKeywords = excludeKeywords; self.excludeTitle = excludeTitle
        self.maxAgeDays = maxAgeDays; self.limitWindowDays = limitWindowDays; self.workdayQueries = workdayQueries
        self.hunterApiKey = hunterApiKey; self.emailSubject = emailSubject; self.emailBody = emailBody; self.profile = profile
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Config.default
        configVersion = try c.decodeIfPresent(Int.self, forKey: .configVersion) ?? 1
        families = try c.decodeIfPresent([String].self, forKey: .families) ?? d.families
        includeOtherEntryLevel = try c.decodeIfPresent(Bool.self, forKey: .includeOtherEntryLevel) ?? d.includeOtherEntryLevel
        regions = try c.decodeIfPresent([String].self, forKey: .regions) ?? d.regions
        onlyMyRegions = try c.decodeIfPresent(Bool.self, forKey: .onlyMyRegions) ?? d.onlyMyRegions
        maxYearsRequired = try c.decodeIfPresent(Int.self, forKey: .maxYearsRequired) ?? d.maxYearsRequired
        includeKeywords = try c.decodeIfPresent([String].self, forKey: .includeKeywords) ?? d.includeKeywords
        excludeKeywords = try c.decodeIfPresent([String].self, forKey: .excludeKeywords) ?? d.excludeKeywords
        excludeTitle = try c.decodeIfPresent([String].self, forKey: .excludeTitle) ?? d.excludeTitle
        maxAgeDays = try c.decodeIfPresent(Int.self, forKey: .maxAgeDays) ?? d.maxAgeDays
        limitWindowDays = try c.decodeIfPresent(Int.self, forKey: .limitWindowDays) ?? d.limitWindowDays
        workdayQueries = try c.decodeIfPresent([String].self, forKey: .workdayQueries) ?? d.workdayQueries
        hunterApiKey = try c.decodeIfPresent(String.self, forKey: .hunterApiKey) ?? d.hunterApiKey
        emailSubject = try c.decodeIfPresent(String.self, forKey: .emailSubject) ?? d.emailSubject
        emailBody = try c.decodeIfPresent(String.self, forKey: .emailBody) ?? d.emailBody
        profile = try c.decodeIfPresent(Profile.self, forKey: .profile) ?? d.profile
        if configVersion < Config.currentVersion {
            // Upgrade: new default filters.
            excludeTitle = d.excludeTitle
            workdayQueries = d.workdayQueries
            if maxAgeDays == 30 { maxAgeDays = d.maxAgeDays }
            if configVersion < 5 {
                // v5: technical roles only, Netherlands instead of remote.
                families.removeAll { $0 == RoleFamily.sales.rawValue }
                regions.removeAll { $0 == Region.remote.rawValue }
                if !regions.contains(Region.netherlands.rawValue) { regions.insert(Region.netherlands.rawValue, at: min(1, regions.count)) }
            }
            configVersion = Config.currentVersion
        }
    }

    public static func load() -> Config {
        if let data = try? Data(contentsOf: Paths.config),
           let c = try? JSONDecoder().decode(Config.self, from: data) {
            // Write back upgrades and newly added settings.
            if (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["configVersion"] as? Int != Config.currentVersion
                || (try? JSONSerialization.jsonObject(with: data) as? [String: Any])?["profile"] == nil {
                c.save()
            }
            return c
        }
        let c = Config.default
        c.save()
        return c
    }

    public func save() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        if let data = try? enc.encode(self) { try? data.write(to: Paths.config, options: .atomic) }
    }
}

/// Decides which postings to keep, and classifies them.
public struct JobFilter {
    let exclude: [NSRegularExpression]
    let families: Set<RoleFamily>
    let includeOther: Bool
    let regions: Set<Region>
    let onlyMyRegions: Bool
    let includeWords: [String]
    let excludeWords: [String]

    public init(_ c: Config) {
        exclude = c.excludeTitle.compactMap { try? NSRegularExpression(pattern: $0, options: [.caseInsensitive]) }
        families = c.wantedFamilies
        includeOther = c.includeOtherEntryLevel
        regions = c.wantedRegions
        onlyMyRegions = c.onlyMyRegions
        includeWords = c.includeKeywords.map { $0.lowercased() }.filter { !$0.isEmpty }
        excludeWords = c.excludeKeywords.map { $0.lowercased() }.filter { !$0.isEmpty }
    }

    /// Returns the classification if the job should be kept, nil if not.
    /// `trusted` = from a curated intern/new-grad list.
    public func check(title: String, location: String, trusted: Bool) -> Classification? {
        let t = title.lowercased()
        if excludeWords.contains(where: { t.contains($0) }) { return nil }
        let r = NSRange(title.startIndex..., in: title)
        if exclude.contains(where: { $0.firstMatch(in: title, range: r) != nil }) { return nil }
        let c = Classifier.classify(title: title, location: location)
        let forced = includeWords.contains(where: { t.contains($0) })
        if !forced && !families.contains(c.family) {
            guard trusted && includeOther && c.family == .other else { return nil }
        }
        if onlyMyRegions && !regions.isEmpty && !Region.isUnknown(location) && c.regions.isDisjoint(with: regions) {
            return nil
        }
        return c
    }

    public func accepts(title: String, location: String, trusted: Bool) -> Bool {
        check(title: title, location: location, trusted: trusted) != nil
    }
}

public enum Norm {
    private static let suffixes = [" incorporated", " inc", " llc", " ltd", " limited", " gmbh", " corp", " corporation", " co", " plc", " sa", " ab", " ag", " oy", " bv", " technologies", " labs"]
    public static func company(_ s: String) -> String {
        var t = s.lowercased().replacingOccurrences(of: #"[^a-z0-9 ]"#, with: " ", options: .regularExpression)
        t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
        var changed = true
        while changed {
            changed = false
            for suf in suffixes where t.hasSuffix(suf) && t.count > suf.count + 1 {
                t = String(t.dropLast(suf.count)); changed = true
            }
        }
        return t.replacingOccurrences(of: " ", with: "")
    }
    public static func title(_ s: String) -> String {
        s.lowercased().replacingOccurrences(of: #"[^a-z0-9]+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
    public static func dedupeKey(company: String, title: String) -> String { Norm.company(company) + "|" + Norm.title(title) }

    /// Strip tracking parameters (utm_*, ref=Simplify, etc.) so links go straight to the employer.
    public static func cleanURL(_ s: String) -> String {
        guard var comps = URLComponents(string: s.trimmingCharacters(in: .whitespaces)) else { return s }
        if let items = comps.queryItems {
            let kept = items.filter { item in
                let n = item.name.lowercased()
                if n.hasPrefix("utm_") { return false }
                if ["ref", "source", "src"].contains(n), let v = item.value?.lowercased(),
                   v.contains("simplify") || v.contains("remotive") || v.contains("arbeitnow") { return false }
                return true
            }
            comps.queryItems = kept.isEmpty ? nil : kept
        }
        return comps.string ?? s
    }

    /// Hosts that are job aggregators / recruiters rather than the employer or its own ATS.
    public static let aggregatorHosts = ["remotive.com", "arbeitnow.com", "simplify.jobs", "linkedin.com", "indeed.com",
                                         "glassdoor.com", "ziprecruiter.com", "himalayas.app", "wellfound.com",
                                         "builtin.com", "dice.com", "monster.com", "jobright.ai", "otta.com", "welcometothejungle.com",
                                         "tecnoempleo.com", "getmanfred.com", "landing.jobs", "infojobs.net", "nationalevacaturebank.nl", "indeed.nl"]
    public static func isAggregator(_ url: String) -> Bool {
        guard let host = URL(string: url)?.host?.lowercased() else { return false }
        let parts = host.split(separator: ".")
        let name = parts.count >= 2 ? String(parts[parts.count - 2]) : host
        return aggregatorHosts.contains { host == $0 || host.hasSuffix("." + $0) || $0.hasPrefix(name + ".") }
    }
}
