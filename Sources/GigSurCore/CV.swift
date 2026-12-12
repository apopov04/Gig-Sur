import Foundation
import PDFKit

/// Your six CVs: full-time / internship × Spain / Netherlands / US.
public enum CVSlot: String, CaseIterable, Codable, Identifiable {
    case fulltimeES = "fulltime-es", fulltimeNL = "fulltime-nl", fulltimeUS = "fulltime-us"
    case internES = "intern-es", internNL = "intern-nl", internUS = "intern-us"

    public var id: String { rawValue }
    public var isIntern: Bool { rawValue.hasPrefix("intern") }
    /// "es", "nl" or "us"
    public var market: String { String(rawValue.split(separator: "-").last ?? "") }
    public var kindLabel: String { isIntern ? "Internship" : "Full-time" }
    public static func marketLabel(_ m: String) -> String { ["es": "Spain", "nl": "Netherlands", "us": "US"][m] ?? m }
    public var label: String { "\(kindLabel) · \(CVSlot.marketLabel(market))" }
    public static let markets = ["es", "nl", "us"]
    public static func slot(intern: Bool, market: String) -> CVSlot { CVSlot(rawValue: "\(intern ? "intern" : "fulltime")-\(market)")! }

    /// The market a job belongs to.
    public static func market(for job: Job) -> String {
        if job.regions.contains(.spain) { return "es" }
        if job.regions.contains(.netherlands) { return "nl" }
        if job.regions.contains(.bayarea) || job.regions.contains(.newyork) || FitScorer.usRx.has(job.location) { return "us" }
        return "es"
    }

    /// Best CV for a job among the ones you've uploaded: same kind and market, then same kind, then same market.
    public static func best(for job: Job, available: Set<CVSlot>) -> CVSlot? {
        let intern = job.level == .intern
        let m = market(for: job)
        let order = [slot(intern: intern, market: m)]
            + markets.filter { $0 != m }.map { slot(intern: intern, market: $0) }
            + [slot(intern: !intern, market: m)]
            + markets.filter { $0 != m }.map { slot(intern: !intern, market: $0) }
        return order.first { available.contains($0) }
    }
}

public enum CVLibrary {
    public static var dir: URL {
        let u = Paths.home.appendingPathComponent("CVs")
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true)
        return u
    }
    public static func pdfURL(_ s: CVSlot) -> URL { dir.appendingPathComponent("\(s.rawValue).pdf") }
    static func textURL(_ s: CVSlot) -> URL { dir.appendingPathComponent("\(s.rawValue).txt") }

    public static func text(_ s: CVSlot) -> String { (try? String(contentsOf: textURL(s), encoding: .utf8)) ?? "" }

    /// Copies the PDF into the CVs folder and extracts its text. Returns the CV record to store in the profile.
    public static func importPDF(from url: URL, into slot: CVSlot) throws -> CVFile {
        let access = url.startAccessingSecurityScopedResource()
        defer { if access { url.stopAccessingSecurityScopedResource() } }
        guard let doc = PDFDocument(url: url) else { throw DBError(description: "That file isn't a readable PDF.") }
        let dest = pdfURL(slot)
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.copyItem(at: url, to: dest)
        try (doc.string ?? "").write(to: textURL(slot), atomically: true, encoding: .utf8)
        return CVFile(name: url.lastPathComponent, added: Date())
    }

    public static func remove(_ slot: CVSlot) {
        try? FileManager.default.removeItem(at: pdfURL(slot))
        try? FileManager.default.removeItem(at: textURL(slot))
    }

    nonisolated(unsafe) private static var skillCache: (key: Int, value: Set<String>)?
    private static let lock = NSLock()
    static func cachedSkills(key: Int, _ make: () -> Set<String>) -> Set<String> {
        lock.lock(); defer { lock.unlock() }
        if let c = skillCache, c.key == key { return c.value }
        let v = make()
        skillCache = (key, v)
        return v
    }
}
