import Foundation
#if canImport(SQLite3)
import SQLite3
#endif

/// Remembers what you pick, on this Mac only, so it can rank it higher next time.
public final class UsageStore {
    private var uses: [String: (score: Double, last: Double)] = [:]
    private var picks: [String: [String: Double]] = [:]      // typed text -> item -> weight
    private static let halfLife = 14.0 * 86400

    #if canImport(SQLite3)
    private var db: OpaquePointer?
    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    public init(path: String) {
        guard sqlite3_open(path, &db) == SQLITE_OK else { sqlite3_close(db); db = nil; return }
        sqlite3_busy_timeout(db, 500)
        run("PRAGMA journal_mode=WAL")
        run("CREATE TABLE IF NOT EXISTS uses(id TEXT PRIMARY KEY, score REAL, last REAL)")
        run("CREATE TABLE IF NOT EXISTS picks(query TEXT, id TEXT, weight REAL, PRIMARY KEY(query, id))")
        each("SELECT id, score, last FROM uses") { s in
            uses[Self.text(s, 0)] = (sqlite3_column_double(s, 1), sqlite3_column_double(s, 2))
        }
        each("SELECT query, id, weight FROM picks") { s in
            picks[Self.text(s, 0), default: [:]][Self.text(s, 1)] = sqlite3_column_double(s, 2)
        }
    }

    deinit { sqlite3_close(db) }
    #else
    /// No sqlite to lean on here, and it's small, so it's one json file.
    private struct Saved: Codable { var uses: [String: [Double]], picks: [String: [String: Double]] }
    private let file: URL

    public init(path: String) {
        file = URL(fileURLWithPath: path)
        guard let d = try? Data(contentsOf: file), let s = try? JSONDecoder().decode(Saved.self, from: d) else { return }
        for (id, u) in s.uses where u.count == 2 { uses[id] = (u[0], u[1]) }
        picks = s.picks
    }

    private func save() { try? JSONEncoder().encode(Saved(uses: uses.mapValues { [$0.score, $0.last] }, picks: picks)).write(to: file, options: .atomic) }
    #endif

    public func record(_ id: String, query: String, now: Date = Date()) {
        let t = now.timeIntervalSince1970
        let score = decayed(id, t) + 1
        uses[id] = (score, t)
        #if canImport(SQLite3)
        run("INSERT OR REPLACE INTO uses VALUES(?,?,?)", [id, score, t])
        #else
        defer { save() }
        #endif
        let q = Fuzzy.fold(query).trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty, q.count <= 24 else { return }
        for other in picks[q, default: [:]].keys where other != id {
            picks[q]![other]! *= 0.6
            #if canImport(SQLite3)
            run("UPDATE picks SET weight=? WHERE query=? AND id=?", [picks[q]![other]!, q, other])
            #endif
        }
        let w = min(1, (picks[q]?[id] ?? 0) + 0.4)
        picks[q, default: [:]][id] = w
        #if canImport(SQLite3)
        run("INSERT OR REPLACE INTO picks VALUES(?,?,?)", [q, id, w])
        #endif
    }

    /// 0...1: how much to lift something, from how often it's used and what you picked for this text before.
    public func boost(_ id: String, query: String, now: Date = Date()) -> Double {
        let s = decayed(id, now.timeIntervalSince1970)
        let habit = s / (s + 4)
        let q = Fuzzy.fold(query).trimmingCharacters(in: .whitespaces)
        return habit * 0.4 + (picks[q]?[id] ?? 0) * 0.6
    }

    public func top(_ n: Int, now: Date = Date()) -> [String] {
        let t = now.timeIntervalSince1970
        return uses.keys.sorted { decayed($0, t) > decayed($1, t) }.prefix(n).map { $0 }
    }

    public var count: Int { uses.count }

    public func clear() {
        uses = [:]
        picks = [:]
        #if canImport(SQLite3)
        run("DELETE FROM uses")
        run("DELETE FROM picks")
        run("VACUUM")
        #else
        save()
        #endif
    }

    private func decayed(_ id: String, _ t: Double) -> Double {
        guard let u = uses[id] else { return 0 }
        return u.score * pow(0.5, max(0, t - u.last) / Self.halfLife)
    }

    #if canImport(SQLite3)
    private static func text(_ s: OpaquePointer?, _ i: Int32) -> String { sqlite3_column_text(s, i).map { String(cString: $0) } ?? "" }

    private func each(_ sql: String, _ row: (OpaquePointer?) -> Void) {
        var s: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK else { return }
        while sqlite3_step(s) == SQLITE_ROW { row(s) }
        sqlite3_finalize(s)
    }

    private func run(_ sql: String, _ values: [Any] = []) {
        var s: OpaquePointer?
        guard db != nil, sqlite3_prepare_v2(db, sql, -1, &s, nil) == SQLITE_OK else { return }
        for (i, v) in values.enumerated() {
            if let d = v as? Double { sqlite3_bind_double(s, Int32(i + 1), d) }
            else if let t = v as? String { sqlite3_bind_text(s, Int32(i + 1), t, -1, Self.transient) }
        }
        while sqlite3_step(s) == SQLITE_ROW {}
        sqlite3_finalize(s)
    }
    #endif
}
