import Foundation

/// A terminal screen: bytes from a program go in, a grid of letters comes out.
/// It covers what modern programs send, which is most of what an xterm does.
public final class VT {
    public struct Style: Equatable, Sendable {
        /// -1 is the default colour, 0–255 the palette, and 0x1000000 and up an exact colour.
        public var fg: Int32 = -1, bg: Int32 = -1
        public var bold = false, dim = false, italic = false, underline = false, inverse = false, strike = false, hidden = false
        public init() {}
    }
    public struct Cell: Equatable, Sendable {
        public var text = " "
        /// 2 for wide letters, 0 for the space right after one.
        public var width: UInt8 = 1
        public var style = Style()
    }
    public struct Row: Equatable, Sendable {
        public var cells: [Cell]
        /// The line carried on to the next row because it ran out of room.
        public var wraps = false
    }

    public private(set) var cols: Int, rows: Int
    public private(set) var grid: [Row]
    public private(set) var history: [Row] = []
    /// How many lines have ever dropped off the start of the history.
    public private(set) var dropped = 0
    public private(set) var x = 0, y = 0
    public private(set) var title = ""
    public private(set) var showsCursor = true
    public private(set) var appCursor = false, pastes = false, focuses = false
    /// 0 off, 1 clicks, 2 drags, 3 every move.
    public private(set) var mouse = 0
    public private(set) var mouseSGR = false
    /// The program is halfway through drawing.
    public private(set) var syncing = false
    public private(set) var isAlt = false
    /// Answers the program is waiting for.
    public var reply: (String) -> Void = { _ in }

    private var style = Style()
    private var pending = false, autowrap = true, origin = false
    private var top = 0, bottom: Int
    private var saved = (x: 0, y: 0, style: Style(), origin: false), savedAlt = (x: 0, y: 0, style: Style(), origin: false)
    private var main: [Row] = []
    private var lines = false        // the old line-drawing letters
    private var last = " "
    private let limit = 2000

    private enum State { case ground, escape, charset(UInt8), csi, osc, oscEnd, skip, skipEnd }
    private var state = State.ground
    private var collected: [UInt8] = []
    private var letter: [UInt8] = [], need = 0

    public init(cols: Int, rows: Int) {
        self.cols = max(2, cols); self.rows = max(2, rows)
        bottom = self.rows - 1
        grid = []
        grid = (0..<self.rows).map { _ in blank() }
    }

    private func blank() -> Row { Row(cells: Array(repeating: empty, count: cols)) }
    /// Cleared cells keep the background colour, as xterm does.
    private var empty: Cell { var c = Cell(); c.style.bg = style.bg; return c }

    public func resize(cols c: Int, rows r: Int) {
        let c = max(2, c), r = max(2, r)
        guard c != cols || r != rows else { return }
        func fit(_ g: inout [Row], cursor: Int?) {
            for i in g.indices {
                if g[i].cells.count > c { g[i].cells.removeLast(g[i].cells.count - c); if g[i].cells[c - 1].width == 2 { g[i].cells[c - 1] = Cell() } }
                else { g[i].cells += Array(repeating: Cell(), count: c - g[i].cells.count) }
            }
            while g.count > r {
                // give up empty rows at the bottom before pushing anything off the top
                if let cursor, cursor < g.count - 1, g.last!.cells.allSatisfy({ $0.text == " " }) { g.removeLast() }
                else { let gone = g.removeFirst(); if cursor != nil, !isAlt { keep(gone); y = max(0, y - 1) } }
            }
            while g.count < r { g.append(Row(cells: Array(repeating: Cell(), count: c))) }
        }
        fit(&grid, cursor: y)
        if isAlt { fit(&main, cursor: nil) }
        cols = c; rows = r
        top = 0; bottom = r - 1
        x = min(x, c - 1); y = min(y, r - 1)
        pending = false
    }

    // MARK: bytes in

    public func feed(_ bytes: some Sequence<UInt8>) { for b in bytes { step(b) } }
    public func feed(_ s: String) { feed(Array(s.utf8)) }

    private func step(_ b: UInt8) {
        switch state {
        case .ground:
            if need > 0 {
                if b & 0xC0 == 0x80 {
                    letter.append(b); need -= 1
                    if need == 0 { for s in String(decoding: letter, as: UTF8.self).unicodeScalars { put(s) }; letter = [] }
                    return
                }
                need = 0; letter = []; put("\u{FFFD}")
            }
            switch b {
            case 0x20..<0x7F: put(Unicode.Scalar(b))
            case 0xC2..<0xE0: letter = [b]; need = 1
            case 0xE0..<0xF0: letter = [b]; need = 2
            case 0xF0..<0xF5: letter = [b]; need = 3
            case 0x80...: put("\u{FFFD}")
            default: control(b)
            }
        case .escape:
            state = .ground
            switch b {
            case 0x5B: collected = []; state = .csi
            case 0x5D: collected = []; state = .osc
            case 0x50, 0x58, 0x5E, 0x5F: state = .skip
            case 0x28, 0x29, 0x2A, 0x2B, 0x23, 0x20, 0x25: state = .charset(b)
            case 0x37: save()
            case 0x38: restore()
            case 0x44: feedLine()
            case 0x45: x = 0; feedLine()
            case 0x4D: pending = false; if y == top { scroll(down: 1) } else { y = max(0, y - 1) }
            case 0x63: reset()
            case 0x1B: state = .escape
            default: break
            }
        case .charset(let which):
            if which == 0x28 { lines = b == 0x30 }
            state = .ground
        case .csi:
            switch b {
            case 0x40...0x7E: state = .ground; csi(b)
            case 0x20..<0x40: if collected.count < 256 { collected.append(b) }
            case 0x1B: state = .escape
            case 0x18, 0x1A: state = .ground
            default: control(b)
            }
        case .osc:
            if b == 0x07 { state = .ground; osc() } else if b == 0x1B { state = .oscEnd } else if collected.count < 4096 { collected.append(b) }
        case .oscEnd: osc(); state = b == 0x5C ? .ground : .escape; if b != 0x5C { step(b) }
        case .skip: if b == 0x1B { state = .skipEnd } else if b == 0x07 || b == 0x18 { state = .ground }
        case .skipEnd: state = b == 0x5C ? .ground : .skip
        }
    }

    private func control(_ b: UInt8) {
        switch b {
        case 0x08: pending = false; x = max(0, x - 1)
        case 0x09: x = min(cols - 1, (x / 8 + 1) * 8)
        case 0x0A, 0x0B, 0x0C: feedLine()
        case 0x0D: pending = false; x = 0
        case 0x0E: lines = true
        case 0x0F: lines = false
        case 0x1B: state = .escape
        default: break
        }
    }

    // MARK: letters

    private static let drawing: [Unicode.Scalar: Unicode.Scalar] = ["j": "┘", "k": "┐", "l": "┌", "m": "└", "n": "┼", "q": "─", "t": "├", "u": "┤", "v": "┴", "w": "┬", "x": "│", "a": "▒", "`": "◆", "~": "·", "f": "°", "g": "±"]

    /// How many cells a letter takes: 0 for marks that sit on the one before.
    public static func width(_ s: Unicode.Scalar) -> Int {
        let v = s.value
        if v < 0x300 { return v == 0xAD ? 0 : 1 }
        if v == 0x200B || v == 0x200C || v == 0x200D || v == 0x2060 || (0xFE00...0xFE0F).contains(v) || (0x1F3FB...0x1F3FF).contains(v) || (0xE0000...0xE0FFF).contains(v) { return 0 }
        switch s.properties.generalCategory { case .nonspacingMark, .enclosingMark, .format: return 0; default: break }
        if s.properties.isEmojiPresentation { return 2 }
        switch v {
        case 0x1100...0x115F, 0x2E80...0x303E, 0x3041...0x33FF, 0x3400...0x4DBF, 0x4E00...0x9FFF, 0xA000...0xA4CF, 0xA960...0xA97F, 0xAC00...0xD7A3, 0xF900...0xFAFF, 0xFE30...0xFE6F, 0xFF00...0xFF60, 0xFFE0...0xFFE6, 0x20000...0x3FFFD: return 2
        default: return 1
        }
    }

    private func put(_ raw: Unicode.Scalar) {
        let s = lines ? Self.drawing[raw] ?? raw : raw
        let w = Self.width(s)
        // the letter this one might join on to
        var before = pending ? x : x - 1
        if before >= 0, grid[y].cells[before].width == 0 { before -= 1 }
        if before >= 0, w == 0 || (grid[y].cells[before].text.unicodeScalars.last == "\u{200D}") {
            guard grid[y].cells[before].text.utf8.count < 64 else { return }
            grid[y].cells[before].text.unicodeScalars.append(s)
            // ❤ becomes a wide ❤️
            if s.value == 0xFE0F, grid[y].cells[before].width == 1, before == x - 1, x < cols, grid[y].cells[before].text.unicodeScalars.first!.properties.isEmoji, grid[y].cells[before].text.unicodeScalars.first!.value > 0xFF {
                grid[y].cells[before].width = 2
                var tail = Cell(); tail.text = ""; tail.width = 0; tail.style = grid[y].cells[before].style
                grid[y].cells[x] = tail
                advance(1)
            }
            return
        }
        if w == 0 { return }
        if pending || (w == 2 && x == cols - 1) {
            if autowrap { grid[y].wraps = true; x = 0; feedLine() } else { x = cols - w }
            pending = false
        }
        clearHalves(x, w)
        var c = Cell()
        c.text = String(s); c.width = UInt8(w); c.style = style
        last = c.text
        grid[y].cells[x] = c
        if w == 2 { c.text = ""; c.width = 0; grid[y].cells[x + 1] = c }
        advance(w)
    }

    private func advance(_ n: Int) { x += n; if x >= cols { x = cols - 1; pending = true } }

    /// Writing over one half of a wide letter wipes the other half.
    private func clearHalves(_ at: Int, _ n: Int) {
        if grid[y].cells[at].width == 0, at > 0 { grid[y].cells[at - 1] = Cell() }
        let end = at + n
        if end < cols, grid[y].cells[end].width == 0 { grid[y].cells[end] = Cell() }
    }

    // MARK: moving

    private func keep(_ r: Row) {
        var r = r
        while let c = r.cells.last, c == Cell() { r.cells.removeLast() }
        history.append(r)
        // in chunks, as taking one off the front each time is slow
        if history.count > limit + 200 { history.removeFirst(200); dropped += 200 }
    }

    private func feedLine() {
        pending = false
        if y == bottom { scroll(up: 1) } else if y < rows - 1 { y += 1 }
    }
    private func scroll(up n: Int) {
        for _ in 0..<min(n, bottom - top + 1) {
            let r = grid.remove(at: top)
            if top == 0, !isAlt { keep(r) }
            grid.insert(blank(), at: bottom)
        }
    }
    private func scroll(down n: Int) { for _ in 0..<min(n, bottom - top + 1) { grid.remove(at: bottom); grid.insert(blank(), at: top) } }

    private func save() { saved = (x, y, style, origin) }
    private func restore() { x = min(saved.x, cols - 1); y = min(saved.y, rows - 1); style = saved.style; origin = saved.origin; pending = false }

    private func reset() {
        style = Style(); x = 0; y = 0; top = 0; bottom = rows - 1; pending = false; autowrap = true; origin = false; lines = false
        if isAlt { swap(false) }
        grid = (0..<rows).map { _ in blank() }
        calm()
        save()
    }

    /// Back to plain input, for when a program ends without tidying up.
    public func calm() { showsCursor = true; appCursor = false; pastes = false; focuses = false; mouse = 0; mouseSGR = false; syncing = false }

    public func clear() {
        history = []; dropped = 0
        let line = grid[y]
        grid = (0..<rows).map { _ in blank() }
        grid[0] = line
        y = 0
    }

    private func swap(_ on: Bool) {
        guard on != isAlt else { return }
        isAlt = on
        if on { main = grid; grid = (0..<rows).map { _ in blank() } } else { grid = main; main = [] }
        top = 0; bottom = rows - 1; pending = false
    }

    // MARK: sequences

    private func csi(_ end: UInt8) {
        var body = collected[...]
        var mark: UInt8 = 0
        if let f = body.first, (0x3C...0x3F).contains(f) { mark = f; body = body.dropFirst() }
        var between: UInt8 = 0
        while let l = body.last, l < 0x30 { between = l; body = body.dropLast() }
        let groups = body.split(separator: UInt8(ascii: ";"), omittingEmptySubsequences: false).map { $0.split(separator: UInt8(ascii: ":"), omittingEmptySubsequences: false).map { Int(String(decoding: $0, as: UTF8.self)) } }
        let n = groups.map { min(max(($0.first ?? nil) ?? 0, 0), 65535) }
        let first = n.first ?? 0, one = max(1, first)

        if mark == UInt8(ascii: "?") {
            switch end {
            case UInt8(ascii: "h"): n.forEach { mode($0, true) }
            case UInt8(ascii: "l"): n.forEach { mode($0, false) }
            case UInt8(ascii: "p") where between == UInt8(ascii: "$"): reply("\u{1B}[?\(first);\(first == 2026 ? (syncing ? 1 : 2) : first == 2004 ? (pastes ? 1 : 2) : 0)$y")
            case UInt8(ascii: "J"): erase(first)
            case UInt8(ascii: "K"): eraseLine(first)
            default: break
            }
            return
        }
        if mark == UInt8(ascii: ">") { if end == UInt8(ascii: "c") { reply("\u{1B}[>0;1;0c") }; return }
        guard mark == 0, between == 0 else { return }

        let row = origin ? top : 0
        switch end {
        case UInt8(ascii: "@"):
            pending = false; clearHalves(x, 0)
            let k = min(one, cols - x); grid[y].cells.removeLast(k); grid[y].cells.insert(contentsOf: Array(repeating: empty, count: k), at: x)
        case UInt8(ascii: "P"):
            pending = false; clearHalves(x, 0)
            let k = min(one, cols - x); grid[y].cells.removeSubrange(x..<(x + k)); grid[y].cells += Array(repeating: empty, count: k)
        case UInt8(ascii: "X"): pending = false; let k = min(one, cols - x); clearHalves(x, k); for i in x..<(x + k) { grid[y].cells[i] = empty }
        case UInt8(ascii: "A"): pending = false; y = max(y >= top ? top : 0, y - one)
        case UInt8(ascii: "B"), UInt8(ascii: "e"): pending = false; y = min(y <= bottom ? bottom : rows - 1, y + one)
        case UInt8(ascii: "C"), UInt8(ascii: "a"): pending = false; x = min(cols - 1, x + one)
        case UInt8(ascii: "D"): pending = false; x = max(0, x - one)
        case UInt8(ascii: "E"): pending = false; x = 0; y = min(y <= bottom ? bottom : rows - 1, y + one)
        case UInt8(ascii: "F"): pending = false; x = 0; y = max(y >= top ? top : 0, y - one)
        case UInt8(ascii: "G"), UInt8(ascii: "`"): pending = false; x = min(cols, one) - 1
        case UInt8(ascii: "d"): pending = false; y = min(rows - 1, row + one - 1)
        case UInt8(ascii: "H"), UInt8(ascii: "f"): pending = false; y = min(rows - 1, row + one - 1); x = min(cols, max(1, n.count > 1 ? n[1] : 1)) - 1
        case UInt8(ascii: "J"): erase(first)
        case UInt8(ascii: "K"): eraseLine(first)
        case UInt8(ascii: "L"): if (top...bottom).contains(y) { pending = false; for _ in 0..<min(one, bottom - y + 1) { grid.remove(at: bottom); grid.insert(blank(), at: y) } }
        case UInt8(ascii: "M"): if (top...bottom).contains(y) { pending = false; for _ in 0..<min(one, bottom - y + 1) { grid.remove(at: y); grid.insert(blank(), at: bottom) } }
        case UInt8(ascii: "S"): scroll(up: one)
        case UInt8(ascii: "T"): scroll(down: one)
        case UInt8(ascii: "Z"): pending = false; for _ in 0..<min(one, cols) { x = max(0, (x - 1) / 8 * 8) }
        case UInt8(ascii: "b"): let l = last; for _ in 0..<min(one, cols * rows) { l.unicodeScalars.forEach(put) }
        case UInt8(ascii: "c"): reply("\u{1B}[?62;22c")
        case UInt8(ascii: "n"): if first == 5 { reply("\u{1B}[0n") } else if first == 6 { reply("\u{1B}[\(y - row + 1);\(x + 1)R") }
        case UInt8(ascii: "t"): if first == 18 { reply("\u{1B}[8;\(rows);\(cols)t") }
        case UInt8(ascii: "r"):
            let t = one - 1, b = min(rows, n.count > 1 && n[1] > 0 ? n[1] : rows) - 1
            if t < b { top = t; bottom = b; x = 0; y = origin ? top : 0; pending = false }
        case UInt8(ascii: "s"): save()
        case UInt8(ascii: "u"): restore()
        case UInt8(ascii: "m"): paint(groups)
        default: break
        }
    }

    private func erase(_ how: Int) {
        pending = false
        switch how {
        case 0: eraseLine(0); for i in (y + 1)..<max(y + 1, rows) { grid[i] = blank() }
        case 1: eraseLine(1); for i in 0..<y { grid[i] = blank() }
        case 2: for i in 0..<rows { grid[i] = blank() }
        case 3: history = []; dropped = 0
        default: break
        }
    }
    private func eraseLine(_ how: Int) {
        pending = false
        let r = how == 0 ? x..<cols : how == 1 ? 0..<(x + 1) : 0..<cols
        clearHalves(r.lowerBound, r.count)
        for i in r { grid[y].cells[i] = empty }
        if how != 1 { grid[y].wraps = false }
    }

    private func mode(_ n: Int, _ on: Bool) {
        switch n {
        case 1: appCursor = on
        case 6: origin = on; x = 0; y = on ? top : 0; pending = false
        case 7: autowrap = on
        case 25: showsCursor = on
        case 9, 1000: mouse = on ? 1 : 0
        case 1002: mouse = on ? 2 : 0
        case 1003: mouse = on ? 3 : 0
        case 1004: focuses = on
        case 1006: mouseSGR = on
        case 47, 1047: swap(on)
        case 1048: on ? save() : restore()
        case 1049: if on { if !isAlt { savedAlt = (x, y, style, origin) }; swap(true) } else if isAlt { swap(false); saved = savedAlt; restore() }
        case 2004: pastes = on
        case 2026: syncing = on
        default: break
        }
    }

    private func paint(_ g: [[Int?]]) {
        if g.isEmpty { style = Style(); return }
        var i = 0
        while i < g.count {
            let p = g[i], c = (p.first ?? nil) ?? 0
            switch c {
            case 0: style = Style()
            case 1: style.bold = true
            case 2: style.dim = true
            case 3: style.italic = true
            case 4: style.underline = !(p.count > 1 && p[1] == 0)
            case 7: style.inverse = true
            case 8: style.hidden = true
            case 9: style.strike = true
            case 21: style.underline = true
            case 22: style.bold = false; style.dim = false
            case 23: style.italic = false
            case 24: style.underline = false
            case 27: style.inverse = false
            case 28: style.hidden = false
            case 29: style.strike = false
            case 30...37: style.fg = Int32(c - 30)
            case 39: style.fg = -1
            case 40...47: style.bg = Int32(c - 40)
            case 49: style.bg = -1
            case 90...97: style.fg = Int32(c - 82)
            case 100...107: style.bg = Int32(c - 92)
            case 38, 48, 58:
                var colour: Int32?
                if p.count > 2 {
                    if p[1] == 5 { colour = Int32((p[2] ?? 0) & 255) } else if p[1] == 2, p.count >= 5 { let v = p.suffix(3).map { ($0 ?? 0) & 255 }; colour = Int32(0x1000000 | v[0] << 16 | v[1] << 8 | v[2]) }
                } else {
                    let at = { (k: Int) in k < g.count ? ((g[k].first ?? nil) ?? 0) & 255 : 0 }
                    if at(i + 1) == 5 { colour = Int32(at(i + 2)); i += 2 } else if at(i + 1) == 2 { colour = Int32(0x1000000 | at(i + 2) << 16 | at(i + 3) << 8 | at(i + 4)); i += 4 }
                }
                if let colour { if c == 38 { style.fg = colour } else if c == 48 { style.bg = colour } }
            default: break
            }
            i += 1
        }
    }

    private func osc() {
        let s = String(decoding: collected, as: UTF8.self)
        guard let cut = s.firstIndex(of: ";") else { return }
        let rest = s[s.index(after: cut)...]
        switch s[..<cut] {
        case "0", "2": title = String(String.UnicodeScalarView(rest.unicodeScalars.filter { $0.properties.generalCategory != .control }).prefix(200))
        // programs ask, to pick light or dark colours. the clipboard (52) is left alone on purpose.
        case "10" where rest == "?": reply("\u{1B}]10;rgb:ecec/ecec/efef\u{1B}\\")
        case "11" where rest == "?": reply("\u{1B}]11;rgb:1616/1616/1a1a\u{1B}\\")
        default: break
        }
    }

    // MARK: reading back

    /// Any row, counting from the start of the history.
    public func row(_ i: Int) -> Row? { i < 0 ? nil : i < history.count ? history[i] : i - history.count < rows ? grid[i - history.count] : nil }

    /// The words between two places, with wrapped lines joined back up.
    public func text(from a: (row: Int, col: Int), to b: (row: Int, col: Int)) -> String {
        let (a, b) = (a.row, a.col) <= (b.row, b.col) ? (a, b) : (b, a)
        var out = ""
        for r in a.row...max(a.row, b.row) {
            guard let line = row(r) else { continue }
            let from = r == a.row ? a.col : 0, to = r == b.row ? min(b.col + 1, line.cells.count) : line.cells.count
            var s = from < to ? line.cells[from..<to].map(\.text).joined() : ""
            if !line.wraps || r == b.row { while s.last == " " { s.removeLast() } }
            out += s
            if r < b.row, !line.wraps { out += "\n" }
        }
        return out
    }

    /// The whole screen as plain lines.
    public var screen: [String] { grid.map { r in var s = r.cells.map(\.text).joined(); while s.last == " " { s.removeLast() }; return s } }
}
