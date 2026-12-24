import AppKit
import PotassiumCore
import ServiceManagement
import SwiftUI

// MARK: features

struct FeaturesPage: View {
    private struct Row: Identifiable { let glyph: Glyph, name: String, sub: String; var path: WritableKeyPath<Prefs, Bool>?; var id: String { name } }
    private let launcher: [Row] = [
        .init(glyph: .folder, name: "search files", sub: "names, contents and folders", path: \.files),
        .init(glyph: .window, name: "windows and menus", sub: "switch windows, run any menu command", path: \.windows),
        .init(glyph: .calc, name: "calculator", sub: "sums, units, time zones and dates", path: \.calculator),
        .init(glyph: .coin, name: "currency rates", sub: "downloads daily rates from the european central bank", path: \.rates),
        .init(glyph: .smile, name: "emoji and symbols", sub: "a picker, or type : in the launcher", path: \.emoji),
        .init(glyph: .text, name: "emoji as you type", sub: "type :smile in any app. nothing you type is kept", path: \.emojiTyping),
    ]
    private let fixes: [Row] = [
        .init(glyph: .close, name: "quit on close", sub: "closing an app’s last window quits it", path: \.quitOnClose), .init(glyph: .mouse, name: "side buttons", sub: "go back and forward with a mouse’s thumb buttons", path: \.sideButtons),
        .init(glyph: .mouse, name: "flip the wheel", sub: "a mouse scrolls the other way, the trackpad stays", path: \.reverseWheel), .init(glyph: .lines, name: "menu bar tidy", sub: "hide the clutter by the notch"),
    ]
    private let everyday: [Row] = [
        .init(glyph: .doc, name: "notes", sub: "a small window that saves as you type", path: \.notes),
        .init(glyph: .tray, name: "download manager", sub: "offers to download when you copy a link to a file", path: \.downloads),
        .init(glyph: .eye, name: "mirror", sub: "a small camera preview in the menu bar", path: \.mirror),
        .init(glyph: .off, name: "microphone button", sub: "mutes it in every app, from the notch", path: \.micButton),
        .init(glyph: .trash, name: "app uninstaller", sub: "moves an app and its leftovers to the bin", path: \.uninstaller),
        .init(glyph: .timer, name: "screen time", sub: "counts the app in front, on this mac only", path: \.screenTime),
    ]
    private let optional: [Row] = [.init(glyph: .lyrics, name: "lyrics", sub: "in the notch. sends the song and artist to lrclib.net", path: \.lyrics), .init(glyph: .lock, name: "lock screen widgets", sub: "widgets and music when locked")]

    var body: some View {
        let p = Store.shared.prefs
        let on = ([\Prefs.launcher, \.clipboard] + launcher.compactMap(\.path) + everyday.compactMap(\.path)).filter { p[keyPath: $0] }.count
        Page(title: "features", sub: "switch off anything you don’t use.") {
            VStack(alignment: .leading, spacing: 0) {
                group("general") {
                    row(.init(glyph: .search, name: "launcher", sub: "search, sums and commands", path: \.launcher), caps: p.launcherKey.caps, white: true)
                    row(.init(glyph: .clip, name: "clipboard history", sub: "text you copy, kept on this mac", path: \.clipboard))
                    row(.init(glyph: .notch, name: "notch", sub: "music, calendar, files, your mac and tools", path: \.notch), last: true)
                }
                group("in the launcher") {
                    ForEach(launcher) { r in row(r, caps: r.name == "search files" ? p.hotkeys["command:files"]?.caps ?? [] : [], last: r.id == launcher.last?.id) }
                }
                .disabled(!p.launcher)
                group("everyday") { ForEach(everyday) { row($0, last: $0.id == everyday.last?.id) } }
                group("mac fixes") { ForEach(fixes) { row($0, last: $0.id == fixes.last?.id) } }
                group("optional") { ForEach(optional) { row($0, last: $0.id == optional.last?.id) } }
            }
        } right: { Text("\(on) of \(launcher.count + everyday.count + 2) on") }
    }

    private func group(_ title: String, @ViewBuilder _ rows: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            GroupTitle(title).padding(.leading, 2).frame(height: 25, alignment: .bottomLeading).padding(.bottom, 5)
            rows()
        }
        .padding(.bottom, 8)
    }

    private func row(_ r: Row, caps: [String] = [], white: Bool = false, last: Bool = false) -> some View {
        HStack(spacing: 12) {
            if white { WhiteTile(glyph: r.glyph) } else { Tile(glyph: r.glyph, size: 24) }
            Text(r.name).font(.system(size: 13, weight: .medium)).frame(width: 158, alignment: .leading)
            Text(r.sub).font(.system(size: 12.5)).foregroundStyle(Theme.dim).lineLimit(1)
            Spacer(minLength: 8)
            Caps(keys: caps)
            if let path = r.path { Toggle2(r.name, path).padding(.leading, 4) } else { Soon() }
        }
        .padding(.trailing, 4).frame(height: 43).opacity(r.path == nil ? 0.5 : 1)
        .overlay(alignment: .bottom) { if !last { Line() } }
    }
}

// MARK: customise

struct CustomisePage: View {
    @Binding var tab: Int
    @State private var login = SMAppService.mainApp.status == .enabled

    var body: some View {
        Page(title: "customise", sub: "make it yours.") {
            HStack(alignment: .top, spacing: 18) {
                VStack(alignment: .leading, spacing: 10) {
                    Card {
                        VStack(spacing: 0) {
                            switch tab {
                            case 0: general
                            case 1: launcher
                            case 2: notch
                            default: lockScreen
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                    Pill("reset this tab", reset)
                }
                .frame(width: 410)
                preview.frame(width: 342).allowsHitTesting(false)
            }
        } right: { Tabs(names: ["general", "launcher", "notch", "lock screen"], pick: $tab) }
    }

    private func line(_ name: String, last: Bool = false, @ViewBuilder _ control: () -> some View) -> some View {
        HStack { Text(name).font(.system(size: 13, weight: .medium)); Spacer(); control() }
            .frame(height: 42).overlay(alignment: .bottom) { if !last { Line() } }
    }

    @ViewBuilder private var general: some View {
        line("accent") { Accents() }
        line("menu bar icon") { Segments("menu bar icon", ["her", "dot", "hidden"], \.menuIcon) }
        line("app icon") { Segments("app icon", ["dark", "light"], \.appIcon) }
        line("animations") { Segments("animations", ["springy", "quick", "off"], \.motion) }
        line("open at login") {
            Toggle2("open at login", on: Binding(get: { login }, set: { v in
                do { if v { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() } } catch { HUD.show("macos wouldn't allow that", bad: true) }
                login = SMAppService.mainApp.status == .enabled
                if v, SMAppService.mainApp.status == .requiresApproval { SMAppService.openSystemSettingsLoginItems() }
            }), small: true)
        }
        line("sounds") { Toggle2("sounds", \.sounds, small: true) }
        line("haptics") { Toggle2("haptics", \.haptics, small: true) }
        line("check for updates", last: true) { Toggle2("check for updates", \.updates, small: true) }
    }

    @ViewBuilder private var launcher: some View {
        line("size") { Segments("size", ["small", "normal", "large"], \.size) }
        line("position") { Segments("position", ["high", "centre", "low"], \.place) }
        line("rows") { Segments("rows", ["roomy", "compact"], \.rows) }
        line("corners") { Segments("corners", ["sharp", "soft", "round"], \.corners) }
        line("transparency") { Amount("transparency", \.clear) }
        line("grain") { Amount("grain", \.grain) }
        line("moving effect") { Segments("moving effect", Effect.names, \.effect) }
        line("effect strength") { Amount("effect strength", \.effectAmount) }
        line("text size") { Segments("text size", ["small", "normal", "large"], \.textSize) }
        line("home page apps and commands") { Toggle2("home page apps and commands", \.lively, small: true) }
        line("every app and command") { Toggle2("every app and command", \.homeAll, small: true) }
        line("favourites") { Toggle2("favourites", \.favouritesOn, small: true) }
        line("suggestions") { Toggle2("suggestions", \.suggestionsOn, small: true) }
        line("bottom bar") { Toggle2("bottom bar", \.bottomBar, small: true) }
        line("her in the search bar", last: true) { Toggle2("her in the search bar", \.her, small: true) }
    }

    @ViewBuilder private var notch: some View {
        line("open it by") { Segments("open it by", ["pointing", "clicking"], \.notchOpen) }
        line("calendar") { Toggle2("calendar", \.notchCalendar, small: true) }
        line("music while closed") { Toggle2("music while closed", \.notchMusic, small: true) }
        line("bars follow the real sound") { Toggle2("bars follow the real sound", \.notchSound, small: true) }
        line("timers while closed") { Toggle2("timers while closed", \.notchTimers, small: true) }
        line("charging while closed") { Toggle2("charging while closed", \.notchCharging, small: true) }
        line("on screens with no notch") { Toggle2("on screens with no notch", \.notchAnywhere, small: true) }
        line("volume, brightness and headphones") { Toggle2("volume, brightness and headphones", \.notchVolume, small: true) }
        later(["width", "hide in full screen"])
    }

    @ViewBuilder private var lockScreen: some View {
        line("show things while locked") { Toggle2("show things while locked", \.lockScreen, small: true) }
        Group {
            line("widgets") { Toggle2("widgets", \.lockWidgets, small: true) }
            line("music player") { Toggle2("music player", \.lockMusic, small: true) }
            line("lyrics button") { Toggle2("lyrics button", \.lockLyrics, small: true) }
            line("screen stays on") { Tabs(names: ["macos decides", "5 min", "30 min", "always"], pick: Binding(get: { Store.shared.prefs.lockAwake }, set: { n in Store.shared.change { $0.lockAwake = n } })) }
            line("hide event names") { Toggle2("hide event names", \.lockPrivate, small: true) }
        }
        .disabled(!Store.shared.prefs.lockScreen)
        later(["clock style", "unlock animation"])
    }

    private func later(_ names: [String]) -> some View {
        ForEach(names, id: \.self) { n in line(n, last: n == names.last) { Soon() }.opacity(0.5) }
    }

    private func mini(_ on: Bool, @ViewBuilder _ left: () -> some View, @ViewBuilder right: () -> some View) -> some View {
        HStack { left(); Spacer(); right() }.font(.system(size: 11.5, weight: .semibold)).padding(.horizontal, 12)
            .frame(width: 236, height: 32).background(.black, in: .rect(cornerRadius: 11)).opacity(on && Store.shared.prefs.notch ? 1 : 0.25)
    }

    private func reset() {
        let d = Prefs()
        Store.shared.change { p in
            if tab == 0 { p.accent = d.accent; p.menuIcon = d.menuIcon; p.appIcon = d.appIcon; p.motion = d.motion; p.sounds = d.sounds; p.haptics = d.haptics; p.updates = d.updates }
            else if tab == 2 { p.notchOpen = d.notchOpen; p.notchCalendar = d.notchCalendar; p.notchMusic = d.notchMusic; p.notchSound = d.notchSound; p.notchTimers = d.notchTimers; p.notchCharging = d.notchCharging; p.notchAnywhere = d.notchAnywhere; p.notchVolume = d.notchVolume }
            else if tab == 3 { p.lockScreen = d.lockScreen; p.lockWidgets = d.lockWidgets; p.lockMusic = d.lockMusic; p.lockLyrics = d.lockLyrics; p.lockAwake = d.lockAwake; p.lockPrivate = d.lockPrivate }
            else { p.size = d.size; p.place = d.place; p.rows = d.rows; p.corners = d.corners; p.clear = d.clear; p.grain = d.grain; p.effect = d.effect; p.effectAmount = d.effectAmount; p.textSize = d.textSize; p.favouritesOn = d.favouritesOn; p.lively = d.lively; p.homeAll = d.homeAll; p.suggestionsOn = d.suggestionsOn; p.bottomBar = d.bottomBar; p.her = d.her }
        }
    }

    @ViewBuilder private var preview: some View {
        let p = Store.shared.prefs
        switch tab {
        case 0:
            VStack(spacing: 10) {
                HStack(spacing: 10) {
                    Spacer()
                    if p.menuIcon == 0 { Drawing("eyes-white.svg").frame(width: 16, height: 16) } else if p.menuIcon == 1 { Circle().fill(.white).frame(width: 7, height: 7) }
                    TimelineView(.everyMinute) { t in Text(t.date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).hour().minute())).font(.system(size: 12, weight: .medium)) }
                }
                .padding(.horizontal, 12).frame(height: 34).background(Drawing("wall.jpg").aspectRatio(contentMode: .fill).allowsHitTesting(false)).clipShape(.rect(cornerRadius: 10))
                VStack(spacing: 16) {
                    Face(size: 120)
                    Text("accent preview").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.onAccent).padding(.horizontal, 16).frame(height: 30).background(Theme.accent, in: .capsule)
                }
                .frame(maxWidth: .infinity).frame(height: 210).background(Theme.over(0.03), in: .rect(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.over(0.06)))
            }
        case 1: MiniLauncher(p: p)
        case 2:
            VStack(spacing: 14) {
                mini(p.notchMusic) { Icon(.music, 14) } right: { Icon(.pulse, 14) }
                mini(p.notchTimers) { Icon(.timer, 14) } right: { Text("4:59").monospacedDigit() }
                mini(p.notchCharging) { Text("charging") } right: { HStack(spacing: 3) { Text("64%"); Icon(.bolt, 12) } }
                Text(p.notch ? "\(p.notchOpen == 0 ? "point at" : "click") the notch to open it. swipe to change page." : "the notch is off, in features.").font(.system(size: 12)).foregroundStyle(Theme.dim).padding(.top, 8)
            }
            .frame(maxWidth: .infinity).frame(height: 250).background(Drawing("wall.jpg").aspectRatio(contentMode: .fill).allowsHitTesting(false).opacity(0.5)).clipShape(.rect(cornerRadius: 14))
        default:
            VStack(spacing: 0) {
                Text("10:42").font(.system(size: 54, weight: .semibold, design: .rounded)).opacity(0.7).padding(.top, 18)
                HStack(spacing: 6) { ForEach([Glyph.sun, .bolt, .calendar], id: \.self) { g in Icon(g, 13).frame(width: 56, height: 30).background(Theme.over(0.13), in: .rect(cornerRadius: 10)) } }.padding(.top, 14).opacity(p.lockWidgets ? 1 : 0.15)
                Spacer()
                HStack(spacing: 14) { Icon(p.lockLyrics ? .lyrics : .music, 13); Icon(.previous, 13); Icon(.play, 16); Icon(.next, 13) }.frame(width: 160, height: 50).background(Theme.over(0.13), in: .rect(cornerRadius: 14)).opacity(p.lockMusic ? 1 : 0.15)
                Text("lyrics show once they’re on in music. macos keeps its own clock and password box.").font(.system(size: 11.5)).multilineTextAlignment(.center).foregroundStyle(Theme.dim).padding(.horizontal, 20).padding(.vertical, 14)
            }
            .opacity(p.lockScreen ? 1 : 0.3)
            .frame(maxWidth: .infinity).frame(height: 300).background(Drawing("wall.jpg").aspectRatio(contentMode: .fill).allowsHitTesting(false).opacity(0.5)).clipShape(.rect(cornerRadius: 14))
        }
    }
}

struct Accents: View {
    private let names = ["white", "blue", "green", "purple", "pink", "orange"]
    var body: some View {
        HStack(spacing: 9) {
            ForEach(Theme.accents.indices, id: \.self) { i in
                Button { withAnimation(Motion.snap) { Store.shared.change { $0.accent = i } }; Feedback.tap() } label: {
                    Circle().fill(Color(hex: Theme.accents[i])).frame(width: 18, height: 18).padding(3)
                        .overlay { if Store.shared.prefs.accent == i { Circle().strokeBorder(.white, lineWidth: 1.5) } }.contentShape(.circle)
                }
                .buttonStyle(.plain).accessibilityLabel(names[i]).accessibilityAddTraits(Store.shared.prefs.accent == i ? .isSelected : [])
            }
        }
    }
}

/// A small live picture of the launcher as you've set it.
private struct MiniLauncher: View {
    let p: Prefs
    var body: some View {
        let w: CGFloat = [190, 228, 270][min(p.size, 2)], row: CGFloat = p.rows == 0 ? 19 : 15, f: CGFloat = [9.2, 10, 11.2][min(p.textSize, 2)]
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 7) {
                if p.her { Drawing("eyes-white.svg").frame(width: 13, height: 13) }
                Text(p.favouritesOn || p.suggestionsOn ? "search for apps and commands…" : "safari").foregroundStyle(p.favouritesOn || p.suggestionsOn ? Theme.faint : Theme.text)
            }
            .padding(.horizontal, 10).frame(height: 28)
            if p.favouritesOn { block("favourites", ["search files", "switch windows", "emoji and symbols"], row, f, first: true) }
            if p.suggestionsOn { block("suggestions", ["dark mode", "lock screen"], row, f, first: !p.favouritesOn) }
            if !p.favouritesOn, !p.suggestionsOn { block("results", ["Safari"], row, f, first: true); block("use “safari” with…", ["search the web", "search files"], row, f, first: false) }
            if p.bottomBar { HStack(spacing: 8) { Spacer(); Text("open ↩"); Text("actions ⌘K") }.font(.system(size: f * 0.85, weight: .medium)).foregroundStyle(Theme.dim).padding(.horizontal, 10).frame(height: 20) }
        }
        .font(.system(size: f, weight: .medium)).padding(.bottom, 4).frame(width: w)
        .background {
            ZStack {
                if p.clear < 0.01 { Theme.window } else { Rectangle().fill(.ultraThinMaterial).overlay(Theme.window.opacity(Backdrop.tint(p.clear))) }
                Grain(amount: p.grain)
                if p.effect > 0 { Effect(kind: p.effect, strength: p.effectAmount) }
            }
        }
        .clipShape(.rect(cornerRadius: [2, 7, 13][min(p.corners, 2)])).overlay(RoundedRectangle(cornerRadius: [2, 7, 13][min(p.corners, 2)]).strokeBorder(Theme.over(0.11)))
        .shadow(color: .black.opacity(0.6), radius: 15, y: 8)
        .padding(.vertical, 22).frame(width: 342, height: 300, alignment: p.place == 0 ? .top : p.place == 1 ? .center : .bottom)
        .background(Drawing("wall.jpg").aspectRatio(contentMode: .fill).allowsHitTesting(false)).clipShape(.rect(cornerRadius: 14)).overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Theme.over(0.1)))
        .accessibilityHidden(true)
    }

    private func block(_ title: String, _ names: [String], _ row: CGFloat, _ f: CGFloat, first: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.system(size: f * 0.8, weight: .semibold)).foregroundStyle(Theme.faint).padding(.horizontal, 10).padding(.top, 3).padding(.bottom, 1)
            ForEach(Array(names.enumerated()), id: \.offset) { i, n in
                HStack(spacing: 6) { RoundedRectangle(cornerRadius: 3).fill(Theme.tileTop).frame(width: 9, height: 9); Text(n); Spacer(minLength: 0) }
                    .padding(.horizontal, 6).frame(height: row).background(first && i == 0 ? Theme.over(0.11) : .clear, in: .rect(cornerRadius: 5)).padding(.horizontal, 4)
            }
        }
    }
}

// MARK: things on the way

struct MusicPage: View {
    private let apps = ["apple music", "spotify", "tidal", "deezer", "amazon music", "plexamp", "vlc", "podcasts", "youtube music", "soundcloud"]
    var body: some View {
        Page(title: "music", sub: "whatever you play with, it will show up in the notch.") {
            VStack(alignment: .leading, spacing: 14) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(apps, id: \.self) { a in
                        let web = a == "youtube music" || a == "soundcloud"
                        Card(radius: 12) {
                            HStack(spacing: 10) {
                                Tile(glyph: web ? .globe : .music, size: 24)
                                VStack(alignment: .leading, spacing: 1) { Text(a).font(.system(size: 13, weight: .medium)); Text(web ? "in your browser" : "app").font(.system(size: 11)).foregroundStyle(Theme.faint) }
                                Spacer()
                                Soon()
                            }
                            .padding(.horizontal, 12).frame(height: 48)
                        }
                        .opacity(0.5)
                    }
                }
                Text("play, pause, skip and volume already work from the launcher.").font(.system(size: 12.5)).foregroundStyle(Theme.dim)
            }
        } right: { Soon() }
    }
}


struct WidgetsPage: View {
    private struct One { let glyph: Glyph, name: String, sub: String; var id: String?; var ext: Ext? }
    private let all: [One] = [.init(glyph: .cloud, name: "weather", sub: "and when rain starts", id: "weather", ext: .weather), .init(glyph: .bolt, name: "battery rings", sub: "mac and bluetooth", id: "batteries", ext: .batteries), .init(glyph: .calendar, name: "next up", sub: "your next event", id: "next"),
                              .init(glyph: .gauge, name: "claude usage", sub: "the last 5 hours", id: "claude", ext: .claude), .init(glyph: .timer, name: "countdown", sub: "days until anything"), .init(glyph: .sun, name: "sunset", sub: "when it gets dark")]
    var body: some View {
        let on = Store.shared.prefs.widgets
        Page(title: "widgets", sub: "for your lock screen. all free.") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(all, id: \.name) { w in
                    Card(radius: 18) {
                        VStack(alignment: .leading, spacing: 0) {
                            Drawing("wall.jpg").aspectRatio(contentMode: .fill).allowsHitTesting(false).frame(height: 104).frame(maxWidth: .infinity).clipped()
                                .overlay { Icon(w.glyph, 26, line: 1.6).frame(width: 74, height: 56).background(Theme.over(0.1), in: .rect(cornerRadius: 16)).overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Theme.over(0.2))) }
                                .clipShape(.rect(cornerRadius: 12)).padding(8)
                            HStack {
                                VStack(alignment: .leading, spacing: 2) { Text(w.name).font(.system(size: 13, weight: .semibold)); Text(w.sub).font(.system(size: 11.5)).foregroundStyle(Theme.faint) }
                                Spacer()
                                if let id = w.id {
                                    // turning one on adds the extension it reads from
                                    Toggle2(w.name, on: Binding(get: { on.contains(id) && w.ext?.on != false }, set: { v in
                                        if v, let e = w.ext, !e.on { e.set(true) }
                                        Store.shared.change { p in p.widgets.removeAll { $0 == id }; if v { p.widgets.append(id) } }
                                    }), small: true)
                                } else { Soon() }
                            }
                            .padding(.horizontal, 14).padding(.bottom, 13).padding(.top, 2)
                        }
                    }
                    .opacity(w.id == nil ? 0.55 : 1)
                }
            }
        }
    }
}

struct ThemesPage: View {
    private struct Look { let name: String, sub: String, back: UInt32, text: UInt32, tile: UInt32, key: UInt32 }
    private let all: [Look] = [
        .init(name: "potassium", sub: "dark", back: 0x0F0F11, text: 0xF2F2F4, tile: 0x2B2B31, key: 0xFFFFFF), .init(name: "paper", sub: "light", back: 0xF6F6F3, text: 0x1A1A1C, tile: 0xFFFFFF, key: 0x111114),
        .init(name: "mono", sub: "dark", back: 0x000000, text: 0xFFFFFF, tile: 0x1A1A1A, key: 0xFFFFFF), .init(name: "midnight", sub: "dark", back: 0x0A1022, text: 0xDDE4F5, tile: 0x1D2A4A, key: 0x8FB0FF),
        .init(name: "moss", sub: "dark", back: 0x0D1512, text: 0xDCEBE0, tile: 0x1E3026, key: 0x9ED9AC), .init(name: "blossom", sub: "light", back: 0xFBF1F2, text: 0x3A1E26, tile: 0xFFFFFF, key: 0xB52A58),
    ]
    var body: some View {
        Page(title: "themes", sub: "colours for the whole app.") {
            VStack(spacing: 14) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(Array(all.enumerated()), id: \.element.name) { n, t in
                        let mine = Store.shared.prefs.theme == n, ready = t.sub == "dark"
                        Card(radius: 18) {
                            VStack(spacing: 0) {
                                swatch(t).padding(8)
                                HStack {
                                    VStack(alignment: .leading, spacing: 2) { Text(t.name).font(.system(size: 13, weight: .semibold)); Text(t.sub).font(.system(size: 11.5)).foregroundStyle(Theme.faint) }
                                    Spacer()
                                    if mine { HStack(spacing: 5) { Icon(.tick, 12); Text("applied") }.font(.system(size: 12, weight: .semibold)) } else if ready { Pill("apply", height: 26) { withAnimation(Motion.snap) { Store.shared.change { $0.theme = n } } } } else { Soon() }
                                }
                                .padding(.horizontal, 14).padding(.bottom, 12)
                            }
                        }
                        .overlay { if mine { RoundedRectangle(cornerRadius: 18).strokeBorder(.white, lineWidth: 1.5) } }
                        .opacity(ready ? 1 : 0.5)
                    }
                }
                Card(radius: 14) {
                    HStack(spacing: 12) { Text("accent").font(.system(size: 13, weight: .medium)); Accents(); Spacer(); Text("themes are only colours. they can’t run code.").font(.system(size: 12)).foregroundStyle(Theme.faint) }
                        .padding(.horizontal, 16).frame(height: 50)
                }
            }
        }
    }

    private func swatch(_ t: Look) -> some View {
        let text = Color(hex: t.text)
        return VStack(alignment: .leading, spacing: 0) {
            Capsule().fill(text.opacity(0.35)).frame(width: 90, height: 5).padding(.leading, 30).frame(height: 28)
            ForEach(0..<3, id: \.self) { i in
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 3).fill(Color(hex: i == 2 ? t.key : t.tile)).frame(width: 11, height: 11)
                    Capsule().fill(text).frame(width: [56, 44, 64][i], height: 5)
                    Capsule().fill(text.opacity(0.4)).frame(width: 28, height: 5)
                    Spacer()
                }
                .padding(.horizontal, 9).frame(height: 21).background(i == 0 ? text.opacity(0.11) : .clear, in: .rect(cornerRadius: 6)).padding(.horizontal, 6)
            }
            Spacer(minLength: 0)
        }
        .frame(height: 112).background(Color(hex: t.back), in: .rect(cornerRadius: 11)).overlay(RoundedRectangle(cornerRadius: 11).strokeBorder(Theme.over(0.08))).accessibilityHidden(true)
    }
}

struct AIPage: View {
    @State private var key = ""
    @State private var changed = 0

    @State private var sure = false
    var body: some View {
        let p = Store.shared.prefs, pick = Asker.shared.provider
        let _ = changed
        Page(title: "ai", sub: "ask from the launcher: type “ask ai”, or a question and pick it below.") {
            VStack(alignment: .leading, spacing: 0) {
                GroupTitle("who answers. your question goes to them and nowhere else.").padding(.bottom, 8)
                Card {
                    VStack(spacing: 0) {
                        ForEach(AIProvider.allCases, id: \.self) { a in
                            Button { Feedback.tap(); key = ""; Asker.shared.use(a) } label: {
                                HStack(spacing: 12) {
                                    AILogo(name: a.logo, size: 15).frame(width: 26, height: 26).background(Theme.tileTop, in: .rect(cornerRadius: 7))
                                    Text(a.name).font(.system(size: 13, weight: .medium)).frame(width: 170, alignment: .leading)
                                    Text(note(a)).font(.system(size: 12)).foregroundStyle(Theme.dim).lineLimit(1)
                                    Spacer()
                                    if a == pick { Icon(.tick, 15) }
                                }
                                .padding(.horizontal, 14).frame(height: 46).contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                            // square, and outside the button; the card rounds the first and last
                            .background { Rectangle().fill(a == pick ? Theme.over(0.05) : .clear) }
                            .overlay(alignment: .bottom) { if a != AIProvider.allCases.last { Line() } }.accessibilityAddTraits(a == pick ? .isSelected : [])
                        }
                    }
                    .clipShape(.rect(cornerRadius: 16))
                }
                if !pick.works {
                    GroupTitle(pick.name).padding(.top, 20).padding(.bottom, 8)
                    Card {
                        VStack(spacing: 0) {
                            if pick.wantsKey {
                                row("key") {
                                    if Keys.has(pick) {
                                        Text("saved in your keychain").font(.system(size: 12.5)).foregroundStyle(Theme.dim)
                                        Pill("remove", height: 26) { Keys.set(pick, ""); changed += 1 }
                                    } else {
                                        SecureField("paste your key", text: $key).textFieldStyle(.plain).font(.system(size: 12.5)).padding(.horizontal, 8).frame(width: 300, height: 26).background(Theme.over(0.06), in: .rect(cornerRadius: 7)).onSubmit(save)
                                        Pill("save", height: 26, save).disabled(key.isEmpty)
                                    }
                                }
                            }
                            if pick == .server { row("address") { box("https://openrouter.ai/api/v1", \.aiServer) } }
                            row("model", last: true) { box(pick == .anthropic ? "claude-sonnet-5-6" : "empty uses the first it offers", \.aiModel) }
                        }
                        .padding(.horizontal, 14)
                    }
                } else {
                    let here = pick == .codex ? Asker.codex != nil : Asker.claude != nil
                    GroupTitle(pick.name).padding(.top, 20).padding(.bottom, 8)
                    Card {
                        VStack(spacing: 0) {
                            row("model") { box("empty uses its default", \.aiModel) }
                            row("let it use its tools") { Toggle2("let it use its tools", \.aiTools, small: true) }
                            row("works in", last: true) {
                                Text((Asker.workplace.path as NSString).abbreviatingWithTildeInPath).font(.system(size: 12.5)).foregroundStyle(Theme.dim).lineLimit(1).truncationMode(.middle)
                                Pill("choose", height: 26) {
                                    let o = NSOpenPanel()
                                    o.canChooseDirectories = true; o.canChooseFiles = false; o.canCreateDirectories = true
                                    if o.runModal() == .OK, let u = o.url { Store.shared.change { $0.aiFolder = u.path } }
                                }
                            }
                        }
                        .padding(.horizontal, 14)
                    }
                    Text(!here ? "\(pick.name) isn’t on this mac yet. install it and log in, then this works." : p.aiTools ? "uses your own login, its limits and its own settings. it can run commands and change files, the same as in a terminal. when something needs a yes, you’re asked in the chat, or in the notch if it’s closed." : "it can only answer.")
                        .font(.system(size: 12.5)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true).padding(.top, 10).padding(.leading, 2)
                }
                GroupTitle("chats and pictures").padding(.top, 20).padding(.bottom, 8)
                Card {
                    VStack(spacing: 0) {
                        row("keep my chats on this mac") { Toggle2("keep my chats on this mac", \.aiSave, small: true) }
                        row("send a snap straight away") { Toggle2("send a snap straight away", \.aiSnapSend, small: true) }
                        row("saved chats", last: true) { Pill(sure ? "sure? press again" : "delete all", height: 26) { if sure { Chats.shared.deleteAll(); HUD.show("chats deleted") }; sure.toggle() } }
                    }
                    .padding(.horizontal, 14)
                }
            }
        }
    }

    private func save() { let k = key.trimmingCharacters(in: .whitespacesAndNewlines); guard !k.isEmpty else { return }; Keys.set(Asker.shared.provider, k); key = ""; changed += 1; Feedback.done() }

    private func note(_ a: AIProvider) -> String {
        switch a {
        case .claudeCode: "the app on this mac, with your own login"
        case .codex: "the app on this mac, with your chatgpt login"
        case .ollama: "a model running on this mac. nothing leaves it"
        case .server: "one key for many models, or any openai-style server"
        default: "your own key, paid by use"
        }
    }
    private func row(_ name: String, last: Bool = false, @ViewBuilder _ c: () -> some View) -> some View {
        HStack(spacing: 8) { Text(name).font(.system(size: 13, weight: .medium)); Spacer(); c() }.frame(height: 44).overlay(alignment: .bottom) { if !last { Line() } }
    }
    private func box(_ hint: String, _ path: WritableKeyPath<Prefs, String>) -> some View {
        TextField(hint, text: Binding(get: { Store.shared.prefs[keyPath: path] }, set: { v in Store.shared.change { $0[keyPath: path] = v.trimmingCharacters(in: .whitespaces) } }))
            .textFieldStyle(.plain).font(.system(size: 12.5)).padding(.horizontal, 8).frame(width: 300, height: 26).background(Theme.over(0.06), in: .rect(cornerRadius: 7))
    }
}

// MARK: shortcuts

struct ShortcutsPage: View {
    @State private var find = ""

    var body: some View {
        let p = Store.shared.prefs
        Page(title: "shortcuts", sub: "keys, short names and what shows up.") {
            VStack(alignment: .leading, spacing: 0) {
                GroupTitle("open the launcher").padding(.bottom, 8)
                Card {
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 8) {
                            choice("⌥ space", .optionSpace)
                            choice("⌘ space", .commandSpace)
                            choice("double-tap ⌘", .doubleCommand)
                            if case .custom(let c) = p.launcherKey { choice(c.caps.joined(separator: " "), .custom(c)) }
                            Recorder(id: "launcher") { c in Store.shared.change { $0.launcherKey = .custom(c) } }
                            Spacer(minLength: 0)
                        }
                        .padding(12)
                        KeyNote().padding(.horizontal, 14).padding(.bottom, 12)
                    }
                }

                GroupTitle("when nothing matches, offer").padding(.top, 20).padding(.bottom, 8)
                Card {
                    VStack(spacing: 0) {
                        let list = ["command:web", "command:files", "command:ai", "command:youtube", "command:wikipedia", "command:github", "command:maps", "command:dictionary"].compactMap(Commands.find)
                        ForEach(list, id: \.id) { c in
                            HStack(spacing: 12) {
                                Tile(glyph: c.glyph, size: 24)
                                Text(c.title).font(.system(size: 13, weight: .medium))
                                Spacer()
                                if c.id == "command:web" { Segments("search engine", Store.engines.map(\.name), \.engine) }
                                Toggle2(c.title, on: Binding(get: { p.fallbacks.contains(c.id) }, set: { v in Store.shared.change { if v { $0.fallbacks.append(c.id) } else { $0.fallbacks.removeAll { $0 == c.id } } } }), small: true)
                            }
                            .padding(.horizontal, 14).frame(height: 43).overlay(alignment: .bottom) { if c.id != list.last?.id { Line() } }
                        }
                    }
                }

                HStack {
                    GroupTitle("commands and apps")
                    Spacer()
                    HStack(spacing: 6) { Icon(.search, 12).foregroundStyle(Theme.faint); TextField("find one", text: $find).textFieldStyle(.plain).font(.system(size: 12.5)).frame(width: 130) }
                        .padding(.horizontal, 9).frame(height: 26).background(Theme.over(0.05), in: .rect(cornerRadius: 7))
                }
                .padding(.top, 20).padding(.bottom, 8)
                HStack { Text("short name").frame(width: 90, alignment: .leading); Text("shortcut").frame(width: 170, alignment: .trailing); Text("show").frame(width: 44, alignment: .trailing) }
                    .font(.system(size: 11)).foregroundStyle(Theme.faint).frame(maxWidth: .infinity, alignment: .trailing).padding(.trailing, 14).padding(.bottom, 6)
                Card {
                    LazyVStack(spacing: 0) {
                        ForEach(rows, id: \.id) { r in
                            HStack(spacing: 12) {
                                if let g = r.glyph { Tile(glyph: g, size: 24) } else { Image(nsImage: AppIndex.shared.icon(String(r.id.dropFirst(4)))).resizable().frame(width: 26, height: 26).padding(-1) }
                                Text(r.title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                Spacer()
                                AliasField(id: r.id).frame(width: 90, alignment: .leading)
                                Recorder(id: r.id).frame(width: 170, alignment: .trailing)
                                Toggle2("show " + r.title, on: Binding(get: { !p.hidden.contains(r.id) }, set: { v in Store.shared.change { if v { $0.hidden.remove(r.id) } else { $0.hidden.insert(r.id) } } }), small: true).frame(width: 44, alignment: .trailing)
                            }
                            .padding(.horizontal, 14).frame(height: 43).overlay(alignment: .bottom) { if r.id != rows.last?.id { Line() } }
                        }
                    }
                }
            }
        }
    }

    private struct Entry { let id: String, title: String; var glyph: Glyph? }
    private var rows: [Entry] {
        let p = Store.shared.prefs, q = Fuzzy.fold(find).trimmingCharacters(in: .whitespaces)
        let commands = Commands.enabled.map { Entry(id: $0.id, title: $0.title, glyph: $0.glyph) }
        let apps = AppIndex.shared.apps.map { Entry(id: $0.id, title: $0.name) }
        if q.isEmpty { return commands + apps.filter { p.aliases[$0.id] != nil || p.hotkeys[$0.id] != nil || p.hidden.contains($0.id) } }
        return (commands + apps).filter { Fuzzy.score(folded: q, in: Fuzzy.fold($0.title)) != nil }
    }

    private func choice(_ title: String, _ key: LauncherKey) -> some View {
        let on = Store.shared.prefs.launcherKey == key
        return Button { Store.shared.change { $0.launcherKey = key }; Feedback.tap() } label: {
            Text(title).font(.system(size: 13, weight: .semibold)).padding(.horizontal, 14).frame(height: 34)
                .background(Theme.over(on ? 0.12 : 0.04), in: .rect(cornerRadius: 10)).overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(on ? Theme.accent : Theme.over(0.07), lineWidth: on ? 1.5 : 1)).contentShape(.rect)
        }
        .buttonStyle(.plain).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// What to know about the launcher key you picked, if anything.
struct KeyNote: View {
    var body: some View {
        let key = Store.shared.prefs.launcherKey
        HStack(spacing: 8) {
            if key == .commandSpace, let c = key.combo, Hotkeys.systemUses(c) {
                Text("spotlight still has this one. turn it off under keyboard shortcuts, spotlight.")
                Pill("open keyboard settings", height: 24) { Permissions.open(.keyboard) }
            } else if key == .doubleCommand, !Permissions.shared.accessibility {
                Text("this one needs accessibility, to notice the key.")
                Pill("allow", height: 24) { Permissions.shared.askForAccessibility() }
            } else if let c = key.combo, Hotkeys.takenElsewhere(c) {
                Text("another app uses this one too, so both may open.")
            } else {
                Text("press it anywhere to open or close the launcher.")
            }
        }
        .font(.system(size: 12)).foregroundStyle(Theme.dim).frame(minHeight: 24)
    }
}

private struct AliasField: View {
    let id: String
    @State private var text = ""
    @FocusState private var on: Bool
    var body: some View {
        TextField("add", text: $text).textFieldStyle(.plain).font(.system(size: 12.5, weight: .medium)).focused($on)
            .padding(.horizontal, 7).frame(height: 24).background(Theme.over(on ? 0.1 : text.isEmpty ? 0 : 0.07), in: .rect(cornerRadius: 6))
            .onAppear { text = Store.shared.prefs.aliases[id] ?? "" }
            .onChange(of: on) { _, now in if !now { save() } }
            .onSubmit { save(); on = false; Feedback.done() }
            .accessibilityLabel("short name")
    }
    private func save() {
        let a = text.trimmingCharacters(in: .whitespaces).lowercased()
        text = a
        Store.shared.change { p in
            for (k, v) in p.aliases where v == a && k != id { p.aliases[k] = nil }
            p.aliases[id] = a.isEmpty ? nil : a
        }
    }
}

// MARK: permissions

struct PermissionsPage: View {
    var body: some View {
        let perms = Permissions.shared, why = perms.accessibilityReasons
        Page(title: "permissions", sub: "asked for only when something needs one.") {
            VStack(spacing: 8) {
                row(.keyboard, "accessibility", why.isEmpty ? "nothing you have switched on needs this." : "so it can " + why.joined(separator: ", "), state: perms.accessibility, unused: why.isEmpty) {
                    perms.accessibility ? Permissions.open(.accessibility) : perms.askForAccessibility()
                }
                row(.term, "automation", "to empty the bin, skip through songs, restart and log out. macos asks the first time.", state: perms.automation, unused: false) { Permissions.open(.automation) }
                row(.folder, "files and folders", "to preview and browse your desktop, documents and downloads. macos asks the first time.", state: nil, unused: false) { Permissions.open(.files) }
                Text("switch a feature off and it stops using its permission. you can take one back any time in system settings.").font(.system(size: 12)).foregroundStyle(Theme.faint).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 8).padding(.leading, 2)
            }
        }
        .onAppear { perms.refresh() }
    }

    private func row(_ g: Glyph, _ name: String, _ why: String, state: Bool?, unused: Bool, _ act: @escaping () -> Void) -> some View {
        Card(radius: 14) {
            HStack(spacing: 14) {
                Tile(glyph: g, size: 32)
                VStack(alignment: .leading, spacing: 3) { Text(name).font(.system(size: 13.5, weight: .semibold)); Text(why).font(.system(size: 12)).foregroundStyle(Theme.dim).lineLimit(2) }
                Spacer(minLength: 12)
                if state == true, unused { Text("not used").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.danger) }
                else if state == true { HStack(spacing: 6) { Circle().fill(Theme.dot).frame(width: 7, height: 7); Text("allowed") }.font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.good) }
                Pill(state == true ? (unused ? "take it back" : "manage") : name != "accessibility" ? "open settings" : "allow", act)
            }
            .padding(.horizontal, 16).frame(minHeight: 66)
        }
    }
}

// MARK: privacy

struct PrivacyPage: View {
    @State private var cleared = false
    @State private var folder = ""

    var body: some View {
        let p = Store.shared.prefs
        Page(title: "privacy", sub: "no account and no tracking. everything stays on this mac.") {
            VStack(alignment: .leading, spacing: 0) {
                GroupTitle("on this mac").padding(.bottom, 8)
                Card {
                    HStack(spacing: 12) {
                        Tile(glyph: .pulse, size: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("usage history").font(.system(size: 13, weight: .medium))
                            Text(cleared || Launcher.shared.usage.count == 0 ? "empty. it learns what you pick, so it can put it first." : "\(Launcher.shared.usage.count) things remembered, so what you pick comes first.").font(.system(size: 12)).foregroundStyle(Theme.dim)
                        }
                        Spacer()
                        Pill("clear") { Launcher.shared.usage.clear(); cleared = true; HUD.show("cleared") }.disabled(cleared || Launcher.shared.usage.count == 0)
                    }
                    .padding(.horizontal, 14).frame(height: 56)
                }
                GroupTitle("what uses the network").padding(.top, 20).padding(.bottom, 8)
                Card {
                    VStack(spacing: 0) {
                        net(.coin, "currency rates", "from ecb.europa.eu, when you type a currency sum. the sum isn’t sent.", \.rates)
                        Line()
                        net(.lyrics, "lyrics", "the song name and artist go to lrclib.net, when you play something.", \.lyrics)
                        Line()
                        HStack(spacing: 12) {
                            Tile(glyph: .sun, size: 24)
                            VStack(alignment: .leading, spacing: 2) { Text("weather").font(.system(size: 13, weight: .medium)); Text("your city’s name goes to open-meteo.com, at most every half hour.").font(.system(size: 12)).foregroundStyle(Theme.dim) }
                            Spacer()
                            Toggle2("weather", on: Binding(get: { Ext.weather.on }, set: { Ext.weather.set($0) }), small: true)
                        }
                        .frame(height: 54)
                        Line()
                        net(.cloud, "update check", "asks github.com for the latest version, once a day.", \.updates)
                    }
                    .padding(.horizontal, 14)
                }
                Text("asking ai sends that question to whoever you picked. spotify’s covers come from spotify. nothing else goes out.").font(.system(size: 12)).foregroundStyle(Theme.faint).padding(.top, 8).padding(.leading, 2)
                GroupTitle("never search these folders").padding(.top, 20).padding(.bottom, 8)
                Card {
                    VStack(spacing: 0) {
                        ForEach(p.ignored, id: \.self) { f in
                            HStack(spacing: 12) {
                                Icon(.folder, 14).foregroundStyle(Theme.dim)
                                Text(f).font(.system(size: 13, weight: .medium))
                                if !f.contains("/") { Text("anywhere").font(.system(size: 12)).foregroundStyle(Theme.faint) }
                                Spacer()
                                Button { Feedback.tap(); Store.shared.change { $0.ignored.removeAll { $0 == f } } } label: { Icon(.close, 12).foregroundStyle(Theme.dim).frame(width: 26, height: 26).contentShape(.rect) }.buttonStyle(Hover(radius: 7)).accessibilityLabel("remove \(f)")
                            }
                            .frame(height: 36).overlay(alignment: .bottom) { Line() }
                        }
                        HStack(spacing: 8) {
                            TextField("a folder name, or a path like ~/Archive", text: $folder).textFieldStyle(.plain).font(.system(size: 13)).onSubmit(add)
                            Pill("choose…", height: 26) {
                                let o = NSOpenPanel()
                                o.canChooseDirectories = true
                                o.canChooseFiles = false
                                if o.runModal() == .OK, let u = o.url { folder = FileRules.short(u.path(percentEncoded: false).trimmingSuffix("/")); add() }
                            }
                            Pill("add", height: 26, add).disabled(folder.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                        .frame(height: 44)
                    }
                    .padding(.horizontal, 14)
                }
            }
        }
    }

    private func add() {
        let f = folder.trimmingCharacters(in: .whitespaces)
        folder = ""
        if !f.isEmpty { Store.shared.change { if !$0.ignored.contains(f) { $0.ignored.append(f) } } }
    }

    private func net(_ g: Glyph, _ name: String, _ sub: String, _ path: WritableKeyPath<Prefs, Bool>) -> some View {
        HStack(spacing: 12) {
            Tile(glyph: g, size: 24)
            VStack(alignment: .leading, spacing: 2) { Text(name).font(.system(size: 13, weight: .medium)); Text(sub).font(.system(size: 12)).foregroundStyle(Theme.dim) }
            Spacer()
            Toggle2(name, path, small: true)
        }
        .frame(height: 54)
    }
}

// MARK: about

struct AboutPage: View {
    @State private var updates = Updates.shared
    var body: some View {
        VStack(spacing: 0) {
            Spacer()
            Face(size: 112)
            Text("potassium").font(.system(size: 30, weight: .semibold)).padding(.top, 18)
            Text("version \(Updates.version)").font(.system(size: 13)).foregroundStyle(Theme.dim).padding(.top, 3)
            Text(updates.line).font(.system(size: 12.5)).foregroundStyle(updates.newer == nil ? Theme.faint : Theme.good).padding(.top, 14).frame(height: 34)
            HStack(spacing: 8) {
                if updates.newer != nil {
                    Pill("copy the update command", strong: true, height: 32) { Clip.copy(Updates.command); HUD.show("copied. paste it in terminal") }
                    Pill("what’s new", height: 32) { NSWorkspace.outside?.open(Updates.page) }
                } else {
                    Pill(updates.checking ? "checking…" : "check for updates", height: 32) { updates.check() }.disabled(updates.checking)
                }
                Pill("source on github", height: 32) { NSWorkspace.outside?.open(URL(string: "https://github.com/vqol/potassium")!) }
                Pill("run setup again", height: 32) { SetupWindow.open() }
            }
            .padding(.top, 10)
            Spacer()
            Credit(size: 12).padding(.bottom, 22)
        }
        .frame(maxWidth: .infinity)
    }
}

struct AILogo: View {
    let name: String
    let size: CGFloat
    var body: some View {
        Image(nsImage: Art.image("ai-\(name).svg")).renderingMode(.template).resizable().scaledToFit().foregroundStyle(Theme.text).frame(width: size, height: size).accessibilityHidden(true)
    }
}
