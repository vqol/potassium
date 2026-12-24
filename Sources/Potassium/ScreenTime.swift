import AppKit
import Observation
import PotassiumCore
import SwiftUI

/// Counts the app you're using, on this Mac only. Not running at all until you turn it on.
@MainActor @Observable final class ScreenTime {
    static let shared = ScreenTime()
    private(set) var own = AppTime()
    private(set) var apple: AppTime?
    private(set) var appleSaidNo = false
    var week = false
    @ObservationIgnored private var app: String?
    @ObservationIgnored private var mark = Date()
    @ObservationIgnored private var paused = false
    @ObservationIgnored private var stretch = Date()      // since your last break
    @ObservationIgnored private var reminded = Date.distantPast
    @ObservationIgnored private var told: Set<String> = []
    @ObservationIgnored private var toldDay = ""
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var seen: [(NotificationCenter, NSObjectProtocol)] = []
    @ObservationIgnored private var loaded = false
    @ObservationIgnored private var ticks = 0
    @ObservationIgnored private let file = Home.folder.appending(path: "screen-time.json")
    static let away = 180.0

    var time: AppTime { Store.shared.prefs.timeApple ? apple ?? own : own }
    var today: AppTime.Day { time.days[AppTime.key(Date())] ?? .init() }
    var lastWeek: [(Date, AppTime.Day)] { (0..<7).reversed().compactMap { n in Calendar.current.date(byAdding: .day, value: -n, to: Date()).map { ($0, time.days[AppTime.key($0)] ?? .init()) } } }
    var list: [(id: String, time: Double)] {
        let d = week ? lastWeek.map(\.1) : [today]
        return d.reduce(into: [String: Double]()) { $0.merge($1.apps, uniquingKeysWith: +) }.map { ($0.key, $0.value) }.filter { $0.1 >= 30 }.sorted { $0.1 != $1.1 ? $0.1 > $1.1 : $0.0 < $1.0 }
    }

    func load() {
        guard !loaded else { return }
        loaded = true
        if let d = try? Data(contentsOf: file), let t = try? JSONDecoder().decode(AppTime.self, from: d) { own = t }
    }

    func sync() {
        let on = Store.shared.prefs.screenTime
        if on, clock == nil {
            load()
            app = NSWorkspace.shared.frontmostApplication?.bundleIdentifier
            mark = Date()
            stretch = Date()
            let w = NSWorkspace.shared.notificationCenter, d = DistributedNotificationCenter.default()
            func on(_ c: NotificationCenter, _ n: Notification.Name, _ act: @escaping @MainActor (Notification) -> Void) { seen.append((c, c.addObserver(forName: n, object: nil, queue: .main) { n in MainActor.assumeIsolated { act(n) } })) }
            on(w, NSWorkspace.didActivateApplicationNotification) { n in
                let me = ScreenTime.shared
                me.count()
                me.app = (n.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication)?.bundleIdentifier
            }
            for n in [NSWorkspace.screensDidSleepNotification, NSWorkspace.willSleepNotification, NSWorkspace.sessionDidResignActiveNotification] { on(w, n) { _ in ScreenTime.shared.rest(true) } }
            for n in [NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] { on(w, n) { _ in ScreenTime.shared.rest(false) } }
            on(d, .init("com.apple.screenIsLocked")) { _ in ScreenTime.shared.rest(true) }
            on(d, .init("com.apple.screenIsUnlocked")) { _ in ScreenTime.shared.rest(false) }
            clock = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { _ in MainActor.assumeIsolated { ScreenTime.shared.tick() } }
            clock?.tolerance = 5
        } else if !on, clock != nil {
            count()
            save()
            clock?.invalidate()
            clock = nil
            seen.forEach { $0.0.removeObserver($0.1) }
            seen = []
        }
        if on, Store.shared.prefs.timeApple { readApple() } else { apple = nil; appleSaidNo = false }
    }

    private func rest(_ on: Bool) {
        if on { count(); save() } else if paused { mark = Date(); stretch = Date() }
        paused = on
    }

    /// Adds the time since the last look, minus any you spent away.
    private func count() {
        let now = Date(), idle = CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: CGEventType(rawValue: ~0)!)
        defer { mark = now }
        guard !paused else { return }
        if idle > Self.away { stretch = now }
        let end = idle > Self.away ? now.addingTimeInterval(-idle) : now
        // a long gap means the mac was asleep
        if let app, end > mark, end.timeIntervalSince(mark) < 120, app != "com.apple.loginwindow" { own.add(app, from: mark, to: end) }
    }

    private func tick() {
        count()
        ticks += 1
        if ticks % 6 == 0 { save(); if Store.shared.prefs.timeApple { readApple() } }
        if !paused { remind() }
        Launcher.shared.timeChanged()
    }

    func save() { own.trim(); if let d = try? JSONEncoder().encode(own) { try? d.write(to: file, options: .atomic); try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path) } }
    func quit() { if clock != nil { count(); save() } }
    func forget() { own = AppTime(); save(); Launcher.shared.timeChanged() }

    private func remind() {
        let p = Store.shared.prefs, day = AppTime.key(Date())
        if day != toldDay { toldDay = day; told = [] }
        // one at a time, so nothing talks over anything else
        for (id, m) in p.timeLimits where m > 0 && !told.contains(id) && (today.apps[id] ?? 0) >= Double(m) * 60 {
            told.insert(id)
            return say("\(Self.name(id)): that’s your \(Self.words(Double(m) * 60)) for today")
        }
        if p.timeDay > 0, !told.contains("day"), today.total >= Double(p.timeDay) * 3600 { told.insert("day"); return say("\(p.timeDay) hours on your mac today") }
        if p.timeBreak > 0, Date().timeIntervalSince(stretch) >= Double(p.timeBreak) * 60, Date().timeIntervalSince(reminded) >= Double(p.timeBreak) * 60 {
            reminded = Date()
            say("\(Self.words(Date().timeIntervalSince(stretch))) without a break. look away for a bit")
        }
    }
    private func say(_ s: String) { Feedback.done(); Pops.say(s) }

    private func readApple() {
        let path = URL.libraryDirectory.appending(path: "Application Support/Knowledge/knowledgeC.db").path, since = Calendar.current.startOfDay(for: Date().addingTimeInterval(-7 * 86400))
        DispatchQueue.global(qos: .utility).async {
            let t = AppTime.apple(path, since: since)
            // an empty record is no better than none
            let ok = t?.days.isEmpty == false
            DispatchQueue.main.async { MainActor.assumeIsolated { let s = ScreenTime.shared; s.apple = ok ? t : nil; s.appleSaidNo = !ok; Launcher.shared.timeChanged() } }
        }
    }

    static func words(_ s: Double) -> String { let m = Int(s / 60); return m < 1 ? "under a minute" : m < 60 ? "\(m) min" : m % 60 == 0 ? "\(m / 60) \(m == 60 ? "hour" : "hours")" : "\(m / 60) h \(m % 60) min" }
    static func path(_ id: String) -> String? { NSWorkspace.shared.urlForApplication(withBundleIdentifier: id)?.path }
    static func name(_ id: String) -> String { path(id).map { ((FileManager.default.displayName(atPath: $0)) as NSString).deletingPathExtension.lowercased() } ?? id.split(separator: ".").last.map { $0.lowercased() } ?? id }
    static func openApple() { NSWorkspace.outside?.open(URL(string: "x-apple.systempreferences:com.apple.Screen-Time-Settings.extension")!) }
    static func openDisk() { NSWorkspace.outside?.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")!) }

    #if DEBUG
    func pretend() {
        own = AppTime()
        let c = Calendar.current, start = c.startOfDay(for: Date()), ids = ["com.google.Chrome", "com.spotify.client", "com.apple.Safari", "com.apple.finder"]
        for d in 0..<7 { for h in 9..<(d == 0 ? 16 : 20) { let t = start.addingTimeInterval(Double(-d * 86400 + h * 3600)); own.add(ids[(h + d) % 4], from: t, to: t.addingTimeInterval(Double(600 + (h * 731 + d * 397) % 2900))) } }
        loaded = true
    }
    #endif
}

/// Today by the hour, or the week by the day.
struct TimeChart: View {
    let m: Metrics
    private var st: ScreenTime { .shared }

    var body: some View {
        let week = st.week, days = st.lastWeek, values = week ? days.map(\.1.total) : st.today.hours, top = week ? max(values.max() ?? 0, 3600) : 3600
        VStack(alignment: .leading, spacing: 10 * m.s) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(ScreenTime.words(week ? values.reduce(0, +) / Double(max(values.filter { $0 > 0 }.count, 1)) : st.today.total)).font(.system(size: 26 * m.s, weight: .semibold)).monospacedDigit().contentTransition(.numericText())
                    Text(week ? "a day, on average" : Store.shared.prefs.timeApple && st.apple != nil ? "today, from apple’s screen time" : "today").font(.system(size: 12 * m.s, weight: .medium)).foregroundStyle(Theme.dim)
                }
                Spacer()
                Tabs(names: ["today", "week"], pick: Binding(get: { st.week ? 1 : 0 }, set: { v in st.week = v == 1; Launcher.shared.timeChanged() }))
            }
            HStack(alignment: .bottom, spacing: (week ? 10 : 3) * m.s) {
                ForEach(values.indices, id: \.self) { i in
                    let now = week ? i == values.count - 1 : i == Calendar.current.component(.hour, from: Date())
                    VStack(spacing: 5 * m.s) {
                        RoundedRectangle(cornerRadius: (week ? 6 : 3) * m.s, style: .continuous).fill(values[i] > 0 ? AnyShapeStyle(now ? Theme.text : Theme.text.opacity(0.42)) : AnyShapeStyle(Theme.over(0.06)))
                            .frame(height: max(3, 62 * m.s * min(values[i] / top, 1))).frame(height: 62 * m.s, alignment: .bottom)
                        Text(week ? days[i].0.formatted(.dateTime.weekday(.abbreviated)).lowercased() : i % 6 == 0 ? String(format: "%02d", i) : " ").font(.system(size: 9.5 * m.s, weight: .medium)).foregroundStyle(now ? Theme.dim : Theme.faint).fixedSize().frame(maxWidth: .infinity)
                    }
                    .help(ScreenTime.words(values[i])).accessibilityElement().accessibilityLabel(week ? days[i].0.formatted(.dateTime.weekday(.wide)) : "\(i) o’clock").accessibilityValue(ScreenTime.words(values[i]))
                }
            }
            .animation(Motion.snap, value: week)
        }
        .padding(.horizontal, 16 * m.s).padding(.vertical, 13 * m.s)
        .background(Theme.over(0.035), in: .rect(cornerRadius: 16 * m.s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16 * m.s, style: .continuous).strokeBorder(Theme.over(0.07)))
    }
}
