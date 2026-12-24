import Foundation

/// Splits an answer into the pieces a chat draws. It has to cope with half an answer, as they arrive a bit at a time.
public enum Markdown {
    public enum Block: Equatable, Sendable {
        case heading(Int, String), text(String), code(String, String), quote(String), rule
        /// How far in, "•" or "1.", and the words.
        case item(Int, String, String)
        case table([[String]])
    }

    public static func blocks(_ s: String) -> [Block] {
        var out: [Block] = [], words: [String] = []
        func flush() { if !words.isEmpty { out.append(.text(words.joined(separator: "\n"))); words = [] } }
        let lines = s.replacing("\r\n", with: "\n").components(separatedBy: "\n")
        var i = 0
        while i < lines.count {
            let raw = lines[i], line = raw.trimmingCharacters(in: .whitespaces), indent = raw.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) }
            i += 1
            if line.hasPrefix("```") || line.hasPrefix("~~~") {
                flush()
                let mark = line.prefix { $0 == line.first }
                var code: [String] = []
                while i < lines.count {
                    let l = lines[i], t = l.trimmingCharacters(in: .whitespaces)
                    if t.hasPrefix(mark), t.allSatisfy({ $0 == mark.first }) { break }
                    // a block inside a list is pushed in with it
                    code.append(String(l.dropFirst(min(indent, l.prefix { $0 == " " }.count))))
                    i += 1
                }
                i += 1
                out.append(.code(String(line.dropFirst(mark.count)).trimmingCharacters(in: .whitespaces), code.joined(separator: "\n")))
                continue
            }
            if line.isEmpty { flush(); continue }
            if line.count >= 3, ["-", "*", "_"].contains(where: { m in line.allSatisfy { String($0) == m || $0 == " " } && line.filter { String($0) == m }.count >= 3 }) { flush(); out.append(.rule); continue }
            let hashes = line.prefix { $0 == "#" }.count
            if (1...6).contains(hashes), line.dropFirst(hashes).first == " " {
                flush()
                out.append(.heading(hashes, line.dropFirst(hashes).trimmingCharacters(in: CharacterSet(charactersIn: " #"))))
                continue
            }
            if line.hasPrefix(">") {
                flush()
                let t = line.dropFirst().trimmingCharacters(in: .whitespaces)
                if case .quote(let q)? = out.last { out[out.count - 1] = .quote(q + "\n" + t) } else { out.append(.quote(t)) }
                continue
            }
            if let (mark, rest) = bullet(line) { flush(); out.append(.item(min(indent / 2, 5), mark, rest)); continue }
            if line.hasPrefix("|"), i < lines.count, isRuler(lines[i]) {
                flush()
                var rows = [cells(line)]
                i += 1
                while i < lines.count, lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("|") { rows.append(cells(lines[i])); i += 1 }
                let n = rows[0].count
                out.append(.table(rows.map { Array(($0 + Array(repeating: "", count: n)).prefix(n)) }))
                continue
            }
            // an indented line straight after a list item belongs to it
            if words.isEmpty, indent >= 2, case .item(let d, let m, let t)? = out.last, i >= 2, !lines[i - 2].trimmingCharacters(in: .whitespaces).isEmpty { out[out.count - 1] = .item(d, m, t + "\n" + line); continue }
            words.append(line)
        }
        flush()
        return out
    }

    private static func bullet(_ l: String) -> (String, String)? {
        if let f = l.first, "-*+•".contains(f), l.dropFirst().first == " " { return ("•", l.dropFirst(2).trimmingCharacters(in: .whitespaces)) }
        let n = l.prefix { $0.isASCII && $0.isNumber }
        guard !n.isEmpty, n.count < 4, let mark = l.dropFirst(n.count).first, mark == "." || mark == ")", l.dropFirst(n.count + 1).first == " " else { return nil }
        return (n + ".", l.dropFirst(n.count + 2).trimmingCharacters(in: .whitespaces))
    }
    private static func isRuler(_ l: String) -> Bool { let t = l.trimmingCharacters(in: .whitespaces); return t.hasPrefix("|") && t.contains("-") && t.allSatisfy { "|-: ".contains($0) } }
    private static func cells(_ l: String) -> [String] {
        var t = l.trimmingCharacters(in: .whitespaces).dropFirst()
        if t.last == "|" { t = t.dropLast() }
        return t.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
    }
}
