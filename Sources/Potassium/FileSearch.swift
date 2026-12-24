import AppKit
import CoreServices
import PotassiumCore
import UniformTypeIdentifiers

struct FileHit: Sendable, Equatable {
    let path: String
    let name: String
    let type: String
    let size: Int64?
    let modified: Date?
    let used: Date?
    var isFolder: Bool { type == "public.folder" || type == "public.volume" }
    var id: String { "file:" + path }

    var kind: String {
        if isFolder { return "folder" }
        let ext = (name as NSString).pathExtension.lowercased()
        let t = UTType(type)
        if t?.conforms(to: .spreadsheet) == true { return "spreadsheet" }
        if t?.conforms(to: .presentation) == true { return "presentation" }
        return ext.isEmpty ? (t?.localizedDescription?.lowercased() ?? "file") : ext
    }

    var glyph: Glyph {
        if isFolder { return .folder }
        guard let t = UTType(type) else { return .doc }
        if t.conforms(to: .image) { return .image }
        if t.conforms(to: .audio) { return .music }
        if t.conforms(to: .movie) { return .play }
        if t.conforms(to: .spreadsheet) { return .layout }
        if t.conforms(to: .sourceCode) || t.conforms(to: .script) { return .term }
        if t.conforms(to: .plainText) { return .text }
        return .doc
    }
}

/// Files come from the Spotlight index that macOS already keeps. Nothing is indexed twice.
@MainActor final class FileSearch {
    private let queue = DispatchQueue(label: "potassium.files", qos: .userInitiated)
    private let current = Turn()
    private var turn = 0 { didSet { current.set(turn) } }
    /// Spotlight's index is switched off on some Macs. Looked at again each time file search opens.
    private(set) var noIndex = false

    /// Read from the search queue, so a long look through folders can stop early.
    private final class Turn: @unchecked Sendable {
        private let lock = NSLock()
        private var n = 0
        func set(_ v: Int) { lock.withLock { n = v } }
        func isStill(_ v: Int) -> Bool { lock.withLock { n == v } }
    }

    static let root = Home.testing.map { $0 + "/files" } ?? NSHomeDirectory()

    func cancel() { turn += 1 }

    func checkIndex(_ done: @escaping () -> Void) {
        queue.async {
            // asking by name isn't enough: without an index macos goes looking for names itself, slowly
            let off = Self.run("kMDItemContentTypeTree == \"public.item\"", max: 1).isEmpty
            DispatchQueue.main.async { if self.noIndex != off { self.noIndex = off; done() } }
        }
    }

    /// The slow way, without an index. Partial results come in as they're found.
    func walk(_ text: String, filter: FileFilter, limit: Int, done: @escaping ([FileHit], Bool) -> Void) {
        turn += 1
        let mine = turn, ignored = Store.shared.prefs.ignored, current = current, root = Self.root
        queue.asyncAfter(deadline: .now() + 0.12) {
            guard current.isStill(mine) else { return }
            FileWalk.search(text, filter: filter, ignored: ignored, root: root, limit: limit, going: { current.isStill(mine) }) { hits, last in
                DispatchQueue.main.async { if self.turn == mine { done(hits, last) } }
            }
        }
    }

    func find(_ text: String, filter: FileFilter, limit: Int, done: @escaping ([FileHit]) -> Void) {
        turn += 1
        let mine = turn, ignored = Store.shared.prefs.ignored
        queue.asyncAfter(deadline: .now() + 0.03) {
            guard DispatchQueue.main.sync(execute: { self.turn == mine }) else { return }
            let hits = Self.search(text, filter: filter, ignored: ignored, limit: limit)
            DispatchQueue.main.async { if self.turn == mine { done(hits) } }
        }
    }

    /// Everything inside one folder, for browsing.
    func list(_ folder: String, matching name: String, done: @escaping ([FileHit]) -> Void) {
        turn += 1
        let mine = turn
        queue.async {
            let q = Fuzzy.fold(name)
            let keys: Set<URLResourceKey> = [.contentTypeKey, .fileSizeKey, .contentModificationDateKey, .isDirectoryKey, .isPackageKey]
            let urls = (try? FileManager.default.contentsOfDirectory(at: URL(filePath: folder), includingPropertiesForKeys: Array(keys), options: q.hasPrefix(".") ? [] : .skipsHiddenFiles)) ?? []
            var hits: [(Double, FileHit)] = []
            for u in urls {
                let n = u.lastPathComponent
                let s = q.isEmpty ? 0 : Fuzzy.score(folded: q, in: Fuzzy.fold(n))
                guard let s else { continue }
                let v = try? u.resourceValues(forKeys: keys)
                let plainFolder = v?.isDirectory == true && v?.isPackage != true
                hits.append((s, FileHit(path: u.path(percentEncoded: false).trimmingSuffix("/"), name: n, type: plainFolder ? "public.folder" : v?.contentType?.identifier ?? "public.data",
                                        size: v?.fileSize.map(Int64.init), modified: v?.contentModificationDate, used: nil)))
            }
            let sorted = hits.sorted {
                if $0.0 != $1.0 { return $0.0 > $1.0 }
                if $0.1.isFolder != $1.1.isFolder { return $0.1.isFolder }
                return $0.1.name.localizedStandardCompare($1.1.name) == .orderedAscending
            }.prefix(300).map(\.1)
            DispatchQueue.main.async { if self.turn == mine { done(Array(sorted)) } }
        }
    }

    func recents(limit: Int = 40, done: @escaping ([FileHit]) -> Void) {
        turn += 1
        let mine = turn, ignored = Store.shared.prefs.ignored
        queue.async {
            let hits = Self.recent(days: 21, ignored: ignored).prefix(limit)
            DispatchQueue.main.async { if self.turn == mine { done(Array(hits)) } }
        }
    }

    /// What an app opened lately: recent files whose default app is this one.
    func recents(for app: AppEntry, done: @escaping ([FileHit]) -> Void) {
        turn += 1
        let mine = turn, ignored = Store.shared.prefs.ignored, target = app.path
        queue.async {
            var owner: [String: String?] = [:]
            let hits = Self.recent(days: 90, ignored: ignored).filter { hit in
                let key = hit.type + "." + (hit.name as NSString).pathExtension
                if owner[key] == nil { owner[key] = NSWorkspace.shared.urlForApplication(toOpen: URL(filePath: hit.path))?.path }
                return owner[key]! == target
            }.prefix(30)
            DispatchQueue.main.async { if self.turn == mine { done(Array(hits)) } }
        }
    }

    nonisolated private static func recent(days: Int, ignored: [String]) -> [FileHit] {
        let q = "kMDItemLastUsedDate >= $time.today(-\(days)) && kMDItemContentType != \"com.apple.application-bundle\" && kMDItemContentType != \"public.folder\""
        return run(q, max: 1500).filter { !FileRules.isIgnored($0.path, ignored) }.sorted { ($0.used ?? .distantPast) > ($1.used ?? .distantPast) }
    }

    nonisolated static func search(_ text: String, filter: FileFilter, ignored: [String], limit: Int) -> [FileHit] {
        guard let q = FileRules.spotlight(text, filter: filter) else { return [] }
        let needle = Fuzzy.fold(text).trimmingCharacters(in: .whitespaces), now = Date()
        var ranked: [(score: Double, hit: FileHit)] = []
        for hit in run(q + " && kMDItemContentType != \"com.apple.application-bundle\"", max: 600) where !FileRules.isIgnored(hit.path, ignored) {
            let stem = Fuzzy.fold((hit.name as NSString).deletingPathExtension)
            let age: Double = now.timeIntervalSince(hit.used ?? hit.modified ?? .distantPast) / 86400
            let depth = Double(hit.path.split(separator: "/").count)
            var score: Double = Fuzzy.score(folded: needle, in: stem) ?? 0.4
            score += 0.3 / (1 + Swift.max(0, age) / 14)
            score -= 0.012 * depth
            ranked.append((score, hit))
        }
        ranked.sort { $0.score != $1.score ? $0.score > $1.score : $0.hit.path < $1.hit.path }
        return ranked.prefix(limit).map(\.hit)
    }

    nonisolated private static let gather = DispatchQueue(label: "potassium.gather", qos: .userInitiated)

    nonisolated private static func run(_ query: String, max: Int) -> [FileHit] {
        guard let q = MDQueryCreate(kCFAllocatorDefault, query as CFString, nil, nil) else { return [] }
        MDQuerySetSearchScope(q, [NSHomeDirectory()] as CFArray, 0)
        MDQuerySetMaxCount(q, max)
        // never the synchronous kind: with the index off, that one doesn't come back
        MDQuerySetDispatchQueue(q, gather)
        guard MDQueryExecute(q, 0) else { return [] }
        let start = Date()
        while !MDQueryIsGatheringComplete(q), MDQueryGetResultCount(q) < max, Date().timeIntervalSince(start) < 1.5 { usleep(2000) }
        MDQueryDisableUpdates(q)
        defer { MDQueryStop(q) }
        let names = [kMDItemPath, kMDItemFSName, kMDItemContentType, kMDItemFSSize, kMDItemContentModificationDate, kMDItemLastUsedDate] as CFArray
        var out: [FileHit] = []
        for i in 0..<MDQueryGetResultCount(q) {
            guard let raw = MDQueryGetResultAtIndex(q, i) else { continue }
            let item = Unmanaged<MDItem>.fromOpaque(raw).takeUnretainedValue()
            guard let v = MDItemCopyAttributes(item, names) as? [String: Any], let path = v[kMDItemPath as String] as? String else { continue }
            out.append(FileHit(path: path, name: v[kMDItemFSName as String] as? String ?? (path as NSString).lastPathComponent,
                               type: v[kMDItemContentType as String] as? String ?? "public.data", size: (v[kMDItemFSSize as String] as? NSNumber)?.int64Value,
                               modified: v[kMDItemContentModificationDate as String] as? Date, used: v[kMDItemLastUsedDate as String] as? Date))
        }
        return out
    }
}

extension String {
    func trimmingSuffix(_ s: String) -> String { count > s.count && hasSuffix(s) ? String(dropLast(s.count)) : self }
}
