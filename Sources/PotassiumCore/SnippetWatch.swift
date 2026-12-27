import Foundation

/// Follows typing one letter at a time and says when ";keyword" has been finished.
/// It holds the letters after a semicolon and nothing else.
public struct SnippetWatch: Sendable {
    public struct Hit: Equatable, Sendable {
        /// Which keyword, as it was given.
        public let keyword: String
        /// How many letters are on screen already, the semicolon included. The last key pressed isn't one of them.
        public let erase: Int
        /// The space or full stop that ended it, to be typed again after the text.
        public let tail: String
    }

    private var word: String?
    private var before = Character(" ")
    public init() {}

    public mutating func reset() { word = nil; before = " " }

    /// Whatever was before is unknown now, so nothing starts until there's a space.
    public mutating func lose() { word = nil; before = "x" }

    public mutating func delete() {
        guard let w = word else { return reset() }
        if w.isEmpty { reset() } else { word = String(w.dropLast()) }
    }

    /// `;date` fills in right away, unless a longer keyword starts the same. Then it waits for a space or a full stop.
    public mutating func type(_ c: Character, keywords: [String]) -> Hit? {
        defer { before = c }
        if c == ";", word?.isEmpty ?? true {
            word = word == nil && (before.isWhitespace || "([{\"'“‘".contains(before)) ? "" : nil
            return nil
        }
        guard let w = word else { return nil }
        let known = keywords.map { (raw: $0, key: Self.key($0)) }.filter { !$0.key.isEmpty }
        let now = w + String(c).lowercased()
        let could = known.filter { $0.key.hasPrefix(now) }
        if could.isEmpty {
            word = nil
            guard c == " " || ".,!?)".contains(c), let k = known.first(where: { $0.key == w }) else { return nil }
            return Hit(keyword: k.raw, erase: w.count + 1, tail: String(c))
        }
        if could.allSatisfy({ $0.key == now }) {
            word = nil
            return Hit(keyword: could[0].raw, erase: w.count + 1, tail: "")
        }
        word = now
        return nil
    }

    /// Small letters, without a semicolon someone typed in front themselves. One with a space in it can't be typed.
    static func key(_ s: String) -> String {
        let k = s.trimmingCharacters(in: .whitespaces).lowercased()
        let bare = k.hasPrefix(";") ? String(k.dropFirst()) : k
        return bare.contains(where: \.isWhitespace) ? "" : bare
    }
}
