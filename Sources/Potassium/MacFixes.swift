import AppKit
import ApplicationServices

/// Small repairs to macOS. Each is off until you turn it on, and nothing runs while off.
@MainActor final class MacFixes {
    static let shared = MacFixes()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var timer: Timer?
    private var seen: (pid: pid_t, windows: Int, empty: Int) = (0, 0, 0)
    private var moved = Date.distantPast
    private var spaces: NSObjectProtocol?

    func sync() {
        let p = Store.shared.prefs
        let trusted = Permissions.shared.accessibility
        mouse((p.reverseWheel || p.sideButtons) && trusted)
        quit(p.quitOnClose && trusted)
    }

    // MARK: mouse

    private func mouse(_ on: Bool) {
        if !on {
            if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
            if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
            tap = nil; source = nil
            return
        }
        guard tap == nil else { return }
        let mask = CGEventMask(1 << CGEventType.scrollWheel.rawValue | 1 << CGEventType.otherMouseDown.rawValue | 1 << CGEventType.otherMouseUp.rawValue)
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, _ in
            MainActor.assumeIsolated { MacFixes.shared.handle(type, event) }
        }, userInfo: nil)
        guard let tap else { return }
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
    }

    private func handle(_ type: CGEventType, _ e: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(e), p = Store.shared.prefs
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { if let tap { CGEvent.tapEnable(tap: tap, enable: true) }; return pass }
        if type == .scrollWheel {
            // a wheel clicks in steps; a trackpad is continuous and is left alone
            guard p.reverseWheel, e.getIntegerValueField(.scrollWheelEventIsContinuous) == 0 else { return pass }
            for f: CGEventField in [.scrollWheelEventDeltaAxis1, .scrollWheelEventPointDeltaAxis1] { e.setIntegerValueField(f, value: -e.getIntegerValueField(f)) }
            e.setDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1, value: -e.getDoubleValueField(.scrollWheelEventFixedPtDeltaAxis1))
            return pass
        }
        let button = e.getIntegerValueField(.mouseEventButtonNumber)
        guard p.sideButtons, button == 3 || button == 4 else { return pass }
        if type == .otherMouseDown {
            // back is ⌘[ and forward is ⌘]
            for down in [true, false] {
                let k = CGEvent(keyboardEventSource: nil, virtualKey: button == 3 ? 33 : 30, keyDown: down)
                k?.flags = .maskCommand
                k?.post(tap: .cghidEventTap)
            }
        }
        return nil
    }

    // MARK: quit on close

    private func quit(_ on: Bool) {
        if !on {
            timer?.invalidate(); timer = nil
            spaces.map(NSWorkspace.shared.notificationCenter.removeObserver); spaces = nil
            return
        }
        guard timer == nil else { return }
        spaces = NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.activeSpaceDidChangeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { MacFixes.shared.moved = Date(); MacFixes.shared.seen = (0, 0, 0) } }
        timer = Timer.scheduledTimer(withTimeInterval: 0.8, repeats: true) { _ in MainActor.assumeIsolated { MacFixes.shared.look() } }
    }

    /// Quits the app in front once its last window has stayed closed. It's asked politely, so unsaved work still gets its question.
    private func look() {
        guard Date().timeIntervalSince(moved) > 3, let app = NSWorkspace.shared.frontmostApplication, app.activationPolicy == .regular,
              app != .current, app.bundleIdentifier != "com.apple.finder", !app.isHidden else { seen = (0, 0, 0); return }
        let root = AXUIElementCreateApplication(app.processIdentifier)
        AXUIElementSetMessagingTimeout(root, 0.2)
        var v: CFTypeRef?
        // no answer is not the same as no windows
        guard AXUIElementCopyAttributeValue(root, kAXWindowsAttribute as CFString, &v) == .success, let list = v as? [AXUIElement] else { return }
        if seen.pid != app.processIdentifier { seen = (app.processIdentifier, list.count, 0) }
        else if !list.isEmpty { seen.windows = list.count; seen.empty = 0 }
        else if seen.windows > 0 {
            seen.empty += 1
            if seen.empty >= 2 { app.terminate(); seen = (0, 0, 0) }
        }
    }
}
