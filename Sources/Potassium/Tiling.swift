import AppKit
import PotassiumCore

/// Puts the window you're using somewhere on the screen.
@MainActor enum Tiling {
    static let commands: [Command] = Spot.allCases.map { s in
        Command(id: "command:tile-" + name(s), title: s.rawValue, sub: "moves the window in front", words: words(s), glyph: s == .fill || s == .centre ? .window : .layout, on: \.windows) { _ in .after { move { w, here, _ in s.frame(in: here, window: w) } } }
    } + [
        Command(id: "command:tile-next", title: "next screen", sub: "moves the window in front", words: ["next display", "move to other monitor", "other screen"], glyph: .tv, on: \.windows) { _ in
            .after {
                guard NSScreen.screens.count > 1 else { return HUD.show("there’s only one screen", bad: true) }
                move { w, here, next in Spot.carry(w, from: here, to: next) }
            }
        },
    ]

    private static func name(_ s: Spot) -> String { String(describing: s).lowercased() }

    private static func words(_ s: Spot) -> [String] {
        switch s {
        case .left, .right, .top, .bottom: ["snap \(name(s))", "tile \(name(s))", "window \(name(s))"]
        case .fill: ["maximize window", "fill screen", "full size", "snap"]
        case .centre: ["center window", "middle"]
        default: ["snap \(s.rawValue)", "window \(s.rawValue)"]
        }
    }

    /// `to` gets the window, its screen and the next one along.
    private static func move(_ to: (CGRect, CGRect, CGRect) -> CGRect) {
        guard Permissions.shared.accessibility else { return Permissions.shared.askForAccessibility() }
        let f = NSWorkspace.shared.frontmostApplication
        guard let app = f?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? NSWorkspace.shared.menuBarOwningApplication : f,
              let w = Reach.frontWindow(pid: app.processIdentifier), let now = Reach.frame(of: w) else { return HUD.show("no window to move", bad: true) }
        guard !Reach.isFullScreen(w) else { return HUD.show("leave full screen first", bad: true) }
        // AppKit counts from the bottom of the first screen, Accessibility from the top
        let high = NSScreen.screens.first?.frame.height ?? 0
        let screens = NSScreen.screens.map { s in let v = s.visibleFrame; return CGRect(x: v.minX, y: high - v.maxY, width: v.width, height: v.height) }
        guard let i = Spot.screen(of: now, in: screens) else { return }
        if !Reach.place(w, to(now, screens[i], screens[(i + 1) % screens.count])) { HUD.show("\(app.localizedName ?? "that app") won’t let its window move", bad: true) }
    }
}
