import CWindows
import Foundation
import PotassiumCore

struct Command {
    let id: String
    let title: String
    var sub = ""
    var words: [String] = []
    let glyph: Glyph
    var verb = "run command"
    /// What to ask for, when the command needs something typed.
    var ask: String?
    var confirm = false
    var state: (() -> String?)?
    var run: (String) -> Outcome
}

/// The ids are the same as the mac app's, because that's what plain sentences turn into.
enum Commands {
    static func find(_ id: String) -> Command? { byID[id] }
    private static let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    private static func onOff(_ b: Bool) -> String { b ? "on" : "off" }

    private static func search(_ id: String, _ title: String, _ sub: String, _ words: [String], _ glyph: Glyph, _ base: String) -> Command {
        Command(id: "command:" + id, title: title, sub: sub, words: words, glyph: glyph, ask: "what are you looking for?") { Win.search(base, $0); return .leave }
    }
    private static func page(_ id: String, _ title: String, _ sub: String, _ words: [String], _ glyph: Glyph, _ mode: Mode) -> Command {
        Command(id: "command:" + id, title: title, sub: sub, words: words, glyph: glyph, verb: "open command") { _ in .go(mode) }
    }
    /// Opens something that comes with windows.
    private static func part(_ id: String, _ title: String, _ sub: String, _ words: [String], _ glyph: Glyph, _ what: String) -> Command {
        Command(id: "command:" + id, title: title, sub: sub, words: words, glyph: glyph, verb: "open") { _ in
            if !Win.open(what) { HUD.show("windows wouldn’t open that", bad: true) }
            return .leave
        }
    }
    /// Swaps what's on the clipboard for something made from it.
    private static func text(_ id: String, _ title: String, _ words: [String], _ done: String, _ bad: String = "that didn’t work", _ f: @escaping (String) -> String?) -> Command {
        Command(id: "command:" + id, title: title, sub: "what you’ve copied", words: words, glyph: .text) { _ in
            guard let t = Clip.text else { HUD.show("copy some text first", bad: true); return .stay }
            guard let out = f(t) else { HUD.show(bad, bad: true); return .stay }
            Clip.copy(out)
            HUD.show(done)
            return .close
        }
    }
    private static func power(_ arguments: String) -> Outcome {
        .after { if !Win.open("shutdown.exe", arguments, hidden: true) { HUD.show("windows wouldn’t do that", bad: true) } }
    }

    static let all: [Command] = [
        page("files", "search files", "your own folders", ["find file", "folder", "documents"], .search, .files),
        page("windows", "switch windows", "windows", ["window", "open windows", "alt tab"], .window, .windows),
        page("clips", "clipboard history", "what you’ve copied", ["paste", "clips", "clipboard"], .clip, .clips),
        page("emoji", "emoji and symbols", "picker", ["emoji", "symbol", "character", "smiley"], .smile, .emoji),
        page("settings", "potassium settings", "shortcut, startup, clipboard", ["preferences", "options"], .gear, .settings),

        search("web", "search the web", "your browser", ["google", "internet", "browser"], .globe, "https://www.google.com/search?q="),
        search("youtube", "search youtube", "youtube.com", ["video"], .play, "https://www.youtube.com/results?search_query="),
        search("reddit", "search reddit", "reddit.com", ["subreddit"], .globe, "https://www.reddit.com/search/?q="),
        search("translate", "translate", "opens google translate", ["language", "translation"], .translate, "https://translate.google.com/?sl=auto&text="),
        search("wikipedia", "search wikipedia", "wikipedia.org", ["wiki"], .doc, "https://en.wikipedia.org/w/index.php?search="),
        search("github", "search github", "github.com", ["code", "repo"], .term, "https://github.com/search?q="),
        search("npm", "search npm", "npmjs.com", ["package", "node"], .term, "https://www.npmjs.com/search?q="),
        search("mdn", "search web docs", "developer.mozilla.org", ["mdn", "javascript", "css", "html"], .doc, "https://developer.mozilla.org/search?q="),
        search("maps", "search maps", "google maps", ["directions", "place", "map"], .globe, "https://www.google.com/maps/search/?api=1&query="),

        Command(id: "command:timer", title: "start timer", sub: "5, 90s, 1h tea", words: ["countdown", "remind me", "timer"], glyph: .timer, ask: "how long? add a label if you like") { t in
            // the same words a sentence understands: "5 tea", "90s", "1h30m bread"
            guard case .timer(let s, let label)? = Phrase.read("timer " + t) else { HUD.show("try: 5, 90s or 1h, then a label", bad: true); return .stay }
            Timers.shared.add(s, label)
            HUD.show("timer set")
            return .close
        },
        Command(id: "command:awake", title: "keep awake", sub: "stop your pc sleeping", words: ["caffeine", "no sleep"], glyph: .coffee, state: { onOff(Awake.on) }) { _ in
            Awake.on ? Awake.stop() : Awake.start()
            HUD.show(Awake.on ? "staying awake" : "your pc can sleep again")
            return .close
        },
        Command(id: "command:lock", title: "lock screen", words: ["lock pc"], glyph: .lock) { _ in .after { if pw_lock() == 0 { HUD.show("windows wouldn’t lock", bad: true) } } },
        Command(id: "command:sleep", title: "sleep", words: ["sleep pc", "suspend"], glyph: .moon) { _ in .after { pw_sleep() } },
        Command(id: "command:sleepdisplay", title: "turn off the display", sub: "display", words: ["sleep display", "screen off"], glyph: .tv) { _ in .after { pw_display_off() } },
        Command(id: "command:screensaver", title: "start screen saver", words: ["screensaver"], glyph: .image) { _ in .after { pw_screensaver() } },
        Command(id: "command:restart", title: "restart", sub: "asks first", words: ["reboot"], glyph: .restart, confirm: true) { _ in power("/r /t 0") },
        Command(id: "command:shutdown", title: "shut down", sub: "asks first", words: ["power off", "turn off"], glyph: .power, confirm: true) { _ in power("/s /t 0") },
        Command(id: "command:logout", title: "sign out", sub: "asks first", words: ["log out", "log off"], glyph: .exit, confirm: true) { _ in power("/l") },

        Command(id: "command:play", title: "play or pause", sub: "media", words: ["pause music", "resume", "play pause"], glyph: .play) { _ in pw_press(Key.play); return .close },
        Command(id: "command:next", title: "next song", sub: "media", words: ["skip track", "next track"], glyph: .next) { _ in pw_press(Key.nextSong); return .close },
        Command(id: "command:previous", title: "previous song", sub: "media", words: ["last track", "previous track", "back"], glyph: .previous) { _ in pw_press(Key.previousSong); return .close },
        Command(id: "command:volume", title: "set volume", sub: "sound", words: ["loudness", "sound level"], glyph: .sound, ask: "0 to 100", state: { Win.volume.map { "\($0)%" } }) { t in
            guard let n = Int(t.trimmingCharacters(in: CharacterSet(charactersIn: " %"))), (0...100).contains(n) else { HUD.show("pick a number from 0 to 100", bad: true); return .stay }
            HUD.show(pw_set_volume(Int32(n)) != 0 ? "volume \(n)%" : "there’s nothing to play sound on", bad: Win.volume == nil)
            return .close
        },
        Command(id: "command:volumeup", title: "volume up", sub: "sound", words: ["louder"], glyph: .sound, state: { Win.volume.map { "\($0)%" } }) { _ in nudge(6) },
        Command(id: "command:volumedown", title: "volume down", sub: "sound", words: ["quieter"], glyph: .sound, state: { Win.volume.map { "\($0)%" } }) { _ in nudge(-6) },
        Command(id: "command:mute", title: "mute", sub: "sound", words: ["unmute", "silence"], glyph: .mute, state: { Win.isMuted.map(onOff) }) { _ in mute(!(Win.isMuted ?? false)) },
        Command(id: "command:dark", title: "dark mode", sub: "appearance", words: ["light mode", "theme", "appearance"], glyph: .moon, state: { onOff(pw_dark() != 0) }) { _ in pw_set_dark(pw_dark() != 0 ? 0 : 1); return .close },
        Command(id: "command:emptybin", title: "empty bin", sub: "can’t be undone", words: ["trash", "recycle bin", "delete"], glyph: .trash, confirm: true) { _ in
            let r = pw_empty_bin()
            HUD.show(r == 1 ? "bin emptied" : r == 2 ? "it’s already empty" : "windows wouldn’t empty it", bad: r == 0)
            return .close
        },
        Command(id: "command:shot", title: "take a screenshot", sub: "drag over an area", words: ["screen capture", "snip"], glyph: .camera) { _ in .after { Win.open("ms-screenclip:") } },

        page("case", "change case", "what you’ve copied", ["camel", "snake", "kebab", "uppercase", "lowercase", "title case"], .text, .cases),
        text("json", "format json", ["pretty print", "beautify"], "tidied and copied", "that isn’t json") { TextTools.json($0) },
        text("minjson", "shrink json", ["minify", "compact"], "shrunk and copied", "that isn’t json") { TextTools.json($0, small: true) },
        text("plain", "remove formatting", ["plain text", "paste as plain", "strip style"], "now it’s plain text") { $0 },
        text("b64", "encode base64", ["base64"], "encoded and copied") { Data($0.utf8).base64EncodedString() },
        text("unb64", "decode base64", ["base64"], "decoded and copied", "that isn’t base64 text") { TextTools.unbase64($0) },
        text("urlencode", "encode for a link", ["url encode", "percent"], "encoded and copied") { $0.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-._~"))) },
        text("urldecode", "decode a link", ["url decode", "percent"], "decoded and copied") { $0.removingPercentEncoding },
        Command(id: "command:count", title: "count words", sub: "what you’ve copied", words: ["word count", "characters", "letters"], glyph: .text) { _ in
            guard let t = Clip.text else { HUD.show("copy some text first", bad: true); return .stay }
            let c = TextTools.count(t)
            HUD.show("\(c.words) words, \(c.letters) characters, \(c.lines) lines")
            return .close
        },
        page("codes", "http status codes", "look one up", ["404", "500", "error code"], .globe, .codes),
        Command(id: "command:lorem", title: "lorem ipsum", sub: "copies a paragraph", words: ["placeholder", "dummy text"], glyph: .doc) { _ in copied(TextTools.lorem) },
        Command(id: "command:unix", title: "unix time", sub: "copies the time now", words: ["timestamp", "epoch"], glyph: .timer) { _ in copied("\(Int(Date().timeIntervalSince1970))") },
        Command(id: "command:uuid", title: "generate uuid", words: ["guid", "unique id"], glyph: .tag) { _ in copied(UUID().uuidString.lowercased(), "uuid copied") },
        Command(id: "command:password", title: "generate password", sub: "20 characters", words: ["random password", "secret"], glyph: .lock) { _ in
            let set = Array("abcdefghijkmnpqrstuvwxyzABCDEFGHJKLMNPQRSTUVWXYZ23456789!@#$%&*-_?")
            var r = SystemRandomNumberGenerator()
            Clip.secret(String((0..<20).map { _ in set.randomElement(using: &r)! }))
            HUD.show("password copied")
            return .close
        },
        Command(id: "command:ip", title: "my ip address", sub: "on this network", words: ["local ip", "network"], glyph: .globe, state: { Win.localIP ?? "offline" }) { _ in
            guard let ip = Win.localIP else { HUD.show("you’re not on a network", bad: true); return .stay }
            return copied(ip)
        },

        part("taskmgr", "task manager", "what’s using your pc", ["cpu", "memory", "kill process", "activity monitor"], .pulse, "taskmgr.exe"),
        part("winsettings", "windows settings", "system", ["control panel", "preferences"], .gear, "ms-settings:"),
        part("bluetooth", "bluetooth settings", "windows settings", ["pair", "headphones"], .gear, "ms-settings:bluetooth"),
        part("wifi", "wifi settings", "windows settings", ["network", "internet"], .gear, "ms-settings:network-wifi"),
        part("display", "display settings", "windows settings", ["monitor", "resolution", "brightness"], .tv, "ms-settings:display"),
        part("soundsettings", "sound settings", "windows settings", ["audio device", "speakers", "output"], .sound, "ms-settings:sound"),
        part("updates", "windows update", "windows settings", ["update"], .restart, "ms-settings:windowsupdate"),
        part("release", "check for a new potassium", "opens the releases page", ["update potassium", "version"], .tray, "https://github.com/vqol/potassium/releases"),
        Command(id: "command:quit", title: "quit potassium", glyph: .off) { _ in .after { pw_quit() } },
    ]

    static func copied(_ s: String, _ say: String = "copied") -> Outcome { Clip.copy(s); HUD.show(say); return .close }

    static func mute(_ on: Bool) -> Outcome {
        if pw_set_muted(on ? 1 : 0) != 0 { HUD.show(on ? "muted" : "sound on") } else { HUD.show("there’s nothing to play sound on", bad: true) }
        return .close
    }
    static func nudge(_ by: Int) -> Outcome {
        guard let v = Win.volume, pw_set_volume(Int32(min(100, max(0, v + by)))) != 0 else { HUD.show("there’s nothing to play sound on", bad: true); return .stay }
        return .stay
    }

    static let codes: [(Int, String)] = [
        (100, "Continue"), (101, "Switching Protocols"), (103, "Early Hints"), (200, "OK"), (201, "Created"), (202, "Accepted"), (204, "No Content"), (206, "Partial Content"),
        (301, "Moved Permanently"), (302, "Found"), (303, "See Other"), (304, "Not Modified"), (307, "Temporary Redirect"), (308, "Permanent Redirect"),
        (400, "Bad Request"), (401, "Unauthorized"), (402, "Payment Required"), (403, "Forbidden"), (404, "Not Found"), (405, "Method Not Allowed"), (406, "Not Acceptable"), (408, "Request Timeout"),
        (409, "Conflict"), (410, "Gone"), (411, "Length Required"), (412, "Precondition Failed"), (413, "Content Too Large"), (414, "URI Too Long"), (415, "Unsupported Media Type"),
        (416, "Range Not Satisfiable"), (417, "Expectation Failed"), (418, "I'm a teapot"), (422, "Unprocessable Content"), (425, "Too Early"), (426, "Upgrade Required"), (429, "Too Many Requests"),
        (451, "Unavailable For Legal Reasons"), (500, "Internal Server Error"), (501, "Not Implemented"), (502, "Bad Gateway"), (503, "Service Unavailable"), (504, "Gateway Timeout"),
        (505, "HTTP Version Not Supported"), (507, "Insufficient Storage"), (508, "Loop Detected"), (511, "Network Authentication Required"),
    ]
}
