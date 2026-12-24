import Foundation
import JavaScriptCore
import PotassiumCore

/// The other side of an extension: a copy of this program that locks itself in, runs one script and ends.
/// It has no files and no network. It can only ask, over a pipe, and ExtRunner decides.
enum ExtChild {
    private static let setup = """
    (() => {
      const waiting = new Map(); let n = 0; const made = {};
      const text = v => typeof v === "string" ? v : (() => { try { return JSON.stringify(v) } catch { return String(v) } })();
      const send = globalThis.__send; delete globalThis.__send;
      const say = (...a) => send(JSON.stringify({ log: a.map(text).join(" ").slice(0, 2000) }));
      globalThis.console = { log: say, info: say, warn: say, error: say };
      globalThis.fetch = (url, o = {}) => new Promise((ok, no) => {
        const id = ++n; waiting.set(id, [ok, no]);
        send(JSON.stringify({ fetch: { id, url: String(url), method: String(o.method || "GET"), headers: o.headers || {}, body: o.body == null ? null : text(o.body) } }));
      });
      globalThis.potassium = Object.freeze({ panel: f => { made.panel = f }, search: f => { made.search = f } });
      return {
        answer: s => { const r = JSON.parse(s), w = waiting.get(r.id); if (!w) return; waiting.delete(r.id);
          r.error ? w[1](new Error(r.error)) : w[0]({ ok: r.status >= 200 && r.status < 300, status: r.status, text: async () => r.text, json: async () => JSON.parse(r.text) }) },
        waiting: () => waiting.size,
        start: s => { const q = JSON.parse(s), f = made[q.call];
          let kept = q.kept || {};
          const storage = { get: k => kept[k], set: (k, v) => { kept[k] = v }, remove: k => { delete kept[k] } };
          const bad = e => send(JSON.stringify({ error: String((e && e.message) || e).slice(0, 400), line: (e && e.line) || 0 }));
          if (typeof f !== "function") return bad("the script never called potassium." + q.call + "()");
          const at = { settings: q.settings || {}, storage };
          (async () => q.call === "search" ? await f(q.query, at) : await f(at))().then(r => send(JSON.stringify({ rows: r ?? [], kept })), bad) }
      };
    })()
    """

    static func run() -> Never {
        signal(SIGPIPE, SIG_DFL)
        guard let first = readLine(strippingNewline: true) else { exit(2) }
        // an endless loop ends here
        var cpu = rlimit(rlim_cur: 6, rlim_max: 6); setrlimit(RLIMIT_CPU, &cpu)
        var none = rlimit(rlim_cur: 0, rlim_max: 0); setrlimit(RLIMIT_CORE, &none)
        let ctx = JSContext()!
        lock()
        func say(_ s: String) { FileHandle.standardOutput.write(Data((s + "\n").utf8)) }
        func fail(_ s: String, _ line: Int32 = 0) -> Never {
            let d = try? JSONSerialization.data(withJSONObject: ["error": String(s.prefix(400)), "line": Int(line)])
            say(String(decoding: d ?? Data(), as: UTF8.self)); exit(0)
        }
        guard let j = (try? JSONSerialization.jsonObject(with: Data(first.utf8))) as? [String: Any], let script = j["script"] as? String else { exit(2) }
        var done = false
        let send: @convention(block) (String) -> Void = { s in
            say(s)
            if s.hasPrefix("{\"rows\"") || s.hasPrefix("{\"error\"") { done = true }
        }
        ctx.setObject(send, forKeyedSubscript: "__send" as NSString)
        let mine = ctx.evaluateScript(setup)!
        ctx.exceptionHandler = { _, e in fail(e?.toString() ?? "something went wrong", e?.objectForKeyedSubscript("line")?.toInt32() ?? 0) }
        ctx.evaluateScript(script, withSourceURL: URL(string: "main.js"))
        mine.invokeMethod("start", withArguments: [first])
        while !done {
            if mine.invokeMethod("waiting", withArguments: [])?.toInt32() == 0 { fail("it stopped without giving anything back") }
            guard let l = readLine(strippingNewline: true) else { exit(2) }
            mine.invokeMethod("answer", withArguments: [l])
        }
        exit(0)
    }

    /// From here on there's nothing to open and nowhere to connect to. If that fails, nothing runs.
    private static func lock() {
        typealias Start = @convention(c) (UnsafePointer<CChar>, UInt64, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>?) -> Int32
        guard let f = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "sandbox_init") else { exit(3) }
        let rules = "(version 1)(deny default)(allow sysctl-read)(allow file-read* (subpath \"/usr/share/icu\") (subpath \"/usr/share/zoneinfo\") (subpath \"/private/var/db/timezone\") (subpath \"/private/var/db/icutz\") (subpath \"/System/Library\"))"
        guard unsafeBitCast(f, to: Start.self)(rules, 0, nil) == 0, open("/etc/passwd", O_RDONLY) < 0, open("/Users", O_RDONLY) < 0 else { exit(3) }
    }
}

/// Starts one, answers what it asks for if it's allowed, and stops it if it takes too long.
final class ExtRunner: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
    struct Answer: Sendable { var rows: [ExtRow] = []; var kept: Data?; var problem: String?; var log: [String] = [] }
    struct Ask: Sendable { var manifest: Manifest, script: String, settings: [String: String], kept: Data?; var query: String? }

    private let ask: Ask, queue = DispatchQueue(label: "potassium.extension"), child = Process(), to = Pipe(), from = Pipe()
    private var then: ((Answer) -> Void)?, left = Data(), got = 0, fetches = 0, answer = Answer(), session: URLSession?

    private init(_ a: Ask) { ask = a }

    static func run(_ a: Ask) async -> Answer {
        let r = ExtRunner(a)
        return await withTaskCancellationHandler {
            await withCheckedContinuation { c in r.queue.async { r.start { c.resume(returning: $0) } } }
        } onCancel: { r.queue.async { r.end("stopped") } }
    }

    private func start(_ f: @escaping (Answer) -> Void) {
        then = f
        guard ask.script.utf8.count <= 200_000 else { return end("the script is too big") }
        var j: [String: Any] = ["script": ask.script, "call": ask.query == nil ? "panel" : "search", "settings": ask.settings]
        j["query"] = ask.query.map { String($0.prefix(500)) }
        j["kept"] = ask.kept.flatMap { try? JSONSerialization.jsonObject(with: $0) }
        guard let d = try? JSONSerialization.data(withJSONObject: j), let exe = Bundle.main.executableURL else { return end("couldn’t start it") }
        child.executableURL = exe
        child.arguments = ["--extension-child"]
        child.environment = ["TZ": TimeZone.current.identifier]
        child.currentDirectoryURL = URL(filePath: "/")
        child.standardInput = to; child.standardOutput = from; child.standardError = FileHandle.nullDevice
        child.terminationHandler = { [weak self] _ in self?.queue.asyncAfter(deadline: .now() + 0.2) { self?.end("it used too much and was stopped") } }
        from.fileHandleForReading.readabilityHandler = { [weak self] h in let d = h.availableData; if d.isEmpty { h.readabilityHandler = nil } else { self?.queue.async { self?.took(d) } } }
        // writing to one that's already gone shouldn't take the app with it
        _ = fcntl(to.fileHandleForWriting.fileDescriptor, F_SETNOSIGPIPE, 1)
        do { try child.run() } catch { return end("couldn’t start it") }
        send(d)
        watch()
        queue.asyncAfter(deadline: .now() + 15) { [weak self] in self?.end("it took too long") }
    }

    /// Stopped before it can take much memory.
    private func watch() {
        guard then != nil else { return }
        var i = rusage_info_v2()
        let ok = withUnsafeMutablePointer(to: &i) { $0.withMemoryRebound(to: rusage_info_t?.self, capacity: 1) { proc_pid_rusage(child.processIdentifier, RUSAGE_INFO_V2, $0) } }
        if ok == 0, i.ri_phys_footprint > 300_000_000 { return end("it used too much memory") }
        queue.asyncAfter(deadline: .now() + 0.05) { [weak self] in self?.watch() }
    }

    private func send(_ d: Data) { let h = to.fileHandleForWriting; DispatchQueue.global().async { try? h.write(contentsOf: d + Data([10])) } }

    private func took(_ d: Data) {
        guard then != nil else { return }
        got += d.count
        guard got < 3_000_000 else { return end("it gave back too much") }
        left.append(d)
        while then != nil, let n = left.firstIndex(of: 10) {
            let line = left[left.startIndex..<n]; left = Data(left[left.index(after: n)...])
            guard let j = (try? JSONSerialization.jsonObject(with: line)) as? [String: Any] else { continue }
            if let l = j["log"] as? String { if answer.log.count < 100 { answer.log.append(l) } }
            else if let f = j["fetch"] as? [String: Any] { fetch(f) }
            else if let e = j["error"] as? String { let l = j["line"] as? Int ?? 0; end(l > 0 ? "\(e) (line \(l))" : e) }
            else if let r = j["rows"] {
                answer.rows = ExtRow.read(r)
                if let k = j["kept"] as? [String: Any], let d = try? JSONSerialization.data(withJSONObject: k), d.count <= 64_000 { answer.kept = d }
                end(nil)
            }
        }
    }

    private func fetch(_ f: [String: Any]) {
        guard let id = f["id"] as? Int else { return }
        func no(_ s: String) { reply(["id": id, "error": s]) }
        guard let u = (f["url"] as? String).flatMap({ $0.count <= 4000 ? URL(string: $0) : nil }) else { return no("that isn’t a web address") }
        guard ask.manifest.allows(u) else { return no("\(u.host() ?? "that") isn’t in its list of sites") }
        fetches += 1
        guard fetches <= 12 else { return no("too many requests at once") }
        var r = URLRequest(url: u, timeoutInterval: 10)
        r.httpMethod = f["method"] as? String == "POST" ? "POST" : "GET"
        r.setValue("Potassium", forHTTPHeaderField: "User-Agent")
        for (k, v) in f["headers"] as? [String: Any] ?? [:] where !["host", "content-length", "cookie", "connection", "transfer-encoding"].contains(k.lowercased()) { if let v = v as? String { r.setValue(v, forHTTPHeaderField: k) } }
        if r.httpMethod == "POST" { r.httpBody = (f["body"] as? String).map { Data($0.utf8) } }
        let s = session ?? URLSession(configuration: .ephemeral, delegate: self, delegateQueue: nil)
        session = s
        s.dataTask(with: r) { [weak self] d, a, e in
            guard let self else { return }
            queue.async {
                if let e { return no((e as? URLError)?.code == .timedOut ? "the site took too long" : "couldn’t reach the site") }
                guard let d, d.count <= 4_000_000, let code = (a as? HTTPURLResponse)?.statusCode else { return no("the answer was too big") }
                self.reply(["id": id, "status": code, "text": String(decoding: d, as: UTF8.self)])
            }
        }.resume()
    }

    /// Being sent on somewhere is only fine if it could have gone there itself.
    func urlSession(_ s: URLSession, task: URLSessionTask, willPerformHTTPRedirection r: HTTPURLResponse, newRequest: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(newRequest.url.map(ask.manifest.allows) == true ? newRequest : nil)
    }

    private func reply(_ j: [String: Any]) { if then != nil, let d = try? JSONSerialization.data(withJSONObject: j) { send(d) } }

    private func end(_ problem: String?) {
        guard let f = then else { return }
        then = nil
        answer.problem = problem
        from.fileHandleForReading.readabilityHandler = nil
        if child.isRunning { kill(child.processIdentifier, SIGKILL) }
        session?.invalidateAndCancel()
        f(answer)
    }
}

/// For people making one: Potassium --try <folder> [search words]
enum ExtTry {
    static func run(_ args: [String]) -> Never {
        guard let path = args.first else { print("potassium --try <folder> [search words]"); exit(2) }
        let folder = URL(filePath: path, directoryHint: .isDirectory)
        guard let d = try? Data(contentsOf: folder.appending(path: "extension.json")), let s = try? String(contentsOf: folder.appending(path: "main.js"), encoding: .utf8) else { print("✗ there should be an extension.json and a main.js in \(path)"); exit(1) }
        let m: Manifest
        do { m = try JSONDecoder().decode(Manifest.self, from: d) } catch { print("✗ extension.json: \(error)"); exit(1) }
        if let p = m.problem { print("✗ extension.json: \(p)"); exit(1) }
        let q = args.count > 1 ? args.dropFirst().joined(separator: " ") : nil
        let set = Dictionary((m.settings ?? []).map { ($0.key, $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
        Task {
            let t = Date(), a = await ExtRunner.run(.init(manifest: m, script: s, settings: set, kept: nil, query: q))
            a.log.forEach { print("  · \($0)") }
            if let p = a.problem { print("✗ \(p)"); exit(1) }
            for r in a.rows { print("  \(r.name)\(r.detail.isEmpty ? "" : "  (\(r.detail))")\(r.value.isEmpty ? "" : "  → \(r.value)")\(r.part.map { "  \(Int($0 * 100))%" } ?? "")\(r.link.map { "  \($0)" } ?? "")") }
            print("✓ \(m.name): \(a.rows.count) rows in \(Int(Date().timeIntervalSince(t) * 1000)) ms"); exit(0)
        }
        dispatchMain()
    }
}
