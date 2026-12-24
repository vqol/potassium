import AppKit
import Observation
import PotassiumCore
import SwiftUI

@MainActor @Observable final class NotchModel {
    enum Page: Int, CaseIterable {
        case home, shelf, glance, system, tools
        var glyph: Glyph { [.notch, .tray, .widgets, .gauge, .bolt][rawValue] }
        var name: String { ["home", "shelf", "at a glance", "system", "tools"][rawValue] }
        /// "At a glance" is only there once an extension has something to put in it.
        @MainActor static var shown: [Page] { allCases.filter { $0 != .glance || Extra.allCases.contains { $0.shows(.notch) } } }
    }
    /// The small thing beside the closed notch.
    enum Live { case none, charging, timer, music, lyrics, level, device, notice, ask, offer, loads, muted }

    var asking: Bool { live == .ask || live == .offer }
    var open = false
    var page = Page.home
    var live = Live.none
    var words = false
    var notch = CGSize(width: 190, height: 32)
    var hasNotch = false
    /// The lyric beside the closed notch, as big as the menu bar icons let it be.
    var lyric = LyricFit(free: 262)
    /// How far the black shape reaches left and right of the notch's middle, and down.
    var left = 95.0
    var right = 95.0
    var height = 32.0
    /// Where the notch's middle is inside the window.
    var middle = 95.0

    /// The curve that fills the corner between the shape's sides and the top of the screen.
    var flare: Double { open ? 16 : 10 }
    /// Goes up by one each time the notch lands shut, to set off the wobble.
    var landings = 0
    /// Pointed at, about to open.
    var near = false
    /// Which way the last page turn went.
    var forward = true
    var top: Double { hasNotch ? notch.height : 34 }
    var openHeight: Double { top + (words && page == .home ? 172 : 164) }
    var openWidth: Double { words && page == .home ? 868 : 688 }
}

/// Solid black around the notch: small live things while closed, pages when open.
@MainActor final class Notch {
    static let shared = Notch()
    let model = NotchModel()
    private var panel: NSPanel?
    private var watcher: Any?
    private var opening: DispatchWorkItem?
    private var shutting: DispatchWorkItem?
    private var fitting: DispatchWorkItem?
    private var isShutting = false
    private var measuring: Timer?
    var isUp: Bool { panel?.isVisible == true }

    func sync() {
        if Store.shared.prefs.notch { if panel == nil { build() } else { place() } }
        else if panel != nil { tearDown() }
    }

    private func build() {
        let p = NotchPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        let host = NotchHost()
        host.registerForDraggedTypes([.fileURL])
        let inside = NSHostingView(rootView: NotchView(model: model))
        inside.sizingOptions = []
        inside.frame = host.bounds
        inside.autoresizingMask = [.width, .height]
        host.addSubview(inside)
        p.contentView = host
        panel = p
        NowPlaying.shared.start()
        Power.shared.start()
        watcher = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Notch.shared.place() } }
        place()
    }

    private func tearDown() {
        [opening, shutting, fitting].forEach { $0?.cancel() }
        measure(false)
        watcher.map(NotificationCenter.default.removeObserver)
        panel?.orderOut(nil)
        panel?.contentView = nil
        panel = nil
        model.open = false
        NowPlaying.shared.stop()
        Power.shared.stop()
        Levels.shared.sync()
    }

    private var screen: NSScreen? { NSScreen.screens.first { $0.safeAreaInsets.top > 0 } ?? NSScreen.screens.first }

    private func place() {
        guard let s = screen else { return }
        if s.safeAreaInsets.top > 0, let l = s.auxiliaryTopLeftArea, let r = s.auxiliaryTopRightArea {
            model.hasNotch = true
            model.notch = CGSize(width: s.frame.width - l.width - r.width, height: s.safeAreaInsets.top)
        } else {
            model.hasNotch = false
            model.notch = CGSize(width: 130, height: 28)
        }
        if model.hasNotch || Store.shared.prefs.notchAnywhere { settle(); panel?.orderFrontRegardless() } else { panel?.orderOut(nil) }
        Levels.shared.sync()
    }

    // MARK: size

    /// Works out what the closed notch should show, then moves to the right size.
    func settle() {
        NowPlaying.shared.meter()
        guard panel != nil else { return }
        let p = Store.shared.prefs, song = NowPlaying.shared
        var live: NotchModel.Live = Power.shared.justPlugged && p.notchCharging ? .charging
            : Timers.shared.next != nil && p.notchTimers ? .timer
            : !Loads.shared.active.isEmpty && p.downloadsNotch ? .loads
            : !song.title.isEmpty && p.notchMusic ? (p.lyrics && song.lyrics?.lines.isEmpty == false ? .lyrics : .music)
            : Mic.shared.muted ? .muted : .none
        switch Pops.shared.now {
        case .volume, .brightness: live = .level
        case .device: live = .device
        case .notice: live = .notice
        case nil: break
        }
        if Loads.shared.offer != nil { live = .offer }
        if Asks.shared.up != nil { live = .ask }
        if live == .lyrics {
            let fit = LyricFit(free: free())
            if fit != model.lyric { withAnimation(Motion.wing) { model.lyric = fit } }
            if fit == nil { live = .music }
        }
        measure(live == .lyrics || (live == .music && model.lyric == nil))
        if live != model.live { withAnimation(Motion.wing) { model.live = live } }
        let half = model.notch.width / 2, flare = model.flare
        var l = half + flare, r = half + flare, h = model.notch.height
        if model.open {
            l = model.openWidth / 2 + flare
            r = l
            h = model.openHeight
        } else {
            let wing: (Double, Double) = switch live {
            case .none: (0, 0)
            case .charging: (84, 74)
            case .timer: (38, (Timers.shared.next?.end.timeIntervalSinceNow ?? 0) >= 3600 ? 76 : 62)
            case .music: (38, 42)
            case .lyrics: (72, model.lyric?.wing ?? 42)
            case .level: (28, 28)
            case .notice: (60, 60)
            case .device: (120, 78)
            case .ask: (130, 130)
            case .offer: (90, 90)
            // wide enough for 100%, its ring and a gap before the notch
            case .loads: (40, 78)
            case .muted: (38, 38)
            }
            l += wing.0
            r += wing.1
            if live == .level || live == .notice { h += 36 }
            if live == .ask { h += NotchAsk.height }
            if live == .offer { h += NotchOffer.height }
            // with no notch there's nothing to sit beside, so it's only a sliver until something's on
            if !model.hasNotch, live == .none { h = 5 }
            // leans towards the pointer just before it opens
            if model.near { l += 5; r += 5; h += 4 }
        }
        guard l != model.left || r != model.right || h != model.height || panel?.frame.width != l + r else { return }
        let opening = l + r > model.left + model.right && model.open, closing = isShutting
        // the window grows first and shrinks last, with room for the wobble to go past the edge
        frame(max(l, model.left) + 44, max(r, model.right) + 44, max(h, model.height) + 30)
        withAnimation(opening ? Motion.jelly : closing ? Motion.shut : Motion.wing) { model.left = l; model.right = r; model.height = h }
        if closing, Motion.springy { model.landings += 1 }
        isShutting = false
        fitting?.cancel()
        let w = DispatchWorkItem { [weak self] in self?.frame(l, r, h) }
        fitting = w
        if Motion.off { w.perform() } else { DispatchQueue.main.asyncAfter(deadline: .now() + 1.6, execute: w) }
    }

    /// From the notch to the first menu bar icon. Where the icons are needs no permission, only what's in them does.
    private func free() -> Double {
        #if DEBUG
        if let pretendRoom { return pretendRoom }
        #endif
        guard let s = screen, let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] else { return 262 }
        let edge = s.frame.midX + model.notch.width / 2, top = (NSScreen.screens.first?.frame.maxY ?? 0) - s.frame.maxY
        let icons = list.compactMap { w -> Double? in
            guard w[kCGWindowLayer as String] as? Int == Int(CGWindowLevelForKey(.statusWindow)), let b = w[kCGWindowBounds as String] as? [String: Double],
                  let x = b["X"], let y = b["Y"], let wide = b["Width"], let tall = b["Height"], abs(y - top) < 8, tall < 60, x + wide > edge, x < s.frame.maxX else { return nil }
            return x
        }
        // the curve at the edge, and a little air
        return (icons.min() ?? s.frame.maxX) - edge - 10 - 4
    }
    #if DEBUG
    var pretendRoom: Double?
    #endif

    /// Icons come and go without telling anyone, so look now and then, but only while there's a lyric to fit.
    private func measure(_ on: Bool) {
        if !on { measuring?.invalidate(); measuring = nil } else if measuring == nil {
            let t = Timer(timeInterval: 3, repeats: true) { _ in MainActor.assumeIsolated { if !Notch.shared.model.open { Notch.shared.settle() } } }
            t.tolerance = 1
            RunLoop.main.add(t, forMode: .common)
            measuring = t
        }
    }

    private func frame(_ l: Double, _ r: Double, _ h: Double) {
        guard let s = screen else { return }
        model.middle = l
        panel?.setFrame(NSRect(x: s.frame.midX - l, y: s.frame.maxY - h - Home.offScreen, width: l + r, height: h), display: true)
    }

    // MARK: opening

    func pointed() {
        shutting?.cancel()
        // the pointer is on its way to a button, so stay put
        guard !model.asking || model.open else { return }
        guard !model.open, Store.shared.prefs.notchOpen == 0 else { return }
        // long enough that crossing the menu bar doesn't set it off
        let w = DispatchWorkItem { [weak self] in self?.show() }
        opening?.cancel()
        opening = w
        model.near = true
        settle()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.11, execute: w)
    }

    func show(_ page: NotchModel.Page = .home) {
        opening?.cancel()
        shutting?.cancel()
        guard !model.open else { return }
        model.near = false
        model.page = page
        model.words = Store.shared.prefs.lyrics
        Feedback.tick()
        NowPlaying.shared.opened()
        Agenda.shared.read()
        Shelf.shared.tidy()
        withAnimation(Motion.jelly) { model.open = true }
        settle()
    }

    func hideSoon() {
        opening?.cancel()
        if model.near { model.near = false; settle() }
        shutting?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self, let panel = self.panel, !panel.frame.contains(NSEvent.mouseLocation) else { return }
            self.hide()
        }
        shutting = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: w)
    }

    func hide() {
        guard model.open else { return }
        isShutting = true
        withAnimation(Motion.shut) { model.open = false }
        settle()
    }

    func go(_ page: NotchModel.Page) {
        guard page != model.page else { return }
        Feedback.tick()
        model.forward = page.rawValue > model.page.rawValue
        withAnimation(Motion.page) { model.page = page }
        settle()
    }

    func turn(_ by: Int) {
        if !model.open { return model.asking ? () : show() }
        let all = NotchModel.Page.shown
        if let i = all.firstIndex(of: model.page), all.indices.contains(i + by) { go(all[i + by]) }
    }

    func toggleWords() {
        Feedback.tap()
        if !Store.shared.prefs.lyrics { Store.shared.change { $0.lyrics = true }; model.words = true }
        else { withAnimation(Motion.snap) { model.words.toggle() } }
        settle()
    }
}

private final class NotchPanel: NSPanel {
    /// Otherwise macOS pushes it down below the menu bar.
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

/// Pointing, swiping and dropping files.
final class NotchHost: NSView {
    private var travel: CGFloat = 0, turned = false

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
    }
    override func mouseEntered(with e: NSEvent) { Notch.shared.pointed() }
    override func mouseExited(with e: NSEvent) { Notch.shared.hideSoon() }

    /// One swipe turns one page.
    override func scrollWheel(with e: NSEvent) {
        guard e.momentumPhase == [] else { return }
        if e.phase == .began || e.phase == [] { travel = 0; turned = false }
        travel += e.scrollingDeltaX
        if !turned, abs(travel) > (e.phase == [] ? 2 : 40) { turned = true; Notch.shared.turn(travel < 0 ? 1 : -1) }
    }

    override func draggingEntered(_ s: NSDraggingInfo) -> NSDragOperation {
        if Notch.shared.model.open { Notch.shared.go(.shelf) } else { Notch.shared.show(.shelf) }
        return .copy
    }
    override func draggingUpdated(_ s: NSDraggingInfo) -> NSDragOperation { .copy }
    override func draggingExited(_ s: NSDraggingInfo?) { Notch.shared.hideSoon() }
    override func performDragOperation(_ s: NSDraggingInfo) -> Bool {
        let urls = s.draggingPasteboard.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
        Shelf.shared.add(urls)
        return !urls.isEmpty
    }
}

/// Flares out where it meets the top of the screen, like the notch itself.
struct NotchShape: Shape {
    var radius: Double, flare: Double
    var animatableData: AnimatablePair<Double, Double> { get { .init(radius, flare) } set { radius = newValue.first; flare = newValue.second } }

    func path(in r: CGRect) -> Path {
        let f = max(0, min(flare, r.height / 2)), c = max(0, min(radius, r.height - f)), a = r.minX + f, b = r.maxX - f
        let k = 0.5523          // makes a cubic curve a true quarter circle
        var p = Path()
        p.move(to: .init(x: r.minX, y: r.minY))
        p.addCurve(to: .init(x: a, y: r.minY + f), control1: .init(x: r.minX + f * k, y: r.minY), control2: .init(x: a, y: r.minY + f * (1 - k)))
        p.addLine(to: .init(x: a, y: r.maxY - c))
        p.addCurve(to: .init(x: a + c, y: r.maxY), control1: .init(x: a, y: r.maxY - c * 0.4), control2: .init(x: a + c * 0.4, y: r.maxY))
        p.addLine(to: .init(x: b - c, y: r.maxY))
        p.addCurve(to: .init(x: b, y: r.maxY - c), control1: .init(x: b - c * 0.4, y: r.maxY), control2: .init(x: b, y: r.maxY - c * 0.4))
        p.addLine(to: .init(x: b, y: r.minY + f))
        p.addCurve(to: .init(x: r.maxX, y: r.minY), control1: .init(x: b, y: r.minY + f * (1 - k)), control2: .init(x: r.maxX - f * k, y: r.minY))
        p.closeSubpath()
        return p
    }
}

// MARK: what's in it

/// The black shape and what's in it. It's told its size on every frame, so it knows how fast it's going and can blur to match.
private struct NotchBody<Inside: View>: View, @preconcurrency Animatable {
    var left: Double, right: Double, height: Double
    /// Where it's heading. Once there, it's sharp.
    let end: [Double]
    let wide: Double, deep: Double, middle: Double, radius: Double, flare: Double
    let inside: Inside
    let tap: () -> Void
    @State private var pace = Pace()

    var animatableData: AnimatablePair<Double, AnimatablePair<Double, Double>> {
        get { .init(left, .init(right, height)) }
        set { left = newValue.first; right = newValue.second.first; height = newValue.second.second }
    }

    /// How far it travels while a camera's shutter would be open.
    @MainActor private final class Pace {
        var w = 0.0, h = 0.0, at = 0.0, x = 0.0, y = 0.0
        func step(_ nw: Double, _ nh: Double, still: Bool) -> CGSize {
            let now = CACurrentMediaTime(), dt = now - at
            // asked twice in one frame
            if dt < 0.004, !still { return CGSize(width: x, height: y) }
            let far = dt > 0.1 || still
            // each side only moves half of what the width does
            x = far ? 0 : min(30, abs(nw - w) / 2 / dt * 0.022)
            y = far ? 0 : min(24, abs(nh - h) / dt * 0.022)
            if x < 0.8 { x = 0 }
            if y < 0.8 { y = 0 }
            w = nw; h = nh; at = now
            return CGSize(width: x, height: y)
        }
    }

    var body: some View {
        let w = max(0, left + right + wide), h = max(0, height + deep)
        let still = Motion.off || (wide == 0 && deep == 0 && zip([left, right, height], end).allSatisfy { abs($0 - $1) < 0.01 })
        let go = pace.step(w, h, still: still), shape = NotchShape(radius: radius, flare: flare)
        Color.black
            .overlay(alignment: .top) { inside.modifier(Smear(x: go.width * 0.22, y: go.height * 0.22)) }
            .frame(width: w, height: h)
            // everything lives inside the black, also while it moves
            .clipShape(shape).contentShape(shape)
            // the edge itself leaves a trail
            .background(alignment: .top) {
                ZStack(alignment: .top) {
                    ForEach(1..<7) { i in
                        let f = Double(i) / 6
                        shape.fill(.black).frame(width: w + go.width * f, height: h + go.height * f * 0.5).opacity(go == .zero ? 0 : 0.26)
                    }
                }
                .frame(width: w, height: h, alignment: .top).allowsHitTesting(false)
            }
            .onTapGesture(perform: tap)
            .offset(x: middle - left - wide / 2)
    }
}

/// Blur in the direction something moves: squashed, blurred, then stretched back out.
struct Smear: ViewModifier, @preconcurrency Animatable {
    var x: Double, y: Double
    var animatableData: AnimatablePair<Double, Double> { get { .init(x, y) } set { x = newValue.first; y = newValue.second } }
    func body(content: Content) -> some View {
        let r = max(min(x, y), max(x, y) / 6), kx = r > 0.05 ? max(1, x / r) : 1, ky = r > 0.05 ? max(1, y / r) : 1
        content.scaleEffect(x: 1 / kx, y: 1 / ky).blur(radius: r > 0.05 ? r : 0).scaleEffect(x: kx, y: ky)
    }
}

private struct NotchView: View {
    let model: NotchModel
    @Namespace private var space

    var body: some View {
        // after it lands shut it wobbles by a tenth: out and thin, then in and deep
        KeyframeAnimator(initialValue: 0.0, trigger: model.landings) { wobble in
            let wide = wobble * 0.1 * model.notch.width, deep = -wobble * 0.1 * model.notch.height
            NotchBody(left: model.left, right: model.right, height: model.height, end: [model.left, model.right, model.height], wide: wide, deep: deep, middle: model.middle,
                      radius: model.open ? 36 : model.asking ? 26 : 11, flare: model.flare, inside: inside) { if !model.open, !model.asking { Notch.shared.show() } }
        } keyframes: { _ in
            KeyframeTrack {
                LinearKeyframe(0, duration: 0.34)
                CubicKeyframe(1, duration: 0.17)
                CubicKeyframe(-0.5, duration: 0.18)
                CubicKeyframe(0.22, duration: 0.18)
                CubicKeyframe(0, duration: 0.2)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .foregroundStyle(Theme.text)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }

    @ViewBuilder private var inside: some View {
        if model.open {
            VStack(spacing: 0) {
                TopRow(model: model).frame(height: model.top)
                Group {
                    switch model.page {
                    case .home: HomePage(model: model, space: space)
                    case .shelf: ShelfPage()
                    case .glance: GlancePage()
                    case .system: Dashboard()
                    case .tools: ToolsPage()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top).padding(.top, 14)
                .transition(.turn(forward: model.forward))
            }
            .padding(.horizontal, 26 + model.flare)
            // laid out at its full size from the start, so nothing slides about as the shape grows
            .frame(width: model.openWidth + 2 * model.flare, height: model.openHeight)
            .overlay(alignment: .bottom) {
                if Pops.shared.now != nil { PopRow().padding(.horizontal, 40).frame(width: 360, height: 40).background(.black).transition(.opacity) }
            }
            .transition(.soft)
        } else if model.live == .level || model.live == .notice {
            PopRow().padding(.horizontal, 18 + model.flare).frame(height: 36).padding(.top, model.notch.height - 3).transition(.soft)
        } else if model.live == .ask {
            if let e = Asks.shared.up { NotchAsk(entry: e).padding(.horizontal, model.flare).padding(.top, model.notch.height).transition(.soft) }
        } else if model.live == .offer {
            if let o = Loads.shared.offer { NotchOffer(offer: o).padding(.horizontal, model.flare).padding(.top, model.notch.height).transition(.soft) }
        } else if model.live != .none {
            LiveRow(model: model, space: space).padding(.horizontal, model.flare).transition(.soft)
        }
    }
}

/// Volume, brightness and messages, just under the notch.
private struct PopRow: View {
    var body: some View {
        HStack(spacing: 11) {
            switch Pops.shared.now {
            case .volume(let v, let muted): bar(muted || v == 0 ? .mute : .sound, muted ? 0 : v)
            case .brightness(let v): bar(.sun, v)
            case .notice(let text, let bad):
                Icon(bad ? .info : .tick, 14).foregroundStyle(bad ? Theme.danger : Theme.dim)
                Text(text).font(.system(size: 12.5, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
            case .device(let name, let level): Text(name + (level.map { " \($0)%" } ?? "")).font(.system(size: 12.5, weight: .semibold)).lineLimit(1)
            case nil: EmptyView()
            }
        }
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private func bar(_ g: Glyph, _ v: Int) -> some View {
        Icon(g, 16)
        GeometryReader { r in
            Capsule().fill(Theme.over(0.18)).overlay(alignment: .leading) { Capsule().fill(.white).frame(width: r.size.width * Double(v) / 100) }.clipShape(.capsule)
        }
        .frame(height: 6).animation(Motion.off ? nil : .easeOut(duration: 0.12), value: v)
        Text("\(v)").font(.system(size: 12.5, weight: .semibold)).monospacedDigit().frame(width: 27, alignment: .trailing)
    }
}

/// Level with the notch: half the buttons on its left, half on its right.
private struct TopRow: View {
    let model: NotchModel

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 4) { ForEach(NotchModel.Page.shown.filter { $0.rawValue < 3 }, id: \.self) { tab($0) } }.frame(maxWidth: .infinity, alignment: .leading)
            Color.clear.frame(width: model.hasNotch ? model.notch.width : 40)
            HStack(spacing: 4) {
                tab(.system)
                tab(.tools)
                Spacer(minLength: 0)
                if let b = Power.shared.battery {
                    Text("\(Int((b.level * 100).rounded()))%").font(.system(size: 11, weight: .medium)).monospacedDigit().foregroundStyle(Theme.dim)
                    Battery(level: b.level, plugged: b.plugged).padding(.horizontal, 5)
                }
                if Store.shared.prefs.micButton {
                    Button { Mic.shared.toggle() } label: { MicSign(size: 12.5, off: Mic.shared.muted).frame(width: 26, height: 24).background(Mic.shared.muted ? Theme.danger.opacity(0.18) : .clear, in: .capsule).contentShape(.capsule) }
                        .buttonStyle(.plain).help(Mic.shared.muted ? "microphone is off" : "mute the microphone").accessibilityLabel(Mic.shared.muted ? "unmute the microphone" : "mute the microphone")
                }
                Button { Feedback.tap(); Notch.shared.hide(); SettingsWindow.open(.customise); SettingsModel.shared.tab = 2 } label: { Icon(.gear, 15).foregroundStyle(Theme.dim).frame(width: 24, height: 24).contentShape(.rect) }
                    .buttonStyle(.plain).accessibilityLabel("notch settings")
            }
            .padding(.leading, 10).frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func tab(_ p: NotchModel.Page) -> some View {
        Button { Notch.shared.go(p) } label: {
            Icon(p.glyph, 15).foregroundStyle(model.page == p ? Theme.text : Theme.faint)
                .frame(width: 34, height: 24).background(model.page == p ? Theme.over(0.15) : .clear, in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain).help(p.name).accessibilityLabel(p.name).accessibilityAddTraits(model.page == p ? .isSelected : [])
    }
}

private struct Battery: View {
    let level: Double, plugged: Bool
    var body: some View {
        RoundedRectangle(cornerRadius: 3).strokeBorder(Theme.dim, lineWidth: 1).frame(width: 21, height: 11)
            .overlay(alignment: .leading) {
                RoundedRectangle(cornerRadius: 1.5).fill(level < 0.2 && !plugged ? Theme.danger : plugged ? Theme.dot : Theme.text)
                    .frame(width: max(2, 17 * level), height: 7).padding(.leading, 2)
            }
            .accessibilityHidden(true)
    }
}

// MARK: closed

private struct LiveRow: View {
    let model: NotchModel, space: Namespace.ID
    private var song: NowPlaying { .shared }

    var body: some View {
        HStack(spacing: 0) {
            left.overlay(alignment: .bottomTrailing) { if Mic.shared.muted, model.live != .muted { MicSign(size: 9).padding(2.5).background(.black, in: .circle).offset(x: 6, y: 5) } }
                .frame(minWidth: model.live == .device ? 104 : nil, maxWidth: .infinity, alignment: .leading).padding(.leading, 12)
            // the lyric needs more room on its side than the art does on its own
            if model.live != .lyrics { Color.clear.frame(width: model.live == .device ? model.notch.width : model.notch.width - 40) }
            if model.live == .lyrics { right.frame(width: model.lyric?.width ?? 20, alignment: .leading).padding(.trailing, 12) }
            else { right.frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 12) }
        }
        .font(.system(size: 12, weight: .semibold)).frame(height: model.notch.height)
    }

    @ViewBuilder private var left: some View {
        switch model.live {
        case .charging: Text("charging").foregroundStyle(Theme.dot)
        case .timer: Icon(.timer, 16)
        case .muted: MicSign(size: 13)
        case .loads: Icon(.tray, 16).foregroundStyle(Loads.shared.active.first.map { Loads.shared.tint($0.id) } ?? Theme.text)
        case .music: Cover(size: 21, space: space)
        case .lyrics: HStack(spacing: 8) { Cover(size: 21, space: space); Bars(on: song.playing, count: 4).frame(width: 18, height: 14) }
        case .device: HStack(spacing: 7) { Image(systemName: "headphones").font(.system(size: 13)); if case .device(let n, _) = Pops.shared.now { Text(n).lineLimit(1) } }
        case .none, .level, .notice, .ask, .offer: EmptyView()
        }
    }

    @ViewBuilder private var right: some View {
        switch model.live {
        case .charging:
            HStack(spacing: 4) { Text("\(Int(((Power.shared.battery?.level ?? 0) * 100).rounded()))%").monospacedDigit(); Icon(.bolt, 13) }.foregroundStyle(Theme.dot)
        case .timer:
            if let t = Timers.shared.next { Text(timerInterval: Date()...max(t.end, Date()), countsDown: true).monospacedDigit().multilineTextAlignment(.trailing).fixedSize() }
        case .loads:
            HStack(spacing: 6) {
                let part = Loads.shared.part
                if let part { Text("\(Int(part * 100))%").monospacedDigit().fixedSize() }
                Circle().stroke(Theme.over(0.2), lineWidth: 2.5).overlay(Circle().trim(from: 0, to: part ?? 0.2).stroke(.white, style: .init(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90)).animation(Motion.off ? nil : .linear(duration: 0.25), value: part)).frame(width: 14, height: 14)
            }
        case .music: Bars(on: song.playing, count: 5).frame(width: 24, height: 15)
        case .lyrics:
            WordLine(limit: model.lyric?.limit ?? 8, size: model.lyric?.size ?? 12.5)
        case .device:
            if case .device(_, let v?) = Pops.shared.now {
                HStack(spacing: 6) {
                    Text("\(v)%").monospacedDigit()
                    Circle().stroke(Theme.dot.opacity(0.25), lineWidth: 2.5).overlay(Circle().trim(from: 0, to: Double(v) / 100).stroke(Theme.dot, style: .init(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))).frame(width: 14, height: 14)
                }
                .foregroundStyle(Theme.dot)
            }
        case .none, .level, .notice, .ask, .offer, .muted: EmptyView()
        }
    }
}

/// The song's cover. The small one beside the notch and the big one in the player are the same thing moving.
struct Cover: View {
    let size: Double
    var space: Namespace.ID?

    var body: some View {
        if let space { picture.matchedGeometryEffect(id: "cover", in: space).frame(width: size, height: size) } else { picture.frame(width: size, height: size) }
    }

    private var picture: some View {
        Color.clear.overlay {
            if let a = NowPlaying.shared.art { Image(nsImage: a).resizable().scaledToFill().allowsHitTesting(false) }
            else if NowPlaying.shared.fetching { Bone(height: size, radius: 0) }
            else { LinearGradient(colors: [Color(hex: 0x2C2C32), Color(hex: 0x17171A)], startPoint: .top, endPoint: .bottom).overlay(Icon(.music, size * 0.42).foregroundStyle(Theme.faint)) }
        }
        .clipShape(Round()).contentShape(Round()).overlay(Round().stroke(Theme.over(0.14), lineWidth: 1)).accessibilityHidden(true)
    }

    /// Keeps its corners in proportion at every size on the way.
    private struct Round: Shape { func path(in r: CGRect) -> Path { Path(roundedRect: r, cornerRadius: min(r.width, r.height) * 0.2, style: .continuous) } }
}

/// Comes into focus as it arrives.
private struct Haze: ViewModifier {
    let blur: Double, scale: Double, x: Double, fade: Double
    func body(content: Content) -> some View { content.scaleEffect(scale, anchor: .top).offset(x: x).blur(radius: blur).opacity(fade) }
}

private extension AnyTransition {
    /// In a beat after the shape starts moving, and out before it finishes.
    @MainActor static var soft: AnyTransition {
        if Motion.off { return .identity }
        let away = AnyTransition.modifier(active: Haze(blur: 9, scale: 0.92, x: 0, fade: 0), identity: Haze(blur: 0, scale: 1, x: 0, fade: 1))
        return .asymmetric(insertion: away.animation(.spring(response: 0.62, dampingFraction: 0.82).delay(0.12)), removal: away.animation(.easeOut(duration: 0.24)))
    }
    @MainActor static func turn(forward: Bool) -> AnyTransition {
        if Motion.off { return .identity }
        // smeared sideways, the way it's going
        func side(_ x: Double) -> AnyTransition { .modifier(active: Haze(blur: 0, scale: 0.98, x: x, fade: 0), identity: Haze(blur: 0, scale: 1, x: 0, fade: 1)).combined(with: .modifier(active: Smear(x: 10, y: 0.8), identity: Smear(x: 0, y: 0))) }
        return .asymmetric(insertion: side(forward ? 46 : -46), removal: side(forward ? -46 : 46))
    }
}

/// A little movement while something plays. It isn't listening to the sound.
struct Bars: View {
    let on: Bool, count: Int
    var body: some View { Moving(level: on ? 1 : 0, count: count).animation(Motion.off ? nil : .spring(response: 0.55, dampingFraction: 0.8), value: on).accessibilityHidden(true) }

    /// At level 0 every bar has shrunk to a dot.
    private struct Moving: View, Animatable {
        var level: Double
        let count: Int
        nonisolated var animatableData: Double { get { level } set { level = newValue } }

        var body: some View {
            TimelineView(.animation(minimumInterval: 1.0 / 30, paused: level < 0.001 || Motion.off)) { t in
                Canvas { c, size in
                    let real = SoundMeter.shared.bands, time = t.date.timeIntervalSinceReferenceDate, w = size.width / (Double(count) * 1.8 - 0.8)
                    for i in 0..<count {
                        let x = Double(i)
                        // the song itself, or a slow wave until we're allowed to hear it
                        let wave = real.map { 0.12 + 0.88 * Double($0[min(4, i * 5 / count)]) } ?? 0.42 + 0.18 * sin(time * 3 - x * 0.9)
                        let h = max(w, w + (size.height * wave - w) * min(1, max(0, level)))
                        c.fill(Path(roundedRect: CGRect(x: x * w * 1.8, y: (size.height - h) / 2, width: w, height: h), cornerRadius: w / 2), with: .color(.white))
                    }
                }
            }
        }
    }
}

// MARK: pages

private struct HomePage: View {
    let model: NotchModel, space: Namespace.ID
    private var song: NowPlaying { .shared }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Button { Feedback.tap(); Notch.shared.hide() } label: { Cover(size: 122, space: space) }.buttonStyle(Press()).accessibilityLabel("make the notch small").shadow(color: .white.opacity(song.playing ? 0.12 : 0), radius: 16)
            player.padding(.leading, 20).padding(.trailing, 26)
            if model.words { Words(limit: 38, size: 20, around: 1).frame(width: 348, height: 132) }
            else if Store.shared.prefs.notchCalendar { Week().frame(width: 196) }
        }
    }

    private var player: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    if song.title.isEmpty, song.fetching { Bone(width: 130, height: 15).padding(.bottom, 5); Bone(width: 84, height: 11) } else {
                    Text(song.title.isEmpty ? "nothing playing" : song.title).font(.system(size: 16.5, weight: .semibold))
                    Text(song.title.isEmpty ? "play a song in music or spotify" : song.artist).font(.system(size: 13)).foregroundStyle(Theme.dim)
                    }
                }
                .lineLimit(1)
                Spacer(minLength: 8)
                if !song.title.isEmpty { Bars(on: song.playing, count: 5).frame(width: 25, height: 17) }
            }
            .frame(height: 44)
            TimelineView(.periodic(from: .now, by: 0.5)) { t in Progress(elapsed: song.elapsed(t.date), length: song.length) }.padding(.top, 13)
            ZStack {
                HStack(spacing: 36) {
                    button("backward.fill", "previous", 16) { song.press(.previous) }
                    button(song.playing ? "pause.fill" : "play.fill", song.playing ? "pause" : "play", 21) { song.press(.toggle) }
                    button("forward.fill", "next", 16) { song.press(.next) }
                }
                HStack {
                    Spacer()
                    Button { Notch.shared.toggleWords() } label: {
                        Icon(.lyrics, 15).foregroundStyle(model.words ? Theme.text : Theme.faint).frame(width: 32, height: 32).background(model.words ? Theme.over(0.2) : .clear, in: .circle).contentShape(.circle)
                    }
                    .buttonStyle(.plain).accessibilityLabel("lyrics")
                    .help("lyrics. finding them sends the song name and artist to lrclib.net")
                }
            }
            .frame(height: 36).padding(.top, 10)
        }
    }

    private func button(_ symbol: String, _ name: String, _ size: Double, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { Image(systemName: symbol).font(.system(size: size)).frame(width: 34, height: 34).contentShape(.rect) }.buttonStyle(Press()).accessibilityLabel(name)
    }
}

struct Progress: View {
    let elapsed: Double, length: Double
    @State private var drag: Double?

    var body: some View {
        let part = drag ?? (length > 0 ? elapsed / length : 0)
        HStack(spacing: 9) {
            Text(clock(part * length)).frame(width: 32, alignment: .leading)
            GeometryReader { g in
                Capsule().fill(Theme.over(0.17)).overlay(alignment: .leading) { Capsule().fill(.white).frame(width: g.size.width * min(1, max(0, part))) }
                    .frame(height: drag == nil ? 5 : 8).frame(maxHeight: .infinity).contentShape(.rect)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { drag = min(1, max(0, $0.location.x / g.size.width)) }
                        .onEnded { _ in if let drag { NowPlaying.shared.jump(to: drag * length) }; drag = nil })
            }
            .disabled(length <= 0)
            Text(length > 0 ? "-" + clock(length * (1 - part)) : "").frame(width: 36, alignment: .trailing)
        }
        .font(.system(size: 11.5, weight: .medium)).monospacedDigit().foregroundStyle(Theme.dim).frame(height: 14)
    }
    private func clock(_ s: Double) -> String { let n = Int(max(0, s)); return "\(n / 60):" + String(format: "%02d", n % 60) }
}


private struct Week: View {
    private var agenda: Agenda { .shared }

    var body: some View {
        let cal = Calendar.current, today = cal.startOfDay(for: Date())
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 0) {
                ForEach(-3..<2, id: \.self) { n in
                    let d = cal.date(byAdding: .day, value: n, to: today)!
                    VStack(spacing: 6) {
                        Text(d.formatted(.dateTime.weekday(.abbreviated)).lowercased()).font(.system(size: 11)).foregroundStyle(Theme.dim)
                        Text("\(cal.component(.day, from: d))").font(.system(size: 12.5, weight: n == 0 ? .bold : .medium)).foregroundStyle(n == 0 ? Theme.onAccent : Theme.text)
                            .frame(width: 24, height: 24).background(n == 0 ? Theme.accent : .clear, in: .circle)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            if agenda.access != .fullAccess {
                Text("see what’s next here").font(.system(size: 12.5)).foregroundStyle(Theme.dim).padding(.top, 13).padding(.bottom, 9)
                pill(agenda.access == .notDetermined ? "show my events" : "allow in system settings") { agenda.ask() }
            } else if let e = agenda.next {
                HStack(spacing: 10) {
                    Capsule().fill(Theme.accent).frame(width: 3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(e.title).font(.system(size: 13.5, weight: .semibold)).lineLimit(1)
                        TimelineView(.periodic(from: .now, by: 30)) { t in Text(when(e, t.date)).font(.system(size: 12)).foregroundStyle(Theme.dim).lineLimit(1) }
                    }
                }
                .frame(height: 35).padding(.top, 12).padding(.bottom, 9)
                if let u = e.call { pill("join call") { NSWorkspace.outside?.open(u); Notch.shared.hide() } }
            } else {
                Text("nothing coming up").font(.system(size: 13.5, weight: .semibold)).padding(.top, 14)
                Text("your week is clear").font(.system(size: 12)).foregroundStyle(Theme.dim).padding(.top, 2)
            }
        }
    }

    private func when(_ e: Agenda.Next, _ now: Date) -> String {
        let time = e.start.formatted(date: .omitted, time: .shortened), m = Int((e.start.timeIntervalSince(now) / 60).rounded(.up))
        if e.start <= now { return "on now, until " + e.end.formatted(date: .omitted, time: .shortened) }
        if m < 60 { return "\(time) · in \(m) min" }
        if Calendar.current.isDateInToday(e.start) { return time }
        return (Calendar.current.isDateInTomorrow(e.start) ? "tomorrow" : e.start.formatted(.dateTime.weekday(.wide)).lowercased()) + " · " + time
    }

    private func pill(_ name: String, _ act: @escaping () -> Void) -> some View {
        Button { Feedback.tap(); act() } label: { Text(name).font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.onAccent).frame(maxWidth: .infinity).frame(height: 32).background(Theme.accent, in: .capsule) }.buttonStyle(Press())
    }
}

private struct ShelfPage: View {
    private var shelf: Shelf { .shared }
    private var going: [String] { Store.shared.prefs.downloadsNotch ? Loads.shared.files.filter { $0.state == .going || $0.state == .waiting || $0.state == .paused }.map(\.id) : [] }

    var body: some View {
        HStack(spacing: 14) {
            if shelf.files.isEmpty, going.isEmpty {
                VStack(spacing: 7) { Icon(.tray, 22).foregroundStyle(Theme.faint); Text("drop files here to keep them close").font(.system(size: 12.5)).foregroundStyle(Theme.dim) }
                    .frame(maxWidth: .infinity, maxHeight: .infinity).overlay(dashes)
            } else {
                ScrollView(.horizontal) { HStack(spacing: 10) { ForEach(going, id: \.self) { ShelfLoad(id: $0) }; ForEach(shelf.files, id: \.self) { file($0) } }.frame(maxHeight: .infinity) }.scrollIndicators(.never)
                if !shelf.files.isEmpty { Button { Feedback.tap(); shelf.clear() } label: { Text("clear").font(.system(size: 11.5)).foregroundStyle(Theme.dim).padding(6).contentShape(.rect) }.buttonStyle(.plain) }
            }
            Button { Feedback.tap(); shelf.airdrop() } label: {
                VStack(spacing: 7) { Image(systemName: "dot.radiowaves.left.and.right").font(.system(size: 21)); Text("airdrop").font(.system(size: 11.5)).foregroundStyle(Theme.dim) }
                    .frame(width: 104).frame(maxHeight: .infinity).overlay(dashes).contentShape(.rect)
            }
            .buttonStyle(Press())
        }
        .frame(height: 122)
    }

    private var dashes: some View { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.over(0.2), style: .init(lineWidth: 1.2, dash: [4, 4])) }

    private func file(_ u: URL) -> some View {
        VStack(spacing: 6) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: u.path)).resizable().frame(width: 56, height: 56)
            Text(u.deletingPathExtension().lastPathComponent).font(.system(size: 11)).foregroundStyle(Theme.dim).lineLimit(1).truncationMode(.middle)
        }
        .frame(width: 80).contentShape(.rect)
        .onDrag { NSItemProvider(contentsOf: u) ?? NSItemProvider() }
        .onTapGesture(count: 2) { NSWorkspace.outside?.open(u) }
        .contextMenu {
            Button("open") { NSWorkspace.outside?.open(u) }
            Button("show in finder") { NSWorkspace.outside?.activateFileViewerSelecting([u]) }
            Button("take off the shelf") { shelf.remove(u) }
        }
        .help(u.lastPathComponent)
    }
}
