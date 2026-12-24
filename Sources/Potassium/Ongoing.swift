import PotassiumCore
import SwiftUI

/// Something potassium is in the middle of, for the first page of the launcher.
@MainActor enum Job {
    case load(String), chat(Asker), timer(UUID), speed, shell(Term)

    var id: String {
        switch self {
        case .load(let i): "job:load:" + i
        case .chat(let a): "job:chat:" + a.chat
        case .timer(let i): "job:timer:\(i)"
        case .speed: "job:speed"
        case .shell(let t): "job:shell:" + t.id
        }
    }

    /// The ones waiting for you come first.
    static var all: [Job] {
        let t = Talks.shared, chats = (t.going + [t.now]).filter(\.busy)
        var seen = Set<String>()
        return chats.filter { seen.insert($0.chat).inserted }.sorted { t.asks($0.chat) && !t.asks($1.chat) }.map { .chat($0) }
            + Loads.shared.files.filter { $0.state == .going || $0.state == .waiting || $0.state == .paused }.map { .load($0.id) }
            + Timers.shared.all.sorted { $0.end < $1.end }.map { .timer($0.id) }
            + (SpeedTest.shared.running ? [.speed] : [])
            + Terms.shared.all.filter(\.busy).map { .shell($0) }
    }
}

/// One of them, drawn like a download so the section reads as one thing.
struct JobRow: View {
    let job: Job, on: Bool, m: Metrics

    var body: some View {
        switch job {
        case .load(let id): LoadRow(id: id, on: on, m: m)
        case .chat(let a):
            let asks = Talks.shared.asks(a.chat)
            row(.logo(a.turns.last?.provider.logo ?? a.provider.logo), a.title, asks ? "needs a yes or no" : a.turns.last?.steps.last ?? "answering…", tint: asks ? Theme.accent : nil) {
                SmallButton(glyph: .close, name: "stop", m: m) { a.halt() }
            }
        case .timer(let id):
            if let t = Timers.shared.all.first(where: { $0.id == id }) {
                TimelineView(.periodic(from: .now, by: 0.5)) { now in
                    let left = max(0, t.end.timeIntervalSince(now.date))
                    row(.glyph(.timer), t.label, "until " + t.end.formatted(date: .omitted, time: .shortened).lowercased(), part: 1 - left / max(t.length, 1)) {
                        Text(Self.clock(left)).font(.system(size: 13 * m.s, weight: .semibold)).monospacedDigit()
                        SmallButton(glyph: .close, name: "stop the timer", m: m) { Timers.shared.remove(id) }
                    }
                }
            }
        case .speed:
            let s = SpeedTest.shared, v = s.stage == .up ? s.ups.last?.v : s.downs.last?.v
            row(.glyph(.gauge), "internet speed", s.stage == .up ? "testing upload" : s.stage == .down ? "testing download" : "starting…") {
                if let v { Text(SpeedTest.say(v) + " mbps").font(.system(size: 13 * m.s, weight: .semibold)).monospacedDigit() }
                SmallButton(glyph: .close, name: "stop", m: m) { s.stop() }
            }
        case .shell(let t):
            row(t.logo.map { .logo($0) } ?? .glyph(t.glyph), t.name, "running in the terminal") {
                SmallButton(glyph: .close, name: "stop it", m: m) { t.send("\u{3}") }
            }
        }
    }

    static func clock(_ s: Double) -> String {
        let n = Int(s.rounded(.up))
        return n >= 3600 ? String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60) : String(format: "%d:%02d", n / 60, n % 60)
    }

    private func row(_ p: Item.Picture, _ title: String, _ sub: String, part: Double? = nil, tint: Color? = nil, @ViewBuilder _ end: () -> some View) -> some View {
        HStack(spacing: 11 * m.s) {
            Group {
                switch p {
                case .logo(let l): AILogo(name: l, size: 19 * m.s)
                case .glyph(let g): Icon(g, 19 * m.s)
                default: EmptyView()
                }
            }
            .frame(width: 28 * m.s, height: 28 * m.s)
            VStack(alignment: .leading, spacing: 2 * m.s) {
                Text(title).font(.system(size: 13 * m.s, weight: .medium)).lineLimit(1).truncationMode(.tail)
                Text(sub).font(.system(size: 11 * m.s, weight: .medium)).foregroundStyle(tint ?? Theme.dim).lineLimit(1).truncationMode(.tail)
            }
            Spacer(minLength: 8)
            end()
        }
        .padding(.leading, 11 * m.s).padding(.trailing, 7 * m.s).frame(height: 50 * m.s)
        .background(alignment: .leading) {
            if let part { GeometryReader { g in Theme.over(0.08).frame(width: g.size.width * min(1, max(0, part))).animation(Motion.off ? nil : .linear(duration: 0.5), value: part) } }
        }
        .background(on ? Theme.over(0.09) : Theme.over(0.03)).clipShape(.rect(cornerRadius: 12 * m.s, style: .continuous))
        .padding(.vertical, 2 * m.s).contentShape(.rect)
        .accessibilityElement(children: .contain).accessibilityLabel(title).accessibilityValue(sub)
    }
}

struct SmallButton: View {
    let glyph: Glyph, name: String, m: Metrics, act: () -> Void
    var body: some View {
        Button { Feedback.tap(); act() } label: {
            (name == "pause" ? AnyView(Image(systemName: "pause.fill").font(.system(size: 12 * m.s))) : AnyView(Icon(glyph, 14 * m.s))).foregroundStyle(Theme.dim).frame(width: 28 * m.s, height: 28 * m.s).contentShape(.rect)
        }
        .buttonStyle(Hover(radius: 8)).help(name).accessibilityLabel(name)
    }
}

/// A download on the notch's shelf page, until the file itself takes its place.
struct ShelfLoad: View {
    let id: String
    private var loads: Loads { .shared }

    var body: some View {
        if let f = loads.files.first(where: { $0.id == id }) {
            let paused = f.state == .paused, tint = loads.tint(id), r = Loads.rate(loads.speed(id))
            Button { paused ? loads.resume(id) : loads.pause(id) } label: {
                VStack(spacing: 4) {
                    ZStack {
                        Circle().stroke(Theme.over(0.1), lineWidth: 3.5)
                        Circle().trim(from: 0, to: max(0.004, f.part ?? 0)).stroke(tint.opacity(paused ? 0.4 : 1), style: .init(lineWidth: 3.5, lineCap: .round)).rotationEffect(.degrees(-90))
                            .animation(Motion.off ? nil : .linear(duration: 0.25), value: f.part)
                        Image(nsImage: NSWorkspace.shared.icon(for: .init(filenameExtension: (f.name as NSString).pathExtension) ?? .data)).resizable().frame(width: 30, height: 30).opacity(paused ? 0.5 : 1)
                    }
                    .frame(width: 54, height: 54)
                    Text(f.name).font(.system(size: 11)).lineLimit(1).truncationMode(.middle)
                    Text(paused ? "paused" : f.state == .waiting ? "starting…" : (f.part.map { "\(Int($0 * 100))% · " } ?? "") + r.0 + " " + r.1)
                        .font(.system(size: 10, weight: .medium)).monospacedDigit().foregroundStyle(Theme.dim).lineLimit(1).fixedSize()
                }
                .frame(width: 96).contentShape(.rect)
            }
            .buttonStyle(Press())
            .contextMenu {
                Button(paused ? "carry on" : "pause") { paused ? loads.resume(id) : loads.pause(id) }
                Button("open downloads") { LauncherWindow.shared.show(.loads) }
                Button("cancel") { loads.cancel(id) }
            }
            .help(paused ? "click to carry on" : "click to pause").accessibilityLabel("\(f.name), \(paused ? "paused" : "downloading")")
        }
    }
}
