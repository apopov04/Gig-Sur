import Foundation

// MARK: - Role categories

public enum RoleFamily: String, CaseIterable, Codable, Identifiable {
    case fde, software, ai, data, solutions, fae, sales, devrel, games, other
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .fde: return "Forward Deployed"
        case .software: return "Software Eng"
        case .ai: return "AI / ML"
        case .data: return "Data"
        case .solutions: return "Solutions / Sales Eng"
        case .fae: return "Field Apps / Hardware"
        case .sales: return "Sales (non-technical: SDR/BDR/AE)"
        case .devrel: return "DevRel"
        case .games: return "Games"
        case .other: return "Other entry-level"
        }
    }
    /// Checked in this order; first match wins.
    static let ordered: [RoleFamily] = [.fde, .solutions, .fae, .sales, .ai, .data, .games, .devrel, .software]
    var pattern: String {
        switch self {
        case .fde: return #"forward[- ]?deployed|deployment strategist|\bfde\b"#
        case .solutions: return #"solutions? (engineer|architect|consultant|specialist)|sales engineer|pre-?sales|customer engineer|technical account manager|value engineer|technical consultant|implementation (engineer|consultant|specialist)|deployment engineer|integrations? engineer|onboarding engineer|customer success engineer|support engineer|technical support|professional services|preventa|consultor[a]?(/a)? (t[eé]cnic|tecnol[oó]gic|de soluciones|sap|salesforce)|ingenier[oa](/a)? de (soluciones|ventas|preventa)|soporte t[eé]cnico|t[eé]cnic[oa](/a)? de soporte|implantaci[oó]n|arquitect[oa](/a)? de soluciones"#
        case .fae: return #"field applications?|\bfae\b|applications? engineer|hardware|embedded|firmware|electrical engineer|electronics|\basic\b|\bfpga\b|silicon|validation engineer|\brf\b|photonics|robotics|mechatronics|systems engineer|ingenier[oa](/a)? (de )?(aplicaciones|campo|hardware|electr[oó]nic|telecomunicaci)|electr[oó]nica|sistemas embebidos"#
        case .ai: return #"\bai\b|\bml\b|machine learning|\bllm|genai|generative|applied (ai|ml|scientist)|research engineer|data scientist|computer vision|\bnlp\b|deep learning|prompt engineer|inteligencia artificial|\bia\b|cient[ií]fic[oa](/a)? de datos|aprendizaje autom[aá]tico"#
        case .data: return #"data (engineer|analyst|analytics|platform)|analytics engineer|business intelligence|\bbi (engineer|developer|analyst)|analista de datos|ingenier[oa](/a)? de datos"#
        case .games: return #"\bgame|gameplay|engine programmer|tools programmer|graphics (programmer|engineer)|\bunity\b|\bunreal\b"#
        case .devrel: return #"developer (advocate|relations|experience|evangelist)|devrel|technical (writer|evangelist)"#
        case .sales: return #"(?<!technical )\baccount (executive|manager|director|development)|\baccount exec\b|sales (manager|lead|director|consultant)|\bcommercial\b|partnerships? (manager|lead)|sales development|business development rep|\b(sdr|bdr)\b|(associate|junior|graduate|new grad|entry[- ]level|early career) (account executive|sales)|inside sales|account development rep|sales (intern|graduate|trainee|associate)|comercial (junior|t[eé]cnic)|desarrollo de negocio junior|account development|business developer|business development (associate|representative|executive)|partnerships? (associate|representative)|customer success (associate|specialist|representative)|sales (specialist|representative)"#
        case .software: return #"software|backend|back-end|frontend|front-end|full[- ]?stack|\bswe\b|\bsde\b|developer|programmer|platform engineer|mobile engineer|\bios\b|android|web engineer|devops|site reliability|\bsre\b|cloud engineer|infrastructure engineer|security engineer|\bqa\b|test engineer|\bsdet\b|automation engineer|engineer(ing)? intern|graduate engineer|engineer i\b|desarrollador|programador|ingenier[oa](/a)? (de )?software|analista programador|tester|ingenier[oa](/a)? (de )?(sistemas|cloud|devops|qa)"#
        case .other: return #"$^"#
        }
    }
}

public enum Level: String, Codable, CaseIterable {
    case intern, entry, unspecified
    public var label: String {
        switch self {
        case .intern: return "Internship"
        case .entry: return "New grad / Junior"
        case .unspecified: return "Level not stated"
        }
    }
    static let internRx = Rx(#"\bintern(ship)?s?\b|\bco-?op\b|\bstage\b|praktikum|werkstudent|working student|trainee|summer 20\d\d|becari[oa]|pr[aá]cticas|practicas|\bbeca\b|estudiante|apprentice"#)
    static let entryRx = Rx(#"new[- ]?grad|\bgraduate\b|early[- ]career|entry[- ]level|\buniversity\b|\bcampus\b|residency|rotational|\bjunior\b|\bjr\.?\b|\bassociate\b|\b(engineer|developer|analyst|scientist) (i|1)\b|\blevel (1|i)\b|reci[eé]n titulad|sin experiencia|primer empleo"#)
    static func of(_ title: String) -> Level {
        if internRx.has(title) { return .intern }
        if entryRx.has(title) { return .entry }
        return .unspecified
    }
}

// MARK: - Regions

public enum Region: String, CaseIterable, Codable, Identifiable {
    case spain, netherlands, bayarea, newyork, remote
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .spain: return "Spain"
        case .netherlands: return "Netherlands"
        case .bayarea: return "Silicon Valley"
        case .newyork: return "New York"
        case .remote: return "Remote"
        }
    }
    public var icon: String {
        switch self {
        case .spain: return "sun.max"
        case .netherlands: return "wind"
        case .bayarea: return "cpu"
        case .newyork: return "building.2"
        case .remote: return "wifi"
        }
    }
    var rx: Rx {
        switch self {
        case .spain: return Rx(#"(?i:\b(?:spain|españa|espana|madrid|barcelona|valencia|sevill[ae]|m[aá]laga|bilbao|zaragoza|alicante|palma|las palmas|tenerife|granada|murcia|sant cugat|san sebasti[aá]n|donostia|vigo|a coru[nñ]a|valladolid|c[oó]rdoba|pamplona|gij[oó]n|oviedo|santander)\b)|\bES\b"#, caseInsensitive: false)
        case .netherlands: return Rx(#"(?i:\b(?:netherlands|nederland|holland|amsterdam|rotterdam|utrecht|eindhoven|delft|the hague|den haag|'s-gravenhage|leiden|groningen|haarlem|amstelveen|hoofddorp|schiphol|nijmegen|enschede|tilburg|breda|arnhem|veldhoven|zwolle|maastricht|almere|amersfoort|hilversum|den bosch|'s-hertogenbosch|best, nl)\b)|\bNL\b|\bNLD\b"#, caseInsensitive: false)
        case .bayarea: return Rx(#"san francisco|\bsf\b|bay area|silicon valley|palo alto|mountain view|sunnyvale|san jose|santa clara|menlo park|redwood (city|shores)|cupertino|oakland|berkeley|san mateo|foster city|fremont|milpitas|los gatos|burlingame|emeryville|campbell|san carlos|los altos|pleasanton|hayward|san bruno|belmont|south san francisco|newark, ca|livermore|san ramon|walnut creek"#)
        case .newyork: return Rx(#"new york|\bnyc\b|brooklyn|manhattan|\bny\b|jersey city|hoboken|long island city"#)
        case .remote: return Rx(#"remote|anywhere|distributed|work from home|\bwfh\b|telecommute"#)
        }
    }
    public static func of(_ location: String) -> Set<Region> {
        Set(allCases.filter { $0.rx.has(location) })
    }
    /// "6 Locations", "More...", empty → we can't tell where it is.
    public static func isUnknown(_ location: String) -> Bool {
        let l = location.trimmingCharacters(in: .whitespaces)
        return l.isEmpty || l.range(of: #"^\d+ locations?$"#, options: [.regularExpression, .caseInsensitive]) != nil
    }
}

// MARK: - Regex helper

public struct Rx {
    let re: NSRegularExpression?
    public init(_ p: String, caseInsensitive: Bool = true) {
        re = try? NSRegularExpression(pattern: p, options: caseInsensitive ? [.caseInsensitive] : [])
    }
    public func has(_ s: String) -> Bool {
        guard let re else { return false }
        return re.firstMatch(in: s, range: NSRange(s.startIndex..., in: s)) != nil
    }
    func matches(_ s: String) -> [NSTextCheckingResult] {
        re?.matches(in: s, range: NSRange(s.startIndex..., in: s)) ?? []
    }
}

// MARK: - Profile

public struct Project: Codable, Hashable, Identifiable {
    public var id = UUID()
    public var name = ""
    /// Comma-separated tools / technologies.
    public var tech = ""
    public var details = ""
    public init(name: String = "", tech: String = "", details: String = "") { self.name = name; self.tech = tech; self.details = details }
}

public struct CVFile: Codable, Hashable {
    public var name: String
    public var added: Date
    public init(name: String, added: Date) { self.name = name; self.added = added }
}

public struct Profile: Codable, Hashable {
    public var yearsExperience: Double = 0
    public var languages: [String] = ["English"]
    public var skills: [String] = []
    /// none | bachelor | master | phd
    public var education: String = "bachelor"
    public var stillStudying: Bool = false
    public var authorizedEU: Bool = true
    public var authorizedUS: Bool = false
    /// Anything else about you (free text). Skills in it are picked up.
    public var cvText: String = ""
    public var projects: [Project] = []
    /// CV PDFs by slot (CVSlot raw value). The files live in Paths.cvDir.
    public var cvFiles: [String: CVFile] = [:]
    /// Level per language you speak, keyed by lowercased name: A1 A2 B1 B2 C1 C2 Native.
    public var languageLevels: [String: String] = [:]

    public init() {}
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = Profile()
        yearsExperience = try c.decodeIfPresent(Double.self, forKey: .yearsExperience) ?? d.yearsExperience
        languages = try c.decodeIfPresent([String].self, forKey: .languages) ?? d.languages
        skills = try c.decodeIfPresent([String].self, forKey: .skills) ?? d.skills
        education = try c.decodeIfPresent(String.self, forKey: .education) ?? d.education
        stillStudying = try c.decodeIfPresent(Bool.self, forKey: .stillStudying) ?? d.stillStudying
        authorizedEU = try c.decodeIfPresent(Bool.self, forKey: .authorizedEU) ?? d.authorizedEU
        authorizedUS = try c.decodeIfPresent(Bool.self, forKey: .authorizedUS) ?? d.authorizedUS
        cvText = try c.decodeIfPresent(String.self, forKey: .cvText) ?? d.cvText
        projects = try c.decodeIfPresent([Project].self, forKey: .projects) ?? []
        cvFiles = try c.decodeIfPresent([String: CVFile].self, forKey: .cvFiles) ?? [:]
        languageLevels = try c.decodeIfPresent([String: String].self, forKey: .languageLevels) ?? [:]
    }

    /// Skills you listed (plus project tech) — exactly as typed, lowercased.
    public var listedSkills: Set<String> {
        let raw = skills + projects.flatMap { $0.tech.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" }).map(String.init) }
        return Set(raw.map { $0.lowercased().trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty })
    }

    /// Everything we know you can do: listed skills, project tech, and known skills found in
    /// your CVs, project write-ups and notes. Cached, since every job is scored against it.
    public var allSkills: Set<String> {
        var h = Hasher()
        h.combine(skills); h.combine(projects); h.combine(cvText); h.combine(cvFiles)
        return CVLibrary.cachedSkills(key: h.finalize()) {
            var s = listedSkills
            let text = ([cvText] + projects.map { "\($0.name) \($0.tech) \($0.details)" }
                        + cvFiles.keys.compactMap { CVSlot(rawValue: $0).map(CVLibrary.text) }).joined(separator: "\n")
            s.formUnion(SkillVocab.find(in: text))
            return SkillVocab.expand(s)
        }
    }

    /// Skills found in your CVs/projects/notes that you haven't listed yet (suggestions).
    public var suggestedSkills: [String] {
        let plurals: Set<String> = ["microcontrollers", "apis", "llms", "postgres", "node.js"]
        return allSkills.subtracting(listedSkills).subtracting(plurals).sorted()
    }
    /// Languages from `langs` you don't speak.
    public func missingLanguages(_ langs: [String]) -> [String] {
        let spoken = spokenLanguages
        return langs.filter { !spoken.contains($0.lowercased()) }
    }

    /// Your level in a language, or nil if you don't speak it. Listed without a level → B2. English is assumed native.
    public func level(_ language: String) -> LangLevel? {
        let k = language.lowercased().trimmingCharacters(in: .whitespaces)
        if let l = languageLevels[k].flatMap(LangLevel.init(code:)) { return l }
        if k == "english" { return .native }
        return spokenLanguages.contains(k) ? .b2 : nil
    }

    /// Languages a job needs that you don't speak, or need at 2+ levels above yours (these hide the job).
    public func blockingLanguages(_ a: JobAnalysis?) -> [String] {
        guard let a else { return [] }
        return a.languageGroups.filter { g in
            g.allSatisfy { l in
                guard let mine = level(l) else { return true }
                return a.requiredLevel(l).rawValue - mine.rawValue >= 2
            }
        }.map { $0.joined(separator: " or ") }
    }
    var spokenLanguages: Set<String> { Set(languages.map { $0.lowercased().trimmingCharacters(in: .whitespaces) } + ["english"]) }
}

// MARK: - Skills vocabulary

public enum SkillVocab {
    /// Single-token skills matched against the word set; multi-word ones by substring.
    public static let terms: [String] = [
        "python", "java", "javascript", "typescript", "c++", "c#", "golang", "rust", "ruby", "kotlin", "swift", "scala", "php", "r",
        "sql", "postgres", "postgresql", "mysql", "mongodb", "redis", "elasticsearch", "snowflake", "bigquery",
        "react", "node", "node.js", "next.js", "vue", "angular", "django", "flask", "fastapi", "spring", "rails", ".net",
        "aws", "gcp", "azure", "docker", "kubernetes", "terraform", "linux", "git", "ci/cd", "rest", "graphql", "grpc", "kafka",
        "spark", "airflow", "dbt", "pandas", "numpy", "pytorch", "tensorflow", "scikit-learn", "llm", "llms", "rag", "langchain",
        "machine learning", "deep learning", "nlp", "computer vision", "data analysis", "statistics", "tableau", "power bi", "excel",
        "salesforce", "hubspot", "crm", "embedded", "firmware", "rtos", "fpga", "verilog", "vhdl", "matlab", "simulink", "pcb",
        "oscilloscope", "microcontroller", "microcontrollers", "yocto", "embedded linux", "networking", "tcp/ip", "bash",
        "unity", "unreal", "opengl", "vulkan", "directx", "figma", "agile", "scrum", "jira", "saas", "b2b", "api", "apis",
        "cybersecurity", "security", "devops", "microservices", "distributed systems", "cloud", "ros", "robotics", "signal processing",
        "cold calling", "prospecting", "negotiation", "public speaking", "customer-facing", "technical sales", "solution selling",
        "freertos", "zephyr", "stm32", "esp32", "arduino", "raspberry pi", "arm", "cortex-m", "i2c", "spi", "uart", "can bus", "ethernet",
        "ros2", "px4", "kicad", "altium", "labview", "assembly", "qt", "opencv", "cuda", "u-boot", "device drivers", "kernel",
        "bluetooth", "ble", "wifi", "5g", "lte", "iot", "plc", "cad", "solidworks", "c", "embedded c", "debugging", "jtag",
    ]
    /// Knowing the key implies knowing these too.
    static let implies: [String: [String]] = [
        "freertos": ["rtos", "embedded"], "zephyr": ["rtos", "embedded"], "ros2": ["ros", "robotics"], "px4": ["robotics", "embedded"],
        "yocto": ["embedded linux", "linux", "embedded"], "embedded linux": ["linux", "embedded"], "u-boot": ["embedded linux", "embedded"],
        "stm32": ["microcontroller", "microcontrollers", "embedded", "firmware", "arm"], "esp32": ["microcontroller", "microcontrollers", "embedded", "firmware"],
        "arduino": ["microcontroller", "microcontrollers", "embedded"], "cortex-m": ["arm", "embedded"], "embedded c": ["c", "embedded", "firmware"],
        "pytorch": ["machine learning", "deep learning"], "tensorflow": ["machine learning", "deep learning"], "scikit-learn": ["machine learning"],
        "postgresql": ["sql", "postgres"], "postgres": ["sql", "postgresql"], "mysql": ["sql"], "next.js": ["react", "javascript"],
        "react": ["javascript"], "typescript": ["javascript"], "kubernetes": ["docker", "cloud"], "aws": ["cloud"], "gcp": ["cloud"], "azure": ["cloud"],
        "device drivers": ["kernel", "linux"], "kicad": ["pcb"], "altium": ["pcb"], "llms": ["llm"], "langchain": ["llm", "rag"],
    ]
    /// Folds plurals/aliases together so "LLMs" and "LLM" count as the same skill.
    static let aliases: [String: String] = ["llms": "llm", "apis": "api", "microcontrollers": "microcontroller", "postgres": "postgresql",
                                            "node": "node.js", "rest apis": "rest", "rest api": "rest", "golang": "go", "k8s": "kubernetes",
                                            "github": "git", "ai agents": "agents", "agentic": "agents"]
    public static func canonical(_ skills: Set<String>) -> Set<String> {
        Set(skills.map { aliases[$0] ?? $0 })
    }

    /// Adds everything implied by the skills you have.
    public static func expand(_ skills: Set<String>) -> Set<String> {
        var out = skills
        for s in skills { out.formUnion(implies[s] ?? []) }
        return out
    }
    static let single = Set(terms.filter { !$0.contains(" ") })
    public static let known = Set(terms)
    static let multi = terms.filter { $0.contains(" ") }

    public static func words(_ text: String) -> Set<String> {
        let lower = text.lowercased()
        var out = Set<String>()
        for raw in lower.split(whereSeparator: { !($0.isLetter || $0.isNumber || "+#./-".contains($0)) }) {
            var w = String(raw)
            while let l = w.last, ".-/".contains(l) { w.removeLast() }
            if !w.isEmpty { out.insert(w) }
            if w.contains("/") || w.contains("-") {
                for p in w.split(whereSeparator: { "/-".contains($0) }) { out.insert(String(p)) }
            }
        }
        return out
    }

    public static func find(in text: String) -> Set<String> {
        let ws = words(text)
        var found = single.intersection(ws)
        // "r" and "go" are too ambiguous as plain words
        found.remove("r")
        if text.contains("Go ") || text.contains("Go,") || text.contains("(Go)") { found.insert("golang") }
        // "C" and "ARM" only when written as the language / architecture.
        found.remove("c"); found.remove("arm")
        if ["C/C++", " C,", " C ", "(C)", " C/", "C and C++", "Embedded C"].contains(where: text.contains) { found.insert("c") }
        if text.contains("ARM") || text.contains("Arm Cortex") || text.contains("Arm-based") { found.insert("arm") }
        let lower = text.lowercased()
        for m in multi where lower.contains(m) { found.insert(m) }
        if found.contains("postgresql") { found.insert("postgres") }
        if found.contains("node.js") { found.insert("node") }
        if found.contains("llms") { found.insert("llm") }
        if found.contains("apis") { found.insert("api") }
        if found.contains("microcontrollers") { found.insert("microcontroller") }
        return found
    }
}

// MARK: - Text helpers

public enum TextUtil {
    /// Whole-word (or whole-phrase) match, so "go" doesn't match "good" and "c" doesn't match "cloud".
    public static func containsWord(_ haystack: String, _ needle: String) -> Bool {
        var start = haystack.startIndex
        while let r = haystack.range(of: needle, range: start..<haystack.endIndex) {
            let before = r.lowerBound == haystack.startIndex ? nil : haystack[haystack.index(before: r.lowerBound)]
            let after = r.upperBound == haystack.endIndex ? nil : haystack[r.upperBound]
            let isWord: (Character?) -> Bool = { c in c.map { $0.isLetter || $0.isNumber } ?? false }
            if !isWord(before) && !isWord(after) { return true }
            start = r.upperBound
        }
        return false
    }

    static let entities: [String: String] = ["&amp;": "&", "&lt;": "<", "&gt;": ">", "&quot;": "\"", "&#39;": "'", "&apos;": "'",
                                             "&nbsp;": " ", "&rsquo;": "’", "&lsquo;": "‘", "&rdquo;": "”", "&ldquo;": "“",
                                             "&ndash;": "–", "&mdash;": "—", "&hellip;": "…", "&bull;": "•", "&euro;": "€"]
    public static func decodeEntities(_ s: String) -> String {
        guard s.contains("&") else { return s }
        var t = s
        for (k, v) in entities { t = t.replacingOccurrences(of: k, with: v) }
        // numeric entities
        if t.contains("&#"), let re = try? NSRegularExpression(pattern: #"&#(x?[0-9a-fA-F]+);"#) {
            let ns = t as NSString
            var out = ""
            var last = 0
            for m in re.matches(in: t, range: NSRange(location: 0, length: ns.length)) {
                out += ns.substring(with: NSRange(location: last, length: m.range.location - last))
                let code = ns.substring(with: m.range(at: 1))
                let n = code.hasPrefix("x") ? UInt32(code.dropFirst(), radix: 16) : UInt32(code)
                out += n.flatMap { Unicode.Scalar($0) }.map { String(Character($0)) } ?? ""
                last = m.range.location + m.range.length
            }
            out += ns.substring(from: last)
            t = out
        }
        return t
    }

    /// HTML → readable plain text with bullets and line breaks kept.
    public static func htmlToText(_ html: String) -> String {
        var s = html
        if s.contains("&lt;") { s = decodeEntities(s) }  // Greenhouse double-escapes
        s = s.replacingOccurrences(of: #"(?is)<(script|style)[^>]*>.*?</\1>"#, with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?i)<li[^>]*>"#, with: "\n• ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"(?i)<br\s*/?>|</p>|</div>|</h[1-6]>|</ul>|</ol>|<h[1-6][^>]*>"#, with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: #"<[^>]+>"#, with: "", options: .regularExpression)
        s = decodeEntities(s)
        s = s.replacingOccurrences(of: #"[ \t\u{00a0}]+"#, with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\n\s*\n\s*(\n\s*)+"#, with: "\n\n", options: .regularExpression)
        return s.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Job analysis

public struct JobAnalysis: Codable, Hashable {
    public var yearsMin: Int?
    public var languages: [String] = []         // required non-English languages (capitalized)
    public var degree: String?                    // "Bachelor's", "Master's", "PhD"
    public var noSponsorship = false
    public var clearance = false
    public var requirements: [String] = []
    public var skills: [String] = []              // vocab skills mentioned in the posting
    public var hasDescription = false
    public var languageLevels: [String: String]?  // required level per language, e.g. ["Spanish": "C1"]
    public var languageAlternatives: [[String]]?  // any one of these will do, e.g. [["French", "Spanish"]]
    /// Each requirement: a single language, or a group where any one will do.
    public var languageGroups: [[String]] {
        let alts = languageAlternatives ?? []
        return alts + languages.filter { l in !alts.contains { $0.contains(l) } }.map { [$0] }
    }
    public func requiredLevel(_ lang: String) -> LangLevel { languageLevels?[lang].flatMap(LangLevel.init(code:)) ?? .b2 }
    public var team: String?                      // the hiring team, e.g. "Identity and Access Management"
    public var reportsTo: String?                 // e.g. "Head of Partnerships"
}

/// Works out which team is hiring and who the role reports to, so contacts can be found on that exact team.
public enum TeamFinder {
    static let noise = try! NSRegularExpression(pattern: #"(?i)^(summer|fall|winter|spring|20\d\d|intern|internship|co-?op|new grad|early career|graduate|junior|senior|sr\.?|staff|principal|lead|i{1,3}|iv|remote|hybrid|hibrido|h[ií]brido|full[- ]time|part[- ]time|multiple teams?|bs|ms|bs/ms|ms/phd|bs/ms/phd|phd|hq|java|python|c\+\+|go|rust|\d+ months?|they/she/he|m/f/d|m/w/d|f/m/x|all genders|parental leave cover|.*\b(?:ca|ny|usa|spain|madrid|barcelona|valencia|amsterdam|rotterdam|netherlands|san francisco|new york|nyc|sf)\b.*)\b"#)
    static let roleWords = ["engineer", "developer", "intern", "scientist", "analyst", "designer", "specialist", "architect", "manager", "programmer", "researcher", "ingeniero", "desarrollador", "consultant", "operator"]

    /// The team named in a job title: "Software Engineer, Identity and Access Management" → "Identity and Access Management".
    public static func team(title: String, description: String) -> String? {
        let clean = title.replacingOccurrences(of: #"\[[^\]]*\]"#, with: "", options: .regularExpression)
        var parts = clean.components(separatedBy: CharacterSet(charactersIn: ",|(–—")).flatMap { $0.components(separatedBy: " - ") }
            .map { $0.trimmingCharacters(in: CharacterSet(charactersIn: " )-")) }.filter { !$0.isEmpty }
        if parts.count > 1 {
            parts.removeFirst()
            if let t = parts.first(where: { $0.lowercased().hasSuffix(" team") }) { return String(t.dropLast(5)) }
            for p in parts where p.count >= 3 && p.count <= 60 {
                let ns = p as NSString
                if noise.firstMatch(in: p, range: NSRange(location: 0, length: ns.length)) != nil { continue }
                if roleWords.contains(where: { p.lowercased().hasSuffix($0) }) { continue }
                return p
            }
        }
        // "join our Payments team", "part of the Core ML team"
        let rx = try! NSRegularExpression(pattern: #"(?:join(?:ing)?|part of|member of|on) (?:the|our) ((?:[A-Z][\w&/+.-]*\s?){1,5}?)\s?(?:team|group|squad|org)\b"#)
        let ns = description as NSString
        for m in rx.matches(in: description, range: NSRange(location: 0, length: min(ns.length, 6000))) {
            let t = ns.substring(with: m.range(at: 1)).trimmingCharacters(in: .whitespaces)
            if t.count >= 2, !["The", "Our", "A", "This"].contains(t) { return t }
        }
        return nil
    }

    /// The title without seasons, levels or locations, so two postings for the same role compare equal.
    public static func baseTitle(_ t: String) -> String {
        var s = t.lowercased()
        s = s.replacingOccurrences(of: #"\[[^\]]*\]|\([^)]*\)"#, with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: #"\b(summer|fall|winter|spring|20\d\d|internship|co-?op)\b"#, with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "engineering", with: "engineer").replacingOccurrences(of: "development", with: "developer")
        s = s.components(separatedBy: CharacterSet(charactersIn: ",|–—")).first ?? s
        s = s.replacingOccurrences(of: #"\s-\s*$|\s-\s.*$"#, with: "", options: .regularExpression)
        return s.split(whereSeparator: { !$0.isLetter }).joined(separator: " ")
    }

    /// "You'll report to the Head of Partnerships" → "Head of Partnerships".
    public static func reportsTo(description: String) -> String? {
        let rx = try! NSRegularExpression(pattern: #"\breport(?:s|ing)? (?:directly )?(?:in)?to (?:the |our |a |an |one of our )?((?:[A-Z][\w&/+-]*|of|and|for|the|&)(?:\s(?:[A-Z][\w&/+-]*|of|and|for|the|&)){0,7})"#)
        let ns = description as NSString
        guard let m = rx.firstMatch(in: description, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var t = ns.substring(with: m.range(at: 1))
        while let last = t.split(separator: " ").last, ["of", "and", "for", "the", "&"].contains(String(last)) {
            t = t.split(separator: " ").dropLast().joined(separator: " ")
        }
        return t.count >= 3 ? t : nil
    }
}

/// CEFR level. Native counts as above C2.
public enum LangLevel: Int, CaseIterable, Identifiable, Comparable {
    case a1 = 1, a2, b1, b2, c1, c2, native
    public var id: Int { rawValue }
    public var code: String { self == .native ? "Native" : String(describing: self).uppercased() }
    public init?(code: String) {
        let c = code.trimmingCharacters(in: .whitespaces).lowercased()
        if c == "native" || c == "mother tongue" { self = .native; return }
        guard let l = LangLevel.allCases.first(where: { String(describing: $0) == c }) else { return nil }
        self = l
    }
    public var label: String {
        switch self {
        case .a1: return "A1 · Beginner"
        case .a2: return "A2 · Elementary"
        case .b1: return "B1 · Intermediate"
        case .b2: return "B2 · Upper intermediate"
        case .c1: return "C1 · Advanced / fluent"
        case .c2: return "C2 · Proficient"
        case .native: return "Native"
        }
    }
    public static func < (a: LangLevel, b: LangLevel) -> Bool { a.rawValue < b.rawValue }
}

public enum Analyzer {
    /// The level a posting asks for, read from the words around the language. Default when it's simply required: B2.
    static let levelWords: [(LangLevel, Rx)] = [
        (.c2, Rx(#"\bc2\b|\bnative\b|mother tongue|bilingual|nativo|lengua materna|moedertaal|near[- ]native"#)),
        (.c1, Rx(#"\bc1\b|fluen\w*|fluid[oa]|excellent|full professional|advanced|avanzado|nivel alto|vloeiend|uitstekend"#)),
        (.b1, Rx(#"\bb1\b|conversational|intermediate|basic|b[aá]sico|nivel medio|\ba2\b"#)),
        (.b2, Rx(#"\bb2\b|professional working|business[- ]level|good command|proficien\w*|working (knowledge|proficiency)|goed"#)),
    ]
    /// Words that make a language optional when they're in the same sentence.
    static let plusRx = Rx(#"\ba plus\b|is a plus|nice[- ]to[- ]have|\bbonus\b|advantage|\bpreferred\b|preferably|desirable|would be (great|nice|helpful)|valorable|se valora|valorar[aá]|pluspunt|een pr[eé]|is welcome|appreciated"#)

    /// The languages a posting needs (besides English), and groups where any one will do ("French or Spanish").
    public static func requiredLanguages(title: String, description: String) -> ([String], [[String]]) {
        var langs: [String] = []
        let titleLower = title.lowercased()
        let descLower = description.lowercased()
        let sentences = description.components(separatedBy: CharacterSet(charactersIn: ".\n•;!?"))
        for (l, near) in langRx {
            let ll = l.lowercased()
            if titleLower.contains(ll) { langs.append(l); continue }
            guard descLower.contains(ll), near.has(description) else { continue }
            // Only "a plus" everywhere it's mentioned → not required.
            let mentions = sentences.filter { TextUtil.containsWord($0.lowercased(), ll) }
            if !mentions.isEmpty && mentions.allSatisfy({ plusRx.has($0.lowercased()) }) { continue }
            langs.append(l)
        }
        if let dl = dominantLanguage(description), !langs.contains(dl) { langs.append(dl) }
        // "French or Spanish", "French and/or Spanish", "French/Spanish"
        var groups: [[String]] = []
        for (i, x) in langs.enumerated() {
            for y in langs[(i + 1)...] {
                let p = "\\b(\(x)\\s*(,|/|\\bor\\b|\\band/or\\b)\\s*\(y)|\(y)\\s*(,|/|\\bor\\b|\\band/or\\b)\\s*\(x))\\b"
                guard let rx = try? NSRegularExpression(pattern: p, options: .caseInsensitive),
                      rx.firstMatch(in: description, range: NSRange(location: 0, length: (description as NSString).length)) != nil else { continue }
                if let gi = groups.firstIndex(where: { $0.contains(x) || $0.contains(y) }) {
                    for z in [x, y] where !groups[gi].contains(z) { groups[gi].append(z) }
                } else { groups.append([x, y]) }
            }
        }
        return (langs, groups)
    }

    public static func requiredLevels(_ langs: [String], title: String, description: String) -> [String: String] {
        var out: [String: String] = [:]
        let text = (title + "\n" + description) as NSString
        for l in langs {
            var found: LangLevel?
            let rx = try! NSRegularExpression(pattern: "\\b" + l + "\\b", options: .caseInsensitive)
            for m in rx.matches(in: text as String, range: NSRange(location: 0, length: text.length)).prefix(6) {
                let start = max(0, m.range.location - 70), end = min(text.length, m.range.location + m.range.length + 70)
                let ctx = text.substring(with: NSRange(location: start, length: end - start)).lowercased()
                for (lvl, w) in levelWords where w.has(ctx) {
                    if found == nil || lvl > found! { found = lvl }
                    break
                }
            }
            out[l] = (found ?? .b2).code
        }
        return out
    }

    static let languageNames = ["French", "German", "Spanish", "Italian", "Portuguese", "Dutch", "Japanese", "Mandarin", "Chinese",
                                "Cantonese", "Korean", "Arabic", "Polish", "Swedish", "Danish", "Norwegian", "Finnish", "Turkish",
                                "Russian", "Hebrew", "Hindi", "Czech", "Greek", "Romanian", "Hungarian", "Ukrainian", "Catalan",
                                "Vietnamese", "Thai", "Indonesian", "Bulgarian", "Slovak", "Croatian", "Serbian"]
    static let langRx: [(String, Rx)] = languageNames.map { l in
        let ll = l.lowercased()
        return (l, Rx(#"(fluen\w*|native|proficien\w*|business[- ]level|professional (working )?(level|proficiency)|written and (spoken|verbal)|bilingual|\bc1\b|\bc2\b|speak\w*|command of)\W+(?:[\w,/&]+\W+){0,5}\#(ll)\b|\b\#(ll)\W+(?:[\w,/&()]+\W+){0,4}(fluen\w*|native|speaker|is (a )?(must|required)|required|proficien\w*|\(c1|\(c2|c1\b|c2\b|level)"#))
    }
    static let phdRx = Rx(#"\bph\.?d\b|doctorate"#)
    static let phdReqRx = Rx(#"(require|must|minimum)[^.]{0,60}ph\.?d|ph\.?d[^.]{0,40}(required|is a must)"#)
    static let mastersRx = Rx(#"(require|must|minimum)[^.]{0,60}(master'?s|m\.?s\.? degree|msc)"#)
    static let bachelorRx = Rx(#"bachelor'?s|\bb\.?s\.?c?\b|\bbsc\b|degree in|university degree|grado"#)
    static let numberWords = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "ten": 10,
                              "uno": 1, "dos": 2, "tres": 3, "cuatro": 4, "cinco": 5]
    static let yearsRx = Rx(#"(\d{1,2}|one|two|three|four|five|six|seven|eight|ten|uno|dos|tres|cuatro|cinco)\s*\+?\s*(?:(?:-|–|to|a)\s*\d{1,2}\s*\+?\s*)?(?:years?|yrs?|años)"#)
    static let expRx = Rx(#"experience|experiencia|exp\.|working|work|industry|professional|in (a|an) |of (hands|building|developing|software|sales)"#)
    static let noSponsorRx = Rx(#"(not|unable to|cannot|can't|won't|will not|does not|do not)\s+(be able to\s+)?(offer|provide|sponsor|support)[^.]{0,30}(sponsor|visa)|without (the need for )?(visa )?sponsorship|no (visa )?sponsorship|must (be|have) (legally )?(authorized|eligible) to work|u\.?s\.? citizen(ship)? (is )?required|must be a u\.?s\.? citizen|green card"#)
    static let clearanceRx = Rx(#"security clearance|ts/sci|top secret|secret clearance|clearance (is )?required|active clearance"#)
    static let headingRx = Rx(#"^(minimum |basic |preferred |key )?(requirements|qualifications|what you('ll)? (need|bring)|what we('re)? look(ing)? for|who you are|you (have|bring|might be|are)|must[- ]haves?|about you|your profile|skills|experience|ideal candidate|requisitos|perfil|qué buscamos|lo que buscamos)\b"#)

    public static func analyze(title: String, description: String) -> JobAnalysis {
        var a = JobAnalysis()
        a.hasDescription = description.count > 200
        let full = title + "\n" + description

        // Years of experience: smallest number near the word "experience".
        var years: [Int] = []
        let ns = description as NSString
        for m in yearsRx.matches(description) {
            let numStr = ns.substring(with: m.range(at: 1)).lowercased()
            guard let n = Int(numStr) ?? numberWords[numStr], n <= 15 else { continue }
            let start = max(0, m.range.location - 60)
            let end = min(ns.length, m.range.location + m.range.length + 70)
            let ctx = ns.substring(with: NSRange(location: start, length: end - start)).lowercased()
            if ctx.contains("experience") || ctx.contains("experiencia") || expRx.has(ctx) {
                if ctx.contains("company") && ctx.contains("founded") { continue }
                years.append(n)
            }
        }
        a.yearsMin = years.min()

        // Required languages (beyond English).
        let (langs, alts) = requiredLanguages(title: title, description: description)
        a.languages = langs
        a.languageAlternatives = alts.isEmpty ? nil : alts

        if phdRx.has(full) && phdReqRx.has(full) { a.degree = "PhD" }
        else if mastersRx.has(full) { a.degree = "Master's" }
        else if bachelorRx.has(full) { a.degree = "Bachelor's" }

        a.noSponsorship = noSponsorRx.has(description)
        a.clearance = clearanceRx.has(full)
        a.requirements = requirements(description)
        a.skills = Array(SkillVocab.find(in: full)).sorted()
        a.languageLevels = Analyzer.requiredLevels(a.languages, title: title, description: description)
        a.team = TeamFinder.team(title: title, description: description)
        a.reportsTo = TeamFinder.reportsTo(description: description)
        return a
    }

    /// If the posting itself is written in another language, you need that language.
    static func dominantLanguage(_ text: String) -> String? {
        guard text.count > 300 else { return nil }
        let w = text.lowercased().split(whereSeparator: { !$0.isLetter }).prefix(400)
        let sets: [(String, Set<String>)] = [
            ("English", ["the", "and", "you", "with", "for", "our", "will", "are", "your", "to"]),
            ("German", ["und", "die", "der", "mit", "für", "wir", "sie", "du", "bei", "das"]),
            ("French", ["et", "les", "des", "vous", "pour", "nous", "une", "avec", "dans", "le"]),
            ("Spanish", ["y", "los", "las", "para", "con", "una", "del", "nuestro", "el", "en"]),
            ("Dutch", ["en", "het", "van", "een", "voor", "wij", "je", "met", "zijn", "de"]),
            ("Italian", ["e", "il", "per", "con", "una", "della", "che", "di", "gli", "sono"]),
            ("Portuguese", ["e", "os", "para", "com", "uma", "do", "da", "você", "não", "em"]),
        ]
        var best = ("English", 0)
        var english = 0
        for (lang, s) in sets {
            let n = w.filter { s.contains(String($0)) }.count
            if lang == "English" { english = n }
            if n > best.1 { best = (lang, n) }
        }
        return best.0 != "English" && best.1 > english + 5 ? best.0 : nil
    }

    static func requirements(_ text: String) -> [String] {
        let lines = text.components(separatedBy: "\n").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        var out: [String] = []
        var inSection = false
        for line in lines {
            let isBullet = line.hasPrefix("•") || line.hasPrefix("-") || line.hasPrefix("*") || line.hasPrefix("·")
            let clean = line.trimmingCharacters(in: CharacterSet(charactersIn: "•-*· "))
            if !isBullet && clean.count < 70 && headingRx.has(clean) { inSection = true; continue }
            if inSection {
                if isBullet || clean.count > 25 {
                    if clean.count >= 8 { out.append(String(clean.prefix(220))) }
                    if out.count >= 10 { break }
                } else if !isBullet && clean.count < 60 && !out.isEmpty {
                    inSection = false  // next heading
                }
            }
        }
        if out.isEmpty {
            let keyRx = Rx(#"experience|degree|knowledge|proficien|familiar|fluent|ability to|understanding of|years"#)
            out = lines.filter { ($0.hasPrefix("•") || $0.hasPrefix("-")) && keyRx.has($0) }
                .map { String($0.trimmingCharacters(in: CharacterSet(charactersIn: "•-*· ")).prefix(220)) }
                .prefix(8).map { $0 }
        }
        return out
    }
}

// MARK: - Fit

public enum FitLabel: String, CaseIterable, Codable, Identifiable {
    case terrible, poor, okay, good, excellent
    public var id: String { rawValue }
    public var label: String { rawValue.capitalized }
    public var rank: Int { FitLabel.allCases.firstIndex(of: self)! }
    public static func from(score: Int) -> FitLabel {
        switch score {
        case 80...: return .excellent
        case 65..<80: return .good
        case 50..<65: return .okay
        case 35..<50: return .poor
        default: return .terrible
        }
    }
}

public struct Fit: Codable, Hashable {
    public var score: Int
    public var label: FitLabel
    public var reasons: [String]   // "+ ..." good, "- ..." bad, "· ..." neutral
}

public enum FitScorer {
    static let usRx = Rx(#"united states|\busa?\b|, (ca|ny|wa|tx|ma)\b"#)
    static let euRx = Rx(#"europe|emea|germany|france|netherlands|ireland|portugal|italy|uk\b|united kingdom|london|berlin|paris|amsterdam|dublin|lisbon"#)
    public static func score(title: String, location: String, family: RoleFamily, level: Level, regions: Set<Region>,
                             analysis a: JobAnalysis, profile p: Profile, wantedRegions: Set<Region>) -> Fit {
        var s = 45
        var r: [String] = []
        let mine = p.yearsExperience

        switch level {
        case .intern:
            if p.stillStudying || mine < 1 { s += 12; r.append("+ Internship — matches where you are") }
            else { s += 2; r.append("· Internship (usually needs you to be a student)") }
            if !p.stillStudying { s -= 6; r.append("- Most internships require current enrollment") }
        case .entry:
            s += 8; r.append("+ Entry-level / new-grad role")
        case .unspecified:
            break
        }

        if let y = a.yearsMin {
            let gap = Double(y) - mine
            if gap <= 0 { s += 6; r.append("+ Needs \(y)+ yrs — you have \(formatYears(mine))") }
            else if gap <= 1 { s -= 4; r.append("· Needs \(y)+ yrs — a stretch (you have \(formatYears(mine)))") }
            else { s -= 20 + Int(min(gap - 2, 4) * 6); r.append("- Needs \(y)+ yrs — you have \(formatYears(mine))") }
        } else if level == .unspecified && a.hasDescription {
            r.append("· No years of experience stated")
        }

        for g in a.languageGroups {
            // For "X or Y", judge by the one you're closest on.
            let l = g.min { x, y in
                let gx = p.level(x).map { a.requiredLevel(x).rawValue - $0.rawValue } ?? 99
                let gy = p.level(y).map { a.requiredLevel(y).rawValue - $0.rawValue } ?? 99
                return gx < gy
            } ?? g[0]
            let need = a.requiredLevel(l)
            guard let mine = p.level(l) else { s -= 40; r.append("- Requires \(g.joined(separator: " or ")) (\(need.code))"); continue }
            switch need.rawValue - mine.rawValue {
            case ...0: s += 4; r.append("+ Wants \(l) \(need.code) — you're \(mine.code)")
            case 1: s -= 8; r.append("· Wants \(l) \(need.code) — a stretch (you're \(mine.code))")
            default: s -= 30; r.append("- Needs \(l) \(need.code) — you're \(mine.code)")
            }
        }

        let mySkills = SkillVocab.canonical(p.allSkills)
        // Your own skills that aren't in the built-in vocabulary: look for them in the requirements.
        let custom = mySkills.filter { !SkillVocab.known.contains($0) && $0.count >= 2 }
        let reqText = (a.requirements.joined(separator: " ") + " " + title).lowercased()
        let customHits = custom.filter { TextUtil.containsWord(reqText, $0) }
        if !mySkills.isEmpty && !(a.skills.isEmpty && customHits.isEmpty) {
            let generic: Set<String> = ["api", "saas", "b2b", "cloud", "agile", "git", "rest", "security", "scrum", "jira", "excel"]
            let jobSkills = SkillVocab.canonical(Set(a.skills).union(customHits))
            let hit = jobSkills.intersection(mySkills)
            let miss = jobSkills.subtracting(mySkills).subtracting(generic)
            // Share of the job's (non-generic) skills you have; small lists count as at least 4 so one match isn't "100%".
            let wanted = jobSkills.subtracting(generic)
            let denom = Double(max(wanted.count, 4))
            s += Int((28 * Double(hit.subtracting(generic).count) / denom).rounded()) + min(hit.intersection(generic).count, 2)
            if miss.count > hit.count { s -= min((miss.count - hit.count) * 2, 10) }
            if !hit.isEmpty { r.append("+ You have: " + hit.sorted().prefix(8).joined(separator: ", ")) }
            if !miss.isEmpty { r.append("- You don't list: " + miss.sorted().prefix(8).joined(separator: ", ")) }
        } else if mySkills.isEmpty {
            r.append("· Add your CVs, skills and projects in My Profile for a better match")
        }

        switch family {
        case .sales: s -= 15; r.append("- Non-technical sales role")
        case .fde, .software, .ai, .data, .fae, .solutions: s += 3
        default: break
        }

        if !wantedRegions.isEmpty {
            if !regions.intersection(wantedRegions).isEmpty {
                s += 5; r.append("+ In \(regions.intersection(wantedRegions).map(\.label).sorted().joined(separator: ", "))")
            } else if !Region.isUnknown(location) {
                s -= 8; r.append("- Outside your regions")
            }
        }

        let inUS = regions.contains(.bayarea) || regions.contains(.newyork) || usRx.has(location)
        let inEU = regions.contains(.spain) || regions.contains(.netherlands) || euRx.has(location)
        if inUS && !p.authorizedUS {
            if a.noSponsorship || a.clearance { s -= 35; r.append("- US role, no visa sponsorship") }
            else { s -= 6; r.append("· US role — you'd need sponsorship") }
        }
        if inEU && !p.authorizedEU { s -= 10; r.append("· EU role — you'd need a work permit") }
        if a.clearance { s -= 25; r.append("- Security clearance required") }

        if let d = a.degree {
            let order = ["none": 0, "bachelor": 1, "master": 2, "phd": 3]
            let need = d == "PhD" ? 3 : d == "Master's" ? 2 : 1
            if (order[p.education] ?? 1) < need { s -= 10; r.append("- Requires a \(d)") }
        }

        if !a.hasDescription { r.append("· Based on the title only (no description yet)") }
        let clamped = max(0, min(100, s))
        return Fit(score: clamped, label: FitLabel.from(score: clamped), reasons: r)
    }

    static func formatYears(_ y: Double) -> String {
        y == 0 ? "none" : (y == y.rounded() ? "\(Int(y))" : String(format: "%.1f", y))
    }
}

// MARK: - Classification at ingest

public struct Classification {
    public var family: RoleFamily
    public var level: Level
    public var regions: Set<Region>
}

public enum Classifier {
    static let compiled: [(RoleFamily, Rx)] = RoleFamily.ordered.map { ($0, Rx($0.pattern)) }

    public static func family(_ title: String) -> RoleFamily? {
        compiled.first { $0.1.has(title) }?.0
    }

    public static func classify(title: String, location: String) -> Classification {
        Classification(family: family(title) ?? .other, level: Level.of(title), regions: Region.of(location))
    }
}
