import Foundation
import SQLite3

private let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

public struct DBError: Error, CustomStringConvertible {
    public let description: String
}

/// One row of a query result. Values are Int64, Double, String or nil.
public struct Row {
    public let values: [String: Any]
    public func string(_ k: String) -> String? {
        switch values[k] {
        case let s as String: return s
        case let i as Int64: return String(i)
        case let d as Double: return String(d)
        default: return nil
        }
    }
    public func str(_ k: String) -> String { string(k) ?? "" }
    public func int(_ k: String) -> Int64? {
        switch values[k] {
        case let i as Int64: return i
        case let d as Double: return Int64(d)
        case let s as String: return Int64(s)
        default: return nil
        }
    }
    public func date(_ k: String) -> Date? { ISO.parse(string(k)) }
}

/// Tiny thread-safe SQLite wrapper (WAL mode, so the app and the CLI can share the file).
public final class Database: @unchecked Sendable {
    private var db: OpaquePointer?
    private let lock = NSRecursiveLock()

    public init(path: String) throws {
        let flags = SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_FULLMUTEX
        guard sqlite3_open_v2(path, &db, flags, nil) == SQLITE_OK else {
            throw DBError(description: "Cannot open database at \(path)")
        }
        sqlite3_busy_timeout(db, 8000)
        try exec("PRAGMA journal_mode=WAL; PRAGMA foreign_keys=ON;")
    }

    deinit { sqlite3_close(db) }

    private var errmsg: String { String(cString: sqlite3_errmsg(db)) }

    public func exec(_ sql: String) throws {
        lock.lock(); defer { lock.unlock() }
        var err: UnsafeMutablePointer<CChar>?
        if sqlite3_exec(db, sql, nil, nil, &err) != SQLITE_OK {
            let msg = err.map { String(cString: $0) } ?? errmsg
            sqlite3_free(err)
            throw DBError(description: msg)
        }
    }

    private func prepare(_ sql: String, _ args: [Any?]) throws -> OpaquePointer {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw DBError(description: "\(errmsg) in: \(sql)")
        }
        for (i, a) in args.enumerated() {
            let idx = Int32(i + 1)
            switch a {
            case nil: sqlite3_bind_null(stmt, idx)
            case let v as Int: sqlite3_bind_int64(stmt, idx, Int64(v))
            case let v as Int64: sqlite3_bind_int64(stmt, idx, v)
            case let v as Bool: sqlite3_bind_int64(stmt, idx, v ? 1 : 0)
            case let v as Double: sqlite3_bind_double(stmt, idx, v)
            case let v as Date: sqlite3_bind_text(stmt, idx, ISO.string(v), -1, SQLITE_TRANSIENT)
            case let v as String: sqlite3_bind_text(stmt, idx, v, -1, SQLITE_TRANSIENT)
            case let v?: sqlite3_bind_text(stmt, idx, "\(v)", -1, SQLITE_TRANSIENT)
            }
        }
        return stmt
    }

    @discardableResult
    public func run(_ sql: String, _ args: Any?...) throws -> Int {
        try runArgs(sql, args)
    }

    @discardableResult
    public func runArgs(_ sql: String, _ args: [Any?]) throws -> Int {
        lock.lock(); defer { lock.unlock() }
        let stmt = try prepare(sql, args)
        defer { sqlite3_finalize(stmt) }
        let rc = sqlite3_step(stmt)
        guard rc == SQLITE_DONE || rc == SQLITE_ROW else { throw DBError(description: "\(errmsg) in: \(sql)") }
        return Int(sqlite3_changes(db))
    }

    public func query(_ sql: String, _ args: Any?...) throws -> [Row] {
        try queryArgs(sql, args)
    }

    public func queryArgs(_ sql: String, _ args: [Any?]) throws -> [Row] {
        lock.lock(); defer { lock.unlock() }
        let stmt = try prepare(sql, args)
        defer { sqlite3_finalize(stmt) }
        var rows: [Row] = []
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_DONE { break }
            guard rc == SQLITE_ROW else { throw DBError(description: "\(errmsg) in: \(sql)") }
            var dict: [String: Any] = [:]
            for c in 0..<sqlite3_column_count(stmt) {
                let name = String(cString: sqlite3_column_name(stmt, c))
                switch sqlite3_column_type(stmt, c) {
                case SQLITE_INTEGER: dict[name] = sqlite3_column_int64(stmt, c)
                case SQLITE_FLOAT: dict[name] = sqlite3_column_double(stmt, c)
                case SQLITE_TEXT: dict[name] = String(cString: sqlite3_column_text(stmt, c))
                default: break
                }
            }
            rows.append(Row(values: dict))
        }
        return rows
    }

    public var lastInsertID: Int64 {
        lock.lock(); defer { lock.unlock() }
        return sqlite3_last_insert_rowid(db)
    }

    public func transaction<T>(_ body: () throws -> T) throws -> T {
        lock.lock(); defer { lock.unlock() }
        try exec("BEGIN IMMEDIATE")
        do {
            let r = try body()
            try exec("COMMIT")
            return r
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }

    /// Changes whenever another connection (e.g. the CLI) commits to the file.
    public func dataVersion() -> Int64 {
        (try? query("PRAGMA data_version").first?.int("data_version")) ?? 0
    }
}

public enum ISO {
    private static let plain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime]; return f
    }()
    private static let frac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f
    }()
    private static func fmt(_ s: String, utc: Bool = true) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        if utc { f.timeZone = TimeZone(identifier: "UTC") }
        f.dateFormat = s
        return f
    }
    private static let fallbacks: [DateFormatter] = [
        fmt("yyyy-MM-dd'T'HH:mm:ss"),
        fmt("yyyy-MM-dd'T'HH:mm:ss.SSS"),
        fmt("yyyy-MM-dd HH:mm:ss"),
        fmt("EEE, dd MMM yyyy HH:mm:ss Z"),
        fmt("yyyy-MM-dd", utc: false),
    ]
    public static func string(_ d: Date) -> String { plain.string(from: d) }
    public static func parse(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        if let d = plain.date(from: s) ?? frac.date(from: s) { return d }
        for f in fallbacks { if let d = f.date(from: s) { return d } }
        return nil
    }
    /// Short day string, e.g. 2026-12-11 (local time).
    public static func day(_ d: Date) -> String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"; return f.string(from: d)
    }
}
