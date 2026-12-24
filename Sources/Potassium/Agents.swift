import Foundation

/// Claude Code and Codex, run the way you'd run them yourself: your login, your settings, their own tools.
/// When either needs a yes, you're asked in the chat or the notch, and it waits.
enum Agents {
    typealias Order = Asker.Order
    typealias Piece = Asker.Piece
    typealias Problem = Asker.Problem

    static func run(_ o: Order, _ give: (Piece) -> Void) async throws {
        var spoke = false
        func pass(_ p: Piece) { if case .text = p { spoke = true }; if case .step = p { spoke = true }; give(p) }
        func go(_ o: Order) async throws { if o.provider == .codex {
                // the live way hands words over as they're written. an older codex may not have it
                do { try await live(o, pass) } catch is NoLive {
                    try Task.checkCancellation()
                    var o = o
                    // the old way can't branch, and mustn't add to the original
                    if o.branch { o.thread = nil; o.branch = false }
                    try await codex(o, pass)
                }
            } else { try await claude(o, pass) } }
        do { try await go(o) } catch let e as Problem where o.thread != nil && !spoke && e.fix == nil {
            // the old thread may have been tidied away, so tell it what was said instead
            try Task.checkCancellation()
            var o = o
            o.thread = nil
            o.branch = false
            try await go(o)
        }
    }

    private static func told(_ o: Order) -> String {
        guard o.thread == nil, !o.before.isEmpty else { return o.question }
        return "Our chat so far:\n\n" + o.before.map { "Me: \($0.question)\n\nYou: \($0.answer)" }.joined(separator: "\n\n") + "\n\nMy next message: " + o.question
    }

    private static func short(_ s: String, _ n: Int = 70) -> String {
        let l = s.trimmingCharacters(in: .whitespacesAndNewlines).components(separatedBy: "\n").first ?? ""
        return l.count > n ? l.prefix(n) + "…" : l
    }

    // MARK: claude code

    private static let place = "You're being used from potassium, a small launcher window on this Mac. Get to the answer quickly and keep it short unless asked for more. If something needs permission, the person is shown exactly what it is and says yes or no. If they say no, don't try another way round it: say what you wanted to do."
    private static let quiet = "You are answering inside a small launcher window on someone's Mac. Get straight to the answer and keep it short unless they ask for more. Use markdown where it helps. You have no tools here, so never say you'll look something up or change a file."

    private static func claude(_ o: Order, _ give: (Piece) -> Void) async throws {
        guard let path = Asker.claude else { throw Problem(text: "claude code isn’t on this mac. install it, or pick another ai.", code: "not installed", fix: .settings) }
        var args = ["-p", "--input-format", "stream-json", "--output-format", "stream-json", "--include-partial-messages", "--verbose"]
        args += o.tools ? ["--append-system-prompt", place, "--permission-prompt-tool", "stdio", "--disallowedTools", "AskUserQuestion"] : ["--strict-mcp-config", "--tools", "", "--system-prompt", quiet]
        if !o.model.isEmpty { args += ["--model", o.model] }
        if !o.effort.isEmpty { args += ["--effort", o.effort] }
        if o.team { args += ["--settings", "{\"enableWorkflows\":true}"] }
        if let t = o.thread { args += ["--resume", t] + (o.branch ? ["--fork-session"] : []) }
        // claude code looks for these words in what you say
        let words = (o.team ? "ultracode\n\n" : "") + told(o) + (o.deep ? "\n\nultrathink" : "")
        let pics = o.thread == nil ? o.before.flatMap(\.pictures).suffix(5) + o.pictures : o.pictures
        let message: [String: Any] = ["type": "user", "message": ["role": "user", "content": Asker.content(words, pics)]]
        var wrote = false, wrong: String?, refused: [String] = []
        let (noise, code) = try await launch(path, args, o.folder, try JSONSerialization.data(withJSONObject: message) + Data("\n".utf8), talks: o.tools) { j, say in
            // helpers talk among themselves; only the main one talks to you
            let helper = j["parent_tool_use_id"] is String
            switch j["type"] as? String {
            case "control_request":
                guard let id = j["request_id"] as? String, let r = j["request"] as? [String: Any], r["subtype"] as? String == "can_use_tool" else { break }
                let input = r["input"] as? [String: Any] ?? [:], (title, detail) = wants(r["tool_name"] as? String ?? "", input)
                // nothing in it is changed: what you saw is what runs
                let same = (try? JSONSerialization.data(withJSONObject: input)) ?? Data("{}".utf8)
                give(.ask(Ask(id: id, provider: .claudeCode, title: title, detail: detail, why: input["description"] as? String ?? "", steps: [doing(r["tool_name"] as? String ?? "", input)]) { yes in
                    let answer: [String: Any] = yes ? ["behavior": "allow", "updatedInput": (try? JSONSerialization.jsonObject(with: same)) ?? [:]] : ["behavior": "deny", "message": "The person said no to this."]
                    say(["type": "control_response", "response": ["subtype": "success", "request_id": id, "response": answer]])
                }))
            case "control_cancel_request": if let id = j["request_id"] as? String { give(.unask(id)) }
            case "system":
                if j["subtype"] as? String == "init", let m = j["model"] as? String { give(.model(m)) }
                if j["subtype"] as? String == "task_progress", let d = j["description"] as? String { give(.step("helper: " + short(d))) }
            case "stream_event" where !helper:
                let e = j["event"] as? [String: Any]
                if e?["type"] as? String == "content_block_start", (e?["content_block"] as? [String: Any])?["type"] as? String == "text" { give(.gap) }
                if let s = (e?["delta"] as? [String: Any])?["text"] as? String { wrote = true; give(.text(s)) }
            case "assistant" where !helper:
                for b in (j["message"] as? [String: Any])?["content"] as? [[String: Any]] ?? [] where b["type"] as? String == "tool_use" { give(.step(doing(b["name"] as? String ?? "", b["input"] as? [String: Any] ?? [:]))) }
            case "result":
                let said = j["result"] as? String ?? ""
                if j["is_error"] as? Bool == true { wrong = said.isEmpty ? "claude code stopped." : said } else {
                    wrong = nil
                    if !wrote, !said.isEmpty { give(.text(said)); wrote = true }
                    if let s = j["session_id"] as? String { give(.thread(s)) }
                }
                for d in j["permission_denials"] as? [[String: Any]] ?? [] { refused.append(doing(d["tool_name"] as? String ?? "", d["tool_input"] as? [String: Any] ?? [:])) }
            default: break
            }
        }
        for r in Set(refused).sorted() { give(.step(didnt(r))) }
        guard let e = wrong ?? (wrote ? nil : noise) else { return }
        throw problem(e, "claude code", ["authenticate", "OAuth", "/login", "API key", "logged in"], code)
    }

    /// What it's asking to do, and every bit of it.
    private static func wants(_ tool: String, _ i: [String: Any]) -> (String, String) {
        func s(_ k: String) -> String { i[k] as? String ?? "" }
        let file = (s("file_path").isEmpty ? s("notebook_path") : s("file_path")), name = (file as NSString).lastPathComponent
        func marked(_ t: String, _ m: String) -> String { t.isEmpty ? "" : t.components(separatedBy: "\n").map { m + $0 }.joined(separator: "\n") }
        switch tool {
        case "Bash" where i["dangerouslyDisableSandbox"] as? Bool == true: return ("run a command outside its sandbox", s("command"))
        case "Bash": return (i["run_in_background"] as? Bool == true ? "run a command and leave it running" : "run a command", s("command"))
        case "Edit": return ("change \(name)", ([file + (i["replace_all"] as? Bool == true ? "  (everywhere)" : "")] + [marked(s("old_string"), "- "), marked(s("new_string"), "+ ")].filter { !$0.isEmpty }).joined(separator: "\n"))
        case "Write": return ("write \(name)", file + "\n" + marked(s("content"), "+ "))
        case "Read": return ("read \(name)", file)
        case "WebFetch": return ("read a web page", s("url"))
        case "WebSearch": return ("search the web", s("query"))
        default:
            let all = (try? JSONSerialization.data(withJSONObject: i, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])).map { String(decoding: $0, as: UTF8.self) } ?? ""
            return ("use " + tool.replacing("mcp__", with: "").replacing("__", with: ": "), all)
        }
    }

    /// The same step, once you've said no to it.
    static func didnt(_ s: String) -> String {
        for (a, b) in [("ran ", "didn’t run "), ("changed ", "didn’t change "), ("read ", "didn’t read ")] where s.hasPrefix(a) { return b + s.dropFirst(a.count) }
        return "not allowed: " + s
    }

    static func doing(_ tool: String, _ input: [String: Any]) -> String {
        func s(_ k: String) -> String { input[k] as? String ?? "" }
        func file() -> String { (s("file_path").isEmpty ? s("notebook_path") : s("file_path")).components(separatedBy: "/").last ?? "" }
        switch tool {
        case "Bash": return "ran " + short(s("command"))
        case "Read": return "read " + file()
        case "Edit", "Write", "NotebookEdit": return "changed " + file()
        case "Glob", "Grep": return "looked for " + short(s("pattern"))
        case "WebSearch": return "searched for " + short(s("query"))
        case "WebFetch": return "read " + (URL(string: s("url"))?.host() ?? "a page")
        case "Task", "Agent": return "sent a helper: " + short(s("description"))
        case "Workflow": return "started a team of helpers"
        case "ToolSearch": return "looked for a tool"
        default: return "used " + tool.replacing("mcp__", with: "").replacing("__", with: ": ").replacing("_", with: " ").lowercased()
        }
    }

    // MARK: codex

    private static func codex(_ o: Order, _ give: (Piece) -> Void) async throws {
        guard let path = Asker.codex else { throw Problem(text: "codex isn’t on this mac. install it or the chatgpt app, or pick another ai.", code: "not installed", fix: .settings) }
        var args = ["exec"] + (o.thread == nil ? [] : ["resume"]) + ["--json", "--skip-git-repo-check"]
        // it may change files in its own folder; anything past that goes to codex's own reviewer
        args += ["-c", "sandbox_mode=\"\(o.tools ? "workspace-write" : "read-only")\"", "-c", "approval_policy=\"\(o.tools ? "on-request" : "never")\""]
        if o.tools { args += ["-c", "approvals_reviewer=\"auto_review\""] }
        if !o.model.isEmpty { args += ["-m", o.model] }
        if !o.effort.isEmpty { args += ["-c", "model_reasoning_effort=\"\(o.effort)\""] }
        let pics = o.thread == nil ? o.before.flatMap(\.pictures).suffix(5) + o.pictures : o.pictures
        args += pics.map { "--image=" + Chats.pics.appending(path: $0).path }
        args += (o.thread.map { [$0] } ?? []) + ["-"]
        var wrote = false, wrong: String?, last = ""
        let (noise, code) = try await launch(path, args, o.folder, Data(told(o).utf8), talks: false) { j, _ in
            let item = j["item"] as? [String: Any], kind = item?["type"] as? String
            switch j["type"] as? String {
            case "thread.started": if let t = j["thread_id"] as? String { give(.thread(t)) }
            case "item.started" where kind == "command_execution":
                give(.step("ran " + short(bare(item?["command"] as? String ?? ""))))
            case "item.completed":
                switch kind {
                case "agent_message": if let s = item?["text"] as? String, !s.isEmpty { give(.gap); give(.text(s)); wrote = true }
                case "file_change": for f in item?["changes"] as? [[String: Any]] ?? [] { give(.step("changed " + ((f["path"] as? String)?.components(separatedBy: "/").last ?? "a file"))) }
                case "web_search": give(.step("searched for " + short(item?["query"] as? String ?? "the web")))
                case "mcp_tool_call": give(.step("used \(item?["server"] as? String ?? ""): \(item?["tool"] as? String ?? "")"))
                default: break
                }
            case "error": last = j["message"] as? String ?? ""
            case "turn.failed": wrong = (j["error"] as? [String: Any])?["message"] as? String ?? last
            default: break
            }
        }
        guard let e = wrong ?? (wrote ? nil : last.isEmpty ? noise : last) else { return }
        throw problem(e, "codex", signs, code)
    }

    private struct NoLive: Error {}
    /// Its own number or name for a question, handed back exactly.
    private struct Ref: @unchecked Sendable { let id: Any; init(_ i: Any) { id = i } }

    /// What codex did, in a few words.
    static func did(_ i: [String: Any]) -> [String] {
        switch i["type"] as? String {
        case "commandExecution": ["ran " + short(bare(i["command"] as? String ?? ""))]
        case "fileChange": (i["changes"] as? [[String: Any]] ?? []).map { "changed " + (($0["path"] as? String)?.components(separatedBy: "/").last ?? "a file") }
        case "mcpToolCall": ["used \(i["server"] as? String ?? ""): \(i["tool"] as? String ?? "")"]
        case "webSearch": ["searched for " + short(i["query"] as? String ?? "the web")]
        default: []
        }
    }

    /// One question to codex itself, like which sessions there are. No model is involved.
    static func codexAsk(_ method: String, _ params: [String: Any]) async throws -> [String: Any] {
        guard let path = Asker.codex else { throw NoLive() }
        let process = Process(), out = Pipe(), into = Pipe()
        prepare(process, path, ["app-server"], Home.folder)
        process.standardInput = into
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        func say(_ j: [String: Any]) { if let d = try? JSONSerialization.data(withJSONObject: j) { try? into.fileHandleForWriting.write(contentsOf: d + Data("\n".utf8)) } }
        try process.run()
        defer { try? into.fileHandleForWriting.close(); if process.isRunning { process.terminate() } }
        DispatchQueue.global().asyncAfter(deadline: .now() + 20) { if process.isRunning { process.terminate() } }
        say(["id": 1, "method": "initialize", "params": ["clientInfo": ["name": "potassium", "title": "potassium", "version": "0.1.0"]]])
        for try await l in out.fileHandleForReading.bytes.lines {
            guard let j = (try? JSONSerialization.jsonObject(with: Data(l.utf8))) as? [String: Any], j["method"] == nil, let id = j["id"] as? Int else { continue }
            if let e = j["error"] as? [String: Any] { throw Problem(text: (e["message"] as? String ?? "codex couldn’t do that").lowercased(), code: "codex") }
            if id == 1 { say(["method": "initialized"]); say(["id": 2, "method": method, "params": params]) } else { return j["result"] as? [String: Any] ?? [:] }
        }
        throw Problem(text: "codex didn’t answer.", code: "codex quiet")
    }

    /// The same Codex, through the interface its own apps use.
    private static func live(_ o: Order, _ give: (Piece) -> Void) async throws {
        guard let path = Asker.codex else { throw NoLive() }
        let process = Process(), out = Pipe(), into = Pipe()
        prepare(process, path, ["app-server"], o.folder)
        process.standardInput = into
        process.standardOutput = out
        process.standardError = FileHandle.nullDevice
        let pen = DispatchQueue(label: "potassium.codex"), tip = into.fileHandleForWriting
        _ = fcntl(tip.fileDescriptor, F_SETNOSIGPIPE, 1)
        let say: Say = { j in
            guard let d = try? JSONSerialization.data(withJSONObject: j) else { return }
            pen.async { try? tip.write(contentsOf: d + Data("\n".utf8)) }
        }
        try await withTaskCancellationHandler {
            do { try process.run() } catch { throw NoLive() }
            defer { pen.async { try? tip.close() }; if process.isRunning { process.terminate() } }
            say(["id": 1, "method": "initialize", "params": ["clientInfo": ["name": "potassium", "title": "potassium", "version": "0.1.0"]]])
            var began = false, wrote = false, last = "", changing: [String: [String]] = [:]
            for try await l in out.fileHandleForReading.bytes.lines {
                guard let j = (try? JSONSerialization.jsonObject(with: Data(l.utf8))) as? [String: Any] else { continue }
                let p = j["params"] as? [String: Any] ?? [:], item = p["item"] as? [String: Any], kind = item?["type"] as? String
                if let method = j["method"] as? String {
                    if let id = j["id"] {
                        let name = "codex-\(process.processIdentifier)-\(id)", ref = Ref(id), why = p["reason"] as? String ?? ""
                        let reply: @Sendable (Bool) -> Void = { yes in say(["id": ref.id, "result": ["decision": yes ? "accept" : "decline"]]) }
                        let host = (p["networkApprovalContext"] as? [String: Any])?["host"] as? String
                        if method == "item/commandExecution/requestApproval", let c = p["command"] as? String ?? host {
                            give(.ask(Ask(id: name, provider: .codex, title: host.map { "go online to \($0)" } ?? "run a command", detail: c, why: why, steps: host == nil ? ["ran " + short(bare(c))] : [], reply: reply)))
                        } else if method == "item/fileChange/requestApproval", let item = p["itemId"] as? String, let c = changing[item], !c.isEmpty {
                            give(.ask(Ask(id: name, provider: .codex, title: c.count == 1 ? "change a file" : "change \(c.count) files", detail: c.joined(separator: "\n\n") + ((p["grantRoot"] as? String).map { "\n\nand anything else in \($0)" } ?? ""), why: why, steps: c.map { "changed " + ($0.components(separatedBy: "\n")[0].components(separatedBy: "/").last ?? "a file") }, reply: reply)))
                        } else if method.hasSuffix("requestApproval") {
                            // it can't be shown properly, so it can't be a yes
                            if method == "item/permissions/requestApproval" { say(["id": id, "error": ["code": -32601, "message": "not available here"]]) } else { reply(false) }
                            give(.step("not allowed: something that couldn’t be shown to you"))
                        } else { say(["id": id, "error": ["code": -32601, "message": "not available here"]]) }
                        continue
                    }
                    switch method {
                    case "serverRequest/resolved": if let r = p["requestId"] { give(.unask("codex-\(process.processIdentifier)-\(r)")) }
                    case "item/agentMessage/delta": if let s = p["delta"] as? String, !s.isEmpty { wrote = true; give(.text(s)) }
                    case "item/started":
                        if kind == "fileChange", let n = item?["id"] as? String { changing[n] = (item?["changes"] as? [[String: Any]] ?? []).map { ($0["path"] as? String ?? "") + "\n" + ($0["diff"] as? String ?? "") } }
                        if kind == "agentMessage" { give(.gap) }
                        // what it searched for is only known at the end
                        if kind != "webSearch" { did(item ?? [:]).forEach { give(.step($0)) } }
                    case "item/completed" where kind == "webSearch": did(item ?? [:]).forEach { give(.step($0)) }
                    case "error": last = (p["error"] as? [String: Any])?["message"] as? String ?? last
                    case "turn/completed":
                        let turn = p["turn"] as? [String: Any]
                        if turn?["status"] as? String == "failed" || !wrote { throw problem((turn?["error"] as? [String: Any])?["message"] as? String ?? last, "codex", signs, 0) }
                        return
                    default: break
                    }
                    continue
                }
                let result = j["result"] as? [String: Any]
                if let e = j["error"] as? [String: Any] {
                    if !began { throw o.thread == nil ? NoLive() : problem(e["message"] as? String ?? "", "codex", signs, 0) }
                    throw problem(e["message"] as? String ?? "", "codex", signs, 0)
                }
                switch j["id"] as? Int {
                case 1:
                    say(["method": "initialized"])
                    // it may change files in its own folder; anything past that comes to you
                    var ask: [String: Any] = ["cwd": o.folder.path, "sandbox": o.tools ? "workspace-write" : "read-only", "approvalPolicy": o.tools ? "on-request" : "never"]
                    if o.tools { ask["approvalsReviewer"] = "user" }
                    if !o.model.isEmpty { ask["model"] = o.model }
                    if let t = o.thread { ask["threadId"] = t; ask["excludeTurns"] = true }
                    let how = o.thread == nil ? "thread/start" : o.branch ? "thread/fork" : "thread/resume"
                    say(["id": 2, "method": how, "params": ask])
                case 2:
                    guard let t = (result?["thread"] as? [String: Any])?["id"] as? String else { throw NoLive() }
                    give(.thread(t))
                    if let m = result?["model"] as? String { give(.model(m)) }
                    let pics = o.thread == nil ? o.before.flatMap(\.pictures).suffix(5) + o.pictures : o.pictures
                    var turn: [String: Any] = ["threadId": t, "input": pics.map { ["type": "localImage", "path": Chats.pics.appending(path: $0).path] } + [["type": "text", "text": told(o)]]]
                    if !o.effort.isEmpty { turn["effort"] = o.effort }
                    say(["id": 3, "method": "turn/start", "params": turn])
                case 3: began = true
                default: break
                }
            }
            try Task.checkCancellation()
            if !began { throw NoLive() }
            throw problem(last, "codex", signs, process.isRunning ? 0 : process.terminationStatus)
        } onCancel: { if process.isRunning { process.terminate() } }
    }

    private static let signs = ["401", "Unauthorized", "log in", "login", "logged out", "refresh token"]
    /// It wraps everything in a shell, which says nothing.
    private static func bare(_ c: String) -> String { c.range(of: "-lc ").map { c[$0.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: "'\"")) } ?? c }

    // MARK: both

    private static func problem(_ e: String, _ name: String, _ signs: [String], _ code: Int32) -> Problem {
        if signs.contains(where: { e.localizedCaseInsensitiveContains($0) }) { return Problem(text: "\(name)’s login has run out. sign in again, then try once more.", code: "signed out", fix: .signIn) }
        // the last thing said is the reason; warnings come before it
        let line = e.trimmingCharacters(in: .whitespacesAndNewlines)
        return Problem(text: line.isEmpty ? "\(name) gave no answer." : String(line.suffix(300)), code: "\(name) exit \(code)")
    }

    typealias Say = @Sendable ([String: Any]) -> Void

    /// `talks` keeps the line open until it has answered, so it can ask things on the way.
    private static func launch(_ path: String, _ args: [String], _ folder: URL, _ input: Data, talks: Bool, _ line: ([String: Any], @escaping Say) -> Void) async throws -> (String, Int32) {
        let process = Process(), out = Pipe(), into = Pipe()
        prepare(process, path, args, folder)
        process.standardInput = into
        process.standardOutput = out
        process.standardError = out
        return try await withTaskCancellationHandler {
            try process.run()
            // on its own thread, as a picture can fill the pipe
            let pen = DispatchQueue(label: "potassium.agent"), tip = into.fileHandleForWriting
            // it may be gone by the time you answer, and that shouldn't take potassium with it
            _ = fcntl(tip.fileDescriptor, F_SETNOSIGPIPE, 1)
            pen.async { try? tip.write(contentsOf: input); if !talks { try? tip.close() } }
            let say: Say = { j in
                guard let d = try? JSONSerialization.data(withJSONObject: j) else { return }
                pen.async { try? tip.write(contentsOf: d + Data("\n".utf8)) }
            }
            defer { pen.async { try? tip.close() } }
            var noise = ""
            for try await l in out.fileHandleForReading.bytes.lines {
                if let j = (try? JSONSerialization.jsonObject(with: Data(l.utf8))) as? [String: Any] { line(j, say); if talks, j["type"] as? String == "result" { pen.async { try? tip.close() } } } else { noise = String((noise + l + "\n").suffix(4000)) }
            }
            process.waitUntilExit()
            try Task.checkCancellation()
            return (noise, process.terminationStatus)
        } onCancel: { if process.isRunning { process.terminate() } }
    }

    private static func prepare(_ process: Process, _ path: String, _ args: [String], _ folder: URL) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        process.executableURL = URL(filePath: path)
        process.arguments = args
        process.currentDirectoryURL = folder
        // an app opened from the dock doesn't get the path your terminal has
        var env = ProcessInfo.processInfo.environment
        env["PATH"] = [NSHomeDirectory() + "/.local/bin", "/opt/homebrew/bin", "/usr/local/bin", env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"].joined(separator: ":")
        process.environment = env
    }
}
