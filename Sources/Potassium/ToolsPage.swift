import SwiftUI

/// The notch's own little control centre.
struct ToolsPage: View {
    @State private var tick = 0

    var body: some View {
        let _ = tick
        HStack(spacing: 10) {
            TimerCard().frame(width: 196)
            Fader(name: "volume", glyph: { $0 == 0 ? .mute : .sound }, read: { System.isMuted == true ? 0 : System.volume }, write: { _ = System.setVolume($0) })
            Fader(name: "brightness", glyph: { _ in .sun }, read: { Brightness.value.map { Int(($0 * 100).rounded()) } }, write: { _ = Brightness.set(Float($0) / 100) })
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                button(.coffee, "awake", on: Awake.on) { Awake.on ? Awake.stop() : Awake.start() }
                button(.moon, "dark", on: System.isDark) { _ = System.setDark(!System.isDark) }
                button(.eye, "tidy desk", on: System.desktopIconsHidden) { System.setDesktopIconsHidden(!System.desktopIconsHidden) }
                button(.lock, "lock") { _ = System.lock() }
                button(.text, "grab text") { run("grab") }
                button(.camera, "snip") { run("shot") }
                button(.drop, "colour") { run("colour") }
                button(.keyboard, "clean keys") { run("clean") }
            }
            .frame(minWidth: 300, maxWidth: .infinity)
        }
        .frame(maxWidth: .infinity).frame(height: 122)
    }

    /// The same thing the launcher does, once the notch is out of the way.
    private func run(_ id: String) {
        guard let c = Commands.find("command:" + id) else { return }
        Notch.shared.hide()
        if case .after(let go) = c.run("") { DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { go() } }
    }

    private func button(_ g: Glyph, _ name: String, on: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button {
            Feedback.tap()
            withAnimation(Motion.snap) { act(); tick += 1 }
            // macos takes a moment to say it changed
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { withAnimation(Motion.snap) { tick += 1 } }
        } label: {
            VStack(spacing: 5) { Icon(g, 18); Text(name).font(.system(size: 10.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8) }
                .frame(maxWidth: .infinity).frame(height: 57).foregroundStyle(on ? Theme.onAccent : Theme.text)
                .background(on ? Theme.accent : Theme.over(0.07), in: .rect(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(Press()).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Drag the number to set it, press to start.
private struct TimerCard: View {
    @AppStorage("notchTimer") private var minutes = 25
    /// Where the drum is, between the minutes too.
    @State private var at: Double?
    @State private var from: Double?

    var body: some View {
        Group {
            if let t = Timers.shared.next { running(t).transition(.opacity) } else { setting.transition(.opacity) }
        }
        .animation(Motion.snap, value: Timers.shared.next?.id)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.over(0.07), in: .rect(cornerRadius: 20, style: .continuous))
    }

    private var setting: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(minutes)").font(.system(size: 38, weight: .semibold, design: .rounded)).monospacedDigit().contentTransition(.numericText(value: Double(minutes)))
                Text("min").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.dim)
            }
            .frame(maxWidth: .infinity).frame(height: 38)
            Dial(at: at ?? Double(minutes)).frame(height: 24).padding(.horizontal, 14)
            Button { Timers.shared.add(Double(minutes) * 60, "timer"); Feedback.done() } label: {
                Text("start").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.onAccent).frame(width: 92, height: 27).background(Theme.accent, in: .capsule)
            }
            .buttonStyle(Press())
        }
        .frame(maxHeight: .infinity).contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 3).onChanged { g in
            let start = from ?? at ?? Double(minutes)
            from = start
            // it follows your finger, and drags at the ends
            let to = start - g.translation.width / Dial.step
            turn(to < 1 ? 1 - (1 - to) * 0.25 : to > 180 ? 180 + (to - 180) * 0.25 : to)
        }.onEnded { g in
            let to = min(180, max(1, ((from ?? Double(minutes)) - g.predictedEndTranslation.width / Dial.step).rounded()))
            from = nil
            // a flick keeps it rolling, and it always stops on a minute
            withAnimation(Motion.off ? nil : .spring(response: 0.6, dampingFraction: 0.86)) { at = to; minutes = Int(to) }
            Feedback.done()
        })
        .help("drag to change it")
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { d in minutes = min(180, max(1, minutes + (d == .increment ? 1 : -1))); at = Double(minutes) }
    }

    private func turn(_ to: Double) {
        at = to
        let n = min(180, max(1, Int(to.rounded())))
        guard n != minutes else { return }
        withAnimation(Motion.snap) { minutes = n }
        n == 1 || n == 180 ? Feedback.tap() : Feedback.tick()
    }

    private func running(_ t: Timers.Running) -> some View {
        HStack(spacing: 14) {
            TimelineView(.periodic(from: .now, by: 0.5)) { c in
                let left = max(0, t.end.timeIntervalSince(c.date)), part = t.length > 0 ? left / t.length : 0
                Circle().stroke(Theme.over(0.12), lineWidth: 6)
                    .overlay(Circle().trim(from: 0, to: part).stroke(Theme.accent, style: .init(lineWidth: 6, lineCap: .round)).rotationEffect(.degrees(-90)).animation(Motion.off ? nil : .linear(duration: 0.5), value: part))
                    .overlay(Text(clock(left)).font(.system(size: left >= 3600 ? 14 : 18, weight: .semibold, design: .rounded)).monospacedDigit())
            }
            .frame(width: 84, height: 84)
            VStack(alignment: .leading, spacing: 9) {
                Text(t.label).font(.system(size: 12.5, weight: .semibold)).lineLimit(2)
                Button { Feedback.tap(); Timers.shared.remove(t.id) } label: { Text("stop").font(.system(size: 11.5, weight: .semibold)).padding(.horizontal, 12).frame(height: 25).background(Theme.over(0.13), in: .capsule) }.buttonStyle(Press())
            }
        }
        .padding(.horizontal, 12)
    }

    private func clock(_ s: Double) -> String {
        let n = Int(s.rounded(.up))
        return n >= 3600 ? String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) : String(format: "%d:%02d", n / 60, n % 60)
    }
}

/// A drum on its side with a mark for every minute. They curve away, bunch up and darken towards the ends.
private struct Dial: View, Animatable {
    var at: Double
    nonisolated var animatableData: Double { get { at } set { at = newValue } }
    /// How far your finger moves for one minute, which is how far the front of the drum does.
    static let step = 10.0

    var body: some View {
        Canvas { c, size in
            let r = size.width / 2, h = size.height, turn = Self.step / r
            // the ends of a drum seen from the front are a little shorter than its middle
            func half(_ x: Double) -> Double { let f = (x - r) / r; return h / 2 * (0.7 + 0.3 * (max(0, 1 - f * f)).squareRoot()) }
            var drum = Path()
            drum.move(to: .init(x: 0, y: h / 2 - half(0)))
            for i in 0...40 { let x = size.width * Double(i) / 40; drum.addLine(to: .init(x: x, y: h / 2 - half(x))) }
            for i in (0...40).reversed() { let x = size.width * Double(i) / 40; drum.addLine(to: .init(x: x, y: h / 2 + half(x))) }
            drum.closeSubpath()
            c.clip(to: drum)
            let whole = CGRect(origin: .zero, size: size)
            c.fill(Path(whole), with: .linearGradient(Gradient(stops: [.init(color: Color(hex: 0x08080A), location: 0), .init(color: Color(hex: 0x26262B), location: 0.22), .init(color: Color(hex: 0x45454D), location: 0.5), .init(color: Color(hex: 0x26262B), location: 0.78), .init(color: Color(hex: 0x08080A), location: 1)]), startPoint: .zero, endPoint: .init(x: size.width, y: 0)))
            for i in Int(at.rounded(.down)) - 14...Int(at.rounded(.up)) + 14 where (0...180).contains(i) {
                let a = (Double(i) - at) * turn
                guard abs(a) < .pi / 2 - 0.04 else { continue }
                let face = cos(a), x = r + sin(a) * r, five = i % 5 == 0, tall = half(x) * 2 * (five ? 0.66 : 0.36), w = max(0.5, (five ? 2.4 : 1.7) * face)
                let light = pow(face, 1.3) * (five ? 1 : 0.55)
                // cut into the drum: a dark edge on one side, light on the other
                c.fill(Path(roundedRect: .init(x: x - w / 2 + 0.8 * face, y: h / 2 - tall / 2, width: w, height: tall), cornerRadius: w / 2), with: .color(.black.opacity(0.55 * face)))
                c.fill(Path(roundedRect: .init(x: x - w / 2, y: h / 2 - tall / 2, width: w, height: tall), cornerRadius: w / 2), with: .color(.white.opacity(light)))
            }
            // round from top to bottom as well
            c.fill(Path(whole), with: .linearGradient(Gradient(stops: [.init(color: .white.opacity(0.16), location: 0), .init(color: .clear, location: 0.2), .init(color: .clear, location: 0.7), .init(color: .black.opacity(0.5), location: 1)]), startPoint: .zero, endPoint: .init(x: 0, y: h)))
        }
        .overlay { Capsule().fill(Theme.accent).frame(width: 3, height: 24).shadow(color: .black.opacity(0.6), radius: 2, x: 1) }
        .accessibilityHidden(true)
    }
}

/// A fat upright slider. Shows nothing to drag when this Mac can't do it.
private struct Fader: View {
    let name: String
    let glyph: (Int) -> Glyph
    let read: () -> Int?
    let write: (Int) -> Void
    @State private var value: Int?
    @State private var from: Int?

    var body: some View {
        GeometryReader { r in
            let v = Double(value ?? 0) / 100
            ZStack(alignment: .bottom) {
                Theme.over(0.09)
                Rectangle().fill(.white).frame(height: r.size.height * v)
                Icon(glyph(value ?? 0), 18).foregroundStyle(v > 0.24 ? .black : .white).padding(.bottom, 13)
            }
            .clipShape(.rect(cornerRadius: 20, style: .continuous)).contentShape(.rect)
            .scaleEffect(x: from == nil || Motion.off ? 1 : 1.05, y: from == nil || Motion.off ? 1 : 1.02)
            .gesture(DragGesture(minimumDistance: 0).onChanged { g in
                guard value != nil else { return }
                let start = from ?? value!
                if from == nil { withAnimation(Motion.snap) { from = start } }
                set(start - Int((g.translation.height / r.size.height * 100).rounded()))
            }.onEnded { _ in withAnimation(Motion.snap) { from = nil } })
        }
        .frame(width: 56).opacity(value == nil ? 0.35 : 1)
        .task {
            // follows the keys too, for as long as the page is open
            while !Task.isCancelled {
                if from == nil, let now = Optional(read()), now != value { withAnimation(value == nil ? nil : .easeOut(duration: 0.15)) { value = now } }
                try? await Task.sleep(for: .milliseconds(300))
            }
        }
        .help(name).accessibilityElement().accessibilityLabel(name).accessibilityValue("\(value ?? 0) percent")
        .accessibilityAdjustableAction { d in set((value ?? 0) + (d == .increment ? 6 : -6)) }
    }

    private func set(_ n: Int) {
        let n = min(100, max(0, n))
        guard n != value else { return }
        if n == 0 || n == 100 { Feedback.done() } else if n / 5 != (value ?? 0) / 5 { Feedback.tick() }
        value = n
        write(n)
    }
}
