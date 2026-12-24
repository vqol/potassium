import Observation
import SwiftUI

/// Something Claude Code or Codex wants a yes or no to before it does it.
struct Ask: Identifiable, Sendable {
    let id: String, provider: AIProvider
    /// "run a command", and then exactly what.
    let title: String, detail: String
    /// Its own words for why. Not to be taken as fact.
    var why = ""
    /// The lines it already has in the chat for this.
    var steps: [String] = []
    let reply: @Sendable (Bool) -> Void

    init(id: String, provider: AIProvider, title: String, detail: String, why: String = "", steps: [String] = [], reply: @escaping @Sendable (Bool) -> Void) {
        self.id = id; self.provider = provider; self.reply = reply; self.steps = steps
        self.title = Self.plain(title); self.detail = Self.plain(detail); self.why = Self.plain(why)
    }

    /// Letters that hide, or flip the ones around them, could make a command look like another one.
    private static func plain(_ s: String) -> String {
        String(String.UnicodeScalarView(s.unicodeScalars.map { u in
            u == "\n" || u == "\t" ? u : [.control, .format, .privateUse, .surrogate, .lineSeparator, .paragraphSeparator].contains(u.properties.generalCategory) ? "\u{FFFD}" : u
        }))
    }
    /// Whether all of it can be read in the notch.
    var fits: Bool { detail.components(separatedBy: "\n").reduce(0) { $0 + max(1, ($1.count + 53) / 54) } <= 3 }
}

@MainActor @Observable final class Asks {
    static let shared = Asks()
    struct Entry: Identifiable { let ask: Ask, chat: Asker; var id: String { ask.id } }
    private(set) var all: [Entry] = []
    /// The one the notch is showing.
    private(set) var up: Entry?
    /// When what's on screen last changed, so a click meant for something else can't count.
    @ObservationIgnored private var seen: [String: Date] = [:]

    func of(_ a: Asker) -> Ask? { all.first { $0.chat === a }?.ask }

    func add(_ a: Ask, _ chat: Asker) {
        all.append(.init(ask: a, chat: chat))
        place()
        Feedback.tap()
        NSAccessibility.post(element: NSApp as Any, notification: .announcementRequested, userInfo: [.announcement: "\(a.provider.name) wants to \(a.title)", .priority: NSAccessibilityPriorityLevel.high.rawValue])
        if !Notch.shared.isUp, !showing(chat) { HUD.show("\(a.provider.name) needs a yes or no. open potassium") }
        Launcher.shared.chatsChanged()
    }

    func answer(_ a: Ask, _ yes: Bool) {
        guard let e = all.first(where: { $0.id == a.id }) else { return }
        if yes, Date().timeIntervalSince(seen[a.id] ?? Date()) < 0.6 { return Feedback.no() }
        all.removeAll { $0.id == a.id }
        seen[a.id] = nil
        a.reply(yes)
        if !yes { e.chat.refused(a) }
        yes ? Feedback.done() : Feedback.tap()
        place()
        Launcher.shared.chatsChanged()
    }

    /// It stopped, or no longer needs to know.
    func drop(_ id: String) { all.removeAll { $0.id == id }; seen[id] = nil; place() }
    func drop(_ chat: Asker) { let mine = all.filter { $0.chat === chat }; if !mine.isEmpty { mine.forEach { chat.refused($0.ask) }; all.removeAll { $0.chat === chat }; place() } }

    func open(_ e: Entry) { e.chat.bring(); LauncherWindow.shared.show(.ai("")) }

    private func showing(_ chat: Asker) -> Bool { LauncherWindow.shared.isOpen && Launcher.shared.isChat && Asker.shared === chat }

    /// In the chat if you're looking at it, in the notch if you're not.
    func place() {
        let next = all.first { !showing($0.chat) }
        if next?.id != up?.id { withAnimation(Motion.wing) { up = next }; if let next { seen[next.id] = Date() }; Notch.shared.settle() }
        for e in all where showing(e.chat) && of(e.chat)?.id == e.id && seen[e.id] == nil { seen[e.id] = Date() }
    }
}

/// Exactly what it wants to do, word for word.
private struct Exactly: View {
    let text: String, size: CGFloat
    var body: some View {
        Text(text).font(.system(size: size, design: .monospaced)).lineSpacing(2).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Above where you type.
struct AskCard: View {
    let ask: Ask, m: Metrics
    var body: some View {
        VStack(alignment: .leading, spacing: 10 * m.s) {
            HStack(spacing: 8 * m.s) {
                AILogo(name: ask.provider.logo, size: 14 * m.s)
                Text("\(ask.provider.name) wants to \(ask.title)").font(.system(size: 13 * m.s, weight: .semibold)).lineLimit(1).truncationMode(.middle)
            }
            ScrollView { Exactly(text: ask.detail, size: 12 * m.s).textSelection(.enabled).padding(10 * m.s) }
                .frame(maxHeight: 130 * m.s).fixedSize(horizontal: false, vertical: true)
                .background(.black.opacity(0.35), in: .rect(cornerRadius: 10 * m.s, style: .continuous))
            HStack(spacing: 8 * m.s) {
                if !ask.why.isEmpty { Text("it says: \(ask.why)").font(.system(size: 11.5 * m.s)).foregroundStyle(Theme.dim).lineLimit(2) }
                Spacer(minLength: 8)
                choice("deny", ["⌘", "D"], false)
                choice("allow", ["⌘", "↩"], true)
            }
        }
        .padding(13 * m.s)
        .background(Color(hex: 0x17181C), in: .rect(cornerRadius: 18 * m.s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18 * m.s, style: .continuous).strokeBorder(Theme.over(0.16)))
        .shadow(color: .black.opacity(0.4), radius: 16, y: 6)
        .id(ask.id)
    }

    private func choice(_ name: String, _ keys: [String], _ yes: Bool) -> some View {
        Button { Asks.shared.answer(ask, yes) } label: {
            HStack(spacing: 8 * m.s) { Text(name).font(.system(size: 12.5 * m.s, weight: .semibold)); Text(keys.joined()).font(.system(size: 11 * m.s, weight: .medium)).opacity(0.5) }
                .foregroundStyle(yes ? Theme.onAccent : Theme.text).padding(.horizontal, 14 * m.s).frame(height: 30 * m.s)
                .background(yes ? AnyShapeStyle(Theme.accent) : AnyShapeStyle(Theme.over(0.12)), in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(Press()).fixedSize()
    }
}

/// Under the notch, while the chat is out of sight.
struct NotchAsk: View {
    let entry: Asks.Entry
    private var ask: Ask { entry.ask }
    static let height = 132.0

    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(spacing: 8) {
                AILogo(name: ask.provider.logo, size: 14)
                Text("\(ask.provider.name) wants to \(ask.title)").font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 6)
                if Asks.shared.all.count > 1 { Text("1 of \(Asks.shared.all.count)").font(.system(size: 11, weight: .medium)).foregroundStyle(Theme.faint) }
            }
            Exactly(text: ask.detail, size: 11.5).lineLimit(3).frame(maxHeight: .infinity, alignment: .topLeading)
            HStack(spacing: 8) {
                button("open chat", plain: true) { Asks.shared.open(entry) }
                Spacer(minLength: 0)
                button("deny") { Asks.shared.answer(ask, false) }
                // never a yes to something you can't see all of
                if ask.fits { button("allow", strong: true) { Asks.shared.answer(ask, true) } } else { button("read it all", strong: true) { Asks.shared.open(entry) } }
            }
        }
        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 14)
        .frame(height: Self.height)
        .id(ask.id)
    }

    private func button(_ name: String, strong: Bool = false, plain: Bool = false, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            Text(name).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(strong ? Theme.onAccent : plain ? Theme.dim : Theme.text)
                .padding(.horizontal, plain ? 0 : 18).frame(height: 28)
                .background(strong ? AnyShapeStyle(Theme.accent) : plain ? AnyShapeStyle(.clear) : AnyShapeStyle(Theme.over(0.16)), in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(Press()).fixedSize()
    }
}
