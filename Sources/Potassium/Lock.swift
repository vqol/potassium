import AppKit
import IOKit.pwr_mgt
import PotassiumCore
import SwiftUI

/// Widgets and the player on top of the lock screen. macOS keeps its own clock and password box.
///
/// Apple has no public way to draw here. If these calls go away nothing is shown, and nothing else breaks.
@MainActor final class Lock {
    static let shared = Lock()
    private(set) var locked = false
    private var tokens: [NSObjectProtocol] = []
    private var windows: [NSWindow] = []
    private var space: Int32?
    let stage = LockStage()
    private var startedMusic = false
    private var tick: Timer?
    fileprivate static let room = 40.0
    private var hold: IOPMAssertionID = 0
    private var letGo: Timer?
    private var wakes: [NSObjectProtocol] = []
    private var reading = false

    func sync() {
        let want = Store.shared.prefs.lockScreen
        if want, tokens.isEmpty {
            for (name, on) in [("com.apple.screenIsLocked", true), ("com.apple.screenIsUnlocked", false)] {
                tokens.append(DistributedNotificationCenter.default().addObserver(forName: .init(name), object: nil, queue: .main) { _ in
                    MainActor.assumeIsolated { on ? Lock.shared.show() : Lock.shared.hide() }
                })
            }
        } else if !want {
            tokens.forEach(DistributedNotificationCenter.default().removeObserver)
            tokens = []
            hide()
        }
    }

    func show() {
        guard !locked else { return }
        locked = true
        if !Notch.shared.isUp, Store.shared.prefs.lockMusic { NowPlaying.shared.start(); startedMusic = true }
        Ext.freshen()
        Agenda.shared.read()
        build()
        read(true)
        stayOn()
        // if it did go off, it gets its time again when you wake it
        for (n, on) in [(NSWorkspace.screensDidWakeNotification, true), (NSWorkspace.screensDidSleepNotification, false)] {
            wakes.append(NSWorkspace.shared.notificationCenter.addObserver(forName: n, object: nil, queue: .main) { _ in MainActor.assumeIsolated { if Lock.shared.locked { Lock.shared.read(on); if on { Lock.shared.stayOn() } } } })
        }
        // the forecast, the next event and the batteries move on while it's locked
        tick = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { _ in MainActor.assumeIsolated { Ext.freshen(); Agenda.shared.read() } }
    }

    /// macOS turns a locked screen off within seconds, whatever your display settings say. This asks it to wait.
    private func stayOn() {
        release()
        let n = Store.shared.prefs.lockAwake
        guard n > 0 else { return }
        IOPMAssertionCreateWithName(kIOPMAssertionTypePreventUserIdleDisplaySleep as CFString, IOPMAssertionLevel(kIOPMAssertionLevelOn), "potassium lock screen" as CFString, &hold)
        if n < 3 { letGo = Timer.scheduledTimer(withTimeInterval: n == 1 ? 300 : 1800, repeats: false) { _ in MainActor.assumeIsolated { Lock.shared.release() } } }
    }
    private func release() {
        letGo?.invalidate()
        letGo = nil
        if hold != 0 { IOPMAssertionRelease(hold); hold = 0 }
    }

    func hide() {
        release()
        wakes.forEach(NSWorkspace.shared.notificationCenter.removeObserver)
        wakes = []
        read(false)
        locked = false
        tick?.invalidate()
        tick = nil
        windows.forEach { $0.orderOut(nil) }
        windows = []
        if startedMusic { NowPlaying.shared.stop(); startedMusic = false }
    }

    /// Only measures your mac while there's something to see.
    private func read(_ on: Bool) {
        let want = on && Extra.system.shows(.lock)
        guard want != reading else { return }
        reading = want
        want ? Stats.shared.watch() : Stats.shared.unwatch()
    }

    func toggleWords() { move(stage.big == .words ? stage.before : .words) }
    /// The cover on its own, big or small.
    func toggleArt() { move(stage.big == .small ? .art : .small) }
    private func move(_ to: LockStage.Big) {
        Feedback.tap()
        if stage.big != .words { stage.before = stage.big }
        withAnimation(Motion.off ? nil : .spring(response: 0.62, dampingFraction: 0.84)) { stage.big = to }
    }
    #if DEBUG
    /// Which window macOS itself would give a click to, at the middle and near the corners of the big cover, and in empty space.
    func owns() -> String {
        guard let w = windows.last else { return "no window" }
        let art = min(280, stage.size.height - 174), x = w.frame.midX, y = w.frame.minY + Lock.room + 158 + 16 + art / 2, d = art * 0.4
        let all = [(0, 0), (-d, d), (d, d), (-d, -d), (d, -d), (400, 0)].map { NSWindow.windowNumber(at: .init(x: x + $0.0, y: y + $0.1), belowWindowWithWindowNumber: 0) == w.windowNumber }
        return "\(stage.big) cover \(all.prefix(5).filter { $0 }.count)/5 empty \(all[5])"
    }
    func note(_ lines: Int) { stage.pretend = lines; if locked { build() } }
    #endif

    private func build() {
        windows.forEach { $0.orderOut(nil) }
        windows = []
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
        let f = screen.frame
        if screen.safeAreaInsets.top > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            let w = r.minX - l.maxX, h = screen.safeAreaInsets.top
            add(LockStrip(), .init(x: l.maxX - 46, y: f.maxY - h, width: w + 92, height: h))
        }
        // one window for all of it, so things can move from one place to another. it stops above macos's own note and password box
        let top = (f.height * 0.27).rounded(), low = (f.height * 0.80).rounded() - stage.lift, wide = min(f.width, 1240)
        stage.size = .init(width: wide, height: low - top)
        stage.widgetsAt = f.height * 0.395 - top
        add(LockScene(stage: stage), .init(x: f.midX - wide / 2, y: f.maxY - low - Self.room, width: wide, height: low - top + 2 * Self.room))
        // with glass in a window, macos only gives it clicks that land on the glass, and the big cover isn't on any.
        // saying so outright gets it every click. the window stops above the password box, so that still gets its own
        windows.last?.ignoresMouseEvents = false
        raise()
    }

    private func add(_ v: some View, _ frame: NSRect) {
        let w = Pane(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        w.isOpaque = false
        w.backgroundColor = .clear
        w.hasShadow = false
        w.isReleasedWhenClosed = false
        w.hidesOnDeactivate = false
        w.isMovable = false
        w.level = .screenSaver
        w.collectionBehavior = [.canJoinAllSpaces, .stationary, .fullScreenAuxiliary, .ignoresCycle]
        w.appearance = NSAppearance(named: .darkAqua)
        let host = NSHostingView(rootView: v.foregroundStyle(.white).environment(\.colorScheme, .dark).ignoresSafeArea())
        host.sizingOptions = []
        w.contentView = host
        w.setFrame(frame.offsetBy(dx: 0, dy: -Home.offScreen), display: true)
        w.orderFrontRegardless()
        windows.append(w)
    }

    // MARK: getting above the lock screen

    private static let sky = dlopen("/System/Library/PrivateFrameworks/SkyLight.framework/SkyLight", RTLD_LAZY)
    private static func call<T>(_ name: String, _ type: T.Type) -> T? { sky.flatMap { dlsym($0, name) }.map { unsafeBitCast($0, to: type) } }

    private func raise() {
        typealias Main = @convention(c) () -> Int32
        typealias Create = @convention(c) (Int32, Int32, Int32) -> Int32
        typealias Level = @convention(c) (Int32, Int32, Int32) -> Int32
        typealias Show = @convention(c) (Int32, CFArray) -> Int32
        typealias Move = @convention(c) (Int32, Int32, CFArray, Int32) -> Int32
        guard let main = Self.call("SLSMainConnectionID", Main.self), let create = Self.call("SLSSpaceCreate", Create.self), let level = Self.call("SLSSpaceSetAbsoluteLevel", Level.self),
              let show = Self.call("SLSShowSpaces", Show.self), let move = Self.call("SLSSpaceAddWindowsAndRemoveFromSpaces", Move.self) else { return }
        let c = main()
        if space == nil {
            let s = create(c, 1, 0)
            guard s != 0 else { return }
            _ = level(c, s, 400)
            _ = show(c, [s] as CFArray)
            space = s
        }
        if let space { _ = move(c, space, windows.map(\.windowNumber) as CFArray, 7) }
    }
}

/// Glass goes flat in a window that isn't active, and nothing is active on the lock screen, so this one says it is.
final class Pane: NSPanel {
    override var canBecomeKey: Bool { false }
    @objc(_hasActiveAppearance) dynamic func hasActiveAppearance() -> Bool { true }
    @objc(_hasKeyAppearance) dynamic func hasKeyAppearance() -> Bool { true }
    @objc(_hasMainAppearance) dynamic func hasMainAppearance() -> Bool { true }
}

// MARK: what's on it

private extension View {
    @ViewBuilder func glassCard(_ radius: Double) -> some View {
        // glass doesn't show up in pictures, so a hidden test copy gets a plain card
        if Home.offScreen > 0, ProcessInfo.processInfo.environment["POTASSIUM_GLASS"] == nil { background(Color(white: 0.2), in: .rect(cornerRadius: radius, style: .continuous)) }
        else { shadow(color: .black.opacity(0.35), radius: 3, y: 1).glassEffect(.clear.tint(.black.opacity(0.38)).interactive(), in: .rect(cornerRadius: radius, style: .continuous)) }
    }
    /// Interactive glass: it swells and lights up when pressed. Apple's ready-made glass button greys its icon here.
    func glassButton(_ on: Bool = false) -> some View { glassEffect((on ? Glass.clear.tint(.white.opacity(0.35)) : .clear).interactive(), in: .circle).contentShape(.circle) }
}

private struct LockStrip: View {
    var body: some View {
        HStack { Image(systemName: "lock.fill").font(.system(size: 12)); Spacer() }
            .padding(.leading, 24).frame(maxWidth: .infinity, maxHeight: .infinity).background(NotchShape(radius: 11, flare: 10).fill(.black))
            .accessibilityHidden(true)
    }
}

struct LockWidgets: View {
    var body: some View {
        let p = Store.shared.prefs
        HStack(spacing: 14) {
            if p.widgets.contains("weather"), Ext.weather.on {
                card { HStack(spacing: 12) {
                    if let f = Sky.shared.now {
                        Image(systemName: Forecast.symbol(f.code, day: f.day)).font(.system(size: 22))
                        pair("\(f.temp)°", Sky.shared.line, 20)
                    } else { Icon(.cloud, 22); pair("weather", Store.shared.prefs.city.isEmpty ? "add your city" : Sky.shared.line, 14) }
                } }
            }
            if p.widgets.contains("batteries"), Ext.batteries.on, !Charges.shared.all.isEmpty { card { Rings(size: 32) } }
            if p.widgets.contains("next"), let n = Agenda.shared.next {
                TimelineView(.everyMinute) { t in
                    card { HStack(spacing: 10) {
                        Capsule().fill(.white).frame(width: 3, height: 32)
                        pair(p.lockPrivate ? "busy" : n.title, Self.when(n.start, t.date), 13)
                    } }
                }
                .frame(width: 154)
            }
            if p.widgets.contains("claude"), Ext.claude.on {
                card { HStack(spacing: 12) {
                    Icon(.gauge, 22)
                    if let l = ClaudeUsage.shared.limits.first { pair("\(l.used)%", l.resets.map { "resets in " + ClaudeLimit.left($0, Date()) } ?? l.name, 18) }
                    else if let t = ClaudeUsage.shared.totals { pair(ClaudeTotals.short(t.fiveHours), "last 5 hours", 18) }
                    else if ClaudeUsage.shared.missing { pair("claude", "not on this mac", 14) } else { BoneLines(widths: [0.6, 0.9], height: 9, gap: 7) }
                } }
            }
            if p.widgets.contains("system") {
                card { HStack(spacing: 12) {
                    Icon(.pulse, 22)
                    pair("\(Int((Stats.shared.cpu * 100).rounded()))%", "\(Int((Stats.shared.memory * 100).rounded()))% memory · \(Stats.shared.heat)", 18)
                } }
            }
            ForEach(Extra.added.filter { $0.shows(.lock) }) { e in
                if let l = e.lines.first { card { pair(l.value.isEmpty ? l.name : l.value, l.value.isEmpty ? l.detail : l.name, l.value.isEmpty ? 13 : 18).frame(maxWidth: .infinity, alignment: .leading) } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    static func when(_ d: Date, _ now: Date) -> String {
        let time = d.formatted(date: .omitted, time: .shortened), m = Int((d.timeIntervalSince(now) / 60).rounded(.up))
        if m <= 0 { return "now" }
        if m < 60 { return "\(time) · in \(m) min" }
        return Calendar.current.isDate(d, inSameDayAs: now) ? time : d.formatted(.dateTime.weekday(.abbreviated).hour().minute()).lowercased()
    }

    private func card(@ViewBuilder _ inside: () -> some View) -> some View { inside().padding(.horizontal, 12).frame(width: 154, height: 76).glassCard(24) }
    private func pair(_ a: String, _ b: String, _ size: Double) -> some View {
        VStack(alignment: .leading, spacing: 2) { Text(a).font(.system(size: size, weight: .semibold)); Text(b).font(.system(size: 11)).minimumScaleFactor(0.8) }.lineLimit(1)
    }
}

/// Where everything on the locked screen is, and how big.
@MainActor @Observable final class LockStage {
    enum Big { case small, art, words }
    var big = Big.small
    @ObservationIgnored var before = Big.small
    @ObservationIgnored var pretend: Int?
    var size = CGSize.zero
    var widgetsAt = 0.0

    /// Room for the message you can have on the lock screen, which macOS draws just under the player.
    var lift: Double {
        let text = pretend.map { String(repeating: "x", count: $0 * 50) } ?? NSDictionary(contentsOfFile: "/Library/Preferences/com.apple.loginwindow.plist")?["LoginwindowText"] as? String ?? ""
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return 0 }
        let lines = text.components(separatedBy: .newlines).reduce(0) { $0 + max(1, Int((Double($1.count) / 50).rounded(.up))) }
        return 48 + 18 * Double(min(lines, 4))
    }
}

/// Everything stays where it is in here and only changes size and place, so one layout can glide into the next.
private struct LockScene: View {
    let stage: LockStage
    private var song: NowPlaying { .shared }

    var body: some View {
        let p = Store.shared.prefs, big = stage.big, w = stage.size.width, h = stage.size.height
        let on = p.lockMusic && !song.title.isEmpty, side = big == .words, mid = w / 2
        let player = big == .small ? CGRect(x: mid - 180, y: h - 172, width: 360, height: 172) : CGRect(x: side ? mid - 415 : mid - 155, y: h - 158, width: 310, height: 158)
        let art = min(280, h - 158 - 16)
        let cover = big == .small ? CGRect(x: player.minX + 16, y: player.minY + 16, width: 56, height: 56) : CGRect(x: player.midX - art / 2, y: player.minY - 16 - art, width: art, height: art)
        ZStack(alignment: .topLeading) {
            Color.clear
            if p.lockWidgets, big == .small || !on { LockWidgets().frame(width: 860, height: 90).offset(x: mid - 430, y: stage.widgetsAt).transition(.haze(0, 0)) }
            if on {
                LockPlayer(stage: stage).frame(width: player.width, height: player.height).offset(x: player.minX, y: player.minY)
                Button { Lock.shared.toggleArt() } label: { Cover(size: cover.width) }
                    .buttonStyle(Press()).accessibilityLabel(big == .small ? "bigger cover" : "smaller cover")
                    .shadow(color: .black.opacity(big == .small ? 0 : 0.45), radius: big == .small ? 0 : 26, y: big == .small ? 0 : 12)
                    .offset(x: cover.minX, y: cover.minY)
                if side { LockWords().frame(width: min(520, w - mid - 20 + 48), height: h).offset(x: mid - 48).transition(.haze(56, 0.16)) }
            }
        }
        .frame(width: w, height: h).padding(.vertical, Lock.room)
        .animation(Motion.off ? nil : .easeOut(duration: 0.3), value: on)
    }
}

private struct Mist: ViewModifier {
    let blur: Double, x: Double, fade: Double
    func body(content: Content) -> some View { content.offset(x: x).blur(radius: blur).opacity(fade) }
}
private extension AnyTransition {
    /// Comes into focus a beat after the rest starts moving, and is gone before it lands.
    @MainActor static func haze(_ x: Double, _ wait: Double) -> AnyTransition {
        if Motion.off { return .identity }
        let away = AnyTransition.modifier(active: Mist(blur: 14, x: x, fade: 0), identity: Mist(blur: 0, x: 0, fade: 1))
        return .asymmetric(insertion: away.animation(.spring(response: 0.7, dampingFraction: 0.9).delay(wait)), removal: away.animation(.easeOut(duration: 0.26)))
    }
}

private struct LockPlayer: View {
    let stage: LockStage
    private var song: NowPlaying { .shared }

    var body: some View {
        let words = stage.big == .words, big = stage.big != .small
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    // the cover itself is drawn on top, as it leaves the card when it grows
                    Color.clear.frame(width: big ? 26 : 56, height: 1)
                    VStack(alignment: big ? .center : .leading, spacing: 2) {
                        Text(song.title).font(.system(size: 14.5, weight: .semibold))
                        Text(song.artist).font(.system(size: 13)).opacity(0.75)
                    }
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: big ? .center : .leading)
                    Bars(on: song.playing, count: 5).frame(width: 26, height: 17)
                }
                .frame(height: big ? 38 : 56)
                Spacer(minLength: 4)
                TimelineView(.periodic(from: .now, by: 0.5)) { t in Progress(elapsed: song.elapsed(t.date), length: song.length) }
                Spacer(minLength: 4)
                GlassEffectContainer(spacing: 10) {
                    ZStack {
                        HStack(spacing: 14) {
                            button("backward.fill", "previous", 14, 36) { song.press(.previous) }
                            button(song.playing ? "pause.fill" : "play.fill", song.playing ? "pause" : "play", 20, 44) { song.press(.toggle) }
                            button("forward.fill", "next", 14, 36) { song.press(.next) }
                        }
                        if Store.shared.prefs.lockLyrics, Store.shared.prefs.lyrics {
                            HStack {
                                Button { Lock.shared.toggleWords() } label: { Icon(.lyrics, 16).foregroundStyle(.white).frame(width: 34, height: 34).glassButton(words) }.buttonStyle(.plain).accessibilityLabel("lyrics")
                                Spacer()
                            }
                        }
                    }
                }
            }
            .padding(16).frame(maxWidth: .infinity, maxHeight: .infinity).glassCard(32)
    }

    private func button(_ symbol: String, _ name: String, _ size: Double, _ wide: Double, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: symbol).font(.system(size: size)).contentTransition(.symbolEffect(.replace)).foregroundStyle(.white).frame(width: wide, height: wide).glassButton() }.buttonStyle(.plain).accessibilityLabel(name)
    }
}

private struct LockWords: View {
    var body: some View { Words(limit: 24, size: 38, around: 2).shadow(color: .black.opacity(0.5), radius: 2, y: 1).shadow(color: .black.opacity(0.35), radius: 12) }
}
