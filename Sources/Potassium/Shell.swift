import AppKit
import Darwin
import PotassiumCore
import SwiftUI

/// One terminal: a shell of its own, and the screen it draws on.
@MainActor @Observable final class Term: Identifiable {
    nonisolated let id: String
    private(set) var name: String
    private(set) var logo: String?
    private(set) var glyph = Glyph.term
    private(set) var running = false
    /// Something new was printed while you were looking at another tab.
    var fresh = false
    @ObservationIgnored let screen = VT(cols: 98, rows: 26)
    @ObservationIgnored var changed: () -> Void = {}
    @ObservationIgnored private(set) var folder: String
    @ObservationIgnored private(set) var program = ""
    /// Typed for you at the first prompt, but never run.
    @ObservationIgnored private var hint: String?
    @ObservationIgnored private var master: Int32 = -1
    @ObservationIgnored private var pid: pid_t = 0
    @ObservationIgnored private var source: DispatchSourceRead?
    @ObservationIgnored private var waiting = Data()
    @ObservationIgnored private var writer: DispatchSourceWrite?
    @ObservationIgnored private var looking = false

    init(id: String = UUID().uuidString, folder: String = NSHomeDirectory(), name: String? = nil, hint: String? = nil) {
        self.id = id; self.folder = folder; self.hint = hint
        self.name = name ?? "zsh"
        if hint != nil { logo = "claude" }
        screen.reply = { [weak self] s in self?.send(s) }
    }

    func start() {
        guard !running else { return }
        var env = ProcessInfo.processInfo.environment.filter { k, _ in !["POTASSIUM", "__", "CLAUDECODE", "CLAUDE_CODE_"].contains { k.hasPrefix($0) } }
        env["TERM"] = "xterm-256color"; env["COLORTERM"] = "truecolor"; env["TERM_PROGRAM"] = "potassium"; env["TERM_PROGRAM_VERSION"] = "1"
        if env["LANG"] == nil { env["LANG"] = "en_US.UTF-8" }
        let shell = env["SHELL"].flatMap { FileManager.default.isExecutableFile(atPath: $0) ? $0 : nil } ?? "/bin/zsh"
        env["SHELL"] = shell
        // everything is made ready first: after a fork, only the simplest calls are safe
        let args: [UnsafeMutablePointer<CChar>?] = [strdup("-" + (shell as NSString).lastPathComponent), nil]
        let vars: [UnsafeMutablePointer<CChar>?] = env.map { strdup("\($0.key)=\($0.value)") } + [nil]
        let path = strdup(shell), home = strdup(NSHomeDirectory()), at = strdup(folder)
        defer { (args + vars).forEach { free($0) }; free(path); free(home); free(at) }
        var size = winsize(ws_row: UInt16(screen.rows), ws_col: UInt16(screen.cols), ws_xpixel: 0, ws_ypixel: 0)
        let child = args.withUnsafeBufferPointer { a in vars.withUnsafeBufferPointer { v in
            let p = forkpty(&master, nil, nil, &size)
            if p == 0 {
                for f in Int32(3)..<1024 { Darwin.close(f) }
                signal(SIGPIPE, SIG_DFL)
                if chdir(at) != 0 { chdir(home) }
                execve(path, a.baseAddress, v.baseAddress)
                _exit(127)
            }
            return p
        } }
        guard child > 0 else { screen.feed("couldn’t start \(shell)\r\n"); changed(); return }
        pid = child
        running = true
        let fd = master
        _ = fcntl(fd, F_SETFD, FD_CLOEXEC)
        _ = fcntl(fd, F_SETFL, fcntl(fd, F_GETFL) | O_NONBLOCK)
        let s = DispatchSource.makeReadSource(fileDescriptor: fd, queue: .main)
        s.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.read() } }
        s.setCancelHandler { Darwin.close(fd) }
        s.resume()
        source = s
        if let hint {
            self.hint = nil
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in MainActor.assumeIsolated { if self?.busy == false { self?.send(hint) } } }
        }
    }

    /// Something other than the shell itself is running.
    var busy: Bool { running && tcgetpgrp(master) != pid }

    func stop() {
        guard running else { return }
        let job = tcgetpgrp(master)
        if job > 0, job != pid { kill(-job, SIGHUP) }
        kill(pid, SIGHUP)
        ended()
    }

    private func ended() {
        writer?.cancel(); writer = nil; waiting = Data()
        source?.cancel(); source = nil
        running = false; master = -1
        let p = pid
        DispatchQueue.global().async { var s: Int32 = 0; waitpid(p, &s, 0) }
    }

    // MARK: in and out

    func send(_ s: String) {
        guard running else { return }
        waiting.append(Data(s.utf8))
        drain()
    }

    /// Writes what fits, and waits for room for the rest, so a big paste can't freeze the app.
    private func drain() {
        while !waiting.isEmpty, master >= 0 {
            let n = waiting.withUnsafeBytes { Darwin.write(master, $0.baseAddress, min($0.count, 4096)) }
            if n > 0 { waiting.removeFirst(n); continue }
            if n < 0, errno == EINTR { continue }
            if n < 0, errno == EAGAIN {
                if writer == nil {
                    let w = DispatchSource.makeWriteSource(fileDescriptor: master, queue: .main)
                    w.setEventHandler { [weak self] in MainActor.assumeIsolated { self?.writer?.cancel(); self?.writer = nil; self?.drain() } }
                    w.resume()
                    writer = w
                }
                return
            }
            waiting = Data()
        }
    }

    private func read() {
        guard master >= 0 else { return }
        var b = [UInt8](repeating: 0, count: 65536)
        let n = Darwin.read(master, &b, b.count)
        if n <= 0 {
            if n < 0, errno == EINTR || errno == EAGAIN { return }
            ended()
            Terms.shared.finished(self)
            return
        }
        screen.feed(b[0..<n])
        if !Terms.shared.showing(self) { if !fresh { fresh = true } }
        changed()
        look()
    }

    func resize(_ c: Int, _ r: Int) {
        guard c != screen.cols || r != screen.rows, c > 4, r > 2 else { return }
        screen.resize(cols: c, rows: r)
        var size = winsize(ws_row: UInt16(r), ws_col: UInt16(c), ws_xpixel: 0, ws_ypixel: 0)
        if master >= 0 { _ = ioctl(master, TIOCSWINSZ, &size) }
        changed()
    }

    // MARK: what's running

    /// Soon after something is printed, sees what's in front now.
    private func look() {
        guard !looking else { return }
        looking = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in MainActor.assumeIsolated { self?.looking = false; self?.check() } }
    }

    private func check() {
        guard running else { return }
        let front = tcgetpgrp(master), idle = front == pid || front <= 0
        let at = Self.folder(of: pid) ?? folder
        let now = idle ? "" : Self.program(front)
        if at != folder || now != program { folder = at; program = now; if idle { screen.calm() }; Terms.shared.save() }
        var called = idle ? (at == NSHomeDirectory() ? "~" : (at as NSString).lastPathComponent) : now
        // programs like claude code name the window themselves. the mark in front is a spinner, and the icon says it better.
        if !idle {
            let t = screen.title.drop { !$0.isLetter && !$0.isNumber && !"~/.([".contains($0) }.trimmingCharacters(in: .whitespaces)
            if !t.isEmpty, now == "claude" || now == "codex" || now == "ssh" { called = t }
        }
        let (g, l) = Self.icon(now)
        if called != name { name = called }
        if g != glyph { glyph = g }
        if l != logo { logo = l }
    }

    private static func folder(of pid: pid_t) -> String? {
        var i = proc_vnodepathinfo()
        guard proc_pidinfo(pid, PROC_PIDVNODEPATHINFO, 0, &i, Int32(MemoryLayout<proc_vnodepathinfo>.size)) > 0 else { return nil }
        let s = withUnsafeBytes(of: &i.pvi_cdir.vip_path) { String(cString: $0.bindMemory(to: CChar.self).baseAddress!) }
        return s.isEmpty ? nil : s
    }

    /// The name it was started by, so claude is "claude" and not its version number.
    private static func program(_ pid: pid_t) -> String {
        var mib = [CTL_KERN, KERN_PROCARGS2, pid], size = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size > 4 else { return "" }
        var b = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &b, &size, nil, 0) == 0, size > 4 else { return "" }
        let count = b.withUnsafeBytes { $0.load(as: Int32.self) }
        let parts = b[4..<size].split(separator: 0, omittingEmptySubsequences: true).prefix(Int(count) + 1).map { String(decoding: $0, as: UTF8.self) }
        let args = parts.dropFirst().map { ($0 as NSString).lastPathComponent }
        guard var first = args.first else { return "" }
        if first.hasPrefix("-") { first.removeFirst() }
        // a script's name says more than what runs it
        if ["node", "bun", "deno", "python", "python3", "Python", "ruby", "bash", "sh", "zsh", "env"].contains(first), let script = args.dropFirst().first(where: { !$0.hasPrefix("-") }) {
            return (script as NSString).deletingPathExtension
        }
        return first
    }

    private static func icon(_ p: String) -> (Glyph, String?) {
        switch p {
        case "claude": (.spark, "claude")
        case "codex", "openai": (.spark, "openai")
        case "gemini": (.spark, "googlegemini")
        case "ollama": (.spark, "ollama")
        case "vim", "nvim", "vi", "nano", "emacs", "hx", "less", "man", "more": (.doc, nil)
        case "git", "gh", "lazygit", "tig": (.link, nil)
        case "ssh", "curl", "wget", "ping", "mosh": (.globe, nil)
        case "top", "htop", "btop": (.gauge, nil)
        case "npm", "npx", "pnpm", "yarn", "vite", "next", "make", "cargo", "swift", "swift-build", "xcodebuild", "go", "docker", "brew": (.hammer, nil)
        default: (.term, nil)
        }
    }
}

/// The row of tabs. What each was doing and where is saved; what's printed in them never is.
@MainActor @Observable final class Terms {
    static let shared = Terms()
    private(set) var all: [Term] = []
    private(set) var selected = ""
    var current: Term? { all.first { $0.id == selected } }

    private struct Saved: Codable { var id: String, folder: String, name: String, program: String }

    init() {
        let old = (Home.defaults.data(forKey: "terminalTabs")).flatMap { try? JSONDecoder().decode([Saved].self, from: $0) } ?? []
        all = old.prefix(20).map { Term(id: $0.id, folder: $0.folder, name: $0.name, hint: $0.program == "claude" ? "claude --continue" : nil) }
        selected = Home.defaults.string(forKey: "terminalTab") ?? ""
        if current == nil { selected = all.first?.id ?? "" }
    }

    func save() {
        if let d = try? JSONEncoder().encode(all.map { Saved(id: $0.id, folder: $0.folder, name: $0.name, program: $0.program) }) { Home.defaults.set(d, forKey: "terminalTabs") }
        Home.defaults.set(selected, forKey: "terminalTab")
    }

    /// A tab's shell starts the first time you look at it.
    func open() { if all.isEmpty { add() } else { pick(current ?? all[0]) } }

    func add(running line: String? = nil) {
        guard all.count < 20 else { return Feedback.no() }
        let t = Term(folder: current?.folder ?? NSHomeDirectory(), hint: line.map { $0 + "\r" })
        all.insert(t, at: (all.firstIndex { $0.id == selected } ?? all.count - 1) + 1)
        pick(t)
    }

    func pick(_ t: Term) {
        selected = t.id
        t.fresh = false
        t.start()
        save()
    }
    func pick(_ i: Int) { if all.indices.contains(i) { pick(all[i]) } }
    func step(_ by: Int) { if let i = all.firstIndex(where: { $0.id == selected }) { pick(all[(i + by + all.count) % all.count]) } }

    func close(_ t: Term) { t.stop(); finished(t) }

    /// Its shell has gone, so the tab goes too.
    func finished(_ t: Term) {
        guard let i = all.firstIndex(where: { $0.id == t.id }) else { return }
        all.remove(at: i)
        if selected == t.id {
            selected = ""
            if Launcher.shared.mode == .terminal {
                if all.isEmpty { Launcher.shared.leaveTerminal() } else { pick(all[min(i, all.count - 1)]) }
            } else { selected = all.isEmpty ? "" : all[min(i, all.count - 1)].id }
        }
        save()
    }

    func showing(_ t: Term) -> Bool { t.id == selected && Launcher.shared.mode == .terminal && LauncherWindow.shared.isOpen }
}

struct TabStrip: View {
    let m: Metrics
    @State private var over: String?
    private var tabs: Terms { .shared }

    var body: some View {
        HStack(spacing: 4 * m.s) {
            ScrollViewReader { p in
                ScrollView(.horizontal) {
                    HStack(spacing: 4 * m.s) { ForEach(Array(tabs.all.enumerated()), id: \.element.id) { i, t in tab(t, i) } }
                }
                .scrollIndicators(.never).onChange(of: tabs.selected, initial: true) { _, n in p.scrollTo(n) }
            }
            .fixedSize(horizontal: tabs.all.count < 5, vertical: false)
            Button { Feedback.tap(); tabs.add() } label: { Icon(.plus, 15 * m.s).foregroundStyle(Theme.dim).frame(width: 32 * m.s, height: 32 * m.s).contentShape(.rect) }
                .buttonStyle(Hover(radius: 9 * m.s)).help("new tab  ⌘T").accessibilityLabel("new tab")
            Spacer(minLength: 0)
        }
    }

    private func tab(_ t: Term, _ i: Int) -> some View {
        let on = t.id == tabs.selected
        return Button { Feedback.tap(); tabs.pick(t) } label: {
            HStack(spacing: 7 * m.s) {
                if let l = t.logo { AILogo(name: l, size: 13 * m.s) } else { Icon(t.glyph, 14 * m.s) }
                Text(t.name).font(.system(size: 12.5 * m.s, weight: .medium)).lineLimit(1).truncationMode(.tail)
                if t.fresh, !on { Circle().fill(Theme.dot).frame(width: 5, height: 5).accessibilityLabel("new output") }
            }
            .foregroundStyle(on ? Theme.text : Theme.dim)
            .padding(.leading, 10 * m.s).padding(.trailing, 24 * m.s).frame(height: 32 * m.s).frame(maxWidth: 190 * m.s).fixedSize(horizontal: true, vertical: false)
            .background(Theme.over(on ? 0.1 : over == t.id ? 0.05 : 0), in: .rect(cornerRadius: 9 * m.s, style: .continuous)).contentShape(.rect)
        }
        .buttonStyle(.plain)
        .overlay(alignment: .trailing) {
            Button { tabs.close(t) } label: { Icon(.close, 10 * m.s).foregroundStyle(Theme.dim).frame(width: 20 * m.s, height: 20 * m.s).contentShape(.rect) }
                .buttonStyle(Hover(radius: 6)).padding(.trailing, 3 * m.s).opacity(on || over == t.id ? 1 : 0).accessibilityLabel("close \(t.name)")
        }
        .onHover { over = $0 ? t.id : over == t.id ? nil : over }
        .help(i < 9 ? "\(t.name)  ⌘\(i + 1)" : t.name).accessibilityAddTraits(on ? .isSelected : [])
    }
}
