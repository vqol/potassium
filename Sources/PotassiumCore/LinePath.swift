import Foundation

/// Reads the "d" of an svg path, for drawing icons where nothing else can.
public enum LinePath {
    public enum Step: Equatable, Sendable {
        case move(Double, Double), line(Double, Double)
        case curve(Double, Double, Double, Double, Double, Double)
        /// Radius across and down, large, clockwise, and where it ends.
        case arc(Double, Double, Bool, Bool, Double, Double)
        case close
    }

    /// Nil when there's something in it that isn't understood.
    public static func read(_ d: String) -> [Step]? {
        let s = Array(d.utf8)
        var i = 0, out: [Step] = [], x = 0.0, y = 0.0, sx = 0.0, sy = 0.0, c2: (Double, Double)?

        func skip() { while i < s.count, s[i] == 32 || s[i] == 44 || s[i] == 10 { i += 1 } }
        func number() -> Double? {
            skip()
            let from = i
            var dot = false, digits = false
            if i < s.count, s[i] == 45 || s[i] == 43 { i += 1 }
            while i < s.count {
                if (48...57).contains(s[i]) { digits = true } else if s[i] == 46, !dot { dot = true } else { break }
                i += 1
            }
            return digits ? Double(String(decoding: s[from..<i], as: UTF8.self)) : nil
        }
        /// Flags can be squashed together, like "a1 1 0 01".
        func flag() -> Bool? {
            skip()
            guard i < s.count, s[i] == 48 || s[i] == 49 else { return nil }
            i += 1
            return s[i - 1] == 49
        }

        var command: UInt8 = 0
        while true {
            skip()
            guard i < s.count else { break }
            if (65...122).contains(s[i]) { command = s[i]; i += 1 } else if command == 0 || command | 32 == 122 { return nil }
            let near = command > 90, dx = near ? x : 0, dy = near ? y : 0
            var bend: (Double, Double)?
            switch command | 32 {
            case UInt8(ascii: "m"):
                guard let a = number(), let b = number() else { return nil }
                x = dx + a; y = dy + b; sx = x; sy = y
                out.append(.move(x, y))
                command = near ? UInt8(ascii: "l") : UInt8(ascii: "L")
            case UInt8(ascii: "l"):
                guard let a = number(), let b = number() else { return nil }
                x = dx + a; y = dy + b
                out.append(.line(x, y))
            case UInt8(ascii: "h"):
                guard let a = number() else { return nil }
                x = dx + a
                out.append(.line(x, y))
            case UInt8(ascii: "v"):
                guard let a = number() else { return nil }
                y = dy + a
                out.append(.line(x, y))
            case UInt8(ascii: "c"), UInt8(ascii: "s"):
                var a = (x, y)
                if command | 32 == UInt8(ascii: "c") {
                    guard let p = number(), let q = number() else { return nil }
                    a = (dx + p, dy + q)
                } else if let c2 { a = (2 * x - c2.0, 2 * y - c2.1) }
                guard let b0 = number(), let b1 = number(), let e0 = number(), let e1 = number() else { return nil }
                bend = (dx + b0, dy + b1)
                x = dx + e0; y = dy + e1
                out.append(.curve(a.0, a.1, dx + b0, dy + b1, x, y))
            case UInt8(ascii: "a"):
                guard let rx = number(), let ry = number(), number() != nil, let large = flag(), let sweep = flag(), let a = number(), let b = number() else { return nil }
                x = dx + a; y = dy + b
                out.append(.arc(abs(rx), abs(ry), large, sweep, x, y))
            case UInt8(ascii: "z"):
                x = sx; y = sy
                out.append(.close)
            default: return nil
            }
            c2 = bend
        }
        return out
    }
}
