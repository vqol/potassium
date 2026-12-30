import CWindows
import Foundation
import PotassiumCore

enum Home {
    /// Set by --try, which draws pictures of itself instead of opening.
    static var testing = false
    static let folder: URL = {
        let f = testing ? FileManager.default.temporaryDirectory.appendingPathComponent("potassium-try-\(UUID().uuidString)")
            : URL(fileURLWithPath: ProcessInfo.processInfo.environment["APPDATA"] ?? NSHomeDirectory()).appendingPathComponent("Potassium")
        try? FileManager.default.createDirectory(at: f, withIntermediateDirectories: true)
        return f
    }()
}

struct Settings: Codable, Equatable {
    var shortcut = 0
    var clipboard = false
    var rates = true
    var welcomed = false

    static let shortcuts: [Combo] = [Combo(key: Key.space, mods: 4), Combo(key: Key.space, mods: 1), Combo(key: Key.space, mods: 6), Combo(key: Key.space, mods: 5)]

    init() {}
    /// Anything missing, from an older version, is left as it comes.
    init(from d: Decoder) throws {
        let c = try d.container(keyedBy: CodingKeys.self)
        shortcut = min(max(0, (try? c.decode(Int.self, forKey: .shortcut)) ?? 0), Self.shortcuts.count - 1)
        clipboard = (try? c.decode(Bool.self, forKey: .clipboard)) ?? false
        rates = (try? c.decode(Bool.self, forKey: .rates)) ?? true
        welcomed = (try? c.decode(Bool.self, forKey: .welcomed)) ?? false
    }
}

final class Store {
    static let shared = Store()
    private let file = Home.folder.appendingPathComponent("settings.json")
    private(set) var settings = Settings()
    private init() { if let d = try? Data(contentsOf: file), let s = try? JSONDecoder().decode(Settings.self, from: d) { settings = s } }
    func change(_ f: (inout Settings) -> Void) {
        f(&settings)
        try? JSONEncoder().encode(settings).write(to: file, options: .atomic)
    }

    /// The one that was picked, or the first that nothing else has taken. Nil when they're all gone.
    @discardableResult func takeShortcut() -> Combo? {
        let all = Settings.shortcuts, mine = all[settings.shortcut]
        for c in [mine] + all.filter({ $0 != mine }) where pw_hotkey(c.mods, c.key) != 0 { inUse = c; return c }
        inUse = nil
        return nil
    }
    private(set) var inUse: Combo?
}

/// Exchange rates from the european central bank. Fetched only when you type a currency sum,
/// at most twice a day, and nothing about the sum is sent.
final class Rates {
    static let shared = Rates()
    private struct Saved: Codable { var at: Date; var rates: [String: Double] }
    private let file = Home.folder.appendingPathComponent("rates.json")
    private var saved: Saved?
    private var loading = false, failedAt = Date.distantPast
    private init() { if let d = try? Data(contentsOf: file) { saved = try? JSONDecoder().decode(Saved.self, from: d) } }

    var current: [String: Double] { Store.shared.settings.rates ? saved?.rates ?? [:] : [:] }

    func refreshIfOld(_ done: @escaping () -> Void) {
        guard Store.shared.settings.rates, !Home.testing, !loading, Date().timeIntervalSince(failedAt) > 30, Date().timeIntervalSince(saved?.at ?? .distantPast) > 43200 else { return }
        loading = true
        Win.away {
            var rates = ["EUR": 1.0]
            if let d = Win.fetch("www.ecb.europa.eu", "/stats/eurofxref/eurofxref-daily.xml") {
                for m in String(decoding: d, as: UTF8.self).matches(of: /currency='([A-Z]{3})' rate='([0-9.]+)'/) { rates[String(m.1)] = Double(String(m.2)) }
            }
            let got = rates
            Win.main { [self] in
                loading = false
                guard got.count > 10 else { failedAt = Date(); return }
                let fresh = Saved(at: Date(), rates: got)
                saved = fresh
                try? JSONEncoder().encode(fresh).write(to: file, options: .atomic)
                done()
            }
        }
    }
    func forget() { saved = nil; try? FileManager.default.removeItem(at: file) }
}

/// Text you copy. Off until you turn it on, and kept only until potassium quits.
final class Clips {
    static let shared = Clips()
    private(set) var all: [String] = []
    private var skipping: String?
    func skip(_ s: String) { skipping = s }
    func changed() {
        guard Store.shared.settings.clipboard, pw_clipboard_private() == 0, let t = Clip.text else { return }
        defer { skipping = nil }
        if t != skipping { add(t) }
    }
    func add(_ t: String) {
        guard t.utf8.count < 200_000, !t.allSatisfy(\.isWhitespace) else { return }
        all.removeAll { $0 == t }
        all.insert(t, at: 0)
        if all.count > 300 { all.removeLast() }
    }
    func remove(_ t: String) { all.removeAll { $0 == t } }
    func clear() { all = [] }
}

final class Timers {
    static let shared = Timers()
    struct Entry { let id: Int, label: String, ends: Date }
    private(set) var all: [Entry] = []
    private var made = 0
    func add(_ seconds: Double, _ label: String) {
        made += 1
        all.append(.init(id: made, label: label.isEmpty ? "timer" : label, ends: Date().addingTimeInterval(seconds)))
        all.sort { $0.ends < $1.ends }
        Beat.set()
    }
    func remove(_ id: Int) { all.removeAll { $0.id == id }; Beat.set() }
    func clear() { all = []; Beat.set() }
    func check() {
        for t in all where t.ends <= Date() {
            all.removeAll { $0.id == t.id }
            pw_beep()
            Win.notify(t.label == "timer" ? "time's up" : t.label, t.label == "timer" ? "your timer is done" : "time's up")
        }
    }
    static func left(_ d: Date) -> String {
        let n = max(0, Int(d.timeIntervalSinceNow.rounded(.up)))
        return n >= 3600 ? String(format: "%d:%02d:%02d", n / 3600, n % 3600 / 60, n % 60) : String(format: "%d:%02d", n / 60, n % 60)
    }
}

enum Awake {
    private(set) static var on = false
    /// Nil until you switch it off.
    private(set) static var ends: Date?
    static func start(_ seconds: Double? = nil) { on = true; ends = seconds.map { Date().addingTimeInterval($0) }; pw_awake(1); Beat.set() }
    static func stop() { on = false; ends = nil; pw_awake(0); Beat.set() }
    static func check() { if let e = ends, e <= Date() { stop(); HUD.show("your pc can sleep again") } }
}

/// The one timer there is. It only runs when something needs it, so an idle potassium does nothing at all.
enum Beat {
    static func set() {
        guard !Home.testing else { return }
        if pw_visible() != 0 { return pw_timer(500) }
        guard let next = ([Timers.shared.all.first?.ends, Awake.ends].compactMap { $0 }).min() else { return pw_timer(0) }
        // windows can sleep through it, so look again at least once a minute
        pw_timer(Int32(max(50, min(60, next.timeIntervalSinceNow) * 1000)))
    }
    static func went() {
        Timers.shared.check()
        Awake.check()
        if pw_visible() != 0 { Launcher.shared.beat() }
        set()
    }
}
