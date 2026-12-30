import CWindows
import Foundation
import PotassiumCore

/// How it looks. The same sizes and colours as the mac app.
enum Draw {
    static let width = 750.0, height = 474.0, margin = 34.0, radius = 26.0
    private static let window: UInt32 = 0xFF0F0F11, text: UInt32 = 0xFFF2F2F4, dim: UInt32 = 0xFFA1A1AA, faint: UInt32 = 0xFF82828B, glyph: UInt32 = 0xFFECECEF, danger: UInt32 = 0xFFFF8178
    private static func over(_ a: Double) -> UInt32 { UInt32(a * 255) << 24 | 0xFFFFFF }
    private static let row = 38.0, head = 28.0, sum = 92.0, top = 64.0, bottom = 58.0

    /// Set when the arrow keys moved, so the list scrolls to match.
    static var follow = false
    private static var spots: [(y: Double, h: Double, row: Int)] = []
    private static var full = 0.0
    private static var sheetSpots: [(y: Double, h: Double, row: Int)] = []
    private static var sheetBox = (x: 0.0, y: 0.0, w: 0.0, h: 0.0), actionsBox = (x: 0.0, w: 0.0)
    private static var last = (x: -1.0, y: -1.0)
    private static var fieldX: Double { Launcher.shared.mode == .root ? 52 : 62 }
    private static var slide = 0.0        // how far long text has moved left

    // MARK: pieces

    static func width(_ s: String, _ size: Double, _ weight: Int32) -> Double { Win.with(s) { pw_measure($0, size, weight) } }
    private static func write(_ s: String, _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ size: Double = 13, _ weight: Int32 = 500, _ c: UInt32 = text, align: Int32 = 0, emoji: Bool = false) {
        Win.with(s) { pw_text($0, x, y, w, h, size, weight, c, align, emoji ? 1 : 0) }
    }

    private static var shapes: [Glyph: [LinePath.Step]] = [:]
    static func icon(_ g: Glyph, _ x: Double, _ y: Double, _ size: Double, _ c: UInt32, line: Double = 2) {
        let steps = shapes[g] ?? LinePath.read(g.rawValue) ?? []
        shapes[g] = steps
        pw_path_begin(x, y, size / 24)
        for s in steps {
            switch s {
            case .move(let x, let y): pw_path_move(x, y)
            case .line(let x, let y): pw_path_line(x, y)
            case .curve(let a, let b, let c, let d, let x, let y): pw_path_curve(a, b, c, d, x, y)
            case .arc(let rx, let ry, let large, let sweep, let x, let y): pw_path_arc(rx, ry, large ? 1 : 0, sweep ? 1 : 0, x, y)
            case .close: pw_path_close()
            }
        }
        pw_path_end(line, c)
    }

    private static func caps(_ keys: [String], right: Double, _ y: Double) -> Double {
        var x = right
        for k in keys.reversed() {
            let w = max(20, width(k, 11.5, 500) + 8)
            x -= w
            pw_fill(x, y, w, 20, 5, over(0.055))
            pw_outline(x, y, w, 20, 5, 1, over(0.1))
            write(k, x, y, w, 20, k == "↵" ? 15 : 11.5, 500, dim, align: 1)
            x -= 3
        }
        return x + 3
    }

    // MARK: the little message

    static func hud() {
        let w = HUD.width, h = HUD.height
        pw_fill(0, 0, w, h, h / 2, 0xF20F0F11)
        pw_outline(0, 0, w, h, h / 2, 1, over(0.12))
        write(HUD.text, 16, 0, w - 32, h, 13, 600, HUD.bad ? danger : text, align: 1)
    }

    // MARK: the launcher

    static func panel() {
        let l = Launcher.shared, m = margin
        for i in stride(from: 26.0, to: 0, by: -2) { pw_fill(m - i, m - i + 8, width + i * 2, height + i * 2, radius + i, UInt32(5) << 24) }
        pw_fill(m, m, width, height, radius, window)
        pw_clip(m, m, width, height, radius)
        list(l)
        header(l)
        footer(l)
        if l.sheet != nil { actions(l) }
        pw_unclip()
        pw_outline(m, m, width, height, radius, 1, over(0.09))
    }

    private static func header(_ l: Launcher) {
        let m = margin
        if l.mode == .root { icon(.mark, m + 15, m + 21, 24, 0xEBF4F4F6, line: 2.2) } else { icon(.back, m + 22, m + 22, 20, dim) }
        let x = m + fieldX, w = Self.width - fieldX - 22, y = m + 12, h = 40.0, size = 18.0
        guard !l.typed.letters.isEmpty else {
            write(l.placeholder, x + 1, y, w, h, size, 400, faint)
            if l.caretOn { pw_fill(x - 1, y + 9, 1.8, 22, 0.9, text) }
            pw_caret(fieldX, 40)
            slide = 0
            return
        }
        let at = width(l.typed.before, size, 400)
        slide = min(max(slide, at - w + 8), at)
        slide = max(0, min(slide, width(l.typed.text, size, 400) - w + 8))
        pw_clip(x - 2, y, w + 4, h, 0)
        if !l.typed.range.isEmpty {
            let a = width(String(l.typed.letters[..<l.typed.range.lowerBound]), size, 400), b = width(String(l.typed.letters[..<l.typed.range.upperBound]), size, 400)
            pw_fill(x + a - slide, y + 8, b - a, 24, 4, over(0.22))
        }
        write(l.typed.text, x - slide, y, 100_000, h, size, 400)
        if l.caretOn { pw_fill(x + at - slide, y + 9, 1.8, 22, 0.9, text) }
        pw_unclip()
        pw_caret(fieldX + at - slide, 40)
    }

    private static func list(_ l: Launcher) {
        let m = margin
        spots = []
        var y = 0.0, n = 0
        var titles: [(String, Double)] = []
        for s in l.sections {
            if !s.title.isEmpty { titles.append((s.title, y)); y += head }
            for i in s.items { let h = i.calc == nil ? row : sum; spots.append((y, h, n)); y += h; n += 1 }
            y += 6
        }
        full = y
        let room = height - top - bottom
        if follow, spots.indices.contains(l.selected) {
            let s = spots[l.selected]
            // the first row brings its title with it
            let from = l.selected == 0 ? 0 : s.y
            if from < l.scroll { l.scroll = from } else if s.y + s.h > l.scroll + room { l.scroll = s.y + s.h - room }
        }
        follow = false
        l.scroll = max(0, min(l.scroll, full - room))

        if spots.isEmpty { return write(l.nothing, m, m + top, width, room, 13, 500, dim, align: 1) }
        pw_clip(m, m + top - 4, width, height - top + 4, 0)
        let start = m + top - l.scroll
        for (t, y) in titles where start + y > m + top - head && start + y < m + height { write(t, m + 18, start + y, width - 36, head, 12, 600, faint) }
        for (s, item) in zip(spots, l.rows) where start + s.y + s.h > m + top - 4 && start + s.y < m + height { draw(item, l, start + s.y, s.h, s.row == l.selected) }
        pw_unclip()
        pw_fade(m, m + height - bottom - 12, width, bottom + 12, 0, window & 0xFFFFFF, window)
    }

    private static func draw(_ i: Item, _ l: Launcher, _ y: Double, _ h: Double, _ on: Bool) {
        let x = margin + 10, w = width - 20
        if on { pw_fill(x, y, w, h, 10, over(0.11)) }
        if let c = i.calc {
            let half = (w - 40) / 2
            for (x, big, tag) in [(x, c.input, c.inputTag), (x + half + 40, c.output, c.outputTag)] {
                var size = 24.0
                while size > 12, width(big, size, 600) > half - 24 { size -= 1.5 }
                write(big, x + 12, y + 14, half - 24, 34, size, 600, align: 1)
                let t = width(tag, 11.5, 500) + 16
                pw_fill(x + (half - t) / 2, y + 56, t, 20, 6, over(0.08))
                write(tag, x + (half - t) / 2, y + 56, t, 20, 11.5, 500, dim, align: 1)
            }
            if let c = c.colour { pw_fill(x + half + 7, y + h / 2 - 13, 26, 26, 13, 0xFF000000 | c); pw_outline(x + half + 7, y + h / 2 - 13, 26, 26, 13, 1, over(0.2)) }
            else { icon(.arrow, x + half + 11, y + h / 2 - 9, 18, faint) }
            return
        }
        let px = x + 8, py = y + (h - 22) / 2
        switch i.picture {
        case .glyph(let g):
            pw_fade(px, py, 22, 22, 6, 0xFF34343B, 0xFF222227)
            icon(g, px + 4, py + 4, 14, glyph)
        case .file(let p):
            if let image = Pictures.shared.image(p) { pw_draw_image(image, px - 1, py - 1, 24) } else { pw_fill(px, py, 22, 22, 6, over(0.07)) }
        case .text(let t): write(t, px - 4, py - 4, 30, 30, 17, 400, align: 1, emoji: true)
        }
        var left = px + 34, right = x + w - 11
        let sure = i.actions.first.map { l.asking == i.id + $0.title } == true
        let kind = sure ? "press ↵ again" : i.kind
        if !kind.isEmpty {
            let k = min(width(kind, 13, 500), 240)
            write(kind, right - k - 2, y, k + 2, h, 13, 500, sure ? danger : dim, align: 2)
            right -= k + 16
        }
        let t = min(width(i.title, 13, 500) + 1, right - left)
        write(i.title, left, y, t, h)
        left += t + 12
        if !i.sub.isEmpty, right - left > 24 { write(i.sub, left, y, right - left, h, 13, 500, dim) }
    }

    private static func footer(_ l: Launcher) {
        let m = margin, y = m + height - 46, h = 36.0
        guard let a = l.current?.actions.first else { actionsBox = (0, 0); return }
        let many = (l.current?.actions.count ?? 0) > 1
        let verb = l.sheet == nil ? a.title : "choose", w1 = width(verb, 13, 600), w2 = width("actions", 13, 600)
        let k1 = 20.0, k2 = max(20, width("ctrl", 11.5, 500) + 8) + 23
        let total = 16 + w1 + 8 + k1 + (many ? 18 + w2 + 8 + k2 : 0) + 10
        var x = m + width - 10 - total
        pw_fill(x, y, total, h, h / 2, 0xF0202024)
        pw_outline(x, y, total, h, h / 2, 1, over(0.12))
        x += 16
        write(verb, x, y, w1 + 2, h, 13, 600)
        x += w1 + 8 + k1
        _ = caps(["↵"], right: x, y + 8)
        actionsBox = (0, 0)
        if many {
            x += 18
            actionsBox = (x - 9, w2 + 8 + k2 + 18)
            write("actions", x, y, w2 + 2, h, 13, 600)
            _ = caps(["ctrl", "K"], right: x + w2 + 8 + k2, y + 8)
        }
    }

    private static func actions(_ l: Launcher) {
        guard let all = l.current?.actions, let on = l.sheet, let item = l.current else { return }
        let w = 290.0, h = Double(all.count) * 36 + 12, x = margin + width - 10 - w, y = margin + height - 54 - h
        sheetBox = (x, y, w, h)
        sheetSpots = []
        pw_fill(x, y, w, h, 16, 0xFA1B1B1F)
        pw_outline(x, y, w, h, 16, 1, over(0.14))
        for (n, a) in all.enumerated() {
            let ry = y + 6 + Double(n) * 36, sure = l.asking == item.id + a.title
            sheetSpots.append((ry, 36, n))
            if n == on { pw_fill(x + 6, ry, w - 12, 36, 10, over(0.11)) }
            icon(a.glyph, x + 16, ry + 11, 14, sure ? danger : glyph)
            write(sure ? "press ↵ again" : a.title, x + 40, ry, w - 120, 36, 13, 500, sure ? danger : text)
            if let k = a.key { _ = caps(k.caps, right: x + w - 14, ry + 8) }
        }
    }

    // MARK: the mouse

    /// x and y are inside the panel.
    static func mouse(_ kind: Int32, _ x: Double, _ y: Double) {
        let l = Launcher.shared, px = x + margin, py = y + margin
        if kind == 2 { if l.sheet == nil { l.scroll -= y * row * 2; pw_redraw() }; return }
        // windows says the pointer moved when a window opens under it, and it hasn't
        if kind == 0 { let still = last == (x, y) || last.x == -1; last = (x, y); if still { return } }
        guard x >= 0, y >= 0, x <= width, y <= height else { if kind == 1 { l.close() }; return }
        if l.sheet != nil {
            let hit = sheetSpots.first { py >= $0.y && py < $0.y + $0.h && px >= sheetBox.x && px <= sheetBox.x + sheetBox.w }
            if kind == 0 { if let hit { l.pointSheet(hit.row) } } else if let hit { l.run(hit.row) } else { l.toggleSheet() }
            return
        }
        if y < top - 4 {
            guard kind == 1 else { return }
            if x < fieldX - 8 { if l.mode != .root { l.back() }; return }
            // counted in utf-16 there, and in letters here
            let units = Int(Win.with(l.typed.text) { pw_hit($0, 18, 400, x - fieldX + slide) })
            var seen = 0, n = 0
            for c in l.typed.letters { if seen >= units { break }; seen += c.utf16.count; n += 1 }
            return l.putCaret(n, selecting: false)
        }
        if y > height - bottom + 8 {
            if kind == 1 { if actionsBox.w > 0, px >= actionsBox.x, px <= actionsBox.x + actionsBox.w { l.toggleSheet() } else if px > actionsBox.x - 160, x > width / 2 { l.run(0) } }
            return
        }
        let at = y - top + l.scroll
        guard let hit = spots.first(where: { at >= $0.y && at < $0.y + $0.h }) else { return }
        kind == 0 ? l.point(hit.row) : l.pick(hit.row)
    }
    static func opened() { last = (-1, -1) }
}
