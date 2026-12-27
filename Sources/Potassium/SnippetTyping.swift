import AppKit
import Carbon.HIToolbox
import PotassiumCore

/// Type ";date" in any app and the snippet takes its place.
/// It only holds the letters after a semicolon, only in memory, and drops them as soon as they can't be a keyword.
@MainActor final class SnippetTyping {
    static let shared = SnippetTyping()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var watch = SnippetWatch()

    func sync() {
        let want = Store.shared.prefs.snippetTyping && Permissions.shared.accessibility && Home.testing == nil
        if want, tap == nil { start() } else if !want { stop() }
    }

    private func start() {
        let mask: CGEventMask = 1 << CGEventType.keyDown.rawValue | 1 << CGEventType.leftMouseDown.rawValue
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, _ in
            MainActor.assumeIsolated { SnippetTyping.shared.saw(type, event) ? nil : Unmanaged.passUnretained(event) }
        }, userInfo: nil) else { return }
        tap = t
        source = CFMachPortCreateRunLoopSource(nil, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
    }

    private func stop() {
        watch.reset()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
    }

    /// True swallows the key.
    private func saw(_ type: CGEventType, _ e: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { if let tap { CGEvent.tapEnable(tap: tap, enable: true) }; watch.reset(); return false }
        guard type == .keyDown else { watch.reset(); return false }
        if e.getIntegerValueField(.eventSourceUserData) == Reach.ours { return false }
        // never in a password field, and never in our own windows
        if IsSecureEventInputEnabled() || NSApp.keyWindow != nil { watch.reset(); return false }
        guard e.flags.intersection([.maskCommand, .maskControl]).isEmpty else { watch.reset(); return false }
        switch Int(e.getIntegerValueField(.keyboardEventKeycode)) {
        case kVK_Delete: watch.delete(); return false
        case kVK_Return, kVK_Tab, kVK_Escape: watch.reset(); return false
        case kVK_LeftArrow, kVK_RightArrow, kVK_UpArrow, kVK_DownArrow, kVK_Home, kVK_End: watch.reset(); return false
        default: break
        }
        var n = 0, chars = [UniChar](repeating: 0, count: 8)
        e.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &n, unicodeString: &chars)
        let text = String(utf16CodeUnits: chars, count: n)
        guard let c = text.first, text.count == 1 else { watch.lose(); return false }

        let all = Store.shared.prefs.snippets.filter { !$0.text.isEmpty }
        guard let hit = watch.type(c, keywords: all.map(\.keyword)), let s = all.first(where: { $0.keyword == hit.keyword }) else { return false }
        // after this key has been dealt with, take the keyword away and put the text in
        DispatchQueue.main.async {
            Reach.backspace(hit.erase)
            Reach.type(s.filled + hit.tail)
        }
        return true
    }
}
