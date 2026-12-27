import AppKit
import ApplicationServices

/// Reaching into other apps through Accessibility: windows, menus, typing.
enum Reach {
    struct Window: @unchecked Sendable {
        let element: AXUIElement
        let pid: pid_t
        let app: String
        let path: String
        let title: String
        let minimised: Bool
        let index: Int
        var id: String { "window:\(pid):\(index):\(title)" }
    }

    struct MenuItem: @unchecked Sendable {
        let element: AXUIElement
        let pid: pid_t
        let title: String
        let trail: String
        let keys: [String]
        var id: String { "menu:\(pid):\(trail):\(title)" }
    }

    private static func value<T>(_ e: AXUIElement, _ name: String) -> T? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success else { return nil }
        return v as? T
    }

    private static func element(_ e: AXUIElement, _ name: String) -> AXUIElement? {
        var v: CFTypeRef?
        guard AXUIElementCopyAttributeValue(e, name as CFString, &v) == .success, let v, CFGetTypeID(v) == AXUIElementGetTypeID() else { return nil }
        return (v as! AXUIElement)
    }

    // MARK: windows

    /// Slow apps get a short timeout, so one stuck app can't hold everything up.
    nonisolated static func windows(of apps: [(pid: pid_t, name: String, path: String)]) -> [Window] {
        let lock = NSLock()
        nonisolated(unsafe) var out: [Int: [Window]] = [:]
        DispatchQueue.concurrentPerform(iterations: apps.count) { i in
            let app = apps[i]
            let root = AXUIElementCreateApplication(app.pid)
            AXUIElementSetMessagingTimeout(root, 0.25)
            guard let list: [AXUIElement] = value(root, kAXWindowsAttribute) else { return }
            var mine: [Window] = []
            for (n, w) in list.enumerated() {
                let subrole: String? = value(w, kAXSubroleAttribute)
                guard subrole == kAXStandardWindowSubrole || subrole == kAXDialogSubrole else { continue }
                let title: String = value(w, kAXTitleAttribute) ?? ""
                mine.append(Window(element: w, pid: app.pid, app: app.name, path: app.path, title: title.isEmpty ? app.name : title,
                                   minimised: value(w, kAXMinimizedAttribute) ?? false, index: n))
            }
            lock.withLock { out[i] = mine }
        }
        return apps.indices.flatMap { out[$0] ?? [] }
    }

    @MainActor static func focus(_ w: Window) {
        if w.minimised { AXUIElementSetAttributeValue(w.element, kAXMinimizedAttribute as CFString, kCFBooleanFalse) }
        AXUIElementPerformAction(w.element, kAXRaiseAction as CFString)
        AXUIElementSetAttributeValue(w.element, kAXMainAttribute as CFString, kCFBooleanTrue)
        front(w.pid)
    }

    @MainActor static func close(_ w: Window) -> Bool {
        guard let button = element(w.element, kAXCloseButtonAttribute) else { return false }
        return AXUIElementPerformAction(button, kAXPressAction as CFString) == .success
    }

    @MainActor static func minimise(_ w: Window) {
        AXUIElementSetAttributeValue(w.element, kAXMinimizedAttribute as CFString, w.minimised ? kCFBooleanFalse : kCFBooleanTrue)
    }

    @MainActor static func frontWindow(pid: pid_t) -> AXUIElement? {
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.4)
        return element(root, kAXFocusedWindowAttribute) ?? element(root, kAXMainWindowAttribute)
    }

    @MainActor static func isFullScreen(_ w: AXUIElement) -> Bool { value(w, "AXFullScreen") ?? false }

    /// Counted from the top left of the first screen.
    @MainActor static func frame(of w: AXUIElement) -> CGRect? {
        var p: CFTypeRef?, s: CFTypeRef?
        guard AXUIElementCopyAttributeValue(w, kAXPositionAttribute as CFString, &p) == .success, AXUIElementCopyAttributeValue(w, kAXSizeAttribute as CFString, &s) == .success,
              let p, let s, CFGetTypeID(p) == AXValueGetTypeID(), CFGetTypeID(s) == AXValueGetTypeID() else { return nil }
        var at = CGPoint.zero, size = CGSize.zero
        guard AXValueGetValue(p as! AXValue, .cgPoint, &at), AXValueGetValue(s as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: at, size: size)
    }

    /// False when the app wouldn't have it moved.
    @MainActor static func place(_ w: AXUIElement, _ r: CGRect) -> Bool {
        var at = r.origin, size = r.size
        guard let p = AXValueCreate(.cgPoint, &at), let s = AXValueCreate(.cgSize, &size) else { return false }
        // size twice: macos trims a window to the screen it's on, which can change once it has moved
        AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, s)
        let moved = AXUIElementSetAttributeValue(w, kAXPositionAttribute as CFString, p) == .success
        AXUIElementSetAttributeValue(w, kAXSizeAttribute as CFString, s)
        return moved
    }

    @MainActor static func front(_ pid: pid_t) {
        AXUIElementSetAttributeValue(AXUIElementCreateApplication(pid), kAXFrontmostAttribute as CFString, kCFBooleanTrue)
        if let app = NSRunningApplication(processIdentifier: pid) { NSApp.yieldActivation(to: app); app.activate() }
    }

    // MARK: menus

    nonisolated static func menus(pid: pid_t) -> [MenuItem] {
        let root = AXUIElementCreateApplication(pid)
        AXUIElementSetMessagingTimeout(root, 0.4)
        guard let bar = element(root, kAXMenuBarAttribute), let tops: [AXUIElement] = value(bar, kAXChildrenAttribute) else { return [] }
        var out: [MenuItem] = []
        let names = [kAXTitleAttribute, kAXEnabledAttribute, kAXChildrenAttribute, kAXMenuItemCmdCharAttribute, kAXMenuItemCmdModifiersAttribute] as CFArray

        func walk(_ menu: AXUIElement, _ trail: String, _ depth: Int) {
            guard depth < 5, out.count < 1500, let items: [AXUIElement] = value(menu, kAXChildrenAttribute) else { return }
            for item in items {
                var raw: CFArray?
                guard AXUIElementCopyMultipleAttributeValues(item, names, AXCopyMultipleAttributeOptions(), &raw) == .success,
                      let v = raw as? [Any], v.count == 5, let title = v[0] as? String, !title.isEmpty else { continue }
                let kids = v[2] as? [AXUIElement] ?? []
                if let sub = kids.first {
                    walk(sub, trail + " › " + title, depth + 1)
                } else if (v[1] as? Bool) ?? true {
                    var keys: [String] = []
                    if let c = v[3] as? String, !c.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, c.unicodeScalars.allSatisfy({ $0.value > 32 && $0.value < 0xF700 }) {
                        let m = (v[4] as? Int) ?? 0
                        if m & 4 != 0 { keys.append("⌃") }
                        if m & 2 != 0 { keys.append("⌥") }
                        if m & 1 != 0 { keys.append("⇧") }
                        if m & 8 == 0 { keys.append("⌘") }
                        keys.append(c.uppercased())
                    }
                    out.append(MenuItem(element: item, pid: pid, title: title, trail: trail, keys: keys))
                }
            }
        }
        // the first one is the apple menu, which is the same everywhere
        for top in tops.dropFirst() {
            guard let title: String = value(top, kAXTitleAttribute), let kids: [AXUIElement] = value(top, kAXChildrenAttribute), let menu = kids.first else { continue }
            walk(menu, title, 0)
        }
        return out
    }

    @MainActor static func press(_ item: MenuItem) { AXUIElementPerformAction(item.element, kAXPressAction as CFString) }

    /// Presses the app's own "new window", whatever it calls it.
    nonisolated static func newWindow(pid: pid_t) -> Bool {
        let all = menus(pid: pid)
        let hit = all.first { $0.title.lowercased() == "new window" }
            ?? all.first { let t = $0.title.lowercased(); return t.hasPrefix("new ") && t.contains("window") && !t.contains("private") && !t.contains("incognito") }
        guard let hit else { return false }
        return AXUIElementPerformAction(hit.element, kAXPressAction as CFString) == .success
    }

    // MARK: typing

    /// Types text into whatever has the keyboard, without touching the clipboard.
    static func type(_ text: String) {
        let source = CGEventSource(stateID: .privateState)
        let units = Array(text.utf16)
        for down in [true, false] {
            guard let e = CGEvent(keyboardEventSource: source, virtualKey: 0, keyDown: down) else { return }
            e.flags = []
            e.keyboardSetUnicodeString(stringLength: units.count, unicodeString: units)
            e.setIntegerValueField(.eventSourceUserData, value: ours)
            e.post(tap: .cgSessionEventTap)
        }
    }

    static func backspace(_ n: Int) {
        let source = CGEventSource(stateID: .privateState)
        for _ in 0..<n {
            for down in [true, false] {
                guard let e = CGEvent(keyboardEventSource: source, virtualKey: 51, keyDown: down) else { return }
                e.flags = []
                e.setIntegerValueField(.eventSourceUserData, value: ours)
                e.post(tap: .cgSessionEventTap)
            }
        }
    }

    /// Marks key presses we made ourselves, so the emoji watcher ignores them.
    static let ours: Int64 = 0x4B37

    /// Where the text cursor is, in AppKit's bottom-left coordinates.
    static func caret() -> NSRect? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.1)
        guard let focused = element(system, kAXFocusedUIElementAttribute) else { return nil }
        var range: CFTypeRef?, bounds: CFTypeRef?
        guard AXUIElementCopyAttributeValue(focused, kAXSelectedTextRangeAttribute as CFString, &range) == .success, let range,
              AXUIElementCopyParameterizedAttributeValue(focused, kAXBoundsForRangeParameterizedAttribute as CFString, range, &bounds) == .success,
              let bounds, CFGetTypeID(bounds) == AXValueGetTypeID() else { return nil }
        var r = CGRect.zero
        guard AXValueGetValue(bounds as! AXValue, .cgRect, &r), r.height > 0, r.height < 200, let main = NSScreen.screens.first else { return nil }
        return NSRect(x: r.minX, y: main.frame.height - r.maxY, width: r.width, height: r.height)
    }
}
