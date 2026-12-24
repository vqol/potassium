import Foundation
import PotassiumCore
import UniformTypeIdentifiers

/// For Macs with Spotlight's index switched off: looks through the folders themselves.
/// Runs only while you're searching files, keeps nothing, and stops when you type again.
enum FileWalk {
    static let limit = 8.0
    private static let plain: Set<String> = ["txt", "md", "markdown", "csv", "tsv", "json", "xml", "yml", "yaml", "toml", "ini", "conf", "log", "html", "css", "js", "ts", "tsx", "jsx", "swift", "py", "rb", "go", "rs", "c", "h", "cpp", "m", "java", "kt", "lua", "luau", "sh", "zsh", "sql", "tex", "rtf", "srt", "lrc"]

    /// Calls `more` a few times a second with the best so far, and once at the end.
    static func search(_ text: String, filter: FileFilter, ignored: [String], root: String, limit count: Int, going: () -> Bool, more: ([FileHit], Bool) -> Void) {
        let needle = Fuzzy.fold(text).trimmingCharacters(in: .whitespaces)
        let words = needle.split(separator: " ").map(String.init)
        guard !words.isEmpty, let base = strdup(root) else { return more([], true) }
        defer { free(base) }
        var roots: [UnsafeMutablePointer<CChar>?] = [base, nil]
        guard let tree = fts_open(&roots, FTS_PHYSICAL | FTS_NOCHDIR | FTS_NOSTAT | FTS_XDEV, nil) else { return more([], true) }
        defer { fts_close(tree) }

        let names = Set(ignored.filter { !$0.contains("/") }), paths = Set(ignored.filter { $0.contains("/") }.map { FileRules.full($0).trimmingSuffix("/") })
        let hidden = needle.hasPrefix("."), start = Date()
        var best: [(score: Double, hit: FileHit)] = [], told = start, seen = 0, dirty = false

        func tell(_ done: Bool) {
            best.sort { $0.score != $1.score ? $0.score > $1.score : $0.hit.path < $1.hit.path }
            if best.count > 400 { best.removeLast(best.count - 400) }
            more(best.prefix(count).map(\.hit), done)
            told = Date()
            dirty = false
        }

        while let e = fts_read(tree) {
            seen += 1
            if seen & 1023 == 0 {
                guard going() else { return }
                let now = Date()
                if now.timeIntervalSince(start) > limit { break }
                if dirty, now.timeIntervalSince(told) > 0.25 { tell(false) }
            }
            let info = Int32(e.pointee.fts_info)
            if info == FTS_DP || e.pointee.fts_level == 0 { continue }
            let name = String(cString: UnsafeRawPointer(e).advanced(by: MemoryLayout<FTSENT>.offset(of: \.fts_name)!).assumingMemoryBound(to: CChar.self))
            let folder = info == FTS_D, ext = (name as NSString).pathExtension.lowercased()
            if name.hasPrefix("."), !hidden { if folder { fts_set(tree, e, FTS_SKIP) }; continue }
            if names.contains(name) { if folder { fts_set(tree, e, FTS_SKIP) }; continue }
            let package = folder && !ext.isEmpty && UTType(filenameExtension: ext, conformingTo: .package) != nil
            if folder {
                if !paths.isEmpty, paths.contains(String(cString: e.pointee.fts_path)) { fts_set(tree, e, FTS_SKIP); continue }
                if package { fts_set(tree, e, FTS_SKIP); if ext == "app" { continue } }
            } else if info == FTS_DNR || info == FTS_ERR { continue }

            var score = 0.0
            if filter == .contents {
                guard !folder, plain.contains(ext), holds(String(cString: e.pointee.fts_path), words) else { continue }
                score = 0.6
            } else {
                // cheap check first: most names stop here
                let low = Fuzzy.fold(name)
                guard words.allSatisfy(low.contains) else { continue }
                score = Fuzzy.score(folded: needle, in: Fuzzy.fold((name as NSString).deletingPathExtension)) ?? 0.4
            }
            let path = String(cString: e.pointee.fts_path)
            let type = folder && !package ? "public.folder" : UTType(filenameExtension: ext)?.identifier ?? "public.data"
            guard fits(type, filter) else { continue }
            var st = stat()
            guard lstat(path, &st) == 0 else { continue }
            let changed = Date(timeIntervalSince1970: Double(st.st_mtimespec.tv_sec))
            score += 0.3 / (1 + max(0, start.timeIntervalSince(changed)) / 86400 / 14)
            score -= 0.012 * Double(path.split(separator: "/").count)
            best.append((score, FileHit(path: path, name: name, type: type, size: folder ? nil : Int64(st.st_size), modified: changed, used: nil)))
            dirty = true
        }
        if going() { tell(true) }
    }

    private static func fits(_ type: String, _ filter: FileFilter) -> Bool {
        let t = UTType(type)
        return switch filter {
        case .names, .contents: true
        case .folders: type == "public.folder"
        case .documents: t.map { $0.conforms(to: .compositeContent) || $0.conforms(to: .text) || $0.conforms(to: .spreadsheet) || $0.conforms(to: .presentation) } ?? false
        case .images: t?.conforms(to: .image) ?? false
        case .videos: t?.conforms(to: .movie) ?? false
        }
    }

    /// Every word somewhere in the file, whatever the case. Skips big files and ones that live only in iCloud.
    private static func holds(_ path: String, _ words: [String]) -> Bool {
        var st = stat()
        guard lstat(path, &st) == 0, st.st_size > 0, st.st_size < 2_000_000, st.st_flags & UInt32(SF_DATALESS) == 0,
              let d = try? Data(contentsOf: URL(filePath: path), options: .mappedIfSafe) else { return false }
        let s = String(decoding: d, as: UTF8.self)
        return words.allSatisfy { s.range(of: $0, options: [.caseInsensitive, .diacriticInsensitive]) != nil }
    }
}
