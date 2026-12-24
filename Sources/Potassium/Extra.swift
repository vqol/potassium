import PotassiumCore
import SwiftUI

/// An extension is one live panel. You add it, then pick where it shows. That's all it can do.
struct Extra: Hashable, Identifiable, Sendable {
    let rawValue: String
    var id: String { rawValue }
    static let weather = Extra("weather"), claude = Extra("claude"), batteries = Extra("batteries"), next = Extra("next"), system = Extra("system")
    static let ours = [weather, claude, batteries, next, system]
    enum Place: CaseIterable { case home, notch, lock; var name: String { switch self { case .home: "launcher"; case .notch: "notch"; case .lock: "lock screen" } } }
    private init(_ r: String) { rawValue = r }
    @MainActor init?(rawValue r: String) { guard Self.ours.contains(where: { $0.rawValue == r }) || Market.shared.find(r) != nil else { return nil }; rawValue = r }
}

@MainActor extension Extra {
    /// The ones from the store, and any you're making.
    static var added: [Extra] { Market.shared.got.filter(\.panel).map { Extra($0.raw) } }
    static var allCases: [Extra] { ours + added }
    var got: Market.Got? { rawValue.contains(".") ? Market.shared.find(rawValue) : nil }
    var picture: Item.Picture { got.map { Market.picture($0.raw, $0.about.icon) } ?? .glyph(glyph) }

    var name: String { switch self { case .weather: "weather"; case .claude: "claude usage"; case .batteries: "batteries"; case .next: "next event"; case .system: "system monitor"; default: got?.about.name ?? "" } }
    var sub: String { switch self {
        case .weather: "now, the hours ahead and rain. from open-meteo.com"
        case .claude: "how much of your limits is left, from claude code"
        case .batteries: "your mac and bluetooth things"
        case .next: "what’s next in your calendar"
        case .system: "processor, memory and heat"
        default: got?.about.about ?? ""
    } }
    var glyph: Glyph { switch self { case .weather: .cloud; case .claude: .gauge; case .batteries: .bolt; case .next: .calendar; case .system: .pulse; default: got.flatMap { Glyph.named[$0.about.icon] } ?? .widgets } }
    var ext: Ext? { switch self { case .weather: .weather; case .claude: .claude; case .batteries: .batteries; default: nil } }
    /// The notch and launcher already have their own place for some of these.
    var places: [Place] { switch self { case .next: [.home, .lock]; case .system: [.lock]; default: Place.allCases } }

    var added: Bool { if rawValue.contains(".") { return got?.panel == true }; return ext?.on ?? (self == .system || Store.shared.prefs.notchCalendar) }
    func add(_ v: Bool) {
        if let ext { return ext.set(v) }
        guard self == .next else { return }
        Store.shared.change { $0.notchCalendar = v }
        if v { if Agenda.shared.access != .fullAccess { Agenda.shared.ask() } else { Agenda.shared.read() } }
    }

    func shows(_ at: Place) -> Bool {
        let p = Store.shared.prefs
        guard added, places.contains(at) else { return false }
        return switch at { case .home: HomeLayout(p.extHome).all.contains(rawValue); case .notch: !p.extNotchOff.contains(rawValue); case .lock: p.lockScreen && p.lockWidgets && p.widgets.contains(rawValue) }
    }

    /// The lines on the launcher's first page.
    static var home: HomeLayout { HomeLayout(Store.shared.prefs.extHome).keeping { Extra(rawValue: $0)?.shows(.home) == true } }

    func show(_ at: Place, _ v: Bool) {
        if v, !added { add(true) }
        Store.shared.change { p in
            switch at {
            case .home: var l = HomeLayout(p.extHome); if v { l.add(rawValue) } else { l.remove(rawValue) }; p.extHome = l.saved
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
        default: if got != nil { Market.shared.fresh(rawValue) } else if ext?.on == true { ext?.fresh() }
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
        default:
            let s = Market.shared.shown[rawValue]
            if let s, !s.rows.isEmpty { return s.rows.prefix(3).map { Line(name: $0.name, detail: $0.detail, value: $0.value, part: $0.part, tint: Self.tint($0.tint)) } }
            return [Line(name: s?.problem ?? "nothing to show", detail: "", value: "")]
        }
    }
    /// Still finding out for the first time.
    var waiting: Bool {
        switch self {
        case .weather: Sky.shared.now == nil && Sky.shared.looking
        case .claude: ClaudeUsage.shared.limits.isEmpty && ClaudeUsage.shared.totals == nil && !ClaudeUsage.shared.missing
        case .batteries: Charges.shared.all.isEmpty && Charges.shared.looking
        case .next, .system: false
        default: Market.shared.shown[rawValue].map { $0.busy && $0.rows.isEmpty } ?? true
        }
    }
    static func tint(_ n: String?) -> Color { n == "good" ? Theme.good : n == "bad" ? Theme.danger : n == "warn" ? Color(hex: 0xF5C042) : Theme.text }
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
                    Group { if extra == .claude { AILogo(name: "claude", size: 15 * m.s) } else if let g = extra.got, case .image(let i) = Market.picture(g.raw, g.about.icon) { Image(nsImage: i).renderingMode(.template).resizable().aspectRatio(contentMode: .fit).frame(width: 15 * m.s, height: 15 * m.s) } else if let g = extra.got { Icon(Glyph.named[g.about.icon] ?? .widgets, 15 * m.s) } else { Icon(extra.glyph, 15 * m.s) } }.frame(width: 16 * m.s)
                    Text(extra.name)
                }
                if extra.waiting {
                    ForEach(0..<(extra == .claude ? 2 : 1), id: \.self) { i in
                        HStack { Bone(width: (i == 0 ? 120 : 90) * m.s, height: 10 * m.s); Spacer(); Bone(width: 44 * m.s, height: 10 * m.s) }.padding(.leading, 25 * m.s).frame(height: 16 * m.s)
                    }
                } else { ForEach(Array(extra.lines.enumerated()), id: \.offset) { _, l in
                    HStack(spacing: 9 * m.s) {
                        if let p = l.part { Ring(part: p, tint: l.tint, size: 14 * m.s).frame(width: 16 * m.s) } else { Color.clear.frame(width: 16 * m.s, height: 1) }
                        Text(l.name).lineLimit(1)
                        Spacer(minLength: 8)
                        if !l.detail.isEmpty { Text(l.detail + "  ·").foregroundStyle(Theme.dim) }
                        Text(l.value).foregroundStyle(l.tint)
                    }
                    .monospacedDigit()
                } }
            }
        }
        .font(.system(size: 13 * m.s, weight: .medium)).padding(.horizontal, 12 * m.s).padding(.vertical, 11 * m.s)
        .frame(maxHeight: .infinity, alignment: .top).background(Theme.over(on ? 0.11 : 0.045), in: .rect(cornerRadius: 12 * m.s, style: .continuous)).contentShape(.rect)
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
                case .batteries: if Stats.readBattery() != nil { CellPage(m: m) } else { list }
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
            // straight on the sky, no box
            VStack(alignment: .leading, spacing: 2 * m.s) {
                Text(Store.shared.prefs.city.lowercased()).font(.system(size: 13 * m.s, weight: .semibold)).opacity(0.85)
                Text("\(f.temp)°").font(.system(size: 72 * m.s, weight: .medium)).tracking(-2)
                HStack(spacing: 8 * m.s) {
                    Text(Sky.shared.line)
                    if let h = f.high, let l = f.low { Text("\(l)° to \(h)°").opacity(0.7) }
                }
                .font(.system(size: 14 * m.s, weight: .semibold))
            }
            .shadow(color: .black.opacity(0.45), radius: 7, y: 1).padding(.leading, 10 * m.s)
            .frame(maxWidth: .infinity, alignment: .leading).frame(height: 182 * m.s, alignment: .center)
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

// MARK: arranging

/// The launcher's lines, small, to drag around. The rest make room while you're still holding one.
struct Arranger: View {
    let width: Double, s: Double
    @State private var held: String?
    @State private var at = CGPoint.zero
    @State private var grip = CGSize.zero
    @State private var plan: HomeLayout?
    private var line: Double { 58 * s }
    private var gap: Double { 8 * s }

    var body: some View {
        let l = plan ?? Extra.home
        ZStack(alignment: .topLeading) {
            Color.clear
            ForEach(l.all.sorted(), id: \.self) { id in
                if let e = Extra(rawValue: id) {
                    let f = place(id, l), mine = held == id
                    if mine { RoundedRectangle(cornerRadius: 12 * s, style: .continuous).strokeBorder(Theme.over(0.28), style: .init(lineWidth: 1.2, dash: [5, 4])).frame(width: f.width, height: f.height).offset(x: f.minX, y: f.minY) }
                    tile(e, mine).frame(width: f.width, height: f.height)
                        .scaleEffect(mine && !Motion.off ? 1.03 : 1).shadow(color: .black.opacity(mine ? 0.4 : 0), radius: 14, y: 6)
                        .offset(x: mine ? at.x - grip.width * f.width : f.minX, y: mine ? at.y - grip.height * f.height : f.minY).zIndex(mine ? 1 : 0)
                        .accessibilityElement(children: .ignore).accessibilityLabel(e.name)
                        .accessibilityAction(named: "move up") { nudge(id, -1) }.accessibilityAction(named: "move down") { nudge(id, 1) }
                }
            }
        }
        .frame(width: width, height: Double(l.rows.count) * (line + gap) - gap, alignment: .topLeading).overlay(Grab(moved: moved, dropped: dropped))
    }

    private func place(_ id: String, _ l: HomeLayout) -> CGRect {
        guard let r = l.rows.firstIndex(where: { $0.contains(id) }), let c = l.rows[r].firstIndex(of: id) else { return .zero }
        let w = l.rows[r].count == 2 ? (width - gap) / 2 : width
        return CGRect(x: Double(c) * (w + gap), y: Double(r) * (line + gap), width: w, height: line)
    }

    private func tile(_ e: Extra, _ mine: Bool) -> some View {
        HStack(spacing: 11 * s) {
            if let g = e.got { ExtIcon(raw: g.raw, icon: g.about.icon, size: 28 * s) } else { Tile(glyph: e.glyph, size: 28 * s) }
            VStack(alignment: .leading, spacing: 2) {
                Text(e.name).font(.system(size: 13 * s, weight: .semibold))
                if let f = e.lines.first { Text([f.name, f.value].filter { !$0.isEmpty }.joined(separator: "  ·  ")).font(.system(size: 11.5 * s)).foregroundStyle(Theme.dim) }
            }
            .lineLimit(1)
            Spacer(minLength: 0)
            VStack(spacing: 3 * s) { ForEach(0..<3, id: \.self) { _ in HStack(spacing: 3 * s) { Circle().frame(width: 2.5 * s, height: 2.5 * s); Circle().frame(width: 2.5 * s, height: 2.5 * s) } } }.foregroundStyle(Theme.faint)
        }
        .padding(.horizontal, 13 * s).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.over(mine ? 0.10 : 0.06), in: .rect(cornerRadius: 12 * s, style: .continuous))
        .background { if mine { RoundedRectangle(cornerRadius: 12 * s, style: .continuous).fill(Theme.window) } }
        .overlay(RoundedRectangle(cornerRadius: 12 * s, style: .continuous).strokeBorder(Theme.over(0.08))).contentShape(.rect)
    }

    private func moved(_ start: CGPoint, _ now: CGPoint) {
        guard let id = held ?? Extra.home.all.first(where: { place($0, Extra.home).contains(start) }) else { return }
        if held == nil {
            guard hypot(now.x - start.x, now.y - start.y) > 3 else { return }
            let f = place(id, Extra.home)
            grip = CGSize(width: (start.x - f.minX) / max(f.width, 1), height: (start.y - f.minY) / max(f.height, 1))
            at = now
            withAnimation(Motion.snap) { held = id }
            Feedback.tap()
        }
        at = now
        let next = Extra.home.dropping(id, x: now.x / width, y: now.y / (line + gap))
        if next != plan ?? Extra.home { Feedback.tick(); withAnimation(Motion.snap) { plan = next } }
    }

    private func dropped() {
        guard held != nil else { return }
        withAnimation(Motion.snap) { keep(plan); held = nil; plan = nil }
        Feedback.tap()
    }

    private func keep(_ l: HomeLayout?) {
        guard let l else { return }
        // ones that are off for now go on the end, so they aren't forgotten
        Store.shared.change { p in let off = HomeLayout(p.extHome).keeping { !l.all.contains($0) }; p.extHome = l.saved + off.saved }
        Launcher.shared.rebuild()
    }

    private func nudge(_ id: String, _ by: Int) {
        let l = Extra.home
        guard let r = l.rows.firstIndex(where: { $0.contains(id) }) else { return }
        keep(l.dropping(id, x: 0, y: by < 0 ? Double(r) - 0.9 : Double(r) + (l.rows[r].count == 2 ? 0.9 : 0.9)))
    }
}

/// Takes the mouse itself, as the cards move about while you're holding one.
private struct Grab: NSViewRepresentable {
    let moved: (CGPoint, CGPoint) -> Void, dropped: () -> Void
    func makeNSView(context: Context) -> Pad { Pad() }
    func updateNSView(_ v: Pad, context: Context) { v.moved = moved; v.dropped = dropped }

    final class Pad: NSView {
        var moved: (CGPoint, CGPoint) -> Void = { _, _ in }, dropped: () -> Void = {}
        private var start = CGPoint.zero
        override var isFlipped: Bool { true }
        override var mouseDownCanMoveWindow: Bool { false }
        override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
        override func isAccessibilityElement() -> Bool { false }
        override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }
        override func mouseDown(with e: NSEvent) { start = convert(e.locationInWindow, from: nil) }
        override func mouseDragged(with e: NSEvent) { moved(start, convert(e.locationInWindow, from: nil)) }
        override func mouseUp(with e: NSEvent) { dropped() }
    }
}

// MARK: settings

struct PlaceChip: View {
    let e: Extra, at: Extra.Place
    var body: some View {
        let on = e.shows(at)
        Button { withAnimation(Motion.snap) { e.show(at, !on); if !on { e.fresh() } }; Feedback.tap() } label: {
            HStack(spacing: 5) { Icon(on ? .tick : .plus, 11); Text(at.name) }
                .font(.system(size: 11.5, weight: .semibold)).foregroundStyle(on ? Theme.text : Theme.dim)
                .padding(.leading, 8).padding(.trailing, 11).frame(height: 26).background(Theme.over(on ? 0.16 : 0.06), in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain).accessibilityLabel("\(e.name) in the \(at.name)").accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct ExtensionsPage: View {
    @State private var city = Store.shared.prefs.city

    var body: some View {
        Page(title: "extensions", sub: "small live panels. add one, then choose where it shows.") {
            VStack(alignment: .leading, spacing: 8) {
                if !Extra.home.rows.isEmpty {
                    Text("on your launcher. drag to put two on one line, or give one its own.").font(.system(size: 12, weight: .medium)).foregroundStyle(Theme.dim)
                    Arranger(width: 700, s: 1).padding(.bottom, 14)
                }
                ForEach(Extra.ours) { row($0) }
                StoreExtensions()
            }
            .frame(width: 700)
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
                        ForEach(e.places, id: \.self) { PlaceChip(e: e, at: $0) }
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

    private func save() {
        let c = String(city.trimmingCharacters(in: .whitespaces).prefix(80))
        Store.shared.change { $0.city = c }
        Sky.shared.forget()
        Sky.shared.fresh(force: true)
    }
}
