import AppKit
import Carbon.HIToolbox
import PotassiumCore
import SwiftUI

/// Type ":smi" in any app and pick from a short list.
/// It only holds the letters after a colon, only in memory, and drops them the moment the list closes.
@MainActor final class EmojiTyping {
    static let shared = EmojiTyping()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var word: String?
    private var before = Character(" ")
    private let list = Suggestions()
    private var panel: NSPanel?

    @Observable final class Suggestions { var hits: [Emoji] = []; var at = 0; var tone = 0 }

    func sync() {
        let want = Store.shared.prefs.emojiTyping && Permissions.shared.accessibility && Home.testing == nil
        if want, tap == nil { start() } else if !want { stop() }
    }

    private func start() {
        let mask: CGEventMask = 1 << CGEventType.keyDown.rawValue | 1 << CGEventType.leftMouseDown.rawValue
        guard let t = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, _ in
            MainActor.assumeIsolated { EmojiTyping.shared.saw(type, event) ? nil : Unmanaged.passUnretained(event) }
        }, userInfo: nil) else { return }
        tap = t
        source = CFMachPortCreateRunLoopSource(nil, t, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: t, enable: true)
    }

    private func stop() {
        end()
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        if let tap { CFMachPortInvalidate(tap) }
        tap = nil
        source = nil
        panel = nil
    }

    /// True swallows the key.
    private func saw(_ type: CGEventType, _ e: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { if let tap { CGEvent.tapEnable(tap: tap, enable: true) }; end(); return false }
        guard type == .keyDown else { end(); before = " "; return false }
        if e.getIntegerValueField(.eventSourceUserData) == Reach.ours { return false }
        // never in a password field, and never in our own windows
        if IsSecureEventInputEnabled() || NSApp.keyWindow != nil { end(); return false }
        let code = Int(e.getIntegerValueField(.keyboardEventKeycode))
        let held = e.flags.intersection([.maskCommand, .maskControl])
        guard held.isEmpty else { end(); before = " "; return false }

        if word != nil, !list.hits.isEmpty {
            switch code {
            case kVK_DownArrow: list.at = (list.at + 1) % list.hits.count; return true
            case kVK_UpArrow: list.at = (list.at + list.hits.count - 1) % list.hits.count; return true
            case kVK_Return, kVK_Tab: pick(typed: 0); return true
            case kVK_Escape: end(); return true
            default: break
            }
        }
        var n = 0, chars = [UniChar](repeating: 0, count: 8)
        e.keyboardGetUnicodeString(maxStringLength: 8, actualStringLength: &n, unicodeString: &chars)
        let text = String(utf16CodeUnits: chars, count: n)

        if code == kVK_Delete {
            if let w = word { if w.isEmpty { end() } else { word = String(w.dropLast()); refresh() } }
            before = " "
            return false
        }
        guard let c = text.first, text.count == 1 else { end(); return false }
        if var w = word {
            if c == ":" {
                if w.count > 1, let exact = list.hits.first { _ = exact; pick(typed: 0); return true }
                end()
            } else if c.isLetter || c.isNumber || c == "_" || c == "+" || c == "-" { w.append(c); word = w; w.count > 24 ? end() : refresh() }
            else { end() }
        } else if c == ":", !before.isLetter, !before.isNumber, before != ":", before != "/" {
            word = ""
        }
        before = c
        return false
    }

    private func refresh() {
        guard let w = word, w.count >= 2 else { list.hits = []; panel?.orderOut(nil); return }
        list.tone = Store.shared.prefs.skinTone
        list.hits = Array(EmojiIndex.shared.search(w, custom: Store.shared.prefs.emojiWords, limit: 6))
        list.at = 0
        list.hits.isEmpty ? panel?.orderOut(nil) : show()
    }

    private func pick(typed extra: Int) {
        guard let w = word, list.hits.indices.contains(list.at) else { return end() }
        let e = list.hits[list.at]
        end()
        Launcher.shared.usage.record("emoji:" + e.text, query: "")
        // after this key has been dealt with, take the word away and put the emoji in
        DispatchQueue.main.async {
            Reach.backspace(w.count + 1 + extra)
            Reach.type(e.with(tone: Store.shared.prefs.skinTone))
        }
    }

    private func end() {
        guard word != nil else { return }
        word = nil
        list.hits = []
        panel?.orderOut(nil)
    }

    private func show() {
        let p = panel ?? {
            let p = NSPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            p.isOpaque = false
            p.backgroundColor = .clear
            p.level = .popUpMenu
            p.hidesOnDeactivate = false
            p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .transient]
            p.appearance = NSAppearance(named: .darkAqua)
            p.ignoresMouseEvents = true
            p.contentView = NSHostingView(rootView: SuggestionList(list: list))
            panel = p
            return p
        }()
        let size = NSSize(width: 250, height: CGFloat(list.hits.count) * 32 + 12)
        let caret = Reach.caret() ?? NSRect(origin: NSEvent.mouseLocation, size: .init(width: 1, height: 18))
        let screen = NSScreen.screens.first { $0.frame.contains(caret.origin) }?.visibleFrame ?? NSScreen.main?.visibleFrame ?? .zero
        var at = NSPoint(x: min(caret.minX, screen.maxX - size.width - 8), y: caret.minY - size.height - 6)
        if at.y < screen.minY { at.y = caret.maxY + 6 }
        p.setFrame(NSRect(origin: at, size: size), display: true)
        p.orderFrontRegardless()
    }
}

private struct SuggestionList: View {
    let list: EmojiTyping.Suggestions
    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(list.hits.enumerated()), id: \.element.id) { i, e in
                HStack(spacing: 10) {
                    Text(e.with(tone: list.tone)).font(.system(size: 17)).frame(width: 24)
                    Text(e.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8).frame(height: 32).background(i == list.at ? Theme.over(0.12) : .clear, in: .rect(cornerRadius: 8))
            }
        }
        .padding(6).foregroundStyle(Theme.text).background(Theme.window, in: .rect(cornerRadius: 13)).overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Theme.over(0.1)))
        .environment(\.colorScheme, .dark)
    }
}
