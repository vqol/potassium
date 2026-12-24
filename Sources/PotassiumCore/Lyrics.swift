import Foundation

/// Timed song lines, as in an .lrc file.
public struct Lyrics: Sendable, Equatable {
    public struct Line: Sendable, Equatable {
        public let at: Double, text: String
        /// When each word starts, for the few files that say. Otherwise it's worked out.
        public var words: [Double] = []
    }

    /// A few words that fit on one line at a big size.
    public struct Chunk: Sendable, Equatable {
        public struct Word: Sendable, Equatable { public let text: String, at: Double }
        public let words: [Word], end: Double
        public var at: Double { words.first?.at ?? 0 }
        public var text: String { words.map(\.text).joined(separator: " ") }
    }
    public let lines: [Line]

    /// "[01:02.50]words". A line can carry several times, and [offset:ms] moves them all.
    public init(lrc: String) {
        var out: [Line] = [], shift = 0.0
        for raw in lrc.split(whereSeparator: \.isNewline) {
            var rest = raw[...], times: [Double] = []
            while rest.first == "[", let end = rest.firstIndex(of: "]") {
                let tag = rest[rest.index(after: rest.startIndex)..<end]
                let parts = tag.split(separator: ":", maxSplits: 1)
                if parts.count == 2, let m = Double(parts[0]), let s = Double(parts[1].replacing(",", with: ".")) { times.append(m * 60 + s) }
                else if parts.count == 2, parts[0].lowercased() == "offset", let ms = Double(parts[1].trimmingCharacters(in: .whitespaces)) { shift = ms / 1000 }
                else { break }
                rest = rest[rest.index(after: end)...]
            }
            let (text, words) = Self.words(in: String(rest))
            // word times only make sense for the first time a line comes round
            out += times.enumerated().map { Line(at: $1, text: text, words: $0 == 0 ? words : []) }
        }
        lines = out.map { Line(at: max(0, $0.at - shift), text: $0.text, words: $0.words.map { max(0, $0 - shift) }) }.sorted { $0.at < $1.at }
    }

    /// The line being sung, or nil before the first one.
    public func index(at time: Double) -> Int? { lines.lastIndex { $0.at <= time } }

    /// "<00:12.00>one <00:12.40>two" gives the plain words and their times.
    private static func words(in s: String) -> (String, [Double]) {
        guard s.contains("<") else { return (s.trimmingCharacters(in: .whitespaces), []) }
        var text = "", times: [Double] = [], rest = s[...], pending: Double?
        while let c = rest.first {
            if c == "<", let end = rest.firstIndex(of: ">") {
                let p = rest[rest.index(after: rest.startIndex)..<end].split(separator: ":")
                if p.count == 2, let m = Double(p[0]), let sec = Double(p[1]) { pending = m * 60 + sec; rest = rest[rest.index(after: end)...]; continue }
            }
            if c != " ", text.isEmpty || text.last == " " { times.append(pending ?? .nan); pending = nil }
            if c != " " || text.last != " " { text.append(c) }
            rest.removeFirst()
        }
        text = text.trimmingCharacters(in: .whitespaces)
        return (text, times.contains(where: \.isNaN) || times.count != text.split(separator: " ").count ? [] : times)
    }

    /// Every line cut into pieces of at most `limit` letters, each word with a time.
    public func chunks(limit: Int, length: Double = 0) -> [Chunk] {
        lines.indices.flatMap { i -> [Chunk] in
            let l = lines[i], next = i + 1 < lines.count ? lines[i + 1].at : max(length, l.at + 6)
            let all = l.text.split(separator: " ").map(String.init)
            guard !all.isEmpty else { return [Chunk(words: [.init(text: "♪", at: l.at)], end: next)] }
            var times = l.words
            if times.count != all.count {
                // long words take longer to sing; a long gap before the next line is a rest, not a slow line
                let weights = all.map { 1.6 + Double($0.count(where: \.isLetter)) }, total = weights.reduce(0, +)
                let sung = min(max(0.2, (next - l.at) * 0.92), total * 0.16)
                var at = l.at
                times = weights.map { w in defer { at += sung * w / total }; return at }
            }
            var groups: [[Chunk.Word]] = [], size = 0
            for (w, t) in zip(all, times) {
                if groups.isEmpty || size + 1 + w.count > limit { groups.append([]); size = -1 }
                groups[groups.count - 1].append(.init(text: w, at: t))
                size += 1 + w.count
            }
            // don't leave one short word on its own
            if groups.count > 1, groups.last!.count == 1, groups[groups.count - 2].count > 2 { groups[groups.count - 1].insert(groups[groups.count - 2].removeLast(), at: 0) }
            return groups.indices.map { Chunk(words: groups[$0], end: $0 + 1 < groups.count ? groups[$0 + 1][0].at : next) }
        }
    }
}
