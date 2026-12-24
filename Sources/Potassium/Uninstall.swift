import AppKit
import Observation
import PotassiumCore

/// Moves an app and what it left behind to the Bin. Nothing is erased, so it can all come back.
@MainActor final class Uninstall {
    static let shared = Uninstall()
    struct Part: Identifiable { let url: URL, place: String; var size: Int64?, on: Bool; var id: String { url.path } }
    private(set) var parts: [Part] = []
    private(set) var busy = false
    private var app: AppEntry?

    static func can(_ a: AppEntry) -> Bool { !Leftovers.isProtected(id: a.bundleID ?? "", path: a.path, own: Bundle.main.bundleIdentifier ?? "com.vqol.potassium") }

    var picked: [Part] { parts.filter(\.on) }
    var total: Int64 { picked.reduce(0) { $0 + ($1.size ?? 0) } }
    var weighing: Bool { parts.contains { $0.size == nil } }

    func look(_ a: AppEntry) {
        app = a
        busy = false
        parts = [Part(url: URL(filePath: a.path), place: "the app", size: nil, on: true)]
        let id = a.bundleID ?? "", name = a.name, others = Set(AppIndex.shared.apps.compactMap(\.bundleID)), library = Home.testing != nil ? Home.folder.appending(path: "Library") : URL.libraryDirectory
        DispatchQueue.global(qos: .userInitiated).async {
            let found = Leftovers.find(id: id, name: name, others: others, library: library)
            DispatchQueue.main.async { MainActor.assumeIsolated {
                let me = Uninstall.shared
                guard me.app == a else { return }
                me.parts += found.map { Part(url: $0.url, place: $0.place.lowercased(), size: nil, on: $0.sure) }
                Launcher.shared.uninstallChanged()
            } }
            for u in [URL(filePath: a.path)] + found.map(\.url) {
                let s = Self.weigh(u)
                DispatchQueue.main.async { MainActor.assumeIsolated {
                    let me = Uninstall.shared
                    guard me.app == a, let i = me.parts.firstIndex(where: { $0.url == u }) else { return }
                    me.parts[i].size = s
                    Launcher.shared.uninstallChanged()
                } }
            }
        }
    }

    nonisolated private static func weigh(_ u: URL) -> Int64 {
        let keys: Set<URLResourceKey> = [.totalFileAllocatedSizeKey, .isSymbolicLinkKey]
        func one(_ u: URL) -> Int64 { (try? u.resourceValues(forKeys: keys)).map { Int64($0.totalFileAllocatedSize ?? 0) } ?? 0 }
        var sum = one(u)
        if let e = FileManager.default.enumerator(at: u, includingPropertiesForKeys: Array(keys)) { for case let f as URL in e { sum += one(f) } }
        return sum
    }

    /// The app itself always goes.
    func flip(_ id: String) { if let i = parts.firstIndex(where: { $0.id == id }), i > 0 { parts[i].on.toggle(); Feedback.tap() } }

    func go() {
        guard let app, Self.can(app), !busy else { return }
        busy = true
        Launcher.shared.uninstallChanged()
        if let r = AppIndex.shared.running(app) {
            // asked, never forced, so it can save first
            r.terminate()
            return wait(app, 24)
        }
        bin(app)
    }

    private func wait(_ a: AppEntry, _ tries: Int) {
        if AppIndex.shared.running(a) == nil { return bin(a) }
        guard tries > 0 else { busy = false; Launcher.shared.uninstallChanged(); return HUD.show("quit \(a.name) first, then try again", bad: true) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { Uninstall.shared.wait(a, tries - 1) }
    }

    private func bin(_ a: AppEntry) {
        let urls = picked.map(\.url), size = total
        DispatchQueue.global(qos: .userInitiated).async {
            func away(_ u: URL) -> Bool {
                if Home.testing != nil {
                    let bin = Home.folder.appending(path: "bin", directoryHint: .isDirectory)
                    guard u.path.hasPrefix(Home.folder.path) else { return false }
                    try? FileManager.default.createDirectory(at: bin, withIntermediateDirectories: true)
                    return (try? FileManager.default.moveItem(at: u, to: bin.appending(path: UUID().uuidString + "-" + u.lastPathComponent))) != nil
                }
                return (try? FileManager.default.trashItem(at: u, resultingItemURL: nil)) != nil
            }
            // if the app won't go, its files stay with it
            let gone = urls.first.map(away) ?? false, left = gone ? urls.dropFirst().filter { !away($0) }.count : 0
            DispatchQueue.main.async { MainActor.assumeIsolated {
                Uninstall.shared.busy = false
                guard gone else { Launcher.shared.uninstallChanged(); return HUD.show("macos wouldn’t let \(a.name) go", bad: true) }
                Feedback.done()
                HUD.show(left == 0 ? "\(a.name) is in the bin, \(Loads.size(size))" : "\(a.name) is in the bin, but \(left) of its files wouldn’t move", bad: left > 0)
                AppIndex.shared.refresh(force: true) { Launcher.shared.rebuild() }
                Launcher.shared.uninstalled()
            } }
        }
    }
}
