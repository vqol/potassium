import AppKit
import Observation
import PotassiumCore
import SwiftUI

@MainActor @Observable
final class Launcher {
    static let shared = Launcher()

    enum Mode: Equatable {
        case root, files(String), windows, menus, emoji, clips, snippets, chats, system, speed, loads, time, walls, shop, uninstall(AppEntry?), dictionary(String), extra(Extra), arrange, ai(String), pick(Picks.Kind), web(URL), terminal
        case recents(AppEntry), argument(String)
        case alias(String, String), hotkey(String, String), keyword(String)
    }

    private(set) var mode = Mode.root
    private(set) var query = ""
    private(set) var sections: [Sect] = []
    private(set) var selected = 0
    private(set) var filter = FileFilter.names
    private(set) var chatFilter = ChatFilter.all
    private(set) var sheet: Sheet?
    private(set) var sheetQuery = ""
    private(set) var sheetIndex = 0
    private(set) var confirming: String?
    @ObservationIgnored private var everything = false     // every app and command, until it closes
    private(set) var loading = false
    private(set) var emoji: [(title: String, items: [Emoji])] = []
    private(set) var clash: String?
    /// Changes whenever the text field should take the new text and select it.
    private(set) var focusTick = 0

    @ObservationIgnored private var back: [(Mode, String)] = []
    @ObservationIgnored private var moved = false
    @ObservationIgnored private var fileHits: [FileHit] = []
    @ObservationIgnored private var windows: [Reach.Window] = []
    @ObservationIgnored private var menus: [Reach.MenuItem] = []
    @ObservationIgnored private var copiedLink: URL?
    @ObservationIgnored private var ongoing: [String] = []
    @ObservationIgnored private var jobClock: Timer?
    @ObservationIgnored var seenClip = NSPasteboard.general.changeCount
    @ObservationIgnored private(set) var front: NSRunningApplication?
    @ObservationIgnored let search = FileSearch()
    @ObservationIgnored let usage = UsageStore(path: Home.folder.appending(path: "usage.sqlite").path)
    @ObservationIgnored var close: () -> Void = {}
    @ObservationIgnored var peek: (String) -> Void = { _ in }

    static let columns = 12
    private var prefs: Prefs { Store.shared.prefs }

    // MARK: opening

    func open(_ start: Mode = .root, query text: String = "") {
        let f = NSWorkspace.shared.frontmostApplication
        front = f?.processIdentifier == ProcessInfo.processInfo.processIdentifier ? NSWorkspace.shared.menuBarOwningApplication : f
        back = []
        sheet = nil
        lookForLink()
        AppIndex.shared.refresh { [weak self] in self?.rebuild() }
        enter(start, text)
        if start != .root { back = [(.root, "")] }
    }

    func closed() {
        jobClock?.invalidate()
        jobClock = nil
        leave(.root)
        search.cancel()
        sheet = nil
        confirming = nil
        back = []
        copiedLink = nil
        mode = .root
        query = ""
        sections = []
        emoji = []
        fileHits = []
        windows = []
        menus = []
    }

    func go(_ m: Mode, _ text: String = "") {
        back.append((mode, query))
        enter(m, text)
    }

    /// False when there's nowhere left to go back to.
    @discardableResult
    func goBack() -> Bool {
        guard let (m, q) = back.popLast() else { return false }
        Feedback.tap()
        enter(m, q)
        return true
    }

    private func enter(_ m: Mode, _ text: String) {
        // asking ai goes to the chat, with anything already typed left for you to send
        if m == .argument("command:ai") {
            // your chats come first; anything already typed goes straight into a new one
            if text.isEmpty { return enter(.chats, "") }
            Asker.settle()
            return enter(.ai(""), text)
        }
        leave(m)
        everything = false
        search.cancel()
        sheet = nil
        confirming = nil
        clash = nil
        loading = false
        filter = .names
        fileHits = []
        emoji = []
        mode = m
        query = text
        if case .files(let q) = m, !q.isEmpty { query = q; mode = .files("") }
        if case .dictionary(let q) = m { query = q; mode = .dictionary("") }
        if case .alias(let id, _) = m { query = prefs.aliases[id] ?? "" }
        if case .keyword(let e) = m { query = prefs.emojiWords[e]?.joined(separator: ", ") ?? "" }
        focusTick += 1
        switch m {
        case .files, .recents: search.checkIndex { [weak self] in self?.changed() }
        case .windows: loadWindows()
        case .menus: loadMenus()
        case .pick(let k):
            loading = k == .ports || k == .projects
            Picks.load(k) { [weak self] in if self?.mode == m { self?.loading = false; self?.rebuild() } }
        case .web(let u): MiniWeb.shared.open(u)
        case .terminal: Terms.shared.open()
        case .chats: Chats.shared.load()
        case .speed: SpeedTest.shared.start()
        case .loads: Loads.shared.load()
        case .time: ScreenTime.shared.load()
        case .walls: Walls.shared.open()
        case .shop: loading = true; Market.shared.open(); loading = Market.shared.looking
        case .uninstall(let a?): Uninstall.shared.look(a)
        case .extra(let e): e.fresh()
        case .root:
            watchJobs()
            Extra.allCases.filter { $0.shows(.home) }.forEach { $0.fresh() }
        case .ai(let q):
            Task { await AIModels.shared.load() }
            if !q.isEmpty { query = ""; mode = .ai(""); Asker.fresh(); Asker.shared.ask(q) }
        default: break
        }
        changed()
        Asks.shared.place()
    }

    // MARK: typing

    func type(_ s: String) {
        guard s != query else { return }
        query = s
        confirming = nil
        if sheet != nil { sheet = nil }
        changed()
    }

    /// Stops the page or lets the terminal wind down when you go somewhere else.
    private func leave(_ next: Mode) {
        if case .web = mode { if case .web = next {} else { MiniWeb.shared.close() } }
        // going back stops it, as it uses data. just hiding the launcher lets it finish
        if mode == .speed, next != .speed, LauncherWindow.shared.isOpen { SpeedTest.shared.stop() }
    }

    /// A new terminal tab that runs one of our own commands.
    func terminal(running line: String) { go(.terminal); Terms.shared.add(running: line) }

    func leaveTerminal() { if !goBack() { enter(.root, "") } }

    /// What was typed in the browser's bar: an address, or something to search for.
    private func visit(_ s: String) {
        var ok = CharacterSet.urlQueryAllowed
        ok.remove(charactersIn: "&+=?#/")
        guard let u = WebAddress.url(from: s) ?? s.addingPercentEncoding(withAllowedCharacters: ok).flatMap({ URL(string: Store.engines[min(prefs.engine, Store.engines.count - 1)].url + $0) }) else { return Feedback.no() }
        type("")
        focusTick += 1
        MiniWeb.shared.open(u)
    }

    private func changed() {
        moved = false
        selected = 0
        switch mode {
        case .root:
            if !wantsFiles { search.cancel(); fileHits = [] } else {
                // keep what still matches, so rows don't blink while the new search runs
                let q = Fuzzy.fold(trimmed)
                fileHits = fileHits.filter { Fuzzy.score(folded: q, in: Fuzzy.fold($0.name)) != nil }
                if trimmed.hasPrefix("~") || trimmed.hasPrefix("/") { browse(trimmed) }
                else { search.find(trimmed, filter: .names, limit: 5) { [weak self] in self?.fileHits = $0; self?.rebuild() } }
            }
            if prefs.calculator, prefs.rates, calculator.wantsRates(query) || currencyIsStale { Rates.shared.refreshIfOld { [weak self] in self?.rebuild() } }
        case .files:
            loading = fileHits.isEmpty
            if trimmed.isEmpty { search.noIndex ? browse(FileSearch.root + "/") : search.recents { [weak self] in self?.took($0) } }
            else if trimmed.hasPrefix("~") || trimmed.hasPrefix("/") { browse(trimmed) }
            else if search.noIndex {
                search.walk(trimmed, filter: filter, limit: 60) { [weak self] hits, last in
                    self?.took(hits)
                    if !last, hits.isEmpty { self?.loading = true }
                }
            } else { search.find(trimmed, filter: filter, limit: 60) { [weak self] in self?.took($0) } }
        case .recents(let app):
            if fileHits.isEmpty { loading = true; search.recents(for: app) { [weak self] in self?.took($0) } }
        case .extra(let e): if let g = e.got, g.search { Market.shared.look(g, trimmed) }
        default: break
        }
        rebuild()
    }

    private func took(_ hits: [FileHit]) {
        fileHits = hits
        loading = false
        rebuild()
    }

    private func browse(_ text: String) {
        let full = FileRules.full(text == "~" ? "~/" : text)
        let cut = full.lastIndex(of: "/")!
        let folder = String(full[...cut]), name = String(full[full.index(after: cut)...])
        search.list(folder, matching: name) { [weak self] hits in
            guard let self else { return }
            took(mode == .root ? Array(hits.prefix(5)) : hits)
        }
    }

    private var trimmed: String { query.trimmingCharacters(in: .whitespaces) }
    private var wantsFiles: Bool { prefs.files && trimmed.count >= 2 && !trimmed.hasPrefix(":") }

    private var calculator: Calculator { Calculator(rates: Rates.shared.current) }
    private var currencyIsStale: Bool { !Rates.shared.current.isEmpty && calculator.answer(query)?.outputTag == "currency" }

    // MARK: what to show

    func rebuild() {
        let keep = moved ? current?.id : nil
        switch mode {
        case .root: sections = trimmed.isEmpty ? home() : results()
        case .files: sections = fileSections()
        case .recents(let app):
            let q = Fuzzy.fold(trimmed)
            let hits = q.isEmpty ? fileHits : fileHits.filter { Fuzzy.score(folded: q, in: Fuzzy.fold($0.name)) != nil }
            sections = sect("recent in " + app.name, hits.map(fileItem))
        case .windows: sections = windowSections()
        case .clips: sections = clipSections()
        case .chats: sections = chatSections()
        case .loads: sections = loadSections()
        case .time: sections = timeSections()
        case .walls: let q = Fuzzy.fold(trimmed); sections = sect("", Walls.shared.all.filter { q.isEmpty || Fuzzy.fold($0.name + " " + $0.about).contains(q) }.map(Walls.shared.item))
        case .uninstall(let a): sections = uninstallSections(a)
        case .dictionary: Meaning.shared.look(trimmed); sections = meaningSections()
        case .arrange: sections = sect("", [Item(id: "arranged", title: "arrange", picture: .glyph(.widgets), actions: {
            [Action(id: "done", title: "done", glyph: .tick, key: .enter) { .go(.root) }]
        })])
        case .shop: sections = Market.shared.shop(trimmed)
        case .extra(let e) where e.got != nil: sections = sect("", Market.shared.rows(e, e.got!, trimmed))
        case .extra(let e): sections = sect("", [Item(id: "extra", title: e.name, picture: .glyph(e.glyph), actions: {
            let home = e.shows(.home)
            return [Action(id: "set", title: "choose where it shows", glyph: .gear, key: .enter) { .after { SettingsWindow.open(.extensions) } },
                    Action(id: "home", title: home ? "take off the launcher" : "keep on the launcher", glyph: .star, key: .char("f", [.command, .shift])) { e.show(.home, !home); HUD.show(home ? "taken off" : "it’s on your first page now"); return .reload }]
        })])
        case .system, .speed, .ai, .web, .terminal: sections = []
        case .pick(let k): sections = sect(Picks.title(k).1, Picks.rows(k, trimmed))
        case .snippets: sections = sect("snippets", prefs.snippets.filter { trimmed.isEmpty || Fuzzy.score(folded: Fuzzy.fold(trimmed), in: Fuzzy.fold($0.name + " " + $0.keyword)) != nil }.map(snippetItem))
        case .menus: sections = menuSections()
        case .emoji: sections = []; buildEmoji()
        case .argument(let id): sections = Commands.find(id).map { sect("", [commandItem($0, argument: trimmed)]) } ?? []
        case .alias, .hotkey, .keyword: sections = []
        }
        if let keep, let i = rows.firstIndex(where: { $0.id == keep }) { selected = i }
        selected = max(0, min(selected, count - 1))
    }

    private func sect(_ title: String, _ items: [Item]) -> [Sect] { items.isEmpty ? [] : [Sect(id: title, title: title, items: items)] }

    var rows: [Item] { sections.flatMap(\.items) }
    var count: Int { mode == .emoji ? emoji.reduce(0) { $0 + $1.items.count } : rows.count }

    var current: Item? {
        if mode == .emoji { return emoji(at: selected).map(emojiItem) }
        let r = rows
        return r.indices.contains(selected) ? r[selected] : nil
    }

    /// A page or a terminal, which fill the panel and don't fade out.
    var isPane: Bool { if case .web = mode { return true }; return mode == .terminal }
    var isSplit: Bool { if case .files = mode { return true }; if case .recents = mode { return true }; return false }

    var placeholder: String {
        switch mode {
        case .root: return "search for apps and commands…"
        case .files: return "search files, or type ~/ to browse…"
        case .windows: return "search open windows…"
        case .clips: return "search what you've copied…"
        case .system: return "how your mac is doing"
        case .speed: return "how fast your internet is"
        case .loads: return "paste a link to download it…"
        case .time: return "search your apps…"
        case .walls: return "search wallpapers…"
        case .dictionary: return "type a word…"
        case .shop: return "search the store…"
        case .extra(let e): return e.got.map { $0.about.search ?? "search \($0.about.name)…" } ?? e.name
        case .arrange: return "drag to arrange"
        case .uninstall(let a): return a == nil ? "which app should go?" : "search its files…"
        case .chats: return "search your chats, or ask something new…"
        case .ai: return !Asker.shared.pictures.isEmpty ? "ask about it, or just press ↩" : Asker.shared.busy ? "say something else, it goes next…" : "message \(Asker.shared.provider.name)…"
        case .web: return "type an address, or search…"
        case .terminal: return ""
        case .snippets: return "search snippets…"
        case .pick(let k): return "search \(Picks.title(k).1)…"
        case .menus: return "search \(front?.localizedName ?? "menu") menus…"
        case .emoji: return "search emoji and symbols…"
        case .recents(let app): return "search recent files in \(app.name)…"
        case .argument(let id): return Commands.find(id)?.ask ?? ""
        case .alias(_, let title): return "a short alias for \(title)…"
        case .hotkey: return ""
        case .keyword(let e): return "words for \(e), with commas between…"
        }
    }

    // MARK: home

    private static let handy = ["ai", "notes", "files", "clips", "downloads", "shell", "time", "windows", "emoji", "system"].map { "command:" + $0 }

    private func home() -> [Sect] {
        var out: [Sect] = []
        if let u = copiedLink {
            let s = (u.host() ?? "") + (u.path().count > 1 ? u.path() : "")
            out += sect("just copied", [Item(id: "link", title: LinkFile.name(u) != nil && prefs.downloads ? "download it" : "open link", sub: s, kind: "link", picture: .glyph(LinkFile.name(u) != nil && prefs.downloads ? .tray : .link), actions: {
                (LinkFile.name(u) != nil && Store.shared.prefs.downloads ? [Action(id: "get", title: "download it", glyph: .tray, key: .enter) { Loads.shared.add(u); return .go(.loads) }] : [])
                    + [Action(id: "open", title: "open link", glyph: .open, key: .enter) { NSWorkspace.outside?.open(u); return .close }, Self.peekAction(u)]
            })])
        }
        let mine = Extra.home.all.compactMap(Extra.init)
        if !mine.isEmpty { out.append(Sect(id: "extras", title: "", items: mine.map { e in
            Item(id: "extra:" + e.rawValue, title: e.name, picture: e.picture, extra: e, actions: {
                [Action(id: "open", title: "open", glyph: .open, key: .enter) { .go(.extra(e)) },
                 Action(id: "arrange", title: "arrange", glyph: .widgets, key: .char("m", .command)) { .go(.arrange) },
                 Action(id: "off", title: "take off the launcher", glyph: .close, key: .char("x", .control)) { e.show(.home, false); return .reload }]
            })
        })) }
        let jobs = Job.all
        ongoing = jobs.map(\.id)
        out += sect("ongoing tasks", jobs.map(jobItem))
        if prefs.favouritesOn { out += sect("favourites", prefs.favourites.compactMap(item(id:))) }
        let skip = Set(prefs.favouritesOn ? prefs.favourites : [])
        var shown = skip
        if prefs.suggestionsOn || prefs.lively {
            var ids = usage.top(20).filter { !skip.contains($0) && !$0.hasPrefix("emoji:") }
            // until it has learnt anything, offer what's open
            if prefs.lively {
                let open = NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular }.compactMap(\.bundleURL?.path)
                ids += open.map { "app:" + $0 }.filter { !ids.contains($0) && !skip.contains($0) }
            }
            let top = Array(ids.filter { !prefs.hidden.contains($0) }.compactMap(item(id:)).prefix(6))
            shown.formUnion(top.map(\.id))
            out += sect("suggestions", top)
        }
        if prefs.lively {
            guard prefs.homeAll || everything else {
                out += sect("commands", Self.handy.filter { !prefs.hidden.contains($0) && !shown.contains($0) }.compactMap(item(id:)).prefix(6).map { $0 })
                return out + sect("more", [Item(id: "all", title: "show everything", sub: "every app and command", picture: .glyph(.grid), actions: { [weak self] in
                    [Action(id: "all", title: "show everything", glyph: .grid, key: .enter) { self?.everything = true; return .reload }]
                })])
            }
            out += sect("commands", Commands.enabled.filter { !prefs.hidden.contains($0.id) && !shown.contains($0.id) }.map { commandItem($0) })
            out += sect("applications", AppIndex.shared.apps.filter { !prefs.hidden.contains($0.id) && !shown.contains($0.id) }.map(appItem))
        }
        return out
    }

    // MARK: links, snippets, clipboard

    private func linkItem(_ l: Quicklink, argument: String = "") -> Item {
        var tab: (@MainActor () -> Void)?
        let asks = l.link.contains("{query}")
        if asks, argument.isEmpty { tab = { [weak self] in self?.type(l.name + " ") } }
        return Item(id: "link:" + l.id, title: l.name, sub: argument.isEmpty ? "" : argument, kind: "quicklink", picture: .glyph(.link), alias: prefs.aliases["link:" + l.id], learns: true, tab: tab, actions: { () -> [Action] in
            [Action(id: "open", title: "open", glyph: .open, key: .enter) { Self.follow(l.link, argument); return .close },
             Action(id: "copy", title: "copy link", glyph: .copy, key: .char("c", .command)) { Clip.copy(l.link); HUD.show("copied"); return .close },
             Action(id: "edit", title: "edit quicklinks", glyph: .gear, key: .char("e", .command)) { .after { SettingsWindow.open(.library) } }]
        })
    }

    /// Opens a link in the small browser in here. ⌘↩, so return keeps doing what it did.
    static func peekAction(_ u: URL) -> Action { Action(id: "peek", title: "look at it here", glyph: .globe, key: .enter(.command)) { .go(.web(u)) } }

    static func follow(_ link: String, _ argument: String) {
        var ok = CharacterSet.urlQueryAllowed
        ok.remove(charactersIn: "&+=?#/")
        let filled = link.replacing("{query}", with: argument.addingPercentEncoding(withAllowedCharacters: ok) ?? "")
        if filled.hasPrefix("~") || filled.hasPrefix("/") { NSWorkspace.outside?.open(URL(filePath: (filled as NSString).expandingTildeInPath)) }
        else if let u = URL(string: filled), u.scheme != nil { NSWorkspace.outside?.open(u) }
        else if let u = URL(string: "https://" + filled) { NSWorkspace.outside?.open(u) }
    }

    func marketChanged() { if mode == .shop { loading = Market.shared.looking; rebuild() } else if case .extra(let e) = mode, e.got != nil { rebuild() } }
    func wallsChanged() { if mode == .walls { rebuild() } }
    func timeChanged() { if mode == .time { rebuild() } }
    func uninstallChanged() { if case .uninstall(_?) = mode { rebuild() } }
    func uninstalled() { if case .uninstall(_?) = mode { enter(.uninstall(nil), "") } }

    private func meaningSections() -> [Sect] {
        let d = Meaning.shared
        let web = Action(id: "web", title: "look it up online", glyph: .globe, key: .enter(.command)) { d.lookOnline(); return .reload }
        if d.found != nil {
            return sect("", d.senses.map { s in
                Item(id: s.id, title: d.found?.word ?? "", picture: .glyph(.text), actions: {
                    [Action(id: "copy", title: "copy meaning", glyph: .copy, key: .enter) { Clip.copy(s.sense.text); HUD.show("copied"); return .stay },
                     Action(id: "say", title: "say it", glyph: .sound, key: .char("s", .command)) { d.speak(); return .stay }] + (d.online ? [] : [web])
                })
            })
        }
        guard !d.word.isEmpty, !d.looking else { return [] }
        var go = web
        go.key = .enter
        return sect("", d.guesses.map { g in Item(id: "guess:" + g, title: g, sub: "did you mean this?", picture: .glyph(.text), actions: { [weak self] in [Action(id: "use", title: "look up", glyph: .search, key: .enter) { self?.type(g); self?.focusTick += 1; return .stay }] }) }
            + (d.problem.isEmpty ? [Item(id: "online", title: "look it up online", sub: "sends the word to dictionaryapi.dev", picture: .glyph(.globe), actions: { [go] })] : []))
    }

    private func timeSections() -> [Sect] {
        let st = ScreenTime.shared, q = Fuzzy.fold(trimmed)
        var out: [Sect] = []
        if !prefs.screenTime {
            out += sect("", [Item(id: "time:on", title: "start counting", sub: "stays on this mac", picture: .glyph(.timer), actions: { [Action(id: "on", title: "turn on", glyph: .tick, key: .enter) { Store.shared.change { $0.screenTime = true }; return .reload }] })])
        }
        return out + sect(st.week ? "this week" : "today", st.list.map { a in
            let limit = prefs.timeLimits[a.id] ?? 0, name = ScreenTime.name(a.id)
            return Item(id: "time:" + a.id, title: name, sub: limit > 0 ? "limit " + ScreenTime.words(Double(limit) * 60) : "", kind: ScreenTime.words(a.time), picture: ScreenTime.path(a.id).map { .file($0) } ?? .glyph(.window), actions: {
                [0, 15, 30, 60, 120, 180].map { m in
                    Action(id: "limit\(m)", title: m == 0 ? "no limit" : "remind me after " + ScreenTime.words(Double(m) * 60), glyph: m == 0 ? .off : .timer, key: m == 60 ? .enter : nil, ticked: limit == m) {
                        Store.shared.change { $0.timeLimits[a.id] = m == 0 ? nil : m }
                        HUD.show(m == 0 ? "no limit" : "\(name): \(ScreenTime.words(Double(m) * 60)) a day")
                        return .reload
                    }
                } + [Action(id: "more", title: "screen time settings", glyph: .gear, key: .char(",", .command)) { .after { SettingsWindow.open(.everyday); SettingsModel.shared.tab = 3 } }]
            })
        }.filter { q.isEmpty || Fuzzy.fold($0.title).contains(q) })
    }

    private func uninstallSections(_ app: AppEntry?) -> [Sect] {
        let q = Fuzzy.fold(trimmed)
        guard let app else {
            return sect("your apps", AppIndex.shared.apps.filter { Uninstall.can($0) && (q.isEmpty || Fuzzy.score(folded: q, in: $0.folded) != nil) }.map { a in
                Item(id: a.id, title: a.name, picture: .file(a.path), actions: { [Action(id: "look", title: "see what goes", glyph: .trash, key: .enter) { .go(.uninstall(a)) }] })
            })
        }
        let u = Uninstall.shared, sure = Action(id: "go", title: "move to the bin", glyph: .trash, key: .enter(.command), danger: true, confirm: true, off: u.busy) { u.go(); return .stay }
        var out: [Sect] = []
        if q.isEmpty {
            out += sect("", [Item(id: "un:go", title: u.busy ? "moving \(app.name)…" : "move \(app.name) to the bin", sub: "\(u.picked.count) \(u.picked.count == 1 ? "thing" : "things")", kind: u.weighing ? "adding up…" : Loads.size(u.total), picture: .file(app.path), actions: { var a = sure; a.key = .enter; return [a] })])
        }
        func rows(_ p: [Uninstall.Part]) -> [Item] {
            p.filter { q.isEmpty || Fuzzy.fold($0.url.lastPathComponent).contains(q) }.map { p in
                Item(id: "un:" + p.id, title: p.url.lastPathComponent, sub: p.place, kind: p.size.map(Loads.size) ?? "…", picture: .glyph(p.on ? .tick : .close), actions: {
                    [Action(id: "flip", title: p.on ? "keep this" : "take this too", glyph: p.on ? .close : .tick, key: .enter) { u.flip(p.id); return .reload },
                     Action(id: "finder", title: "show in finder", glyph: .folder, key: .char("f", .command)) { NSWorkspace.outside?.activateFileViewerSelecting([p.url]); return .close }, sure]
                })
            }
        }
        return out + sect("going", rows(u.parts.dropFirst().filter(\.on))) + sect("staying, as they may belong to something else", rows(u.parts.dropFirst().filter { !$0.on }))
    }

    func loadsChanged() { if mode == .loads { rebuild() } else { lookAtJobs() } }

    // MARK: ongoing tasks

    /// Only looks while the first page is up. Rows draw their own progress, so this is just for ones that start or end.
    private func watchJobs() {
        guard jobClock == nil else { return }
        let c = Timer(timeInterval: 0.6, repeats: true) { _ in MainActor.assumeIsolated { Launcher.shared.lookAtJobs() } }
        c.tolerance = 0.2
        RunLoop.main.add(c, forMode: .common)
        jobClock = c
    }

    private func lookAtJobs() {
        guard jobClock != nil, mode == .root, trimmed.isEmpty, Job.all.map(\.id) != ongoing else { return }
        // whatever you were about to press stays the one you press
        let on = current?.id
        withAnimation(Motion.snap) { rebuild() }
        if let i = rows.firstIndex(where: { $0.id == on }) { selected = i }
    }

    private func jobItem(_ j: Job) -> Item {
        let stop = { (title: String, run: @escaping @MainActor () -> Void) in Action(id: "stop", title: title, glyph: .close, key: .char("x", .control), danger: true) { run(); return .reload } }
        switch j {
        case .load(let id):
            let l = Loads.shared
            return Item(id: j.id, title: l.files.first { $0.id == id }?.name ?? "download", picture: .glyph(.tray), job: j, actions: {
                let paused = l.files.first { $0.id == id }?.state == .paused
                return [Action(id: "open", title: "open downloads", glyph: .open, key: .enter) { .go(.loads) },
                        Action(id: "pause", title: paused ? "carry on" : "pause", glyph: paused ? .play : .off, key: .char("p", .command)) { paused ? l.resume(id) : l.pause(id); return .reload },
                        stop("cancel") { l.cancel(id) }]
            })
        case .chat(let a):
            return Item(id: j.id, title: a.title, picture: .logo(a.turns.last?.provider.logo ?? a.provider.logo), job: j, actions: {
                [Action(id: "open", title: "open chat", glyph: .open, key: .enter) { a.bring(); return .go(.ai("")) }, stop("stop") { a.halt() }]
            })
        case .timer(let id):
            return Item(id: j.id, title: Timers.shared.all.first { $0.id == id }?.label ?? "timer", picture: .glyph(.timer), job: j, actions: {
                [Action(id: "more", title: "add a minute", glyph: .plus, key: .enter) { Timers.shared.more(id, 60); return .stay }, stop("stop the timer") { Timers.shared.remove(id) }]
            })
        case .speed:
            return Item(id: j.id, title: "internet speed", picture: .glyph(.gauge), job: j, actions: {
                [Action(id: "open", title: "watch it", glyph: .open, key: .enter) { .go(.speed) }, stop("stop") { SpeedTest.shared.stop() }]
            })
        case .shell(let t):
            return Item(id: j.id, title: t.name, picture: t.logo.map { .logo($0) } ?? .glyph(t.glyph), job: j, actions: {
                [Action(id: "open", title: "open terminal", glyph: .open, key: .enter) { Terms.shared.pick(t); return .go(.terminal) }, stop("stop it") { t.send("\u{3}") }]
            })
        }
    }

    private func loadSections() -> [Sect] {
        var out: [Sect] = []
        if let u = WebAddress.url(from: trimmed) {
            out += sect("this link", [Item(id: "load:new", title: "download " + (LinkFile.name(u) ?? trimmed), sub: u.host() ?? "", kind: "link", picture: .glyph(.tray), actions: { [weak self] in
                [Action(id: "get", title: "download", glyph: .tray, key: .enter) { if Loads.shared.add(u) { self?.type(""); self?.focusTick += 1 } else { HUD.show("that isn’t a link", bad: true) }; return .stay }]
            })])
        }
        let q = Fuzzy.fold(trimmed)
        return out + sect("", Loads.shared.files.filter { !out.isEmpty || q.isEmpty || Fuzzy.fold($0.name).contains(q) }.map { f in
            Item(id: "load:" + f.id, title: f.name, picture: .glyph(.tray), load: f.id, actions: {
                let l = Loads.shared
                guard let f = l.files.first(where: { $0.id == f.id }) else { return [] }
                var a: [Action] = switch f.state {
                case .done: [Action(id: "open", title: "open", glyph: .open, key: .enter) { l.open(f); return .close }, Action(id: "finder", title: "show in finder", glyph: .folder, key: .enter(.command)) { l.reveal(f); return .close }]
                case .going, .waiting: [Action(id: "pause", title: "pause", glyph: .off, key: .enter) { l.pause(f.id); return .reload }]
                case .paused: [Action(id: "resume", title: "carry on", glyph: .play, key: .enter) { l.resume(f.id); return .reload }]
                case .failed: [Action(id: "again", title: "try again", glyph: .restart, key: .enter) { l.resume(f.id); return .reload }]
                }
                a.append(Action(id: "copy", title: "copy link", glyph: .copy, key: .char("c", .command)) { Clip.copy(f.url.absoluteString); HUD.show("copied"); return .stay })
                let live = f.state == .going || f.state == .waiting || f.state == .paused
                a.append(Action(id: "gone", title: live ? "cancel" : "remove from the list", glyph: .close, key: .char("x", .control), danger: live) { l.cancel(f.id); return .reload })
                a.append(Action(id: "clear", title: "clear finished", glyph: .trash) { l.clear(); return .reload })
                return a
            })
        })
    }

    private func noteItem(_ n: Notes.Row) -> Item {
        Item(id: "note:" + n.id, title: n.title, sub: "", kind: "note", picture: .glyph(.doc), actions: {
            [Action(id: "open", title: "open note", glyph: .open, key: .enter) { .after { Notes.shared.show(n.id) } },
             Action(id: "delete", title: "move to bin", glyph: .trash, key: .char("x", .control), danger: true, confirm: true) { Notes.shared.delete(n.id); return .reload }]
        })
    }

    private func snippetItem(_ s: Snippet) -> Item {
        Item(id: "snippet:" + s.id, title: s.name, sub: s.keyword, kind: "snippet", picture: .glyph(.text), learns: true, actions: { [weak self] () -> [Action] in
            var out = [Action(id: "copy", title: "copy", glyph: .copy, key: .enter) { Clip.copy(s.filled); HUD.show("copied"); return .close }]
            if Permissions.shared.accessibility {
                out.insert(Action(id: "type", title: "paste into \(self?.front?.localizedName ?? "app")", glyph: .open, key: .enter) { let t = s.filled; return .after { Reach.type(t) } }, at: 0)
                out[1].key = .char("c", .command)
            }
            out.append(Action(id: "edit", title: "edit snippets", glyph: .gear, key: .char("e", .command)) { .after { SettingsWindow.open(.library) } })
            return out
        })
    }

    private func clipSections() -> [Sect] {
        guard prefs.clipboard else {
            return sect("off", [Item(id: "clips-on", title: "turn on clipboard history", sub: "kept on this mac, passwords skipped", kind: "setting", picture: .glyph(.clip), actions: {
                [Action(id: "on", title: "turn on", glyph: .tick, key: .enter) { Store.shared.change { $0.clipboard = true }; return .reload }]
            })])
        }
        let q = trimmed.lowercased()
        let hits = Clips.shared.all.filter { q.isEmpty || $0.text.lowercased().contains(q) }
        let item: (Clips.Entry) -> Item = { [weak self] e in
            if let p = e.picture { return self?.pictureItem(e, p) ?? Item(id: "clip:" + e.id, title: e.text) }
            let line = String(e.text.prefix(200).split(whereSeparator: \.isNewline).joined(separator: " "))
            return Item(id: "clip:" + e.id, title: line, sub: e.app, kind: e.at.formatted(.relative(presentation: .numeric, unitsStyle: .narrow)), picture: .glyph(WebAddress.url(from: e.text) == nil ? .text : .link), actions: { () -> [Action] in
                var out = [Action(id: "copy", title: "copy", glyph: .copy, key: .enter) { Clip.copy(e.text); HUD.show("copied"); return .close }]
                if Permissions.shared.accessibility {
                    out.insert(Action(id: "paste", title: "paste into \(self?.front?.localizedName ?? "app")", glyph: .open, key: .enter) { .after { Reach.type(e.text) } }, at: 0)
                    out[1].key = .char("c", .command)
                }
                if let u = WebAddress.url(from: e.text) { out.insert(Self.peekAction(u), at: 1) }
                return out + Self.keeping(e)
            })
        }
        return sect("pinned", hits.filter(\.pinned).map(item)) + sect("copied", Array(hits.filter { !$0.pinned }.prefix(60)).map(item))
    }

    /// What you can do with anything in clipboard history.
    private static func keeping(_ e: Clips.Entry) -> [Action] {
        [Action(id: "pin", title: e.pinned ? "unpin" : "pin", glyph: .tag, key: .char("p", [.command, .shift])) { Clips.shared.pin(e.id); return .reload },
         Action(id: "delete", title: "delete", glyph: .trash, key: .char("x", .control), danger: true) { Clips.shared.remove(e.id); return .reload },
         Action(id: "wipe", title: "clear all history", glyph: .trash, danger: true, confirm: true) { Clips.shared.clear(); return .reload }]
    }

    private func pictureItem(_ e: Clips.Entry, _ name: String) -> Item {
        let file = ClipPictures.file(name)
        return Item(id: "clip:" + e.id, title: e.text, sub: e.app, kind: e.at.formatted(.relative(presentation: .numeric, unitsStyle: .narrow)), picture: ClipPictures.thumb(name).map { .photo($0) } ?? .glyph(.image), actions: { [weak self] () -> [Action] in
            [Action(id: "copy", title: "copy", glyph: .copy, key: .enter) {
                guard Clip.copy(picture: file) else { HUD.show("that picture has gone", bad: true); return .stay }
                HUD.show("copied")
                return .close
            },
             Action(id: "look", title: "quick look", glyph: .eye, key: .char("y", .command)) { self?.peek(file.path); return .stay }] + Self.keeping(e)
        })
    }

    #if DEBUG
    func pretend(link: String) { copiedLink = URL(string: link); rebuild() }
    #endif

    /// Only looks when the clipboard changed since last time, and only reads it if it holds a link.
    private func lookForLink() {
        let board = NSPasteboard.general, n = board.changeCount
        guard n != seenClip else { return }
        seenClip = n
        guard board.accessBehavior == .default || board.accessBehavior == .alwaysAllow else { return }
        Task {
            guard let found = try? await board.detectedPatterns(for: [\.probableWebURL]), !found.isEmpty,
                  let s = board.string(forType: .string), s.count < 2000, let u = WebAddress.url(from: s) else { return }
            copiedLink = u
            if mode == .root, query.isEmpty { rebuild() }
        }
    }

    /// Anything that can be pinned, suggested or given a shortcut, from its id.
    func item(id: String) -> Item? {
        if let c = Commands.find(id) { return c.on(prefs) && !prefs.hidden.contains(id) ? commandItem(c) : nil }
        if id.hasPrefix("link:") { return prefs.links.first { "link:" + $0.id == id }.map { linkItem($0) } }
        if id.hasPrefix("snippet:") { return prefs.snippets.first { "snippet:" + $0.id == id }.map(snippetItem) }
        if id.hasPrefix("app:") { return AppIndex.shared.apps.first { $0.id == id }.map(appItem) }
        if id.hasPrefix("file:") {
            let path = String(id.dropFirst(5))
            guard let v = try? URL(filePath: path).resourceValues(forKeys: [.contentTypeKey, .isDirectoryKey, .isPackageKey, .fileSizeKey, .contentModificationDateKey]) else { return nil }
            let type = v.isDirectory == true && v.isPackage != true ? "public.folder" : v.contentType?.identifier ?? "public.data"
            return fileItem(FileHit(path: path, name: (path as NSString).lastPathComponent, type: type, size: v.fileSize.map(Int64.init), modified: v.contentModificationDate, used: nil))
        }
        return nil
    }

    // MARK: results

    private func results() -> [Sect] {
        var out: [Sect] = []
        let text = trimmed

        if text.hasPrefix(":"), prefs.emoji {
            let hits = text.count > 1 ? EmojiIndex.shared.search(String(text.dropFirst()), custom: prefs.emojiWords, limit: 8) : []
            return sect("emoji", hits.map(emojiItem))
        }
        if prefs.calculator, let a = calculator.answer(text) {
            out += sect("calculator", [Item(id: "calc", title: a.output, calc: a, actions: {
                [Action(id: "copy", title: "copy answer", glyph: .copy, key: .enter) { Clip.copy(a.copy); HUD.show("copied"); return .close },
                 Action(id: "sum", title: "copy the sum too", glyph: .calc, key: .enter(.command)) { Clip.copy("\(a.input) = \(a.output)"); HUD.show("copied"); return .close }]
            })])
        }

        let asked = Phrase.read(text).flatMap(phraseItem)
        if let asked { out += sect("do it", [asked.item]) }

        let q = Fuzzy.fold(text)
        var scored: [(Double, Item)] = []
        for app in AppIndex.shared.apps where !prefs.hidden.contains(app.id) {
            if let s = rank(app.id, [app.folded], q) { scored.append((s, appItem(app))) }
        }
        for c in Commands.enabled where !prefs.hidden.contains(c.id) {
            if let s = rank(c.id, [c.title] + c.words, q) { scored.append((s, commandItem(c))) }
            else if c.ask != nil || c.takes, let (s, rest) = inline(c, q, text) { scored.append((s, commandItem(c, argument: rest))) }
        }
        for l in prefs.links {
            let id = "link:" + l.id, name = Fuzzy.fold(l.name)
            if l.link.contains("{query}"), q.hasPrefix(name + " ") { scored.append((1.3, linkItem(l, argument: String(text.dropFirst(name.count + 1))))) }
            else if let s = rank(id, [name], q) { scored.append((s, linkItem(l))) }
        }
        if prefs.notes, q.count > 1 {
            Notes.shared.load()
            for n in Notes.shared.rows { if let s = Fuzzy.score(folded: q, in: Fuzzy.fold(n.title)) { scored.append((s * 0.95, noteItem(n))) } }
        }
        for sn in prefs.snippets {
            if let s = rank("snippet:" + sn.id, [Fuzzy.fold(sn.name), Fuzzy.fold(sn.keyword)], q) { scored.append((s, snippetItem(sn))) }
        }
        // not the same thing twice
        if let asked { scored.removeAll { asked.instead.contains($0.1.id) } }
        scored.sort { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1.title < $1.1.title }
        // a clear winner pushes out the vague ones
        if let best = scored.first?.0, best >= 0.8 { scored.removeAll { $0.0 < 0.6 } }
        var top = scored.prefix(6).map(\.1)
        if let u = WebAddress.url(from: text) {
            top.insert(Item(id: "url", title: "open " + text, kind: "web address", picture: .glyph(.globe), actions: {
                [Action(id: "open", title: "open in browser", glyph: .open, key: .enter) { NSWorkspace.outside?.open(u); return .close },
                 Self.peekAction(u),
                 Action(id: "copy", title: "copy link", glyph: .copy, key: .char("c", .command)) { Clip.copy(u.absoluteString); HUD.show("copied"); return .close }]
            }), at: 0)
        }

        // files go first, as long as nothing else is an obvious match
        let files = sect("files", fileHits.prefix(top.count > 3 ? 3 : 5).map(fileItem))
        let sure = (scored.first?.0 ?? 0) >= 0.86 || top.first?.id == "url" || !out.isEmpty
        let main = sect("results", Array(top))
        out += sure ? main + files : files + main

        let fallbacks = prefs.fallbacks.compactMap(Commands.find).filter { $0.on(prefs) }.map { commandItem($0, argument: text, prefix: "use:") }
        out += sect("use “\(text)” with…", fallbacks)
        return out
    }

    private func rank(_ id: String, _ names: [String], _ q: String) -> Double? {
        var best = Fuzzy.score(folded: q, in: names[0])
        // its whole name, typed out, comes before longer names that start the same
        if names[0] == q { best = 1.2 }
        for n in names.dropFirst() { if let s = Fuzzy.score(folded: q, in: n), s * 0.94 > best ?? 0 { best = s * 0.94 } }
        if let a = prefs.aliases[id].map(Fuzzy.fold), !a.isEmpty {
            if a == q { return 3 }
            if a.hasPrefix(q) { best = max(best ?? 0, 0.92) }
        }
        return best.map { $0 + usage.boost(id, query: q) * 0.35 }
    }

    /// "volume 40": the command and what to give it, in one go.
    private func inline(_ c: Command, _ q: String, _ text: String) -> (Double, String)? {
        var names = [c.title] + c.words + [c.title.replacing("search ", with: "").replacing("set ", with: "")]
        if let a = prefs.aliases[c.id], !a.isEmpty { names.append(a) }
        for n in names where q.hasPrefix(Fuzzy.fold(n) + " ") {
            let rest = text.dropFirst(n.count + 1).trimmingCharacters(in: .whitespaces)
            if !rest.isEmpty { return (1.2, rest) }
        }
        return nil
    }

    // MARK: rows

    /// Favourite, alias, shortcut, link, hide.
    private func extras(_ id: String, _ title: String) -> [Action] {
        let fav = prefs.favourites.contains(id)
        var out = [Action(id: "fav", title: fav ? "remove from favourites" : "add to favourites", glyph: .star, key: .char("f", [.command, .shift])) {
            Store.shared.change { p in
                if fav { p.favourites.removeAll { $0 == id } } else { p.favourites.append(id); p.favouritesOn = true }
            }
            HUD.show(fav ? "removed from favourites" : "added to favourites")
            return .reload
        }]
        guard !id.hasPrefix("file:") else { return out }
        out += [
            Action(id: "alias", title: prefs.aliases[id] == nil ? "set an alias" : "change alias", glyph: .tag, key: .char("a", [.command, .shift])) { .go(.alias(id, title)) },
            Action(id: "hotkey", title: prefs.hotkeys[id] == nil ? "set a shortcut" : "change shortcut", glyph: .keyboard, key: .char("h", [.command, .shift])) { .go(.hotkey(id, title)) },
            Action(id: "deeplink", title: "copy deep link", glyph: .link, key: .char("l", [.command, .shift])) { Clip.copy(DeepLink.link(to: id)); HUD.show("copied"); return .stay },
            Action(id: "hide", title: "hide from launcher", glyph: .off) {
                Store.shared.change { $0.hidden.insert(id) }
                HUD.show("hidden. bring it back in settings, shortcuts")
                return .reload
            },
        ]
        return out
    }

    private func commandItem(_ c: Command) -> Item { commandItem(c, argument: nil) }

    private func commandItem(_ c: Command, argument: String?, prefix: String = "") -> Item {
        let state = c.state?()
        let sub = argument.map { prefix.isEmpty && !$0.isEmpty ? $0 : c.sub } ?? state ?? c.sub
        var tab: (@MainActor () -> Void)?
        if c.ask != nil, (argument ?? "").isEmpty { tab = { [weak self] in self?.go(.argument(c.id)) } }
        return Item(id: prefix + c.id, title: c.title, sub: sub, kind: "command", picture: c.picture ?? .glyph(c.glyph),
                    alias: prefix.isEmpty ? prefs.aliases[c.id] : nil, keys: prefix.isEmpty ? prefs.hotkeys[c.id]?.caps ?? [] : [], learns: prefix.isEmpty,
                    tab: tab, actions: { [weak self] () -> [Action] in
            [Action(id: "run", title: c.verb, glyph: .open, key: .enter, danger: c.confirm, confirm: c.confirm) {
                if c.ask != nil, (argument ?? "").isEmpty {
                    if self?.mode == .argument(c.id) { return .stay }
                    return .go(.argument(c.id))
                }
                return c.run(argument ?? "")
            }] + (self?.extras(c.id, c.title) ?? [])
        })
    }

    /// The row for something asked in plain words, and the commands it stands in for.
    private func phraseItem(_ p: Phrase) -> (item: Item, instead: [String])? {
        func row(_ title: String, _ sub: String, _ glyph: Glyph, _ verb: String, _ instead: [String], _ run: @escaping @MainActor () -> Outcome) -> (Item, [String]) {
            (Item(id: "asked", title: title, sub: sub, kind: "command", picture: .glyph(glyph), actions: { [Action(id: "run", title: verb, glyph: .open, key: .enter, run: run)] }), instead.map { "command:" + $0 })
        }
        switch p {
        case .timer(let s, let label):
            let end = Date().addingTimeInterval(s), time = end.formatted(date: .omitted, time: .shortened).lowercased()
            let ends = Calendar.current.isDateInToday(end) ? time : end.formatted(.dateTime.weekday(.wide)).lowercased() + " at " + time
            return row("start a \(Self.span(s, joined: true)) timer", (label.isEmpty ? "" : label + "  ·  ") + (Calendar.current.isDateInToday(end) ? "ends at " : "ends ") + ends, .timer, "start timer", ["timer"]) {
                Timers.shared.add(s, label.isEmpty ? "timer" : label)
                Pops.say("timer set")
                return .close
            }
        case .stopTimers:
            let n = Timers.shared.all.count
            return row(n == 1 ? "stop the timer" : "stop all timers", n == 0 ? "none running" : n == 1 ? Timers.shared.all[0].label : "\(n) running", .timer, "stop", ["timer"]) {
                for t in Timers.shared.all { Timers.shared.remove(t.id) }
                return .close
            }
        case .awake(let s):
            return row(s.map { "keep your mac awake for \(Self.span($0, joined: false))" } ?? "keep your mac awake", s.map { "until " + Date().addingTimeInterval($0).formatted(date: .omitted, time: .shortened).lowercased() } ?? "until you switch it off", .coffee, "keep awake", ["awake", "awakefor"]) {
                Awake.start(minutes: s.map { Int(($0 / 60).rounded()) })
                HUD.show("staying awake")
                return .close
            }
        case .sleepAgain:
            return row("let your mac sleep again", Awake.on ? "staying awake now" : "nothing’s stopping it", .coffee, "switch off", ["awake", "awakefor"]) { Awake.stop(); HUD.show("your mac can sleep again"); return .close }
        case .volume(let n):
            return row("set the volume to \(n)%", System.volume.map { "\($0)% now" } ?? "", .sound, "set volume", ["volume"]) { Commands.find("command:volume")?.run("\(n)") ?? .close }
        case .mute(let on):
            return row(on ? "mute the sound" : "turn the sound back on", "", on ? .mute : .sound, on ? "mute" : "unmute", ["mute"]) { if !System.setMuted(on) { HUD.show("this output can't be muted", bad: true) }; return .close }
        case .dark(let on):
            return row(on ? "switch to dark mode" : "switch to light mode", System.isDark == on ? "already on" : "", on ? .moon : .sun, "switch", ["dark"]) { if !System.setDark(on) { HUD.show("macos said no", bad: true) }; return .close }
        case .play(let on):
            return row(on ? "play music" : "pause the music", NowPlaying.shared.title, .play, on ? "play" : "pause", ["play"]) { if NowPlaying.shared.playing != on { System.press(.play) }; return .close }
        case .event(let h):
            guard prefs.notchCalendar else { return nil }
            let day = h.start.formatted(.dateTime.weekday(.wide).day().month(.wide)).lowercased()
            func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened).lowercased() }
            return row("add “\(h.title)” to your calendar", "\(day)  ·  \(time(h.start)) to \(time(h.end))", .calendar, "add event", []) { .after { Agenda.shared.add(h) } }
        case .define(let w): return row("what “\(w)” means", "dictionary", .text, "look it up", ["dictionary"]) { .go(.dictionary(w)) }
        case .download(let link):
            guard prefs.downloads, let u = URL(string: link), let host = u.host else { return nil }
            return row("download \(u.lastPathComponent.isEmpty || u.lastPathComponent == "/" ? host : u.lastPathComponent)", host, .tray, "download", ["downloads"]) { Loads.shared.add(u) ? .go(.loads) : .stay }
        case .louder, .quieter, .command:
            let id = switch p { case .louder: "command:volumeup"; case .quieter: "command:volumedown"; case .command(let c): c; default: "" }
            guard let c = Commands.find(id), c.on(prefs) else { return nil }
            var i = commandItem(c)
            i.learns = false
            return (i, [id])
        }
    }

    /// "3 minute", "1 hour 30 minute", or "3 minutes" when it stands alone.
    static func span(_ s: Double, joined: Bool) -> String {
        let n = Int(s.rounded()), parts = [(n / 3600, "hour"), (n % 3600 / 60, "minute"), (n % 60, "second")].filter { $0.0 > 0 }
        return parts.map { "\($0.0) \($0.1)" + (joined || $0.0 == 1 ? "" : "s") }.joined(separator: " ")
    }

    private func appItem(_ app: AppEntry) -> Item {
        Item(id: app.id, title: app.name, kind: "application", picture: .file(app.path), alias: prefs.aliases[app.id], keys: prefs.hotkeys[app.id]?.caps ?? [], learns: true, actions: { [weak self] () -> [Action] in
            let running = AppIndex.shared.running(app)
            var out: [Action] = [
                Action(id: "open", title: "open", glyph: .open, key: .enter) { Self.launch(app); return .close },
                Action(id: "new", title: "new window", glyph: .plus, key: .char("n", .command)) { Self.newWindow(app); return .close },
                Action(id: "recent", title: "recent files", glyph: .doc, key: .char("r", .command)) { .go(.recents(app)) },
                Action(id: "finder", title: "show in finder", glyph: .folder, key: .enter(.command)) { NSWorkspace.outside?.activateFileViewerSelecting([URL(filePath: app.path)]); return .close },
                Action(id: "path", title: "copy path", glyph: .copy, key: .char("c", [.command, .shift])) { Clip.copy(app.path); HUD.show("copied"); return .close },
            ]
            if !Store.shared.prefs.files { out.removeAll { $0.id == "recent" } }
            out += self?.extras(app.id, app.name) ?? []
            if Store.shared.prefs.uninstaller, Uninstall.can(app) { out.append(Action(id: "uninstall", title: "uninstall…", glyph: .trash, danger: true) { .go(.uninstall(app)) }) }
            if let running {
                out.append(Action(id: "quit", title: "quit", glyph: .close, key: .char("q", .control), danger: true) { running.terminate(); return .close })
                out.append(Action(id: "kill", title: "force quit", glyph: .bolt, key: .char("q", [.control, .option]), danger: true, confirm: true) { running.forceTerminate(); return .close })
            }
            return out
        })
    }

    static func launch(_ app: AppEntry) {
        let c = NSWorkspace.OpenConfiguration()
        NSWorkspace.outside?.openApplication(at: URL(filePath: app.path), configuration: c) { _, error in
            if error != nil { DispatchQueue.main.async { HUD.show("couldn't open \(app.name)", bad: true) } }
        }
    }

    static func newWindow(_ app: AppEntry) {
        guard let running = AppIndex.shared.running(app) else { return launch(app) }
        guard Permissions.shared.accessibility else { HUD.show("new window needs accessibility", bad: true); return Permissions.shared.askForAccessibility() }
        launch(app)
        let pid = running.processIdentifier
        DispatchQueue.global(qos: .userInitiated).asyncAfter(deadline: .now() + 0.15) {
            if !Reach.newWindow(pid: pid) { DispatchQueue.main.async { HUD.show("\(app.name) has no new window command", bad: true) } }
        }
    }

    private func fileSections() -> [Sect] {
        let title = trimmed.isEmpty ? (search.noIndex ? "your home folder" : "recent") : trimmed.hasPrefix("~") || trimmed.hasPrefix("/") ? "folder" : filter == .names ? "files" : filter.title
        return sect(title + (search.noIndex && !trimmed.isEmpty ? slowNote : ""), fileHits.map(fileItem))
    }

    /// Said out loud, because it's slower and "inside files" can only read plain text.
    private var slowNote: String { filter == .contents ? " · plain text only, no index" : " · slower, spotlight’s index is off" }
    var nothing: String { search.noIndex && { if case .recents = mode { true } else { false } }() ? "recent files need spotlight’s index, and it’s off on this mac" : "nothing found" }

    func fileItem(_ f: FileHit) -> Item {
        let url = URL(filePath: f.path), folder = FileRules.short((f.path as NSString).deletingLastPathComponent)
        var tab: (@MainActor () -> Void)?
        if f.isFolder { tab = { [weak self] in self?.browse(into: f.path) } }
        return Item(id: f.id, title: f.name, sub: folder, kind: f.kind, picture: .glyph(f.glyph), file: f, learns: true,
                    tab: tab, actions: { [weak self] () -> [Action] in
            var out: [Action] = [
                Action(id: "open", title: "open", glyph: .open, key: .enter) { NSWorkspace.outside?.open(url); return .close },
                Action(id: "look", title: "quick look", glyph: .eye, key: .char("y", .command)) { self?.peek(f.path); return .stay },
                Action(id: "finder", title: "show in finder", glyph: .folder, key: .enter(.command)) { NSWorkspace.outside?.activateFileViewerSelecting([url]); return .close },
                Action(id: "copy", title: "copy file", glyph: .doc, key: .char("c", .command)) { Clip.copy(file: f.path); HUD.show("copied"); return .close },
                Action(id: "path", title: "copy path", glyph: .copy, key: .char("c", [.command, .shift])) { Clip.copy(f.path); HUD.show("copied"); return .close },
            ]
            if f.isFolder { out.insert(Action(id: "browse", title: "browse this folder", glyph: .arrow, key: ActionKey(press: .code(48))) { self?.browse(into: f.path); return .stay }, at: 1) }
            out += self?.extras(f.id, f.name) ?? []
            out.append(Action(id: "bin", title: "move to bin", glyph: .trash, key: .char("x", .control), danger: true) {
                NSWorkspace.shared.recycle([url]) { _, error in
                    DispatchQueue.main.async {
                        HUD.show(error == nil ? "moved to bin" : "couldn't move that to the bin", bad: error != nil)
                        guard let self, error == nil else { return }
                        self.fileHits.removeAll { $0.path == f.path }
                        self.rebuild()
                    }
                }
                return .stay
            })
            return out
        })
    }

    func browse(into path: String) {
        let text = FileRules.short(path) + "/"
        if case .files = mode { type(text); focusTick += 1 } else { go(.files(""), text) }
    }

    // MARK: windows and menus

    private func askForAccess(_ why: String) -> [Sect] {
        sect("needs your ok", [Item(id: "access", title: "allow accessibility", sub: why, kind: "permission", picture: .glyph(.shield), actions: {
            [Action(id: "ask", title: "open system settings", glyph: .open, key: .enter) { Permissions.shared.askForAccessibility(); return .close }]
        })])
    }

    private func loadWindows() {
        guard Permissions.shared.accessibility else { return }
        loading = true
        let apps = Self.appsInOrder()
        DispatchQueue.global(qos: .userInitiated).async {
            let found = Reach.windows(of: apps)
            DispatchQueue.main.async {
                guard self.mode == .windows else { return }
                self.windows = found
                self.loading = false
                self.rebuild()
            }
        }
    }

    /// Running apps, front to back.
    private static func appsInOrder() -> [(pid: pid_t, name: String, path: String)] {
        let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
        var order: [pid_t: Int] = [:]
        for w in list where (w[kCGWindowLayer as String] as? Int) == 0 {
            if let p = (w[kCGWindowOwnerPID as String] as? NSNumber)?.int32Value, order[p] == nil { order[p] = order.count }
        }
        return NSWorkspace.shared.runningApplications.filter { $0.activationPolicy == .regular && !$0.isTerminated }
            .sorted { (order[$0.processIdentifier] ?? 999) < (order[$1.processIdentifier] ?? 999) }
            .map { ($0.processIdentifier, $0.localizedName ?? "", $0.bundleURL?.path ?? "") }
    }

    private func windowSections() -> [Sect] {
        guard Permissions.shared.accessibility else { return askForAccess("to see and switch windows") }
        let q = Fuzzy.fold(trimmed)
        var list = windows
        if !q.isEmpty {
            list = windows.compactMap { w -> (Double, Reach.Window)? in
                let a = Fuzzy.score(folded: q, in: Fuzzy.fold(w.title)), b = Fuzzy.score(folded: q, in: Fuzzy.fold(w.app)).map { $0 + 0.02 }
                return [a, b].compactMap { $0 }.max().map { ($0, w) }
            }.sorted { $0.0 > $1.0 }.map(\.1)
        }
        return sect("open windows", list.map(windowItem))
    }

    private func windowItem(_ w: Reach.Window) -> Item {
        Item(id: w.id, title: w.title, sub: w.title == w.app ? "" : w.app, kind: w.minimised ? "minimised" : "window", picture: .file(w.path), actions: { [weak self] () -> [Action] in
            [
                Action(id: "switch", title: "switch to window", glyph: .open, key: .enter) { .after { Reach.focus(w) } },
                Action(id: "min", title: w.minimised ? "bring back" : "minimise", glyph: .lines, key: .char("m", .command)) { Reach.minimise(w); self?.loadWindows(); return .stay },
                Action(id: "close", title: "close window", glyph: .close, key: .char("w", .control), danger: true) {
                    if Reach.close(w) { self?.windows.removeAll { $0.id == w.id } } else { HUD.show("that window won't close", bad: true) }
                    return .reload
                },
                Action(id: "quit", title: "quit \(w.app)", glyph: .off, key: .char("q", .control), danger: true) { NSRunningApplication(processIdentifier: w.pid)?.terminate(); return .close },
            ]
        })
    }

    private func loadMenus() {
        guard Permissions.shared.accessibility, let pid = front?.processIdentifier else { return }
        loading = true
        DispatchQueue.global(qos: .userInitiated).async {
            let found = Reach.menus(pid: pid)
            DispatchQueue.main.async {
                guard self.mode == .menus else { return }
                self.menus = found
                self.loading = false
                self.rebuild()
            }
        }
    }

    private func menuSections() -> [Sect] {
        guard Permissions.shared.accessibility else { return askForAccess("to search an app's menus") }
        let q = Fuzzy.fold(trimmed)
        var list = menus
        if !q.isEmpty {
            list = Array(menus.compactMap { m -> (Double, Reach.MenuItem)? in
                let a = Fuzzy.score(folded: q, in: Fuzzy.fold(m.title)), b = Fuzzy.score(folded: q, in: Fuzzy.fold(m.trail + " " + m.title)).map { $0 * 0.8 }
                return [a, b].compactMap { $0 }.max().map { ($0, m) }
            }.sorted { $0.0 > $1.0 }.prefix(40).map(\.1))
        }
        var seen = Set<String>()
        return sect(front?.localizedName ?? "menus", list.filter { seen.insert($0.id).inserted }.map { m in
            Item(id: m.id, title: m.title, sub: m.trail, picture: .glyph(.menu), keys: m.keys, actions: {
                [Action(id: "press", title: "choose", glyph: .open, key: .enter) { .after { Reach.press(m) } }]
            })
        })
    }

    // MARK: emoji

    private func buildEmoji() {
        if trimmed.isEmpty {
            let recent = usage.top(60).filter { $0.hasPrefix("emoji:") }.prefix(Self.columns).map { String($0.dropFirst(6)) }
            let byText = recent.isEmpty ? [:] : Dictionary(EmojiIndex.shared.all.map { ($0.text, $0) }, uniquingKeysWith: { a, _ in a })
            let used = recent.compactMap { byText[$0] }
            let all = EmojiIndex.shared.all
            emoji = (used.isEmpty ? [] : [("recent", used)]) + [("emoji", all.filter { !$0.isSymbol }), ("symbols", all.filter(\.isSymbol))]
        } else {
            let hits = EmojiIndex.shared.search(trimmed, custom: prefs.emojiWords, limit: 240)
            emoji = hits.isEmpty ? [] : [("results", hits)]
        }
    }

    private func emoji(at i: Int) -> Emoji? {
        var n = i
        for s in emoji { if n < s.items.count { return n >= 0 ? s.items[n] : nil }; n -= s.items.count }
        return nil
    }

    private func emojiItem(_ e: Emoji) -> Item {
        let text = e.with(tone: prefs.skinTone), canType = Permissions.shared.accessibility
        return Item(id: "emoji:" + e.text, title: e.name, kind: e.isSymbol ? "symbol" : "emoji", picture: .text(text), learns: true, actions: { [weak self] () -> [Action] in
            let copy = Action(id: "copy", title: "copy", glyph: .copy, key: canType ? .char("c", .command) : .enter) { Clip.copy(text); HUD.show("copied \(text)"); return .close }
            var out = canType ? [Action(id: "type", title: "type into \(self?.front?.localizedName ?? "app")", glyph: .open, key: .enter) { .after { Reach.type(text) } }, copy] : [copy]
            if e.toned {
                out.append(Action(id: "tone", title: "next skin tone", glyph: .smile, key: .char("t", .command)) { Store.shared.change { $0.skinTone = ($0.skinTone + 1) % 6 }; return .reload })
            }
            out.append(Action(id: "words", title: "add your own words", glyph: .tag, key: .char("e", .command)) { .go(.keyword(e.text)) })
            if !canType { out.append(Action(id: "allow", title: "type straight into apps", glyph: .shield) { Permissions.shared.askForAccessibility(); return .close }) }
            return out
        })
    }

    /// Up and down in the grid, across sections whose last row may be short.
    private func gridMove(_ by: Int) {
        var lines: [Range<Int>] = [], start = 0
        for s in emoji {
            for from in stride(from: 0, to: s.items.count, by: Self.columns) { lines.append(start + from..<start + min(from + Self.columns, s.items.count)) }
            start += s.items.count
        }
        guard let line = lines.firstIndex(where: { $0.contains(selected) }) else { return }
        let column = selected - lines[line].lowerBound, next = line + by
        guard lines.indices.contains(next) else { return }
        selected = min(lines[next].lowerBound + column, lines[next].upperBound - 1)
    }

    // MARK: moving and choosing

    /// Rows sliding under a still mouse shouldn't steal the selection.
    @ObservationIgnored private var mouse = NSPoint.zero
    func settleMouse() { mouse = NSEvent.mouseLocation }
    func mouseMoved() -> Bool {
        let now = NSEvent.mouseLocation
        defer { mouse = now }
        return now != mouse
    }

    func move(_ by: Int) {
        guard count > 0 else { return }
        moved = true
        confirming = nil
        if mode == .emoji { gridMove(by) } else if mode == .walls { let n = selected + by * WallGrid.columns; if n >= 0, n < count { selected = n } else if by > 0, selected / WallGrid.columns < (count - 1) / WallGrid.columns { selected = count - 1 } } else { selected = (selected + by + count) % count }
        Feedback.tap()
    }

    func select(_ i: Int) {
        guard i != selected, i < count else { return }
        moved = true
        confirming = nil
        selected = i
        Feedback.tick()
    }

    func click(_ i: Int) {
        selected = i
        choose()
    }

    /// Return.
    func choose() {
        switch mode {
        case .alias(let id, _):
            let a = trimmed.lowercased()
            Store.shared.change { p in
                for (k, v) in p.aliases where v == a { p.aliases[k] = nil }
                p.aliases[id] = a.isEmpty ? nil : a
            }
            HUD.show(a.isEmpty ? "alias removed" : "alias saved")
            goBack()
        case .keyword(let e):
            let words = query.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased() }.filter { !$0.isEmpty }
            Store.shared.change { $0.emojiWords[e] = words.isEmpty ? nil : words }
            HUD.show("saved")
            goBack()
        case .hotkey: break
        case .web: if !trimmed.isEmpty { Feedback.tap(); visit(trimmed) }
        case .terminal: break
        case .speed: Feedback.tap(); SpeedTest.shared.running ? SpeedTest.shared.stop() : SpeedTest.shared.start()
        case .ai:
            let ai = Asker.shared
            if !trimmed.isEmpty || !ai.pictures.isEmpty { let q = trimmed; type(""); focusTick += 1; Feedback.tap(); ai.ask(q) }
            else if ai.busy { break }
            else if ai.turns.last?.state == .failed { Feedback.tap(); ai.again() }
        default: if let item = current, let first = item.actions().first { perform(first, on: item) }
        }
    }

    func newChat() { Asker.fresh(); type(""); focusTick += 1; Feedback.tap() }

    var isChat: Bool { if case .ai = mode { return true }; return false }

    private var snapAction: Action {
        let why = AIModels.shared.blind
        return Action(id: "snap", title: why == nil ? "snap something" : "snap (it can’t see)", glyph: .camera, key: .char("s", [.command, .shift]), off: why != nil) { .after { Snap.start() } }
    }

    /// What the + opens.
    func toggleAdd() {
        if sheet?.side == .menu { return closeSheet() }
        show(Sheet(side: .menu, title: "chat", actions: [
            snapAction,
            Action(id: "new", title: "new chat", glyph: .plus, key: .char("n", .command)) { [weak self] in self?.newChat(); return .stay },
            Action(id: "chats", title: "all chats", glyph: .history, key: .char("p", .command)) { .go(.chats) },
        ]))
    }

    func chooseAI() {
        show(Sheet(side: .top, title: "who answers", actions: Asker.ready.map { p in Action(id: "use\(p.rawValue)", title: p.name, glyph: .spark, ticked: p == Asker.shared.provider) { Asker.shared.use(p); return .stay } }
            + [Action(id: "settings", title: "set up another…", glyph: .gear) { .after { SettingsWindow.open(.ai) } }]))
    }

    func chooseModel() {
        let all = AIModels.shared.list(Asker.shared.provider), now = AIModels.shared.current?.id
        guard !all.isEmpty else {
            HUD.show(AIModels.shared.looking ? "still asking which models it has" : "\(Asker.shared.provider.name) didn’t list any models", bad: true)
            Task { await AIModels.shared.load(again: true) }
            return
        }
        show(Sheet(side: .top, title: "model", actions: all.map { m in Action(id: "model:" + m.id, title: m.name, glyph: m.sees ? .eye : .text, ticked: m.id == now) { Store.shared.change { $0.aiModel = m.id }; return .stay } }))
    }

    func chooseEffort() {
        let ai = Asker.shared, levels = AIModels.shared.current?.efforts ?? []
        var a: [Action] = levels.isEmpty ? [] : ([""] + levels).map { e in Action(id: "effort:" + e, title: e.isEmpty ? "its default" : e, glyph: .gauge, ticked: e == ai.effort) { Store.shared.change { $0.aiEffort = e }; return .stay } }
        if ai.provider == .claudeCode {
            a.append(Action(id: "deep", title: "ultrathink, for this chat", glyph: .spark, ticked: ai.deep) { ai.deep.toggle(); return .stay })
            let tools = prefs.aiTools
            a.append(Action(id: "team", title: tools ? "ultracode, for this chat" : "ultracode (needs its tools on)", glyph: .layers, ticked: ai.team, off: !tools) { ai.team.toggle(); return .stay })
        }
        guard !a.isEmpty else { return HUD.show("this model has no effort setting", bad: true) }
        show(Sheet(side: .top, title: ai.provider == .claudeCode ? "effort. the ultra ones use far more of your limit" : "effort", actions: a))
    }

    enum ChatFilter: String, CaseIterable {
        case all, potassium, claude, codex
        var title: String { self == .all ? "all chats" : rawValue }
    }

    func toggleChatFilter() {
        if sheet?.side == .filter { return closeSheet() }
        show(Sheet(side: .filter, title: "show", actions: ChatFilter.allCases.map { f in
            Action(id: "chats:" + f.rawValue, title: f.title, glyph: f == .all ? .layers : f == .potassium ? .spark : .term, ticked: f == chatFilter) { [weak self] in
                self?.chatFilter = f
                return .reload
            }
        }))
    }

    /// Your chats here, and your sessions in Claude Code, the Claude app and Codex, newest first.
    private func chatSections() -> [Sect] {
        let q = Fuzzy.fold(trimmed)
        func fits(_ title: String, _ words: String) -> Bool { q.isEmpty || Fuzzy.fold(title + " " + words).contains(q) || Fuzzy.score(folded: q, in: Fuzzy.fold(title)) != nil }
        func ago(_ d: Date) -> String { Date().timeIntervalSince(d) < 60 ? "just now" : d.formatted(.relative(presentation: .numeric, unitsStyle: .narrow)) }
        var all: [(at: Date, item: Item)] = []
        if chatFilter == .all || chatFilter == .potassium {
            all += Chats.shared.rows.filter { fits($0.title, $0.words) }.map { r in
                (r.at, Item(id: "chat:" + r.id, title: r.title, sub: "potassium", kind: Talks.shared.asks(r.id) ? "needs a yes or no" : Talks.shared.busy(r.id) ? "answering…" : ago(r.at), picture: .logo(r.ai.logo)) { [
                    Action(id: "open", title: "open chat", glyph: .open, key: .enter) { Asker.open(r.id); return .go(.ai("")) },
                    Action(id: "new", title: "new chat", glyph: .plus, key: .char("n", .command)) { Asker.fresh(); return .go(.ai("")) },
                    Action(id: "delete", title: "delete chat", glyph: .trash, key: .init(press: .code(51), mods: .command), danger: true, confirm: true) { Chats.shared.delete(r.id); return .reload },
                ] })
            }
        }
        if chatFilter != .potassium {
            // archived ones only turn up when you look for them
            all += Sessions.shared.rows.filter { (chatFilter == .all || $0.codex == (chatFilter == .codex)) && (!q.isEmpty || !$0.archived) && fits($0.title, $0.place + " " + $0.from) }.map { r in
                (r.at, Item(id: "session:" + r.id, title: r.title, sub: [r.from, r.place, r.archived ? "archived" : ""].filter { !$0.isEmpty }.joined(separator: " · "), kind: ago(r.at), picture: .logo(r.codex ? "openai" : "claude")) { [weak self] in self?.sessionActions(r) ?? [] })
            }
        }
        all.sort { $0.at > $1.at }
        let day = Calendar.current, week = Date().addingTimeInterval(-7 * 86400), shown = all.prefix(250)
        let start = Item(id: "chat.new", title: q.isEmpty ? "new chat" : "ask “\(trimmed)”", sub: Asker.shared.provider.name, picture: .glyph(q.isEmpty ? .plus : .spark)) { [weak self] in [
            Action(id: "open", title: q.isEmpty ? "start" : "ask", glyph: .plus, key: .enter) {
                let words = self?.trimmed ?? ""
                Asker.fresh()
                self?.query = ""
                self?.go(.ai(""))
                if !words.isEmpty { Asker.shared.ask(words) }
                return .stay
            },
        ] }
        // a few words is a question; one or two is looking for something
        let asking = q.split(separator: " ").count > 3 || shown.isEmpty
        return (q.isEmpty || asking ? sect("start", [start]) : [])
            + sect("today", shown.filter { day.isDateInToday($0.at) }.map(\.item))
            + sect("yesterday", shown.filter { day.isDateInYesterday($0.at) }.map(\.item))
            + sect("this week", shown.filter { !day.isDateInToday($0.at) && !day.isDateInYesterday($0.at) && $0.at > week }.map(\.item))
            + sect("earlier", shown.filter { $0.at <= week && !day.isDateInYesterday($0.at) }.map(\.item))
            + (q.isEmpty || asking ? [] : sect("something new", [start]))
    }

    private func sessionActions(_ r: Sessions.Row) -> [Action] {
        [
            Action(id: "open", title: "open", glyph: .open, key: .enter) { Asker.open(r); return .go(.ai("")) },
            Action(id: "app", title: r.codex ? "open in codex" : "open in claude", glyph: .window, key: .char("o", .command)) {
                var u = URLComponents()
                u.scheme = r.codex ? "codex" : "claude"
                u.host = r.codex ? "threads" : "resume"
                if r.codex { u.path = "/" + r.id } else { u.queryItems = [.init(name: "session", value: r.id), .init(name: "cwd", value: r.folder)] }
                guard let link = u.url, NSWorkspace.shared.urlForApplication(toOpen: link) != nil else { HUD.show("that app isn’t on this mac", bad: true); return .stay }
                return .after { NSWorkspace.outside?.open(link) }
            },
            Action(id: "terminal", title: "carry on in the terminal", glyph: .term, key: .char("t", .command)) { [weak self] in
                func quote(_ s: String) -> String { "'" + s.replacing("'", with: "'\\''") + "'" }
                let run = r.codex ? "\(quote(Asker.codex ?? "codex")) resume \(quote(r.id))" : "claude --resume \(quote(r.id))"
                self?.terminal(running: (r.folder.isEmpty ? "" : "cd \(quote(r.folder)) && ") + run)
                return .stay
            },
            Action(id: "new", title: "new chat", glyph: .plus, key: .char("n", .command)) { Asker.fresh(); return .go(.ai("")) },
        ]
    }

    func chatsChanged() { if mode == .chats { rebuild() } }

    /// From the title of a chat: straight to another one.
    func switchChat() {
        let now = Asker.shared
        var a = [Action(id: "new", title: "new chat", glyph: .plus) { [weak self] in self?.newChat(); return .stay }]
        a += Chats.shared.rows.prefix(6).map { r in Action(id: "to:" + r.id, title: String(r.title.prefix(42)), glyph: Talks.shared.busy(r.id) ? .restart : .spark, ticked: r.id == now.chat) { [weak self] in Asker.open(r.id); self?.focusTick += 1; return .stay } }
        a.append(Action(id: "all", title: "all chats", glyph: .history) { .go(.chats) })
        show(Sheet(side: .top, title: "switch chat", actions: a))
    }

    private var chatActions: [Action] {
        let ai = Asker.shared
        var a: [Action] = []
        if ai.busy { a.append(Action(id: "stop", title: "stop", glyph: .close) { ai.halt(); return .stay }) }
        if !ai.answer.isEmpty {
            a.append(Action(id: "copy", title: "copy answer", glyph: .copy, key: .char("c", .command)) { [weak self] in self?.copyAnswer(); return .stay })
            a.append(Action(id: "copyall", title: "copy whole chat", glyph: .copy, key: .char("c", [.command, .shift])) {
                Clip.copy(ai.turns.filter { $0.state != .failed }.map { "**\($0.question)**\n\n\($0.answer)" }.joined(separator: "\n\n"))
                HUD.show("copied")
                return .stay
            })
        }
        if !ai.turns.isEmpty, !ai.busy { a.append(Action(id: "again", title: "try again", glyph: .restart, key: .char("r", .command)) { ai.again(); return .stay }) }
        a.append(Action(id: "new", title: "new chat", glyph: .plus, key: .char("n", .command)) { [weak self] in self?.newChat(); return .stay })
        a.append(snapAction)
        a.append(Action(id: "chats", title: "all chats", glyph: .history, key: .char("p", .command)) { .go(.chats) })
        a.append(Action(id: "ai", title: "change ai", glyph: .spark, key: .char("a", [.command, .shift])) { [weak self] in self?.chooseAI(); return .stay })
        a.append(Action(id: "model", title: "change model", glyph: .layers, key: .char("m", [.command, .shift])) { [weak self] in self?.chooseModel(); return .stay })
        a.append(Action(id: "effort", title: "change effort", glyph: .gauge, key: .char("e", [.command, .shift])) { [weak self] in self?.chooseEffort(); return .stay })
        a.append(Action(id: "settings", title: "ai settings", glyph: .gear) { .after { SettingsWindow.open(.ai) } })
        return a
    }

    func copyAnswer() {
        guard !Asker.shared.answer.isEmpty else { return Feedback.no() }
        Clip.copy(Asker.shared.answer)
        HUD.show("copied")
    }

    func perform(_ a: Action, on item: Item?) {
        if a.off { return Feedback.no() }
        if a.confirm, confirming != a.id { confirming = a.id; Feedback.no(); return }
        confirming = nil
        sheet = nil
        let id = item?.id ?? "", text = query
        let outcome = a.run()
        if let item, item.learns, ["run", "open", "type", "copy"].contains(a.id) {
            if case .stay = outcome {} else { usage.record(id, query: mode == .root ? text : "") }
        }
        Feedback.done()
        switch outcome {
        case .close: close()
        case .stay: break
        case .reload: rebuild()
        case .go(let m): go(m)
        case .after(let f):
            close()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) { f() }
        }
    }

    /// Runs something by id, from its shortcut or a link.
    func run(id: String, argument: String? = nil) {
        if let c = Commands.find(id), c.on(prefs) {
            if c.ask != nil, (argument ?? "").isEmpty { return LauncherWindow.shared.show(.argument(id)) }
            if c.confirm { return LauncherWindow.shared.show(.root, query: c.title) }
            usage.record(id, query: "")
            switch c.run(argument ?? "") {
            case .go(let m): LauncherWindow.shared.isOpen && mode == m ? LauncherWindow.shared.hide() : LauncherWindow.shared.show(m)
            case .after(let f): f()
            default: break
            }
        } else if let item = item(id: id), let first = item.actions().first {
            usage.record(id, query: "")
            _ = first.run()
        }
    }

    // MARK: the little menus

    func toggleActions() {
        if sheet?.side == .actions { return closeSheet() }
        if case .ai = mode { return show(Sheet(side: .actions, title: "chat", actions: chatActions)) }
        guard let item = current else { return }
        let a = item.actions()
        if !a.isEmpty { show(Sheet(side: .actions, title: item.title, actions: a)) }
    }

    func toggleMenu() {
        if sheet?.side == .menu { return closeSheet() }
        show(Sheet(side: .menu, title: "potassium", actions: [
            Action(id: "settings", title: "settings", glyph: .gear, key: .char(",", .command)) { .after { SettingsWindow.open() } },
            Action(id: "customise", title: "customise", glyph: .drop) { .after { SettingsWindow.open(.customise) } },
            Action(id: "shortcuts", title: "shortcuts", glyph: .keyboard) { .after { SettingsWindow.open(.shortcuts) } },
            Action(id: "extensions", title: "extensions", glyph: .grid) { .after { SettingsWindow.open(.extensions) } },
            Action(id: "about", title: "about and updates", glyph: .info) { .after { SettingsWindow.open(.about) } },
            Action(id: "quit", title: "quit potassium", glyph: .off, danger: true) { .after { NSApp.terminate(nil) } },
        ]))
    }

    func toggleFilter() {
        guard case .files = mode else { return }
        if sheet?.side == .filter { return closeSheet() }
        show(Sheet(side: .filter, title: "show", actions: FileFilter.allCases.map { f in
            Action(id: f.rawValue, title: f.title, glyph: Self.glyph(f), ticked: f == filter) { [weak self] in
                self?.filter = f
                self?.fileHits = []
                self?.changed()
                return .stay
            }
        }))
    }

    static func glyph(_ f: FileFilter) -> Glyph {
        switch f {
        case .names: .search
        case .contents: .text
        case .folders: .folder
        case .documents: .doc
        case .images: .image
        case .videos: .play
        }
    }

    private func show(_ s: Sheet) {
        sheetQuery = ""
        sheetIndex = 0
        confirming = nil
        sheet = s
        Feedback.tap()
    }

    func closeSheet() { sheet = nil; confirming = nil; focusTick += 1; Feedback.tap() }

    func typeInSheet(_ s: String) { sheetQuery = s; sheetIndex = 0; confirming = nil }

    var sheetActions: [Action] {
        guard let sheet else { return [] }
        let q = Fuzzy.fold(sheetQuery).trimmingCharacters(in: .whitespaces)
        return q.isEmpty ? sheet.actions : sheet.actions.filter { Fuzzy.score(folded: q, in: $0.title) != nil }
    }

    func moveInSheet(_ by: Int) {
        let n = sheetActions.count
        guard n > 0 else { return }
        sheetIndex = (sheetIndex + by + n) % n
        confirming = nil
        Feedback.tap()
    }

    func hoverInSheet(_ i: Int) { if i != sheetIndex { sheetIndex = i; confirming = nil; Feedback.tick() } }

    func chooseInSheet() {
        let a = sheetActions
        if a.indices.contains(sheetIndex) { perform(a[sheetIndex], on: sheet?.side == .actions ? current : nil) }
    }

    // MARK: keys

    /// Every key goes through here first. True means it's been dealt with.
    func key(_ e: NSEvent, hasSelection: Bool, typing: Bool = true) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .option, .control, .shift])
        if case .hotkey(let id, _) = mode { return record(e, for: id) }

        if sheet != nil {
            switch (e.keyCode, mods) {
            case (53, _): closeSheet(); return true
            case (126, []), (35, .control): moveInSheet(-1); return true
            case (125, []), (45, .control), (48, []): moveInSheet(1); return true
            case (36, []), (76, []): chooseInSheet(); return true
            case (40, .command): closeSheet(); return true
            case (49, []) where sheetQuery.isEmpty:
                if let look = sheet?.actions.first(where: { $0.id == "look" }) { perform(look, on: current); return true }
            default: break
            }
            if let hit = sheet?.actions.first(where: { $0.key?.matches(e) == true }) {
                if hit.confirm, let i = sheetActions.firstIndex(where: { $0.id == hit.id }) { sheetIndex = i }
                perform(hit, on: sheet?.side == .actions ? current : nil)
                return true
            }
            return false
        }

        if case .web = mode {
            switch (e.keyCode, mods) {
            case (36, .command), (76, .command): MiniWeb.shared.outside(); close(); return true
            case (13, .command): close(); return true
            case (15, .command): MiniWeb.shared.reload(); return true
            case (33, .command): MiniWeb.shared.back(); return true
            case (30, .command): MiniWeb.shared.forward(); return true
            case (37, .command): focusTick += 1; return true
            case (53, _): if typing, !query.isEmpty { type(""); focusTick += 1 } else if !goBack() { close() }; return true
            // the page gets every other key while you're clicked into it
            case (36, []) where typing, (76, []) where typing: choose(); return true
            default: return false
            }
        }
        if case .ai = mode {
            if let a = Asks.shared.of(.shared) {
                if e.keyCode == 36, mods == .command { if !e.isARepeat { Asks.shared.answer(a, true) }; return true }
                if e.keyCode == 2, mods == .command { if !e.isARepeat { Asks.shared.answer(a, false) }; return true }
            }
            switch (e.keyCode, mods) {
            case (45, .command): newChat(); return true
            // rubbing out what you typed shouldn't throw you out of the chat
            case (51, []) where query.isEmpty: return true
            case (15, .command): Asker.shared.again(); return true
            case (35, .command): go(.chats); return true
            case (53, _) where Asker.shared.busy: Asker.shared.halt(); Feedback.tap(); return true
            default: break
            }
        }
        if mode == .terminal {
            let t = Terms.shared
            switch (e.keyCode, mods) {
            case (17, .command): t.add(); return true
            case (13, .command): if let c = t.current { t.close(c) }; return true
            case (33, .command): leaveTerminal(); return true
            case (33, [.command, .shift]), (48, [.control, .shift]): t.step(-1); return true
            case (30, [.command, .shift]), (48, .control): t.step(1); return true
            case (43, .command): close(); SettingsWindow.open(); return true
            case (40, .command): (LauncherWindow.shared.first as? TermView)?.wipe(); return true
            // esc belongs to whatever is running, and leaves when nothing is
            case (53, []) where t.current?.busy != true: leaveTerminal(); return true
            default:
                if mods == .command, let n = Int(e.charactersIgnoringModifiers ?? ""), n > 0 { t.pick(n - 1); return true }
                return false
            }
        }

        switch (e.keyCode, mods) {
        case (53, _):
            if confirming != nil { confirming = nil }
            else if !query.isEmpty, mode == .root { type(""); focusTick += 1 }
            else if !goBack() { close() }
            return true
        case (126, []), (35, .control): move(-1); return true
        case (125, []), (45, .control): move(1); return true
        case (123, []) where mode == .emoji || mode == .walls: if selected > 0 { moved = true; selected -= 1; Feedback.tap() }; return true
        case (124, []) where mode == .emoji || mode == .walls: if selected < count - 1 { moved = true; selected += 1; Feedback.tap() }; return true
        case (36, []), (76, []): choose(); return true
        case (48, []): current?.tab?(); return true
        case (40, .command): toggleActions(); return true
        case (35, .command): mode == .chats ? toggleChatFilter() : toggleFilter(); return true
        case (43, .command): close(); SettingsWindow.open(); return true
        case (13, .command): close(); return true
        case (51, []) where query.isEmpty: goBack(); return true
        default: break
        }
        // copy means the text you've selected, if you've selected some
        if mods == .command, hasSelection, ["c", "x"].contains(e.charactersIgnoringModifiers) { return false }
        if case .ai = mode, let hit = chatActions.first(where: { $0.key?.matches(e) == true }) { perform(hit, on: nil); return true }
        guard !mods.subtracting(.shift).isEmpty, let item = current else { return false }
        guard let hit = item.actions().first(where: { $0.key?.matches(e) == true }) else { return false }
        perform(hit, on: item)
        return true
    }

    private func record(_ e: NSEvent, for id: String) -> Bool {
        if e.keyCode == 53 { goBack(); return true }
        if e.keyCode == 51, e.modifierFlags.intersection([.command, .option, .control, .shift]).isEmpty {
            Store.shared.change { $0.hotkeys[id] = nil }
            HUD.show("shortcut removed")
            goBack()
            return true
        }
        guard let combo = KeyCombo(e) else { clash = "add ⌘, ⌥ or ⌃"; Feedback.no(); return true }
        if let why = Hotkeys.problem(with: combo, for: id) { clash = why; Feedback.no(); return true }
        Store.shared.change { $0.hotkeys[id] = combo }
        Feedback.done()
        HUD.show("shortcut saved")
        goBack()
        return true
    }
}
