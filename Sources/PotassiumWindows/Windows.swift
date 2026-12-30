import CWindows
import Foundation

/// Swift's side of what windows can do. Everything here is for the main thread unless it says otherwise.
enum Win {
    static func with<R>(_ s: String, _ f: (PWText) -> R) -> R {
        // a zero in the middle would cut it short
        let units = s.utf16.filter { $0 != 0 } + [0]
        return units.withUnsafeBufferPointer { f($0.baseAddress!) }
    }
    static func string(_ p: PWText?) -> String { p.map { String(decodingCString: $0, as: UTF16.self) } ?? "" }

    private final class Job { let run: () -> Void; init(_ r: @escaping () -> Void) { run = r } }
    /// From any thread. The main one runs a windows message loop, which dispatch knows nothing about.
    static func main(_ run: @escaping () -> Void) {
        pw_post({ Unmanaged<Job>.fromOpaque($0!).takeRetainedValue().run() }, Unmanaged.passRetained(Job(run)).toOpaque())
    }
    static func away(_ run: @escaping () -> Void) {
        Thread.detachNewThread { pw_com_begin(); run(); pw_com_end() }
    }

    @discardableResult static func open(_ what: String, _ arguments: String = "", hidden: Bool = false) -> Bool {
        with(what) { w in arguments.isEmpty ? pw_open(w, nil, hidden ? 1 : 0) : with(arguments) { pw_open(w, $0, hidden ? 1 : 0) } } != 0
    }
    @discardableResult static func open(_ u: URL) -> Bool { open(u.absoluteString) }

    /// Fills in the end of a web address with what was typed.
    static func search(_ base: String, _ text: String) {
        var ok = CharacterSet.urlQueryAllowed
        ok.remove(charactersIn: "&+=?#/")
        if let q = text.addingPercentEncoding(withAllowedCharacters: ok) { open(base + q) }
    }

    static func notify(_ title: String, _ body: String) { with(title) { t in with(body) { pw_notify(t, $0) } } }

    static var localIP: String? {
        var b = [CChar](repeating: 0, count: 64)
        return pw_local_ip(&b, 64) != 0 ? String(cString: b) : nil
    }

    /// From any thread, and it waits.
    static func fetch(_ host: String, _ path: String) -> Data? {
        var n: Int32 = 0
        guard let p = with(host, { h in with(path) { pw_fetch(h, $0, &n) } }) else { return nil }
        defer { pw_free(p) }
        return Data(bytes: p, count: Int(n))
    }

    struct Window { let title: String, exe: String, handle: UInt64 }
    static var windows: [Window] {
        final class Found { var all: [Window] = [] }
        let f = Found()
        pw_windows({ ctx, name, id, handle in
            Unmanaged<Found>.fromOpaque(ctx!).takeUnretainedValue().all.append(.init(title: Win.string(name), exe: Win.string(id), handle: handle))
        }, Unmanaged.passUnretained(f).toOpaque())
        return f.all
    }

    static var volume: Int? { let v = pw_volume(); return v < 0 ? nil : Int(v) }
    static var isMuted: Bool? { let m = pw_muted(); return m < 0 ? nil : m == 1 }
}

enum Clip {
    static var text: String? {
        guard let p = pw_clipboard() else { return nil }
        defer { pw_free(p) }
        let s = Win.string(p)
        return s.isEmpty ? nil : s
    }
    static func copy(_ s: String) { Clips.shared.skip(s); Win.with(s) { pw_copy($0, 0) } }
    /// Marked so clipboard histories, ours included, don't keep it.
    static func secret(_ s: String) { Win.with(s) { pw_copy($0, 1) } }
}

/// A short message near the bottom of the screen.
enum HUD {
    private(set) static var text = ""
    private(set) static var bad = false
    static let height = 40.0
    static var width: Double { min(520, Draw.width(text, 13, 600) + 40) }
    static func show(_ s: String, bad: Bool = false) {
        text = s
        self.bad = bad
        guard !Home.testing else { return }
        pw_hud(width, height, bad ? 2600 : 1600)
    }
}

enum Key {
    static let back: Int32 = 0x08, tab: Int32 = 0x09, enter: Int32 = 0x0D, escape: Int32 = 0x1B, space: Int32 = 0x20, pageUp: Int32 = 0x21, pageDown: Int32 = 0x22, end: Int32 = 0x23, home: Int32 = 0x24
    static let left: Int32 = 0x25, up: Int32 = 0x26, right: Int32 = 0x27, down: Int32 = 0x28, delete: Int32 = 0x2E
    static let nextSong: Int32 = 0xB0, previousSong: Int32 = 0xB1, play: Int32 = 0xB3
    static func letter(_ c: Character) -> Int32 { Int32(c.uppercased().unicodeScalars.first!.value) }
}

struct Combo: Equatable {
    var key: Int32, mods: Int32 = 0
    static let enter = Combo(key: Key.enter)
    static func ctrl(_ c: Character) -> Combo { Combo(key: Key.letter(c), mods: 1) }
    static let ctrlEnter = Combo(key: Key.enter, mods: 1)
    var caps: [String] {
        (mods & 1 != 0 ? ["ctrl"] : []) + (mods & 4 != 0 ? ["alt"] : []) + (mods & 2 != 0 ? ["shift"] : [])
            + [key == Key.enter ? "↵" : key == Key.space ? "space" : key == Key.delete ? "del" : String(UnicodeScalar(UInt8(key)))]
    }
}
