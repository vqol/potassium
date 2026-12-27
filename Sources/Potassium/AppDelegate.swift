import AppKit
import SwiftUI

@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    static var shared: AppDelegate!
    private var status: NSStatusItem?
    private var waiting: [URL] = []
    private var ready = false

    func applicationDidFinishLaunching(_ n: Notification) {
        NSApp.mainMenu = menus()
        AppIndex.shared.refresh(force: true)
        if !Store.shared.prefs.aiOffered { Store.shared.change { p in p.aiOffered = true; if !p.fallbacks.contains("command:ai") { p.fallbacks.append("command:ai") } } }
        if !Store.shared.prefs.snapOffered {
            Store.shared.change { p in
                p.snapOffered = true
                let c = KeyCombo(keyCode: 19, mods: [.shift, .command])
                if p.hotkeys["command:snapai"] == nil, !p.hotkeys.values.contains(c), !Hotkeys.systemUses(c) { p.hotkeys["command:snapai"] = c }
            }
        }
        apply(nil, Store.shared.prefs)
        Store.shared.onChange { [weak self] old, new in self?.apply(old, new) }
        Permissions.shared.onChange { EmojiTyping.shared.sync(); SnippetTyping.shared.sync(); MacFixes.shared.sync(); Levels.shared.sync(); Hotkeys.bind() }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { _ in MainActor.assumeIsolated { EmojiTyping.shared.sync(); SnippetTyping.shared.sync(); Timers.shared.rewind() } }
        // the window gets built once the app is up, so the first press is as quick as the rest
        DispatchQueue.main.async {
            if Store.shared.prefs.launcher { LauncherWindow.shared.prepare() }
            Timers.shared.load()
            self.ready = true
            if !Store.shared.prefs.setupDone, self.waiting.isEmpty { SetupWindow.open() }
            self.waiting.forEach(DeepLink.open)
            self.waiting = []
        }
    }

    /// Only touches what changed.
    private func apply(_ old: Prefs?, _ p: Prefs) {
        if old?.launcher != p.launcher || old?.launcherKey != p.launcherKey || old?.hotkeys != p.hotkeys || old?.files != p.files || old?.windows != p.windows || old?.emoji != p.emoji { Hotkeys.bind() }
        if old?.clipboard != p.clipboard { if old?.clipboard == true { Clips.shared.clear() }; Clips.shared.sync() }
        if old?.downloads != p.downloads || old?.downloadsOffer != p.downloadsOffer { Loads.shared.sync() }
        if old?.screenTime != p.screenTime || old?.timeApple != p.timeApple { ScreenTime.shared.sync() }
        if old?.mirror != p.mirror { Mirror.shared.sync() }
        if old?.micButton != p.micButton { Mic.shared.sync() }
        if old?.notchVolume != p.notchVolume { Levels.shared.sync() }
        if old?.notchSound != p.notchSound { NowPlaying.shared.meter() }
        if old?.lockScreen != p.lockScreen { Lock.shared.sync() }
        if old?.lyrics != p.lyrics { NowPlaying.shared.findLyrics() }
        if old?.notch != p.notch || old?.notchAnywhere != p.notchAnywhere || old?.notchMusic != p.notchMusic || old?.notchTimers != p.notchTimers || old?.notchCharging != p.notchCharging || old?.lyrics != p.lyrics { Notch.shared.sync() }
        if old?.reverseWheel != p.reverseWheel || old?.sideButtons != p.sideButtons || old?.quitOnClose != p.quitOnClose {
            MacFixes.shared.sync()
            if old != nil, p.reverseWheel || p.sideButtons || p.quitOnClose, !Permissions.shared.accessibility, Home.testing == nil { Permissions.shared.askForAccessibility() }
        }
        if old?.emojiTyping != p.emojiTyping { EmojiTyping.shared.sync() }
        if old?.snippetTyping != p.snippetTyping { SnippetTyping.shared.sync() }
        if old?.menuIcon != p.menuIcon { icon(p.menuIcon) }
        if old?.appIcon != p.appIcon, old != nil || p.appIcon != 0 { NSApp.applicationIconImage = p.appIcon == 1 ? Self.lightIcon() : nil }
        if old?.updates != p.updates { Updates.shared.start() }
        if old?.emojiTyping == false, p.emojiTyping, !Permissions.shared.accessibility, Home.testing == nil { Permissions.shared.askForAccessibility() }
        if old?.snippetTyping == false, p.snippetTyping, !Permissions.shared.accessibility, Home.testing == nil { Permissions.shared.askForAccessibility() }
        if old?.rates == true, !p.rates { Rates.shared.forget() }
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        if ready { urls.forEach(DeepLink.open) } else { waiting += urls }
    }

    func applicationWillTerminate(_ n: Notification) { Notes.shared.save(); ScreenTime.shared.quit(); Mic.shared.release(); Mirror.shared.quit() }

    /// Opening the app again from Finder brings up the launcher.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        if !hasVisibleWindows { LauncherWindow.shared.show() }
        return true
    }

    /// In the Dock and ⌘Tab only while there's a proper window open.
    func showsWindow(_ on: Bool) {
        guard Home.offScreen == 0 else { return }
        let any = on || NSApp.windows.contains { $0.isVisible && $0.styleMask.contains(.titled) && !($0 is NSPanel) }
        let want: NSApplication.ActivationPolicy = any ? .regular : .accessory
        if NSApp.activationPolicy() != want { NSApp.setActivationPolicy(want) }
    }

    // MARK: menu bar

    private func icon(_ kind: Int) {
        guard kind < 2 else { if let status { NSStatusBar.system.removeStatusItem(status) }; status = nil; return }
        let item = status ?? NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        let image: NSImage
        if kind == 0 {
            image = (Art.image("eyes-white.svg").copy() as? NSImage) ?? NSImage()
            image.size = .init(width: 19, height: 19)
        } else {
            image = NSImage(size: .init(width: 18, height: 18), flipped: false) { r in NSColor.black.setFill(); NSBezierPath(ovalIn: r.insetBy(dx: 5.5, dy: 5.5)).fill(); return true }
        }
        image.isTemplate = true
        item.button?.image = image
        item.button?.setAccessibilityLabel("potassium")
        let m = NSMenu()
        m.addItem(withTitle: "open launcher", action: #selector(openLauncher), keyEquivalent: "").target = self
        m.addItem(withTitle: "settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
        m.addItem(.separator())
        m.addItem(withTitle: "quit potassium", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        item.menu = m
        status = item
    }

    @objc private func openLauncher() { DispatchQueue.main.async { LauncherWindow.shared.show() } }
    @objc private func openSettings() { SettingsWindow.open() }
    @objc private func openAbout() { SettingsWindow.open(.about) }

    private func menus() -> NSMenu {
        let bar = NSMenu()
        func add(_ title: String, _ items: [NSMenuItem]) { let m = NSMenu(title: title); items.forEach(m.addItem); let i = NSMenuItem(title: title, action: nil, keyEquivalent: ""); i.submenu = m; bar.addItem(i) }
        func item(_ t: String, _ a: Selector, _ k: String, _ target: AnyObject? = nil, _ mods: NSEvent.ModifierFlags = .command) -> NSMenuItem { let i = NSMenuItem(title: t, action: a, keyEquivalent: k); i.target = target; i.keyEquivalentModifierMask = mods; return i }
        add("potassium", [item("about potassium", #selector(openAbout), "", self), .separator(), item("settings…", #selector(openSettings), ",", self), .separator(),
                          item("hide potassium", #selector(NSApplication.hide(_:)), "h"), .separator(), item("quit potassium", #selector(NSApplication.terminate(_:)), "q")])
        add("File", [item("open launcher", #selector(openLauncher), "", self), .separator(), item("close window", #selector(NSWindow.performClose(_:)), "w")])
        add("Edit", [item("undo", Selector(("undo:")), "z"), item("redo", Selector(("redo:")), "z", nil, [.command, .shift]), .separator(), item("cut", #selector(NSText.cut(_:)), "x"),
                     item("copy", #selector(NSText.copy(_:)), "c"), item("paste", #selector(NSText.paste(_:)), "v"), item("select all", #selector(NSText.selectAll(_:)), "a")])
        return bar
    }

    private static func lightIcon() -> NSImage {
        NSImage(size: .init(width: 512, height: 512), flipped: false) { r in
            let tile = r.insetBy(dx: 50, dy: 50)
            NSColor(srgbRed: 0.957, green: 0.957, blue: 0.965, alpha: 1).setFill()
            let shape = NSBezierPath(roundedRect: tile, xRadius: 94, yRadius: 94)
            shape.fill()
            shape.addClip()
            Art.image("face-black.svg").draw(in: tile)
            return true
        }
    }
}
