import AppKit
import Carbon.HIToolbox

struct KeyCombo: Codable, Equatable, Hashable {
    var keyCode: UInt16
    var modBits: UInt

    init(keyCode: UInt16, mods: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        modBits = mods.intersection([.command, .option, .control, .shift]).rawValue
    }

    init?(_ e: NSEvent) {
        let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
        let isF = KeyCombo.special[Int(e.keyCode)]?.hasPrefix("F") == true
        guard isF || !mods.subtracting(.shift).isEmpty else { return nil }
        self.init(keyCode: e.keyCode, mods: mods)
    }

    var mods: NSEvent.ModifierFlags { .init(rawValue: modBits) }

    var caps: [String] {
        var out: [String] = []
        if mods.contains(.control) { out.append("⌃") }
        if mods.contains(.option) { out.append("⌥") }
        if mods.contains(.shift) { out.append("⇧") }
        if mods.contains(.command) { out.append("⌘") }
        return out + [Self.name(keyCode)]
    }

    var carbonMods: UInt32 {
        var m = 0
        if mods.contains(.command) { m |= cmdKey }
        if mods.contains(.option) { m |= optionKey }
        if mods.contains(.control) { m |= controlKey }
        if mods.contains(.shift) { m |= shiftKey }
        return UInt32(m)
    }

    private static let special: [Int: String] = [
        kVK_Space: "space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "esc",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓", kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
        kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6", kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10",
        kVK_F11: "F11", kVK_F12: "F12", kVK_F13: "F13", kVK_F14: "F14", kVK_F15: "F15", kVK_F16: "F16", kVK_F17: "F17", kVK_F18: "F18", kVK_F19: "F19", kVK_F20: "F20",
    ]

    /// What the key says on the keyboard layout in use.
    static func name(_ code: UInt16) -> String {
        if let s = special[Int(code)] { return s }
        guard let source = TISCopyCurrentASCIICapableKeyboardLayoutInputSource()?.takeRetainedValue(),
              let raw = TISGetInputSourceProperty(source, kTISPropertyUnicodeKeyLayoutData) else { return "?" }
        let data = Unmanaged<CFData>.fromOpaque(raw).takeUnretainedValue() as Data
        var dead: UInt32 = 0, chars = [UniChar](repeating: 0, count: 4), length = 0
        let status = data.withUnsafeBytes { bytes in
            UCKeyTranslate(bytes.bindMemory(to: UCKeyboardLayout.self).baseAddress!, code, UInt16(kUCKeyActionDisplay), 0,
                           UInt32(LMGetKbdType()), OptionBits(kUCKeyTranslateNoDeadKeysBit), &dead, 4, &length, &chars)
        }
        guard status == noErr, length > 0 else { return "?" }
        return String(utf16CodeUnits: chars, count: length).uppercased()
    }
}

/// System-wide shortcuts. Needs no permission.
@MainActor final class HotkeyCenter {
    static let shared = HotkeyCenter()
    private var refs: [UInt32: EventHotKeyRef] = [:]
    private var actions: [UInt32: () -> Void] = [:]
    private var next: UInt32 = 1
    private var installed = false

    /// False when macOS refuses the combination outright.
    @discardableResult
    func add(_ combo: KeyCombo, _ action: @escaping () -> Void) -> UInt32? {
        install()
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x4B373939), id: next)
        guard RegisterEventHotKey(UInt32(combo.keyCode), combo.carbonMods, id, GetApplicationEventTarget(), 0, &ref) == noErr, let ref else { return nil }
        refs[next] = ref
        actions[next] = action
        next += 1
        return next - 1
    }

    func removeAll() {
        refs.values.forEach { UnregisterEventHotKey($0) }
        refs = [:]
        actions = [:]
    }

    private func install() {
        guard !installed else { return }
        installed = true
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, event, _ in
            var id = EventHotKeyID()
            GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &id)
            let n = id.id
            MainActor.assumeIsolated { HotkeyCenter.shared.actions[n]?() }
            return noErr
        }, 1, &spec, nil, nil)
    }

    /// Spotlight's own shortcut. On unless you've turned it off.
    static var spotlightOwnsCommandSpace: Bool {
        guard let all = UserDefaults(suiteName: "com.apple.symbolichotkeys")?.dictionary(forKey: "AppleSymbolicHotKeys"),
              let spot = all["64"] as? [String: Any], let on = spot["enabled"] as? NSNumber else { return true }
        return on.boolValue
    }
}

/// Double-tap ⌘. Watches modifier keys only, never what you type.
@MainActor final class DoubleTap {
    private var monitors: [Any] = []
    private var lastTap = 0.0
    private var downAt = 0.0
    private let action: () -> Void

    init(_ action: @escaping () -> Void) {
        self.action = action
        if let m = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged, handler: { [weak self] in self?.see($0) }) { monitors.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: .flagsChanged, handler: { [weak self] in self?.see($0); return $0 }) { monitors.append(m) }
    }

    func stop() {
        monitors.forEach(NSEvent.removeMonitor)
        monitors = []
    }

    private func see(_ e: NSEvent) {
        let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
        if mods == .command {
            downAt = e.timestamp
        } else if mods.isEmpty, downAt > 0 {
            // a tap is a short press with nothing else held or typed in between
            let typed = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: .keyDown)
            let quick = e.timestamp - downAt < 0.25 && typed > e.timestamp - downAt
            if quick, downAt - lastTap < 0.35 { lastTap = 0; action() } else { lastTap = quick ? e.timestamp : 0 }
            downAt = 0
        } else {
            downAt = 0
            lastTap = 0
        }
    }
}
