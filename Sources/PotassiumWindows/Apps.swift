import CWindows
import Foundation
import PotassiumCore

struct App { let id: String, name: String, folded: String; var path: String { "shell:AppsFolder\\" + id } }

final class Apps {
    static let shared = Apps()
    private(set) var all: [App] = []
    private var looking = false, at = Date.distantPast

    static func read() -> [App] {
        final class Found { var all: [App] = [] }
        let f = Found()
        pw_apps({ ctx, name, id, _ in
            let n = Win.string(name), i = Win.string(id)
            if Apps.wanted(n, i) { Unmanaged<Found>.fromOpaque(ctx!).takeUnretainedValue().all.append(App(id: i, name: n, folded: Fuzzy.fold(n))) }
        }, Unmanaged.passUnretained(f).toOpaque())
        return f.all
    }

    /// Start menus are full of manuals, web pages and uninstallers.
    private static func wanted(_ name: String, _ id: String) -> Bool {
        let n = name.lowercased(), i = id.lowercased()
        if n.isEmpty || n.hasPrefix("uninstall") || n.hasSuffix("uninstall") || i.hasPrefix("http:") || i.hasPrefix("https:") { return false }
        return ![".url", ".html", ".htm", ".txt", ".chm", ".pdf", ".rtf"].contains { i.hasSuffix($0) }
    }

    /// Quick enough to do each time it opens, but not more than once a minute.
    func refresh() {
        guard !looking, Date().timeIntervalSince(at) > 60 else { return }
        looking = true
        Win.away {
            let found = Apps.read()
            Win.main { [self] in
                looking = false
                at = Date()
                if !found.isEmpty { all = found }
                Launcher.shared.rebuild()
            }
        }
    }
    func readNow() { all = Self.read() }
}

/// Icons, found on another thread and kept once they are.
final class Pictures {
    static let shared = Pictures()
    static let side = 48
    private var have: [String: Int32] = [:]
    private var waiting: [String] = []
    private var busy = false

    /// Nil while it's being fetched, or when there isn't one.
    func image(_ path: String) -> Int32? {
        if let i = have[path] { return i == 0 ? nil : i }
        have[path] = 0
        if Home.testing { have[path] = Self.pixels(path).map { pw_image($0, Int32(Self.side)) } ?? 0; return have[path] == 0 ? nil : have[path] }
        waiting.append(path)
        next()
        return nil
    }
    private func next() {
        guard !busy, !waiting.isEmpty else { return }
        busy = true
        let paths = waiting
        waiting = []
        Win.away {
            for p in paths {
                guard let px = Pictures.pixels(p) else { continue }
                Win.main { [self] in have[p] = pw_image(px, Int32(Self.side)); pw_redraw() }
            }
            Win.main { [self] in busy = false; next() }
        }
    }
    private static func pixels(_ path: String) -> [UInt32]? {
        var px = [UInt32](repeating: 0, count: side * side)
        return Win.with(path) { pw_icon($0, Int32(side), &px) } != 0 ? px : nil
    }
}

struct FoundFile { let path: String, name: String, folder: Bool }

/// Looks through your own folders as you type. Nothing is indexed and nothing runs in between.
final class Files {
    static let shared = Files()
    private final class Search { private let lock = NSLock(); private var off = false; var stopped: Bool { lock.withLock { off } }; func stop() { lock.withLock { off = true } } }
    private var now: Search?
    private(set) var found: [FoundFile] = []
    private(set) var looking = false
    static let most = 40

    func stop() { now?.stop(); now = nil; looking = false; found = [] }

    func look(_ q: String) {
        now?.stop()
        let query = Fuzzy.fold(q).trimmingCharacters(in: .whitespaces)
        guard query.count > 1 else { return stop() }
        let s = Search()
        now = s
        looking = true
        Win.away {
            // a moment, in case there's more typing to come
            Thread.sleep(forTimeInterval: 0.12)
            if s.stopped { return }
            let r = Files.search(query, in: Files.places, stopped: { s.stopped })
            Win.main { [self] in
                guard now === s else { return }
                found = r
                looking = false
                Launcher.shared.rebuild()
            }
        }
    }

    private static var places: [URL] {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        let env = ProcessInfo.processInfo.environment
        var all = ["Desktop", "Documents", "Downloads", "Pictures", "Music", "Videos"].map { home.appendingPathComponent($0) }
        for k in ["OneDrive", "OneDriveCommercial", "OneDriveConsumer"] { if let p = env[k] { all.append(URL(fileURLWithPath: p)) } }
        return all + [home]
    }

    static func search(_ query: String, in places: [URL], stopped: () -> Bool = { false }) -> [FoundFile] {
        let skip = Set((FileRules.defaultIgnored + ["AppData", "$RECYCLE.BIN", ".vs", "obj"]).map { $0.lowercased() })
        var hits: [(Double, FoundFile)] = [], seen = Set<String>(), queue = places, i = 0, looked = 0
        let words = query.split(separator: " ").map(String.init)
        // the nearest folders first, and never for longer than it's worth waiting
        let end = Date().addingTimeInterval(4)
        while i < queue.count, looked < 200_000, Date() < end, !stopped() {
            let folder = queue[i]
            i += 1
            guard seen.insert(folder.path.lowercased()).inserted,
                  let inside = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: [.skipsHiddenFiles]) else { continue }
            for u in inside {
                looked += 1
                let name = u.lastPathComponent, low = Fuzzy.fold(name)
                if name.hasPrefix(".") || low == "desktop.ini" { continue }
                let v = try? u.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey]), dir = v?.isDirectory == true
                if dir, v?.isSymbolicLink != true, !skip.contains(low) { queue.append(u) }
                if places.contains(where: { $0.path == u.path }) { continue }
                if words.allSatisfy({ low.contains($0) }) {
                    let path = Files.windows(u.path)
                    if !hits.contains(where: { $0.1.path == path }) { hits.append(((Fuzzy.score(folded: query, in: low) ?? 0.5) - Double(u.pathComponents.count) * 0.004, FoundFile(path: path, name: name, folder: dir))) }
                }
            }
            if hits.count > 400 { break }
        }
        return hits.sorted { $0.0 > $1.0 }.prefix(most).map(\.1)
    }

    static func windows(_ path: String) -> String {
        var p = path.replacing("/", with: "\\")
        if p.hasPrefix("\\"), p.dropFirst(2).first == ":" { p.removeFirst() }
        return p
    }
    static func short(_ path: String) -> String {
        let home = windows(NSHomeDirectory())
        let folder = path.split(separator: "\\", omittingEmptySubsequences: false).dropLast().joined(separator: "\\")
        return folder.lowercased().hasPrefix(home.lowercased()) ? "~" + folder.dropFirst(home.count) : folder
    }
}
