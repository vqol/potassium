import Foundation

/// A line of text being typed, for places with no text field to borrow.
public struct TypedText: Equatable, Sendable {
    public private(set) var letters: [Character] = []
    public private(set) var caret = 0
    /// The other end of what's selected. The same as the caret when nothing is.
    public private(set) var anchor = 0
    public init(_ s: String = "") { set(s) }

    public var text: String { String(letters) }
    public var before: String { String(letters[..<caret]) }
    public var range: Range<Int> { min(caret, anchor)..<max(caret, anchor) }
    public var selected: String { String(letters[range]) }

    public mutating func set(_ s: String) { letters = Array(Self.line(s)); caret = letters.count; anchor = caret }

    public mutating func insert(_ s: String) {
        let r = range, head = String(letters[..<r.lowerBound]) + Self.line(s)
        // put back together as text, so an accent or a joiner lands on the letter before it
        let tail = String(letters[r.upperBound...])
        letters = Array(head + tail)
        caret = max(0, letters.count - tail.count)
        anchor = caret
    }

    public enum Step: Sendable { case left, right, wordLeft, wordRight, start, end }

    public mutating func move(_ s: Step, selecting: Bool = false) {
        if !selecting, !range.isEmpty, s == .left || s == .right { caret = s == .left ? range.lowerBound : range.upperBound }
        else { caret = place(s) }
        if !selecting { anchor = caret }
    }

    public mutating func delete(_ s: Step) {
        if range.isEmpty { anchor = place(s) }
        let r = range
        letters.removeSubrange(r)
        caret = r.lowerBound
        anchor = caret
    }

    public mutating func selectAll() { anchor = 0; caret = letters.count }

    public mutating func put(at n: Int, selecting: Bool = false) {
        caret = min(max(0, n), letters.count)
        if !selecting { anchor = caret }
    }

    private func place(_ s: Step) -> Int {
        var i = caret
        switch s {
        case .left: return max(0, i - 1)
        case .right: return min(letters.count, i + 1)
        case .start: return 0
        case .end: return letters.count
        case .wordLeft:
            while i > 0, letters[i - 1].isWhitespace { i -= 1 }
            while i > 0, !letters[i - 1].isWhitespace { i -= 1 }
        case .wordRight:
            while i < letters.count, !letters[i].isWhitespace { i += 1 }
            while i < letters.count, letters[i].isWhitespace { i += 1 }
        }
        return i
    }

    private static func line(_ s: String) -> String { String(s.map { $0.isNewline || $0 == "\t" ? " " : $0 }.prefix(4000)) }
}
