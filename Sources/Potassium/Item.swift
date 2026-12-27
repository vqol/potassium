import AppKit
import PotassiumCore
import SwiftUI

/// One row in the launcher.
struct Item: Identifiable {
    enum Picture { case glyph(Glyph), file(String), text(String), logo(String), image(NSImage), photo(NSImage), colours(UInt32, UInt32) }
    let id: String
    var title: String
    var sub = ""
    var kind = ""
    /// The colour of what's on the right, when it says something.
    var tint: Color?
    var picture = Picture.glyph(.spark)
    var alias: String?
    var keys: [String] = []
    var calc: CalcAnswer?
    var file: FileHit?
    /// A download, drawn in its own way.
    var load: String?
    /// An extension you keep on the first page.
    var extra: Extra?
    /// Something going on right now.
    var job: Job?
    var learns = false
    var tab: (@MainActor () -> Void)?
    var actions: @MainActor () -> [Action] = { [] }
}

struct Action: Identifiable {
    let id: String
    var title: String
    var glyph: Glyph
    var key: ActionKey?
    var danger = false
    var confirm = false
    var ticked = false
    /// Shown, but can't be used just now.
    var off = false
    var run: @MainActor () -> Outcome
}

enum Outcome {
    case close, stay, reload, go(Launcher.Mode)
    /// Close first, then do it, so the app behind has the keyboard back.
    case after(@MainActor () -> Void)
}

struct ActionKey: Equatable {
    enum Press: Equatable { case code(UInt16), char(String) }
    var press: Press
    var mods: NSEvent.ModifierFlags = []

    static let enter = ActionKey(press: .code(36))
    static let space = ActionKey(press: .code(49))
    static func char(_ c: String, _ mods: NSEvent.ModifierFlags) -> ActionKey { ActionKey(press: .char(c), mods: mods) }
    static func enter(_ mods: NSEvent.ModifierFlags) -> ActionKey { ActionKey(press: .code(36), mods: mods) }

    func matches(_ e: NSEvent) -> Bool {
        guard e.modifierFlags.intersection([.command, .option, .control, .shift]) == mods else { return false }
        switch press {
        case .code(let c): return e.keyCode == c || (c == 36 && e.keyCode == 76)
        case .char(let c): return e.charactersIgnoringModifiers?.lowercased() == c
        }
    }

    var caps: [String] {
        var out: [String] = []
        if mods.contains(.control) { out.append("⌃") }
        if mods.contains(.option) { out.append("⌥") }
        if mods.contains(.shift) { out.append("⇧") }
        if mods.contains(.command) { out.append("⌘") }
        switch press {
        case .code(let c): out.append(KeyCombo.name(c))
        case .char(let c): out.append(c.uppercased())
        }
        return out
    }
}

struct Sect: Identifiable {
    let id: String
    var title: String
    var items: [Item]
}

/// The little menus: actions, the corner menu, and the file filter.
struct Sheet {
    enum Side { case actions, menu, filter, top }
    let side: Side
    let title: String
    let actions: [Action]
}

@MainActor enum Clip {
    static func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
        Launcher.shared.seenClip = NSPasteboard.general.changeCount
    }
    /// Marked so clipboard histories, ours included, don't keep it.
    static func secret(_ s: String) {
        copy(s)
        NSPasteboard.general.setString("", forType: .init("org.nspasteboard.ConcealedType"))
        Launcher.shared.seenClip = NSPasteboard.general.changeCount
    }
    /// False when the file has gone.
    static func copy(picture: URL) -> Bool {
        guard let d = try? Data(contentsOf: picture) else { return false }
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setData(d, forType: .png)
        Launcher.shared.seenClip = NSPasteboard.general.changeCount
        return true
    }
    static func copy(file: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.writeObjects([URL(filePath: file) as NSURL])
        Launcher.shared.seenClip = NSPasteboard.general.changeCount
    }
}
