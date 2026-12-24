import SwiftUI

/// Switches from the mockup: white with a dark knob when on.
struct Toggle2: View {
    @Binding var on: Bool
    var small = false
    var label = ""
    @Environment(\.isEnabled) private var enabled

    init(_ label: String, on: Binding<Bool>, small: Bool = false) { self.label = label; _on = on; self.small = small }

    /// Bound straight to a preference.
    init(_ label: String, _ path: WritableKeyPath<Prefs, Bool>, small: Bool = false) {
        self.init(label, on: Binding(get: { Store.shared.prefs[keyPath: path] }, set: { v in Store.shared.change { $0[keyPath: path] = v } }), small: small)
    }

    var body: some View {
        let w: CGFloat = small ? 36 : 46, h: CGFloat = small ? 20 : 24, k: CGFloat = small ? 16 : 27, kh: CGFloat = small ? 16 : 20
        Button {
            withAnimation(Motion.snap) { on.toggle() }
            Feedback.tap()
        } label: {
            Capsule().fill(on ? Theme.accent : Theme.over(0.13)).frame(width: w, height: h)
                .overlay(alignment: on ? .trailing : .leading) { Capsule().fill(on ? Color(hex: 0x111114) : .white).frame(width: k, height: kh).padding(2) }
                .contentShape(.capsule)
        }
        .buttonStyle(.plain).opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label).accessibilityValue(on ? "on" : "off").accessibilityAddTraits(.isToggle)
    }
}

struct Segments: View {
    let label: String, options: [String]
    @Binding var pick: Int

    init(_ label: String, _ options: [String], _ pick: Binding<Int>) { self.label = label; self.options = options; _pick = pick }
    init(_ label: String, _ options: [String], _ path: WritableKeyPath<Prefs, Int>) {
        self.label = label
        self.options = options
        _pick = Binding(get: { Store.shared.prefs[keyPath: path] }, set: { v in Store.shared.change { $0[keyPath: path] = v } })
    }

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                Button {
                    withAnimation(Motion.snap) { pick = i }
                    Feedback.tap()
                } label: {
                    Text(options[i]).font(.system(size: 12, weight: .medium)).foregroundStyle(i == pick ? Theme.text : Theme.dim)
                        .padding(.horizontal, 9).frame(height: 24).background(i == pick ? Theme.over(0.17) : .clear, in: .rect(cornerRadius: 7)).contentShape(.rect)
                }
                .buttonStyle(.plain).accessibilityAddTraits(i == pick ? .isSelected : [])
            }
        }
        .padding(2).background(Theme.over(0.05), in: .rect(cornerRadius: 9))
        .accessibilityElement(children: .contain).accessibilityLabel(label)
    }
}

/// A slider from nothing to all of it, with the number beside it.
struct Amount: View {
    let label: String
    @Binding var value: Double

    init(_ label: String, _ path: WritableKeyPath<Prefs, Double>) {
        self.label = label
        _value = Binding(get: { Store.shared.prefs[keyPath: path] }, set: { v in Store.shared.change { $0[keyPath: path] = (v * 100).rounded() / 100 } })
    }

    var body: some View {
        HStack(spacing: 10) {
            Track(label: label, value: $value, accent: Theme.accent).frame(width: 150, height: 24)
            Text(value < 0.005 ? "off" : "\(Int((value * 100).rounded()))%").font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(Theme.dim).frame(width: 36, alignment: .trailing)
        }
    }
}

/// Drag anywhere along it, or use the arrow keys. Plain AppKit, so a drag never moves the window instead.
struct Track: NSViewRepresentable {
    let label: String
    @Binding var value: Double
    let accent: Color

    func makeNSView(context: Context) -> Bar { Bar() }
    func updateNSView(_ v: Bar, context: Context) {
        v.changed = { value = $0 }
        v.accent = NSColor(accent)
        v.value = value
        v.setAccessibilityLabel(label)
    }

    final class Bar: NSView {
        var changed: (Double) -> Void = { _ in }
        var accent = NSColor.white { didSet { needsDisplay = true } }
        var value = 0.0 { didSet { if value != oldValue { needsDisplay = true } } }
        private let knob: CGFloat = 16

        override var mouseDownCanMoveWindow: Bool { false }
        /// By keyboard only. A click moves the knob without leaving a ring around it.
        override var acceptsFirstResponder: Bool { NSApp.currentEvent?.type != .leftMouseDown }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override var focusRingMaskBounds: NSRect { bounds.insetBy(dx: 0, dy: 3) }
        override func drawFocusRingMask() { NSBezierPath(roundedRect: focusRingMaskBounds, xRadius: 9, yRadius: 9).fill() }

        override func draw(_ dirtyRect: NSRect) {
            let x = knob / 2 + (bounds.width - knob) * value, line = NSRect(x: 0, y: bounds.midY - 2, width: bounds.width, height: 4)
            NSColor.white.withAlphaComponent(0.13).setFill()
            NSBezierPath(roundedRect: line, xRadius: 2, yRadius: 2).fill()
            accent.setFill()
            NSBezierPath(roundedRect: NSRect(x: 0, y: line.minY, width: x, height: 4), xRadius: 2, yRadius: 2).fill()
            NSColor.white.setFill()
            NSBezierPath(ovalIn: NSRect(x: x - knob / 2, y: bounds.midY - knob / 2, width: knob, height: knob)).fill()
        }

        private func set(_ v: Double) {
            let v = min(max(v, 0), 1)
            guard v != value else { return }
            // a tick every 5%, a tap at each end
            if v == 0 || v == 1 { Feedback.tap() } else if Int(v * 20) != Int(value * 20) { Feedback.tick() }
            value = v
            changed(v)
            NSAccessibility.post(element: self, notification: .valueChanged)
        }
        private func follow(_ e: NSEvent) { set((convert(e.locationInWindow, from: nil).x - knob / 2) / (bounds.width - knob)) }
        override func mouseDown(with event: NSEvent) { follow(event) }
        override func mouseDragged(with event: NSEvent) { follow(event) }
        override func keyDown(with event: NSEvent) {
            switch event.keyCode {
            case 123, 125: set(value - 0.05)
            case 124, 126: set(value + 0.05)
            default: super.keyDown(with: event)
            }
        }

        override func isAccessibilityElement() -> Bool { true }
        override func accessibilityRole() -> NSAccessibility.Role? { .slider }
        override func accessibilityValue() -> Any? { "\(Int((value * 100).rounded()))%" }
        override func accessibilityPerformIncrement() -> Bool { set(value + 0.05); return true }
        override func accessibilityPerformDecrement() -> Bool { set(value - 0.05); return true }
    }
}

struct Pill: View {
    let title: String
    var strong = false, height: CGFloat = 28, wide: CGFloat = 0
    let act: () -> Void
    @Environment(\.isEnabled) private var enabled
    init(_ title: String, strong: Bool = false, height: CGFloat = 28, wide: CGFloat = 0, _ act: @escaping () -> Void) { self.title = title; self.strong = strong; self.height = height; self.wide = wide; self.act = act }

    var body: some View {
        Button { Feedback.tap(); act() } label: {
            Text(title).font(.system(size: height > 32 ? 13 : 12, weight: .semibold)).foregroundStyle(strong ? Theme.onAccent : Theme.text)
                .padding(.horizontal, height > 32 ? 20 : 13).frame(minWidth: wide).frame(height: height)
                .background(strong ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.over(0.1)), in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(Press()).opacity(enabled ? 1 : 0.4)
    }
}

struct Press: ButtonStyle {
    @State private var over = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.brightness(over ? 0.05 : 0).scaleEffect(configuration.isPressed && !Motion.off ? 0.97 : 1)
            .animation(Motion.snap, value: configuration.isPressed).onHover { over = $0; if $0 { Feedback.tick() } }
    }
}

struct Soon: View {
    var body: some View {
        Text("soon").font(.system(size: 11, weight: .semibold)).foregroundStyle(Theme.faint).padding(.horizontal, 8).frame(height: 20)
            .background(Theme.over(0.06), in: .capsule).fixedSize()
    }
}

struct WhiteTile: View {
    let glyph: Glyph
    var size: CGFloat = 24
    var body: some View {
        Icon(glyph, size * 0.6).foregroundStyle(Theme.onAccent).frame(width: size, height: size)
            .background(LinearGradient(colors: [.white, Color(hex: 0xDCDCE0)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: size * 0.25))
    }
}

struct Card<C: View>: View {
    var radius: CGFloat = 16
    @ViewBuilder let content: C
    var body: some View {
        content.background(Theme.over(0.035), in: .rect(cornerRadius: radius)).overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(Theme.over(0.07)))
    }
}

struct Line: View { var body: some View { Rectangle().fill(Theme.over(0.07)).frame(height: 1) } }

struct GroupTitle: View {
    let text: String
    init(_ t: String) { text = t }
    var body: some View { Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.faint).accessibilityAddTraits(.isHeader) }
}

struct Tabs: View {
    let names: [String]
    @Binding var pick: Int
    var body: some View {
        HStack(spacing: 2) {
            ForEach(names.indices, id: \.self) { i in
                Button { withAnimation(Motion.snap) { pick = i }; Feedback.tap() } label: {
                    Text(names[i]).font(.system(size: 12.5, weight: .medium)).foregroundStyle(i == pick ? Theme.text : Theme.dim)
                        .padding(.horizontal, 12).frame(height: 30).background(i == pick ? Theme.over(0.13) : .clear, in: .capsule).contentShape(.capsule)
                }
                .buttonStyle(.plain).accessibilityAddTraits(i == pick ? .isSelected : [])
            }
        }
    }
}

struct Face: View {
    var size: CGFloat = 36
    var body: some View {
        let light = Store.shared.prefs.appIcon == 1
        Drawing(light ? "face-black.svg" : "face-white.svg").frame(width: size, height: size)
            .background(light ? Color(hex: 0xF4F4F6) : Color(hex: 0x0A0A0C)).clipShape(.rect(cornerRadius: size * 0.24))
            .overlay(RoundedRectangle(cornerRadius: size * 0.24).strokeBorder(Color(hex: 0x808088, 0.35)))
            .accessibilityHidden(true)
    }
}

struct Credit: View {
    var size: CGFloat = 11
    var body: some View {
        HStack(spacing: 3) {
            Text("developed by")
            Button { Feedback.tap(); NSWorkspace.outside?.open(URL(string: "https://github.com/vqol")!) } label: { Text("atmoss").underline().foregroundStyle(Theme.dim) }.buttonStyle(.plain).accessibilityAddTraits(.isLink)
        }
        .font(.system(size: size)).foregroundStyle(Theme.faint)
    }
}

/// Click it, then press the keys.
struct Recorder: View {
    let id: String
    var set: ((KeyCombo) -> Void)?
    @State private var listening = false
    @State private var note: String?
    @State private var monitor: Any?

    var body: some View {
        let combo = Store.shared.prefs.hotkeys[id]
        HStack(spacing: 6) {
            if let note { Text(note).font(.system(size: 11.5)).foregroundStyle(Theme.danger).lineLimit(1) }
            Button { Feedback.tap(); listening ? stop() : start() } label: {
                Group {
                    if listening { Text("press keys…").foregroundStyle(Theme.text) }
                    else if set == nil, let combo { Caps(keys: combo.caps) }
                    else { Text(set == nil ? "add" : "other…").foregroundStyle(Theme.faint) }
                }
                .font(.system(size: 12, weight: .medium)).padding(.horizontal, 7).frame(minWidth: 52, minHeight: 26)
                .background(Theme.over(listening ? 0.12 : 0), in: .rect(cornerRadius: 7)).contentShape(.rect)
            }
            .buttonStyle(Hover(radius: 7)).accessibilityLabel(combo == nil ? "add shortcut" : "change shortcut")
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        listening = true
        note = nil
        // let go of our own shortcuts, so they can be pressed here
        HotkeyCenter.shared.removeAll()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            if e.keyCode == 53 { stop(); return nil }
            if e.keyCode == 51, set == nil { Store.shared.change { $0.hotkeys[id] = nil }; stop(); return nil }
            guard let combo = KeyCombo(e) else { note = "add ⌘, ⌥ or ⌃"; Feedback.no(); return nil }
            if let why = Hotkeys.problem(with: combo, for: id) { note = why; Feedback.no(); return nil }
            note = nil
            Feedback.done()
            if let set { set(combo) } else { Store.shared.change { $0.hotkeys[id] = combo } }
            stop()
            return nil
        }
    }

    private func stop() {
        guard listening else { return }
        listening = false
        monitor.map(NSEvent.removeMonitor)
        monitor = nil
        Hotkeys.bind()
    }
}
