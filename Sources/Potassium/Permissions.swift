import AppKit
import ApplicationServices
import Observation

@MainActor @Observable
final class Permissions {
    static let shared = Permissions()
    private(set) var accessibility = AXIsProcessTrusted()
    private(set) var automation: Bool? = nil        // nil: never asked
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var listeners: [() -> Void] = []

    func onChange(_ f: @escaping () -> Void) { listeners.append(f) }

    /// Features that are switched on and can't work without Accessibility.
    var accessibilityReasons: [String] {
        let p = Store.shared.prefs
        var out: [String] = []
        if p.windows { out.append("switch and snap windows, and search menus") }
        if p.emojiTyping { out.append("suggest emoji as you type") }
        if p.snippetTyping { out.append("fill in snippets as you type") }
        if p.launcherKey == .doubleCommand { out.append("notice a double-tap of ⌘") }
        return out
    }

    func refresh() {
        let was = accessibility
        accessibility = AXIsProcessTrusted()
        var target = AEDesc()
        let id = Data("com.apple.finder".utf8)
        _ = id.withUnsafeBytes { AECreateDesc(typeApplicationBundleID, $0.baseAddress, id.count, &target) }
        let status = AEDeterminePermissionToAutomateTarget(&target, typeWildCard, typeWildCard, false)
        AEDisposeDesc(&target)
        automation = status == noErr ? true : status == OSStatus(errAEEventNotPermitted) ? false : nil
        if was != accessibility { listeners.forEach { $0() } }
    }

    /// macOS shows its own prompt, then we watch for the switch being flipped.
    func askForAccessibility() {
        let key = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([key: true] as CFDictionary)
        watch()
    }

    func watch() {
        guard timer == nil else { return }
        var left = 180
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { t in
            MainActor.assumeIsolated {
                left -= 1
                self.refresh()
                if self.accessibility || left <= 0 { t.invalidate(); self.timer = nil }
            }
        }
    }

    enum Pane: String {
        case accessibility = "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility"
        case automation = "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation"
        case files = "x-apple.systempreferences:com.apple.preference.security?Privacy_FilesAndFolders"
        case keyboard = "x-apple.systempreferences:com.apple.Keyboard-Settings.extension"
    }
    static func open(_ pane: Pane) { if let u = URL(string: pane.rawValue) { NSWorkspace.outside?.open(u) } }
}
