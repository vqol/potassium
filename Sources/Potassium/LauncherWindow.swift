import AppKit
import Quartz
import SwiftUI

/// Sizes, all from the mockup and scaled together.
struct Metrics: Equatable {
    var s: CGFloat = 1
    var row: CGFloat = 38
    var radius: CGFloat = 26
    var font: CGFloat = 13
    var width: CGFloat { (750 * s).rounded() }
    var height: CGFloat { (474 * s).rounded() }

    init(_ p: Prefs) {
        s = [625.0 / 750, 1, 888.0 / 750][min(p.size, 2)]
        row = (p.rows == 0 ? 38 : 30) * s
        radius = [5, 14, 26][min(p.corners, 2)] * s
        font = [12, 13, 14.5][min(p.textSize, 2)] * s
    }
}

final class LauncherPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown {
            let editor = firstResponder as? NSTextView
            // while an input method is composing, every key belongs to it
            if editor?.hasMarkedText() != true, Launcher.shared.key(event, hasSelection: (editor?.selectedRange().length ?? 0) > 0, typing: editor?.isFieldEditor == true) { return }
        }
        super.sendEvent(event)
    }

    override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { true }
    override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = Peek.shared }
    override func endPreviewPanelControl(_ panel: QLPreviewPanel!) { panel.dataSource = nil }
}

@MainActor final class LauncherWindow: NSObject, NSWindowDelegate {
    static let shared = LauncherWindow()
    private var panel: LauncherPanel?
    private(set) var isOpen = false
    /// Milliseconds from the shortcut to the window being up, for the last few opens.
    private(set) var timings: [Double] = []

    /// Built ahead of time, so opening it only has to show it.
    func prepare() {
        guard panel == nil else { return }
        let p = LauncherPanel(contentRect: .init(x: 0, y: 0, width: 750, height: 474), styleMask: [.borderless, .nonactivatingPanel, .fullSizeContentView], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.level = .floating
        p.isFloatingPanel = true
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.animationBehavior = .none
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
        p.appearance = NSAppearance(named: .darkAqua)
        p.title = "potassium"
        p.delegate = self
        let host = NSHostingView(rootView: LauncherView())
        host.sizingOptions = []
        p.contentView = host
        panel = p
        Launcher.shared.close = { [weak self] in self?.hide() }
        Launcher.shared.peek = { Peek.shared.show($0) }
        p.setFrame(frame(), display: true)
        host.layoutSubtreeIfNeeded()
    }

    /// Comes back to the terminal if that's where you were, so a long job is one press away.
    func toggle() {
        // straight to whoever is waiting for you
        if !isOpen, let e = Asks.shared.all.first { return Asks.shared.open(e) }
        isOpen ? hide() : show(wasTerminal && !Terms.shared.all.isEmpty ? .terminal : wasChat && (Asker.shared.busy || Date().timeIntervalSince(Asker.shared.used) < 600) ? .ai("") : .root)
    }
    private var wasTerminal = false, wasChat = false
    var first: NSResponder? { panel?.firstResponder }

    func show(_ mode: Launcher.Mode = .root, query: String = "") {
        let began = CACurrentMediaTime()
        prepare()
        guard let panel else { return }
        Launcher.shared.open(mode, query: query)
        Launcher.shared.settleMouse()
        panel.setFrame(frame(), display: false)
        if Motion.off || isOpen { panel.alphaValue = 1 } else {
            panel.alphaValue = 0.4
            NSAnimationContext.runAnimationGroup { c in c.duration = 0.09; panel.animator().alphaValue = 1 }
        }
        // a hidden test copy must never take the keyboard
        if Home.offScreen > 0 { panel.orderFrontRegardless() } else { panel.makeKeyAndOrderFront(nil) }
        panel.displayIfNeeded()
        isOpen = true
        Asks.shared.place()
        CATransaction.flush()
        timings = timings.suffix(19) + [(CACurrentMediaTime() - began) * 1000]
        Feedback.tap()
    }

    func hide() {
        guard isOpen else { return }
        isOpen = false
        wasTerminal = Launcher.shared.mode == .terminal
        if case .ai = Launcher.shared.mode { wasChat = true } else { wasChat = false }
        Feedback.tick()
        Peek.shared.close()
        panel?.orderOut(nil)
        Launcher.shared.closed()
        Asks.shared.place()
    }

    /// Slightly above the exact middle, unless you've picked high or low.
    private func frame() -> NSRect {
        let m = Metrics(Store.shared.prefs)
        let screen = (NSScreen.main ?? NSScreen.screens.first)?.frame ?? .init(x: 0, y: 0, width: 1440, height: 900)
        let spare = max(0, screen.height - m.height)
        let top = spare * [0.18, 0.4476, 0.72][min(Store.shared.prefs.place, 2)]
        return NSRect(x: (screen.midX - m.width / 2).rounded(), y: (screen.maxY - top - m.height).rounded() - Home.offScreen, width: m.width, height: m.height)
    }

    func windowDidResignKey(_ notification: Notification) {
        if Peek.shared.isOpen { return }
        hide()
    }

    func takeKey() { if isOpen { panel?.makeKeyAndOrderFront(nil) } }
}

/// Quick Look.
@MainActor final class Peek: NSObject, @preconcurrency QLPreviewPanelDataSource {
    static let shared = Peek()
    private var url: NSURL?
    private(set) var isOpen = false
    private var watcher: NSObjectProtocol?

    func show(_ path: String) {
        guard let panel = QLPreviewPanel.shared() else { return }
        if isOpen { return close() }
        url = NSURL(fileURLWithPath: path)
        isOpen = true
        panel.dataSource = self
        panel.level = .floating + 1
        panel.makeKeyAndOrderFront(nil)
        panel.reloadData()
        watcher = NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: panel, queue: .main) { _ in
            MainActor.assumeIsolated { Peek.shared.ended() }
        }
    }

    func close() {
        guard isOpen else { return }
        QLPreviewPanel.shared()?.orderOut(nil)
        ended()
    }

    private func ended() {
        guard isOpen else { return }
        isOpen = false
        watcher.map(NotificationCenter.default.removeObserver)
        watcher = nil
        DispatchQueue.main.async { LauncherWindow.shared.takeKey() }
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { url == nil ? 0 : 1 }
    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> (any QLPreviewItem)! { url }
}

/// A short line near the bottom of the screen: "copied", "moved to bin".
@MainActor enum HUD {
    private static var panel: NSPanel?
    private static var turn = 0

    static func show(_ text: String, bad: Bool = false) {
        turn += 1
        let mine = turn
        let view = NSHostingView(rootView: HUDView(text: text, bad: bad))
        let size = view.fittingSize
        let p = panel ?? {
            let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.level = .statusBar
            p.ignoresMouseEvents = true
            p.hidesOnDeactivate = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
            p.appearance = NSAppearance(named: .darkAqua)
            panel = p
            return p
        }()
        p.contentView = view
        let screen = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? .zero
        p.setFrame(NSRect(x: (screen.midX - size.width / 2).rounded(), y: screen.minY + 56, width: size.width, height: size.height), display: true)
        p.alphaValue = 1
        p.orderFrontRegardless()
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
        if bad { Feedback.no() }
        DispatchQueue.main.asyncAfter(deadline: .now() + (bad ? 2.6 : 1.4)) {
            guard mine == turn else { return }
            NSAnimationContext.runAnimationGroup({ c in c.duration = Motion.off ? 0 : 0.2; p.animator().alphaValue = 0 }) {
                MainActor.assumeIsolated { if mine == turn { p.orderOut(nil) } }
            }
        }
    }
}

private struct HUDView: View {
    let text: String, bad: Bool
    var body: some View {
        HStack(spacing: 8) {
            Icon(bad ? .info : .tick, 13).foregroundStyle(bad ? Theme.danger : Theme.dim)
            Text(text).font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.text)
        }
        .padding(.horizontal, 14).frame(height: 36)
        .background(Theme.window, in: .capsule)
        .overlay(Capsule().strokeBorder(Theme.over(0.1)))
        .fixedSize()
    }
}
