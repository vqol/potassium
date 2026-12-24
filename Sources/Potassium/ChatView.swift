import PotassiumCore
import SwiftUI

/// A conversation: you on the right, whoever answers on the left, for as long as you like.
struct ChatView: View {
    let m: Metrics
    private var ai: Asker { .shared }

    var body: some View {
        if ai.loading { BoneLines(widths: [0.5, 0.86, 0.94, 0.6, 0.9, 0.4], height: 11 * m.s, gap: 13 * m.s).padding(.horizontal, 20 * m.s).padding(.top, 20 * m.s).frame(maxHeight: .infinity, alignment: .top) } else if ai.turns.isEmpty { empty } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 22 * m.s) {
                    if ai.more { note("the latest part of a longer session") }
                    ForEach(ai.turns) { TurnView(turn: $0, last: $0.id == ai.turns.last?.id, m: m) }
                    if let s = ai.source { note("from \(s.from)\(s.place.isEmpty ? "" : ", in \(s.place)"). reply and it carries on here, and the original stays as it was") }
                    ForEach(ai.next) { n in
                        HStack(spacing: 8 * m.s) {
                            Text("next").font(.system(size: 11 * m.s, weight: .medium)).foregroundStyle(Theme.faint)
                            Button { ai.unqueue(n.id); Feedback.tap() } label: { Icon(.close, 9 * m.s).foregroundStyle(Theme.dim).frame(width: 20 * m.s, height: 20 * m.s).contentShape(.circle) }.buttonStyle(.plain).accessibilityLabel("don’t send")
                            Text(n.question).font(.system(size: 13.5 * m.s)).foregroundStyle(Theme.dim).padding(.horizontal, 14 * m.s).padding(.vertical, 9 * m.s)
                                .overlay(RoundedRectangle(cornerRadius: 17 * m.s, style: .continuous).strokeBorder(Theme.over(0.14), style: .init(lineWidth: 1, dash: [4, 3])))
                        }
                        .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                }
                    .padding(.horizontal, 20 * m.s).padding(.top, 12 * m.s).padding(.bottom, 66 * m.s)
            }
            .scrollIndicators(.never)
            // follows the answer down as it's written, unless you've scrolled away
            .defaultScrollAnchor(.bottom, for: .initialOffset).defaultScrollAnchor(.bottom, for: .sizeChanges).defaultScrollAnchor(.top, for: .alignment)
            .mask { VStack(spacing: 0) { LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 14 * m.s); Color.black } }
        }
    }

    private func note(_ s: String) -> some View { Text(s).font(.system(size: 11.5 * m.s)).foregroundStyle(Theme.faint).multilineTextAlignment(.center).frame(maxWidth: .infinity) }

    private var empty: some View {
        VStack(spacing: 14 * m.s) {
            AILogo(name: ai.provider.logo, size: 34 * m.s).opacity(0.9)
            Text("what are we working on?").font(.system(size: 16 * m.s, weight: .semibold))
            Text("keep talking as long as you like. every chat is saved, so you can come back to it.").font(.system(size: 12.5 * m.s)).foregroundStyle(Theme.faint)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 60 * m.s)
    }
}

private struct TurnView: View {
    let turn: Asker.Turn, last: Bool, m: Metrics
    @State private var over = false
    @State private var all = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16 * m.s) {
            if !turn.pictures.isEmpty { HStack(spacing: 8 * m.s) { ForEach(turn.pictures, id: \.self) { Snapped(name: $0, height: 120 * m.s) } }.frame(maxWidth: .infinity, alignment: .trailing).padding(.bottom, -8 * m.s) }
            Text(turn.question).font(.system(size: 13.5 * m.s)).lineSpacing(2).textSelection(.enabled)
                .padding(.horizontal, 14 * m.s).padding(.vertical, 9 * m.s)
                .background(Theme.over(0.1), in: .rect(cornerRadius: 17 * m.s, style: .continuous))
                .frame(maxWidth: 520 * m.s, alignment: .trailing).frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel("you asked: \(turn.question)")
            VStack(alignment: .leading, spacing: 10 * m.s) {
                HStack(spacing: 7 * m.s) {
                    AILogo(name: turn.provider.logo, size: 13 * m.s)
                    Text(turn.provider.name).font(.system(size: 12 * m.s, weight: .semibold))
                    if let at = turn.at, over || last { Text(at.formatted(date: Calendar.current.isDateInToday(at) ? .omitted : .abbreviated, time: .shortened).lowercased()).font(.system(size: 11 * m.s)).foregroundStyle(Theme.faint) }
                }
                if !turn.steps.isEmpty { steps }
                switch turn.state {
                case .waiting: if turn.steps.isEmpty { BoneLines(widths: [0.86, 0.94, 0.52], height: 11 * m.s, gap: 11 * m.s).padding(.top, 4 * m.s) }
                case .failed: problem
                default: Answer(text: turn.answer, m: m, wet: turn.state == .writing && !Motion.off); if turn.state != .writing { extras }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .onHover { over = $0 }
    }

    /// The latest thing it's doing, and all of them once you click.
    private var steps: some View {
        let going = turn.state == .waiting || turn.state == .writing
        return VStack(alignment: .leading, spacing: 5 * m.s) {
            Button { Feedback.tap(); all.toggle() } label: {
                HStack(spacing: 7 * m.s) {
                    if going { ProgressView().controlSize(.mini) } else { Icon(.term, 12 * m.s) }
                    Text(going ? turn.steps.last ?? "" : turn.steps.count == 1 ? turn.steps[0] : "\(turn.steps.count) steps").lineLimit(1).truncationMode(.middle)
                    if turn.steps.count > 1 { Icon(.chevron, 10 * m.s).rotationEffect(.degrees(all ? 180 : 0)) }
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            if all { ForEach(Array(turn.steps.enumerated()), id: \.offset) { Text($0.element).lineLimit(2).textSelection(.enabled).padding(.leading, 19 * m.s) } }
        }
        .font(.system(size: 12 * m.s)).foregroundStyle(Theme.dim)
    }

    private var extras: some View {
        HStack(spacing: 2) {
            small(.copy, "copy") { Clip.copy(turn.answer); HUD.show("copied") }
            if last { small(.restart, "try again") { Asker.shared.again() } }
            Text(turn.state == .stopped ? "stopped" : turn.model).font(.system(size: 11 * m.s, weight: .medium)).foregroundStyle(Theme.faint).padding(.leading, 6)
        }
        .padding(.leading, -7 * m.s).opacity(last || over ? 1 : 0)
    }

    private func small(_ g: Glyph, _ name: String, _ act: @escaping () -> Void) -> some View {
        Button { Feedback.tap(); act() } label: { Icon(g, 13 * m.s).foregroundStyle(Theme.dim).frame(width: 27 * m.s, height: 25 * m.s).contentShape(.rect) }
            .buttonStyle(Hover(radius: 7 * m.s)).help(name).accessibilityLabel(name)
    }

    private var problem: some View {
        VStack(alignment: .leading, spacing: 11 * m.s) {
            Text(turn.answer).font(.system(size: 13.5 * m.s)).foregroundStyle(Theme.danger).textSelection(.enabled)
            if last {
                HStack(spacing: 8) {
                    if turn.fix == .signIn { Pill("sign in", height: 28) { Launcher.shared.terminal(running: turn.provider == .codex ? "'\(Asker.codex ?? "codex")' login" : "claude auth login") } }
                    if turn.fix == .settings { Pill("open settings", height: 28) { Launcher.shared.close(); SettingsWindow.open(.ai) } }
                    Pill("try again", height: 28) { Asker.shared.again() }
                }
            }
        }
    }
}

/// An answer, drawn from its markdown.
private struct Answer: View {
    let text: String, m: Metrics
    /// Still being written, so the newest letters fade in.
    var wet = false

    var body: some View {
        let all = Markdown.blocks(text)
        VStack(alignment: .leading, spacing: 10 * m.s) { ForEach(Array(all.enumerated()), id: \.offset) { block($0.element, wet && $0.offset == all.count - 1) } }
            .font(.system(size: 13.5 * m.s)).lineSpacing(3.5 * m.s).textSelection(.enabled)
            // a link in an answer can only be a web page
            .environment(\.openURL, OpenURLAction { u in ["http", "https"].contains(u.scheme?.lowercased() ?? "") ? .systemAction : .discarded })
    }

    @ViewBuilder private func block(_ b: Markdown.Block, _ wet: Bool) -> some View {
        switch b {
        case .heading(let n, let t): Text(inline(t, wet)).font(.system(size: (n == 1 ? 18 : n == 2 ? 16 : 14) * m.s, weight: .semibold)).padding(.top, 4 * m.s).accessibilityAddTraits(.isHeader)
        case .text(let t): Text(inline(t, wet))
        case .item(let d, let mark, let t):
            HStack(alignment: .firstTextBaseline, spacing: 8 * m.s) { Text(mark).foregroundStyle(Theme.dim).monospacedDigit().frame(minWidth: 13 * m.s, alignment: .trailing); Text(inline(t, wet)) }
                .padding(.leading, Double(d) * 18 * m.s).padding(.vertical, -2 * m.s)
        case .quote(let t): Text(inline(t)).foregroundStyle(Theme.dim).padding(.leading, 12 * m.s).overlay(alignment: .leading) { Capsule().fill(Theme.over(0.22)).frame(width: 2.5) }
        case .rule: Rectangle().fill(Theme.over(0.1)).frame(height: 1).padding(.vertical, 4 * m.s)
        case .code(let lang, let t): CodeBlock(lang: lang, code: t, m: m)
        case .table(let rows):
            ScrollView(.horizontal) {
                Grid(alignment: .leading, horizontalSpacing: 20 * m.s, verticalSpacing: 7 * m.s) {
                    ForEach(rows.indices, id: \.self) { r in
                        GridRow { ForEach(rows[r].indices, id: \.self) { Text(inline(rows[r][$0])).fontWeight(r == 0 ? .semibold : .regular).foregroundStyle(r == 0 ? Theme.dim : Theme.text) } }
                        if r == 0 { Divider().overlay(Theme.over(0.1)) }
                    }
                }
                .padding(12 * m.s)
            }
            .scrollIndicators(.never).background(Theme.over(0.04), in: .rect(cornerRadius: 11 * m.s, style: .continuous))
        }
    }

    private func inline(_ s: String, _ wet: Bool = false) -> AttributedString {
        var a = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
        for r in a.runs where r.inlinePresentationIntent?.contains(.code) == true {
            a[r.range].font = .system(size: 12.5 * m.s, design: .monospaced)
            a[r.range].backgroundColor = Theme.over(0.1)
        }
        for r in a.runs where r.link != nil { a[r.range].underlineStyle = .single }
        if wet {
            var end = a.endIndex
            for i in 0..<16 {
                guard end > a.startIndex else { break }
                let from = a.index(beforeCharacter: end)
                a[from..<end].foregroundColor = Theme.text.opacity(Double(i + 1) / 17)
                end = from
            }
        }
        return a
    }
}

private struct CodeBlock: View {
    let lang: String, code: String, m: Metrics
    @State private var copied = false
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(lang.isEmpty ? "code" : lang.lowercased()).font(.system(size: 11 * m.s, weight: .medium)).foregroundStyle(Theme.faint)
                Spacer()
                Button {
                    Clip.copy(code); Feedback.tap(); copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copied = false }
                } label: { HStack(spacing: 5) { Icon(copied ? .tick : .copy, 12 * m.s); Text(copied ? "copied" : "copy").font(.system(size: 11 * m.s, weight: .medium)) }.foregroundStyle(Theme.dim).padding(.horizontal, 7).frame(height: 22 * m.s).contentShape(.rect) }
                    .buttonStyle(Hover(radius: 6)).accessibilityLabel("copy code")
            }
            .padding(.leading, 13 * m.s).padding(.trailing, 6 * m.s).frame(height: 31 * m.s)
            ScrollView(.horizontal) { Text(code).font(.system(size: 12 * m.s, design: .monospaced)).lineSpacing(3).fixedSize().padding(.horizontal, 13 * m.s).padding(.bottom, 12 * m.s) }.scrollIndicators(.never)
        }
        .background(.black.opacity(0.28), in: .rect(cornerRadius: 12 * m.s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 12 * m.s, style: .continuous).strokeBorder(Theme.over(0.08)))
    }
}

/// What the chat is about and who's answering, beside the back button. Click the name to change it.
struct ChatHeader: View {
    let m: Metrics
    private var ai: Asker { .shared }
    var body: some View {
        VStack(alignment: .leading, spacing: 2 * m.s) {
            Button { Launcher.shared.switchChat() } label: { HStack(spacing: 5 * m.s) { Text(ai.title).font(.system(size: 13 * m.s, weight: .semibold)).lineLimit(1).truncationMode(.tail); Icon(.chevron, 11 * m.s).foregroundStyle(Theme.dim) }.contentShape(.rect) }
                .buttonStyle(.plain).help("switch chat").accessibilityLabel("chat: \(ai.title)").accessibilityHint("switches to another")
            HStack(spacing: 10 * m.s) {
                pick(ai.provider.name, "who answers") { Launcher.shared.chooseAI() }
                pick(AIModels.shared.current?.name ?? (Store.shared.prefs.aiModel.isEmpty ? "model" : Store.shared.prefs.aiModel), "model") { Launcher.shared.chooseModel() }
                if AIModels.shared.current?.efforts.isEmpty == false || ai.provider == .claudeCode {
                    pick(([ai.effort.isEmpty ? "effort" : ai.effort] + (ai.deep ? ["ultrathink"] : []) + (ai.team ? ["ultracode"] : [])).joined(separator: " + "), "effort") { Launcher.shared.chooseEffort() }
                }
            }
        }
    }

    private func pick(_ now: String, _ what: String, _ act: @escaping () -> Void) -> some View {
        Button(action: act) { HStack(spacing: 4 * m.s) { Text(now).font(.system(size: 12 * m.s)).lineLimit(1); Icon(.chevron, 10 * m.s) }.foregroundStyle(Theme.dim).contentShape(.rect) }
            .buttonStyle(.plain).accessibilityLabel("\(what): \(now)")
    }
}

/// A picture you snapped, drawn small.
struct Snapped: View {
    let name: String, height: CGFloat
    @State private var image: NSImage?
    var body: some View {
        let shape = image.map { $0.size.width / max($0.size.height, 1) } ?? 1.4
        // a long thin one is cropped, so it can't push the others out
        Group { if let image { Image(nsImage: image).resizable().scaledToFill() } else { Bone(width: height * 1.4, height: height, radius: 9) } }
            .frame(width: height * min(max(shape, 0.5), 2.6), height: height)
            .clipShape(.rect(cornerRadius: 9, style: .continuous)).overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.over(0.14)))
            .task(id: name) { image = await Task.detached { NSImage(contentsOf: Chats.pics.appending(path: name)) }.value }
            .accessibilityLabel("your picture")
    }
}

/// Along the bottom: a new chat, where you type, and the actions.
struct Composer: View {
    let model: Launcher, m: Metrics
    private var ai: Asker { .shared }
    private var typed: Bool { !ai.pictures.isEmpty || !model.query.trimmingCharacters(in: .whitespaces).isEmpty }

    var body: some View {
        VStack(alignment: .leading, spacing: 8 * m.s) {
            if let a = Asks.shared.of(ai) { AskCard(ask: a, m: m).transition(.opacity) }
            if !ai.pictures.isEmpty { waiting }
            bar
        }
    }

    private var waiting: some View {
        HStack(spacing: 8 * m.s) {
            ForEach(ai.pictures, id: \.self) { p in
                Snapped(name: p, height: 74 * m.s).shadow(color: .black.opacity(0.4), radius: 9, y: 4)
                    .overlay(alignment: .topTrailing) {
                        Button { ai.detach(p); Feedback.tap() } label: { Icon(.close, 9 * m.s).foregroundStyle(.white).frame(width: 18 * m.s, height: 18 * m.s).background(.black.opacity(0.75), in: .circle).contentShape(.circle) }
                            .buttonStyle(.plain).padding(4 * m.s).accessibilityLabel("take the picture off")
                    }
            }
        }
        .padding(.leading, 44 * m.s)
    }

    private var bar: some View {
        HStack(spacing: 8 * m.s) {
            round("add") { Icon(.plus, 16 * m.s) } act: { model.toggleAdd() }.help("snap something, or start a new chat")
            HStack(spacing: 10 * m.s) {
                Field(text: model.query, placeholder: model.placeholder, size: 13.5 * m.s, active: model.sheet == nil, tick: model.focusTick) { model.type($0) }
                if ai.busy, !typed { button("stop", ["esc"]) { ai.halt(); Feedback.tap() } }
                else if ai.turns.last?.state == .failed, !typed { button("try again", ["↩"]) { model.choose() } }
                else {
                    Button { model.choose() } label: { Icon(.arrow, 14 * m.s).rotationEffect(.degrees(-90)).foregroundStyle(typed ? Color.black : Theme.faint).frame(width: 26 * m.s, height: 26 * m.s).background(typed ? AnyShapeStyle(.white) : AnyShapeStyle(Theme.over(0.08)), in: .circle).contentShape(.circle) }
                        .buttonStyle(.plain).disabled(!typed).help("send ↩").accessibilityLabel("send")
                }
            }
            .padding(.leading, 15 * m.s).padding(.trailing, 5 * m.s).frame(height: 36 * m.s)
            .glassEffect(.regular, in: .capsule).overlay(Capsule().strokeBorder(Theme.over(0.12)))
            round("actions") { Text("⌘").font(.system(size: 15 * m.s)) } act: { model.toggleActions() }.help("actions ⌘K")
        }
    }

    private func round(_ name: String, @ViewBuilder _ icon: () -> some View, act: @escaping () -> Void) -> some View {
        Button(action: act) { icon().foregroundStyle(Theme.text).frame(width: 36 * m.s, height: 36 * m.s).contentShape(.circle) }
            .buttonStyle(.plain).glassEffect(.regular.interactive(), in: .circle).overlay(Circle().strokeBorder(Theme.over(0.12))).accessibilityLabel(name)
    }

    private func button(_ title: String, _ keys: [String], _ act: @escaping () -> Void) -> some View {
        Button(action: act) { HStack(spacing: 8 * m.s) { Text(title).font(.system(size: 13 * m.s, weight: .semibold)).foregroundStyle(Theme.text); Caps(keys: keys, size: 18 * m.s) }.fixedSize().contentShape(.rect) }.buttonStyle(.plain)
    }
}
