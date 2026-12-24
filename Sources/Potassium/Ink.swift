import AppKit
import QuartzCore

/// The cursor and the letters you type, drawn over a text field so they can glide.
/// Nothing runs once everything has settled, apart from the cursor's slow blink.
final class Ink: NSView {
    private struct Letter { let at: Int, sharp: CALayer, smear: CALayer, x: CGFloat, began: CFTimeInterval }

    private weak var field: NSTextField?
    private let bar = CAGradientLayer()
    private var letters: [Letter] = []
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var x: CGFloat = 0, speed: CGFloat = 0, goal: CGFloat = 0
    private var placed = false
    private var before = ""
    private static let glide = 0.24

    override var isFlipped: Bool { true }
    override func hitTest(_ p: NSPoint) -> NSView? { nil }
    override func isAccessibilityElement() -> Bool { false }

    init(over f: NSTextField) {
        field = f
        super.init(frame: f.bounds)
        autoresizingMask = [.width, .height]
        wantsLayer = true
        layer?.zPosition = 10
        layer?.masksToBounds = false
        bar.startPoint = .init(x: 0, y: 0.5)
        bar.endPoint = .init(x: 1, y: 0.5)
        bar.isHidden = true
        layer?.addSublayer(bar)
        before = f.stringValue
        NotificationCenter.default.addObserver(self, selector: #selector(selectionMoved), name: NSTextView.didChangeSelectionNotification, object: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(scrolled), name: NSView.boundsDidChangeNotification, object: nil)
        for n in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] { NotificationCenter.default.addObserver(self, selector: #selector(focusMoved), name: n, object: nil) }
    }
    required init?(coder: NSCoder) { fatalError() }

    private var editor: NSTextView? { field?.currentEditor() as? NSTextView }
    @objc private func selectionMoved(_ n: Notification) { if let e = editor, n.object as? NSTextView === e { follow() } }
    /// Long text slides under the cursor.
    @objc private func scrolled(_ n: Notification) { if let e = editor, n.object as? NSView === e.superview { finish(); follow() } }
    @objc private func focusMoved(_ n: Notification) { if n.object as? NSWindow === window { follow() } }
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if window == nil { rest(); finish() } }

    // MARK: letters

    /// Called as soon as the words change, before they're drawn.
    func changed() {
        guard let field, let e = editor else { return }
        let now = field.stringValue, old = before
        before = now
        let n = (now as NSString).length, added = n - (old as NSString).length
        // only what's added at the end glides; anything else would have to move the words around it
        if added > 0, added <= 2, now.hasPrefix(old), !e.hasMarkedText(), let box = place(NSRange(location: n - added, length: added), e), box.maxX < bounds.maxX - 3, box.minX >= 0 {
            let s = (now as NSString).substring(from: n - added)
            if !s.trimmingCharacters(in: .whitespaces).isEmpty, let pair = draw(s, box, field.font ?? .systemFont(ofSize: 13)) {
                letters.append(Letter(at: n - added, sharp: pair.0, smear: pair.1, x: box.minX, began: CACurrentMediaTime()))
                layer?.addSublayer(pair.1)
                layer?.addSublayer(pair.0)
            }
        } else { finish() }
        paint(e)
        follow()
        step(CACurrentMediaTime())
    }

    /// Words put there by the app, not typed.
    func reset() { before = field?.stringValue ?? ""; finish(); follow() }

    /// The real letter stays see-through until its drawn one has landed on it.
    private func paint(_ e: NSTextView) {
        guard let t = e.textStorage else { return }
        let color = NSColor(Theme.text)
        t.beginEditing()
        t.addAttribute(.foregroundColor, value: color, range: NSRange(location: 0, length: t.length))
        for l in letters where l.at < t.length { t.addAttribute(.foregroundColor, value: NSColor.clear, range: NSRange(location: l.at, length: t.length - l.at).intersection((t.string as NSString).rangeOfComposedCharacterSequence(at: l.at)) ?? NSRange(location: l.at, length: 1)) }
        t.endEditing()
        e.typingAttributes[.foregroundColor] = color
    }

    private func finish() {
        guard !letters.isEmpty else { return }
        letters.forEach { $0.sharp.removeFromSuperlayer(); $0.smear.removeFromSuperlayer() }
        letters = []
        if let e = editor { paint(e) }
    }

    private func draw(_ s: String, _ box: NSRect, _ font: NSFont) -> (CALayer, CALayer)? {
        let pad: CGFloat = 14, scale = window?.backingScaleFactor ?? 2, size = NSSize(width: box.width + pad * 2, height: box.height + 4)
        let text = NSAttributedString(string: s, attributes: [.font: font, .foregroundColor: NSColor(Theme.text)])
        func image(_ copies: Int, _ spread: CGFloat) -> CGImage? {
            guard let c = CGContext(data: nil, width: Int(size.width * scale), height: Int(size.height * scale), bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            c.scaleBy(x: scale, y: -scale)
            c.translateBy(x: 0, y: -size.height)
            NSGraphicsContext.saveGraphicsState()
            defer { NSGraphicsContext.restoreGraphicsState() }
            NSGraphicsContext.current = NSGraphicsContext(cgContext: c, flipped: true)
            // many faint copies along the way it's moving is what motion blur is
            for i in 0..<copies {
                c.setAlpha(copies == 1 ? 1 : 1.9 / CGFloat(copies))
                text.draw(at: .init(x: pad + (copies == 1 ? 0 : (CGFloat(i) / CGFloat(copies - 1) - 1) * spread), y: 2))
            }
            return c.makeImage()
        }
        guard let a = image(1, 0), let b = image(11, 11) else { return nil }
        func layer(_ i: CGImage) -> CALayer {
            let l = CALayer()
            l.contents = i
            l.contentsScale = scale
            l.anchorPoint = .zero
            l.bounds = .init(origin: .zero, size: size)
            l.position = .init(x: box.minX - pad, y: box.minY - 2)
            l.opacity = 0
            return l
        }
        return (layer(a), layer(b))
    }

    // MARK: the cursor

    private func place(_ r: NSRange, _ e: NSTextView) -> NSRect? {
        guard let window else { return nil }
        let s = e.firstRect(forCharacterRange: r, actualRange: nil)
        guard s.height > 0, s.minX.isFinite else { return nil }
        return convert(window.convertFromScreen(s), from: nil)
    }

    /// Right at a clipped edge there's no answer for the gap between letters, so ask about the letter beside it.
    private func caret(_ e: NSTextView) -> NSRect? {
        let at = e.selectedRange().location
        if let r = place(NSRange(location: at, length: 0), e) { return r }
        if at < (e.string as NSString).length, let r = place(NSRange(location: at, length: 1), e) { return NSRect(x: r.minX, y: r.minY, width: 0, height: r.height) }
        if at > 0, let r = place(NSRange(location: at - 1, length: 1), e) { return NSRect(x: r.maxX, y: r.minY, width: 0, height: r.height) }
        return nil
    }

    func follow() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        guard let e = editor, let window, window.isKeyWindow || Home.offScreen > 0, e.selectedRange().length == 0, let r = caret(e) else { bar.isHidden = true; placed = false; return }
        goal = min(max(r.minX, 1), bounds.maxX - 1)
        let c = NSColor(Theme.accent)
        bar.colors = [c.withAlphaComponent(0).cgColor, c.cgColor]
        bar.bounds.size.height = r.height
        bar.position.y = r.midY
        e.superview?.postsBoundsChangedNotifications = true
        bar.isHidden = false
        // appears where it belongs; only glides once it's there
        if !placed { placed = true; x = goal; speed = 0; shape() }
        if abs(goal - x) > 0.1 || !letters.isEmpty { run() } else { shape(); blink() }
    }

    /// Longer and softer the faster it goes, with its front edge solid.
    private func shape() {
        let trail = min(abs(speed) * 0.02, 46), w = 2 + trail
        bar.bounds.size.width = w
        bar.cornerRadius = 1
        bar.position.x = speed >= 0 ? x + 1 - w / 2 : x - 1 + w / 2
        let c = NSColor(Theme.accent).cgColor, clear = NSColor(Theme.accent).withAlphaComponent(trail < 0.5 ? 1 : 0.02).cgColor
        bar.colors = speed >= 0 ? [clear, c] : [c, clear]
        bar.locations = trail < 0.5 ? [0, 1] : speed >= 0 ? [0, NSNumber(value: Double(1 - 1 / w))] : [NSNumber(value: Double(1 / w)), 1]
    }

    private func run() {
        bar.removeAnimation(forKey: "blink")
        guard link == nil, let screen = window?.screen ?? NSScreen.main else { return }
        last = CACurrentMediaTime()
        let l = screen.displayLink(target: self, selector: #selector(tick))
        l.add(to: .main, forMode: .common)
        link = l
    }

    private func rest() { link?.invalidate(); link = nil }

    @objc private func tick(_ l: CADisplayLink) { step(l.targetTimestamp) }

    private func step(_ now: CFTimeInterval) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }
        // a spring that never overshoots, in small steps so a slow frame can't upset it
        var left = min(max(now - last, 0), 0.05)
        last = max(now, last)
        let k: CGFloat = 26
        while left > 0 {
            let d = min(left, 1.0 / 240)
            speed += (k * k * (goal - x) - 2 * k * speed) * d
            x += speed * d
            left -= d
        }
        var landed = false
        for l in letters {
            let t = min(max((now - l.began) / Self.glide, 0), 1), out = 1 - pow(1 - t, 3), slide = -9 * (1 - out)
            for s in [l.sharp, l.smear] { s.position.x = l.x - 14 + slide }
            l.sharp.opacity = Float(min(max((t - 0.12) / 0.6, 0), 1))
            l.smear.opacity = Float(min(t / 0.15, 1) * (1 - out))
            if t >= 1 { landed = true }
        }
        if landed {
            letters.removeAll { l in
                guard now - l.began >= Self.glide else { return false }
                l.sharp.removeFromSuperlayer(); l.smear.removeFromSuperlayer()
                return true
            }
            if let e = editor { paint(e) }
        }
        let still = abs(goal - x) < 0.1 && abs(speed) < 4
        if still { x = goal; speed = 0 }
        shape()
        if still, letters.isEmpty { rest(); blink() }
    }

    private func blink() {
        guard bar.animation(forKey: "blink") == nil, !bar.isHidden else { return }
        let a = CAKeyframeAnimation(keyPath: "opacity")
        a.values = [1, 1, 0, 0, 1]
        a.keyTimes = [0, 0.5, 0.65, 0.88, 1]
        a.duration = 1.15
        a.repeatCount = .infinity
        bar.add(a, forKey: "blink")
    }

    /// For tests: where things are, partway through.
    var about: String { "goal \(goal.rounded()) x \((x * 10).rounded() / 10) speed \(speed.rounded()) letters \(letters.count) hidden \(bar.isHidden) running \(link != nil)" }
}
