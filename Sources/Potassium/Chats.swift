import AppKit
import CoreGraphics
import ImageIO
import Observation
import UniformTypeIdentifiers

/// Your chats, kept in potassium's own folder on this Mac and nowhere else.
@MainActor @Observable final class Chats {
    static let shared = Chats()
    struct Chat: Codable { var id: String, title: String, at: Date, turns: [Asker.Turn], thread: String?, folder: String?, branch: Bool?, model: String?, effort: String? }
    struct Row: Identifiable { let id: String, title: String, at: Date, ai: AIProvider, words: String, thread: String? }

    private(set) var rows: [Row] = []
    @ObservationIgnored private var loaded = false
    @ObservationIgnored private let disk = DispatchQueue(label: "potassium.chats", qos: .utility)
    nonisolated static let folder: URL = make("chats")
    nonisolated static let pics: URL = make("chats/pictures")
    private nonisolated static func make(_ n: String) -> URL {
        let u = Home.folder.appending(path: n, directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: u, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        return u
    }
    private nonisolated static func file(_ id: String) -> URL { folder.appending(path: id + ".json") }
    private static func row(_ c: Chat) -> Row { Row(id: c.id, title: c.title, at: c.at, ai: c.turns.last?.provider ?? .claudeCode, words: c.turns.map { $0.question + " " + $0.answer.prefix(400) }.joined(separator: " "), thread: c.branch == true ? nil : c.thread) }
    /// Claude Code and Codex list these too, so they aren't shown twice.
    var threads: Set<String> { Set(rows.compactMap(\.thread)) }

    /// Read the first time you look for an old chat.
    func load() {
        guard !loaded else { return Sessions.shared.load() }
        loaded = true
        disk.async {
            let files = (try? FileManager.default.contentsOfDirectory(at: Self.folder, includingPropertiesForKeys: nil)) ?? []
            let all = files.filter { $0.pathExtension == "json" }.compactMap { u in (try? Data(contentsOf: u)).flatMap { try? JSONDecoder().decode(Chat.self, from: $0) } }
            // pictures left behind by chats that weren't kept
            let used = Set(all.flatMap { $0.turns.flatMap(\.pictures) })
            for p in (try? FileManager.default.contentsOfDirectory(at: Self.pics, includingPropertiesForKeys: [.creationDateKey])) ?? [] where !used.contains(p.lastPathComponent) {
                if let d = try? p.resourceValues(forKeys: [.creationDateKey]).creationDate, d < Date().addingTimeInterval(-86400) { try? FileManager.default.removeItem(at: p) }
            }
            DispatchQueue.main.async {
                let new = Set(self.rows.map(\.id))
                self.rows = (self.rows + all.filter { !new.contains($0.id) }.map(Self.row)).sorted { $0.at > $1.at }
                Launcher.shared.chatsChanged()
                Sessions.shared.load()
            }
        }
    }

    func keep(_ c: Chat) {
        guard Store.shared.prefs.aiSave else { return }
        rows.removeAll { $0.id == c.id }
        rows.insert(Self.row(c), at: 0)
        Launcher.shared.chatsChanged()
        disk.async {
            guard let d = try? JSONEncoder().encode(c) else { return }
            try? d.write(to: Self.file(c.id), options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.file(c.id).path)
        }
    }

    func read(_ id: String) -> Chat? { disk.sync { (try? Data(contentsOf: Self.file(id))).flatMap { try? JSONDecoder().decode(Chat.self, from: $0) } } }

    func delete(_ id: String) {
        guard let c = read(id) else { return }
        rows.removeAll { $0.id == id }
        disk.async {
            for p in c.turns.flatMap(\.pictures) { try? FileManager.default.removeItem(at: Self.pics.appending(path: p)) }
            try? FileManager.default.removeItem(at: Self.file(id))
        }
        Asker.drop(id)
    }

    func deleteAll() {
        Asker.dropAll()
        rows = []
        loaded = true
        disk.async {
            for f in [Self.folder, Self.pics] { for u in (try? FileManager.default.contentsOfDirectory(at: f, includingPropertiesForKeys: nil)) ?? [] where ["json", "png", "jpg"].contains(u.pathExtension) { try? FileManager.default.removeItem(at: u) } }
        }
    }
}

/// Drag over anything on the screen and it lands in the chat.
@MainActor enum Snap {
    static func start() {
        Task {
            await AIModels.shared.load()
            if let why = AIModels.shared.blind { return HUD.show(why, bad: true) }
            guard Home.testing == nil else { return }
            guard CGPreflightScreenCaptureAccess() else {
                CGRequestScreenCaptureAccess()
                return HUD.show("allow screen recording for potassium, then snap again", bad: true)
            }
            let inChat = LauncherWindow.shared.isOpen && Launcher.shared.isChat
            LauncherWindow.shared.hide()
            try? await Task.sleep(for: .milliseconds(180))
            let raw = Home.folder.appending(path: "snap-\(UUID().uuidString).png")
            defer { try? FileManager.default.removeItem(at: raw) }
            _ = await Task.detached { Shell.run("/usr/sbin/screencapture", ["-i", "-x", raw.path], limit: 120) }.value
            guard FileManager.default.fileExists(atPath: raw.path) else { if inChat { LauncherWindow.shared.show(.ai("")) }; return }
            await take(raw)
        }
    }

    static func take(_ raw: URL) async {
        guard let name = await Task.detached(operation: { shrink(raw) }).value else { return HUD.show("that picture didn’t work", bad: true) }
        Asker.settle()
        LauncherWindow.shared.show(.ai(""))
        Asker.shared.attach(name)
        Feedback.done()
        if Store.shared.prefs.aiSnapSend { Asker.shared.ask("") }
    }

    /// Small enough for every ai to accept, and still sharp enough to read.
    private nonisolated static func shrink(_ u: URL) -> String? {
        guard let s = CGImageSourceCreateWithURL(u as CFURL, nil), let i = CGImageSourceCreateThumbnailAtIndex(s, 0, [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceThumbnailMaxPixelSize: 1800, kCGImageSourceCreateThumbnailWithTransform: true] as CFDictionary) else { return nil }
        func write(_ type: UTType, _ ext: String) -> URL? {
            let to = Chats.pics.appending(path: UUID().uuidString + "." + ext)
            guard let d = CGImageDestinationCreateWithURL(to as CFURL, type.identifier as CFString, 1, nil) else { return nil }
            CGImageDestinationAddImage(d, i, [kCGImageDestinationLossyCompressionQuality: 0.85] as CFDictionary)
            return CGImageDestinationFinalize(d) ? to : nil
        }
        guard let png = write(.png, "png") else { return nil }
        if ((try? png.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0) < 2_500_000 { return png.lastPathComponent }
        try? FileManager.default.removeItem(at: png)
        return write(.jpeg, "jpg")?.lastPathComponent
    }
}
