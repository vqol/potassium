import AppKit
import CryptoKit
import Observation
import PotassiumCore
import SwiftUI

/// The store: themes and extensions other people can add to, kept as small json files on github.
/// Nothing is asked for until you open it, and nothing runs until you get it.
@MainActor @Observable final class Market {
    static let shared = Market()

    /// One that's on this mac. `raw` is what the rest of the app knows it by.
    struct Got: Identifiable {
        let raw: String, about: Manifest, folder: URL, mine: Bool, panel: Bool
        var id: String { raw }
        var search: Bool { about.search != nil }
    }
    struct Shown { var rows: [ExtRow] = [], problem: String?, at = Date.distantPast, busy = false }

    private(set) var index: StoreIndex?
    private(set) var got: [Got] = []
    private(set) var themes: [ThemeFile] = []
    private(set) var shown: [String: Shown] = [:]
    private(set) var hits: Shown = .init()
    private(set) var pictures: [String: NSImage] = [:]
    private(set) var looking = false
    private(set) var problem = ""
    private(set) var busy: Set<String> = []
    /// New versions that want to reach more sites, so they wait for a yes.
    private(set) var wants: Set<String> = []
    @ObservationIgnored private var at = Date.distantPast
    @ObservationIgnored private var asking: Task<Void, Never>?

    @ObservationIgnored private let home: URL = {
        #if DEBUG
        if let s = ProcessInfo.processInfo.environment["POTASSIUM_STORE"], let u = URL(string: s) { return u }
        #endif
        return URL(string: "https://raw.githubusercontent.com/vqol/potassium/main/store/")!
    }()
    private var base: URL { Home.folder.appending(path: "store", directoryHint: .isDirectory) }
    private var kept: URL { base.appending(path: "cache", directoryHint: .isDirectory) }
    static var workshop: URL { Home.folder.appending(path: "my extensions", directoryHint: .isDirectory) }

    private init() { read() }

    // MARK: on this mac

    private func read() {
        func folders(_ u: URL) -> [URL] { ((try? FileManager.default.contentsOfDirectory(at: u, includingPropertiesForKeys: [.isDirectoryKey], options: .skipsHiddenFiles)) ?? []).filter { (try? $0.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true }.sorted { $0.lastPathComponent < $1.lastPathComponent } }
        func load(_ f: URL, _ mine: Bool) -> Got? {
            guard let d = try? Data(contentsOf: f.appending(path: "extension.json")), let m = try? JSONDecoder().decode(Manifest.self, from: d), m.problem == nil, let s = try? String(contentsOf: f.appending(path: "main.js"), encoding: .utf8) else { return nil }
            return Got(raw: (mine ? "my." : "x.") + m.id, about: m, folder: f, mine: mine, panel: s.contains("potassium.panel"))
        }
        var seen = Set<String>()
        got = (folders(base.appending(path: "extensions")).compactMap { load($0, false) } + folders(Self.workshop).compactMap { load($0, true) }).filter { seen.insert($0.raw).inserted }
        themes = ((try? FileManager.default.contentsOfDirectory(at: base.appending(path: "themes"), includingPropertiesForKeys: nil)) ?? []).sorted { $0.path < $1.path }
            .compactMap { (try? Data(contentsOf: $0)).flatMap { try? JSONDecoder().decode(ThemeFile.self, from: $0) } }.filter { $0.problem == nil }
        for g in got where g.about.icon == "icon.svg" { pictures[g.raw] = (try? Data(contentsOf: g.folder.appending(path: "icon.svg"))).flatMap(Self.drawing) }
    }

    func find(_ raw: String) -> Got? { got.first { $0.raw == raw } }
    func has(_ id: String) -> Bool { got.contains { $0.raw == "x." + id } }
    func theme(_ id: String) -> ThemeFile? { themes.first { $0.id == id } }

    // MARK: the store

    func open() {
        read()
        if index == nil, let d = try? Data(contentsOf: kept.appending(path: "index.json")) { index = StoreIndex.read(d) }
        guard !looking, Date().timeIntervalSince(at) > 600 else { return }
        looking = true
        problem = ""
        Task {
            defer { looking = false; Launcher.shared.marketChanged() }
            do {
                let d = try await get("index.json", most: 2_000_000)
                guard let i = StoreIndex.read(d) else { throw URLError(.cannotParseResponse) }
                index = i
                at = Date()
                write(d, kept.appending(path: "index.json"))
                Launcher.shared.marketChanged()
                await update()
            } catch { problem = index == nil ? Self.why(error) : "" }
            for e in index?.extensions ?? [] where e.about.icon == "icon.svg" && pictures["x." + e.id] == nil {
                if let d = try? await get("extensions/\(e.id)/icon.svg", most: 50_000), let i = Self.drawing(d) { pictures["x." + e.id] = i }
            }
        }
    }

    /// New versions come by themselves, unless they'd reach somewhere new.
    private func update() async {
        for e in index?.extensions ?? [] {
            guard let g = find("x." + e.id), let s = try? Data(contentsOf: g.folder.appending(path: "main.js")), Self.sum(s) != e.sha256 || g.about != e.about else { continue }
            if Set(e.about.sites).isSubset(of: g.about.sites) { _ = await fetch(e) } else { wants.insert(e.id) }
        }
        for t in index?.themes ?? [] where themes.contains(where: { $0.id == t.id && $0 != t }) { save(t) }
        read()
    }

    /// Drawn in the app's own colour, whatever colour it came in.
    private static func drawing(_ d: Data) -> NSImage? {
        guard Manifest.isIcon(d), let i = NSImage(data: d) else { return nil }
        i.isTemplate = true
        return i
    }
    /// Ours don't need a name on them.
    static func maker(_ by: String, _ kind: String) -> String { by == "potassium" ? "built-in " + kind : "developed by " + by }

    private static func sum(_ d: Data) -> String { SHA256.hash(data: d).map { String(format: "%02x", $0) }.joined() }
    private static func why(_ e: Error) -> String { (e as? URLError)?.code == .fileDoesNotExist ? "the store isn’t on github yet." : "couldn’t reach github. check your connection." }

    private func get(_ path: String, most: Int) async throws -> Data {
        let near = kept.appending(path: path)
        do {
            let (d, reply) = try await URLSession(configuration: .ephemeral).data(for: URLRequest(url: home.appending(path: path), timeoutInterval: 20))
            let code = (reply as? HTTPURLResponse)?.statusCode ?? 0
            guard code == 200 else { throw URLError(code == 404 ? .fileDoesNotExist : .badServerResponse) }
            guard d.count <= most else { throw URLError(.dataLengthExceedsMaximum) }
            return d
        } catch { if let d = try? Data(contentsOf: near) { return d }; throw error }
    }

    @discardableResult private func write(_ d: Data, _ u: URL) -> Bool {
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? d.write(to: u, options: .atomic)) != nil
    }

    private func fetch(_ e: StoreIndex.Ext) async -> String? {
        do {
            let s = try await get("extensions/\(e.id)/main.js", most: 200_000)
            // the script has to be the very one the list describes
            guard Self.sum(s) == e.sha256 else { return "that download didn’t match. try again in a minute." }
            let f = base.appending(path: "extensions/\(e.id)", directoryHint: .isDirectory)
            if e.about.icon == "icon.svg", let d = try? await get("extensions/\(e.id)/icon.svg", most: 50_000), Self.drawing(d) != nil { write(d, f.appending(path: "icon.svg")) }
            guard write(s, f.appending(path: "main.js")), let m = try? JSONEncoder().encode(e.about), write(m, f.appending(path: "extension.json")) else { return "couldn’t save it" }
            return nil
        } catch { return Self.why(error) }
    }

    func add(_ e: StoreIndex.Ext) {
        guard busy.insert(e.id).inserted else { return }
        let new = !has(e.id)
        Launcher.shared.marketChanged()
        Task {
            let bad = await fetch(e)
            busy.remove(e.id)
            wants.remove(e.id)
            withAnimation(Motion.snap) { read() }
            shown["x." + e.id] = nil
            if let bad { HUD.show(bad, bad: true) } else {
                if new, let x = Extra(rawValue: "x." + e.id), x.got?.panel == true {
                    // one place to start with. the rest is up to you
                    Store.shared.change { p in if !p.extNotchOff.contains(x.rawValue) { p.extNotchOff.append(x.rawValue) } }
                    x.show(.home, true)
                    x.fresh()
                }
                Feedback.done()
                HUD.show(new ? "\(e.about.name) added" : "\(e.about.name) updated")
            }
            Launcher.shared.marketChanged()
        }
    }

    func remove(_ raw: String) {
        guard let g = find(raw), !g.mine else { return }
        try? FileManager.default.removeItem(at: g.folder)
        Store.shared.change { p in
            var l = HomeLayout(p.extHome); l.remove(raw); p.extHome = l.saved
            p.extNotchOff.removeAll { $0 == raw }; p.widgets.removeAll { $0 == raw }
        }
        shown[raw] = nil
        withAnimation(Motion.snap) { read() }
        if !NotchModel.Page.shown.contains(Notch.shared.model.page) { Notch.shared.model.page = .home }
        Launcher.shared.marketChanged()
    }

    private func save(_ t: ThemeFile) { if let d = try? JSONEncoder().encode(t) { write(d, base.appending(path: "themes/\(t.id).json")) } }
    func wear(_ t: ThemeFile) {
        if theme(t.id) != t { save(t); read() }
        withAnimation(Motion.snap) { Store.shared.change { $0.look = t.id } }
        Feedback.tap()
        Launcher.shared.marketChanged()
    }

    // MARK: running them

    func settings(_ g: Got) -> [String: String] {
        let mine = (try? Data(contentsOf: g.folder.appending(path: "settings.json"))).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        return Dictionary((g.about.settings ?? []).map { ($0.key, mine[$0.key] ?? $0.value ?? "") }, uniquingKeysWith: { a, _ in a })
    }
    func set(_ g: Got, _ v: [String: String]) {
        if let d = try? JSONEncoder().encode(v) { write(d, g.folder.appending(path: "settings.json")) }
        fresh(g.raw, now: true)
    }

    private func run(_ g: Got, _ query: String?) async -> ExtRunner.Answer {
        guard let s = try? String(contentsOf: g.folder.appending(path: "main.js"), encoding: .utf8) else { return .init(problem: "its main.js is gone") }
        let file = g.folder.appending(path: "kept.json")
        let a = await ExtRunner.run(.init(manifest: g.about, script: s, settings: settings(g), kept: try? Data(contentsOf: file), query: query))
        if let k = a.kept, find(g.raw) != nil { write(k, file) }
        return a
    }

    func fresh(_ raw: String, now: Bool = false) {
        guard let g = find(raw), g.panel, shown[raw]?.busy != true else { return }
        let old = Date().timeIntervalSince(shown[raw]?.at ?? .distantPast)
        guard now || old > (g.mine ? 3 : Double(g.about.every ?? 15) * 60) else { return }
        shown[raw, default: .init()].busy = true
        Task {
            let a = await run(g, nil)
            guard find(raw) != nil else { shown[raw] = nil; return }
            // what was there is better than nothing when the internet goes
            let last = shown[raw]?.rows ?? []
            shown[raw] = Shown(rows: a.problem == nil || g.mine ? a.rows : last, problem: a.problem, at: Date())
            Launcher.shared.marketChanged()
        }
    }

    /// Waits for a pause in the typing.
    func look(_ g: Got, _ q: String) {
        asking?.cancel()
        guard !q.isEmpty else { hits = .init(); return }
        hits.busy = true
        asking = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let a = await run(g, q)
            guard !Task.isCancelled else { return }
            hits = Shown(rows: a.rows, problem: a.problem, at: Date())
            Launcher.shared.marketChanged()
        }
    }

    // MARK: making one

    func start() {
        var name = "hello", n = 2
        while FileManager.default.fileExists(atPath: Self.workshop.appending(path: name).path) { name = "hello-\(n)"; n += 1 }
        let f = Self.workshop.appending(path: name, directoryHint: .isDirectory)
        write(Data(Self.starterAbout.replacing("\"id\": \"hello\"", with: "\"id\": \"\(name)\"").utf8), f.appending(path: "extension.json"))
        write(Data(Self.starter.utf8), f.appending(path: "main.js"))
        withAnimation(Motion.snap) { read() }
        NSWorkspace.outside?.activateFileViewerSelecting([f.appending(path: "main.js")])
        Launcher.shared.marketChanged()
    }

    static let starterAbout = """
    {
      "id": "hello",
      "name": "hello",
      "about": "my first extension",
      "icon": "spark",
      "by": "your name",
      "sites": ["api.github.com"],
      "search": "say something…",
      "settings": [{ "key": "repo", "name": "a github repo", "value": "swiftlang/swift" }]
    }

    """
    static let starter = """
    // shown as a live card in the launcher, the notch or the lock screen
    potassium.panel(async ({ settings }) => {
      const reply = await fetch(`https://api.github.com/repos/${settings.repo}`)
      if (!reply.ok) return [{ name: "no such repo", detail: settings.repo }]
      const repo = await reply.json()
      return [{ name: repo.full_name, detail: "stars", value: repo.stargazers_count.toLocaleString("en-US"), link: repo.html_url }]
    })

    // runs as you type, when it's open in the launcher
    potassium.search(async query => {
      return [{ name: query.toUpperCase(), detail: "louder", copy: query.toUpperCase() }]
    })

    """

    // MARK: in the launcher

    static func picture(_ raw: String, _ icon: String) -> Item.Picture {
        if icon == "icon.svg" { return shared.pictures[raw].map(Item.Picture.image) ?? .glyph(.widgets) }
        return .glyph(Glyph.named[icon] ?? .widgets)
    }

    var commands: [Command] { got.map { g in
        Command(id: "ext:" + g.raw, title: g.about.name, sub: g.about.about, words: ["extension"], glyph: Glyph.named[g.about.icon] ?? .widgets, picture: Self.picture(g.raw, g.about.icon), verb: "open", safe: true) { _ in Extra(rawValue: g.raw).map { .go(.extra($0)) } ?? .stay }
    } }

    /// What one shows when it's open.
    func rows(_ e: Extra, _ g: Got, _ query: String) -> [Item] {
        let now = query.isEmpty || !g.search ? shown[g.raw] ?? .init() : hits
        let q = Fuzzy.fold(query)
        let place = Action(id: "set", title: "extension settings", glyph: .gear, key: .char(",", .command)) { .after { SettingsWindow.open(.extensions) } }
        let again = Action(id: "again", title: "refresh", glyph: .restart, key: .char("r", .command)) { Market.shared.fresh(g.raw, now: true); return .stay }
        var out = now.rows.enumerated().filter { g.search || q.isEmpty || Fuzzy.fold($0.element.name + " " + $0.element.detail).contains(q) }.map { i, r in
            Item(id: "row:\(i)", title: r.name.isEmpty ? r.value : r.name, sub: r.detail, kind: r.name.isEmpty ? "" : r.value, tint: r.tint.map { Extra.tint($0) }, picture: Self.picture(g.raw, g.about.icon), actions: {
                var a: [Action] = []
                if let l = r.link { a.append(Action(id: "open", title: "open \(l.host() ?? "link")", glyph: .open, key: .enter) { NSWorkspace.outside?.open(l); return .close }) }
                let c = r.copy ?? (r.value.isEmpty ? r.name : r.value)
                a.append(Action(id: "copy", title: "copy", glyph: .copy, key: r.link == nil ? .enter : .char("c", .command)) { Clip.copy(c); HUD.show("copied"); return .close })
                return a + [again, place]
            })
        }
        if let p = now.problem { out.insert(Item(id: "problem", title: p, sub: g.mine ? "in your main.js" : "", picture: .glyph(.info), actions: { [again, place] }), at: 0) }
        if out.isEmpty { out = [Item(id: "none", title: now.busy ? "looking…" : query.isEmpty && g.search && !g.panel ? g.about.search! : "nothing found", picture: Self.picture(g.raw, g.about.icon), actions: { [place, again] })] }
        return out
    }

    func shop(_ query: String) -> [Sect] {
        let q = Fuzzy.fold(query)
        func fits(_ s: String...) -> Bool { q.isEmpty || Fuzzy.fold(s.joined(separator: " ")).contains(q) }
        var out: [Sect] = []
        let e = (index?.extensions ?? []).filter { fits($0.about.name, $0.about.about, $0.about.by, "extension") }
        if !e.isEmpty { out.append(Sect(id: "extensions", title: "extensions", items: e.map(item))) }
        let t = (index?.themes ?? []).filter { fits($0.name, $0.by, "theme") }
        if !t.isEmpty { out.append(Sect(id: "themes", title: "themes", items: t.map { t in
            let on = Store.shared.prefs.look == t.id && theme(t.id) != nil
            return Item(id: "theme:" + t.id, title: t.name, sub: Self.maker(t.by, "theme"), kind: on ? "applied" : "theme", picture: .colours(ThemeFile.hex(t.window) ?? 0, ThemeFile.hex(t.accent) ?? 0), actions: {
                [on ? Action(id: "off", title: "back to potassium", glyph: .drop, key: .enter) { Store.shared.change { $0.look = "" }; Market.shared.changed(); return .stay }
                    : Action(id: "wear", title: "apply", glyph: .drop, key: .enter) { Market.shared.wear(t); return .stay }] + Self.person(t.github)
            })
        })) }
        if index != nil, fits("wallpapers", "background") { out.append(Sect(id: "more", title: "more", items: [Item(id: "walls", title: "wallpapers", sub: "made for potassium", picture: .glyph(.image), actions: { [Action(id: "open", title: "open", glyph: .open, key: .enter) { .go(.walls) }] })])) }
        if out.isEmpty, !looking { out = [Sect(id: "", title: "", items: [Item(id: "none", title: problem.isEmpty ? "nothing found" : problem, picture: .glyph(.info))])] }
        return out
    }
    private func changed() { Launcher.shared.marketChanged() }

    static func person(_ g: String?) -> [Action] {
        g.flatMap { URL(string: "https://github.com/" + $0) }.map { u in [Action(id: "who", title: "see who made it", glyph: .globe, key: .char("g", .command)) { NSWorkspace.outside?.open(u); return .close }] } ?? []
    }

    private func item(_ e: StoreIndex.Ext) -> Item {
        let raw = "x." + e.id, mine = has(e.id), new = wants.contains(e.id)
        return Item(id: "store:" + e.id, title: e.about.name, sub: e.about.about + "  ·  " + Self.maker(e.about.by, "extension"), kind: busy.contains(e.id) ? "getting…" : new ? "update" : mine ? "added" : "get", picture: Self.picture(raw, e.about.icon), actions: {
            let get = Action(id: "get", title: new ? "update, it also uses \(e.about.sites.joined(separator: ", "))" : "get", glyph: .plus, key: .enter) { Market.shared.add(e); return .stay }
            let open = Action(id: "open", title: "open", glyph: .open, key: mine && !new ? .enter : .enter(.command)) { Extra(rawValue: raw).map { .go(.extra($0)) } ?? .stay }
            return (new ? [get, open] : mine ? [open] : [get]) + (mine ? [Action(id: "remove", title: "remove", glyph: .trash, key: .char("x", .control), danger: true, confirm: true) { Market.shared.remove(raw); return .stay }] : [])
                + [Action(id: "sites", title: e.about.sites.isEmpty ? "it doesn’t use the internet" : "it talks to " + e.about.sites.joined(separator: ", "), glyph: .shield, off: true) { .stay }] + Self.person(e.about.github)
        })
    }
}

/// Someone's own icon, looking like the rest.
struct DrawnTile: View {
    let image: NSImage, size: CGFloat
    var body: some View {
        Image(nsImage: image).renderingMode(.template).resizable().aspectRatio(contentMode: .fit).frame(width: size * 0.636, height: size * 0.636).foregroundStyle(Theme.glyph).frame(width: size, height: size)
            .background(LinearGradient(colors: [Theme.tileTop, Theme.tileBottom], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: size * 0.27))
    }
}

/// The picture an extension chose, on the usual tile.
struct ExtIcon: View {
    let raw: String, icon: String
    var size: CGFloat = 30
    var body: some View {
        switch Market.picture(raw, icon) {
        case .image(let i): DrawnTile(image: i, size: size)
        case .glyph(let g): Tile(glyph: g, size: size)
        default: EmptyView()
        }
    }
}

// MARK: in settings

struct StoreExtensions: View {
    private var market: Market { .shared }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(market.got) { GotRow(g: $0).id($0.raw + ($0.about.settings ?? []).map(\.key).joined()) }
            HStack { GroupTitle("in the store"); Spacer(); Text("from github. anyone can add one.").font(.system(size: 12)).foregroundStyle(Theme.faint) }.padding(.top, 16)
            if let i = market.index {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) { ForEach(i.extensions, content: card) }
            } else if market.looking {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 2), spacing: 8) { ForEach(0..<6, id: \.self) { _ in Bone(height: 74, radius: 14) } }
            } else { Text(market.problem).font(.system(size: 12.5)).foregroundStyle(Theme.dim).padding(.vertical, 10) }
            Card(radius: 14) {
                HStack(spacing: 12) {
                    Tile(glyph: .hammer, size: 30)
                    VStack(alignment: .leading, spacing: 3) { Text("make your own").font(.system(size: 13, weight: .semibold)); Text("a few lines of javascript. it starts you off with one that works.").font(.system(size: 12)).foregroundStyle(Theme.dim) }
                    Spacer()
                    Pill("read how", height: 26) { NSWorkspace.outside?.open(URL(string: "https://github.com/vqol/potassium/tree/main/sdk")!) }
                    Pill("start one", height: 26) { market.start() }
                }
                .padding(.horizontal, 14).padding(.vertical, 13)
            }
            .padding(.top, 8)
        }
        .onAppear { market.open(); market.got.forEach { market.fresh($0.raw) } }
    }

    private func card(_ e: StoreIndex.Ext) -> some View {
        let mine = market.has(e.id), new = market.wants.contains(e.id)
        return Card(radius: 14) {
            HStack(spacing: 11) {
                ExtIcon(raw: "x." + e.id, icon: e.about.icon)
                VStack(alignment: .leading, spacing: 2) {
                    Text(e.about.name).font(.system(size: 13, weight: .semibold))
                    Text(e.about.about).font(.system(size: 11.5)).foregroundStyle(Theme.dim)
                    By(name: e.about.by, kind: "extension", github: e.about.github)
                }
                .lineLimit(1)
                Spacer(minLength: 6)
                if market.busy.contains(e.id) { ProgressView().controlSize(.small) }
                else if mine, !new { Text("added").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.good) }
                else { Pill(new ? "update" : "get", height: 26) { market.add(e) } }
            }
            .padding(.horizontal, 12).frame(height: 74)
        }
        .help(e.about.sites.isEmpty ? "doesn’t use the internet" : (new ? "the new version talks to " : "talks to ") + e.about.sites.joined(separator: ", "))
    }
}

struct By: View {
    let name: String, kind: String, github: String?
    var body: some View {
        let t = Text(Market.maker(name, kind)).font(.system(size: 11)).foregroundStyle(Theme.faint)
        if let g = github, let u = URL(string: "https://github.com/" + g) { Button { NSWorkspace.outside?.open(u) } label: { t.underline(pattern: .dot) }.buttonStyle(.plain) } else { t }
    }
}

private struct GotRow: View {
    let g: Market.Got
    @State private var typed: [String: String] = [:]
    @State private var sure = false

    var body: some View {
        let e = Extra(rawValue: g.raw), s = Market.shared.shown[g.raw]
        Card(radius: 14) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 12) {
                    ExtIcon(raw: g.raw, icon: g.about.icon)
                    VStack(alignment: .leading, spacing: 3) { Text(g.about.name).font(.system(size: 13, weight: .semibold)); Text(s?.problem ?? g.about.about).font(.system(size: 12)).foregroundStyle(s?.problem == nil ? Theme.dim : Theme.danger) }.lineLimit(1)
                    Spacer(minLength: 8)
                    if g.mine { Pill("show files", height: 26) { NSWorkspace.outside?.open(g.folder) } }
                    else { Pill(sure ? "really remove" : "remove", height: 26) { if sure { Market.shared.remove(g.raw) } else { sure = true } } }
                }
                if let e, g.panel { HStack(spacing: 7) { ForEach(e.places, id: \.self) { PlaceChip(e: e, at: $0) } }.padding(.leading, 42) }
                if let f = g.about.settings, !f.isEmpty {
                    HStack(spacing: 7) {
                        ForEach(f, id: \.key) { f in
                            TextField(f.hint ?? f.name, text: Binding(get: { typed[f.key] ?? "" }, set: { typed[f.key] = String($0.prefix(200)) })).textFieldStyle(.plain).font(.system(size: 12.5)).padding(.horizontal, 10).frame(maxWidth: 190).frame(height: 26)
                                .background(Theme.over(0.06), in: .rect(cornerRadius: 8)).onSubmit(save).help(f.name).accessibilityLabel(f.name)
                        }
                        Pill("save", height: 26, save).disabled(typed == Market.shared.settings(g))
                        Spacer(minLength: 0)
                    }
                    .padding(.leading, 42)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 13)
        }
        .onAppear { typed = Market.shared.settings(g) }
    }
    private func save() { Market.shared.set(g, typed); typed = Market.shared.settings(g); Feedback.tap() }
}
