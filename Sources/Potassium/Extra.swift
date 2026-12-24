import PotassiumCore
import SwiftUI

/// An extension is one live panel. You add it, then pick where it shows. That's all it can do.
@MainActor enum Extra: String, CaseIterable, Identifiable {
    case weather, claude, batteries, next, system
    enum Place: CaseIterable { case home, notch, lock; var name: String { switch self { case .home: "launcher"; case .notch: "notch"; case .lock: "lock screen" } } }
    nonisolated var id: String { rawValue }

    var name: String { switch self { case .weather: "weather"; case .claude: "claude usage"; case .batteries: "batteries"; case .next: "next event"; case .system: "system monitor" } }
    var sub: String { switch self {
        case .weather: "now, the hours ahead and rain. from open-meteo.com"
        case .claude: "how much of your limits is left, from claude code"
        case .batteries: "your mac and bluetooth things"
        case .next: "what’s next in your calendar"
        case .system: "processor, memory and heat"
    } }
    var glyph: Glyph { switch self { case .weather: .cloud; case .claude: .gauge; case .batteries: .bolt; case .next: .calendar; case .system: .pulse } }
    var ext: Ext? { switch self { case .weather: .weather; case .claude: .claude; case .batteries: .batteries; case .next, .system: nil } }
    /// The notch and launcher already have their own place for some of these.
    var places: [Place] { switch self { case .next: [.home, .lock]; case .system: [.lock]; default: Place.allCases } }

    var added: Bool { ext?.on ?? (self == .system || Store.shared.prefs.notchCalendar) }
    func add(_ v: Bool) {
        if let ext { return ext.set(v) }
        guard self == .next else { return }
        Store.shared.change { $0.notchCalendar = v }
        if v { if Agenda.shared.access != .fullAccess { Agenda.shared.ask() } else { Agenda.shared.read() } }
    }

    func shows(_ at: Place) -> Bool {
        let p = Store.shared.prefs
        guard added, places.contains(at) else { return false }
        return switch at { case .home: p.extHome.contains(rawValue); case .notch: !p.extNotchOff.contains(rawValue); case .lock: p.lockScreen && p.lockWidgets && p.widgets.contains(rawValue) }
    }

    func show(_ at: Place, _ v: Bool) {
        if v, !added { add(true) }
        Store.shared.change { p in
            switch at {
            case .home: p.extHome.removeAll { $0 == rawValue }; if v { p.extHome.append(rawValue) }
            case .notch: p.extNotchOff.removeAll { $0 == rawValue }; if !v { p.extNotchOff.append(rawValue) }
            case .lock:
                // the others were hidden, so they don't all come back with this one
                if v, !(p.lockScreen && p.lockWidgets) { p.widgets = [] }
                p.widgets.removeAll { $0 == rawValue }
                if v { p.widgets.append(rawValue); p.lockScreen = true; p.lockWidgets = true }
            }
        }
        if at == .notch, !NotchModel.Page.shown.contains(Notch.shared.model.page) { Notch.shared.model.page = .home }
    }

    /// Looks again if what we have is old. Only when something's about to show it.
    func fresh() {
        switch self {
        case .next: Agenda.shared.read()
        case .system: break
        default: if ext?.on == true { ext?.fresh() }
        }
    }

    struct Line { let name: String, detail: String, value: String; var part: Double?; var tint = Theme.text }
    /// The short version.
    var lines: [Line] {
        switch self {
        case .weather:
            guard let f = Sky.shared.now else { return [Line(name: Store.shared.prefs.city.isEmpty ? "add your city in settings" : Sky.shared.line, detail: "", value: "")] }
            return [Line(name: Sky.shared.line, detail: f.high.flatMap { h in f.low.map { "\($0)° to \(h)°" } } ?? "", value: "\(f.temp)°")]
        case .claude:
            let u = ClaudeUsage.shared
            if !u.limits.isEmpty { return u.limits.prefix(2).map { l in Line(name: l.name, detail: l.resets.map { ClaudeLimit.left($0, Date()) } ?? "", value: "\(l.used)%", part: Double(l.used) / 100, tint: Self.tint(l.used)) } }
            if u.missing { return [Line(name: "claude code isn’t on this mac", detail: "", value: "")] }
            return u.totals.map { [Line(name: "last 5 hours", detail: "tokens", value: ClaudeTotals.short($0.fiveHours))] } ?? [Line(name: "asking claude code…", detail: "", value: "")]
        case .batteries: return Charges.shared.all.isEmpty ? [Line(name: "no batteries found", detail: "", value: "")] : Charges.shared.all.prefix(4).map { Line(name: $0.name, detail: $0.charging ? "charging" : "", value: "\($0.level)%", part: Double($0.level) / 100, tint: $0.charging ? Theme.dot : $0.level <= 20 ? Theme.danger : Theme.text) }
        case .next: return Agenda.shared.next.map { [Line(name: $0.title, detail: "", value: LockWidgets.when($0.start, Date()))] } ?? [Line(name: Agenda.shared.access == .fullAccess ? "nothing coming up" : "calendar access is off", detail: "", value: "")]
        case .system: return []
        }
    }
    static func tint(_ used: Int) -> Color { used >= 90 ? Theme.danger : used >= 70 ? Color(hex: 0xF5C042) : Theme.text }
}

struct Ring: View {
    let part: Double, tint: Color, size: Double
    var body: some View { Circle().stroke(Theme.over(0.16), lineWidth: size * 0.14).overlay(Circle().trim(from: 0, to: min(max(part, 0), 1)).stroke(tint, style: .init(lineWidth: size * 0.14, lineCap: .round)).rotationEffect(.degrees(-90))).padding(size * 0.07).frame(width: size, height: size) }
}

/// On the launcher's first page.
struct ExtraCard: View {
    let extra: Extra, on: Bool, m: Metrics
    var body: some View {
        TimelineView(.everyMinute) { _ in
            VStack(alignment: .leading, spacing: 7 * m.s) {
                HStack(spacing: 9 * m.s) {
                    Group { if extra == .claude { AILogo(name: "claude", size: 15 * m.s) } else { Icon(extra.glyph, 15 * m.s) } }.frame(width: 16 * m.s)
                    Text(extra.name)
                }
                ForEach(Array(extra.lines.enumerated()), id: \.offset) { _, l in
                    HStack(spacing: 9 * m.s) {
                        if let p = l.part { Ring(part: p, tint: l.tint, size: 14 * m.s).frame(width: 16 * m.s) } else { Color.clear.frame(width: 16 * m.s, height: 1) }
                        Text(l.name).lineLimit(1)
                        Spacer(minLength: 8)
                        if !l.detail.isEmpty { Text(l.detail + "  ·").foregroundStyle(Theme.dim) }
                        Text(l.value).foregroundStyle(l.tint)
                    }
                    .monospacedDigit()
                }
            }
        }
        .font(.system(size: 13 * m.s, weight: .medium)).padding(.horizontal, 12 * m.s).padding(.vertical, 11 * m.s)
        .background(Theme.over(on ? 0.11 : 0.045), in: .rect(cornerRadius: 12 * m.s, style: .continuous)).padding(.bottom, 6 * m.s).contentShape(.rect)
        .accessibilityElement(children: .combine).accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }
}

/// The whole thing, in the launcher.
struct ExtraPanel: View {
    let extra: Extra, m: Metrics

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12 * m.s) {
                switch extra {
                case .weather: weather
                case .claude: claude
                default: list
                }
            }
            .padding(.horizontal, 16 * m.s).padding(.bottom, 60 * m.s)
        }
        .scrollIndicators(.never).onAppear { extra.fresh() }
    }

    private func box(@ViewBuilder _ c: () -> some View) -> some View {
        c().padding(16 * m.s).frame(maxWidth: .infinity, alignment: .leading).background(Theme.over(0.045), in: .rect(cornerRadius: 16 * m.s, style: .continuous))
    }

    private var list: some View {
        ForEach(Array(extra.lines.enumerated()), id: \.offset) { _, l in
            box { HStack(spacing: 14 * m.s) {
                if let p = l.part { Ring(part: p, tint: l.tint, size: 34 * m.s) }
                VStack(alignment: .leading, spacing: 2) { Text(l.name).font(.system(size: 15 * m.s, weight: .semibold)); if !l.detail.isEmpty { Text(l.detail).font(.system(size: 12 * m.s)).foregroundStyle(Theme.dim) } }
                Spacer()
                Text(l.value).font(.system(size: 20 * m.s, weight: .semibold)).monospacedDigit().foregroundStyle(l.tint)
            } }
        }
    }

    @ViewBuilder private var claude: some View {
        let u = ClaudeUsage.shared
        if u.limits.isEmpty { list } else {
            HStack(spacing: 12 * m.s) {
                ForEach(u.limits, id: \.name) { l in
                    box { HStack(spacing: 14 * m.s) {
                        Ring(part: Double(l.used) / 100, tint: Extra.tint(l.used), size: 52 * m.s)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(l.used)%").font(.system(size: 24 * m.s, weight: .semibold)).monospacedDigit().foregroundStyle(Extra.tint(l.used))
                            Text(l.name).font(.system(size: 12.5 * m.s, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
                            if let r = l.resets { TimelineView(.everyMinute) { t in Text("resets in " + ClaudeLimit.left(r, t.date)).font(.system(size: 11.5 * m.s)).foregroundStyle(Theme.dim).lineLimit(1).minimumScaleFactor(0.7) } }
                        }
                    } }
                }
            }
        }
        if let t = u.totals, !t.projects.isEmpty {
            box { VStack(alignment: .leading, spacing: 11 * m.s) {
                HStack { Text("tokens on this mac"); Spacer(); Text("\(ClaudeTotals.short(t.today)) today  ·  \(ClaudeTotals.short(t.week)) in 7 days").foregroundStyle(Theme.dim).monospacedDigit() }.font(.system(size: 12.5 * m.s, weight: .semibold))
                ForEach(t.projects.prefix(5), id: \.name) { p in
                    HStack(spacing: 10 * m.s) {
                        Text(p.name).lineLimit(1).truncationMode(.middle).frame(width: 170 * m.s, alignment: .leading)
                        GeometryReader { g in Capsule().fill(Theme.over(0.1)).overlay(alignment: .leading) { Capsule().fill(Theme.accent).frame(width: g.size.width * Double(p.tokens) / Double(max(1, t.projects[0].tokens))) } }.frame(height: 5 * m.s)
                        Text(ClaudeTotals.short(p.tokens)).monospacedDigit().foregroundStyle(Theme.dim).frame(width: 54 * m.s, alignment: .trailing)
                    }
                    .font(.system(size: 12.5 * m.s, weight: .medium))
                }
            } }
        }
    }

    @ViewBuilder private var weather: some View {
        if let f = Sky.shared.now {
            box { HStack(spacing: 16 * m.s) {
                Image(systemName: Forecast.symbol(f.code, day: f.day)).font(.system(size: 36 * m.s)).frame(width: 52 * m.s)
                Text("\(f.temp)°").font(.system(size: 44 * m.s, weight: .semibold))
                VStack(alignment: .leading, spacing: 3) { Text(Sky.shared.line).font(.system(size: 14 * m.s, weight: .medium)); if let h = f.high, let l = f.low { Text("\(l)° to \(h)°").font(.system(size: 12.5 * m.s)).foregroundStyle(Theme.dim) } }
                Spacer()
                Text(Store.shared.prefs.city.lowercased()).font(.system(size: 13 * m.s, weight: .medium)).foregroundStyle(Theme.dim)
            } }
            box { HStack(spacing: 0) {
                ForEach(f.next(Date(), 10), id: \.at) { h in
                    VStack(spacing: 8 * m.s) {
                        Text(h.at.formatted(.dateTime.hour()).lowercased()).foregroundStyle(Theme.dim)
                        Image(systemName: Forecast.symbol(h.code, day: true)).font(.system(size: 15 * m.s)).frame(height: 18 * m.s)
                        Text("\(h.temp)°").font(.system(size: 14 * m.s, weight: .semibold))
                        Text(h.rain >= 10 ? "\(h.rain)%" : " ").foregroundStyle(Color(hex: 0x5AA9FF))
                    }
                    .font(.system(size: 11 * m.s, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                }
            } }
        } else { list }
    }
}

// MARK: settings

struct ExtensionsPage: View {
    @State private var city = Store.shared.prefs.city

    var body: some View {
        Page(title: "extensions", sub: "small live panels. add one, then choose where it shows.") {
            VStack(spacing: 8) { ForEach(Extra.allCases) { row($0) } }.frame(width: 700)
        } right: { EmptyView() }
        .onAppear { Ext.freshen() }
    }

    private func row(_ e: Extra) -> some View {
        Card(radius: 14) {
            VStack(alignment: .leading, spacing: 11) {
                HStack(spacing: 12) {
                    Tile(glyph: e.glyph, size: 30)
                    VStack(alignment: .leading, spacing: 3) { Text(e.name).font(.system(size: 13, weight: .semibold)); Text(e.sub).font(.system(size: 12)).foregroundStyle(Theme.dim) }.lineLimit(1)
                    Spacer(minLength: 8)
                    if e == .system { Text("built in").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.faint) }
                    else { Toggle2(e.name, on: Binding(get: { e.added }, set: { v in withAnimation(Motion.snap) { e.add(v) } }), small: true) }
                }
                if e.added {
                    HStack(spacing: 7) {
                        ForEach(e.places, id: \.self) { chip(e, $0) }
                        Spacer(minLength: 0)
                        if e == .weather {
                            TextField("your city", text: $city).textFieldStyle(.plain).font(.system(size: 12.5)).padding(.horizontal, 10).frame(width: 150, height: 26).background(Theme.over(0.06), in: .rect(cornerRadius: 8)).onSubmit(save)
                            Pill("save", height: 26, save).disabled(city.trimmingCharacters(in: .whitespaces) == Store.shared.prefs.city)
                        }
                    }
                    .padding(.leading, 42)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 13)
        }
    }

    private func chip(_ e: Extra, _ at: Extra.Place) -> some View {
        let on = e.shows(at)
        return Button { withAnimation(Motion.snap) { e.show(at, !on) }; Feedback.tap() } label: {
            HStack(spacing: 5) { Icon(on ? .tick : .plus, 11); Text(at.name) }
                .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(on ? Theme.text : Theme.dim)
                .padding(.leading, 8).padding(.trailing, 11).frame(height: 26).background(Theme.over(on ? 0.16 : 0.06), in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain).accessibilityLabel("\(e.name) in the \(at.name)").accessibilityAddTraits(on ? .isSelected : [])
    }

    private func save() {
        let c = String(city.trimmingCharacters(in: .whitespaces).prefix(80))
        Store.shared.change { $0.city = c }
        Sky.shared.forget()
        Sky.shared.fresh(force: true)
    }
}
