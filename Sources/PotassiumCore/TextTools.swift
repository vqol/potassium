import Foundation

/// Small jobs done to a piece of text.
public enum TextTools {
    public enum Case: String, CaseIterable, Sendable { case lower = "lower case", upper = "UPPER CASE", title = "Title Case", sentence = "Sentence case", camel = "camelCase", pascal = "PascalCase", snake = "snake_case", kebab = "kebab-case", constant = "CONSTANT_CASE" }

    static func words(_ s: String) -> [String] {
        var out: [String] = [], now = "", before: Character?
        let all = Array(s)
        for (i, c) in all.enumerated() {
            guard c.isLetter || c.isNumber else { if !now.isEmpty { out.append(now); now = "" }; before = nil; continue }
            if let b = before, c.isUppercase, b.isLowercase || b.isNumber || (b.isUppercase && i + 1 < all.count && all[i + 1].isLowercase), !now.isEmpty { out.append(now); now = "" }
            now.append(c)
            before = c
        }
        return now.isEmpty ? out : out + [now]
    }

    private static func cap(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst().lowercased() }

    public static func turn(_ s: String, to c: Case) -> String {
        let w = words(s)
        switch c {
        case .lower: return s.lowercased()
        case .upper: return s.uppercased()
        case .title: return s.split(separator: " ", omittingEmptySubsequences: false).map { cap(String($0)) }.joined(separator: " ")
        case .sentence: return cap(s)
        case .camel: return w.enumerated().map { $0 == 0 ? $1.lowercased() : cap($1) }.joined()
        case .pascal: return w.map(cap).joined()
        case .snake: return w.map { $0.lowercased() }.joined(separator: "_")
        case .kebab: return w.map { $0.lowercased() }.joined(separator: "-")
        case .constant: return w.map { $0.uppercased() }.joined(separator: "_")
        }
    }

    /// Lays JSON out again without touching its order or its numbers. Nil when it isn't JSON.
    public static func json(_ s: String, small: Bool = false) -> String? {
        guard (try? JSONSerialization.jsonObject(with: Data(s.utf8), options: .fragmentsAllowed)) != nil else { return nil }
        var out = "", depth = 0, inside = false, escaped = false
        let all = Array(s)
        func line() { if !small { out += "\n" + String(repeating: "  ", count: depth) } }
        for (i, c) in all.enumerated() {
            if inside {
                out.append(c)
                if escaped { escaped = false } else if c == "\\" { escaped = true } else if c == "\"" { inside = false }
                continue
            }
            switch c {
            case "\"": inside = true; out.append(c)
            case "{", "[":
                out.append(c)
                let next = all[(i + 1)...].first { !$0.isWhitespace }
                depth += 1
                if next != "}" && next != "]" { line() }
            case "}", "]":
                depth -= 1
                if let l = out.last, l != "{" && l != "[" { line() }
                out.append(c)
            case ",": out.append(c); line()
            case ":": out += small ? ":" : ": "
            default: if !c.isWhitespace { out.append(c) }
            }
        }
        return out
    }

    public static func count(_ s: String) -> (letters: Int, words: Int, lines: Int) {
        var n = 0
        #if canImport(Darwin)
        s.enumerateSubstrings(in: s.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in n += 1 }
        #else
        n = s.split { !$0.isLetter && !$0.isNumber && $0 != "'" && $0 != "’" }.filter { $0.contains { $0.isLetter || $0.isNumber } }.count
        #endif
        return (s.count, n, s.isEmpty ? 0 : s.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).count)
    }

    public static func unbase64(_ s: String) -> String? {
        var t = s.filter { !$0.isWhitespace }.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        guard !t.isEmpty else { return nil }
        while t.count % 4 != 0 { t += "=" }
        return Data(base64Encoded: t).flatMap { String(data: $0, encoding: .utf8) }
    }

    /// A unix time in seconds or milliseconds.
    public static func date(unix s: String) -> Date? {
        guard let n = Double(s.trimmingCharacters(in: .whitespaces)), n.isFinite, abs(n) < 1e14 else { return nil }
        return Date(timeIntervalSince1970: abs(n) >= 1e11 ? n / 1000 : n)
    }

    public static let lorem = "Lorem ipsum dolor sit amet, consectetur adipiscing elit, sed do eiusmod tempor incididunt ut labore et dolore magna aliqua. Ut enim ad minim veniam, quis nostrud exercitation ullamco laboris nisi ut aliquip ex ea commodo consequat. Duis aute irure dolor in reprehenderit in voluptate velit esse cillum dolore eu fugiat nulla pariatur. Excepteur sint occaecat cupidatat non proident, sunt in culpa qui officia deserunt mollit anim id est laborum."

    /// `lsof -F pcn` for listening sockets.
    public static func ports(_ lsof: String) -> [(port: Int, pid: Int32, name: String)] {
        var pid: Int32 = 0, name = "", out: [(port: Int, pid: Int32, name: String)] = []
        for l in lsof.split(separator: "\n") {
            let v = String(l.dropFirst())
            switch l.first {
            case "p": pid = Int32(v) ?? 0
            case "c": name = v
            case "n": if let p = v.split(separator: ":").last.flatMap({ Int($0) }), pid > 0, !out.contains(where: { $0.port == p && $0.pid == pid }) { out.append((p, pid, name)) }
            default: break
            }
        }
        return out.sorted { $0.port < $1.port }
    }
}
