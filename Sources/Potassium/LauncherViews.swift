import AppKit
import PotassiumCore
import QuickLookThumbnailing
import SwiftUI

struct Cap: View {
    let text: String
    var size: CGFloat = 20
    init(_ t: String, _ size: CGFloat = 20) { text = t; self.size = size }
    var body: some View {
        Text(text).font(.system(size: size * 0.575, weight: .medium)).foregroundStyle(Theme.dim)
            .padding(.horizontal, size * 0.2).frame(minWidth: size, minHeight: size, maxHeight: size)
            .background(Theme.over(0.055), in: .rect(cornerRadius: size / 4))
            .overlay(RoundedRectangle(cornerRadius: size / 4).strokeBorder(Theme.over(0.1)))
            .fixedSize()
    }
}

struct Caps: View {
    let keys: [String]
    var size: CGFloat = 20
    var body: some View { HStack(spacing: 3) { ForEach(Array(keys.enumerated()), id: \.offset) { Cap($0.element, size) } }.accessibilityElement(children: .combine) }
}

struct Tile: View {
    let glyph: Glyph
    var size: CGFloat = 22
    var body: some View {
        Icon(glyph, size * 0.636).foregroundStyle(Theme.glyph).frame(width: size, height: size)
            .background(LinearGradient(colors: [Theme.tileTop, Theme.tileBottom], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: size * 0.27))
    }
}

struct LauncherView: View {
    @State private var model = Launcher.shared
    private var prefs: Prefs { Store.shared.prefs }

    var body: some View {
        let m = Metrics(prefs)
        ZStack(alignment: .topLeading) {
            Backdrop(clear: prefs.clear, grain: prefs.grain)
            if case .extra(.weather) = model.mode, let f = Sky.shared.now { SkyBehind(look: SkyLook(code: f.code, day: f.day), m: m) }
            else if prefs.effect > 0 { Effect(kind: prefs.effect, strength: prefs.effectAmount).allowsHitTesting(false).accessibilityHidden(true) }
            Group {
                if case .hotkey(_, let title) = model.mode { RecordView(title: title, clash: model.clash, m: m) }
                else if model.mode == .walls { WallGrid(model: model, m: m) }
                else if model.mode == .emoji { EmojiGrid(model: model, m: m) }
                else if case .ai = model.mode { ChatView(m: m).frame(width: m.width) }
                else if model.mode == .loads { VStack(spacing: 8 * m.s) { LoadRiver(m: m).padding(.horizontal, 14 * m.s); ListView(model: model, m: m, width: m.width) } }
                else if case .dictionary = model.mode { MeaningView(model: model, m: m).frame(width: m.width) }
                else if model.mode == .arrange {
                    VStack(alignment: .leading, spacing: 14 * m.s) {
                        Arranger(width: m.width - 32 * m.s, s: m.s)
                        Text("drop one on another to share a line, or between two for a line of its own.").font(.system(size: 12 * m.s, weight: .medium)).foregroundStyle(Theme.dim)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 16 * m.s).padding(.top, 4 * m.s).frame(width: m.width, alignment: .leading)
                }
                else if case .extra(let e) = model.mode, e.got == nil { ExtraPanel(extra: e, m: m).frame(width: m.width) }
                else if model.mode == .time { VStack(spacing: 6 * m.s) { TimeChart(m: m).padding(.horizontal, 14 * m.s); ListView(model: model, m: m, width: m.width) } }
                else if model.mode == .speed { SpeedView(m: m).padding(.horizontal, 16 * m.s).frame(width: m.width) }
                else if model.mode == .system { Dashboard(big: true).padding(.horizontal, 16 * m.s).frame(width: m.width) }
                else if case .web = model.mode { MiniWebView(m: m).frame(width: m.width) }
                else if model.mode == .terminal { TerminalView(size: 12 * m.s).padding(.horizontal, 4 * m.s).padding(.bottom, 6 * m.s).frame(width: m.width) }
                else if model.isSplit { SplitView(model: model, m: m) }
                else { ListView(model: model, m: m, width: m.width) }
            }
            .padding(.top, 64 * m.s)
            // rows fade under the bottom bar; the overview has nothing to scroll
            .mask { if model.mode == .system || model.mode == .speed || model.isPane { Rectangle() } else { fade(m) } }
            header(m)
            if model.mode != .terminal { footer(m) }
            if let sheet = model.sheet { sheetView(sheet, m) }
        }
        .frame(width: m.width, height: m.height)
        .clipShape(.rect(cornerRadius: m.radius, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: m.radius, style: .continuous).strokeBorder(Theme.over(0.08)))
        .foregroundStyle(Theme.text)
        .environment(\.colorScheme, .dark)
        .ignoresSafeArea()
    }

    private func fade(_ m: Metrics) -> some View {
        VStack(spacing: 0) {
            Color.black
            LinearGradient(colors: [.black, .black.opacity(prefs.bottomBar ? 0.1 : 1)], startPoint: .top, endPoint: .bottom).frame(height: 58 * m.s)
        }
    }

    // MARK: search bar

    @ViewBuilder private func header(_ m: Metrics) -> some View {
        if model.mode == .root {
            Drawing(prefs.her ? "eyes-white.svg" : "mark-white.svg").frame(width: 26 * m.s, height: 26 * m.s).opacity(0.92).offset(x: 14 * m.s, y: 19 * m.s).accessibilityHidden(true)
        } else {
            Button { if !model.goBack() { model.close() } } label: { Icon(.back, 20 * m.s).foregroundStyle(Theme.dim).frame(width: 44 * m.s, height: 44 * m.s).contentShape(.rect) }
                // the same gap from the top and the side, so its corner runs parallel to the panel's
                .buttonStyle(Hover(radius: max(5 * m.s, m.radius - 10 * m.s))).offset(x: 10 * m.s, y: 10 * m.s).accessibilityLabel("back")
        }
        if case .hotkey(_, let title) = model.mode {
            Text("shortcut for \(title)").font(.system(size: 18 * m.s)).frame(height: 40 * m.s).offset(x: 62 * m.s, y: 12 * m.s)
        } else if case .ai = model.mode {
            ChatHeader(m: m).frame(width: m.width - 80 * m.s, alignment: .leading).offset(x: 58 * m.s, y: 15 * m.s)
        } else if model.mode == .terminal {
            TabStrip(m: m).frame(width: m.width - 72 * m.s, height: 44 * m.s).offset(x: 60 * m.s, y: 10 * m.s)
        } else {
            Field(text: model.query, placeholder: model.placeholder, size: 18 * m.s, active: model.sheet == nil, tick: model.focusTick) { model.type($0) }
                .frame(width: (isFiles ? 490 : model.mode == .chats ? 520 : 650) * m.s, height: 40 * m.s).offset(x: (model.mode == .root ? 50 : 62) * m.s, y: 12 * m.s)
        }
        if isFiles || model.mode == .chats {
            Button { isFiles ? model.toggleFilter() : model.toggleChatFilter() } label: {
                HStack(spacing: 8) {
                    if model.mode == .chats, Sessions.shared.looking { ProgressView().controlSize(.mini) }
                    Text(isFiles ? model.filter.title : model.chatFilter.title)
                    Icon(.chevron, 14 * m.s)
                }
                .font(.system(size: 13 * m.s, weight: .medium)).foregroundStyle(Theme.dim)
                .padding(.leading, 11).padding(.trailing, 9).frame(height: 32 * m.s).contentShape(.rect)
            }
            .buttonStyle(Hover(radius: 9)).frame(width: m.width - 12 * m.s, alignment: .trailing).offset(y: 16 * m.s)
            .help("⌘P")
        }
    }

    private var isFiles: Bool { if case .files = model.mode { return true }; return false }

    // MARK: bottom bar

    @ViewBuilder private func footer(_ m: Metrics) -> some View {
        if case .ai = model.mode {
            // you type here, so it stays even with the bottom bar switched off
            Composer(model: model, m: m).padding(8 * m.s).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        } else if prefs.bottomBar {
            HStack(spacing: 0) {
                if model.mode == .root {
                    Button { model.toggleMenu() } label: { Icon(.lines, 16 * m.s).foregroundStyle(Theme.text).frame(width: 36 * m.s, height: 36 * m.s).contentShape(.circle) }
                        .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).overlay(Circle().strokeBorder(Theme.over(0.12)))
                        .accessibilityLabel("menu")
                }
                if let item = model.current, model.sheet == nil {
                    chosen(m) { RowPicture(item: item, size: 20 * m.s); Text(item.title).lineLimit(1).truncationMode(.tail).foregroundStyle(Theme.text) }
                        .padding(.leading, model.mode == .root ? 8 * m.s : 0).accessibilityLabel("selected: \(item.title)")
                } else if let (glyph, name) = modeName {
                    chosen(m) { Tile(glyph: glyph, size: 20 * m.s); Text(name).lineLimit(1).foregroundStyle(Theme.dim) }
                }
                Spacer(minLength: 12)
                actionBar(m)
            }
            .padding(8 * m.s)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
    }

    /// What's selected, or where you are, at the bottom left.
    private func chosen(_ m: Metrics, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 9 * m.s) { content() }
            .font(.system(size: 13 * m.s, weight: .medium)).padding(.leading, 8 * m.s).padding(.trailing, 14 * m.s).frame(height: 36 * m.s)
            .glassEffect(.regular, in: .capsule).overlay(Capsule().strokeBorder(Theme.over(0.12)))
            .frame(maxWidth: 270 * m.s, alignment: .leading).fixedSize(horizontal: true, vertical: false)
    }

    private var modeName: (Glyph, String)? {
        switch model.mode {
        case .root: nil
        case .files: (.search, "search files")
        case .windows: (.window, "switch windows")
        case .menus: (.menu, "menu commands")
        case .clips: (.clip, "clipboard history")
        case .system: (.gauge, "system overview")
        case .speed: (.gauge, "internet speed")
        case .loads: (.tray, "downloads")
        case .time: (.timer, "screen time")
        case .walls: (.image, "wallpapers")
        case .shop: (.widgets, "store")
        case .uninstall: (.trash, "uninstall an app")
        case .dictionary: (.text, "dictionary")
        case .extra(let e): (e.glyph, e.name)
        case .arrange: (.widgets, "arrange")
        case .ai: (.spark, "ask ai")
        case .chats: (.history, "ai chats")
        case .web: (.globe, MiniWeb.shared.title.isEmpty ? "mini browser" : String(MiniWeb.shared.title.prefix(34)))
        case .terminal: (.term, "terminal")
        case .snippets: (.text, "snippets")
        case .pick(let k): Picks.title(k)
        case .emoji: (.smile, "emoji and symbols")
        case .recents: (.doc, "recent files")
        case .argument(let id): Commands.find(id).map { ($0.glyph, $0.title) }
        case .alias: (.tag, "alias")
        case .hotkey: (.keyboard, "shortcut")
        case .keyword: (.tag, "your own words")
        }
    }

    @ViewBuilder private func actionBar(_ m: Metrics) -> some View {
        switch model.mode {
        case .ai: EmptyView()
        case .alias, .keyword: bar(m) { barButton("save", ["↩"], m, strong: true) { model.choose() } }
        case .hotkey: EmptyView()
        case .web: bar(m) {
            barButton("open in browser", ["⌘", "↩"], m, strong: true) { MiniWeb.shared.outside(); model.close() }
            barButton("back", ["⌘", "["], m, strong: false) { MiniWeb.shared.back() }
            barButton("reload", ["⌘", "R"], m, strong: false) { MiniWeb.shared.reload() }
        }
        case .terminal: EmptyView()
        case .speed: bar(m) {
            if SpeedTest.shared.running { barButton("stop", ["↩"], m, strong: true) { model.choose() } } else {
                if SpeedTest.shared.stage == .done { barButton("copy", [], m, strong: false) { Clip.copy(SpeedTest.shared.short); HUD.show("copied") } }
                barButton("test again", ["↩"], m, strong: true) { model.choose() }
            }
        }
        default:
            if let item = model.current, let first = item.actions().first {
                bar(m) {
                    if let id = model.confirming, id == first.id, model.sheet == nil {
                        barButton("press again to \(item.title)", ["↩"], m, strong: true, danger: true) { model.choose() }
                    } else {
                        barButton(first.title, first.key?.caps ?? [], m, strong: true) { model.choose() }
                    }
                    barButton("actions", ["⌘", "K"], m, strong: false) { model.toggleActions() }
                }
            }
        }
    }

    private func bar(_ m: Metrics, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: 16 * m.s) { content() }
            .padding(.leading, 13 * m.s).padding(.trailing, 7 * m.s).frame(height: 36 * m.s)
            .glassEffect(.regular, in: .capsule).overlay(Capsule().strokeBorder(Theme.over(0.12)))
    }

    private func barButton(_ title: String, _ keys: [String], _ m: Metrics, strong: Bool, danger: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 8 * m.s) {
                Text(title).lineLimit(1).font(.system(size: 13 * m.s, weight: strong ? .semibold : .medium)).foregroundStyle(danger ? Theme.danger : Theme.text)
                Caps(keys: keys, size: 18 * m.s)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    // MARK: little menus

    private func sheetView(_ sheet: Sheet, _ m: Metrics) -> some View {
        let actions = model.sheetActions
        return VStack(alignment: .leading, spacing: 0) {
            Text(sheet.title).font(.system(size: 12 * m.s, weight: .semibold)).foregroundStyle(Theme.dim).lineLimit(1)
                .padding(.horizontal, 10 * m.s).frame(height: 26 * m.s)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(Array(actions.enumerated()), id: \.element.id) { i, a in
                            SheetRow(action: a, on: i == model.sheetIndex, asking: model.confirming == a.id, m: m)
                                .onTapGesture { model.hoverInSheet(i); model.chooseInSheet() }
                                .onContinuousHover { if case .active = $0, model.mouseMoved() { model.hoverInSheet(i) } }
                                .id(a.id)
                        }
                    }
                }
                .scrollIndicators(.never)
                .frame(height: min(CGFloat(max(actions.count, 1)) * 36 * m.s, 288 * m.s))
                .onChange(of: model.sheetIndex) { _, i in if actions.indices.contains(i) { proxy.scrollTo(actions[i].id) } }
            }
            Rectangle().fill(Theme.over(0.09)).frame(height: 1).padding(.horizontal, -8 * m.s).padding(.top, 6 * m.s)
            Field(text: model.sheetQuery, placeholder: sheet.side == .actions ? "search for actions…" : "search…", size: 13 * m.s, active: true, tick: 0) { model.typeInSheet($0) }
                .padding(.horizontal, 10 * m.s).frame(height: 34 * m.s)
        }
        .padding(.horizontal, 8 * m.s).padding(.top, 6 * m.s)
        .frame(width: (sheet.side == .actions || sheet.side == .top ? 320 : 250) * m.s)
        .background(Color(hex: 0x17171B).opacity(0.72), in: .rect(cornerRadius: 18 * m.s))
        .glassEffect(.regular, in: .rect(cornerRadius: 18 * m.s))
        .overlay(RoundedRectangle(cornerRadius: 18 * m.s).strokeBorder(Theme.over(0.12)))
        .shadow(color: .black.opacity(0.4), radius: 18, y: 8)
        .padding(.horizontal, 8 * m.s)
        .padding(sheet.side == .filter || sheet.side == .top ? .top : .bottom, 52 * m.s)
        .frame(width: m.width, height: m.height, alignment: corner(sheet.side))
        .background(Color.black.opacity(0.001).onTapGesture { model.closeSheet() })
        .transition(.opacity.combined(with: .scale(scale: 0.97, anchor: UnitPoint(x: sheet.side == .menu || sheet.side == .top ? 0 : 1, y: sheet.side == .actions || sheet.side == .menu ? 1 : 0))))
    }

    private func corner(_ s: Sheet.Side) -> Alignment {
        switch s { case .actions: .bottomTrailing; case .menu: .bottomLeading; case .filter: .topTrailing; case .top: .topLeading }
    }
}

private struct SheetRow: View {
    let action: Action, on: Bool, asking: Bool, m: Metrics
    var body: some View {
        HStack(spacing: 12 * m.s) {
            Icon(action.glyph, 14 * m.s)
            Text(asking ? "sure? press again" : action.title).lineLimit(1)
            Spacer(minLength: 4)
            if action.ticked { Icon(.tick, 14 * m.s).foregroundStyle(Theme.dim) }
            if let k = action.id == "look" ? ["space"] : action.key?.caps { Caps(keys: k, size: 20 * m.s) }
        }
        .font(.system(size: 13 * m.s, weight: .medium)).foregroundStyle(action.danger ? Theme.danger : Theme.text)
        .opacity(action.off ? 0.4 : 1)
        .padding(.horizontal, 11 * m.s).frame(height: 36 * m.s)
        .background(on ? Theme.over(0.11) : .clear, in: .rect(cornerRadius: 10 * m.s)).contentShape(.rect)
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

// MARK: lists

private struct ListView: View {
    let model: Launcher, m: Metrics, width: CGFloat

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    let starts = offsets
                    ForEach(Array(model.sections.enumerated()), id: \.element.id) { n, s in
                        if !s.title.isEmpty { SectionLabel(text: s.title, first: n == 0, m: m) }
                        if s.id == "extras" { extras(s, starts[n]) } else { ForEach(Array(s.items.enumerated()), id: \.element.id) { i, item in
                            let at = starts[n] + i
                            Group {
                                if let id = item.load { LoadRow(id: id, on: at == model.selected, m: m).padding(.horizontal, 6 * m.s) }
                                else if let j = item.job { JobRow(job: j, on: at == model.selected, m: m) }
                                else if let c = item.calc { CalcRow(answer: c, on: at == model.selected, m: m) }
                                else { Row(item: item, on: at == model.selected, slim: model.isSplit, m: m) }
                            }
                            .padding(.horizontal, 8 * m.s)
                            .onTapGesture { model.click(at) }
                            .onContinuousHover { if case .active = $0, model.mouseMoved() { model.select(at) } }
                            .id(item.id)
                        } }
                    }
                    if model.sections.isEmpty, model.loading {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach([0.34, 0.5, 0.42, 0.28, 0.46], id: \.self) { w in
                                HStack(spacing: 12 * m.s) { Bone(width: 22 * m.s, height: 22 * m.s, radius: 6 * m.s); Bone(width: width * w, height: 11 * m.s) }.frame(height: 40 * m.s)
                            }
                        }
                        .padding(.horizontal, 18 * m.s).padding(.top, 6 * m.s).accessibilityElement().accessibilityLabel("looking")
                    } else if model.sections.isEmpty, let note { Text(note).font(.system(size: m.font, weight: .medium)).foregroundStyle(Theme.faint).padding(.horizontal, 16 * m.s).padding(.top, 10 * m.s) }
                }
                .padding(.bottom, 54 * m.s)
            }
            .scrollIndicators(.never)
            .onChange(of: model.selected) { _, _ in reveal(proxy) }
        }
        .frame(width: width)
    }

    /// One to a line, or two halves.
    private func extras(_ s: Sect, _ start: Int) -> some View {
        VStack(spacing: 7 * m.s) {
            ForEach(Extra.home.rows, id: \.self) { r in
                HStack(spacing: 7 * m.s) {
                    ForEach(r, id: \.self) { id in
                        if let i = s.items.firstIndex(where: { $0.extra?.rawValue == id }), let e = s.items[i].extra {
                            ExtraCard(extra: e, on: start + i == model.selected, m: m)
                                .onTapGesture { model.click(start + i) }
                                .onContinuousHover { if case .active = $0, model.mouseMoved() { model.select(start + i) } }
                                .id(s.items[i].id)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        // the same gap above as between them, when something comes first
        .padding(.horizontal, 8 * m.s).padding(.top, start > 0 ? 7 * m.s : 0).padding(.bottom, 6 * m.s)
    }

    /// Keeps the selected row clear of the bottom bar.
    private func reveal(_ proxy: ScrollViewProxy) {
        let rows = model.rows
        guard rows.indices.contains(model.selected) else { return }
        let i = model.selected
        if i == 0 { proxy.scrollTo(model.sections.first?.id ?? rows[0].id, anchor: .top); return proxy.scrollTo(rows[0].id, anchor: .bottom) }
        proxy.scrollTo(rows[i].id)
        if i + 1 < rows.count { proxy.scrollTo(rows[i + 1].id) } else { proxy.scrollTo(rows[i].id, anchor: .center) }
        proxy.scrollTo(rows[i].id)
    }

    private var note: String? {
        switch model.mode {
        case .root: return nil
        case .argument, .alias, .hotkey, .keyword: return nil
        default: return model.nothing
        }
    }

    private var offsets: [Int] {
        var out: [Int] = [], n = 0
        for s in model.sections { out.append(n); n += s.items.count }
        return out
    }
}

private struct SectionLabel: View {
    let text: String, first: Bool, m: Metrics
    var body: some View {
        Text(text).font(.system(size: 12 * m.s, weight: .semibold)).foregroundStyle(Theme.dim).lineLimit(1)
            .padding(.horizontal, 16 * m.s).padding(.bottom, 7 * m.s)
            .frame(height: (first ? 24 : 32) * m.s, alignment: .bottomLeading)
            .accessibilityAddTraits(.isHeader)
    }
}

private struct Row: View {
    let item: Item, on: Bool, slim: Bool, m: Metrics

    var body: some View {
        HStack(spacing: 12 * m.s) {
            picture
            Text(item.title).lineLimit(1).truncationMode(.middle).layoutPriority(1)
            if !slim {
                if !item.sub.isEmpty { Text(item.sub).foregroundStyle(Theme.dim).lineLimit(1).truncationMode(.middle) }
                if let a = item.alias {
                    Text(a).font(.system(size: 12 * m.s, weight: .medium)).padding(.horizontal, 7 * m.s).frame(height: 20 * m.s).background(Theme.over(0.09), in: .rect(cornerRadius: 5 * m.s))
                }
                if !item.keys.isEmpty { Caps(keys: item.keys, size: 20 * m.s) }
            }
            Spacer(minLength: 0)
            if !slim, !item.kind.isEmpty { Text(item.kind).foregroundStyle(item.tint ?? Theme.dim).lineLimit(1).fixedSize() }
        }
        .font(.system(size: m.font, weight: .medium))
        .padding(.leading, 8 * m.s).padding(.trailing, 9 * m.s).frame(height: m.row)
        .background(on ? Theme.over(0.11) : .clear, in: .rect(cornerRadius: min(10 * m.s, m.radius)))
        .contentShape(.rect)
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private var picture: some View { RowPicture(item: item, size: 22 * m.s) }
}

private struct RowPicture: View {
    let item: Item, size: CGFloat
    var body: some View {
        switch item.picture {
        case .glyph(let g): Tile(glyph: g, size: size)
        case .file(let p): Image(nsImage: AppIndex.shared.icon(p)).resizable().interpolation(.high).frame(width: size + 2, height: size + 2).padding(-1)
        case .logo(let n): AILogo(name: n, size: size * 0.6).frame(width: size, height: size).background(Theme.tileTop, in: .rect(cornerRadius: size * 0.27))
        case .text(let t): Text(t).font(.system(size: size * 0.77)).frame(width: size, height: size)
        case .image(let i): DrawnTile(image: i, size: size)
        case .photo(let i): Image(nsImage: i).resizable().aspectRatio(contentMode: .fill).frame(width: size, height: size).clipShape(.rect(cornerRadius: size * 0.27)).overlay(RoundedRectangle(cornerRadius: size * 0.27).strokeBorder(Theme.over(0.2)))
        case .colours(let a, let b): Circle().fill(Color(hex: b)).frame(width: size * 0.42).frame(width: size, height: size).background(Color(hex: a), in: .rect(cornerRadius: size * 0.27)).overlay(RoundedRectangle(cornerRadius: size * 0.27).strokeBorder(Theme.over(0.2)))
        }
    }
}

private struct CalcRow: View {
    let answer: CalcAnswer, on: Bool, m: Metrics
    var body: some View {
        HStack(spacing: 0) {
            half(answer.input, answer.inputTag)
            Group {
                if let c = answer.colour { Circle().fill(Color(hex: c)).overlay(Circle().strokeBorder(Theme.over(0.2))).frame(width: 26 * m.s, height: 26 * m.s) }
                else { Icon(.arrow, 18 * m.s).foregroundStyle(Theme.faint) }
            }
            .frame(width: 40 * m.s)
            half(answer.output, answer.outputTag)
        }
        .frame(height: 92 * m.s)
        .background(on ? Theme.over(0.11) : .clear, in: .rect(cornerRadius: min(10 * m.s, m.radius))).contentShape(.rect)
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton)
    }

    private func half(_ text: String, _ tag: String) -> some View {
        VStack(spacing: 10 * m.s) {
            Text(text).font(.system(size: 24 * m.s, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.45)
            Text(tag).font(.system(size: 11.5 * m.s, weight: .medium)).foregroundStyle(Theme.dim).padding(.horizontal, 8 * m.s).frame(height: 20 * m.s).background(Theme.over(0.08), in: .rect(cornerRadius: 6 * m.s))
        }
        .padding(.horizontal, 12).frame(maxWidth: .infinity)
    }
}

// MARK: files

private struct SplitView: View {
    let model: Launcher, m: Metrics
    var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ListView(model: model, m: m, width: 284 * m.s)
            Rectangle().fill(Theme.over(0.09)).frame(width: 1).padding(.top, 4 * m.s)
            if let f = model.current?.file { Preview(file: f, m: m).id(f.path) } else { Color.clear }
        }
    }
}

private struct Preview: View {
    let file: FileHit, m: Metrics
    @State private var picture: NSImage?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Group {
                if let picture { Image(nsImage: picture).resizable().aspectRatio(contentMode: .fit).clipShape(.rect(cornerRadius: 8 * m.s)) } else { Color.clear }
            }
            .frame(width: 330 * m.s, height: 182 * m.s).frame(maxWidth: .infinity).padding(.top, 16 * m.s).padding(.bottom, 16 * m.s)
            Text("information").font(.system(size: 12 * m.s, weight: .semibold)).foregroundStyle(Theme.dim).padding(.horizontal, 24 * m.s).padding(.top, 8 * m.s).padding(.bottom, 6 * m.s)
            ForEach(Array(facts.enumerated()), id: \.offset) { i, f in
                HStack {
                    Text(f.0).foregroundStyle(Theme.dim)
                    Spacer(minLength: 16)
                    Text(f.1).lineLimit(1).truncationMode(.middle)
                }
                .font(.system(size: 13 * m.s, weight: .medium)).padding(.horizontal, 8 * m.s).frame(height: 28 * m.s)
                .background(i % 2 == 0 ? Theme.over(0.04) : .clear, in: .rect(cornerRadius: 6 * m.s)).padding(.horizontal, 16 * m.s)
            }
        }
        .task(id: file.path) {
            let r = QLThumbnailGenerator.Request(fileAt: URL(filePath: file.path), size: .init(width: 330 * m.s, height: 182 * m.s), scale: 2, representationTypes: [.icon, .lowQualityThumbnail, .thumbnail])
            // wait a beat, so holding the arrow key doesn't start hundreds of these
            try? await Task.sleep(for: .milliseconds(40))
            if Task.isCancelled { return }
            picture = (try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: r))?.nsImage ?? NSWorkspace.shared.icon(forFile: file.path)
        }
    }

    private var facts: [(String, String)] {
        var out = [("where", FileRules.short((file.path as NSString).deletingLastPathComponent)), ("type", file.kind)]
        if let s = file.size, !file.isFolder { out.append(("size", s.formatted(.byteCount(style: .file)))) }
        if let d = file.modified { out.append(("changed", d.formatted(.relative(presentation: .named)))) }
        return Array(out.prefix(4))
    }
}

// MARK: emoji

private struct EmojiRow: Identifiable { let from: Int, key: String; var id: String { key } }

private struct EmojiGrid: View {
    let model: Launcher, m: Metrics
    var body: some View {
        let cell = 61 * m.s, tone = Store.shared.prefs.skinTone
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    let starts = offsets
                    ForEach(Array(model.emoji.enumerated()), id: \.element.title) { n, s in
                        SectionLabel(text: s.title, first: n == 0, m: m)
                        // rows are known by what's in them, or a new search would keep the old faces
                        ForEach(stride(from: 0, to: s.items.count, by: Launcher.columns).map { EmojiRow(from: $0, key: key(n, $0)) }) { row in
                            let from = row.from
                            HStack(spacing: 0) {
                                ForEach(from..<min(from + Launcher.columns, s.items.count), id: \.self) { i in
                                    let at = starts[n] + i, on = at == model.selected
                                    Text(s.items[i].with(tone: tone)).font(.system(size: 27 * m.s)).lineLimit(1).minimumScaleFactor(0.4)
                                        .frame(width: cell, height: 50 * m.s)
                                        .background(on ? Theme.over(0.13) : .clear, in: .rect(cornerRadius: 10 * m.s)).contentShape(.rect)
                                        .onTapGesture { model.click(at) }
                                        .onContinuousHover { if case .active = $0, model.mouseMoved() { model.select(at) } }
                                        .accessibilityLabel(s.items[i].name).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                                }
                            }
                            .id(row.key)
                        }
                    }
                    if model.emoji.isEmpty { Text("nothing found").font(.system(size: m.font, weight: .medium)).foregroundStyle(Theme.faint).padding(16) }
                }
                .padding(.horizontal, 9 * m.s).padding(.bottom, 54 * m.s)
            }
            .scrollIndicators(.never)
            .onChange(of: model.query) { if !model.emoji.isEmpty { proxy.scrollTo(key(0, 0), anchor: .bottom) } }
            .onChange(of: model.selected) { _, i in
                var n = 0, left = i
                while n < model.emoji.count, left >= model.emoji[n].items.count { left -= model.emoji[n].items.count; n += 1 }
                guard n < model.emoji.count else { return }
                proxy.scrollTo(key(n, left / Launcher.columns * Launcher.columns), anchor: i < Launcher.columns ? .bottom : nil)
            }
        }
    }

    private func key(_ section: Int, _ from: Int) -> String {
        let s = model.emoji[section]
        return "\(section)-\(from)-\(Store.shared.prefs.skinTone)-" + s.items[from..<min(from + Launcher.columns, s.items.count)].map(\.text).joined()
    }

    private var offsets: [Int] {
        var out: [Int] = [], n = 0
        for s in model.emoji { out.append(n); n += s.items.count }
        return out
    }
}

private struct RecordView: View {
    let title: String, clash: String?, m: Metrics
    var body: some View {
        VStack(spacing: 14 * m.s) {
            Text("press the keys you want").font(.system(size: 20 * m.s, weight: .semibold))
            Text(clash ?? "esc to cancel, ⌫ to remove").font(.system(size: 13 * m.s, weight: .medium)).foregroundStyle(clash == nil ? Theme.dim : Theme.danger)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 64 * m.s)
    }
}

// MARK: parts

/// What the launcher sits on: a blur of what's behind it, tinted dark, with grain on top.
struct Backdrop: View {
    let clear: Double, grain: Double
    var body: some View {
        ZStack {
            if clear < 0.01 || NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency { Theme.window }
            else { Blur().overlay(Theme.window.opacity(Backdrop.tint(clear))) }
            Grain(amount: grain)
        }
        .allowsHitTesting(false).accessibilityHidden(true)
    }

    /// Never all the way to nothing, so text stays readable over a white window.
    static func tint(_ clear: Double) -> Double { 1 - 0.65 * min(max(clear, 0), 1) }
}

struct Grain: View {
    let amount: Double
    var body: some View {
        if amount >= 0.01 { Image(nsImage: Self.tile).resizable(resizingMode: .tile).opacity(min(amount, 1)).allowsHitTesting(false) }
    }

    /// Drawn once: light and dark specks, one per pixel on a retina screen.
    private static let tile: NSImage = {
        let side = 512
        var px = [UInt8](repeating: 0, count: side * side * 4)
        for i in 0..<side * side {
            let r = Double.random(in: -1...1), a = UInt8(abs(r * r * r) * 90), v = r > 0 ? a : 0
            px[i * 4] = v; px[i * 4 + 1] = v; px[i * 4 + 2] = v; px[i * 4 + 3] = a
        }
        let image = CGDataProvider(data: Data(px) as CFData).flatMap {
            CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4, space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue), provider: $0, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        }
        return image.map { NSImage(cgImage: $0, size: .init(width: side / 2, height: side / 2)) } ?? NSImage()
    }()
}

struct Blur: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .fullScreenUI
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

struct Hover: ButtonStyle {
    var radius: CGFloat = 9
    @State private var over = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(Theme.over(configuration.isPressed ? 0.1 : over ? 0.06 : 0), in: .rect(cornerRadius: radius))
            .onHover { over = $0; if $0 { Feedback.tick() } }
    }
}

/// The plain AppKit text field, for exact control of focus and the cursor colour.
struct Field: NSViewRepresentable {
    let text: String, placeholder: String, size: CGFloat, active: Bool, tick: Int
    let typed: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> Input {
        let f = Input()
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.cell?.usesSingleLineMode = true
        f.cell?.isScrollable = true
        f.cell?.wraps = false
        f.isAutomaticTextCompletionEnabled = false
        f.delegate = context.coordinator
        f.textColor = NSColor(Theme.text)
        return f
    }

    func updateNSView(_ f: Input, context: Context) {
        let c = context.coordinator
        c.typed = typed
        if f.font?.pointSize != size { f.font = .systemFont(ofSize: size) }
        if c.placeholder != placeholder || c.size != size {
            c.placeholder = placeholder
            c.size = size
            f.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [.foregroundColor: NSColor(Theme.faint), .font: NSFont.systemFont(ofSize: size)])
            f.setAccessibilityLabel(placeholder)
            // while the cursor is in the field, the old hint stays drawn until editing starts over
            if text.isEmpty, f.currentEditor() != nil {
                f.abortEditing()
                f.stringValue = ""
                f.take()
            }
        }
        if f.stringValue != text { f.stringValue = text; f.ink?.reset() }
        let wasActive = c.active, moved = c.tick != tick
        c.active = active
        c.tick = tick
        f.eager = active
        if active, !wasActive || moved { f.take() }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var typed: (String) -> Void = { _ in }
        var placeholder = "", size: CGFloat = 0, active = false, tick = -1
        func controlTextDidChange(_ n: Notification) { if let f = n.object as? Input { f.ink?.changed(); typed(f.stringValue) } }
        func controlTextDidEndEditing(_ n: Notification) { DispatchQueue.main.async { (n.object as? Input)?.ink?.reset() } }
    }

    final class Input: NSTextField {
        var eager = false
        private(set) var ink: Ink?

        /// Our own cursor over the field, unless things are meant to keep still.
        private func dip(_ e: NSTextView) {
            if Motion.off { ink?.removeFromSuperview(); ink = nil } else if ink == nil { let i = Ink(over: self); addSubview(i); ink = i }
            e.insertionPointColor = ink == nil ? NSColor(Theme.accent) : .clear
            ink?.follow()
        }

        override func becomeFirstResponder() -> Bool {
            let ok = super.becomeFirstResponder()
            if ok { DispatchQueue.main.async { [weak self] in if let self, let e = self.currentEditor() as? NSTextView { self.dip(e) } } }
            return ok
        }

        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if eager { take() } }

        func take() {
            guard let window else { return }
            if currentEditor() == nil { window.makeFirstResponder(self) }
            if let e = currentEditor() as? NSTextView {
                dip(e)
                e.setSelectedRange(NSRange(location: (stringValue as NSString).length, length: 0))
            }
        }
    }
}
