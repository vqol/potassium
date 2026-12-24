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
    /// Everything that moves, moving together: how far the shape reaches from the notch's middle, its corners,
    /// how open it is (0 to 1), and how wide the pages are laid out.
    var left = 95.0; var right = 95.0; var height = 32.0; var radius = 11.0; var flare = 10.0; var shown = 0.0; var wide = 720.0
    /// How far it travels while a camera's shutter would be open.
    var smear = CGSize.zero

    /// Pointed at, about to open.
    var near = false
    /// Which way the last page turn went.
    var forward = true
    var top: Double { hasNotch ? notch.height : 34 }
    var openHeight: Double { top + (words && page == .home ? 172 : 164) }
    var openWidth: Double { width(page) }
    func width(_ p: Page) -> Double { words && p == .home ? 868 : 688 }
}

/// Solid black around the notch: small live things while closed, pages when open.
@MainActor final class Notch {
    /// Only the notch of a see-through test copy comes near the screen. Everything else stays far below it.
    private static var away: Double { Home.ghost ? 300 : Home.offScreen }
    static let shared = Notch()
    let model = NotchModel()
    private var panel: NSPanel?
    private var watcher: Any?
    private var opening: DispatchWorkItem?
    private var shutting: DispatchWorkItem?
    private var host: NotchHost?
    /// left, right, height, radius, flare, how open out of 100, page width
    private var glide = Glide([95, 95, 32, 11, 10, 0, 720])
    private var pace = 12.0
    private var link: CADisplayLink?, clock: Timer?, last = 0.0
    private var size = CGSize.zero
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
        if Home.ghost { p.alphaValue = 0; p.ignoresMouseEvents = true }
        p.contentView = host
        self.host = host
        panel = p
        NowPlaying.shared.start()
        Power.shared.start()
        watcher = NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { Notch.shared.place() } }
        place()
    }

    private func tearDown() {
        [opening, shutting].forEach { $0?.cancel() }
        measure(false)
        watcher.map(NotificationCenter.default.removeObserver)
        panel?.orderOut(nil)
        stopMoving()
        glide.jump()
        host = nil
        size = .zero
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
        if model.hasNotch || Store.shared.prefs.notchAnywhere { size = .zero; settle(); panel?.orderFrontRegardless() } else { panel?.orderOut(nil) }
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
        let half = model.notch.width / 2, flare = model.open ? 16.0 : 10.0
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
        let wide = model.open ? model.openWidth + 32 : glide.to[6]
        // laid out at its full size before the shape gets there
        if model.open, glide.at[5] == 0 { glide.put(6, wide) }
        let to = [l, r, h, model.open ? 36 : live == .ask || live == .offer ? 26 : 11, flare, model.open ? 100 : 0, wide]
        guard to != glide.to || size == .zero else { return }
        pace = Motion.pace(model.open != (glide.to[5] == 100) ? (model.open ? .open : .shut) : .wing)
        glide.to = to
        if Motion.off || size == .zero { glide.jump() }
        track()
        // big enough for the whole trip before it sets off, and trimmed once it's there
        if glide.resting { arrive() } else {
            fit(max(l, r, glide.at[0], glide.at[1], size.width / 2) + 30, max(h, glide.at[2], size.height) + 14)
            startMoving()
        }
    }

    // MARK: moving

    private func startMoving() {
        guard link == nil, clock == nil else { return }
        last = CACurrentMediaTime()
        if Home.offScreen > 0, !Home.ghost {
            // there's no screen to keep time with out there
            clock = Timer(timeInterval: 1 / 60, repeats: true) { _ in MainActor.assumeIsolated { Notch.shared.move() } }
            clock.map { RunLoop.main.add($0, forMode: .common) }
        } else {
            link = host?.displayLink(target: self, selector: #selector(move))
            link?.add(to: .main, forMode: .common)
        }
    }
    private func stopMoving() { link?.invalidate(); link = nil; clock?.invalidate(); clock = nil }

    @objc private func move() {
        let now = CACurrentMediaTime(), dt = now - last
        last = now
        // late frames are made up for, so a busy mac doesn't slow it down. only a real hang is capped
        glide.step(min(dt, 1 / 15), pace: pace)
        if glide.resting { arrive() } else { apply() }
        #if DEBUG
        if !tape.isEmpty || recorded != nil {
            tape.append(String(format: "%.0f:%.0f,%.0f,%.2f,w%.0f", (now - began) * 1000, model.left + model.right, model.height, model.shown, size.width))
            if glide.resting { recorded?(tape.joined(separator: " ")); recorded = nil; tape = [] }
        }
        #endif
    }
    #if DEBUG
    private var tape: [String] = [], recorded: ((String) -> Void)?, began = 0.0
    func record(_ done: @escaping (String) -> Void) { tape = []; recorded = done; began = CACurrentMediaTime() }
    #endif

    private func arrive() {
        stopMoving()
        apply()
        fit(max(glide.at[0], glide.at[1]), glide.at[2])
    }

    private func apply() {
        let a = glide.at, v = glide.speed
        model.left = a[0]; model.right = a[1]; model.height = a[2]; model.radius = a[3]; model.flare = a[4]; model.shown = a[5] / 100; model.wide = a[6]
        func far(_ s: Double, _ most: Double) -> Double { let d = abs(s) * 0.034; return Motion.off || d < 0.6 ? 0 : min(most, d) }
        model.smear = CGSize(width: far((v[0] + v[1]) / 2, 30), height: far(v[2], 24))
    }

    /// The window always has the notch in its middle, so changing its size never moves what's in it.
    private func fit(_ half: Double, _ h: Double) {
        guard let s = screen else { return }
        let want = CGSize(width: (half).rounded(.up) * 2, height: h.rounded(.up))
        guard want != size else { return }
        size = want
        panel?.setFrame(NSRect(x: s.frame.midX - want.width / 2, y: s.frame.maxY - want.height - Self.away, width: want.width, height: want.height), display: true)
        track()
    }

    /// Where the pointer counts as being on it: where the shape is headed, not the clear part of the window.
    var reach: NSRect {
        guard let s = screen else { return .zero }
        return NSRect(x: s.frame.midX - glide.to[0], y: s.frame.maxY - glide.to[2] - Self.away, width: glide.to[0] + glide.to[1], height: glide.to[2] + 20)
    }
    /// The top row of the screen counts as above it, so the reach goes a little past the edge.
    var isPointedAt: Bool { reach.contains(Self.pointer()) }
    static var pointer: () -> NSPoint = { NSEvent.mouseLocation }
    #if DEBUG
    func look() { host?.look() }
    #endif
    private func track() { host?.updateTrackingAreas() }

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

    // MARK: opening

    func pointed() {
        shutting?.cancel()
        // the pointer is on its way to a button, so stay put
        guard !model.asking || model.open else { return }
        guard !model.open, Store.shared.prefs.notchOpen == 0 else { return }
        // long enough that crossing the menu bar doesn't set it off
        let w = DispatchWorkItem { [weak self] in if self?.isPointedAt == true { self?.show() } }
        opening?.cancel()
        opening = w
        model.near = true
        settle()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.06, execute: w)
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
        model.open = true
        settle()
    }

    func hideSoon() {
        opening?.cancel()
        if model.near { model.near = false; settle() }
        shutting?.cancel()
        let w = DispatchWorkItem { [weak self] in
            guard let self else { return }
            // it came back
            if self.isPointedAt { self.host?.look() } else { self.hide() }
        }
        shutting = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15, execute: w)
    }

    func hide() {
        guard model.open else { return }
        model.open = false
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
        guard let window else { return }
        let r = window.convertFromScreen(Notch.shared.reach).intersection(bounds)
        guard trackingAreas.count != 1 || trackingAreas[0].rect != r else { return }
        trackingAreas.forEach(removeTrackingArea)
        addTrackingArea(NSTrackingArea(rect: r, options: [.mouseEnteredAndExited, .mouseMoved, .activeAlways], owner: self))
        // nobody says so when it grows or shrinks under a pointer that's keeping still
        DispatchQueue.main.async { [weak self] in self?.look() }
    }
    private var on = false, watch: Timer?
    override func mouseEntered(with e: NSEvent) { look() }
    override func mouseExited(with e: NSEvent) { look() }
    override func mouseMoved(with e: NSEvent) { look() }

    /// Goes by where the pointer really is. Being told it came or went isn't reliable: the news is lost
    /// whenever the shape changes at the same moment.
    func look() {
        let now = window != nil && Notch.shared.isPointedAt
        guard now != on else { return }
        on = now
        watch?.invalidate(); watch = nil
        if now {
            let t = Timer(timeInterval: 0.2, repeats: true) { [weak self] t in MainActor.assumeIsolated { if let self { self.look() } else { t.invalidate() } } }
            t.tolerance = 0.05
            RunLoop.main.add(t, forMode: .common)
            watch = t
            Notch.shared.pointed()
        } else { Notch.shared.hideSoon() }
    }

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

/// Blur in the direction something moves: squashed, blurred, then stretched back out.
struct Smear: ViewModifier, @preconcurrency Animatable {
    var x: Double, y: Double
    var animatableData: AnimatablePair<Double, Double> { get { .init(x, y) } set { x = newValue.first; y = newValue.second } }
    func body(content: Content) -> some View {
        let r = max(min(x, y), max(x, y) / 6), kx = r > 0.05 ? max(1, x / r) : 1, ky = r > 0.05 ? max(1, y / r) : 1
        content.scaleEffect(x: 1 / kx, y: 1 / ky).blur(radius: r > 0.05 ? r : 0).scaleEffect(x: kx, y: ky)
    }
}

/// The black shape and what's in it. All of it is placed by the same few numbers, so nothing can run ahead or lag behind.
private struct NotchView: View {
    let model: NotchModel

    var body: some View {
        let w = max(0, model.left + model.right), h = max(0, model.height), go = model.smear, shape = NotchShape(radius: model.radius, flare: model.flare)
        Color.black
            .overlay(alignment: .top) { inside(w).modifier(Smear(x: go.width * 0.22, y: go.height * 0.22)) }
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
            .onTapGesture { if !model.open, !model.asking { Notch.shared.show() } }
            .offset(x: (model.right - model.left) / 2)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .foregroundStyle(Theme.text)
            .environment(\.colorScheme, .dark)
            .ignoresSafeArea()
    }

    /// Both are there while it moves, one giving way to the other as it opens or shuts.
    private func inside(_ w: Double) -> some View {
        let p = model.shown, page = min(1, max(0, (p - 0.12) / 0.4)), small = 1 - min(1, max(0, (p - 0.08) / 0.4))
        let flies = p > 0 && p < 1 && model.page == .home && (model.live == .music || model.live == .lyrics)
        return ZStack(alignment: .top) {
            // kept to the shape it's in. the page beside it is wider, and would drag it along
            if p < 1 { closed(flies).frame(width: w).fixedSize(horizontal: true, vertical: false).opacity(small).blur(radius: (1 - small) * 5).allowsHitTesting(!model.open) }
            if model.open || p > 0 { pages(flies).scaleEffect(p < 1 ? min(1, w / max(model.wide, 1)) : 1, anchor: .top).opacity(page).blur(radius: (1 - page) * 5).allowsHitTesting(model.open) }
            // the small cover and the big one are the same thing moving
            if flies {
                let size = 21 + 101 * p, x = (model.flare + 12) * (1 - p) + 42 * p, y = (model.notch.height - 21) / 2 * (1 - p) + (model.top + 14) * p
                Cover(size: size).shadow(color: .white.opacity(NowPlaying.shared.playing ? 0.12 * p : 0), radius: 16).position(x: x + size / 2, y: y + size / 2).frame(width: w, height: 300, alignment: .topLeading).allowsHitTesting(false)
            }
        }
        .frame(width: w, alignment: .top)
    }

    private func pages(_ flies: Bool) -> some View {
        VStack(spacing: 0) {
            TopRow(model: model).frame(height: model.top)
            ZStack(alignment: .topLeading) {
                Group {
                    switch model.page {
                    case .home: HomePage(model: model, flies: flies).frame(width: model.width(.home) - 52, alignment: .leading)
                    case .shelf: ShelfPage().frame(width: 636)
                    case .glance: GlancePage().frame(width: 636)
                    case .system: Dashboard().frame(width: 636)
                    case .tools: ToolsPage().frame(width: 636)
                    }
                }
                .transition(.turn(forward: model.forward))
            }
            // held by the left edge, so the shape uncovers the rest as it grows
            .frame(width: model.wide - 84, alignment: .topLeading).frame(maxHeight: .infinity, alignment: .top).padding(.top, 14)
        }
        .padding(.horizontal, 42)
        // laid out at its full size from the start, then grown along with the shape
        .frame(width: model.wide, height: model.openHeight)
        .overlay(alignment: .bottom) {
            if Pops.shared.now != nil { PopRow().padding(.horizontal, 40).frame(width: 360, height: 40).background(.black).transition(.opacity) }
        }
    }

    @ViewBuilder private func closed(_ flies: Bool) -> some View {
        if model.live == .level || model.live == .notice {
            PopRow().padding(.horizontal, 18 + model.flare).frame(height: 36).padding(.top, model.notch.height - 3).transition(.soft)
        } else if model.live == .ask {
            if let e = Asks.shared.up { NotchAsk(entry: e).padding(.horizontal, model.flare).padding(.top, model.notch.height).transition(.soft) }
        } else if model.live == .offer {
            if let o = Loads.shared.offer { NotchOffer(offer: o).padding(.horizontal, model.flare).padding(.top, model.notch.height).transition(.soft) }
        } else if model.live != .none {
            LiveRow(model: model, flies: flies).padding(.horizontal, model.flare).transition(.soft)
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
    let model: NotchModel, flies: Bool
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
        case .loads: Icon(.tray, 16).foregroundStyle(Loads.shared.lead.map(Loads.shared.tint) ?? Theme.text)
        case .music: Cover(size: 21).opacity(flies ? 0 : 1)
        case .lyrics: HStack(spacing: 8) { Cover(size: 21).opacity(flies ? 0 : 1); Bars(on: song.playing, count: 4).frame(width: 18, height: 14) }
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
                // whole percents, so it only draws when the number changes
                let percent = Loads.shared.percent, part = percent.map { Double($0) / 100 }
                if let percent { Text("\(percent)%").monospacedDigit().fixedSize() }
                Circle().stroke(Theme.over(0.2), lineWidth: 2.5).overlay(Circle().trim(from: 0, to: part ?? 0.2).stroke(.white, style: .init(lineWidth: 2.5, lineCap: .round)).rotationEffect(.degrees(-90))).frame(width: 14, height: 14)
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

    var body: some View { picture.frame(width: size, height: size) }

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
        let away = AnyTransition.modifier(active: Haze(blur: 6, scale: 0.95, x: 0, fade: 0), identity: Haze(blur: 0, scale: 1, x: 0, fade: 1))
        return .asymmetric(insertion: away.animation(.easeOut(duration: 0.2)), removal: away.animation(.easeOut(duration: 0.1)))
    }
    @MainActor static func turn(forward: Bool) -> AnyTransition {
        if Motion.off { return .identity }
        // smeared sideways, the way it's going
        func side(_ x: Double) -> AnyTransition { .modifier(active: Haze(blur: 0, scale: 0.98, x: x, fade: 0), identity: Haze(blur: 0, scale: 1, x: 0, fade: 1)).combined(with: .modifier(active: Smear(x: 10, y: 0.8), identity: Smear(x: 0, y: 0))) }
        return .asymmetric(insertion: side(forward ? 46 : -46), removal: side(forward ? -46 : 46))
    }
}

/// The bars beside a song. Plain layers that macOS moves by itself, as redrawing them here
/// would mean working out the whole notch again for every step.
struct Bars: View {
    let on: Bool, count: Int
    var body: some View { Moving(on: on, count: count).accessibilityHidden(true) }

    private struct Moving: NSViewRepresentable {
        let on: Bool, count: Int
        func makeNSView(context: Context) -> Pillars { Pillars(count) }
        func updateNSView(_ v: Pillars, context: Context) { v.on = on }
    }

    final class Pillars: NSView {
        var on = false { didSet { if on != oldValue { wind() } } }
        private let bars: [CALayer]
        private var clock: Timer?

        init(_ count: Int) {
            bars = (0..<count).map { _ in CALayer() }
            super.init(frame: .zero)
            wantsLayer = true
            for b in bars { b.backgroundColor = .white; layer?.addSublayer(b) }
        }
        required init?(coder: NSCoder) { nil }
        override func hitTest(_ p: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); wind() }
        override func layout() { super.layout(); step(over: 0) }

        /// Only ticks while there's something to show.
        private func wind() {
            clock?.invalidate()
            clock = nil
            step(over: on ? 0.1 : 0.45)
            guard on, window != nil, !Motion.off else { return }
            let every = Motion.saving ? 0.16 : 0.07
            let c = Timer(timeInterval: every, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.step(over: every * 1.4) } }
            c.tolerance = 0.01
            RunLoop.main.add(c, forMode: .common)
            clock = c
        }

        /// Sets where each bar should be, and leaves the getting there to macOS.
        private func step(over seconds: Double) {
            guard bounds.width > 0 else { return }
            let real = SoundMeter.shared.bands, time = CACurrentMediaTime(), w = bounds.width / (Double(bars.count) * 1.8 - 0.8)
            CATransaction.begin()
            if seconds == 0 || Motion.off { CATransaction.setDisableActions(true) }
            CATransaction.setAnimationDuration(seconds)
            CATransaction.setAnimationTimingFunction(.init(name: on ? .linear : .easeOut))
            for (i, b) in bars.enumerated() {
                // the song itself, or a slow wave until we're allowed to hear it. paused, each is a dot
                let wave = real.map { 0.12 + 0.88 * Double($0[min(4, i * 5 / bars.count)]) } ?? 0.42 + 0.18 * sin(time * 3 - Double(i) * 0.9)
                b.cornerRadius = w / 2
                b.position = CGPoint(x: Double(i) * w * 1.8 + w / 2, y: bounds.height / 2)
                b.bounds = CGRect(x: 0, y: 0, width: w, height: on ? max(w, bounds.height * wave) : w)
            }
            CATransaction.commit()
        }
    }
}

// MARK: pages

private struct HomePage: View {
    let model: NotchModel, flies: Bool
    private var song: NowPlaying { .shared }

    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            Button { Feedback.tap(); Notch.shared.hide() } label: { Cover(size: 122).opacity(flies ? 0 : 1) }.buttonStyle(Press()).accessibilityLabel("make the notch small").shadow(color: .white.opacity(song.playing && !flies ? 0.12 : 0), radius: 16)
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
