import AppKit
import Carbon.HIToolbox

/// Puts your shortcuts into effect, and says why when one can't be used.
@MainActor enum Hotkeys {
    private static var double: DoubleTap?
    private(set) static var broken: Set<String> = []

    static func bind() {
        let p = Store.shared.prefs, center = HotkeyCenter.shared
        center.removeAll()
        double?.stop()
        double = nil
        broken = []
        guard p.launcher, Home.testing == nil else { return }
        let open = { LauncherWindow.shared.toggle() }
        switch p.launcherKey {
        case .doubleCommand: double = DoubleTap(open)
        default: if let c = p.launcherKey.combo, center.add(c, open) == nil { broken.insert("launcher") }
        }
        for (id, combo) in p.hotkeys {
            if let c = Commands.find(id), !c.on(p) { continue }
            if center.add(combo, { Launcher.shared.run(id: id) }) == nil { broken.insert(id) }
        }
    }

    static func problem(with combo: KeyCombo, for id: String) -> String? {
        let p = Store.shared.prefs
        if id != "launcher", p.launcherKey.combo == combo { return "that opens the launcher" }
        if let other = p.hotkeys.first(where: { $0.value == combo && $0.key != id }) { return "already used by \(Launcher.shared.item(id: other.key)?.title ?? "something else")" }
        if systemUses(combo) { return "macos already uses that one" }
        return nil
    }

    /// Shortcuts switched on in System Settings, Keyboard.
    static func systemUses(_ combo: KeyCombo) -> Bool {
        var raw: Unmanaged<CFArray>?
        guard CopySymbolicHotKeys(&raw) == noErr, let list = raw?.takeRetainedValue() as? [[String: Any]] else { return false }
        return list.contains { k in
            (k[kHISymbolicHotKeyEnabled] as? Bool) == true && (k[kHISymbolicHotKeyCode] as? Int) == Int(combo.keyCode)
                && ((k[kHISymbolicHotKeyModifiers] as? Int) ?? 0) & 0x1F00 == Int(combo.carbonMods)
        }
    }

    /// Another app has registered it already. Both would open, so it's worth a warning.
    static func takenElsewhere(_ combo: KeyCombo) -> Bool {
        var ref: EventHotKeyRef?
        let id = EventHotKeyID(signature: OSType(0x4B373939), id: 999_999)
        let status = RegisterEventHotKey(UInt32(combo.keyCode), combo.carbonMods, id, GetApplicationEventTarget(), OptionBits(kEventHotKeyExclusive), &ref)
        if let ref { UnregisterEventHotKey(ref) }
        return status == OSStatus(eventHotKeyExistsErr)
    }
}

extension LauncherKey {
    var combo: KeyCombo? {
        switch self {
        case .optionSpace: KeyCombo(keyCode: 49, mods: .option)
        case .commandSpace: KeyCombo(keyCode: 49, mods: .command)
        case .doubleCommand: nil
        case .custom(let c): c
        }
    }
    var caps: [String] { combo?.caps ?? ["⌘", "⌘"] }
    var spoken: String {
        switch self {
        case .doubleCommand: "double-tap ⌘"
        default: caps.joined(separator: " ")
        }
    }
}

/// potassium://open?q=…  potassium://run/<id>?arg=…  potassium://settings/<page>
@MainActor enum DeepLink {
    static func link(to id: String) -> String {
        var ok = CharacterSet.urlPathAllowed
        ok.remove(charactersIn: "/?#%")
        return "potassium://run/" + (id.addingPercentEncoding(withAllowedCharacters: ok) ?? id)
    }

    /// A web page can open these too, so anything that isn't harmless only gets
    /// typed into the launcher, ready for you to press return.
    static func open(_ url: URL) {
        guard url.scheme == "potassium", let parts = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return }
        #if DEBUG
        if url.host() == "test", Home.testing != nil { return Testing.run(parts) }
        #endif
        let value = { (n: String) in parts.queryItems?.first { $0.name == n }?.value.map { String($0.prefix(500)) } }
        switch url.host() {
        case "open": LauncherWindow.shared.show(query: value("q") ?? "")
        case "settings": SettingsWindow.open(SettingsPage(rawValue: url.lastPathComponent) ?? .features)
        case "run":
            let id = String(url.path(percentEncoded: false).dropFirst())
            if let c = Commands.find(id), c.on(Store.shared.prefs) {
                if c.safe, value("arg") == nil { Launcher.shared.run(id: id) }
                else if c.ask != nil { LauncherWindow.shared.show(.argument(id), query: value("arg") ?? "") }
                else { LauncherWindow.shared.show(query: c.title) }
            } else if let app = AppIndex.shared.apps.first(where: { $0.id == id }) {
                LauncherWindow.shared.show(query: app.name)
            } else { HUD.show("that link doesn't match anything here", bad: true) }
        default: break
        }
    }
}
