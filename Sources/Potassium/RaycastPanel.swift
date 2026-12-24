import AppKit
import PotassiumCore
import SwiftUI
import UniformTypeIdentifiers

/// Bring your things over, and hand the shortcut to potassium. Used in setup and settings.
struct RaycastPanel: View {
    @State private var file: URL?
    @State private var password = ""
    @State private var note = ""
    @State private var working = false
    @State private var tick = 0

    static var installed: URL? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.raycast.macos") }
    static var running: NSRunningApplication? { NSRunningApplication.runningApplications(withBundleIdentifier: "com.raycast.macos").first }

    var body: some View {
        let _ = tick
        VStack(alignment: .leading, spacing: 10) {
            step("1. in raycast, export your settings and pick a password.") {
                Pill("open raycast export", height: 26) { NSWorkspace.outside?.open(URL(string: "raycast://extensions/raycast/raycast/export-settings-data")!) }.disabled(Self.installed == nil)
            }
            step(file.map { "2. " + $0.lastPathComponent } ?? "2. choose the .rayconfig file it saved.") {
                SecureField("its password", text: $password).textFieldStyle(.plain).font(.system(size: 12)).padding(.horizontal, 8).frame(width: 110, height: 26).background(Theme.over(0.07), in: .rect(cornerRadius: 7))
                Pill("choose file", height: 26, choose)
                Pill(working ? "reading…" : "import", strong: file != nil, height: 26, run).disabled(file == nil || working)
            }
            if !note.isEmpty { Text(note).font(.system(size: 12)).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
            Line()
            step(Self.running == nil ? "3. raycast is closed, so its shortcut is free." : "3. quit raycast so its shortcut is free.") {
                Pill("quit raycast", height: 26) { Self.running?.terminate(); DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { tick += 1; Hotkeys.bind() } }.disabled(Self.running == nil)
            }
            step("4. stop it coming back at login: remove it from the list.") {
                Pill("open login items", height: 26) { NSWorkspace.outside?.open(URL(string: "x-apple.systempreferences:com.apple.LoginItems-Settings.extension")!) }
            }
            step("5. give potassium its key.") {
                ForEach(Array([("⌥ space", LauncherKey.optionSpace), ("⌘ space", .commandSpace)].enumerated()), id: \.offset) { _, c in
                    Pill(c.0, strong: Store.shared.prefs.launcherKey == c.1, height: 26) { Store.shared.change { $0.launcherKey = c.1 }; Hotkeys.bind() }
                }
            }
            KeyNote()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func step(_ text: String, @ViewBuilder _ buttons: () -> some View) -> some View {
        HStack(spacing: 8) { Text(text).font(.system(size: 12.5, weight: .medium)).lineLimit(2); Spacer(minLength: 8); buttons() }.frame(minHeight: 28)
    }

    private func choose() {
        let o = NSOpenPanel()
        o.allowedContentTypes = [UTType(filenameExtension: "rayconfig") ?? .data]
        o.directoryURL = URL.downloadsDirectory
        if o.runModal() == .OK { file = o.url; note = "" }
    }

    private func run() {
        guard let file, let data = try? Data(contentsOf: file) else { note = "couldn’t open that file."; return }
        working = true
        let pass = password
        Task {
            // the password check is slow on purpose, so keep it off the main thread
            let outcome = await Task.detached { Swift.Result { try RaycastImport.read(data, password: pass) } }.value
            working = false
            switch outcome {
            case .success(let r): note = Self.take(r); password = ""; Feedback.done()
            case .failure(let e):
                note = switch e as? RaycastImport.Problem {
                case .wrongPassword: "that password doesn’t open it."
                case .needsPassword: "type the password you chose in raycast."
                default: "that doesn’t look like a raycast export."
                }
                Feedback.no()
            }
        }
    }

    /// Adds what isn't here already, and says what came over.
    private static func take(_ r: RaycastImport.Result) -> String {
        var links = 0, snippets = 0, aliases = 0
        Store.shared.change { p in
            for l in r.links where !p.links.contains(where: { $0.link == l.link }) { p.links.append(Quicklink(name: l.name, link: l.link)); links += 1 }
            for s in r.snippets where !p.snippets.contains(where: { $0.text == s.text }) { p.snippets.append(Snippet(name: s.name, keyword: s.keyword, text: s.text)); snippets += 1 }
            for a in r.aliases { if let id = match(a.of) { p.aliases[id] = a.alias.lowercased(); aliases += 1 } }
        }
        if r.isEmpty { return "nothing in there potassium can use yet. tick quicklinks, snippets and settings when you export." }
        return "brought over \(links) quicklinks, \(snippets) snippets and \(aliases) short names. hotkeys don’t come across."
    }

    /// Raycast's name for something, to ours.
    private static func match(_ raycast: String) -> String? {
        let n = raycast.lowercased()
        let commands = [("clipboard", "command:clips"), ("snippet", "command:snippets"), ("emoji", "command:emoji"), ("file-search", "command:files"), ("search-files", "command:files"), ("switch-windows", "command:windows"), ("lock-screen", "command:lock"), ("empty-trash", "command:emptybin")]
        if let hit = commands.first(where: { n.contains($0.0) }) { return hit.1 }
        return AppIndex.shared.apps.first { a in a.bundleID.map { n.contains($0.lowercased()) } ?? false || n.contains(a.path.lowercased()) }?.id
    }
}
