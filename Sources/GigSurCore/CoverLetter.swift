import Foundation
import CoreText
import CoreGraphics

/// Which reusable body paragraph a job gets.
public enum CoverType: String, CaseIterable, Codable, Identifiable {
    case software, ai, data, customer, systems, games
    public var id: String { rawValue }
    public var label: String {
        switch self {
        case .software: return "Software engineering"
        case .ai: return "AI / ML"
        case .data: return "Data"
        case .customer: return "Customer-facing technical (FDE, solutions, value engineering)"
        case .systems: return "Systems, embedded & audio"
        case .games: return "Games"
        }
    }
    public var short: String {
        switch self {
        case .software: return "Software"
        case .ai: return "AI / ML"
        case .data: return "Data"
        case .customer: return "Customer-facing"
        case .systems: return "Systems"
        case .games: return "Games"
        }
    }

    public static func guess(title: String, family: RoleFamily) -> CoverType {
        let t = title.lowercased()
        if ["embedded", "firmware", "audio", "hardware", "asic", "fpga", "robot", "kernel", "systems engineer", "silicon"].contains(where: t.contains) { return .systems }
        if ["value engineer", "solutions", "forward deployed", "customer", "consult", "implementation", "pre-sales", "presales"].contains(where: t.contains) { return .customer }
        switch family {
        case .ai: return .ai
        case .data: return .data
        case .fde, .solutions, .devrel, .fae, .sales: return .customer
        case .games: return .games
        case .software, .other: return .software
        }
    }
}

/// Your reusable parts. Everything except the per-job opening. Lives in coverletters.json.
/// Placeholders anywhere: {company} {title} {team} {city}
public struct CoverTemplates: Codable, Equatable {
    public var name = ""
    public var greeting = "Dear {name},"
    public var fallbackGreeting = "Dear {company} hiring team,"
    public var bodies: [String: String] = [:]
    public var closing = "I would welcome the chance to discuss how I could contribute to {company}. Thank you for your time and consideration."
    public var signoff = "Kind regards,"
    /// Address the letter to the hiring manager found for the team (high/medium confidence only).
    public var useHiringManagerName = true

    public init() {}

    public static var url: URL { Paths.home.appendingPathComponent("coverletters.json") }
    public static func load() -> CoverTemplates {
        guard let d = try? Data(contentsOf: url), let t = try? JSONDecoder().decode(CoverTemplates.self, from: d) else { return CoverTemplates() }
        return t
    }
    public func save() {
        let e = JSONEncoder(); e.outputFormatting = [.prettyPrinted, .sortedKeys]
        try? e.encode(self).write(to: Self.url, options: .atomic)
    }
    public func body(_ t: CoverType) -> String { bodies[t.rawValue] ?? "" }
}

public struct CoverLetter {
    public var type: CoverType
    public var greeting: String
    public var opening: String
    public var body: String
    public var closing: String
    public var signoff: String
    public var name: String
    public var usLetter: Bool

    public var paragraphs: [String] { [opening, body, closing].filter { !$0.isEmpty } }
    public var text: String {
        ([greeting] + paragraphs + [signoff + "\n" + name]).joined(separator: "\n\n")
    }
    public var missing: [String] {
        var m: [String] = []
        if opening.isEmpty { m.append("opening") }
        if body.isEmpty { m.append("\(type.short) body") }
        return m
    }

    public static func compose(job: Job, store: JobStore, templates t: CoverTemplates) -> CoverLetter {
        let saved = store.coverOpening(jobId: job.id)
        let type = CoverType(rawValue: saved.type) ?? CoverType.guess(title: job.title, family: job.family)
        let team = job.analysis?.team ?? ""
        let city = ContactFinder.city(job.location)
        func fill(_ s: String) -> String {
            s.replacingOccurrences(of: "{company}", with: job.company)
                .replacingOccurrences(of: "{title}", with: job.title)
                .replacingOccurrences(of: "{team}", with: team.isEmpty ? "team" : team)
                .replacingOccurrences(of: "{city}", with: city)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }
        var greeting = fill(t.fallbackGreeting)
        if t.useHiringManagerName,
           let hm = store.teamContacts(for: job).first(where: { $0.relation == "hiring manager" && ["high", "medium"].contains($0.confidence) }),
           hm.name.split(separator: " ").count >= 2, !hm.name.hasSuffix(".") {
            greeting = fill(t.greeting.replacingOccurrences(of: "{name}", with: hm.name))
        }
        return CoverLetter(type: type, greeting: greeting, opening: fill(saved.opening), body: fill(t.body(type)),
                           closing: fill(t.closing), signoff: t.signoff, name: t.name,
                           usLetter: CVSlot.market(for: job) == "us")
    }

    /// Writes "<Name> – Cover Letter – <Company>.pdf" and returns its location.
    public func writePDF(for job: Job) throws -> URL {
        let safe = { (s: String) in s.components(separatedBy: CharacterSet(charactersIn: "/:\\?%*|\"<>")).joined(separator: "-") }
        let dir = Paths.home.appendingPathComponent("CoverLetters").appendingPathComponent(safe(job.id))
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent(safe([name.isEmpty ? nil : name, "Cover Letter", job.company].compactMap { $0 }.joined(separator: " – ")) + ".pdf")

        var box = usLetter ? CGRect(x: 0, y: 0, width: 612, height: 792) : CGRect(x: 0, y: 0, width: 595.28, height: 841.89)
        guard let ctx = CGContext(file as CFURL, mediaBox: &box, nil) else { throw DBError(description: "Can't create PDF") }
        let bodyFont = CTFontCreateWithName("Helvetica" as CFString, 11, nil)
        let nameFont = CTFontCreateWithName("Helvetica-Bold" as CFString, 16, nil)
        let small = CTFontCreateWithName("Helvetica" as CFString, 10, nil)
        var spacing: CGFloat = 3
        var after: CGFloat = 9
        let style = withUnsafeBytes(of: &spacing) { sp in withUnsafeBytes(of: &after) { af in
            [CTParagraphStyleSetting(spec: .lineSpacingAdjustment, valueSize: MemoryLayout<CGFloat>.size, value: sp.baseAddress!),
             CTParagraphStyleSetting(spec: .paragraphSpacing, valueSize: MemoryLayout<CGFloat>.size, value: af.baseAddress!)]
                .withUnsafeBufferPointer { CTParagraphStyleCreate($0.baseAddress!, $0.count) }
        } }
        let black = CGColor(gray: 0, alpha: 1), grey = CGColor(gray: 0.35, alpha: 1)
        let s = NSMutableAttributedString()
        func add(_ text: String, _ font: CTFont, _ color: CGColor = black) {
            s.append(NSAttributedString(string: text, attributes: [
                NSAttributedString.Key(kCTFontAttributeName as String): font,
                NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
                NSAttributedString.Key(kCTParagraphStyleAttributeName as String): style]))
        }
        let df = DateFormatter(); df.dateFormat = "d MMMM yyyy"; df.locale = Locale(identifier: "en_GB")
        if !name.isEmpty { add(name + "\n", nameFont) }
        add(df.string(from: Date()) + "\n\n", small, grey)
        add(greeting + "\n", bodyFont)
        for p in paragraphs { add(p + "\n", bodyFont) }
        add("\n" + signoff + "\n" + name, bodyFont)

        let fs = CTFramesetterCreateWithAttributedString(s)
        let frameRect = box.insetBy(dx: 72, dy: 72)
        var start = 0
        while start < s.length {
            ctx.beginPDFPage(nil)
            let frame = CTFramesetterCreateFrame(fs, CFRange(location: start, length: 0), CGPath(rect: frameRect, transform: nil), nil)
            CTFrameDraw(frame, ctx)
            let visible = CTFrameGetVisibleStringRange(frame)
            ctx.endPDFPage()
            if visible.length == 0 { break }
            start += visible.length
        }
        ctx.closePDF()
        return file
    }
}
