import AppKit
import EventKit
import IOKit.ps
import Observation

/// Battery and charger, told by macOS when they change.
@MainActor @Observable final class Power {
    static let shared = Power()
    private(set) var battery: (level: Double, charging: Bool, plugged: Bool)?
    /// True for a few seconds after you plug in.
    private(set) var justPlugged = false
    @ObservationIgnored private var source: CFRunLoopSource?
    @ObservationIgnored private var hide: DispatchWorkItem?

    func start() {
        guard source == nil else { return }
        battery = Stats.readBattery()
        source = IOPSNotificationCreateRunLoopSource({ _ in MainActor.assumeIsolated { Power.shared.changed() } }, nil)?.takeRetainedValue()
        if let source { CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes) }
    }

    func stop() {
        if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
        source = nil
        hide?.cancel()
        justPlugged = false
    }

    private func changed() {
        let was = battery?.plugged
        battery = Stats.readBattery()
        if was == false, battery?.plugged == true { flash() }
        if battery?.plugged == false { justPlugged = false; Notch.shared.settle() }
    }

    func flash() {
        hide?.cancel()
        justPlugged = true
        Notch.shared.settle()
        let w = DispatchWorkItem { Power.shared.justPlugged = false; Notch.shared.settle() }
        hide = w
        DispatchQueue.main.asyncAfter(deadline: .now() + 4, execute: w)
    }
}

@MainActor @Observable final class Timers {
    static let shared = Timers()
    struct Running: Identifiable { var id = UUID(); let label: String; let end: Date; let length: Double }
    private(set) var all: [Running] = []
    @ObservationIgnored private var clocks: [UUID: Timer] = [:]
    var next: Running? { all.min { $0.end < $1.end } }

    func add(_ seconds: Double, _ label: String) {
        let r = Running(label: label, end: Date().addingTimeInterval(seconds), length: seconds)
        all.append(r)
        wind(r)
        Notch.shared.settle()
    }

    /// The same timer, with longer to go.
    func more(_ id: UUID, _ seconds: Double) {
        guard let i = all.firstIndex(where: { $0.id == id }) else { return }
        all[i] = Running(id: id, label: all[i].label, end: all[i].end.addingTimeInterval(seconds), length: all[i].length + seconds)
        wind(all[i])
        Notch.shared.settle()
    }

    private func wind(_ r: Running) {
        clocks[r.id]?.invalidate()
        clocks[r.id] = Timer.scheduledTimer(withTimeInterval: max(0, r.end.timeIntervalSinceNow), repeats: false) { _ in
            MainActor.assumeIsolated {
                Timers.shared.remove(r.id)
                NSSound(named: "Glass")?.play()
                Pops.say("\(r.label): time's up")
                Feedback.done()
            }
        }
    }

    func remove(_ id: UUID) {
        clocks.removeValue(forKey: id)?.invalidate()
        all.removeAll { $0.id == id }
        Notch.shared.settle()
    }
}

/// Your next event, from the calendars already on this Mac. Read only.
@MainActor @Observable final class Agenda {
    static let shared = Agenda()
    struct Next: Equatable { let title: String; let start: Date; let end: Date; let call: URL? }
    private(set) var next: Next?
    private(set) var access = EKEventStore.authorizationStatus(for: .event)
    @ObservationIgnored private var store: EKEventStore?

    func ask() {
        if access == .notDetermined {
            let s = EKEventStore()
            store = s
            NSApp.activate(ignoringOtherApps: true)
            s.requestFullAccessToEvents { _, _ in DispatchQueue.main.async { Agenda.shared.read() } }
        } else {
            NSWorkspace.outside?.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
        }
    }

    func read() {
        access = EKEventStore.authorizationStatus(for: .event)
        guard access == .fullAccess, Store.shared.prefs.notchCalendar else { next = nil; return }
        let s = store ?? EKEventStore()
        store = s
        let now = Date()
        let found = s.events(matching: s.predicateForEvents(withStart: now, end: now.addingTimeInterval(7 * 86400), calendars: nil))
            .filter { !$0.isAllDay && $0.endDate > now && $0.status != .canceled }.min { $0.startDate < $1.startDate }
        next = found.map { Next(title: $0.title ?? "event", start: $0.startDate, end: $0.endDate, call: Self.call(in: $0)) }
    }

    /// Only links to call services count, as an invitation can contain any link.
    private static func call(in e: EKEvent) -> URL? {
        let text = [e.url?.absoluteString, e.location, e.notes].compactMap { $0 }.joined(separator: "\n")
        let found = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
        let hosts = ["zoom.us", "meet.google.com", "teams.microsoft.com", "teams.live.com", "webex.com", "facetime.apple.com", "whereby.com"]
        return found?.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap(\.url)
            .first { u in u.scheme == "https" && hosts.contains { u.host() == $0 || u.host()?.hasSuffix("." + $0) == true } }
    }
}

/// Files parked in the notch until you need them. They stay where they are on disk.
@MainActor @Observable final class Shelf {
    static let shared = Shelf()
    private(set) var files: [URL] = []

    func add(_ new: [URL]) { for u in new where !files.contains(u) { files.append(u) }; Feedback.done() }
    /// A finished download. It has already made its own noise.
    func land(_ u: URL) { if !files.contains(u) { files.insert(u, at: 0) } }
    func remove(_ u: URL) { files.removeAll { $0 == u } }
    func clear() { files = [] }
    func tidy() { files.removeAll { !FileManager.default.fileExists(atPath: $0.path) } }

    func airdrop() {
        tidy()
        guard !files.isEmpty else { return Pops.say("drop a file here first", bad: true) }
        guard let s = NSSharingService(named: .sendViaAirDrop), s.canPerform(withItems: files) else { return Pops.say("airdrop isn’t available", bad: true) }
        NSApp.activate(ignoringOtherApps: true)
        s.perform(withItems: files)
    }
}
