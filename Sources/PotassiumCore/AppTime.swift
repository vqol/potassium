import Foundation
#if canImport(SQLite3)
import SQLite3
#endif

/// How long each app was in front, by day and by hour.
public struct AppTime: Codable, Equatable, Sendable {
    public struct Day: Codable, Equatable, Sendable {
        public var apps: [String: Double] = [:]
        public var hours = [Double](repeating: 0, count: 24)
        public init() {}
        public var total: Double { hours.reduce(0, +) }
    }
    public var days: [String: Day] = [:]
    public init() {}

    public static func key(_ d: Date, _ c: Calendar = .current) -> String { let p = c.dateComponents([.year, .month, .day], from: d); return String(format: "%04d-%02d-%02d", p.year ?? 0, p.month ?? 0, p.day ?? 0) }

    /// Splits a stretch at every hour, so midnight lands on the right day.
    public mutating func add(_ app: String, from: Date, to: Date, _ c: Calendar = .current) {
        var at = from
        while at < to {
            let next = min(c.dateInterval(of: .hour, for: at)?.end ?? to, to), s = next.timeIntervalSince(at)
            guard s > 0 else { return }
            days[Self.key(at, c), default: Day()].apps[app, default: 0] += s
            days[Self.key(at, c), default: Day()].hours[min(max(c.component(.hour, from: at), 0), 23)] += s
            at = next
        }
    }
    public mutating func trim(keep: Int = 60) { for k in days.keys.sorted().dropLast(keep) { days[k] = nil } }

    #if canImport(SQLite3)
    /// Apple's own record. Nil when macOS won't let us read it.
    public static func apple(_ path: String, since: Date, _ c: Calendar = .current) -> AppTime? {
        var db: OpaquePointer?, q: OpaquePointer?
        defer { sqlite3_finalize(q); sqlite3_close(db) }
        guard sqlite3_open_v2(path, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
              sqlite3_prepare_v2(db, "SELECT ZVALUESTRING, ZSTARTDATE, ZENDDATE FROM ZOBJECT WHERE ZSTREAMNAME = '/app/usage' AND ZENDDATE > ? ORDER BY ZSTARTDATE", -1, &q, nil) == SQLITE_OK else { return nil }
        sqlite3_bind_double(q, 1, since.timeIntervalSinceReferenceDate)
        var out = AppTime(), end = since
        while sqlite3_step(q) == SQLITE_ROW {
            guard let t = sqlite3_column_text(q, 0) else { continue }
            // stretches can overlap, and the same minute only counts once
            let a = max(Date(timeIntervalSinceReferenceDate: sqlite3_column_double(q, 1)), end), b = Date(timeIntervalSinceReferenceDate: sqlite3_column_double(q, 2))
            if b > a { out.add(String(cString: t), from: a, to: b, c); end = b }
        }
        return out
    }
    #endif
}
