import Foundation

/// One reply in Claude Code's own logs, and what it used.
public struct ClaudeReply: Equatable, Sendable {
    public let id: String, at: Date, project: String, tokens: Int
    public init(id: String, at: Date, project: String, tokens: Int) { self.id = id; self.at = at; self.project = project; self.tokens = tokens }

    private struct Raw: Decodable {
        struct Message: Decodable { let id: String?, usage: Usage? }
        struct Usage: Decodable { let input_tokens: Int?, output_tokens: Int?, cache_creation_input_tokens: Int? }
        let timestamp: String?, cwd: String?, message: Message?
    }
    private static let mark = Data("\"usage\"".utf8)

    /// Nil for every line that isn't a reply. Text read back from the cache isn't counted.
    public init?(line: Data) {
        guard line.range(of: Self.mark) != nil, let r = try? JSONDecoder().decode(Raw.self, from: line), let u = r.message?.usage, let id = r.message?.id,
              let t = r.timestamp, let at = try? Date(t, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) else { return nil }
        self.id = id
        self.at = at
        project = r.cwd.map { ($0 as NSString).lastPathComponent } ?? "elsewhere"
        tokens = [u.input_tokens, u.output_tokens, u.cache_creation_input_tokens].reduce(0) { $0 + min(max($1 ?? 0, 0), 100_000_000) }
    }
}

public struct ClaudeTotals: Equatable, Sendable {
    public var fiveHours = 0, today = 0, week = 0
    public var projects: [Project] = []
    public struct Project: Equatable, Sendable { public let name: String, tokens: Int }
    public init() {}

    /// The log repeats a reply once per part, so each id counts once.
    public init(_ replies: some Sequence<ClaudeReply>, now: Date, calendar: Calendar = .current) {
        var last: [String: ClaudeReply] = [:]
        for r in replies { if r.tokens >= last[r.id]?.tokens ?? 0 { last[r.id] = r } }
        var by: [String: Int] = [:]
        for r in last.values where r.at <= now.addingTimeInterval(60) && r.at > now.addingTimeInterval(-7 * 86400) {
            week += r.tokens
            by[r.project, default: 0] += r.tokens
            if r.at > now.addingTimeInterval(-5 * 3600) { fiveHours += r.tokens }
            if calendar.isDate(r.at, inSameDayAs: now) { today += r.tokens }
        }
        projects = by.map { Project(name: $0.key, tokens: $0.value) }.sorted { ($1.tokens, $0.name) < ($0.tokens, $1.name) }
    }

    /// 940, 12k, 3.4m
    public static func short(_ n: Int) -> String {
        if n < 1000 { return "\(n)" }
        if n < 999_500 { return "\(Int((Double(n) / 1000).rounded()))k" }
        let m = Double(n) / 1_000_000
        return m < 9.95 ? String(format: "%.1fm", m) : "\(Int(m.rounded()))m"
    }
}
