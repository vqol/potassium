import CWindows
import Foundation
import PotassiumCore

/// Potassium by the clock.
enum Tray {
    static func fill() {
        pw_menu_clear()
        Win.with("open potassium") { pw_menu_add(1, $0, 0) }
        Win.with("settings") { pw_menu_add(2, $0, 0) }
        Win.with("start with windows") { pw_menu_add(3, $0, pw_at_login()) }
        Win.with("") { pw_menu_add(0, $0, 0) }
        Win.with("quit") { pw_menu_add(4, $0, 0) }
    }
    static func toggleLogin() { if pw_set_at_login(pw_at_login() != 0 ? 0 : 1) == 0 { HUD.show("windows wouldn’t change that", bad: true) } }
    static func picked(_ id: Int32) {
        switch id {
        case 1: if pw_visible() == 0 { Launcher.shared.summon() }
        case 2: if pw_visible() == 0 { Launcher.shared.summon() }; Launcher.shared.go(.settings)
        case 3: toggleLogin(); fill()
        case 4: pw_quit()
        default: break
        }
    }
}

let arguments = CommandLine.arguments
Home.testing = arguments.contains("--try")

let calls = PWCalls(
    paint: { $0 == 1 ? Draw.hud() : Draw.panel() },
    key: { Launcher.shared.key($0, $1) ? 1 : 0 },
    typed: { if let u = UnicodeScalar($0) { Launcher.shared.type(String(u)) } },
    mouse: { Draw.mouse($0, $1, $2) },
    summon: { Draw.opened(); Launcher.shared.summon() },
    lost: { Launcher.shared.close(giveBack: false) },
    clip: { Clips.shared.changed() },
    tick: { Beat.went() },
    menu: { Tray.picked($0) }
)

switch pw_start(calls, Draw.width, Draw.height, Draw.margin) {
case 0: exit(0)                          // the other copy has been told to open
case 1: break
default: exit(3)
}

if Home.testing { exit(Try.run(arguments.last ?? ".")) }

Win.with("potassium") { pw_tray($0) }
Tray.fill()
Apps.shared.refresh()
let combo = Store.shared.takeShortcut()
if !Store.shared.settings.welcomed {
    Store.shared.change { $0.welcomed = true }
    Win.notify("potassium is ready", combo.map { "press \($0.caps.joined(separator: " ")) to open it" } ?? "click its icon by the clock to open it")
} else if combo == nil {
    Win.notify("no shortcut", "other apps have them all. click potassium by the clock to open it")
} else if let combo, combo != Settings.shortcuts[Store.shared.settings.shortcut] {
    Win.notify("something else has your shortcut", "press \(combo.caps.joined(separator: " ")) for now")
}
if !arguments.contains("--quiet") { Win.main { if pw_visible() == 0 { Launcher.shared.summon() } } }
exit(pw_run())
