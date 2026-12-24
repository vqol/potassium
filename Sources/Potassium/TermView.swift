import AppKit
import PotassiumCore
import SwiftUI

struct TerminalView: NSViewRepresentable {
    let size: Double
    func makeNSView(context: Context) -> TermView { TermView() }
    func updateNSView(_ v: TermView, context: Context) { v.show(Terms.shared.current, size: size) }
}

/// Draws a terminal's screen and passes on every key.
final class TermView: NSView, @preconcurrency NSTextInputClient {
    private weak var tab: Term?
    private var regular = NSFont.monospacedSystemFont(ofSize: 12, weight: .regular), bold = NSFont.monospacedSystemFont(ofSize: 12, weight: .bold)
    private var cell = NSSize(width: 7, height: 15), rise: CGFloat = 3
    private let inset = NSSize(width: 12, height: 6)
    /// Lines scrolled up from the bottom.
    private var back = 0, wheel = 0.0
    private var from: (row: Int, col: Int)?, to: (row: Int, col: Int)?
    private var marked = ""
    private var due = false
    private var seen = 0

    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override var mouseDownCanMoveWindow: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); window?.makeFirstResponder(self) }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .iBeam) }

    private var vt: VT? { tab?.screen }

    func show(_ t: Term?, size: Double) {
        if regular.pointSize != size {
            regular = .monospacedSystemFont(ofSize: size, weight: .regular); bold = .monospacedSystemFont(ofSize: size, weight: .bold)
            measure()
        }
        guard t !== tab else { return }
        tab?.changed = {}
        tab = t
        back = 0; from = nil; to = nil; marked = ""
        t?.changed = { [weak self] in self?.refresh() }
        measure()
        window?.makeFirstResponder(self)
        needsDisplay = true
    }

    private func measure() {
        cell = NSSize(width: ("0" as NSString).size(withAttributes: [.font: regular]).width, height: ceil(regular.ascender - regular.descender + regular.leading) + 1)
        rise = ceil(-regular.descender)
        fit()
    }
    override func setFrameSize(_ s: NSSize) { super.setFrameSize(s); fit() }
    private func fit() {
        guard bounds.width > 60, bounds.height > 60 else { return }
        tab?.resize(Int((bounds.width - inset.width * 2) / cell.width), Int((bounds.height - inset.height * 2) / cell.height))
        needsDisplay = true
    }

    /// At most once a frame, and not halfway through a program's drawing.
    private func refresh() {
        guard !due else { return }
        due = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.012) { [weak self] in MainActor.assumeIsolated { self?.settle(0) } }
    }
    private func settle(_ tries: Int) {
        if vt?.syncing == true, tries < 8 { return DispatchQueue.main.asyncAfter(deadline: .now() + 0.012) { [weak self] in MainActor.assumeIsolated { self?.settle(tries + 1) } } }
        due = false
        guard let vt else { return }
        // stay on the same lines while you're scrolled up
        let total = vt.dropped + vt.history.count
        if back > 0 { back = min(vt.history.count, max(0, back + total - seen)) }
        seen = total
        needsDisplay = true
    }

    // MARK: drawing

    private static let basic: [UInt32] = [0x3A3A42, 0xFF7A85, 0x7FD992, 0xF2CC74, 0x82AEFF, 0xD596F5, 0x74D3DE, 0xD6D6DB, 0x82828D, 0xFF99A1, 0xA0EBAF, 0xFFE09A, 0xA6C6FF, 0xE5B8FA, 0x9CE6EE, 0xFFFFFF]
    private static let ink = NSColor(white: 0.93, alpha: 1)
    private static func paint(_ n: Int32) -> NSColor {
        let v: UInt32
        if n >= 0x1000000 { v = UInt32(n & 0xFFFFFF) }
        else if n < 16 { v = basic[Int(max(0, n))] }
        else if n < 232 { let k = n - 16, f = { (x: Int32) in UInt32(x == 0 ? 0 : 55 + x * 40) }; v = f(k / 36) << 16 | f(k / 6 % 6) << 8 | f(k % 6) }
        else { let g = UInt32(8 + (n - 232) * 10); v = g << 16 | g << 8 | g }
        return NSColor(srgbRed: Double(v >> 16) / 255, green: Double(v >> 8 & 255) / 255, blue: Double(v & 255) / 255, alpha: 1)
    }

    override func draw(_ dirty: NSRect) {
        guard let vt, let c = NSGraphicsContext.current?.cgContext else { return }
        let first = vt.history.count - back
        let a = from.flatMap { f in to.map { t in (f.row, f.col) <= (t.row, t.col) ? (f, t) : (t, f) } }
        for r in 0..<vt.rows {
            guard let line = vt.row(first + r) else { continue }
            let y = inset.height + CGFloat(r) * cell.height
            var i = 0
            while i < line.cells.count {
                let s = line.cells[i].style
                var j = i + 1
                while j < line.cells.count, line.cells[j].style == s { j += 1 }
                draw(line, i, j, s, y, c)
                i = j
            }
            if let (s, e) = a, (s.row...e.row).contains(first + r) {
                let l = first + r == s.row ? s.col : 0, h = first + r == e.row ? e.col + 1 : vt.cols
                NSColor(srgbRed: 0.55, green: 0.68, blue: 1, alpha: 0.32).setFill()
                NSRect(x: inset.width + CGFloat(l) * cell.width, y: y, width: CGFloat(max(0, h - l)) * cell.width, height: cell.height).fill(using: .sourceOver)
            }
        }
        cursor(vt, c)
        if back > 0 {
            let h = max(24, bounds.height * CGFloat(vt.rows) / CGFloat(vt.history.count + vt.rows)), t = (bounds.height - h) * CGFloat(first) / CGFloat(max(1, vt.history.count))
            NSColor(white: 1, alpha: 0.25).setFill()
            NSBezierPath(roundedRect: NSRect(x: bounds.maxX - 6, y: t, width: 3, height: h), xRadius: 1.5, yRadius: 1.5).fill()
        }
    }

    private func draw(_ line: VT.Row, _ i: Int, _ j: Int, _ s: VT.Style, _ y: CGFloat, _ c: CGContext) {
        var fg = s.fg < 0 ? Self.ink : Self.paint(s.bold && s.fg < 8 ? s.fg + 8 : s.fg), bg = s.bg < 0 ? nil : Self.paint(s.bg)
        if s.inverse { (fg, bg) = (bg ?? NSColor(white: 0.09, alpha: 1), fg) }
        if s.dim { fg = fg.withAlphaComponent(0.55) }
        let x = inset.width + CGFloat(i) * cell.width
        if let bg { bg.setFill(); NSRect(x: x, y: y, width: CGFloat(j - i) * cell.width, height: cell.height).fill() }
        if s.hidden { return }
        var look: [NSAttributedString.Key: Any] = [.font: s.bold ? bold : regular, .foregroundColor: fg, .ligature: 0]
        if s.underline { look[.underlineStyle] = NSUnderlineStyle.single.rawValue }
        if s.strike { look[.strikethroughStyle] = NSUnderlineStyle.single.rawValue }
        if s.italic { look[.obliqueness] = 0.18 }
        // plain letters go together; anything else gets its own cell, so nothing drifts out of line
        var k = i
        while k < j {
            let t = line.cells[k].text
            if t.isEmpty { k += 1; continue }
            let v = t.unicodeScalars.first!.value
            if (0x2580...0x259F).contains(v) { block(v, inset.width + CGFloat(k) * cell.width, y, fg); k += 1; continue }
            var run = t, n = k + 1
            if v < 0x7F, t.utf8.count == 1 { while n < j, line.cells[n].text.utf8.count == 1 { run += line.cells[n].text; n += 1 } }
            if s.underline || s.strike || run.contains(where: { $0 != " " }) {
                let l = CTLineCreateWithAttributedString(NSAttributedString(string: run, attributes: look))
                c.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
                c.textPosition = CGPoint(x: inset.width + CGFloat(k) * cell.width, y: y + cell.height - rise)
                CTLineDraw(l, c)
            }
            k = n
        }
    }

    /// Blocks are drawn as shapes, so pictures made of them have no gaps.
    private func block(_ v: UInt32, _ x: CGFloat, _ y: CGFloat, _ colour: NSColor) {
        colour.setFill()
        let w = cell.width, h = cell.height
        func fill(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat) { NSRect(x: x + a * w, y: y + b * h, width: c * w, height: d * h).fill(using: .sourceOver) }
        switch v {
        case 0x2580: fill(0, 0, 1, 0.5)
        case 0x2581...0x2588: let n = CGFloat(v - 0x2580) / 8; fill(0, 1 - n, 1, n)
        case 0x2589...0x258F: fill(0, 0, CGFloat(0x2590 - v) / 8, 1)
        case 0x2590: fill(0.5, 0, 0.5, 1)
        case 0x2591...0x2593: colour.withAlphaComponent(colour.alphaComponent * CGFloat(v - 0x2590) / 4).setFill(); fill(0, 0, 1, 1)
        case 0x2594: fill(0, 0, 1, 0.125)
        case 0x2595: fill(0.875, 0, 0.125, 1)
        default:
            // which quarters are filled: top left, top right, bottom left, bottom right
            let q: [UInt8] = [0b0010, 0b0001, 0b1000, 0b1011, 0b1001, 0b1110, 0b1101, 0b0100, 0b0110, 0b0111], b = q[Int(v - 0x2596)]
            if b & 8 != 0 { fill(0, 0, 0.5, 0.5) }; if b & 4 != 0 { fill(0.5, 0, 0.5, 0.5) }; if b & 2 != 0 { fill(0, 0.5, 0.5, 0.5) }; if b & 1 != 0 { fill(0.5, 0.5, 0.5, 0.5) }
        }
    }

    private func spot(_ vt: VT) -> NSRect { NSRect(x: inset.width + CGFloat(vt.x) * cell.width, y: inset.height + CGFloat(vt.y + back) * cell.height, width: cell.width, height: cell.height) }

    private func cursor(_ vt: VT, _ c: CGContext) {
        let r = spot(vt)
        if !marked.isEmpty { (marked as NSString).draw(at: r.origin, withAttributes: [.font: regular, .foregroundColor: Self.ink, .underlineStyle: 1, .backgroundColor: NSColor(white: 0.2, alpha: 1)]) }
        guard vt.showsCursor, marked.isEmpty, vt.y + back < vt.rows else { return }
        NSColor(Theme.accent).withAlphaComponent(0.85).setFill()
        r.fill(using: .sourceOver)
        let t = vt.grid[vt.y].cells[vt.x].text
        if !t.trimmingCharacters(in: .whitespaces).isEmpty {
            c.textMatrix = CGAffineTransform(scaleX: 1, y: -1)
            c.textPosition = CGPoint(x: r.minX, y: r.maxY - rise)
            CTLineDraw(CTLineCreateWithAttributedString(NSAttributedString(string: t, attributes: [.font: regular, .foregroundColor: NSColor(Theme.onAccent)])), c)
        }
    }

    // MARK: keys

    private func send(_ s: String) {
        from = nil; to = nil
        if back != 0 { back = 0 }
        needsDisplay = true
        tab?.send(s)
    }

    override func keyDown(with e: NSEvent) {
        NSCursor.setHiddenUntilMouseMoves(true)
        guard let vt else { return }
        if !marked.isEmpty { interpretKeyEvents([e]); return }
        let m = e.modifierFlags.intersection([.shift, .option, .control, .command])
        let code = 1 + (m.contains(.shift) ? 1 : 0) + (m.contains(.option) ? 2 : 0) + (m.contains(.control) ? 4 : 0)
        let arrow = { (c: String) in code == 1 ? (vt.appCursor ? "\u{1B}O" : "\u{1B}[") + c : "\u{1B}[1;\(code)" + c }
        let tilde = { (n: Int) in code == 1 ? "\u{1B}[\(n)~" : "\u{1B}[\(n);\(code)~" }
        switch e.keyCode {
        case 36, 76: send(m.contains(.shift) || m.contains(.option) ? "\u{1B}\r" : "\r"); return
        case 48: send(m.contains(.shift) ? "\u{1B}[Z" : "\t"); return
        case 53: send("\u{1B}"); return
        case 51: send(m.contains(.command) ? "\u{15}" : m.contains(.option) ? "\u{1B}\u{7F}" : m.contains(.control) ? "\u{8}" : "\u{7F}"); return
        case 123: send(m == .command ? "\u{1}" : m == .option ? "\u{1B}b" : arrow("D")); return
        case 124: send(m == .command ? "\u{5}" : m == .option ? "\u{1B}f" : arrow("C")); return
        case 125: send(arrow("B")); return
        case 126: send(arrow("A")); return
        case 115: send(arrow("H")); return
        case 119: send(arrow("F")); return
        case 116: if m == .shift { move(vt.rows - 1) } else { send(tilde(5)) }; return
        case 121: if m == .shift { move(1 - vt.rows) } else { send(tilde(6)) }; return
        case 117: send(tilde(3)); return
        case 122: send("\u{1B}OP"); return
        case 120: send("\u{1B}OQ"); return
        case 99: send("\u{1B}OR"); return
        case 118: send("\u{1B}OS"); return
        case 96: send(tilde(15)); return
        case 97: send(tilde(17)); return
        case 98: send(tilde(18)); return
        case 100: send(tilde(19)); return
        case 101: send(tilde(20)); return
        case 109: send(tilde(21)); return
        case 103: send(tilde(23)); return
        case 111: send(tilde(24)); return
        default: break
        }
        if m.contains(.command) { return }
        if m.contains(.control), let c = e.charactersIgnoringModifiers?.lowercased().unicodeScalars.first {
            let v = c.value
            let out: UInt32? = (0x61...0x7A).contains(v) ? v - 0x60 : v == 0x20 || v == 0x40 || v == 0x32 ? 0 : (0x5B...0x5F).contains(v) ? v - 0x40 : v == 0x2F || v == 0x2D ? 0x1F : nil
            if let out, let s = Unicode.Scalar(out) { send((m.contains(.option) ? "\u{1B}" : "") + String(s)) }
            return
        }
        interpretKeyEvents([e])
    }

    func insertText(_ s: Any, replacementRange: NSRange) { marked = ""; send((s as? NSAttributedString)?.string ?? s as? String ?? "") }
    override func doCommand(by selector: Selector) {}
    func setMarkedText(_ s: Any, selectedRange: NSRange, replacementRange: NSRange) { marked = (s as? NSAttributedString)?.string ?? s as? String ?? ""; needsDisplay = true }
    func unmarkText() { marked = ""; needsDisplay = true }
    func selectedRange() -> NSRange { NSRange(location: 0, length: 0) }
    func markedRange() -> NSRange { marked.isEmpty ? NSRange(location: NSNotFound, length: 0) : NSRange(location: 0, length: marked.utf16.count) }
    func hasMarkedText() -> Bool { !marked.isEmpty }
    func attributedSubstring(forProposedRange r: NSRange, actualRange: NSRangePointer?) -> NSAttributedString? { nil }
    func validAttributesForMarkedText() -> [NSAttributedString.Key] { [] }
    func characterIndex(for p: NSPoint) -> Int { NSNotFound }
    func firstRect(forCharacterRange r: NSRange, actualRange: NSRangePointer?) -> NSRect { vt.map { window?.convertToScreen(convert(spot($0), to: nil)) ?? .zero } ?? .zero }

    // MARK: copy and paste

    @objc func copy(_ sender: Any?) {
        guard let vt, let from, let to else { return Feedback.no() }
        Clip.copy(vt.text(from: from, to: to))
        Feedback.tap()
    }
    @objc func paste(_ sender: Any?) {
        guard let vt, let s = NSPasteboard.general.string(forType: .string) else { return Feedback.no() }
        // control characters come out, so copied text can't press keys by itself
        let clean = String(String.UnicodeScalarView(s.replacing("\r\n", with: "\n").unicodeScalars.filter { $0 == "\n" || $0 == "\t" || $0.properties.generalCategory != .control })).replacing("\n", with: "\r")
        send(vt.pastes ? "\u{1B}[200~" + clean + "\u{1B}[201~" : clean)
    }
    override func selectAll(_ sender: Any?) { guard let vt else { return }; from = (0, 0); to = (vt.history.count + vt.y, vt.cols - 1); needsDisplay = true }
    func wipe() { vt?.clear(); back = 0; from = nil; to = nil; needsDisplay = true }

    // MARK: mouse

    private func place(_ e: NSEvent) -> (row: Int, col: Int) {
        let p = convert(e.locationInWindow, from: nil)
        return (min(max(0, Int((p.y - inset.height) / cell.height)), (vt?.rows ?? 1) - 1), min(max(0, Int((p.x - inset.width) / cell.width)), (vt?.cols ?? 1) - 1))
    }
    /// Tells the program about the mouse, if it asked. Holding option selects text instead.
    private func report(_ button: Int, _ e: NSEvent, up: Bool = false) -> Bool {
        guard let vt, vt.mouse > 0, vt.mouseSGR, back == 0, !e.modifierFlags.contains(.option) else { return false }
        let p = place(e)
        tab?.send("\u{1B}[<\(button);\(p.col + 1);\(p.row + 1)\(up ? "m" : "M")")
        return true
    }

    override func mouseDown(with e: NSEvent) {
        window?.makeFirstResponder(self)
        if report(0, e) { return }
        guard let vt else { return }
        let p = place(e), row = vt.history.count - back + p.row
        from = nil; to = nil
        if e.clickCount == 2, let cells = vt.row(row)?.cells, p.col < cells.count, cells[p.col].text != " " {
            var l = p.col, r = p.col
            while l > 0, cells[l - 1].text != " " { l -= 1 }
            while r < cells.count - 1, cells[r + 1].text != " " { r += 1 }
            from = (row, l); to = (row, r)
        } else if e.clickCount >= 3 { from = (row, 0); to = (row, vt.cols - 1) } else { from = (row, p.col) }
        needsDisplay = true
    }
    override func mouseDragged(with e: NSEvent) {
        guard let vt else { return }
        if vt.mouse > 0, vt.mouseSGR, from == nil { if vt.mouse > 1 { _ = report(32, e) }; return }
        let y = convert(e.locationInWindow, from: nil).y
        if y < 0 { move(1) } else if y > bounds.height { move(-1) }
        let p = place(e)
        to = (vt.history.count - back + p.row, p.col)
        needsDisplay = true
    }
    override func mouseUp(with e: NSEvent) { if from == nil { _ = report(0, e, up: true) } else if to == nil { from = nil } }

    private func move(_ n: Int) { guard let vt else { return }; back = min(vt.history.count, max(0, back + n)); seen = vt.dropped + vt.history.count; needsDisplay = true }

    override func scrollWheel(with e: NSEvent) {
        guard let vt else { return }
        wheel += e.hasPreciseScrollingDeltas ? e.scrollingDeltaY / cell.height : e.scrollingDeltaY * 3
        let n = Int(wheel)
        guard n != 0 else { return }
        wheel -= Double(n)
        for _ in 0..<min(abs(n), 20) {
            if report(n > 0 ? 64 : 65, e) { continue }
            if vt.isAlt { tab?.send((vt.appCursor ? "\u{1B}O" : "\u{1B}[") + (n > 0 ? "A" : "B")) } else { move(n > 0 ? 1 : -1) }
        }
    }

    override func isAccessibilityElement() -> Bool { true }
    override func accessibilityRole() -> NSAccessibility.Role? { .textArea }
    override func accessibilityLabel() -> String? { "terminal" }
    override func accessibilityValue() -> Any? { vt?.screen.joined(separator: "\n") }
}
