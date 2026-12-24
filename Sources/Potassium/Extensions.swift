import AppKit
import Observation
import PotassiumCore
import SwiftUI

/// Extras you add yourself. Until you do, none of their code runs.
enum Ext: String, CaseIterable {
    case weather, claude, batteries

    @MainActor var on: Bool { Store.shared.prefs.extensions.contains(rawValue) }
    @MainActor static func any(_ e: [Ext]) -> Bool { e.contains(where: \.on) }

    @MainActor func set(_ on: Bool) {
        Store.shared.change { p in p.extensions.removeAll { $0 == rawValue }; if on { p.extensions.append(rawValue) } }
        if on { fresh() } else {
            switch self {
            case .weather: Sky.shared.forget()
            case .claude: ClaudeUsage.shared.forget()
            case .batteries: Charges.shared.forget()
            }
        }
        if !Self.any(Self.allCases), Notch.shared.model.page == .glance { Notch.shared.model.page = .home }
    }

    /// Looks again if what we have is old. Only called when something is about to show it.
    @MainActor private func fresh() {
        switch self {
        case .weather: Sky.shared.fresh()
        case .claude: ClaudeUsage.shared.fresh()
        case .batteries: Charges.shared.fresh()
        }
    }
    @MainActor static func freshen() { for e in allCases where e.on { e.fresh() } }
}

// MARK: weather

@MainActor @Observable final class Sky {
    static let shared = Sky()
    private(set) var now: Forecast?
    private(set) var problem: String?
    private(set) var looking = false
    @ObservationIgnored private var at = Date.distantPast
    @ObservationIgnored private var place: (name: String, lat: Double, lon: Double)?

    var line: String { now?.line(Date()) { $0.formatted(date: .omitted, time: .shortened) } ?? problem ?? (looking ? "looking…" : "") }

    func forget() { now = nil; problem = nil; at = .distantPast; place = nil }

    func fresh(force: Bool = false) {
        let city = Store.shared.prefs.city.trimmingCharacters(in: .whitespaces)
        guard !city.isEmpty else { now = nil; problem = "add your city in settings"; return }
        guard !looking, force || Date().timeIntervalSince(at) > 1800 else { return }
        looking = true
        Task {
            defer { looking = false }
            do {
                if place?.name != city {
                    struct Found: Decodable { struct Place: Decodable { let latitude: Double, longitude: Double }; let results: [Place]? }
                    let d = try await get("https://geocoding-api.open-meteo.com/v1/search", ["name": city, "count": "1"])
                    guard let p = try JSONDecoder().decode(Found.self, from: d).results?.first else { now = nil; problem = "couldn’t find \(city)"; return }
                    place = (city, p.latitude, p.longitude)
                }
                guard let place else { return }
                let d = try await get("https://api.open-meteo.com/v1/forecast", [
                    "latitude": String(format: "%.2f", place.lat), "longitude": String(format: "%.2f", place.lon), "timeformat": "unixtime", "timezone": "auto", "forecast_days": "2",
                    "current": "temperature_2m,weather_code,is_day", "hourly": "temperature_2m,precipitation_probability,weather_code", "daily": "temperature_2m_max,temperature_2m_min,sunset",
                    "temperature_unit": Locale.current.measurementSystem == .us ? "fahrenheit" : "celsius"])
                guard Ext.weather.on else { return }
                if let f = Forecast(d) { now = f; problem = nil; at = Date() } else { problem = "no forecast right now" }
            } catch { if now == nil { problem = "couldn’t reach the forecast" } }
        }
    }

    private func get(_ base: String, _ items: [String: String]) async throws -> Data {
        var u = URLComponents(string: base)!
        u.queryItems = items.sorted { $0.key < $1.key }.map { URLQueryItem(name: $0.key, value: $0.value) }
        var r = URLRequest(url: u.url!, timeoutInterval: 30)
        r.setValue("Potassium", forHTTPHeaderField: "User-Agent")
        let (d, reply) = try await URLSession(configuration: .ephemeral).data(for: r)
        guard (reply as? HTTPURLResponse)?.statusCode == 200, d.count < 1_000_000 else { throw URLError(.badServerResponse) }
        return d
    }

    #if DEBUG
    func pretend() {
        let t = (Date().timeIntervalSince1970 / 3600).rounded(.down) * 3600
        let hours = (1...12).map { t + Double($0) * 3600 }
        let j: [String: Any] = ["current": ["temperature_2m": 4, "weather_code": 3, "is_day": 1], "hourly": ["time": hours, "temperature_2m": [4, 5, 5, 4, 3, 3, 2, 2, 1, 1, 1, 0], "precipitation_probability": [10, 20, 70, 80, 60, 20, 0, 0, 0, 0, 0, 0], "weather_code": [3, 3, 61, 61, 61, 3, 2, 1, 0, 0, 0, 0]],
                                "daily": ["temperature_2m_max": [6], "temperature_2m_min": [-1], "sunset": [t + 7200]]]
        now = (try? JSONSerialization.data(withJSONObject: j)).flatMap(Forecast.init)
        at = Date()
    }
    #endif
}

// MARK: claude usage

@MainActor @Observable final class ClaudeUsage {
    static let shared = ClaudeUsage()
    private(set) var totals: ClaudeTotals?
    private(set) var missing = false
    @ObservationIgnored private var at = Date.distantPast
    @ObservationIgnored private var reader: Reader?
    @ObservationIgnored private var busy = false

    /// Remembers how far it got in each log, so only the first look is a long one.
    actor Reader {
        private var places: [String: UInt64] = [:]
        private var replies: [String: ClaudeReply] = [:]

        func read(_ folder: URL) -> ClaudeTotals? {
            guard let all = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.contentModificationDateKey], options: .skipsHiddenFiles) else { return nil }
            let old = Date().addingTimeInterval(-7 * 86400)
            while let u = all.nextObject() as? URL {
                guard u.pathExtension == "jsonl", let m = try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate, m > old else { continue }
                follow(u, old)
            }
            replies = replies.filter { $0.value.at > old }
            return ClaudeTotals(replies.values, now: Date())
        }

        private func follow(_ u: URL, _ old: Date) {
            guard let f = try? FileHandle(forReadingFrom: u) else { return }
            defer { try? f.close() }
            var place = places[u.path] ?? 0
            if let end = try? f.seekToEnd(), end < place { place = 0 }
            try? f.seek(toOffset: place)
            var rest = Data()
            while true {
                let more = autoreleasepool { () -> Bool in
                    guard let chunk = try? f.read(upToCount: 1 << 20), !chunk.isEmpty else { return false }
                    rest.append(chunk)
                    var from = rest.startIndex
                    while let end = rest[from...].firstIndex(of: 10) {
                        if let r = ClaudeReply(line: rest[from..<end]), r.at > old, r.tokens >= replies[r.id]?.tokens ?? 0 { replies[r.id] = r }
                        place += UInt64(end - from + 1)
                        from = end + 1
                    }
                    rest = Data(rest[from...])
                    return true
                }
                if !more { break }
            }
            places[u.path] = place
        }
    }

    func forget() { totals = nil; reader = nil; at = .distantPast }

    func fresh() {
        guard !busy, Date().timeIntervalSince(at) > 60 else { return }
        let folder = FileManager.default.homeDirectoryForCurrentUser.appending(path: ".claude/projects")
        missing = !FileManager.default.fileExists(atPath: folder.path)
        guard !missing else { return }
        busy = true
        let r = reader ?? Reader()
        reader = r
        Task(priority: .utility) {
            let t = await r.read(folder)
            busy = false
            guard Ext.claude.on else { return }
            totals = t
            at = Date()
        }
    }
}

// MARK: battery rings

@MainActor @Observable final class Charges {
    static let shared = Charges()
    struct One: Identifiable, Equatable { let name: String, level: Int, charging: Bool; var id: String { name } }
    private(set) var all: [One] = []
    private(set) var looking = false
    @ObservationIgnored private var at = Date.distantPast

    func forget() { all = []; at = .distantPast }

    func fresh() {
        let mac = Stats.readBattery().map { One(name: "mac", level: Int(($0.level * 100).rounded()), charging: $0.charging) }
        all = [mac].compactMap { $0 } + all.filter { $0.name != "mac" }
        guard Date().timeIntervalSince(at) > 120 else { return }
        at = Date()
        Task {
            looking = all.count < 2
            let found = await Batteries.read()
            looking = false
            guard Ext.batteries.on else { return }
            all = [mac].compactMap { $0 } + found.map { One(name: $0.name.lowercased(), level: $0.level, charging: false) }
        }
    }
}

struct Rings: View {
    var size = 40.0, limit = 3
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            ForEach(Charges.shared.all.prefix(limit)) { c in
                VStack(spacing: 5) {
                    Circle().stroke(.white.opacity(0.2), lineWidth: 4)
                        .overlay(Circle().trim(from: 0, to: Double(c.level) / 100).stroke(c.level <= 20 && !c.charging ? Theme.danger : c.name == "mac" && !c.charging ? .white : Theme.dot, style: .init(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90)))
                        .overlay(Text("\(c.level)").font(.system(size: size * 0.3, weight: .semibold)).monospacedDigit())
                        .frame(width: size, height: size)
                    Text(c.name).font(.system(size: 10.5)).foregroundStyle(.white.opacity(0.75)).lineLimit(1).truncationMode(.middle).frame(maxWidth: size + 18)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel("\(c.name) \(c.level) percent")
            }
            if Charges.shared.looking { VStack(spacing: 6) { Bone(width: size, height: size, radius: size / 2); Bone(width: size * 0.7, height: 8) } }
        }
    }
}

// MARK: the notch page

/// Whatever you've added, side by side.
struct GlancePage: View {
    var body: some View {
        HStack(spacing: 10) {
            if Ext.weather.on { card { weather } }
            if Ext.claude.on { card { claude } }
            if Ext.batteries.on { card { if Charges.shared.all.isEmpty, !Charges.shared.looking { note("no batteries found") } else { Rings(size: 46) } } }
        }
        .frame(height: 122)
        .onAppear { Ext.freshen() }
    }

    private func card(@ViewBuilder _ inside: () -> some View) -> some View {
        inside().padding(.horizontal, 14).frame(maxWidth: .infinity, maxHeight: .infinity).background(Theme.over(0.07), in: .rect(cornerRadius: 20, style: .continuous))
    }
    private func note(_ s: String) -> some View { Text(s).font(.system(size: 12.5)).foregroundStyle(Theme.dim).multilineTextAlignment(.center) }

    @ViewBuilder private var weather: some View {
        if let f = Sky.shared.now {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: Forecast.symbol(f.code, day: f.day)).font(.system(size: 22)).frame(width: 30)
                    Text("\(f.temp)°").font(.system(size: 26, weight: .semibold))
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Sky.shared.line).font(.system(size: 12, weight: .medium)).minimumScaleFactor(0.8)
                        if let h = f.high, let l = f.low { Text("\(h)° to \(l)°").font(.system(size: 11.5)).foregroundStyle(Theme.dim) }
                    }
                    .lineLimit(1)
                }
                HStack(spacing: 0) {
                    ForEach(f.next(Date(), 5), id: \.at) { h in
                        VStack(spacing: 4) {
                            Text(h.at.formatted(.dateTime.hour())).foregroundStyle(Theme.faint)
                            Image(systemName: Forecast.symbol(h.code, day: true)).frame(height: 12)
                            Text("\(h.temp)°")
                        }
                        .font(.system(size: 10.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity)
                    }
                }
            }
        } else if Sky.shared.looking {
            VStack(alignment: .leading, spacing: 14) { HStack(spacing: 10) { Bone(width: 44, height: 30, radius: 10); BoneLines(widths: [0.9, 0.6], height: 10, gap: 7) }; Bone(height: 34, radius: 10) }
        } else { note(Sky.shared.line) }
    }

    @ViewBuilder private var claude: some View {
        if let t = ClaudeUsage.shared.totals {
            VStack(alignment: .leading, spacing: 9) {
                HStack(alignment: .top) {
                    number(t.fiveHours, "last 5 hours"); Spacer(minLength: 4); number(t.today, "today"); Spacer(minLength: 4); number(t.week, "7 days")
                }
                ForEach(t.projects.prefix(2), id: \.name) { p in
                    HStack(spacing: 8) {
                        Text(p.name).lineLimit(1).truncationMode(.middle).frame(maxWidth: .infinity, alignment: .leading)
                        Capsule().fill(Theme.over(0.15)).overlay(alignment: .leading) { Capsule().fill(Theme.accent).frame(width: 60 * Double(p.tokens) / Double(max(1, t.projects[0].tokens))) }.frame(width: 60, height: 4)
                    }
                    .font(.system(size: 11)).foregroundStyle(Theme.dim)
                }
            }
            .help("tokens in claude code on this mac, without the ones reread from the cache")
        } else if ClaudeUsage.shared.missing { note("claude code isn’t on this mac") } else {
            VStack(alignment: .leading, spacing: 14) { HStack { Bone(width: 44, height: 30, radius: 8); Spacer(); Bone(width: 44, height: 30, radius: 8); Spacer(); Bone(width: 44, height: 30, radius: 8) }; BoneLines(widths: [1, 0.8], height: 9, gap: 9) }
        }
    }

    private func number(_ n: Int, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 1) { Text(ClaudeTotals.short(n)).font(.system(size: 18, weight: .semibold)).monospacedDigit(); Text(name).font(.system(size: 10.5)).foregroundStyle(Theme.dim) }.lineLimit(1)
    }
}

// MARK: the settings page

struct ExtensionsPage: View {
    @State private var set = 0
    @State private var city = Store.shared.prefs.city
    private struct Card1 { let glyph: Glyph, name: String, sub: String, sets: Set<Int>; var ext: Ext?; var path: WritableKeyPath<Prefs, Bool>?; var inside = false; var lock: LockWidget? }
    // starter sets: 1 everyday, 2 coding, 3 work, 4 looking after your mac
    private let all: [Card1] = [
        .init(glyph: .sun, name: "weather", sub: "hourly and rain", sets: [1], ext: .weather, lock: .weather), .init(glyph: .gauge, name: "claude usage", sub: "tokens by project", sets: [2], ext: .claude, lock: .claude), .init(glyph: .bolt, name: "battery rings", sub: "mac and bluetooth", sets: [1, 4], ext: .batteries, lock: .batteries),
        .init(glyph: .calendar, name: "calendar", sub: "next event, join call", sets: [1, 3], path: \.notchCalendar, lock: .next), .init(glyph: .pulse, name: "system monitor", sub: "temps and memory", sets: [2, 4], inside: true, lock: .system), .init(glyph: .gauge, name: "chatgpt usage", sub: "codex limits", sets: [2]),
        .init(glyph: .term, name: "coding agents", sub: "live tasks, done alerts", sets: [2]), .init(glyph: .translate, name: "translate", sub: "any language", sets: [1, 3]), .init(glyph: .doc, name: "notes", sub: "search “notes”", sets: [1, 3], inside: true),
        .init(glyph: .camera, name: "capture", sub: "shots and recording", sets: [3]), .init(glyph: .sound, name: "sound mixer", sub: "volume per app", sets: [4]), .init(glyph: .tv, name: "displays", sub: "monitor brightness", sets: [4]),
        .init(glyph: .hammer, name: "app uninstaller", sub: "search “uninstall”", sets: [4], inside: true), .init(glyph: .moon, name: "focus", sub: "block on a timer", sets: [3]), .init(glyph: .shuffle, name: "media tools", sub: "compress and gif", sets: [3]),
        .init(glyph: .chip, name: "developer", sub: "brew, ports, github", sets: [2]), .init(glyph: .globe, name: "browser", sub: "tabs and history", sets: [1]), .init(glyph: .search, name: "spotify", sub: "search your library", sets: [1]),
    ]

    var body: some View {
        Page(title: "extensions", sub: "built by us. nothing runs until you add it.") {
            VStack(spacing: 8) {
                if Ext.weather.on {
                    Card(radius: 14) {
                        HStack(spacing: 10) {
                            Tile(glyph: .sun, size: 24)
                            Text("weather for").font(.system(size: 13, weight: .medium))
                            TextField("your city", text: $city).textFieldStyle(.plain).font(.system(size: 13)).onSubmit(save)
                            Text(Sky.shared.now.map { "\($0.temp)°, \(Sky.shared.line)" } ?? Sky.shared.line).font(.system(size: 12)).foregroundStyle(Theme.faint).lineLimit(1)
                            Pill("save", height: 26, save).disabled(city.trimmingCharacters(in: .whitespaces) == Store.shared.prefs.city)
                        }
                        .padding(.horizontal, 12).frame(height: 46)
                    }
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(all.filter { set == 0 || $0.sets.contains(set) }, id: \.name) { e in
                        let ready = e.ext != nil || e.path != nil || e.inside
                        Card(radius: 14) {
                            HStack(spacing: 10) {
                                Tile(glyph: e.glyph, size: 30)
                                VStack(alignment: .leading, spacing: 3) { Text(e.name).font(.system(size: 13, weight: .semibold)); Text(e.sub).font(.system(size: 11.5)).foregroundStyle(Theme.faint); if let w = e.lock { LockChip(widget: w, name: e.name).padding(.top, 3) } }.lineLimit(1)
                                Spacer(minLength: 0)
                                if let x = e.ext { button(x.on, e.name) { x.set(!x.on) } }
                                else if let p = e.path { button(Store.shared.prefs[keyPath: p], e.name) { Store.shared.change { $0[keyPath: p].toggle() } } }
                                else if e.inside { Text("built in").font(.system(size: 12, weight: .semibold)).foregroundStyle(Theme.faint) }
                                else { Soon() }
                            }
                            .padding(.horizontal, 12).frame(height: 92)
                        }
                        .opacity(ready ? 1 : 0.5)
                    }
                }
            }
        } right: { Tabs(names: ["all", "everyday", "coding", "work", "mac care"], pick: $set) }
        .onAppear { Ext.freshen() }
    }

    private func save() {
        let c = String(city.trimmingCharacters(in: .whitespaces).prefix(80))
        Store.shared.change { $0.city = c }
        Sky.shared.forget()
        Sky.shared.fresh(force: true)
    }

    @ViewBuilder private func button(_ on: Bool, _ name: String, _ act: @escaping () -> Void) -> some View {
        Button { withAnimation(Motion.snap) { act() }; Feedback.tap() } label: {
            Text(on ? "added" : "get").font(.system(size: 12, weight: .semibold)).foregroundStyle(on ? Theme.dot : Theme.text)
                .padding(.horizontal, on ? 2 : 16).frame(height: 26).background(on ? .clear : Theme.over(0.13), in: .capsule).contentShape(.capsule)
        }
        .buttonStyle(.plain).help(on ? "click to remove" : "").accessibilityLabel(on ? "remove \(name)" : "get \(name)")
    }
}
