import CWindows
import Foundation
import PotassiumCore

/// What's typed, what it finds, and what happens when you pick something.
final class Launcher {
    static let shared = Launcher()
    private(set) var mode = Mode.root
    private(set) var typed = TypedText()
    private(set) var sections: [Section] = []
    private(set) var selected = 0
    /// The row that wants return pressing again.
    private(set) var asking: String?
    /// The actions menu: which one is picked, or nil when it's shut.
    private(set) var sheet: Int?
    private(set) var caretOn = true
    var scroll = 0.0
    private let usage = UsageStore(path: Home.folder.appendingPathComponent("usage.json").path)

    var query: String { typed.text.trimmingCharacters(in: .whitespaces) }
    var rows: [Item] { sections.flatMap(\.items) }
    var current: Item? { let r = rows; return r.indices.contains(selected) ? r[selected] : nil }

    // MARK: opening and closing

    func summon() {
        if pw_visible() != 0 { return close() }
        go(.root)
        Apps.shared.refresh()
        caretOn = true
        pw_show()
        Beat.set()
    }

    func close(giveBack: Bool = true) {
        Files.shared.stop()
        pw_hide(giveBack ? 1 : 0)
        Beat.set()
    }

    func beat() { caretOn.toggle(); if mode == .root, query.isEmpty, !Timers.shared.all.isEmpty || Awake.on { sections = results() }; pw_redraw() }

    func go(_ m: Mode, _ text: String = "") {
        if mode == .files { Files.shared.stop() }
        mode = m
        typed.set(text)
        changed()
    }

    func type(_ s: String) { typed.insert(s); changed() }

    private func changed() {
        selected = 0
        scroll = 0
        asking = nil
        sheet = nil
        caretOn = true
        if mode == .files { Files.shared.look(query) }
        if mode == .root, calculator.wantsRates(query) || (!Rates.shared.current.isEmpty && calculator.answer(query)?.outputTag == "currency") { Rates.shared.refreshIfOld { [weak self] in self?.rebuild() } }
        rebuild()
    }

    func rebuild() {
        let keep = selected > 0 ? current?.id : nil
        sections = results()
        if let keep, let i = rows.firstIndex(where: { $0.id == keep }) { selected = i }
        selected = max(0, min(selected, rows.count - 1))
        pw_redraw()
    }

    private var calculator: Calculator { Calculator(rates: Rates.shared.current) }

    var placeholder: String {
        switch mode {
        case .root: "search for apps and commands…"
        case .windows: "search open windows…"
        case .clips: "search what you’ve copied…"
        case .files: "search your files…"
        case .emoji: "search emoji and symbols…"
        case .settings: "settings"
        case .shortcuts: "which keys should open potassium?"
        case .cases: "search change case…"
        case .codes: "search http status codes…"
        case .argument(let id): Commands.find(id)?.ask ?? ""
        }
    }

    /// When there's nothing to list.
    var nothing: String {
        switch mode {
        case .files: query.count < 2 ? "type at least two letters" : Files.shared.looking ? "looking…" : "nothing called that in your folders"
        case .clips where query.isEmpty: "nothing copied yet"
        case .windows where query.isEmpty: "no windows are open"
        default: "nothing found"
        }
    }

    // MARK: what to show

    private func results() -> [Section] {
        switch mode {
        case .root: return query.isEmpty ? home() : found()
        case .windows: return sect("open windows", matching(windowItems()))
        case .clips: return clips()
        case .files: return sect("files", Files.shared.found.map(fileItem))
        case .emoji: return sect("", EmojiIndex.shared.search(query, limit: 60).map(emojiItem))
        case .settings: return sect("", matching(settings()))
        case .shortcuts: return sect("", Settings.shortcuts.enumerated().map { n, c in
            Item(id: "shortcut:\(n)", title: c.caps.joined(separator: " "), kind: Store.shared.inUse == c ? "in use" : "", picture: .glyph(.keyboard), actions: [Action(title: "use this", glyph: .tick, key: .enter) {
                let old = Store.shared.settings.shortcut
                Store.shared.change { $0.shortcut = n }
                if Store.shared.takeShortcut() != c {
                    Store.shared.change { $0.shortcut = old }
                    Store.shared.takeShortcut()
                    HUD.show("another app is using that one", bad: true)
                    return .stay
                }
                Tray.fill()
                HUD.show("\(c.caps.joined(separator: " ")) opens potassium")
                return .go(.settings)
            }])
        })
        case .cases:
            guard let t = Clip.text else { return sect("", [Item(id: "none", title: "copy some text first", picture: .glyph(.clip))]) }
            return sect("change case", matching(TextTools.Case.allCases.map { c in
                let out = TextTools.turn(t, to: c)
                return Item(id: "case:" + c.rawValue, title: Self.line(out), kind: c.rawValue, picture: .glyph(.text), actions: [Action(title: "copy", glyph: .copy, key: .enter) { Commands.copied(out) }])
            }))
        case .codes: return sect("http status codes", matching(Commands.codes.map { c, name in
            Item(id: "http:\(c)", title: "\(c)  \(name)", kind: c < 200 ? "wait" : c < 300 ? "fine" : c < 400 ? "elsewhere" : c < 500 ? "your request" : "their server", picture: .glyph(.globe),
                 actions: [Action(title: "copy", glyph: .copy, key: .enter) { Commands.copied("\(c) \(name)") }])
        }))
        case .argument(let id): return Commands.find(id).map { sect("", [commandItem($0, argument: query)]) } ?? []
        }
    }

    private func sect(_ title: String, _ items: [Item]) -> [Section] { items.isEmpty ? [] : [Section(title: title, items: items)] }
    private func matching(_ all: [Item]) -> [Item] {
        guard !query.isEmpty else { return all }
        let q = Fuzzy.fold(query)
        return all.filter { Fuzzy.score(folded: q, in: Fuzzy.fold($0.title + " " + $0.sub + " " + $0.kind)) != nil }
    }
    private static func line(_ s: String) -> String { String(s.prefix(160)).split(whereSeparator: \.isWhitespace).joined(separator: " ") }

    private static let handy = ["files", "clips", "windows", "emoji", "timer", "settings"].map { "command:" + $0 }

    private func home() -> [Section] {
        var out = sect("ongoing", Timers.shared.all.map { t in
            Item(id: "timer:\(t.id)", title: t.label, sub: Timers.left(t.ends), kind: "timer", picture: .glyph(.timer), actions: [Action(title: "stop timer", glyph: .close, key: .enter, confirm: true) { Timers.shared.remove(t.id); return .stay }])
        } + (Awake.on ? [Item(id: "awake", title: "staying awake", sub: Awake.ends.map { Timers.left($0) + " left" } ?? "until you switch it off", kind: "keep awake", picture: .glyph(.coffee),
                              actions: [Action(title: "switch off", glyph: .close, key: .enter) { Awake.stop(); return .stay }])] : []))
        let top = usage.top(20).compactMap(item).prefix(6).map { $0 }
        out += sect("suggestions", top)
        let shown = Set(top.map(\.id))
        out += sect("commands", Self.handy.filter { !shown.contains($0) }.compactMap(Commands.find).map { commandItem($0) })
        return out + sect("applications", Apps.shared.all.filter { !shown.contains("app:" + $0.id) }.sorted { $0.folded < $1.folded }.map(appItem))
    }

    private func item(_ id: String) -> Item? {
        if id.hasPrefix("app:") { return Apps.shared.all.first { "app:" + $0.id == id }.map(appItem) }
        return Commands.find(id).map { commandItem($0) }
    }

    private func rank(_ id: String, _ names: [String], _ q: String) -> Double? {
        var best = Fuzzy.score(folded: q, in: names[0])
        // its whole name, typed out, comes before longer names that start the same
        if names[0] == q { best = 1.2 }
        for n in names.dropFirst() { if let s = Fuzzy.score(folded: q, in: n), s * 0.94 > best ?? 0 { best = s * 0.94 } }
        return best.map { $0 + usage.boost(id, query: q) * 0.35 }
    }

    /// "volume 40": the command and what to give it, in one go.
    private func inline(_ c: Command, _ q: String) -> String? {
        for n in [c.title] + c.words + [c.title.replacing("search ", with: "").replacing("set ", with: "")] where q.hasPrefix(n + " ") {
            let rest = query.dropFirst(n.count + 1).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return rest }
        }
        return nil
    }

    private func found() -> [Section] {
        let text = query, q = Fuzzy.fold(text)
        if text.hasPrefix(":") { return sect("emoji", text.count > 1 ? EmojiIndex.shared.search(String(text.dropFirst()), limit: 8).map(emojiItem) : []) }
        var out: [Section] = []
        if let a = calculator.answer(text) {
            out += sect("calculator", [Item(id: "calc", title: a.output, calc: a, actions: [
                Action(title: "copy answer", glyph: .copy, key: .enter) { Commands.copied(a.copy) },
                Action(title: "copy the sum too", glyph: .calc, key: .ctrlEnter) { Commands.copied("\(a.input) = \(a.output)") },
            ])])
        }
        let asked = Phrase.read(text).flatMap(phrase)
        if let asked { out += sect("do it", [asked.item]) }

        var scored: [(Double, Item)] = []
        for a in Apps.shared.all { if let s = rank("app:" + a.id, [a.folded], q) { scored.append((s, appItem(a))) } }
        for c in Commands.all where asked?.instead.contains(c.id) != true {
            if let s = rank(c.id, [c.title] + c.words, q) { scored.append((s, commandItem(c))) }
            else if c.ask != nil, let rest = inline(c, q) { scored.append((1.2, commandItem(c, argument: rest))) }
        }
        if text.count > 1 { for w in windowItems() { if let s = Fuzzy.score(folded: q, in: Fuzzy.fold(w.title)), s > 0.5 { scored.append((s * 0.9, w)) } } }
        scored.sort { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1.title < $1.1.title }
        // a clear winner pushes out the vague ones
        if let best = scored.first?.0, best >= 0.8 { scored.removeAll { $0.0 < 0.6 } }
        var top = scored.prefix(8).map(\.1)
        if let u = WebAddress.url(from: text) {
            top.insert(Item(id: "url", title: "open " + text, kind: "web address", picture: .glyph(.globe), actions: [
                Action(title: "open in browser", key: .enter) { Win.open(u); return .leave },
                Action(title: "copy link", glyph: .copy, key: .ctrl("c")) { Commands.copied(u.absoluteString) },
            ]), at: 0)
        }
        out += sect("results", top)
        var use = [Commands.find("command:web")!, Commands.find("command:youtube")!].map { commandItem($0, argument: text, prefix: "use:") }
        use.insert(Item(id: "use:files", title: "search files", sub: text, picture: .glyph(.search), actions: [Action(title: "search files", glyph: .search, key: .enter) { [weak self] in self?.go(.files, text); return .stay }]), at: 1)
        return out + sect("use “\(Self.line(text))” with…", use)
    }

    private func clips() -> [Section] {
        guard Store.shared.settings.clipboard else {
            return sect("", [Item(id: "clips:on", title: "turn on clipboard history", sub: "kept on this pc, and forgotten when potassium quits", picture: .glyph(.clip), actions: [Action(title: "turn on", glyph: .tick, key: .enter) {
                Store.shared.change { $0.clipboard = true }
                return .stay
            }])])
        }
        let q = Fuzzy.fold(query)
        return sect("clipboard history", Clips.shared.all.filter { q.isEmpty || Fuzzy.fold($0).contains(q) }.enumerated().map { n, t in
            Item(id: "clip:\(n)", title: Self.line(t), kind: t.contains(where: \.isNewline) ? "\(TextTools.count(t).lines) lines" : "", picture: .glyph(WebAddress.url(from: t) != nil ? .link : .text), actions: [
                Action(title: "paste", glyph: .clip, key: .enter) { Clip.copy(t); return .after { pw_paste() } },
                Action(title: "copy", glyph: .copy, key: .ctrl("c")) { Commands.copied(t) },
                Action(title: "forget it", glyph: .trash, key: .ctrl("d")) { Clips.shared.remove(t); return .stay },
                Action(title: "forget everything", glyph: .trash, confirm: true) { Clips.shared.clear(); return .stay },
            ])
        })
    }

    private func settings() -> [Item] {
        let s = Store.shared.settings
        func flip(_ id: String, _ title: String, _ sub: String, _ glyph: Glyph, _ on: Bool, _ run: @escaping () -> Void) -> Item {
            Item(id: "set:" + id, title: title, sub: sub, kind: on ? "on" : "off", picture: .glyph(glyph), actions: [Action(title: on ? "turn off" : "turn on", glyph: .tick, key: .enter) { run(); Tray.fill(); return .stay }])
        }
        return [
            Item(id: "set:shortcut", title: "shortcut", sub: "opens potassium from anywhere", kind: Store.shared.inUse?.caps.joined(separator: " ") ?? "none", picture: .glyph(.keyboard), actions: [Action(title: "change", glyph: .keyboard, key: .enter) { .go(.shortcuts) }]),
            flip("login", "start with windows", "quietly, in the tray", .power, pw_at_login() != 0) { Tray.toggleLogin() },
            flip("clips", "clipboard history", "kept on this pc, and forgotten when potassium quits", .clip, s.clipboard) {
                Store.shared.change { $0.clipboard.toggle() }
                if !Store.shared.settings.clipboard { Clips.shared.clear() }
            },
            flip("rates", "currency rates", "from ecb.europa.eu, when you type a currency sum. the sum isn’t sent", .coin, s.rates) {
                Store.shared.change { $0.rates.toggle() }
                if !Store.shared.settings.rates { Rates.shared.forget() }
            },
            Item(id: "set:forget", title: "forget what i use", sub: "clears what it has learnt about ranking", picture: .glyph(.history), actions: [Action(title: "forget", glyph: .trash, key: .enter, confirm: true) { [weak self] in self?.usage.clear(); HUD.show("forgotten"); return .stay }]),
        ]
    }

    // MARK: rows

    private func appItem(_ a: App) -> Item {
        Item(id: "app:" + a.id, title: a.name, kind: "application", picture: .file(a.path), learns: true, actions: [Action(title: "open", key: .enter) {
            if !Win.open(a.path) { HUD.show("windows wouldn’t open \(a.name.lowercased())", bad: true) }
            return .leave
        }])
    }

    private func commandItem(_ c: Command, argument: String = "", prefix: String = "") -> Item {
        let waits = c.ask != nil && argument.isEmpty, here = mode == .argument(c.id)
        return Item(id: prefix + c.id, title: c.title, sub: argument.isEmpty ? c.sub : argument, kind: prefix.isEmpty ? c.state?() ?? "command" : "", picture: .glyph(c.glyph), learns: prefix.isEmpty, tab: waits && !here ? c.id : nil,
                    actions: [Action(title: waits ? (here ? "type something" : "next") : c.verb, key: .enter, confirm: c.confirm) { waits ? (here ? .stay : .go(.argument(c.id))) : c.run(argument) }])
    }

    private func windowItems() -> [Item] {
        (Home.testing ? [] : Win.windows).map { w in
            Item(id: "window:\(w.handle)", title: w.title, sub: (w.exe.split(separator: "\\").last.map(String.init) ?? "").lowercased().replacing(".exe", with: ""), kind: "window", picture: .file(w.exe), actions: [
                Action(title: "switch to it", glyph: .window, key: .enter) { pw_window_front(w.handle); return .leave },
                Action(title: "close window", glyph: .close, key: .ctrl("w")) { pw_window_close(w.handle); return .close },
            ])
        }
    }

    private func fileItem(_ f: FoundFile) -> Item {
        Item(id: "file:" + f.path, title: f.name, sub: Files.short(f.path), kind: f.folder ? "folder" : "", picture: .file(f.path), actions: [
            Action(title: "open", key: .enter) { if !Win.open(f.path) { HUD.show("nothing here opens that", bad: true) }; return .leave },
            Action(title: "show in explorer", glyph: .folder, key: .ctrlEnter) { _ = Win.with(f.path) { pw_reveal($0) }; return .leave },
            Action(title: "copy path", glyph: .copy, key: .ctrl("c")) { Commands.copied(f.path, "path copied") },
        ])
    }

    private func emojiItem(_ e: Emoji) -> Item {
        Item(id: "emoji:" + e.text, title: e.name, picture: .text(e.text), actions: [
            Action(title: "paste", glyph: .clip, key: .enter) { Clip.copy(e.text); return .after { pw_paste() } },
            Action(title: "copy", glyph: .copy, key: .ctrl("c")) { Commands.copied(e.text) },
        ])
    }

    // MARK: plain sentences

    static func span(_ s: Double, joined: Bool = false) -> String {
        let n = Int(s.rounded()), parts = [(n / 3600, "hour"), (n % 3600 / 60, "minute"), (n % 60, "second")].filter { $0.0 > 0 }
        return parts.map { "\($0.0) \($0.1)" + (joined || $0.0 == 1 ? "" : "s") }.joined(separator: " ")
    }
    private static func clock(_ s: Double) -> String { Date().addingTimeInterval(s).formatted(date: .omitted, time: .shortened).lowercased() }

    private func phrase(_ p: Phrase) -> (item: Item, instead: [String])? {
        func row(_ title: String, _ sub: String, _ glyph: Glyph, _ verb: String, _ instead: [String], _ run: @escaping () -> Outcome) -> (Item, [String]) {
            (Item(id: "asked", title: title, sub: sub, kind: "command", picture: .glyph(glyph), actions: [Action(title: verb, key: .enter, run: run)]), instead.map { "command:" + $0 })
        }
        switch p {
        case .timer(let s, let label):
            return row("start a \(Self.span(s, joined: true)) timer", (label.isEmpty ? "" : label + "  ·  ") + "ends at \(Self.clock(s))", .timer, "start timer", ["timer"]) { Timers.shared.add(s, label); HUD.show("timer set"); return .close }
        case .stopTimers:
            let n = Timers.shared.all.count
            return row(n == 1 ? "stop the timer" : "stop all timers", n == 0 ? "none running" : "\(n) running", .timer, "stop", ["timer"]) { Timers.shared.clear(); return .close }
        case .awake(let s):
            return row(s.map { "keep your pc awake for \(Self.span($0))" } ?? "keep your pc awake", s.map { "until " + Self.clock($0) } ?? "until you switch it off", .coffee, "stay awake", ["awake"]) { Awake.start(s); HUD.show("staying awake"); return .close }
        case .sleepAgain: return row("let your pc sleep again", Awake.on ? "staying awake now" : "nothing’s stopping it", .coffee, "switch off", ["awake"]) { Awake.stop(); HUD.show("your pc can sleep again"); return .close }
        case .volume(let n): return row("set the volume to \(n)%", Win.volume.map { "\($0)% now" } ?? "", .sound, "set volume", ["volume"]) { Commands.find("command:volume")?.run("\(n)") ?? .close }
        case .louder: return row("turn it up", Win.volume.map { "\($0)% now" } ?? "", .sound, "louder", ["volumeup"]) { Commands.nudge(6) }
        case .quieter: return row("turn it down", Win.volume.map { "\($0)% now" } ?? "", .sound, "quieter", ["volumedown"]) { Commands.nudge(-6) }
        case .mute(let on): return row(on ? "mute the sound" : "turn the sound back on", "", on ? .mute : .sound, on ? "mute" : "unmute", ["mute"]) { Commands.mute(on) }
        case .dark(let on): return row(on ? "switch to dark mode" : "switch to light mode", "", .moon, "switch", ["dark"]) { pw_set_dark(on ? 1 : 0); return .close }
        // windows only has the one key for both
        case .play: return row("play or pause", "media", .play, "press it", ["play"]) { pw_press(Key.play); return .close }
        case .command(let id):
            guard var i = Commands.find(id).map({ commandItem($0) }) else { return nil }
            i.learns = false
            return (i, [id])
        case .define(let w): return row("look up “\(w)”", "opens your browser", .text, "look up", []) { Win.search("https://en.wiktionary.org/wiki/", w); return .leave }
        case .download(let l): return row("download it in your browser", l, .tray, "download", []) { if let u = WebAddress.url(from: l) { Win.open(u) }; return .leave }
        }
    }

    // MARK: keys

    func pick(_ i: Int) { selected = i; run(0) }

    func run(_ n: Int) {
        guard let item = current, item.actions.indices.contains(n) else { return }
        let a = item.actions[n]
        if a.confirm, asking != item.id + a.title { asking = item.id + a.title; pw_redraw(); return }
        asking = nil
        if item.learns { usage.record(item.id, query: mode == .root ? query : "") }
        let was = (mode, typed.text)
        switch a.run() {
        case .close: close()
        case .leave: close(giveBack: false)
        case .go(let m): go(m)
        case .after(let f): close(); f()
        case .stay: sheet = nil; if was == (mode, typed.text) { rebuild() }
        }
    }

    private func select(_ by: Int) {
        asking = nil
        if let s = sheet { sheet = min(max(0, s + by), max(0, (current?.actions.count ?? 1) - 1)); return pw_redraw() }
        let n = rows.count
        guard n > 0 else { return }
        selected = abs(by) == 1 ? (selected + by + n) % n : min(max(0, selected + by), n - 1)
        Draw.follow = true
        pw_redraw()
    }

    func point(_ i: Int) { if selected != i, sheet == nil { selected = i; asking = nil; pw_redraw() } }

    func pointSheet(_ i: Int) { if sheet != i { sheet = i; asking = nil; pw_redraw() } }

    func back() {
        if sheet != nil { sheet = nil; return pw_redraw() }
        switch mode {
        case .root: query.isEmpty ? close() : go(.root)
        case .shortcuts: go(.settings)
        default: go(.root)
        }
    }

    func toggleSheet() { sheet = sheet == nil && current?.actions.isEmpty == false ? 0 : nil; pw_redraw() }

    /// True when it was used, so windows doesn't also type it.
    func key(_ k: Int32, _ mods: Int32) -> Bool {
        let ctrl = mods == 1 || mods == 3, shift = mods & 2 != 0
        caretOn = true
        // altgr types letters on a lot of keyboards, and arrives as ctrl and alt together
        if mods & 5 == 5 { return false }
        switch k {
        case Key.escape: back(); return true
        case Key.up: select(-1); return true
        case Key.down: select(1); return true
        case Key.pageUp: select(-8); return true
        case Key.pageDown: select(8); return true
        case Key.tab:
            if let id = current?.tab { go(.argument(id)) } else { select(shift ? -1 : 1) }
            return true
        case Key.enter where mods == 0: run(sheet ?? 0); return true
        case Key.left, Key.right, Key.home, Key.end:
            guard mods & 4 == 0 else { return false }
            let step: TypedText.Step = k == Key.home ? .start : k == Key.end ? .end : k == Key.left ? (ctrl ? .wordLeft : .left) : (ctrl ? .wordRight : .right)
            typed.move(step, selecting: shift)
            pw_redraw()
            return true
        case Key.back:
            if typed.letters.isEmpty { if mode != .root { back() } } else { typed.delete(ctrl ? .wordLeft : .left); changed() }
            return true
        case Key.delete where !typed.letters.isEmpty: typed.delete(ctrl ? .wordRight : .right); changed(); return true
        default: break
        }
        guard mods != 0, mods != 2 else { return false }
        if ctrl, !shift {
            switch k {
            case Key.letter("k"): toggleSheet(); return true
            case Key.letter("a"): typed.selectAll(); pw_redraw(); return true
            case Key.letter("v"): if let t = Clip.text { type(t.trimmingCharacters(in: .newlines)) }; return true
            case Key.letter("c") where !typed.selected.isEmpty: Clip.copy(typed.selected); return true
            case Key.letter("x") where !typed.selected.isEmpty: Clip.copy(typed.selected); typed.delete(.left); changed(); return true
            default: break
            }
        }
        if let n = current?.actions.firstIndex(where: { $0.key == Combo(key: k, mods: mods) }) { run(n); return true }
        // nothing else with ctrl held should turn into a letter
        return ctrl
    }

    func putCaret(_ n: Int, selecting: Bool) { typed.put(at: n, selecting: selecting); caretOn = true; pw_redraw() }
}
