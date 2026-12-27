import AppKit
import Observation
import PotassiumCore

enum LauncherKey: Codable, Equatable {
    case optionSpace, commandSpace, doubleCommand, custom(KeyCombo)
}

/// Everything you can change. One value, saved as a whole.
struct Prefs: Codable, Equatable {
    // customise, general
    var accent = 0
    var menuIcon = 0            // her, dot, hidden
    var appIcon = 0             // dark, light
    var motion = 0              // springy, quick, off
    var sounds = false
    var haptics = true
    var updates = true

    // customise, launcher
    var size = 1                // small, normal, large
    var place = 1               // high, centre, low
    var rows = 0                // roomy, compact
    var corners = 2             // sharp, soft, round
    var clear = 0.55            // how see-through: 0 solid, 1 the most
    var grain = 0.35            // 0 none, 1 the most
    var textSize = 1
    var favouritesOn = false
    var suggestionsOn = false
    var bottomBar = true
    var her = true

    // features. off means not loaded.
    var launcher = true
    var files = true
    var windows = true
    var calculator = true
    var rates = true
    var emoji = true
    var emojiTyping = false
    var snippetTyping = false

    var launcherKey = LauncherKey.optionSpace
    var favourites: [String] = ["command:files", "command:windows", "command:emoji"]
    var aliases: [String: String] = ["command:emoji": "em", "command:lock": "lk"]
    var hotkeys: [String: KeyCombo] = ["command:files": KeyCombo(keyCode: 3, mods: [.option, .command])]
    var hidden: Set<String> = []
    var fallbacks: [String] = ["command:web", "command:files", "command:ai"]
    var engine = 0
    var skinTone = 0
    var emojiWords: [String: [String]] = [:]
    var ignored = FileRules.defaultIgnored
    var setupDone = false

    var notch = true
    var notchOpen = 0           // pointing at it, or clicking
    var notchMusic = true
    var notchSound = true       // bars that follow the real sound
    var notchTimers = true
    var notchCharging = true
    var notchCalendar = true
    var notchVolume = true
    var lockScreen = true
    var lockWidgets = true
    var lockMusic = true
    var lockLyrics = true
    var lockAwake = 2           // how long the locked screen stays on: macos decides, 5 min, 30 min, always
    var widgets = ["weather", "batteries", "next"]      // on the lock screen
    var lockPrivate = true      // no event names while locked
    var extHome: [String] = []      // extensions on the launcher's first page, a line each. see HomeLayout
    var extNotchOff: [String] = []  // and ones kept out of the notch
    var extensions: [String] = []
    var city = ""
    var notchAnywhere = true    // on screens with no notch
    var lyrics = false
    var theme = 0
    var look = ""               // a theme from the store, over the one above
    var ai = 0
    var aiOffered = false       // added once to "use … with"
    var aiModel = ""
    var aiServer = ""
    var aiEffort = ""
    var aiTools = true          // claude code and codex may use theirs
    var aiFolder = ""
    var aiSave = true
    var aiSnapSend = false
    var snapOffered = false     // its shortcut is added once
    var reverseWheel = false
    var sideButtons = false
    var quitOnClose = false
    var lively = true           // apps and commands on the home page
    var clipboard = false
    var links: [Quicklink] = [
        Quicklink(id: "youtube-subs", name: "youtube subscriptions", link: "https://www.youtube.com/feed/subscriptions"),
        Quicklink(id: "gmail", name: "gmail", link: "https://mail.google.com"),
        Quicklink(id: "downloads", name: "downloads folder", link: "~/Downloads"),
        Quicklink(id: "gh-repo", name: "github search", link: "https://github.com/search?q={query}"),
    ]
    var snippets: [Snippet] = [Snippet(id: "today", name: "today's date", keyword: "date", text: "{date}")]
    // everyday things. off means not loaded.
    var notes = true
    var notesPin = true
    var downloads = true
    var downloadsOffer = true   // notices a copied link to a file
    var downloadsNotch = true
    var downloadsFolder = ""    // empty is your downloads folder
    var mirror = true
    var mirrorCamera = ""       // empty lets macos pick
    var mirrorFlip = true
    var mirrorVideo = false
    var mirrorSound = false
    var mirrorSize = 1
    var mirrorFolder = ""
    var micButton = true
    var uninstaller = true
    var screenTime = false
    var timeApple = false       // reads apple's own record as well
    var timeBreak = 0           // off, 30, 60, 90 minutes
    var timeDay = 0             // off, 2, 4, 6, 8 hours
    var timeLimits: [String: Int] = [:]     // app to minutes a day
    var homeAll = false         // every app and command on the home page
    var effect = 0              // none, then the moving backgrounds
    var effectAmount = 0.5
}

@MainActor @Observable
final class Store {
    static let shared = Store()
    @ObservationIgnored private let key = "prefs"
    @ObservationIgnored private var listeners: [(Prefs, Prefs) -> Void] = []
    private(set) var prefs: Prefs

    private init() {
        // lay what was saved over the defaults, so new settings get a value
        var merged = (try? JSONSerialization.jsonObject(with: JSONEncoder().encode(Prefs()))) as? [String: Any] ?? [:]
        if let data = Home.defaults.data(forKey: "prefs"),
           let saved = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
            merged.merge(saved) { _, new in new }
        }
        let data = try? JSONSerialization.data(withJSONObject: merged)
        prefs = data.flatMap { try? JSONDecoder().decode(Prefs.self, from: $0) } ?? Prefs()
    }

    func change(_ edit: (inout Prefs) -> Void) {
        let old = prefs
        var new = prefs
        edit(&new)
        guard new != old else { return }
        prefs = new
        if let data = try? JSONEncoder().encode(new) { Home.defaults.set(data, forKey: key) }
        listeners.forEach { $0(old, new) }
    }

    func onChange(_ f: @escaping (Prefs, Prefs) -> Void) { listeners.append(f) }

    static let engines: [(name: String, url: String)] = [
        ("google", "https://www.google.com/search?q="), ("duckduckgo", "https://duckduckgo.com/?q="),
        ("bing", "https://www.bing.com/search?q="), ("ecosia", "https://www.ecosia.org/search?q="),
    ]
}

/// The app's own folder in Application Support.
enum Home {
    /// Set while testing, to keep well away from real settings and shortcuts.
    static let testing: String? = {
        #if DEBUG
        return ProcessInfo.processInfo.environment["POTASSIUM_TEST"]
        #else
        return nil
        #endif
    }()
    /// Lets a test copy draw its windows well below the screen, out of the way of whoever's using the Mac.
    static let offScreen: Double = {
        #if DEBUG
        return ProcessInfo.processInfo.environment["POTASSIUM_HIDDEN"] == nil ? 0 : 6000
        #else
        return 0
        #endif
    }()
    /// A test copy whose notch really moves, as it's on the screen, but completely see-through.
    static let ghost: Bool = {
        #if DEBUG
        return ProcessInfo.processInfo.environment["POTASSIUM_GHOST"] != nil
        #else
        return false
        #endif
    }()
    static let defaults = testing == nil ? UserDefaults.standard : UserDefaults(suiteName: "com.vqol.potassium.testing")!

    static let folder: URL = {
        let u = testing.map { URL(filePath: $0, directoryHint: .isDirectory) } ?? URL.applicationSupportDirectory.appending(path: "Potassium", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return u
    }()
}

import AppKit
extension NSWorkspace {
    /// For opening things in other apps. A hidden test copy gets nothing, so it can't put a window on anyone's screen.
    static var outside: NSWorkspace? { Home.offScreen > 0 ? nil : .shared }
}
