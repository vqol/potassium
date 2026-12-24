import Foundation

/// A dictionary entry, taken apart so it can be laid out properly.
public struct Definition: Equatable, Sendable {
    public struct Sense: Equatable, Sendable {
        public var text: String, examples: [String] = [], minor = false
        public init(text: String, examples: [String] = [], minor: Bool = false) { self.text = text; self.examples = examples; self.minor = minor }
    }
    public struct Part: Equatable, Sendable { public var kind: String, senses: [Sense] }
    public var word: String, say = "", parts: [Part] = [], origin = ""

    private static let kinds = "noun|verb|adjective|adverb|pronoun|preposition|conjunction|exclamation|determiner|abbreviation|prefix|suffix|combining form|contraction|modal verb|cardinal number|ordinal number|symbol|interjection|article"

    /// What macOS's own dictionary gives back, which is all on one line.
    public init?(mac raw: String, word asked: String) {
        var s = raw.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        guard !s.isEmpty else { return nil }
        word = asked
        let bars = s.components(separatedBy: " | ")
        if bars.count > 2, bars[0].count < 60, bars[1].count < 80 {
            word = bars[0].trimmingCharacters(in: .whitespaces)
            say = bars[1].trimmingCharacters(in: .whitespaces)
            s = bars.dropFirst(2).joined(separator: " | ")
        }
        // "run1" and "run2" are two words with one spelling
        while let l = word.last, l.isNumber, word.dropLast().contains(where: \.isLetter), !asked.hasSuffix(String(l)) { word.removeLast() }
        if let r = s.range(of: #"(^|\s)ORIGIN\s"#, options: .regularExpression) { origin = String(s[r.upperBound...]).trimmingCharacters(in: .whitespaces); s = String(s[..<r.lowerBound]) }
        for end in ["PHRASES", "PHRASAL VERBS", "DERIVATIVES", "USAGE"] { if let r = s.range(of: #"(^|\s)"# + end + #"\s"#, options: .regularExpression) { s = String(s[..<r.lowerBound]) } }

        let t = s as NSString, re = try! NSRegularExpression(pattern: #"(?:^|(?<=[.!?)\]’”]) )("# + Self.kinds + #")(?= [\[(0-9A-Za-z])"#)
        let hits = re.matches(in: s, range: NSRange(location: 0, length: t.length))
        if hits.isEmpty { parts = [Part(kind: "", senses: Self.senses(s))] }
        for (i, h) in hits.enumerated() {
            let from = h.range.upperBound, to = i + 1 < hits.count ? hits[i + 1].range.location : t.length
            parts.append(Part(kind: t.substring(with: h.range(at: 1)), senses: Self.senses(t.substring(with: NSRange(location: from, length: to - from)))))
        }
        parts.removeAll { $0.senses.isEmpty }
        if parts.isEmpty { return nil }
    }

    private static func senses(_ body: String) -> [Sense] {
        var rest = Substring(body), blocks: [String] = [], n = 1
        // numbers only count when they come in order, as definitions have numbers in them too
        if let r = rest.range(of: #"(^|\s)1 (?=[\[(A-Za-z])"#, options: .regularExpression) {
            rest = rest[r.upperBound...]
            n = 2
            while let r = rest.range(of: "(?<=[.!?)\\]’”])\\s\(n) (?=[\\[(A-Za-z])", options: .regularExpression) { blocks.append(String(rest[..<r.lowerBound])); rest = rest[r.upperBound...]; n += 1 }
        }
        blocks.append(String(rest))
        return blocks.flatMap { b in b.components(separatedBy: " • ").enumerated().compactMap { i, x in sense(x, minor: i > 0) } }
    }

    private static func sense(_ raw: String, minor: Bool) -> Sense? {
        // grammar notes are for linguists
        var s = raw.replacingOccurrences(of: #"\[[^\]]*\]\s?:?"#, with: "", options: .regularExpression).replacingOccurrences(of: "  ", with: " ")
        s = s.trimmingCharacters(in: CharacterSet(charactersIn: " |:•"))
        guard s.contains(where: \.isLetter) else { return nil }
        var said: [String] = []
        if let c = s.range(of: ": ") {
            said = s[c.upperBound...].components(separatedBy: " | ").map { tidy($0) }.filter { !$0.isEmpty }
            s = String(s[..<c.lowerBound])
        }
        return Sense(text: tidy(s), examples: Array(said.prefix(2)), minor: minor)
    }
    private static func tidy(_ s: String) -> String {
        var t = s.trimmingCharacters(in: CharacterSet(charactersIn: " :|"))
        if t.hasSuffix("."), !t.hasSuffix("..") { t.removeLast() }
        return t
    }

    /// dictionaryapi.dev, for words the Mac doesn't have.
    public init?(online data: Data) {
        struct Raw: Decodable {
            struct M: Decodable { struct D: Decodable { let definition: String, example: String? }; let partOfSpeech: String?, definitions: [D] }
            let word: String, phonetic: String?, meanings: [M]
        }
        guard let all = try? JSONDecoder().decode([Raw].self, from: data), let f = all.first else { return nil }
        word = f.word
        say = (f.phonetic ?? "").trimmingCharacters(in: CharacterSet(charactersIn: "/[] "))
        parts = all.flatMap(\.meanings).prefix(8).map { m in Part(kind: m.partOfSpeech ?? "", senses: m.definitions.prefix(6).map { Sense(text: Self.tidy($0.definition), examples: [$0.example].compactMap { $0 }) }) }.filter { !$0.senses.isEmpty }
        if parts.isEmpty { return nil }
    }
}

/// What Claude Code says when you ask it "/usage".
public struct ClaudeLimit: Equatable, Sendable {
    public let name: String, used: Int, resets: Date?

    public static func read(_ text: String, now: Date = Date()) -> [ClaudeLimit] {
        text.split(separator: "\n").compactMap { l in
            guard let m = String(l).firstMatch(of: /^Current (session|week)(?: \(([^)]*)\))?: (\d+)% used(?:.*resets (.+))?$/), let n = Int(m.3) else { return nil }
            let which = m.2.map(String.init) ?? ""
            return ClaudeLimit(name: m.1 == "session" ? "5 hours" : which.isEmpty || which == "all models" ? "7 days" : "7 days, " + which.lowercased(), used: min(n, 100), resets: m.4.flatMap { date(String($0), now) })
        }
    }

    private static func date(_ s: String, _ now: Date) -> Date? {
        guard let m = s.firstMatch(of: /^(?:([A-Z][a-z]{2}) (\d+) at )?(\d+)(?::(\d+))?(am|pm)(?: \(([^)]+)\))?/), let h = Int(m.3) else { return nil }
        var c = Calendar(identifier: .gregorian)
        c.timeZone = m.6.flatMap { TimeZone(identifier: String($0)) } ?? .current
        var want = DateComponents(hour: h % 12 + (m.5 == "pm" ? 12 : 0), minute: m.4.flatMap { Int($0) } ?? 0)
        if let mon = m.1, let i = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"].firstIndex(of: String(mon)) { want.month = i + 1; want.day = m.2.flatMap { Int($0) } }
        return c.nextDate(after: now.addingTimeInterval(-60), matching: want, matchingPolicy: .nextTime)
    }

    public static func left(_ d: Date, _ now: Date) -> String {
        let m = max(0, Int(d.timeIntervalSince(now) / 60))
        return m >= 1440 ? "\(m / 1440)d \(m % 1440 / 60)h" : m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m)m"
    }
}
