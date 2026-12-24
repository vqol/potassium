import Foundation

/// How well a typed query matches a name. 1 is exact, nil is no match.
public enum Fuzzy {
    public static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: nil)
    }

    public static func score(_ query: String, _ target: String) -> Double? {
        score(folded: fold(query).trimmingCharacters(in: .whitespaces), in: fold(target))
    }

    /// Both sides already folded. Use this in loops.
    public static func score(folded q: String, in t: String) -> Double? {
        if q.isEmpty || t.isEmpty { return nil }
        if q == t { return 1 }
        let closeness = min(1, Double(q.count) / Double(t.count))
        if t.hasPrefix(q) { return 0.9 + 0.08 * closeness }

        let words = t.split { !$0.isLetter && !$0.isNumber }
        if words.contains(where: { $0.hasPrefix(q) }) { return 0.78 + 0.08 * closeness }

        let initials = String(words.compactMap(\.first))
        if q.count > 1, initials.hasPrefix(q) { return 0.74 + 0.05 * closeness }

        // "new win" matches "new finder window"
        let parts = q.split(separator: " ")
        if parts.count > 1 {
            let all = parts.allSatisfy { part in words.contains { $0.hasPrefix(part) } }
            return all ? 0.7 + 0.08 * closeness : nil
        }

        if q.count > 1, t.contains(q) { return 0.55 + 0.08 * closeness }
        return subsequence(q, t)
    }

    /// Letters in order with gaps, only if the first letter starts a word.
    private static func subsequence(_ q: String, _ t: String) -> Double? {
        guard q.count >= 3, let first = q.first, t.first == first else { return nil }
        var hits = 0, runs = 0, last = -2
        var qi = q.startIndex
        for (i, c) in t.enumerated() where qi < q.endIndex {
            if c == q[qi] {
                hits += 1
                if last == i - 1 { runs += 1 }
                last = i
                qi = q.index(after: qi)
            }
        }
        guard qi == q.endIndex, last < q.count * 4 else { return nil }
        return 0.25 + 0.2 * Double(runs) / Double(max(1, hits - 1))
    }
}

/// Spots a typed web address.
public enum WebAddress {
    private static let known: Set<String> = [
        "com", "org", "net", "io", "dev", "app", "co", "uk", "ai", "gg", "tv", "me", "eu", "de", "fr", "es", "it", "nl",
        "ca", "au", "nz", "ie", "us", "in", "jp", "cn", "br", "se", "no", "dk", "fi", "pl", "ch", "at", "be", "pt", "gov",
        "edu", "info", "biz", "xyz", "site", "online", "store", "shop", "cloud", "tech", "blog", "news", "fm", "ly", "to",
        "so", "sh", "cc", "live", "studio", "design", "page", "link", "social", "wiki", "games", "software", "mil", "int",
    ]

    public static func url(from raw: String) -> URL? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if s.isEmpty || s.contains(where: \.isWhitespace) { return nil }
        let lower = s.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            guard let u = URL(string: s), let host = u.host(), !host.isEmpty else { return nil }
            return u
        }
        if lower.contains("://") || lower.contains("@") { return nil }
        let host = lower.prefix { $0 != "/" && $0 != "?" && $0 != "#" }
        let name = host.split(separator: ":", maxSplits: 1).first.map(String.init) ?? ""
        let isLocal = name == "localhost" || name == "127.0.0.1"
        if !isLocal {
            let labels = name.split(separator: ".", omittingEmptySubsequences: false)
            guard labels.count >= 2, let tld = labels.last, known.contains(String(tld)) else { return nil }
            let fine = labels.allSatisfy { l in
                !l.isEmpty && !l.hasPrefix("-") && !l.hasSuffix("-") && l.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" }
            }
            guard fine else { return nil }
        }
        return URL(string: (isLocal ? "http://" : "https://") + s)
    }
}
