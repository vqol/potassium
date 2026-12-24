import AppKit
import CoreServices
import PotassiumCore

struct AppEntry: Sendable, Equatable {
    let path: String
    let name: String
    let folded: String
    let bundleID: String?
    var id: String { "app:" + path }
}

@MainActor final class AppIndex {
    static let shared = AppIndex()
    private(set) var apps: [AppEntry] = []
    private var icons: [String: NSImage] = [:]
    private var loading = false
    private var loadedAt = Date.distantPast

    func refresh(force: Bool = false, then done: (() -> Void)? = nil) {
        guard !loading, force || Date().timeIntervalSince(loadedAt) > 20 else { return }
        loading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let found = Self.scan()
            DispatchQueue.main.async {
                self.loading = false
                self.loadedAt = Date()
                guard found != self.apps else { return }
                self.apps = found
                done?()
            }
        }
    }

    func icon(_ path: String) -> NSImage {
        if let hit = icons[path] { return hit }
        let image = NSWorkspace.shared.icon(forFile: path)
        image.size = NSSize(width: 32, height: 32)
        icons[path] = image
        return image
    }

    func running(_ app: AppEntry) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { $0.bundleURL?.path == app.path || (app.bundleID != nil && $0.bundleIdentifier == app.bundleID) }
    }

    nonisolated private static func scan() -> [AppEntry] {
        let fm = FileManager.default
        var paths: [String] = ["/System/Library/CoreServices/Finder.app", "/System/Cryptexes/App/System/Applications/Safari.app"]
        func look(_ dir: String, _ depth: Int) {
            for name in (try? fm.contentsOfDirectory(atPath: dir)) ?? [] where !name.hasPrefix(".") {
                let full = dir + "/" + name
                if name.hasSuffix(".app") { paths.append(full) }
                else if depth > 0 {
                    var isDir: ObjCBool = false
                    if fm.fileExists(atPath: full, isDirectory: &isDir), isDir.boolValue { look(full, depth - 1) }
                }
            }
        }
        look("/Applications", 2)
        look("/System/Applications", 1)
        look("/System/Library/CoreServices/Applications", 0)
        look(NSHomeDirectory() + "/Applications", 1)

        var seen = Set<String>(), out: [AppEntry] = []
        for p in paths {
            guard fm.fileExists(atPath: p) else { continue }
            let id = Bundle(path: p)?.bundleIdentifier
            guard seen.insert(id ?? p).inserted else { continue }
            var name = fm.displayName(atPath: p)
            if name.hasSuffix(".app") { name.removeLast(4) }
            out.append(AppEntry(path: p, name: name, folded: Fuzzy.fold(name), bundleID: id))
        }
        return out.sorted { $0.folded < $1.folded }
    }
}
