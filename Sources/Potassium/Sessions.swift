import Foundation
import Observation
import os

/// Sessions you've had in Claude Code, the Claude app and Codex, read from where they keep them on this Mac.
/// Only ever read: carrying one on makes a branch, so the original stays as it was.
@MainActor @Observable final class Sessions {
    static let shared = Sessions()
    struct Row: Identifiable, Sendable {
        let id: String, title: String, at: Date, codex: Bool, app: Bool, folder: String, path: String, archived: Bool
        var place: String { folder.isEmpty ? "" : (folder as NSString).lastPathComponent }
        var from: String { codex ? "codex" : app ? "claude app" : "claude code" }
    }
    struct Past: Sendable { var turns: [Asker.Turn], folder: String?, more: Bool }

    private(set) var rows: [Row] = []
    private(set) var looking = false
    @ObservationIgnored private var looked = Date.distantPast
    @ObservationIgnored private var claude: [Row] = []
    @ObservationIgnored private var codex: [Row] = []

    /// Looked up each time you open your chats.
    func load() {
        guard !looking, Date().timeIntervalSince(looked) > 4 else { return }
        looking = true
        let began = Date()
        Task {
            async let a = Task.detached(priority: .userInitiated) { Self.findClaude() }.value
            async let b = Task.detached(priority: .userInitiated) { await Self.findCodex() }.value
            claude = await a
            show()
            // if codex didn't answer, what it said last time still stands
            if let b = await b { codex = b }
            looking = false
            looked = Date()
            Logger(subsystem: "com.vqol.potassium", category: "ai").notice("found \(self.claude.count, privacy: .public) claude and \(self.codex.count, privacy: .public) codex sessions in \(Date().timeIntervalSince(began), format: .fixed(precision: 2), privacy: .public)s")
            show()
        }
    }
    private func show() { let ours = Chats.shared.threads; rows = (claude + codex).filter { !ours.contains($0.id) }.sorted { $0.at > $1.at }; Launcher.shared.chatsChanged() }

    // MARK: claude

    private nonisolated static let home = Home.testing.map { URL(filePath: $0).appending(path: "claude") }
    private nonisolated static var projects: URL { home ?? URL.homeDirectory.appending(path: ".claude/projects") }
    private nonisolated static var desk: URL { home?.appending(path: "app") ?? URL.applicationSupportDirectory.appending(path: "Claude/claude-code-sessions") }

    private nonisolated static func json(_ s: Substring) -> [String: Any]? { (try? JSONSerialization.jsonObject(with: Data(s.utf8))) as? [String: Any] }

    /// One end of a file. Some of these are over a hundred megabytes.
    private nonisolated static func part(_ path: String, last: Bool, _ n: Int) -> (text: String, whole: Bool) {
        guard let h = FileHandle(forReadingAtPath: path) else { return ("", true) }
        defer { try? h.close() }
        let size = Int((try? h.seekToEnd()) ?? 0)
        try? h.seek(toOffset: UInt64(last ? max(0, size - n) : 0))
        return (String(decoding: (try? h.read(upToCount: n)) ?? Data(), as: UTF8.self), size <= n)
    }

    private struct Desk { let title: String, archived: Bool, at: Date?, folder: String }

    private nonisolated static func findClaude() -> [Row] {
        let fm = FileManager.default
        // the claude app keeps the names; claude code keeps the words
        var known: [String: Desk] = [:]
        for case let u as URL in fm.enumerator(at: desk.resolvingSymlinksInPath(), includingPropertiesForKeys: nil) ?? .init() where u.lastPathComponent.hasPrefix("local_") && u.pathExtension == "json" {
            guard let d = try? Data(contentsOf: u), let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let id = j["cliSessionId"] as? String else { continue }
            known[id] = Desk(title: j["title"] as? String ?? "", archived: j["isArchived"] as? Bool ?? false, at: (j["lastActivityAt"] as? Double).map { Date(timeIntervalSince1970: $0 / 1000) }, folder: j["cwd"] as? String ?? "")
        }
        var out: [Row] = []
        for dir in (try? fm.contentsOfDirectory(at: projects.resolvingSymlinksInPath(), includingPropertiesForKeys: nil)) ?? [] {
            for u in (try? fm.contentsOfDirectory(at: dir.resolvingSymlinksInPath(), includingPropertiesForKeys: [.contentModificationDateKey])) ?? [] where u.pathExtension == "jsonl" {
                let id = u.deletingPathExtension().lastPathComponent, d = known[id]
                var title = d?.title ?? "", folder = d?.folder ?? ""
                if title.isEmpty || folder.isEmpty {
                    let head = part(u.path, last: false, 200_000).text
                    // one-off questions other programs asked aren't sessions of yours
                    if d == nil, head.contains("\"entrypoint\":\"sdk") { continue }
                    let lines = head.split(separator: "\n")
                    if folder.isEmpty { folder = lines.lazy.filter { $0.contains("\"cwd\":") }.compactMap { json($0)?["cwd"] as? String }.first ?? "" }
                    if title.isEmpty {
                        for l in part(u.path, last: true, 200_000).text.split(separator: "\n").reversed() where l.contains("\"type\":\"custom-title\"") || l.contains("\"type\":\"ai-title\"") {
                            let j = json(l)
                            if let t = j?["customTitle"] as? String ?? j?["aiTitle"] as? String { title = t; break }
                        }
                    }
                    if title.isEmpty { title = lines.lazy.filter { $0.contains("\"type\":\"user\"") }.compactMap { json($0).flatMap(said) }.first ?? "" }
                }
                guard !title.isEmpty else { continue }
                let at = d?.at ?? (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                out.append(Row(id: id, title: String(title.replacing("\n", with: " ").prefix(160)), at: at, codex: false, app: d != nil, folder: folder, path: u.path, archived: d?.archived ?? false))
            }
        }
        return out
    }

    /// What you typed, without what the app slips in around it.
    private nonisolated static func said(_ j: [String: Any]) -> String? {
        guard j["type"] as? String == "user", j["isMeta"] as? Bool != true, j["isSidechain"] as? Bool != true, j["isCompactSummary"] as? Bool != true else { return nil }
        let c = (j["message"] as? [String: Any])?["content"]
        let blocks = c as? [[String: Any]] ?? []
        if blocks.contains(where: { $0["type"] as? String == "tool_result" }) { return nil }
        let t = clean(c as? String ?? blocks.compactMap { $0["text"] as? String }.joined(separator: "\n\n"))
        if t.isEmpty { return blocks.contains { $0["type"] as? String == "image" } ? "(a picture)" : nil }
        return t
    }
    private nonisolated static func clean(_ s: String) -> String {
        let t = s.replacing(/<system-reminder>[\s\S]*?<\/system-reminder>/, with: "").trimmingCharacters(in: .whitespacesAndNewlines)
        return ["<command-", "<local-command", "<task-notification", "<bash-", "<artifact-content", "<ci-monitor", "<side-sessions"].contains { t.hasPrefix($0) } ? "" : t
    }

    /// Claude Code only finds a session from the folder it was in.
    private nonisolated static func home(of path: String, _ folders: [String]) -> String? {
        let name = URL(filePath: path).deletingLastPathComponent().lastPathComponent
        var dir: ObjCBool = false
        return folders.first { f in
            String(f.map { $0.isASCII && ($0.isLetter || $0.isNumber) ? $0 : "-" }) == name && FileManager.default.fileExists(atPath: f, isDirectory: &dir) && dir.boolValue
        }
    }

    private nonisolated static let kept = 20

    private nonisolated static func readClaude(_ r: Row) -> Past {
        let (text, whole) = part(r.path, last: true, 16_000_000)
        var turns: [Asker.Turn] = [], folders = [r.folder], dropped = false
        let iso = Date.ISO8601FormatStyle(includingFractionalSeconds: true)
        func begin(_ q: String, _ at: Any?) {
            turns.append(.init(question: q, provider: .claudeCode, at: (at as? String).flatMap { try? iso.parse($0) }, state: .done))
            if turns.count > kept { turns.removeFirst(); dropped = true }
        }
        for l in text.split(separator: "\n").dropFirst(whole ? 0 : 1) {
            guard l.utf8.count < 6_000_000, l.contains("\"type\":\"user\"") || l.contains("\"type\":\"assistant\"") || l.contains("\"queued_command\""), let j = json(l) else { continue }
            if let f = j["cwd"] as? String, folders.last != f { folders.append(f) }
            if let q = said(j) { begin(q, j["timestamp"]); continue }
            if let a = j["attachment"] as? [String: Any], a["type"] as? String == "queued_command", let q = a["prompt"] as? String, a["commandMode"] as? String ?? "prompt" == "prompt" { let q = clean(q); if !q.isEmpty { begin(q, j["timestamp"]) }; continue }
            guard j["type"] as? String == "assistant", j["isSidechain"] as? Bool != true, !turns.isEmpty, let m = j["message"] as? [String: Any] else { continue }
            let i = turns.count - 1
            if let n = m["model"] as? String, n != "<synthetic>" { turns[i].model = n }
            for b in m["content"] as? [[String: Any]] ?? [] {
                if b["type"] as? String == "text", let s = b["text"] as? String, !s.isEmpty { turns[i].answer += (turns[i].answer.isEmpty ? "" : "\n\n") + s }
                if b["type"] as? String == "tool_use" { turns[i].steps.append(Agents.doing(b["name"] as? String ?? "", b["input"] as? [String: Any] ?? [:])) }
            }
        }
        return Past(turns: turns, folder: home(of: r.path, folders.reversed()), more: dropped || !whole)
    }

    // MARK: codex

    private nonisolated static func findCodex() async -> [Row]? {
        guard let r = try? await Agents.codexAsk("thread/list", ["limit": 100, "sortKey": "updated_at"]), let all = r["data"] as? [[String: Any]] else { return nil }
        // while testing, only the ones potassium made itself
        return all.filter { ($0["originator"] as? String == "potassium") == (Home.testing != nil) }.compactMap { t in
            guard let id = t["id"] as? String, let at = (t["updatedAt"] as? Double) else { return nil }
            let title = (t["name"] as? String ?? t["preview"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines).replacing("\n", with: " ")
            return title.isEmpty ? nil : Row(id: id, title: String(title.prefix(160)), at: Date(timeIntervalSince1970: at), codex: true, app: true, folder: t["cwd"] as? String ?? "", path: t["path"] as? String ?? "", archived: false)
        }
    }

    private nonisolated static func readCodex(_ r: Row) async throws -> Past {
        let got = try await Agents.codexAsk("thread/turns/list", ["threadId": r.id, "limit": kept, "sortDirection": "desc", "itemsView": "full"])
        var turns: [Asker.Turn] = []
        for t in (got["data"] as? [[String: Any]] ?? []).reversed() {
            for i in t["items"] as? [[String: Any]] ?? [] {
                if i["type"] as? String == "userMessage" {
                    let q = (i["content"] as? [[String: Any]] ?? []).compactMap { $0["text"] as? String }.joined(separator: "\n\n").trimmingCharacters(in: .whitespacesAndNewlines)
                    turns.append(.init(question: q.isEmpty ? "(a picture)" : q, provider: .codex, at: (t["startedAt"] as? Double).map { Date(timeIntervalSince1970: $0) }, state: .done))
                    continue
                }
                guard !turns.isEmpty else { continue }
                let n = turns.count - 1
                if i["type"] as? String == "agentMessage", let s = i["text"] as? String, !s.isEmpty { turns[n].answer += (turns[n].answer.isEmpty ? "" : "\n\n") + s }
                turns[n].steps += Agents.did(i)
            }
        }
        var dir: ObjCBool = false
        let there = FileManager.default.fileExists(atPath: r.folder, isDirectory: &dir) && dir.boolValue
        return Past(turns: turns, folder: there ? r.folder : nil, more: got["nextCursor"] is String)
    }

    nonisolated static func read(_ r: Row) async throws -> Past {
        r.codex ? try await readCodex(r) : await Task.detached(priority: .userInitiated) { readClaude(r) }.value
    }
}
