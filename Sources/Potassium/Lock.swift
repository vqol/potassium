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
    private var bigWords = false
    private var startedMusic = false
    private var tick: Timer?
    private static let room = 40.0
    private var hold: IOPMAssertionID = 0
    private var letGo: Timer?
    private var wakes: NSObjectProtocol?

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
        stayOn()
        // if it did go off, it gets its time again when you wake it
        wakes = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { if Lock.shared.locked { Lock.shared.stayOn() } } }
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
        wakes.map(NSWorkspace.shared.notificationCenter.removeObserver)
        wakes = nil
        locked = false
        tick?.invalidate()
        tick = nil
        windows.forEach { $0.orderOut(nil) }
        windows = []
        if startedMusic { NowPlaying.shared.stop(); startedMusic = false }
    }

    func toggleWords() { bigWords.toggle(); Feedback.tap(); if locked { build() } }

    private func build() {
        windows.forEach { $0.orderOut(nil) }
        windows = []
        guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
        let f = screen.frame, p = Store.shared.prefs, words = bigWords && p.lockLyrics && p.lyrics
        /// x from the middle, y from the top.
        func put(_ v: some View, x: Double, y: Double, _ w: Double, _ h: Double) {
            // room all round, or the window's edge cuts off the glass's rim and shadow
            add(v.frame(width: w, height: h).padding(Self.room), NSRect(x: f.midX + x, y: f.maxY - y - h, width: w, height: h).insetBy(dx: -Self.room, dy: -Self.room))
        }
        if screen.safeAreaInsets.top > 0, let l = screen.auxiliaryTopLeftArea, let r = screen.auxiliaryTopRightArea {
            let w = r.minX - l.maxX, h = screen.safeAreaInsets.top
            add(LockStrip(), .init(x: l.maxX - 46, y: f.maxY - h, width: w + 92, height: h))
        }
        let low = f.height * 0.80
        if words {
            put(LockArt(), x: -400, y: low - 440, 280, 280)
            put(LockPlayer(words: true), x: -415, y: low - 146, 310, 158)
            put(LockWords(), x: -48, y: low - 440, min(520, f.width / 2 + 20), 440)
        } else {
            if p.lockWidgets { put(LockWidgets(), x: -330, y: f.height * 0.395, 660, 90) }
            if p.lockMusic { put(LockPlayer(words: false), x: -180, y: low - 172, 360, 172) }
        }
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
private final class Pane: NSPanel {
    override var canBecomeKey: Bool { false }
    @objc(_hasActiveAppearance) dynamic func hasActiveAppearance() -> Bool { true }
    @objc(_hasKeyAppearance) dynamic func hasKeyAppearance() -> Bool { true }
    @objc(_hasMainAppearance) dynamic func hasMainAppearance() -> Bool { true }
}

// MARK: what's on it

private extension View {
    func glassCard(_ radius: Double) -> some View { shadow(color: .black.opacity(0.35), radius: 3, y: 1).glassEffect(.clear.tint(.black.opacity(0.38)).interactive(), in: .rect(cornerRadius: radius, style: .continuous)) }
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
            if p.widgets.contains("weather"), Ext.weather.on, let f = Sky.shared.now {
                card { HStack(spacing: 12) {
                    Image(systemName: Forecast.symbol(f.code, day: f.day)).font(.system(size: 22))
                    pair("\(f.temp)°", Sky.shared.line, 20)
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
            if p.widgets.contains("claude"), Ext.claude.on, let t = ClaudeUsage.shared.totals {
                card { HStack(spacing: 12) { Icon(.gauge, 22); pair(ClaudeTotals.short(t.fiveHours), "last 5 hours", 18) } }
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

private struct LockPlayer: View {
    let words: Bool
    private var song: NowPlaying { .shared }

    var body: some View {
        // nothing at all when nothing's on
        if !song.title.isEmpty {
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    if !words { Cover(size: 56) } else { Spacer().frame(width: 26) }
                    VStack(alignment: words ? .center : .leading, spacing: 2) {
                        Text(song.title).font(.system(size: 14.5, weight: .semibold))
                        Text(song.artist).font(.system(size: 13)).opacity(0.75)
                    }
                    .lineLimit(1).frame(maxWidth: .infinity, alignment: words ? .center : .leading)
                    Bars(on: song.playing, count: 5).frame(width: 26, height: 17)
                }
                .frame(height: words ? 38 : 56)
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
    }

    private func button(_ symbol: String, _ name: String, _ size: Double, _ wide: Double, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: symbol).font(.system(size: size)).contentTransition(.symbolEffect(.replace)).foregroundStyle(.white).frame(width: wide, height: wide).glassButton() }.buttonStyle(.plain).accessibilityLabel(name)
    }
}

private struct LockArt: View {
    var body: some View { Button { Lock.shared.toggleWords() } label: { Cover(size: 280) }.buttonStyle(Press()).accessibilityLabel("close lyrics") }
}

private struct LockWords: View {
    var body: some View { Words(limit: 24, size: 38, around: 2).shadow(color: .black.opacity(0.5), radius: 2, y: 1).shadow(color: .black.opacity(0.35), radius: 12) }
}
