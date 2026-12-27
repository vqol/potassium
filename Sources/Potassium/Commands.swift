import AppKit
import PotassiumCore

struct Command {
    let id: String
    let title: String
    var sub = ""
    var words: [String] = []
    let glyph: Glyph
    var picture: Item.Picture?
    var verb = "run command"
    /// What to ask for, when the command needs something typed.
    var ask: String?
    /// Works with or without something typed after its name.
    var takes = false
    var confirm = false
    /// Harmless enough to run straight from a link.
    var safe = false
    var on: (Prefs) -> Bool = { _ in true }
    var state: (@MainActor () -> String?)?
    var run: @MainActor (String) -> Outcome
}

@MainActor enum Commands {
    static func find(_ id: String) -> Command? { byID[id] ?? (id.hasPrefix("ext:") ? Market.shared.commands.first { $0.id == id } : nil) }
    private static let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    static var enabled: [Command] { all.filter { $0.on(Store.shared.prefs) } + Market.shared.commands }

    private static func search(_ id: String, _ title: String, _ sub: String, _ words: [String], _ glyph: Glyph, _ base: String) -> Command {
        Command(id: "command:" + id, title: title, sub: sub, words: words, glyph: glyph, ask: "what are you looking for?", safe: true) { text in
            open(base, text)
            return .close
        }
    }

    private static func open(_ base: String, _ text: String) {
        var ok = CharacterSet.urlQueryAllowed
        ok.remove(charactersIn: "&+=?#/")
        guard let q = text.addingPercentEncoding(withAllowedCharacters: ok), let u = URL(string: base + q) else { return }
        NSWorkspace.outside?.open(u)
    }

    private static func said(_ problem: String?) { if let problem { HUD.show(problem, bad: true) } }
    private static func onOff(_ b: Bool) -> String { b ? "on" : "off" }

    static let all: [Command] = [
        Command(id: "command:files", title: "search files", sub: "file search", words: ["find file", "folder", "documents", "browse"], glyph: .search, verb: "open command", safe: true, on: \.files) { q in .go(.files(q)) },
        Command(id: "command:windows", title: "switch windows", sub: "windows", words: ["window", "open windows"], glyph: .window, verb: "open command", safe: true, on: \.windows) { _ in .go(.windows) },
        Command(id: "command:menus", title: "search menu commands", sub: "the app in front", words: ["menu bar", "menus"], glyph: .menu, verb: "open command", safe: true, on: \.windows) { _ in .go(.menus) },
        Command(id: "command:emoji", title: "emoji and symbols", sub: "picker", words: ["emoji", "symbol", "character", "smiley"], glyph: .smile, verb: "open command", safe: true, on: \.emoji) { _ in .go(.emoji) },

        Command(id: "command:shell", title: "terminal", sub: "right here in the launcher", words: ["shell", "zsh", "command line", "console", "bash", "claude code", "cc"], glyph: .term, verb: "open command") { _ in .go(.terminal) },
        Command(id: "command:browser", title: "mini browser", sub: "forgets everything when closed", words: ["web", "internet", "private", "page"], glyph: .globe, ask: "type an address, or search…") { q in
            var ok = CharacterSet.urlQueryAllowed
            ok.remove(charactersIn: "&+=?#/")
            let engine = Store.engines[min(Store.shared.prefs.engine, Store.engines.count - 1)].url
            guard let u = WebAddress.url(from: q) ?? q.addingPercentEncoding(withAllowedCharacters: ok).flatMap({ URL(string: engine + $0) }) else { return .stay }
            return .go(.web(u))
        },
        Command(id: "command:web", title: "search the web", sub: "your browser", words: ["google", "internet", "browser"], glyph: .globe, ask: "search the web for…", safe: true) { q in
            open(Store.engines[min(Store.shared.prefs.engine, Store.engines.count - 1)].url, q)
            return .close
        },
        search("youtube", "search youtube", "youtube.com", ["video"], .play, "https://www.youtube.com/results?search_query="),
        search("reddit", "search reddit", "reddit.com", ["subreddit"], .globe, "https://www.reddit.com/search/?q="),
        search("translate", "translate", "opens google translate", ["language", "translation"], .translate, "https://translate.google.com/?sl=auto&text="),
        search("npm", "search npm", "npmjs.com", ["package", "node"], .term, "https://www.npmjs.com/search?q="),
        search("mdn", "search web docs", "developer.mozilla.org", ["mdn", "javascript", "css", "html"], .doc, "https://developer.mozilla.org/search?q="),
        search("fonts", "search fonts", "fonts.google.com", ["typeface"], .text, "https://fonts.google.com/?query="),
        search("wikipedia", "search wikipedia", "wikipedia.org", ["wiki"], .doc, "https://en.wikipedia.org/w/index.php?search="),
        search("github", "search github", "github.com", ["code", "repo"], .term, "https://github.com/search?q="),
        search("maps", "search maps", "apple maps", ["directions", "place", "map"], .globe, "maps://?q="),
        Command(id: "command:dictionary", title: "dictionary", sub: "what a word means", words: ["define", "meaning", "look up", "definition", "spelling"], glyph: .text, verb: "open command", takes: true, safe: true) { q in .go(.dictionary(q)) },
        Command(id: "command:weather", title: "weather", sub: "now and the hours ahead", words: ["forecast", "rain", "temperature"], glyph: .cloud, verb: "open command", safe: true, on: { $0.extensions.contains("weather") }) { _ in .go(.extra(.weather)) },
        Command(id: "command:claude", title: "claude usage", sub: "how much is left", words: ["limits", "tokens"], glyph: .gauge, verb: "open command", safe: true, on: { $0.extensions.contains("claude") }) { _ in .go(.extra(.claude)) },
        Command(id: "command:batteries", title: "batteries", sub: "your mac and bluetooth things", words: ["battery", "charge", "airpods"], glyph: .bolt, verb: "open command", safe: true, on: { $0.extensions.contains("batteries") }) { _ in .go(.extra(.batteries)) },
        Command(id: "command:event", title: "next event", sub: "from your calendar", words: ["calendar", "meeting"], glyph: .calendar, verb: "open command", safe: true, on: \.notchCalendar) { _ in .go(.extra(.next)) },

        Command(id: "command:lock", title: "lock screen", words: ["lock mac"], glyph: .lock) { _ in
            .after { if !System.lock() { System.sleepDisplay() } }
        },
        Command(id: "command:sleep", title: "sleep", words: ["sleep mac"], glyph: .moon) { _ in .after { System.sleep() } },
        Command(id: "command:sleepdisplay", title: "turn off the display", sub: "display", words: ["sleep display", "screen off"], glyph: .tv) { _ in .after { System.sleepDisplay() } },
        Command(id: "command:screensaver", title: "start screen saver", words: ["screensaver"], glyph: .image, safe: true) { _ in .after { System.screenSaver() } },
        Command(id: "command:restart", title: "restart", sub: "asks first", words: ["reboot"], glyph: .restart, confirm: true) { _ in .after { System.restart(said) } },
        Command(id: "command:shutdown", title: "shut down", sub: "asks first", words: ["power off", "turn off"], glyph: .power, confirm: true) { _ in .after { System.shutDown(said) } },
        Command(id: "command:logout", title: "log out", sub: "asks first", words: ["sign out"], glyph: .exit, confirm: true) { _ in .after { System.logOut(said) } },

        Command(id: "command:play", title: "play or pause", sub: "media", words: ["pause music", "resume", "play pause"], glyph: .play, safe: true) { _ in System.press(.play); return .close },
        Command(id: "command:next", title: "next song", sub: "media", words: ["skip track", "next track"], glyph: .next, safe: true) { _ in System.press(.next); return .close },
        Command(id: "command:previous", title: "previous song", sub: "media", words: ["last track", "previous track", "back"], glyph: .previous, safe: true) { _ in System.press(.previous); return .close },
        Command(id: "command:forward", title: "skip forward 15 seconds", sub: "media", words: ["seek forward", "fast forward"], glyph: .next, safe: true) { _ in System.seek(.by(15), said); return .stay },
        Command(id: "command:rewind", title: "skip back 15 seconds", sub: "media", words: ["seek back", "rewind"], glyph: .previous, safe: true) { _ in System.seek(.by(-15), said); return .stay },
        Command(id: "command:seek", title: "jump to a time in the song", sub: "media", words: ["seek to", "position"], glyph: .timer, ask: "like 1:30, or 90", safe: true) { text in
            let parts = text.split(separator: ":").map { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard !parts.isEmpty, parts.count <= 3, !parts.contains(nil) else { HUD.show("try something like 1:30", bad: true); return .stay }
            System.seek(.to(parts.reduce(0) { $0 * 60 + $1! }), said)
            return .close
        },
        Command(id: "command:volume", title: "set volume", sub: "sound", words: ["loudness", "sound level"], glyph: .sound, ask: "0 to 100", safe: true, state: { System.volume.map { "\($0)%" } }) { text in
            guard let n = Int(text.trimmingCharacters(in: CharacterSet(charactersIn: " %"))), (0...100).contains(n) else { HUD.show("pick a number from 0 to 100", bad: true); return .stay }
            if !System.setVolume(n) { HUD.show("this output has no volume control", bad: true) }
            return .close
        },
        Command(id: "command:volumeup", title: "volume up", sub: "sound", words: ["louder"], glyph: .sound, safe: true, state: { System.volume.map { "\($0)%" } }) { _ in nudge(6) },
        Command(id: "command:volumedown", title: "volume down", sub: "sound", words: ["quieter"], glyph: .sound, safe: true, state: { System.volume.map { "\($0)%" } }) { _ in nudge(-6) },
        Command(id: "command:mute", title: "mute", sub: "sound", words: ["unmute", "silence"], glyph: .mute, safe: true, state: { System.isMuted.map(onOff) }) { _ in
            if let m = System.isMuted, System.setMuted(!m) { HUD.show(m ? "sound on" : "muted") } else { HUD.show("this output can't be muted", bad: true) }
            return .close
        },

        Command(id: "command:dark", title: "dark mode", sub: "appearance", words: ["light mode", "theme", "appearance"], glyph: .moon, safe: true, state: { onOff(System.isDark) }) { _ in
            if !System.setDark(!System.isDark) { HUD.show("macos said no", bad: true) }
            return .close
        },
        Command(id: "command:desktop", title: "hide desktop icons", sub: "desktop", words: ["show desktop icons", "clean desktop"], glyph: .layout, state: { onOff(System.desktopIconsHidden) }) { _ in
            System.setDesktopIconsHidden(!System.desktopIconsHidden)
            return .close
        },
        Command(id: "command:hiddenfiles", title: "show hidden files", sub: "restarts finder", words: ["dotfiles", "invisible files"], glyph: .eye, state: { onOff(System.hiddenFilesShown) }) { _ in
            System.setHiddenFilesShown(!System.hiddenFilesShown)
            return .close
        },
        Command(id: "command:eject", title: "eject all disks", sub: "drives", words: ["unmount", "usb"], glyph: .eject, state: {
            let n = System.ejectable().count
            return n == 0 ? "none connected" : n == 1 ? "1 disk" : "\(n) disks"
        }) { _ in System.eject { HUD.show($0) }; return .close },
        Command(id: "command:emptybin", title: "empty bin", sub: "can't be undone", words: ["trash", "empty trash", "delete"], glyph: .trash, confirm: true) { _ in
            System.emptyBin { problem in HUD.show(problem ?? "bin emptied", bad: problem != nil) }
            return .close
        },

        Command(id: "command:settings", title: "open settings", sub: "potassium", words: ["preferences", "options"], glyph: .gear, verb: "open", safe: true) { _ in .after { SettingsWindow.open() } },
        Command(id: "command:customise", title: "customise potassium", sub: "look and feel", words: ["customize", "theme", "accent"], glyph: .drop, verb: "open", safe: true) { _ in .after { SettingsWindow.open(.customise) } },
        Command(id: "command:shortcuts", title: "shortcuts and aliases", sub: "potassium", words: ["hotkeys", "keyboard"], glyph: .keyboard, verb: "open", safe: true) { _ in .after { SettingsWindow.open(.shortcuts) } },
        Command(id: "command:permissions", title: "permissions", sub: "potassium", words: ["privacy", "access"], glyph: .shield, verb: "open", safe: true) { _ in .after { SettingsWindow.open(.permissions) } },
        Command(id: "command:quit", title: "quit potassium", glyph: .off) { _ in .after { NSApp.terminate(nil) } },

        Command(id: "command:ai", title: "ask ai", sub: "your chats, and new ones", words: ["claude", "chatgpt", "gemini", "ollama", "question"], glyph: .spark, verb: "ask", ask: "what do you want to ask?", state: { "asks " + Asker.shared.provider.name }) { q in .go(.ai(q)) },
        Command(id: "command:snapai", title: "snap and ask ai", sub: "drag over anything on screen", words: ["screenshot", "picture", "image", "vision", "claude", "chatgpt"], glyph: .camera, state: { AIModels.shared.current?.sees == false ? "this model can’t see" : nil }) { _ in .after { Snap.start() } },
        Command(id: "command:chats", title: "ai chats", sub: "yours, and your claude and codex sessions", words: ["history", "sessions", "resume", "conversations", "claude", "chatgpt", "codex", "saved"], glyph: .history, verb: "open command", safe: true) { _ in .go(.chats) },
        Command(id: "command:system", title: "system overview", sub: "cpu, gpu, memory, heat", words: ["stats", "cpu", "gpu", "ram", "temperature", "uptime", "battery", "monitor"], glyph: .gauge, verb: "open command", safe: true) { _ in .go(.system) },
        Command(id: "command:clips", title: "clipboard history", sub: "what you've copied", words: ["paste", "clips", "pasteboard"], glyph: .clip, verb: "open command", safe: true) { _ in .go(.clips) },
        Command(id: "command:snippets", title: "search snippets", sub: "saved text", words: ["text expand", "template"], glyph: .text, verb: "open command", safe: true) { _ in .go(.snippets) },
        Command(id: "command:newsnippet", title: "create snippet", sub: "potassium", words: ["add snippet", "new snippet"], glyph: .plus, verb: "open", safe: true) { _ in .after { SettingsWindow.open(.library) } },
        Command(id: "command:newlink", title: "create quicklink", sub: "potassium", words: ["add link", "bookmark"], glyph: .link, verb: "open", safe: true) { _ in .after { SettingsWindow.open(.library) } },
        Command(id: "command:awake", title: "keep awake", sub: "stop your mac sleeping", words: ["caffeine", "no sleep", "amphetamine"], glyph: .coffee, state: { onOff(Awake.on) }) { _ in
            Awake.on ? Awake.stop() : Awake.start()
            HUD.show(Awake.on ? "staying awake" : "your mac can sleep again")
            return .close
        },
        Command(id: "command:awakefor", title: "keep awake for…", sub: "minutes", words: ["caffeinate for"], glyph: .coffee, ask: "how many minutes?") { t in
            guard let n = Int(t.trimmingCharacters(in: .whitespaces)), (1...1440).contains(n) else { HUD.show("a number of minutes", bad: true); return .stay }
            Awake.start(minutes: n)
            HUD.show("staying awake for \(n) minutes")
            return .close
        },
        Command(id: "command:notes", title: "notes", sub: "potassium notes", words: ["note", "scratchpad", "write", "memo"], glyph: .doc, verb: "open", safe: true, on: \.notes) { _ in .after { Notes.shared.show() } },
        Command(id: "command:newnote", title: "new note", sub: "potassium notes", words: ["create note", "add note", "write"], glyph: .plus, verb: "open", safe: true, on: \.notes) { _ in .after { Notes.shared.show(new: true) } },
        Command(id: "command:downloads", title: "downloads", sub: "paste a link, watch it arrive", words: ["download manager", "file", "progress"], glyph: .tray, verb: "open command", safe: true, on: \.downloads, state: { Loads.shared.active.isEmpty ? nil : "\(Loads.shared.active.count) going" }) { _ in .go(.loads) },
        Command(id: "command:mirror", title: "mirror", sub: "a look at yourself", words: ["camera", "webcam", "selfie", "photo booth"], glyph: .eye, verb: "open", safe: true, on: \.mirror) { _ in .after { Mirror.shared.toggle() } },
        Command(id: "command:mic", title: "mute microphone", sub: "in every app", words: ["mic", "unmute", "microphone"], glyph: .off, verb: "switch", safe: true, on: \.micButton, state: { Mic.shared.muted ? "off now" : nil }) { _ in Mic.shared.toggle(); return .close },
        Command(id: "command:store", title: "store", sub: "extensions and themes", words: ["extensions", "themes", "marketplace", "plugins", "get more"], glyph: .widgets, verb: "open command", safe: true) { _ in .go(.shop) },
        Command(id: "command:walls", title: "wallpapers", sub: "made for potassium", words: ["wallpaper", "background", "desktop picture"], glyph: .image, verb: "open command", safe: true) { _ in .go(.walls) },
        Command(id: "command:time", title: "screen time", sub: "what you’ve been using", words: ["usage", "limits", "break", "hours"], glyph: .timer, verb: "open command", safe: true) { _ in .go(.time) },
        Command(id: "command:uninstall", title: "uninstall an app", sub: "with everything it left behind", words: ["remove app", "delete app", "cleaner", "leftovers"], glyph: .trash, verb: "open command", safe: true, on: \.uninstaller) { _ in .go(.uninstall(nil)) },
        Command(id: "command:timer", title: "start timer", sub: "5, 90s, 1h tea", words: ["countdown", "remind me", "timer"], glyph: .timer, ask: "how long? add a label if you like") { t in Tools.timer(t); return .close },
        Command(id: "command:colour", title: "pick a colour", sub: "copies the hex", words: ["color picker", "colour picker", "eyedropper", "hex"], glyph: .drop) { _ in .after { Tools.pickColour() } },
        Command(id: "command:password", title: "generate password", sub: "20 characters", words: ["random password", "secret"], glyph: .lock) { _ in Clip.secret(Tools.password()); HUD.show("password copied"); return .close },
        Command(id: "command:uuid", title: "generate uuid", words: ["guid", "unique id"], glyph: .tag) { _ in Clip.copy(UUID().uuidString.lowercased()); HUD.show("uuid copied"); return .close },
        Command(id: "command:ip", title: "my ip address", sub: "on this network", words: ["local ip", "network"], glyph: .globe, state: { Tools.localIP }) { _ in Clip.copy(Tools.localIP); HUD.show("copied"); return .close },
        Command(id: "command:quitall", title: "quit all apps", sub: "except finder", words: ["close everything"], glyph: .off, confirm: true) { _ in
            for a in NSWorkspace.shared.runningApplications where a.activationPolicy == .regular && a.bundleIdentifier != "com.apple.finder" && a != .current { a.terminate() }
            return .close
        },
        Command(id: "command:activity", title: "activity monitor", sub: "what's using your mac", words: ["cpu", "memory", "kill process", "task manager"], glyph: .pulse, verb: "open", safe: true) { _ in NSWorkspace.outside?.open(URL(filePath: "/System/Applications/Utilities/Activity Monitor.app")); return .close },
    ] + Tiling.commands + Quick.commands

    private static func nudge(_ by: Int) -> Outcome {
        guard let v = System.volume, System.setVolume(v + by) else { HUD.show("this output has no volume control", bad: true); return .stay }
        return .reload
    }
}
