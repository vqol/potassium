import AppKit
import Observation
import QuartzCore
import os
import Security
import SwiftUI

/// Ask a question from the launcher. It goes straight to whoever you picked, and nowhere else.
/// Keys live in your Keychain.
enum AIProvider: Int, CaseIterable, Codable {
    case claudeCode = 0, codex = 6, anthropic = 1, openai = 2, gemini = 3, server = 4, ollama = 5

    var name: String {
        switch self {
        case .claudeCode: "claude code"
        case .codex: "codex"
        case .anthropic: "anthropic"
        case .openai: "openai"
        case .gemini: "google gemini"
        case .server: "openrouter or your server"
        case .ollama: "ollama"
        }
    }
    var logo: String {
        switch self {
        case .claudeCode: "claude"
        case .codex, .openai: "openai"
        case .anthropic: "anthropic"
        case .gemini: "googlegemini"
        case .server: "openrouter"
        case .ollama: "ollama"
        }
    }
    /// An app on this Mac that can do things, not just answer.
    var works: Bool { self == .claudeCode || self == .codex }
    var wantsKey: Bool { !works && self != .ollama }
    var address: String {
        switch self {
        case .claudeCode, .codex: ""
        case .anthropic: "https://api.anthropic.com/v1"
        case .openai: "https://api.openai.com/v1"
        case .gemini: "https://generativelanguage.googleapis.com/v1beta/openai"
        case .server: "https://openrouter.ai/api/v1"
        case .ollama: "http://localhost:11434/v1"
        }
    }
}

enum Keys {
    private static func query(_ p: AIProvider) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: Home.testing == nil ? "com.vqol.potassium.ai" : "com.vqol.potassium.ai.test", kSecAttrAccount as String: p.name]
    }
    static func get(_ p: AIProvider) -> String? {
        var q = query(p), out: CFTypeRef?
        q[kSecReturnData as String] = true
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func has(_ p: AIProvider) -> Bool { SecItemCopyMatching(query(p) as CFDictionary, nil) == errSecSuccess }
    static func set(_ p: AIProvider, _ key: String) {
        SecItemDelete(query(p) as CFDictionary)
        guard !key.isEmpty else { return }
        var q = query(p)
        q[kSecValueData as String] = Data(key.utf8)
        SecItemAdd(q as CFDictionary, nil)
    }
}

/// The chat on screen, and any others still being answered.
@MainActor @Observable final class Talks {
    static let shared = Talks()
    fileprivate(set) var now: Asker = .init()
    private init() {}
    fileprivate(set) var going: [Asker] = []
    func asks(_ id: String) -> Bool { Asks.shared.all.contains { $0.chat.chat == id } }
    func busy(_ id: String) -> Bool { (going + [now]).contains { $0.chat == id && $0.busy } }
}

/// One chat. It carries on by itself while you're looking at another.
@MainActor @Observable final class Asker {
    static var shared: Asker { Talks.shared.now }

    struct Turn: Identifiable, Codable {
        enum State: String, Codable { case waiting, writing, done, stopped, failed }
        var id = UUID()
        let question: String
        let provider: AIProvider
        var at: Date? = Date()
        var pictures: [String] = []
        var answer = ""
        var state = State.waiting
        var model = ""
        var fix: Problem.Fix?
        /// What it did along the way, like running a command.
        var steps: [String] = []
    }
    private(set) var turns: [Turn] = []
    /// Pictures waiting to go with your next question.
    private(set) var pictures: [String] = []
    /// Both last for one chat, as they use a lot more of your limit.
    var deep = false
    var team = false
    @ObservationIgnored private(set) var chat = UUID().uuidString
    /// Said while it was still answering, sent one after another.
    struct Next: Identifiable { let id = UUID(); let question: String, pictures: [String], who: Who }
    struct Who { let provider: AIProvider, model: String, effort: String, sees: Bool }
    private(set) var next: [Next] = []
    /// Where it works, if that isn't the usual place.
    private(set) var folder: String?
    /// A session from somewhere else, until you say something and it becomes a chat of its own.
    private(set) var source: Sessions.Row?
    private(set) var loading = false
    private(set) var more = false
    @ObservationIgnored private var branch = false
    /// Deleted, so nothing it still does may bring it back.
    @ObservationIgnored private var gone = false
    @ObservationIgnored private var name: String?
    /// The model this chat last used, so coming back to it brings that back too.
    @ObservationIgnored private var picked: (model: String, effort: String)?
    @ObservationIgnored private var task: Task<Void, Never>?
    @ObservationIgnored private var pour: Task<Void, Never>?
    @ObservationIgnored private var ink: [Character] = []
    @ObservationIgnored private var shown = 0
    /// Claude Code and Codex keep the thread themselves; this is their name for it.
    @ObservationIgnored private var thread: String?
    @ObservationIgnored private(set) var used = Date.distantPast
    private static let log = Logger(subsystem: "com.vqol.potassium", category: "ai")

    private var prefs: Prefs { Store.shared.prefs }
    var provider: AIProvider { AIProvider(rawValue: prefs.ai) ?? .claudeCode }
    var busy: Bool { turns.last.map { $0.state == .waiting || $0.state == .writing } ?? false }
    var answer: String { turns.last { !$0.answer.isEmpty && $0.state != .failed }?.answer ?? "" }
    var title: String { name ?? turns.first.map { $0.question.replacing("\n", with: " ") } ?? "new chat" }
    /// The effort in use, if this model has that one.
    var effort: String { AIModels.shared.current?.efforts.contains(prefs.aiEffort) == true ? prefs.aiEffort : "" }

    /// The ones that are set up, plus the one you're on.
    static var ready: [AIProvider] { AIProvider.allCases.filter { $0 == shared.provider || $0 == .ollama || ($0 == .claudeCode ? claude != nil : $0 == .codex ? codex != nil : Keys.has($0)) } }
    func use(_ p: AIProvider) {
        guard p != provider else { return }
        Store.shared.change { $0.ai = p.rawValue; $0.aiModel = ""; $0.aiEffort = "" }
        if p != .claudeCode { deep = false; team = false }
        Task { await AIModels.shared.load() }
    }

    /// Puts another chat on screen. The one before keeps going if it was in the middle of something.
    private static func swap(_ a: Asker) {
        let t = Talks.shared, old = t.now
        guard a !== old else { return }
        t.going.removeAll { $0 === a || !$0.busy }
        if old.busy { t.going.append(old) }
        t.now = a
        Asks.shared.place()
    }
    static func fresh() { swap(Asker()) }
    func bring() { Self.swap(self) }
    func refused(_ a: Ask) {
        guard let t = turns.last else { return }
        edit(t.id) { t in
            if a.steps.isEmpty { t.steps.append("not allowed: " + a.title) }
            for s in a.steps { if let i = t.steps.lastIndex(of: s) { t.steps[i] = Agents.didnt(s) } else { t.steps.append(Agents.didnt(s)) } }
        }
    }
    /// A new chat, if the last one is from a while ago.
    static func settle() { if Date().timeIntervalSince(shared.used) > 900, !shared.busy { fresh() } }

    static func open(_ id: String) {
        guard id != shared.chat else { return }
        let a: Asker
        if let on = Talks.shared.going.first(where: { $0.chat == id }) { a = on } else {
            guard let c = Chats.shared.read(id) else { return HUD.show("that chat isn’t there any more", bad: true) }
            a = Asker()
            a.fill(c)
        }
        swap(a)
        // carry on with whoever it was with, if they're still set up
        if let p = a.turns.last?.provider, ready.contains(p) {
            a.use(p)
            if let k = a.picked { Store.shared.change { $0.aiModel = k.model; $0.aiEffort = k.effort } }
        }
    }

    /// One you had in Claude Code, the Claude app or Codex.
    static func open(_ r: Sessions.Row) {
        if shared.source?.id == r.id { return }
        let a = Asker()
        a.source = r
        a.name = r.title
        a.loading = true
        a.used = Date()
        swap(a)
        a.use(r.codex ? .codex : .claudeCode)
        a.task = Task {
            do {
                let p = try await Sessions.read(r)
                guard !Task.isCancelled else { return }
                a.turns = p.turns
                a.more = p.more
                a.folder = p.folder
                // if its folder has gone, it's told what was said instead
                a.thread = p.folder == nil ? nil : r.id
                a.branch = a.thread != nil
            } catch { HUD.show((error as? Problem)?.text ?? "couldn’t read that session", bad: true) }
            a.loading = false
        }
    }

    static func drop(_ id: String) {
        for a in Talks.shared.going where a.chat == id { a.next = []; a.gone = true; a.stop() }
        Talks.shared.going.removeAll { $0.chat == id }
        if shared.chat == id { shared.next = []; shared.gone = true; shared.stop(); fresh() }
    }
    static func dropAll() {
        for a in Talks.shared.going + [shared] { a.next = []; a.gone = true; a.stop() }
        Talks.shared.going = []
        fresh()
    }

    private func fill(_ c: Chats.Chat) {
        chat = c.id
        thread = c.thread
        branch = c.branch ?? false
        folder = c.folder
        name = c.title
        picked = c.model.map { ($0, c.effort ?? "") }
        turns = c.turns.map { t in var t = t; if t.state == .waiting || t.state == .writing { t.state = .stopped }; return t }
        used = Date()
    }

    func attach(_ name: String) { pictures = pictures.suffix(4) + [name] }
    func detach(_ name: String) { pictures.removeAll { $0 == name } }

    private func save() {
        guard !turns.isEmpty, !gone else { return }
        Chats.shared.keep(.init(id: chat, title: title, at: Date(), turns: turns, thread: thread, folder: folder, branch: branch, model: picked?.model, effort: picked?.effort))
    }

    struct Past: Sendable { let question: String, pictures: [String], answer: String }
    struct Order: Sendable {
        var question: String, pictures: [String], before: [Past], thread: String?, branch: Bool
        let provider: AIProvider, model: String, effort: String, server: String
        let deep: Bool, team: Bool, tools: Bool, folder: URL
    }

    func ask(_ text: String) {
        if !pictures.isEmpty, let why = AIModels.shared.blind { return HUD.show(why, bad: true) }
        let q = text.isEmpty && !pictures.isEmpty ? "what’s in this picture?" : text
        guard !q.isEmpty else { return }
        if loading { return HUD.show("still opening this one", bad: true) }
        let with = pictures
        pictures = []
        if busy { next.append(Next(question: q, pictures: with, who: who)) } else { send(q, with, who) }
    }
    func unqueue(_ id: UUID) { next.removeAll { $0.id == id } }
    private var who: Who { Who(provider: provider, model: prefs.aiModel, effort: effort, sees: AIModels.shared.blind == nil) }

    private func send(_ q: String, _ with: [String], _ who: Who) {
        stop()
        used = Date()
        source = nil
        picked = (who.model, who.effort)
        let p = who.provider
        // another ai doesn't know this one's thread
        if let was = turns.last?.provider, was != p { thread = nil; branch = false }
        let sees = who.sees
        let before = turns.filter { !$0.answer.isEmpty && $0.state != .failed }.suffix(20).map { Past(question: $0.question, pictures: sees ? $0.pictures : [], answer: $0.answer) }
        let order = Order(question: q, pictures: with, before: before, thread: thread, branch: branch, provider: p, model: who.model, effort: who.effort, server: prefs.aiServer,
                          deep: deep && p == .claudeCode, team: team && p == .claudeCode && prefs.aiTools, tools: prefs.aiTools, folder: folder.map { URL(filePath: $0, directoryHint: .isDirectory) } ?? Self.workplace)
        let t = Turn(question: q, provider: p, pictures: with), id = t.id, mine = chat
        turns.append(t)
        save()
        ink = []
        shown = 0
        let began = Date()
        task = Task {
            do {
                for try await piece in Self.stream(order) {
                    guard chat == mine else { return }
                    switch piece {
                    case .text(let s): flow(s, id)
                    case .gap: if !ink.isEmpty { flow("\n\n", id) }
                    case .model(let m): edit(id) { $0.model = m }
                    case .thread(let s): thread = s; branch = false
                    case .ask(let a): Asks.shared.add(a, self)
                    case .unask(let a): Asks.shared.drop(a)
                    case .step(let s): edit(id) { if $0.steps.last != s, !(s.hasPrefix("didn’t ") || s.hasPrefix("not allowed: ")) || !$0.steps.contains(s) { $0.steps.append(s) } }
                    }
                }
                guard !Task.isCancelled else { return }
                // let the last of it flow in
                await pour?.value
                guard !Task.isCancelled else { return }
                let text = String(ink).trimmingCharacters(in: .whitespacesAndNewlines)
                if text.isEmpty { throw Problem(text: "it sent nothing back.", code: "empty") }
                edit(id) { $0.answer = text; $0.state = .done }
                Self.log.notice("\(p.name, privacy: .public) answered in \(Date().timeIntervalSince(began), format: .fixed(precision: 1), privacy: .public)s")
                Feedback.done()
            } catch {
                guard !Task.isCancelled else { return }
                pour?.cancel()
                let e = Problem.from(error, p)
                // the reason, but never the question or a key
                Self.log.error("\(p.name, privacy: .public) failed after \(Date().timeIntervalSince(began), format: .fixed(precision: 1), privacy: .public)s: \(e.code, privacy: .public)")
                edit(id) { $0.answer = e.text; $0.state = .failed; $0.fix = e.fix }
                Feedback.no()
            }
            used = Date()
            task = nil
            Asks.shared.drop(self)
            save()
            let ok = turns.last?.state == .done
            if ok, !next.isEmpty { let n = next.removeFirst(); return send(n.question, n.pictures, n.who) }
            Talks.shared.going.removeAll { $0 === self }
            Launcher.shared.chatsChanged()
        }
    }

    /// Answers arrive in lumps. This lets them out evenly: faster when there's a lot waiting, never far behind.
    private func flow(_ s: String, _ id: UUID) {
        ink += Array(s)
        guard pour == nil else { return }
        pour = Task {
            defer { pour = nil }
            var owed = 0.0, last = CACurrentMediaTime()
            while shown < ink.count {
                // nobody's watching, so don't bother
                let seen = LauncherWindow.shared.isOpen && !Motion.off && Asker.shared === self
                let now = CACurrentMediaTime(), left = Double(ink.count - shown)
                owed += max(left / 0.55, 70) * min(now - last, 0.1)
                last = now
                let n = seen ? min(Int(owed), ink.count - shown) : ink.count - shown
                if n > 0 {
                    owed -= Double(n)
                    let more = String(ink[shown..<shown + n])
                    shown += n
                    edit(id) { $0.answer += more; $0.state = .writing }
                }
                // a long answer takes longer to lay out, so it's drawn less often
                do { try await Task.sleep(for: .milliseconds(shown > 6000 ? 70 : 24)) } catch { return }
            }
        }
    }

    func again() {
        guard let t = turns.last, !busy, !loading else { return Feedback.no() }
        turns.removeLast()
        // its thread already has the first answer in it, so start from what's on screen
        thread = nil
        branch = false
        send(t.question, t.pictures, who)
    }

    /// You pressed stop, so what was lined up goes too.
    func halt() { next = []; stop() }

    func stop() {
        Asks.shared.drop(self)
        task?.cancel()
        task = nil
        pour?.cancel()
        pour = nil
        if busy { if !ink.isEmpty { turns[turns.count - 1].answer = String(ink) }; turns[turns.count - 1].state = .stopped; if !branch { thread = nil }; save() }
    }

    private func edit(_ id: UUID, _ change: (inout Turn) -> Void) { if let i = turns.lastIndex(where: { $0.id == id }) { change(&turns[i]) } }

    struct Problem: Error {
        enum Fix: String, Codable { case signIn, settings }
        let text: String
        var code = "other"
        var fix: Fix?

        static func from(_ e: Error, _ p: AIProvider) -> Problem {
            if let e = e as? Problem { return e }
            let n = (e as? URLError)?.code
            let text = switch n {
            case .cannotConnectToHost where p == .ollama: "ollama isn’t running. open it and try again."
            case .notConnectedToInternet: "you’re offline."
            case .timedOut: "\(p.name) took too long. try again."
            case .cannotFindHost, .cannotConnectToHost, .networkConnectionLost, .dnsLookupFailed: "couldn’t reach \(p.name). check your connection."
            default: e.localizedDescription.lowercased()
            }
            return Problem(text: text, code: "network \((e as NSError).code)")
        }
    }

    enum Piece: Sendable { case text(String), gap, model(String), thread(String), step(String), ask(Ask), unask(String) }

    nonisolated private static func stream(_ o: Order) -> AsyncThrowingStream<Piece, Error> {
        AsyncThrowingStream { c in
            let t = Task {
                do {
                    if o.provider.works { try await Agents.run(o) { c.yield($0) } } else { try await http(o) { c.yield($0) } }
                    c.finish()
                } catch { c.finish(throwing: error) }
            }
            c.onTermination = { _ in t.cancel() }
        }
    }

    nonisolated static func picture(_ name: String) -> (type: String, data: String)? {
        guard let d = try? Data(contentsOf: Chats.pics.appending(path: name)) else { return nil }
        return (name.hasSuffix(".jpg") ? "image/jpeg" : "image/png", d.base64EncodedString())
    }
    /// The way Anthropic wants a message with pictures. Claude Code takes the same.
    nonisolated static func content(_ text: String, _ pictures: [String]) -> [[String: Any]] {
        pictures.compactMap(picture).map { ["type": "image", "source": ["type": "base64", "media_type": $0.type, "data": $0.data]] } + [["type": "text", "text": text]]
    }

    nonisolated private static func http(_ o: Order, _ give: (Piece) -> Void) async throws {
        let p = o.provider, base = p == .server && !o.server.isEmpty ? o.server : p.address
        let key = Keys.get(p)
        if p.wantsKey, key == nil { throw Problem(text: "add your \(p.name) key in settings first.", code: "no key", fix: .settings) }
        var model = o.model
        if model.isEmpty {
            await AIModels.shared.load()
            model = await AIModels.shared.list(p).first?.id ?? (p == .anthropic ? "claude-sonnet-5-6" : "")
            if model.isEmpty {
                throw p == .ollama ? Problem(text: "ollama isn’t running, or has no models yet.", code: "no models") : Problem(text: "\(p.name) didn’t list its models. check the key and address, or type a model name.", code: "no models", fix: .settings)
            }
        }
        give(.model(model))

        guard let url = URL(string: base + (p == .anthropic ? "/messages" : "/chat/completions")) else { throw Problem(text: "that server address isn’t right.", code: "bad address", fix: .settings) }
        // a key only ever travels encrypted, unless the server is this mac
        if key != nil, url.scheme != "https", !["localhost", "127.0.0.1", "::1"].contains(url.host() ?? "") { throw Problem(text: "the server address has to start with https.", code: "not https", fix: .settings) }

        func user(_ text: String, _ pics: [String]) -> [String: Any] {
            if pics.isEmpty { return ["role": "user", "content": text] }
            if p == .anthropic { return ["role": "user", "content": content(text, pics)] }
            return ["role": "user", "content": [["type": "text", "text": text]] + pics.compactMap(picture).map { ["type": "image_url", "image_url": ["url": "data:\($0.type);base64,\($0.data)"]] }]
        }
        let said = o.before.flatMap { [user($0.question, $0.pictures), ["role": "assistant", "content": $0.answer]] } + [user(o.question, o.pictures)]
        var body: [String: Any] = ["model": model, "messages": said, "stream": true]
        if p == .anthropic { body["max_tokens"] = 32000 }
        if !o.effort.isEmpty {
            switch p {
            case .anthropic: body["output_config"] = ["effort": o.effort]
            case .server: body["reasoning"] = ["effort": o.effort]
            default: body["reasoning_effort"] = o.effort
            }
        }
        // thinking hard can be quiet for a long time
        var r = URLRequest(url: url, timeoutInterval: 600)
        r.httpMethod = "POST"
        r.setValue("application/json", forHTTPHeaderField: "content-type")
        if p == .anthropic { r.setValue(key, forHTTPHeaderField: "x-api-key"); r.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version") }
        else if let key { r.setValue("Bearer " + key, forHTTPHeaderField: "Authorization") }
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (bytes, a) = try await URLSession.shared.bytes(for: r), code = (a as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else {
            var d = Data()
            for try await b in bytes { d.append(b); if d.count > 20_000 { break } }
            var json = try? JSONSerialization.jsonObject(with: d)
            // google wraps its errors in a list
            if let l = json as? [Any] { json = l.first }
            let said = ((json as? [String: Any])?["error"] as? [String: Any])?["message"] as? String
            throw Problem(text: said ?? "\(p.name) said no (error \(code)).", code: "status \(code)", fix: [401, 403, 404].contains(code) ? .settings : nil)
        }
        for try await line in bytes.lines where line.hasPrefix("data:") {
            guard let j = (try? JSONSerialization.jsonObject(with: Data(line.dropFirst(5).utf8))) as? [String: Any] else { continue }
            if let e = j["error"] as? [String: Any] { throw Problem(text: e["message"] as? String ?? "\(p.name) stopped halfway.", code: "stream error") }
            let delta = j["delta"] as? [String: Any]
            if delta?["stop_reason"] as? String == "refusal" { throw Problem(text: "this model wouldn’t answer that. another one might.", code: "refusal") }
            let s = p == .anthropic ? delta?["text"] as? String : ((j["choices"] as? [[String: Any]])?.first?["delta"] as? [String: Any])?["content"] as? String
            if let s, !s.isEmpty { give(.text(s)) }
        }
    }

    nonisolated private static func find(_ paths: [String]) -> String? { paths.map { ($0 as NSString).expandingTildeInPath }.first { FileManager.default.isExecutableFile(atPath: $0) } }
    nonisolated static var claude: String? { find(["~/.local/bin/claude", "~/.claude/local/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"]) }
    /// Its own copy, or the one inside the ChatGPT app.
    nonisolated static var codex: String? {
        find(["~/.local/bin/codex", "/opt/homebrew/bin/codex", "/usr/local/bin/codex", "/Applications/ChatGPT.app/Contents/Resources/codex-cli/bin/codex", "/Applications/Codex.app/Contents/Resources/codex"])
    }

    /// Where Claude Code and Codex start, and where anything they make lands.
    static var workplace: URL {
        let own = Store.shared.prefs.aiFolder
        var dir: ObjCBool = false
        if !own.isEmpty, FileManager.default.fileExists(atPath: own, isDirectory: &dir), dir.boolValue { return URL(filePath: own, directoryHint: .isDirectory) }
        return Home.testing == nil ? URL.homeDirectory.appending(path: "potassium") : Home.folder.appending(path: "work")
    }
}
