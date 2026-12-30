import CWindows
import Foundation
import PotassiumCore

/// `PotassiumWindows.exe --try folder`: runs the launcher without opening it, checks what it finds
/// and saves pictures of each page. There's no console, so what it has to say goes in try.txt.
enum Try {
    static func run(_ folder: String) -> Int32 {
        let at = URL(fileURLWithPath: folder), l = Launcher.shared
        try? FileManager.default.createDirectory(at: at, withIntermediateDirectories: true)
        var said: [String] = [], failed: Int32 = 0
        func check(_ what: String, _ ok: Bool, _ got: String = "") {
            said.append((ok ? "ok    " : "FAILED ") + what + (ok || got.isEmpty ? "" : ": " + got))
            if !ok { failed = 1 }
        }
        func picture(_ name: String, hud: Bool = false) {
            let ok = Win.with(Files.windows(at.appendingPathComponent(name + ".png").path)) { pw_snapshot($0, hud ? 1 : 0, HUD.width, HUD.height) } != 0
            check("picture of \(name)", ok)
        }
        func look(_ q: String) -> [Item] { l.go(.root, q); return l.rows }

        Apps.shared.readNow()
        check("finds apps", Apps.shared.all.count > 5, "\(Apps.shared.all.count)")
        check("every icon can be read", Glyph.allCases.allSatisfy { LinePath.read($0.rawValue)?.isEmpty == false })
        check("every command is there once", Set(Commands.all.map(\.id)).count == Commands.all.count)

        l.go(.root); picture("home")
        check("sums", look("12*4.5").first?.calc?.output == "54"); picture("sum")
        check("colours", look("#ff8800 to hsl").first?.calc?.colour == 0xFF8800); picture("colour")
        check("sentences", look("20 min nap").first?.title == "start a 20 minute timer", look("20 min nap").first?.title ?? "nothing"); picture("timer")
        check("staying awake", look("keep my pc awake for 2 hours").first?.title == "keep your pc awake for 2 hours")
        check("commands with something after", look("youtube cats").contains { $0.id == "command:youtube" && $0.sub == "cats" })
        check("web addresses", look("example.com").first?.id == "url")
        check("dangerous ones ask first", look("shut down my pc").first?.actions.first?.confirm == true)
        check("finds an app by name", look("notepad").first?.kind == "application", look("notepad").first?.title ?? "nothing"); picture("apps")
        check("emoji", look(":tada").first?.title == "party popper", look(":tada").first?.title ?? "nothing"); picture("emoji")
        l.go(.emoji); picture("emojis")

        // keys, as they'd arrive
        l.go(.root)
        for c in "volume" { l.type(String(c)) }
        check("typing", l.typed.text == "volume" && !l.rows.isEmpty)
        let first = l.current?.id
        check("down moves on", l.key(Key.down, 0) && l.current?.id != first)
        check("ctrl backspace clears a word", l.key(Key.back, 1) && l.typed.letters.isEmpty)
        check("altgr is left to type", !l.key(Key.letter("q"), 5))
        l.go(.root, "restart"); _ = l.key(Key.enter, 0)
        check("return only asks, the first time", l.asking != nil); picture("asking")

        Timers.shared.add(300, "tea"); Awake.start(3600)
        l.go(.root)
        check("what’s going on is at the top", l.rows.first?.title == "tea" && l.rows.dropFirst().first?.id == "awake"); picture("ongoing")
        Timers.shared.clear(); Awake.stop()

        l.go(.settings); check("settings", l.rows.count == 5); picture("settings")
        l.go(.clips); check("clipboard history starts off", l.rows.first?.id == "clips:on")
        Store.shared.change { $0.clipboard = true }
        Clip.copy("skipped"); Clips.shared.changed()
        Win.with("copied by another app\nwith two lines") { pw_copy($0, 0) }; Clips.shared.changed()
        Clip.secret("hunter2"); Clips.shared.changed()
        check("the clipboard is kept, but not secrets or our own", Clips.shared.all == ["copied by another app\nwith two lines"], "\(Clips.shared.all)")
        l.go(.clips); l.toggleSheet(); picture("clips")

        let files = at.appendingPathComponent("files/deep")
        try? FileManager.default.createDirectory(at: files, withIntermediateDirectories: true)
        try? Data("x".utf8).write(to: files.appendingPathComponent("Tax Return 2026.txt"))
        let got = Files.search("tax 2026", in: [at])
        check("files", got.first?.path.hasSuffix("\\files\\deep\\Tax Return 2026.txt") == true, "\(got)")

        let u = UsageStore(path: Home.folder.appendingPathComponent("again.json").path)
        u.record("a", query: "s")
        check("remembers what you use", UsageStore(path: Home.folder.appendingPathComponent("again.json").path).top(1) == ["a"])

        HUD.show("copied"); picture("message", hud: true)
        try? FileManager.default.removeItem(at: Home.folder)
        try? (said.joined(separator: "\n") + "\n").write(to: at.appendingPathComponent("try.txt"), atomically: true, encoding: .utf8)
        return failed
    }
}
