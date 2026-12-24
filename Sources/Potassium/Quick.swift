import AppKit
import CoreImage.CIFilterBuiltins
import PotassiumCore
import SwiftUI
import Vision

/// Lists the launcher can show: pick a row and it happens.
@MainActor enum Picks {
    enum Kind: String { case cases, output, input, ports, codes, projects }

    static func title(_ k: Kind) -> (Glyph, String) {
        switch k {
        case .cases: (.text, "change case")
        case .output: (.sound, "sound output")
        case .input: (.sound, "sound input")
        case .ports: (.chip, "ports in use")
        case .codes: (.globe, "http status codes")
        case .projects: (.term, "recent code projects")
        }
    }

    private static var ports: [(port: Int, pid: Int32, name: String)] = []
    private static var projects: [(path: String, app: String)] = []

    /// Ports and projects take a moment to find.
    static func load(_ k: Kind, _ done: @escaping @MainActor () -> Void) {
        ports = []; projects = []
        switch k {
        case .ports: Task { ports = await Task.detached { TextTools.ports(Shell.run("/usr/sbin/lsof", ["-nP", "-iTCP", "-sTCP:LISTEN", "-F", "pcn"], limit: 5) ?? "") }.value; done() }
        case .projects: Task { projects = await Task.detached { recent() }.value; done() }
        default: break
        }
    }

    static func rows(_ k: Kind, _ q: String) -> [Item] {
        let all: [Item]
        switch k {
        case .cases:
            guard let t = Quick.clip else { return [Item(id: "pick:none", title: "copy some text first", kind: "", picture: .glyph(.clip))] }
            all = TextTools.Case.allCases.map { c in
                let out = TextTools.turn(t, to: c)
                return row("case:" + c.rawValue, String(out.prefix(120)).replacing("\n", with: " "), c.rawValue, .text, "copy") { Clip.copy(out); HUD.show("copied"); return .close }
            }
        case .output, .input:
            all = Audio.all(input: k == .input).map { d in
                row("audio:\(d.id)", d.name.lowercased(), d.current ? "in use" : "", k == .input ? .pulse : .sound, "use this") {
                    if Audio.use(d.id, input: k == .input) { HUD.show("using \(d.name.lowercased())") } else { HUD.show("macos wouldn’t switch", bad: true) }
                    return .close
                }
            }
        case .ports:
            all = ports.map { p in
                var i = row("port:\(p.port):\(p.pid)", "\(p.port)", p.name, .chip, "copy address") { Clip.copy("http://localhost:\(p.port)"); HUD.show("copied"); return .close }
                let first = i.actions
                i.actions = { first() + [Action(id: "open", title: "open in browser", glyph: .globe, key: .enter(.command)) { NSWorkspace.outside?.open(URL(string: "http://localhost:\(p.port)")!); return .close },
                                         Action(id: "peek", title: "look at it here", glyph: .globe, key: .char("l", .command)) { .go(.web(URL(string: "http://localhost:\(p.port)")!)) },
                                         Action(id: "quit", title: "quit \(p.name)", glyph: .off, key: .char("x", .control), danger: true, confirm: true) {
                                             HUD.show(kill(p.pid, SIGTERM) == 0 ? "asked \(p.name) to quit" : "that one isn’t yours to quit", bad: kill(p.pid, 0) != 0 && errno == EPERM)
                                             return .close
                                         }] }
                return i
            }
        case .codes:
            all = Quick.codes.map { c, name in row("http:\(c)", "\(c)  \(name)", c < 200 ? "wait" : c < 300 ? "fine" : c < 400 ? "elsewhere" : c < 500 ? "your request" : "their server", .globe, "copy") { Clip.copy("\(c) \(name)"); HUD.show("copied"); return .close } }
        case .projects:
            all = projects.map { p in
                row("project:" + p.path, (p.path as NSString).lastPathComponent, FileRules.short(p.path), .folder, "open in \(p.app.lowercased())") {
                    let apps = NSWorkspace.shared.urlForApplication(withBundleIdentifier: p.app == "Cursor" ? "com.todesktop.230313mzl4w4u92" : "com.microsoft.VSCode")
                    guard let apps else { HUD.show("\(p.app.lowercased()) isn’t here any more", bad: true); return .close }
                    NSWorkspace.outside?.open([URL(filePath: p.path)], withApplicationAt: apps, configuration: NSWorkspace.OpenConfiguration())
                    return .close
                }
            }
        }
        guard !q.isEmpty else { return all }
        return all.filter { Fuzzy.score(folded: Fuzzy.fold(q), in: Fuzzy.fold($0.title + " " + $0.sub)) != nil }
    }

    private static func row(_ id: String, _ title: String, _ sub: String, _ g: Glyph, _ verb: String, _ run: @escaping @MainActor () -> Outcome) -> Item {
        Item(id: "pick:" + id, title: title, sub: sub, picture: .glyph(g), actions: { [Action(id: "go", title: verb, glyph: .tick, key: .enter, run: run)] })
    }

    /// The editors keep this list themselves. Read only.
    nonisolated private static func recent() -> [(path: String, app: String)] {
        var out: [(path: String, app: String)] = []
        for (folder, app) in [("Code", "VS Code"), ("Cursor", "Cursor")] {
            let db = URL.applicationSupportDirectory.appending(path: "\(folder)/User/globalStorage/state.vscdb").path
            guard FileManager.default.fileExists(atPath: db),
                  let s = Shell.run("/usr/bin/sqlite3", ["-readonly", db, "select value from ItemTable where key='history.recentlyOpenedPathsList'"], limit: 4),
                  let j = try? JSONSerialization.jsonObject(with: Data(s.utf8)) as? [String: Any] else { continue }
            for e in j["entries"] as? [[String: Any]] ?? [] {
                guard let u = (e["folderUri"] as? String).flatMap(URL.init), u.isFileURL, FileManager.default.fileExists(atPath: u.path) else { continue }
                out.append((u.path, app))
            }
        }
        return out
    }
}

@MainActor enum Quick {
    static var clip: String? { NSPasteboard.general.string(forType: .string).flatMap { $0.isEmpty || $0.utf8.count > 5_000_000 ? nil : $0 } }

    /// Swaps what's on the clipboard for something made from it.
    static func turn(_ done: String, _ bad: String, _ f: (String) -> String?) -> Outcome {
        guard let t = clip else { HUD.show("copy some text first", bad: true); return .stay }
        guard let out = f(t) else { HUD.show(bad, bad: true); return .stay }
        Clip.copy(out)
        HUD.show(done)
        return .close
    }

    static var commands: [Command] {
        func text(_ id: String, _ title: String, _ words: [String], _ done: String, _ bad: String = "that didn’t work", _ f: @escaping (String) -> String?) -> Command {
            Command(id: "command:" + id, title: title, sub: "what you’ve copied", words: words, glyph: .text) { _ in turn(done, bad, f) }
        }
        func pick(_ id: String, _ title: String, _ sub: String, _ words: [String], _ k: Picks.Kind) -> Command {
            Command(id: "command:" + id, title: title, sub: sub, words: words, glyph: Picks.title(k).0, verb: "open command", safe: true) { _ in .go(.pick(k)) }
        }
        return [
            pick("case", "change case", "what you’ve copied", ["camel", "snake", "kebab", "uppercase", "lowercase", "title case"], .cases),
            text("json", "format json", ["pretty print", "beautify"], "tidied and copied", "that isn’t json") { TextTools.json($0) },
            text("minjson", "shrink json", ["minify", "compact"], "shrunk and copied", "that isn’t json") { TextTools.json($0, small: true) },
            text("plain", "remove formatting", ["plain text", "paste as plain", "strip style"], "now it’s plain text") { $0 },
            text("b64", "encode base64", ["base64"], "encoded and copied") { Data($0.utf8).base64EncodedString() },
            text("unb64", "decode base64", ["base64"], "decoded and copied", "that isn’t base64 text") { TextTools.unbase64($0) },
            text("urlencode", "encode for a link", ["url encode", "percent"], "encoded and copied") { $0.addingPercentEncoding(withAllowedCharacters: .alphanumerics.union(.init(charactersIn: "-._~"))) },
            text("urldecode", "decode a link", ["url decode", "percent"], "decoded and copied") { $0.removingPercentEncoding },
            Command(id: "command:count", title: "count words", sub: "what you’ve copied", words: ["word count", "characters", "letters"], glyph: .text) { _ in
                guard let t = clip else { HUD.show("copy some text first", bad: true); return .stay }
                let c = TextTools.count(t)
                HUD.show("\(c.words) words, \(c.letters) characters, \(c.lines) lines")
                return .close
            },
            Command(id: "command:lorem", title: "lorem ipsum", sub: "copies a paragraph", words: ["placeholder", "dummy text"], glyph: .doc) { _ in Clip.copy(TextTools.lorem); HUD.show("copied"); return .close },
            Command(id: "command:unix", title: "unix time", sub: "copies it, or turns one into a date", words: ["timestamp", "epoch"], glyph: .timer, ask: "a timestamp, or nothing for now") { t in
                if t.isEmpty { Clip.copy("\(Int(Date().timeIntervalSince1970))"); HUD.show("copied the time now"); return .close }
                guard let d = TextTools.date(unix: t) else { HUD.show("that isn’t a timestamp", bad: true); return .stay }
                let s = d.formatted(date: .abbreviated, time: .standard)
                Clip.copy(s)
                HUD.show(s.lowercased())
                return .close
            },
            Command(id: "command:qr", title: "make a qr code", sub: "from what you’ve copied", words: ["qr", "barcode"], glyph: .grid) { _ in
                guard let t = clip, let i = qr(t) else { HUD.show("copy a link or some short text first", bad: true); return .stay }
                return .after { FloatingCard.show(CodeCard(image: i, text: t), size: .init(width: 300, height: 352)) }
            },
            Command(id: "command:grab", title: "copy text from the screen", sub: "drag over anything", words: ["ocr", "text grab", "extract text", "recognise"], glyph: .camera) { _ in .after { grab() } },
            Command(id: "command:shot", title: "copy a screenshot", sub: "drag over an area", words: ["screen capture", "snip"], glyph: .camera) { _ in .after { shoot(["-ic"]) { _ in if NSPasteboard.general.canReadObject(forClasses: [NSImage.self]) { HUD.show("copied") } } } },
            Command(id: "command:clean", title: "clean the keyboard", sub: "keys do nothing for a while", words: ["wipe", "lock keyboard", "cleaning"], glyph: .keyboard) { _ in .after { Cleaning.shared.start() } },
            pick("output", "change sound output", "speakers, headphones", ["audio device", "airpods"], .output),
            pick("input", "change microphone", "sound input", ["audio input", "mic"], .input),
            pick("ports", "ports in use", "what’s listening on this mac", ["localhost", "kill port", "server"], .ports),
            pick("codes", "http status codes", "look one up", ["404", "500", "error code"], .codes),
            pick("projects", "recent code projects", "vs code and cursor", ["vscode", "editor", "workspace"], .projects),
            Command(id: "command:path", title: "copy finder path", sub: "the selected file, or the open folder", words: ["copy path", "file path"], glyph: .folder) { _ in finder { Clip.copy($0); HUD.show("path copied") }; return .close },
            Command(id: "command:terminal", title: "open terminal here", sub: "in the open finder folder", words: ["shell", "command line"], glyph: .term) { _ in
                finder { p in
                    var dir: ObjCBool = false
                    let at = FileManager.default.fileExists(atPath: p, isDirectory: &dir) && dir.boolValue ? p : (p as NSString).deletingLastPathComponent
                    NSWorkspace.outside?.open([URL(filePath: at)], withApplicationAt: URL(filePath: "/System/Applications/Utilities/Terminal.app"), configuration: NSWorkspace.OpenConfiguration())
                }
                return .close
            },
            Command(id: "command:speed", title: "test internet speed", sub: "apple’s test. uses a lot of data", words: ["speedtest", "wifi", "bandwidth"], glyph: .gauge, confirm: true) { _ in .go(.speed) },
        ]
    }

    private static func finder(_ then: @escaping @MainActor (String) -> Void) {
        let s = "tell application \"Finder\"\nif (count of (selection as list)) > 0 then return POSIX path of ((item 1 of (selection as list)) as alias)\nif (count of Finder windows) > 0 then return POSIX path of (target of front Finder window as alias)\nreturn POSIX path of (desktop as alias)\nend tell"
        Task {
            let p = await Task.detached { Shell.run("/usr/bin/osascript", ["-e", s], limit: 60)?.trimmingCharacters(in: .newlines) }.value
            if let p, !p.isEmpty { then(p.count > 1 && p.hasSuffix("/") ? String(p.dropLast()) : p) } else { HUD.show("finder didn’t answer. check automation in privacy settings", bad: true) }
        }
    }

    private static func qr(_ s: String) -> NSImage? {
        guard s.utf8.count <= 2000 else { return nil }
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8)
        f.correctionLevel = "M"
        guard let i = f.outputImage?.transformed(by: .init(scaleX: 12, y: 12)), let c = CIContext().createCGImage(i, from: i.extent) else { return nil }
        return NSImage(cgImage: c, size: .init(width: c.width, height: c.height))
    }

    private static func shoot(_ args: [String], _ done: @escaping @MainActor (Bool) -> Void) {
        Task { done(await Task.detached { Shell.run("/usr/sbin/screencapture", args, limit: 120) != nil }.value) }
    }

    private static func grab() {
        let file = Home.folder.appending(path: "grab-\(UUID().uuidString).png")
        shoot(["-i", "-x", file.path]) { _ in
            guard FileManager.default.fileExists(atPath: file.path) else { return }
            Task {
                let text = await Task.detached { () -> String in
                    defer { try? FileManager.default.removeItem(at: file) }
                    let r = VNRecognizeTextRequest()
                    r.recognitionLevel = .accurate
                    r.automaticallyDetectsLanguage = true
                    try? VNImageRequestHandler(url: file).perform([r])
                    return (r.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
                }.value
                if text.isEmpty { HUD.show("no text there", bad: true) } else { Clip.copy(text); HUD.show("text copied") }
            }
        }
    }

    static let codes: [(Int, String)] = [
        (100, "Continue"), (101, "Switching Protocols"), (103, "Early Hints"), (200, "OK"), (201, "Created"), (202, "Accepted"), (204, "No Content"), (206, "Partial Content"),
        (301, "Moved Permanently"), (302, "Found"), (303, "See Other"), (304, "Not Modified"), (307, "Temporary Redirect"), (308, "Permanent Redirect"),
        (400, "Bad Request"), (401, "Unauthorized"), (402, "Payment Required"), (403, "Forbidden"), (404, "Not Found"), (405, "Method Not Allowed"), (406, "Not Acceptable"), (408, "Request Timeout"), (409, "Conflict"), (410, "Gone"),
        (411, "Length Required"), (412, "Precondition Failed"), (413, "Content Too Large"), (414, "URI Too Long"), (415, "Unsupported Media Type"), (416, "Range Not Satisfiable"), (417, "Expectation Failed"), (418, "I'm a teapot"), (422, "Unprocessable Content"), (425, "Too Early"), (426, "Upgrade Required"), (428, "Precondition Required"), (429, "Too Many Requests"), (431, "Request Header Fields Too Large"), (451, "Unavailable For Legal Reasons"),
        (500, "Internal Server Error"), (501, "Not Implemented"), (502, "Bad Gateway"), (503, "Service Unavailable"), (504, "Gateway Timeout"), (505, "HTTP Version Not Supported"), (507, "Insufficient Storage"), (508, "Loop Detected"), (511, "Network Authentication Required"),
    ]
}

/// One small card in the middle of the screen. A click anywhere puts it away.
@MainActor enum FloatingCard {
    private static var panel: NSPanel?
    private static var watchers: [Any] = []

    static func show(_ v: some View, size: NSSize, closes: Bool = true) {
        close()
        let p = NSPanel(contentRect: .init(origin: .zero, size: size), styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.level = .statusBar
        p.hidesOnDeactivate = false
        p.isReleasedWhenClosed = false
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.contentView = NSHostingView(rootView: v.frame(width: size.width, height: size.height).background(Theme.window, in: .rect(cornerRadius: 26, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(Theme.over(0.12))).foregroundStyle(Theme.text).environment(\.colorScheme, .dark))
        let s = (NSScreen.main ?? NSScreen.screens.first)?.visibleFrame ?? .zero
        p.setFrameOrigin(.init(x: s.midX - size.width / 2, y: s.midY - size.height / 2))
        p.orderFrontRegardless()
        panel = p
        guard closes else { return }
        if let m = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown, .keyDown], handler: { _ in MainActor.assumeIsolated { close() } }) { watchers.append(m) }
        if let m = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseUp], handler: { e in MainActor.assumeIsolated { if e.window === panel { close() } }; return e }) { watchers.append(m) }
    }

    static func close() {
        watchers.forEach(NSEvent.removeMonitor)
        watchers = []
        panel?.orderOut(nil)
        panel = nil
    }
}

private struct CodeCard: View {
    let image: NSImage, text: String
    var body: some View {
        VStack(spacing: 14) {
            Image(nsImage: image).interpolation(.none).resizable().frame(width: 252, height: 252).padding(6).background(.white, in: .rect(cornerRadius: 14))
            Text(text.replacing("\n", with: " ")).font(.system(size: 12)).foregroundStyle(Theme.dim).lineLimit(1).truncationMode(.middle)
        }
        .padding(18)
    }
}

/// Swallows every key so you can wipe them. The mouse still works, and it always ends by itself.
@MainActor final class Cleaning {
    static let shared = Cleaning()
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var end: DispatchWorkItem?

    func start(_ seconds: Double = 45) {
        guard Permissions.shared.accessibility else { HUD.show("this needs accessibility", bad: true); return Permissions.shared.askForAccessibility() }
        guard tap == nil else { return }
        let kinds: CGEventMask = 1 << CGEventType.keyDown.rawValue | 1 << CGEventType.keyUp.rawValue | 1 << CGEventType.flagsChanged.rawValue | 1 << 14
        tap = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap, eventsOfInterest: kinds, callback: { _, _, _, _ in nil }, userInfo: nil)
        guard let tap else { return HUD.show("macos wouldn’t allow that", bad: true) }
        source = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        FloatingCard.show(CleanCard(until: Date().addingTimeInterval(seconds)), size: .init(width: 290, height: 168), closes: false)
        let w = DispatchWorkItem { Cleaning.shared.stop() }
        end = w
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: w)
    }

    func stop() {
        end?.cancel()
        if let tap { CGEvent.tapEnable(tap: tap, enable: false); CFMachPortInvalidate(tap) }
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        tap = nil; source = nil
        FloatingCard.close()
    }
}

private struct CleanCard: View {
    let until: Date
    var body: some View {
        VStack(spacing: 12) {
            Icon(.keyboard, 26)
            TimelineView(.periodic(from: .now, by: 1)) { t in Text("wipe away. keys come back in \(max(0, Int(until.timeIntervalSince(t.date).rounded(.up))))").font(.system(size: 13, weight: .medium)).monospacedDigit() }
            Pill("i’m done", strong: true) { Cleaning.shared.stop() }
        }
    }
}
