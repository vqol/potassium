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
    @State private var from: Int?

    var body: some View {
        Group {
            if let t = Timers.shared.next { running(t).transition(.opacity) } else { setting.transition(.opacity) }
        }
        .animation(Motion.snap, value: Timers.shared.next?.id)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.over(0.07), in: .rect(cornerRadius: 20, style: .continuous))
    }

    private var setting: some View {
        VStack(spacing: 7) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(minutes)").font(.system(size: 38, weight: .semibold, design: .rounded)).monospacedDigit().contentTransition(.numericText(value: Double(minutes)))
                Text("min").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.dim)
            }
            .frame(maxWidth: .infinity).frame(height: 44)
            Dial(minutes: minutes).frame(height: 14).padding(.horizontal, 16)
            Button { Timers.shared.add(Double(minutes) * 60, "timer"); Feedback.done() } label: {
                Text("start").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.onAccent).frame(width: 92, height: 27).background(Theme.accent, in: .capsule)
            }
            .buttonStyle(Press())
        }
        .frame(maxHeight: .infinity).contentShape(.rect)
        .gesture(DragGesture(minimumDistance: 3).onChanged { g in
            let start = from ?? minutes
            from = start
            let to = min(180, max(1, start + Int(g.translation.width / 5)))
            if to != minutes { withAnimation(Motion.snap) { minutes = to }; to == 1 || to == 180 ? Feedback.tap() : Feedback.tick() }
        }.onEnded { _ in from = nil })
        .help("drag to change it")
        .accessibilityElement(children: .contain)
        .accessibilityAdjustableAction { d in minutes = min(180, max(1, minutes + (d == .increment ? 1 : -1))) }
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

/// Marks that slide past under the number.
private struct Dial: View, Animatable {
    var at: Double
    init(minutes: Int) { at = Double(minutes) }
    nonisolated var animatableData: Double { get { at } set { at = newValue } }

    var body: some View {
        Canvas { c, size in
            for i in Int(at) - 16...Int(at) + 17 where (0...180).contains(i) {
                let x = size.width / 2 + (Double(i) - at) * 7, off = abs(x - size.width / 2) / (size.width / 2)
                guard off < 1 else { continue }
                let tall = i % 5 == 0
                c.fill(Path(roundedRect: .init(x: x - 0.75, y: tall ? 1 : 4, width: 1.5, height: tall ? 12 : 6), cornerRadius: 0.75), with: .color(.white.opacity((1 - off) * (tall ? 0.75 : 0.35))))
            }
        }
        .overlay { Capsule().fill(Theme.accent).frame(width: 2.5, height: 14) }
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
