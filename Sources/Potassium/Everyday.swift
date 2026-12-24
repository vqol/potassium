import AppKit
import SwiftUI

/// Settings for notes, downloads, the mirror and screen time.
struct EverydayPage: View {
    @Binding var tab: Int
    private var p: Prefs { Store.shared.prefs }

    var body: some View {
        Page(title: "everyday", sub: "the small things you use all day.") {
            Card { VStack(spacing: 0) {
                switch tab {
                case 0: notes
                case 1: downloads
                case 2: mirror
                default: time
                }
            }.padding(.horizontal, 14) }.frame(width: 560)
        } right: { Tabs(names: ["notes", "downloads", "mirror", "screen time"], pick: $tab) }
    }

    private func line(_ name: String, _ sub: String = "", last: Bool = false, @ViewBuilder _ control: () -> some View) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.system(size: 13, weight: .medium))
                if !sub.isEmpty { Text(sub).font(.system(size: 11.5)).foregroundStyle(Theme.dim).lineLimit(2) }
            }
            Spacer(minLength: 12)
            control()
        }
        .frame(minHeight: sub.isEmpty ? 44 : 54).overlay(alignment: .bottom) { if !last { Line() } }
    }

    private func folder(_ url: URL, _ path: WritableKeyPath<Prefs, String>) -> some View {
        HStack(spacing: 8) {
            Text(url.lastPathComponent).font(.system(size: 12.5)).foregroundStyle(Theme.dim).lineLimit(1)
            Pill("choose…") {
                let o = NSOpenPanel()
                o.canChooseFiles = false
                o.canChooseDirectories = true
                o.canCreateDirectories = true
                if o.runModal() == .OK, let u = o.url { Store.shared.change { $0[keyPath: path] = u.path } }
            }
        }
    }

    @ViewBuilder private var notes: some View {
        line("notes", "kept on this mac, saved as you type") { Toggle2("notes", \.notes, small: true) }
        line("keep on top", "stays above your other windows") { Toggle2("keep on top", on: Binding(get: { p.notesPin }, set: { v in Store.shared.change { $0.notesPin = v }; Notes.shared.pin() }), small: true) }
        line("your notes", last: true) { Pill("open") { Notes.shared.show() } }
    }

    @ViewBuilder private var downloads: some View {
        line("download manager", "downloads come straight from the site you copied") { Toggle2("download manager", \.downloads, small: true) }
        line("offer when you copy a link", "only for links that end in a file. nothing is contacted until you say yes") { Toggle2("offer when you copy a link", \.downloadsOffer, small: true) }
        line("show in the notch") { Toggle2("show in the notch", on: Binding(get: { p.downloadsNotch }, set: { v in Store.shared.change { $0.downloadsNotch = v }; Notch.shared.settle() }), small: true) }
        line("save to", last: true) { folder(Loads.shared.folder, \.downloadsFolder) }
    }

    @ViewBuilder private var mirror: some View {
        line("mirror in the menu bar", "the camera is only on while it’s open") { Toggle2("mirror in the menu bar", \.mirror, small: true) }
        line("flip like a mirror") { Toggle2("flip like a mirror", \.mirrorFlip, small: true) }
        line("takes") { Segments("takes", ["photos", "videos"], Binding(get: { p.mirrorVideo ? 1 : 0 }, set: { v in Store.shared.change { $0.mirrorVideo = v == 1 } })) }
        line("size") { Segments("size", ["small", "medium", "large"], \.mirrorSize) }
        line("save to", last: true) { folder(Mirror.shared.folder, \.mirrorFolder) }
    }

    @ViewBuilder private var time: some View {
        line("screen time", "counts the app in front. never leaves this mac") { Toggle2("screen time", \.screenTime, small: true) }
        Group {
            line("break reminder") { Segments("break reminder", ["off", "30 min", "1 h", "90 min"], step(\.timeBreak, [0, 30, 60, 90])) }
            line("daily reminder") { Segments("daily reminder", ["off", "2 h", "4 h", "6 h", "8 h"], step(\.timeDay, [0, 2, 4, 6, 8])) }
            line("use apple’s numbers", ScreenTime.shared.appleSaidNo ? "macos is keeping them private. allow full disk access, then turn this on again" : "reads apple’s own record. needs full disk access") {
                if ScreenTime.shared.appleSaidNo { Pill("allow…") { ScreenTime.openDisk() } }
                Toggle2("use apple’s numbers", \.timeApple, small: true)
            }
        }
        .disabled(!p.screenTime).opacity(p.screenTime ? 1 : 0.5)
        line("limits for one app", "set them from “screen time” in the launcher") { Pill("apple’s screen time") { ScreenTime.openApple() } }
        line("what it’s counted so far", last: true) { Pill("forget it") { ScreenTime.shared.forget(); HUD.show("forgotten") } }
    }

    private func step(_ path: WritableKeyPath<Prefs, Int>, _ v: [Int]) -> Binding<Int> {
        Binding(get: { v.firstIndex(of: p[keyPath: path]) ?? 0 }, set: { i in Store.shared.change { $0[keyPath: path] = v[i] } })
    }
}
