import Foundation
import PotassiumCore

/// One row in the launcher.
struct Item {
    enum Picture { case glyph(Glyph), file(String), text(String) }
    let id: String
    var title: String
    var sub = ""
    var kind = ""
    var picture = Picture.glyph(.spark)
    var calc: CalcAnswer?
    /// Remembered when it's picked, so it's ranked higher next time.
    var learns = false
    /// What tab puts in the search bar.
    var tab: String?
    var actions: [Action] = []
}

struct Action {
    let title: String
    var glyph = Glyph.open
    var key: Combo?
    /// Has to be pressed twice.
    var confirm = false
    var run: () -> Outcome
}

enum Outcome {
    /// Close, and the app from before gets the keyboard back.
    case close
    /// Close, but something else has just been opened, so leave the keyboard with it.
    case leave
    case stay
    case go(Mode)
    /// Close first, then do it.
    case after(() -> Void)
}

enum Mode: Equatable {
    case root, windows, clips, files, emoji, settings
    case cases, codes, shortcuts
    /// A command waiting for something to be typed.
    case argument(String)
}

struct Section { let title: String; var items: [Item] }
