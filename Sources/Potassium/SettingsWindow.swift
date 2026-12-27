import AppKit
import PotassiumCore
import SwiftUI

enum SettingsPage: String, CaseIterable {
    case features, customise, everyday, library, music, extensions, themes, ai, shortcuts, permissions, privacy, about
    var glyph: Glyph {
        switch self {
        case .features: .grid
        case .customise: .gear
        case .everyday: .coffee
        case .library: .link
        case .music: .music
        case .extensions: .cloud
        case .themes: .drop
        case .ai: .spark
        case .shortcuts: .keyboard
        case .permissions: .lock
        case .privacy: .shield
        case .about: .info
        }
    }
}

@MainActor @Observable final class SettingsModel {
    static let shared = SettingsModel()
    var page = SettingsPage.features
    var tab = 0
    var search = ""

    struct Entry: Identifiable { let title: String, words: String, page: SettingsPage, tab: Int; var id: String { "\(page)-\(tab)-\(title)" } }
    static let index: [Entry] = {
        func e(_ p: SettingsPage, _ tab: Int, _ list: [(String, String)]) -> [Entry] { list.map { Entry(title: $0.0, words: $0.1, page: p, tab: tab) } }
        return e(.features, 0, [("launcher", "turn off on"), ("search files", "folders finder"), ("windows and menus", "switch window menu commands snap tile half maximise"), ("calculator", "sums units dates colours hex rgb hsl"), ("currency rates", "money exchange network"), ("emoji and symbols", "picker"), ("emoji as you type", "inline autocomplete"), ("snippets as you type", "text expand expansion keyword"), ("clipboard history", "copy paste"), ("notch", "music"), ("keep awake", "caffeine sleep"), ("mouse fixes", "scroll"), ("menu bar tidy", "hide icons"), ("lyrics", "music")])
            + e(.customise, 0, [("accent", "colour color"), ("menu bar icon", "potasa her dot hidden"), ("app icon", "dark light dock"), ("animations", "motion springy"), ("open at login", "startup start launch"), ("sounds", "audio"), ("haptics", "trackpad vibration"), ("check for updates", "version")])
            + e(.customise, 1, [("size", "small large launcher"), ("position", "high centre low"), ("rows", "compact roomy"), ("corners", "round sharp"), ("transparency", "background see-through frosted clear glass blur solid"), ("grain", "background noise texture"), ("moving effect", "shader waves ascii dots glow cursor animation"), ("text size", "font bigger"), ("home page apps and commands", "home empty clean lively"), ("every app and command", "home show all"), ("favourites", "home pinned"), ("suggestions", "home recent"), ("bottom bar", "actions"), ("potasa in the search bar", "her logo eyes")])
            + e(.everyday, 0, [("notes", "write autosave window")]) + e(.everyday, 1, [("download manager", "files copied link folder")]) + e(.everyday, 2, [("mirror", "camera photo video webcam menu bar")]) + e(.everyday, 3, [("screen time", "break limit reminder apple usage")])
            + e(.library, 0, [("quicklinks", "bookmarks links url"), ("snippets", "text expand template"), ("import from raycast", "move switch rayconfig")])
            + e(.extensions, 0, [("extensions", "calendar weather claude usage batteries"), ("widgets", "lock screen notch launcher")])
            + e(.themes, 0, [("themes", "colours paper mono midnight")]) + e(.music, 0, [("music players", "spotify apple tidal")]) + e(.ai, 0, [("ai accounts", "claude chatgpt key")])
            + e(.shortcuts, 0, [("launcher shortcut", "hotkey spotlight space command"), ("aliases", "short name"), ("command shortcuts", "hotkeys keys"), ("hidden commands", "show hide"), ("fallback searches", "web youtube search engine google duckduckgo")])
            + e(.permissions, 0, [("accessibility", "allow windows"), ("automation", "finder music"), ("files and folders", "desktop documents downloads")])
            + e(.privacy, 0, [("usage history", "clear learn forget"), ("what uses the network", "internet online"), ("ignored folders", "exclude hide files")])
            + e(.about, 0, [("version and updates", "new release"), ("run setup again", "welcome tour")])
    }()

    var hits: [Entry] {
        let q = Fuzzy.fold(search).trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return [] }
        return Self.index.compactMap { e -> (Double, Entry)? in
            let s = [Fuzzy.score(folded: q, in: e.title), Fuzzy.score(folded: q, in: e.words).map { $0 * 0.8 }].compactMap { $0 }.max()
            return s.map { ($0, e) }
        }.sorted { $0.0 > $1.0 }.prefix(10).map(\.1)
    }

    func go(_ p: SettingsPage, _ t: Int = 0) { page = p; tab = t }
}

@MainActor final class SettingsWindow: NSObject, NSWindowDelegate {
    private static let shared = SettingsWindow()
    private var window: NSWindow?

    static func open(_ page: SettingsPage? = nil) {
        if let page { SettingsModel.shared.go(page) }
        Permissions.shared.refresh()
        let w = shared.window ?? shared.make()
        AppDelegate.shared.showsWindow(true)
        let fresh = !w.isVisible
        AppWindow.front(w)
        // nothing focused until you click or tab into it
        if fresh { w.makeFirstResponder(nil) }
    }

    private func make() -> NSWindow {
        let w = AppWindow.make(size: .init(width: 1040, height: 640), title: "potassium settings", color: Theme.window, SettingsView())
        // stays where it is, wherever you drag
        w.isMovable = false
        w.delegate = self
        w.center()
        window = w
        return w
    }

    /// Thrown away when it closes, so it costs nothing while it's shut.
    func windowWillClose(_ notification: Notification) {
        window?.contentView = nil
        window = nil
        SettingsModel.shared.search = ""
        DispatchQueue.main.async { AppDelegate.shared.showsWindow(false) }
    }

    func windowDidBecomeKey(_ notification: Notification) { Permissions.shared.refresh() }
}

private final class Plain: NSWindow {
    override func constrainFrameRect(_ r: NSRect, to s: NSScreen?) -> NSRect { Home.offScreen > 0 ? r : super.constrainFrameRect(r, to: s) }
}

@MainActor enum AppWindow {
    /// In front of whatever you're using. Asking politely isn't enough for a menu bar app.
    static func front(_ w: NSWindow) {
        // a hidden test copy draws below the screen and never comes forward
        if Home.offScreen > 0 { w.setFrameOrigin(.init(x: 200, y: -Home.offScreen)); return w.orderFrontRegardless() }
        w.collectionBehavior.insert(.moveToActiveSpace)
        w.orderFrontRegardless()
        w.makeKey()
        NSApp.activate(ignoringOtherApps: true)
        // becoming a dock app takes a moment, so ask again once it has
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) {
            guard w.isVisible else { return }
            NSApp.activate(ignoringOtherApps: true)
            w.makeKeyAndOrderFront(nil)
        }
    }

    static func make(size: NSSize, title: String, color: Color, _ view: some View) -> NSWindow {
        let w = Plain(contentRect: .init(origin: .zero, size: size), styleMask: [.titled, .closable, .miniaturizable, .fullSizeContentView], backing: .buffered, defer: false)
        w.title = title
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.titlebarSeparatorStyle = .none
        // an empty toolbar gives the window macos's larger corners
        w.toolbar = NSToolbar()
        w.toolbarStyle = .unified
        w.isReleasedWhenClosed = false
        w.appearance = NSAppearance(named: .darkAqua)
        w.backgroundColor = NSColor(color)
        w.animationBehavior = .documentWindow
        let host = NSHostingView(rootView: view.environment(\.colorScheme, .dark).foregroundStyle(Theme.text).ignoresSafeArea())
        host.sizingOptions = []
        w.contentView = host
        w.setContentSize(size)
        return w
    }
}

struct SettingsView: View {
    @Bindable private var model = SettingsModel.shared

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 215)
            Rectangle().fill(Theme.over(0.07)).frame(width: 1)
            Group {
                switch model.page {
                case .features: FeaturesPage()
                case .customise: CustomisePage(tab: $model.tab)
                case .everyday: EverydayPage(tab: Binding(get: { SettingsModel.shared.tab }, set: { SettingsModel.shared.tab = $0 }))
                case .library: LibraryPage()
                case .music: MusicPage()
                case .extensions: ExtensionsPage()
                case .themes: ThemesPage()
                case .ai: AIPage()
                case .shortcuts: ShortcutsPage()
                case .permissions: PermissionsPage()
                case .privacy: PrivacyPage()
                case .about: AboutPage()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .id(model.page).transition(.opacity)
        }
        .frame(width: 1040, height: 640).background(Theme.window)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Icon(.search, 13).foregroundStyle(Theme.faint)
                Field(text: model.search, placeholder: "search settings", size: 13, active: false, tick: 0) { model.search = $0 }
            }
            .padding(.horizontal, 10).frame(height: 30).background(Theme.over(0.05), in: .rect(cornerRadius: 8)).padding(.bottom, 8)

            if model.search.trimmingCharacters(in: .whitespaces).isEmpty {
                ForEach(SettingsPage.allCases, id: \.self) { p in
                    row(p.glyph, p.rawValue, on: model.page == p) { model.go(p) }
                }
            } else {
                ForEach(model.hits) { e in row(e.page.glyph, e.title, on: false) { model.go(e.page, e.tab) } }
                if model.hits.isEmpty { Text("nothing found").font(.system(size: 13)).foregroundStyle(Theme.faint).padding(10) }
            }
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                Face(size: 36)
                VStack(alignment: .leading, spacing: 1) {
                    Text("potassium").font(.system(size: 13, weight: .semibold))
                    Text("version \(Updates.version)").font(.system(size: 11)).foregroundStyle(Theme.faint)
                    Credit(size: 11)
                }
            }
            .padding(.leading, 8)
        }
        .padding(.top, 56).padding(.horizontal, 12).padding(.bottom, 18)
    }

    private func row(_ g: Glyph, _ title: String, on: Bool, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.snap) { act() }; Feedback.tap() } label: {
            HStack(spacing: 11) {
                Icon(g, 15, line: 1.7)
                Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .foregroundStyle(on ? Theme.text : Theme.dim).padding(.horizontal, 10).frame(height: 32)
            .background(on ? Theme.over(0.09) : .clear, in: .rect(cornerRadius: 8)).contentShape(.rect)
        }
        .buttonStyle(Hover(radius: 8)).accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Title, a line about it, and something on the right.
struct Page<C: View, R: View>: View {
    let title: String, sub: String
    var scrolls = true
    @ViewBuilder let content: C
    @ViewBuilder let right: R

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.system(size: 22, weight: .semibold)).accessibilityAddTraits(.isHeader)
                    Text(sub).font(.system(size: 13)).foregroundStyle(Theme.dim)
                }
                Spacer()
                right.font(.system(size: 13)).foregroundStyle(Theme.dim)
            }
            .padding(.bottom, 18)
            if scrolls { ScrollView { content.frame(maxWidth: .infinity, alignment: .topLeading).padding(.bottom, 24) }.scrollIndicators(.automatic) } else { content; Spacer(minLength: 0) }
        }
        .padding(.top, 26).padding(.horizontal, 24).padding(.leading, 6)
    }
}
extension Page where R == EmptyView {
    init(title: String, sub: String, scrolls: Bool = true, @ViewBuilder content: () -> C) { self.init(title: title, sub: sub, scrolls: scrolls, content: content, right: { EmptyView() }) }
}
