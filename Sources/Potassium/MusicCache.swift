import CryptoKit
import Foundation

/// Covers and lyrics, kept so a song you've played before shows up at once and offline.
/// The files are named by a fingerprint of the song, so the folder isn't a readable list of what you play.
enum MusicCache {
    private static let folder: URL = {
        let base = ProcessInfo.processInfo.environment["POTASSIUM_TEST"].map { URL(filePath: $0) } ?? URL.cachesDirectory.appending(path: "com.vqol.potassium")
        let u = base.appending(path: "music", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return u
    }()
    private static func file(_ song: String, _ kind: String) -> URL { folder.appending(path: SHA256.hash(data: Data(song.utf8)).prefix(16).map { String(format: "%02x", $0) }.joined() + "." + kind) }

    private static func read(_ u: URL) -> Data? {
        guard let d = try? Data(contentsOf: u) else { return nil }
        // the oldest used go first when it's full
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: u.path)
        return d
    }

    static func cover(_ song: String) -> Data? { read(file(song, "cover")) }
    static func save(cover d: Data, _ song: String) { if d.count < 8_000_000 { try? d.write(to: file(song, "cover"), options: .atomic); trim() } }

    static func lyrics(_ song: String) -> String? {
        let u = file(song, "lrc")
        // "none found" is only believed for a week, as people keep adding them
        if let v = try? u.resourceValues(forKeys: [.fileSizeKey, .contentModificationDateKey]), v.fileSize == 0 {
            return (v.contentModificationDate ?? .distantPast) > Date().addingTimeInterval(-7 * 86400) ? "" : nil
        }
        return read(u).map { String(decoding: $0, as: UTF8.self) }
    }
    static func save(lyrics s: String, _ song: String) { try? Data(s.utf8).write(to: file(song, "lrc"), options: .atomic) }

    static var size: Int { all().reduce(0) { $0 + $1.size } }
    static func clear() { for f in all() { try? FileManager.default.removeItem(at: f.url) } }

    private static func all() -> [(url: URL, size: Int, used: Date)] {
        let keys: [URLResourceKey] = [.fileSizeKey, .contentModificationDateKey]
        return ((try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: keys)) ?? []).filter { ["cover", "lrc"].contains($0.pathExtension) }.compactMap { u in
            (try? u.resourceValues(forKeys: Set(keys))).map { (u, $0.fileSize ?? 0, $0.contentModificationDate ?? .distantPast) }
        }
    }

    /// At most 100 MB.
    private static func trim() {
        var files = all().sorted { $0.used < $1.used }, total = files.reduce(0) { $0 + $1.size }
        while total > 100_000_000, let f = files.first { try? FileManager.default.removeItem(at: f.url); total -= f.size; files.removeFirst() }
    }
}
