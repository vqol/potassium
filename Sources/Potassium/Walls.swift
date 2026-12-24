import AppKit
import Observation
import PotassiumCore
import SwiftUI

/// Wallpapers. None of them come with the app: the list and small pictures are fetched when you open the page,
/// and a full one only when you pick it.
@MainActor @Observable final class Walls {
    static let shared = Walls()
    struct One: Codable, Identifiable, Equatable { let name: String, about: String, file: String, bytes: Int; var id: String { name } }
    private struct List: Codable { let wallpapers: [One] }

    private(set) var all: [One] = []
    private(set) var small: [String: NSImage] = [:]
    private(set) var looking = false
    private(set) var problem = ""
    private(set) var fetching: String?
    private(set) var current = ""
    @ObservationIgnored private var at = Date.distantPast

    @ObservationIgnored private let home: URL = {
        #if DEBUG
        if let s = ProcessInfo.processInfo.environment["POTASSIUM_WALLS"], let u = URL(string: s) { return u }
        #endif
        return URL(string: "https://raw.githubusercontent.com/vqol/potassium/main/wallpaper/")!
    }()
    private var folder: URL { Home.folder.appending(path: "wallpapers", directoryHint: .isDirectory) }
    private func kept(_ path: String) -> URL { folder.appending(path: path) }
    func has(_ w: One) -> Bool { FileManager.default.fileExists(atPath: kept(w.file).path) }

    /// Only plain names, so a list can't point outside the folder.
    private static func safe(_ w: One) -> Bool { w.file.wholeMatch(of: /[a-z0-9-]{1,60}\.jpg/) != nil && w.name.count < 40 && w.about.count < 80 }
    private static func read(_ d: Data) -> [One]? { (try? JSONDecoder().decode(List.self, from: d)).map { Array($0.wallpapers.filter(safe).prefix(200)) } }

    func open() {
        mark()
        if all.isEmpty, let d = try? Data(contentsOf: kept("index.json")), let l = Self.read(d) { all = l; loadKept() }
        guard !looking, Date().timeIntervalSince(at) > 600 else { return }
        looking = true
        problem = ""
        Task {
            defer { looking = false; Launcher.shared.wallsChanged() }
            do {
                let d = try await get("index.json", most: 500_000)
                guard let l = Self.read(d) else { throw URLError(.cannotParseResponse) }
                all = l
                at = Date()
                keep(d, "index.json")
                Launcher.shared.wallsChanged()
            } catch { problem = all.isEmpty ? Self.why(error) : "" }
            await fill()
        }
    }

    private func loadKept() { for w in all where small[w.name] == nil { small[w.name] = NSImage(contentsOf: kept("small/" + w.file)) } }

    private func fill() async {
        loadKept()
        for w in all where small[w.name] == nil {
            guard let d = try? await get("small/" + w.file, most: 2_000_000), let i = NSImage(data: d) else { continue }
            keep(d, "small/" + w.file)
            withAnimation(Motion.wing) { small[w.name] = i }
        }
    }

    private func get(_ path: String, most: Int) async throws -> Data {
        let (d, reply) = try await URLSession(configuration: .ephemeral).data(for: URLRequest(url: home.appending(path: path), timeoutInterval: 60))
        let code = (reply as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200 else { throw URLError(code == 404 ? .fileDoesNotExist : .badServerResponse) }
        guard d.count <= most else { throw URLError(.dataLengthExceedsMaximum) }
        return d
    }
    private static func why(_ e: Error) -> String { (e as? URLError)?.code == .fileDoesNotExist ? "the wallpapers aren’t on github yet." : "couldn’t reach github. check your connection." }

    @discardableResult private func keep(_ d: Data, _ path: String) -> Bool {
        let u = kept(path)
        try? FileManager.default.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        return (try? d.write(to: u, options: .atomic)) != nil
    }

    private func full(_ w: One, _ then: @escaping @MainActor (URL) -> Void) {
        if has(w) { return then(kept(w.file)) }
        guard fetching == nil else { return }
        fetching = w.name
        Task {
            defer { fetching = nil; Launcher.shared.wallsChanged() }
            do {
                let d = try await get(w.file, most: 40_000_000)
                guard NSImage(data: d) != nil, keep(d, w.file) else { throw URLError(.cannotDecodeContentData) }
                then(kept(w.file))
            } catch { HUD.show(Self.why(error), bad: true) }
        }
    }

    /// On every screen. macOS only lets an app change the space you're looking at.
    func use(_ w: One) {
        full(w) { u in
            if Home.testing == nil {
                var worked = !NSScreen.screens.isEmpty
                for s in NSScreen.screens { worked = (try? NSWorkspace.shared.setDesktopImageURL(u, for: s, options: [.imageScaling: NSImageScaling.scaleProportionallyUpOrDown.rawValue, .allowClipping: true])) != nil && worked }
                guard worked else { HUD.show("macos didn’t let that change", bad: true); return }
            }
            withAnimation(Motion.wing) { self.current = w.name }
            Feedback.tap()
            HUD.show("\(w.name) is your wallpaper")
        }
    }

    func save(_ w: One) {
        full(w) { u in
            let base = URL.downloadsDirectory
            var to = base.appending(path: "potassium " + w.file), n = 2
            while FileManager.default.fileExists(atPath: to.path) { to = base.appending(path: "potassium \(w.name) \(n).jpg"); n += 1 }
            do { try FileManager.default.copyItem(at: u, to: to); HUD.show("saved in downloads") } catch { HUD.show("couldn’t save it", bad: true) }
        }
    }

    private func mark() {
        guard Home.testing == nil, let s = NSScreen.main, let u = NSWorkspace.shared.desktopImageURL(for: s) else { return }
        current = u.deletingLastPathComponent().standardizedFileURL == folder.standardizedFileURL ? u.deletingPathExtension().lastPathComponent : ""
    }

    func item(_ w: One) -> Item {
        Item(id: "wall:" + w.name, title: w.name, sub: w.about, picture: .glyph(.image), actions: {
            [Action(id: "use", title: "set as wallpaper", glyph: .image, key: .enter) { Walls.shared.use(w); return .stay },
             Action(id: "save", title: "save to downloads", glyph: .tray, key: .char("s", .command)) { Walls.shared.save(w); return .stay }]
        })
    }
}

struct WallGrid: View {
    static let columns = 3
    let model: Launcher, m: Metrics
    var body: some View {
        let walls = Walls.shared, gap = 10 * m.s, wide = (m.width - 32 * m.s - gap * 2) / 3
        ScrollViewReader { proxy in
            ScrollView {
                if model.rows.isEmpty, walls.looking {
                    grid(wide, gap) { ForEach(0..<9, id: \.self) { _ in Bone(width: wide, height: wide * 0.625, radius: 12 * m.s).padding(.bottom, 24 * m.s) } }
                } else if model.rows.isEmpty {
                    Text(walls.problem.isEmpty ? "nothing found" : walls.problem).font(.system(size: m.font, weight: .medium)).foregroundStyle(Theme.faint).padding(24)
                } else {
                    grid(wide, gap) { ForEach(Array(model.rows.enumerated()), id: \.element.id) { i, r in cell(i, r, wide).id(r.id) } }
                }
            }
            .scrollIndicators(.never)
            .onChange(of: model.selected) { _, i in if model.rows.indices.contains(i) { withAnimation(Motion.wing) { proxy.scrollTo(model.rows[i].id) } } }
        }
        .frame(width: m.width)
    }

    private func grid(_ wide: Double, _ gap: Double, @ViewBuilder _ inside: () -> some View) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.fixed(wide), spacing: gap), count: Self.columns), spacing: 6 * m.s, content: inside)
            .padding(.horizontal, 16 * m.s).padding(.top, 6 * m.s).padding(.bottom, 58 * m.s)
    }

    private func cell(_ i: Int, _ r: Item, _ wide: Double) -> some View {
        let walls = Walls.shared, on = i == model.selected, shape = RoundedRectangle(cornerRadius: 12 * m.s, style: .continuous)
        return VStack(alignment: .leading, spacing: 5 * m.s) {
            ZStack {
                if let p = walls.small[r.title] { Image(nsImage: p).resizable().aspectRatio(contentMode: .fill).transition(.opacity) } else { Bone(width: wide, height: wide * 0.625, radius: 12 * m.s) }
                if walls.fetching == r.title { Color.black.opacity(0.45); ProgressView().controlSize(.small).tint(.white) }
            }
            .frame(width: wide, height: wide * 0.625).clipShape(shape)
            .overlay { shape.strokeBorder(.white.opacity(on ? 0.9 : 0.12), lineWidth: on ? 2 : 1) }
            .overlay(alignment: .topTrailing) { if walls.current == r.title { Icon(.tick, 12 * m.s).foregroundStyle(.black).padding(4 * m.s).background(.white, in: .circle).padding(7 * m.s) } }
            Text(r.title).font(.system(size: 12 * m.s, weight: .medium)).foregroundStyle(on ? Theme.text : Theme.dim).padding(.leading, 3 * m.s)
        }
        .padding(.bottom, 4 * m.s).contentShape(.rect)
        .onTapGesture { model.click(i) }
        .onContinuousHover { if case .active = $0, model.mouseMoved() { model.select(i) } }
        .accessibilityElement(children: .ignore).accessibilityLabel(r.title + ", " + r.sub).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}
