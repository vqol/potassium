import AppKit
import SwiftUI

extension Color {
    init(hex: UInt32, _ alpha: Double = 1) {
        self.init(.sRGB, red: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, opacity: alpha)
    }
}

/// The potassium theme. Kept as one value so more themes can slot in later.
enum Theme {
    /// The dark themes: window, setup, tile. The light ones aren't built yet.
    private static let dark: [Int: (UInt32, UInt32, UInt32)] = [0: (0x0F0F11, 0x0B0B0D, 0x34343B), 2: (0x000000, 0x000000, 0x262626), 3: (0x0A1022, 0x080D1B, 0x26365E), 4: (0x0D1512, 0x0A110E, 0x2A4234)]
    @MainActor private static var look: (UInt32, UInt32, UInt32) { dark[Store.shared.prefs.theme] ?? dark[0]! }
    @MainActor static var window: Color { Color(hex: look.0) }
    @MainActor static var setup: Color { Color(hex: look.1) }
    static let text = Color(hex: 0xF2F2F4)
    static let dim = Color(hex: 0xA1A1AA)
    static let faint = Color(hex: 0x82828B)
    static let quiet = Color(hex: 0x7C7C85)
    static let glyph = Color(hex: 0xECECEF)
    @MainActor static var tileTop: Color { Color(hex: look.2) }
    static let tileBottom = Color(hex: 0x222227)
    static let danger = Color(hex: 0xFF8178)
    static let good = Color(hex: 0x8CF0AC)
    static let dot = Color(hex: 0x5BE584)
    static func over(_ a: Double) -> Color { .white.opacity(a) }

    static let accents: [UInt32] = [0xF4F4F6, 0x5AA9FF, 0x63D68A, 0xB69CFF, 0xFF7DB0, 0xFF9F5A]
    @MainActor static var accent: Color { Color(hex: accents[min(Store.shared.prefs.accent, accents.count - 1)]) }
    static let onAccent = Color(hex: 0x0B0B0D)
}

/// Quick and springy, unless you or macOS say otherwise.
/// A spring that's led along by an ease in and out, so it never sets off with a jolt.
struct Glide: CustomAnimation {
    let lead: Double, response: Double, damping: Double
    /// Where it is every 1/120 of a second, worked out once.
    private let path: [Double]

    static let open = Glide(lead: 0.58, response: 0.85, damping: 0.5)
    static let shut = Glide(lead: 0.6, response: 0.4, damping: 1)
    static let wing = Glide(lead: 0.42, response: 0.5, damping: 0.7)

    init(lead: Double, response: Double, damping: Double) {
        self.lead = lead; self.response = response; self.damping = damping
        let w = 2 * Double.pi / response, dt = 1.0 / 960
        var x = 0.0, v = 0.0, out = [0.0], last = 0
        for i in 0..<Int(3 / dt) {
            let u = min(1, Double(i) * dt / lead), goal = u * u * (3 - 2 * u)
            v += (w * w * (goal - x) - 2 * damping * w * v) * dt
            x += v * dt
            if i % 8 == 7 { out.append(x); if abs(x - 1) > 0.001 { last = out.count } }
        }
        path = Array(out.prefix(last + 1)) + [1]
    }

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        let at = max(0, time) * 120, i = Int(at)
        guard i + 1 < path.count else { return nil }
        return value.scaled(by: path[i] + (path[i + 1] - path[i]) * (at - Double(i)))
    }
    static func == (a: Glide, b: Glide) -> Bool { a.lead == b.lead && a.response == b.response && a.damping == b.damping }
    func hash(into h: inout Hasher) { h.combine(lead); h.combine(response); h.combine(damping) }
}

@MainActor enum Motion {
    static var off: Bool { Store.shared.prefs.motion == 2 || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    static var snap: Animation? {
        if off { return nil }
        return Store.shared.prefs.motion == 1 ? .easeOut(duration: 0.12) : .spring(response: 0.28, dampingFraction: 0.78)
    }
    static var springy: Bool { !off && Store.shared.prefs.motion == 0 }
    /// The notch opening: leaves slowly, goes a tenth too far, and settles slowly.
    static var jelly: Animation? { off ? nil : springy ? Animation(Glide.open) : .easeOut(duration: 0.22) }
    static var shut: Animation? { off ? nil : springy ? Animation(Glide.shut) : .easeOut(duration: 0.2) }
    /// The closed notch growing and shrinking around a song, a timer or a pop-up.
    static var wing: Animation? { off ? nil : springy ? Animation(Glide.wing) : .easeOut(duration: 0.18) }
    static var page: Animation? { off ? nil : springy ? .timingCurve(0.6, 0, 0.2, 1, duration: 0.6) : .easeOut(duration: 0.14) }
    static var step: Animation? { off ? nil : .timingCurve(0.32, 0.72, 0, 1, duration: 0.45) }
    static func rise(_ delay: Double) -> Animation? { off ? nil : .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.55).delay(delay) }
}

@MainActor enum Feedback {
    static func tap() {
        feel(.alignment)
        if Store.shared.prefs.sounds { play("Tink") }
    }
    /// Felt, never heard: the pointer moving onto something, a slider passing a step.
    static func tick() { feel(.alignment) }
    static func done() {
        feel(.levelChange)
        if Store.shared.prefs.sounds { play("Pop") }
    }
    /// Two knocks, so it feels different from everything else.
    static func no() {
        feel(.generic)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { feel(.generic) }
        if Store.shared.prefs.sounds { play("Basso") }
    }
    private static func feel(_ p: NSHapticFeedbackManager.FeedbackPattern) {
        if Store.shared.prefs.haptics { NSHapticFeedbackManager.defaultPerformer.perform(p, performanceTime: .now) }
    }
    private static func play(_ name: String) {
        let s = NSSound(named: name)
        s?.volume = 0.35
        s?.play()
    }
}

/// Line icons, drawn on a 24 grid.
enum Glyph: String {
    case clip = "M8 5H7a1 1 0 0 0-1 1v14a1 1 0 0 0 1 1h10a1 1 0 0 0 1-1V6a1 1 0 0 0-1-1h-1M9 3.5h6v3H9zM9 11h6M9 15h4"
    case search = "M10.5 17a6.5 6.5 0 1 0 0-13 6.5 6.5 0 0 0 0 13zM15.5 15.5L20 20"
    case spark = "M12 3c.7 4.6 4.4 8.3 9 9-4.6.7-8.3 4.4-9 9-.7-4.6-4.4-8.3-9-9 4.6-.7 8.3-4.4 9-9z"
    case layout = "M4 5h16v14H4zM12 5v14M12 12h8"
    case link = "M10 13a5 5 0 0 0 7.5.5l3-3a5 5 0 0 0-7-7l-1.7 1.7M14 11a5 5 0 0 0-7.5-.5l-3 3a5 5 0 0 0 7 7l1.7-1.7"
    case hammer = "M13.5 4.5l6 6-2.5 2.5-6-6zM13 9l-8.5 8.5a1.8 1.8 0 0 0 2.5 2.5L15.5 11.5"
    case calendar = "M5 6h14v14H5zM5 10h14M9 4v4M15 4v4"
    case coffee = "M5 9h11v5a5 5 0 0 1-5 5h-1a5 5 0 0 1-5-5zM16 10h1a2.5 2.5 0 0 1 0 5h-1M8 3v2.5M12 3v2.5"
    case doc = "M7 3h7l5 5v13H7zM14 3v5h5M10 13h6M10 17h6"
    case folder = "M3 7a2 2 0 0 1 2-2h4l2 2h8a2 2 0 0 1 2 2v8a2 2 0 0 1-2 2H5a2 2 0 0 1-2-2z"
    case text = "M6 7V6h12v1M12 6v12M10 18h4"
    case globe = "M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM3 12h18M12 3c3.2 3 3.2 15 0 18M12 3c-3.2 3-3.2 15 0 18"
    case image = "M4 5h16v14H4zM4 16l5-5 4 4 2-2 5 5M15.5 9.5h.01"
    case term = "M5 8l4 4-4 4M12 17h7"
    case open = "M9 10l-4 4 4 4M5 14h10a4 4 0 0 0 4-4V6"
    case eye = "M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12zM12 14.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z"
    case copy = "M9 9h11v11H9zM5 15H4V4h11v1"
    case star = "M12 4l2.4 5 5.6.7-4 3.9 1 5.4-5-2.7-5 2.7 1-5.4-4-3.9 5.6-.7z"
    case tag = "M4 12V4h8l8 8-8 8zM8.5 8.5h.01"
    case keyboard = "M3 6h18v12H3zM7 10h.01M11 10h.01M15 10h.01M8 14h8"
    case off = "M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM6 6l12 12"
    case history = "M4.500 12a7.500 7.500 0 1 0 2.500-5.600L4.500 8.500M4.500 4v4.500H9M12 8v4.500l3 1.800"
    case layers = "M12 4l8 4.500-8 4.500-8-4.500zM4 12.500l8 4.500 8-4.500M4 16.500l8 4.500 8-4.500"
    case trash = "M5 7h14M9 7V4h6v3M7 7l1 13h8l1-13"
    case drop = "M12 3.5s6.5 7 6.5 11.5a6.5 6.5 0 0 1-13 0C5.5 10.5 12 3.5 12 3.5z"
    case gear = "M12 3v3M12 18v3M3 12h3M18 12h3M5.6 5.6l2.1 2.1M16.3 16.3l2.1 2.1M18.4 5.6l-2.1 2.1M7.7 16.3l-2.1 2.1M12 15.5a3.5 3.5 0 1 0 0-7 3.5 3.5 0 0 0 0 7z"
    case music = "M9 18V6l11-2v12M6.5 20.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5zM17.5 18.5a2.5 2.5 0 1 0 0-5 2.5 2.5 0 0 0 0 5z"
    case cloud = "M7 18h10a4 4 0 0 0 .5-8 6 6 0 0 0-11.6 1.5A3.3 3.3 0 0 0 7 18z"
    case lock = "M6 11h12a1 1 0 0 1 1 1v7a1 1 0 0 1-1 1H6a1 1 0 0 1-1-1v-7a1 1 0 0 1 1-1zM8 11V8a4 4 0 0 1 8 0v3"
    case shield = "M12 3l8 3v6c0 4.5-3.4 7.8-8 9-4.6-1.2-8-4.5-8-9V6z"
    case info = "M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM12 11v5M12 8h.01"
    case grid = "M4.5 4.5h6v6h-6zM13.5 4.5h6v6h-6zM4.5 13.5h6v6h-6zM13.5 13.5h6v6h-6z"
    case widgets = "M5 4.5h14a1.5 1.5 0 0 1 1.5 1.5v3a1.5 1.5 0 0 1-1.5 1.5H5A1.5 1.5 0 0 1 3.5 9V6A1.5 1.5 0 0 1 5 4.5zM3.5 13.5H10v6H5A1.5 1.5 0 0 1 3.5 18zM14 13.5h6.5V18a1.5 1.5 0 0 1-1.5 1.5h-5z"
    case back = "M15 5l-7 7 7 7"
    case chevron = "M7 10l5 5 5-5"
    case arrow = "M5 12h14M13 6l6 6-6 6"
    case plus = "M12 5v14M5 12h14"
    case lines = "M5 9.5h14M5 14.5h9"
    case menu = "M5 7h14M5 12h14M5 17h9"
    case close = "M6 6l12 12M18 6L6 18"
    case tick = "M5 12.5l4.5 4.5L19 7.5"
    case lyrics = "M4 5h16v11h-8l-4.5 3.5V16H4zM9 9v2.5M13.5 9v2.5"
    case tv = "M4 5h16v11H4zM9 21h6M12 17v4"
    case notch = "M5 5h14a1.5 1.5 0 0 1 1.5 1.5v11A1.5 1.5 0 0 1 19 19H5a1.5 1.5 0 0 1-1.5-1.5v-11A1.5 1.5 0 0 1 5 5zM8 5v2.5A1.5 1.5 0 0 0 9.5 9h5A1.5 1.5 0 0 0 16 7.5V5"
    case tray = "M4 13.5L6.500 6h11L20 13.500V19H4zM4 13.500h4.500l1.200 2.500h4.600l1.200-2.500H20"
    case bolt = "M13 3L5 14h6l-1 7 8-11h-6z"
    case timer = "M12 21a8 8 0 1 0 0-16 8 8 0 0 0 0 16zM12 9v4l2.5 2M9 2h6"
    case sound = "M4 9.5h3.5L12 6v12l-4.5-3.5H4zM15.5 9a4.5 4.5 0 0 1 0 6M18 6.5a8 8 0 0 1 0 11"
    case mute = "M4 9.5h3.5L12 6v12l-4.5-3.5H4zM16 9.5l5 5M21 9.5l-5 5"
    case moon = "M20 14.5A8.5 8.5 0 0 1 9.5 4a8.5 8.5 0 1 0 10.5 10.5z"
    case sun = "M12 2.5V5M12 19v2.5M2.5 12H5M19 12h2.5M5.3 5.3L7 7M17 17l1.7 1.7M18.7 5.3L17 7M7 17l-1.7 1.7M12 16a4 4 0 1 0 0-8 4 4 0 0 0 0 8z"
    case gauge = "M4 18a9 9 0 1 1 16 0M12 15l4-5"
    case mouse = "M12 3a5 5 0 0 1 5 5v8a5 5 0 0 1-10 0V8a5 5 0 0 1 5-5zM12 7v3"
    case play = "M8 5l11 7-11 7z"
    case next = "M5 5.5L14 12l-9 6.500zM18.500 5.500v13"
    case previous = "M19 5.500L10 12l9 6.500zM5.500 5.500v13"
    case eject = "M12 5l7 9H5zM5 18.500h14"
    case power = "M12 3v8M6.500 6.500a8 8 0 1 0 11 0"
    case restart = "M19.500 12a7.500 7.500 0 1 1-2.500-5.600M17.500 2.500v4.300h-4.300"
    case exit = "M10 4H5v16h5M9 12h11M16 8l4 4-4 4"
    case smile = "M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM8.500 14.500c1.800 2.300 5.200 2.300 7 0M9 9.500h.01M15 9.500h.01"
    case window = "M4 5h16v14H4zM4 9h16"
    case pulse = "M3 12h4l3-7 4 14 3-7h4"
    case camera = "M4 8h4l1.500-2.500h5L16 8h4v11H4zM12 16.500a3 3 0 1 0 0-6 3 3 0 0 0 0 6z"
    case shuffle = "M4 7h3.500c5 0 5.500 10 10.500 10h2M4 17h3.500c1.700 0 2.900-1.200 3.900-2.900M14 9c1-1.200 2.200-2 4-2h2M17.500 4.500L20 7l-2.500 2.500M17.500 14.500L20 17l-2.500 2.500"
    case chip = "M7 7h10v10H7zM10 3.500V7M14 3.500V7M10 17v3.500M14 17v3.500M3.500 10H7M3.500 14H7M17 10h3.500M17 14h3.500"
    case translate = "M4 6h9M8.500 4v2M11 6c-.8 3.500-3.200 6-6.500 7.500M6.500 9c1 2 2.800 3.500 5 4.200M12.500 20l4-10 4 10M14 17h5"
    case calc = "M6 3.500h12v17H6zM9 7h6M9 11.500h.01M12 11.500h.01M15 11.500h.01M9 14.500h.01M12 14.500h.01M15 14.500h.01M9 17.500h.01M12 17.500h.01M15 17.500h.01"
    case coin = "M12 21a9 9 0 1 0 0-18 9 9 0 0 0 0 18zM14.800 8.500a3 3 0 0 0-5.300 1.800c0 2 .5 3.200-.6 5.200h6M8.500 12.500h5"

    @MainActor private static var cache: [String: NSImage] = [:]

    @MainActor func image(_ width: Double) -> NSImage {
        let key = "\(self)-\(width)"
        if let hit = Self.cache[key] { return hit }
        let svg = "<svg xmlns=\"http://www.w3.org/2000/svg\" width=\"24\" height=\"24\" viewBox=\"0 0 24 24\" fill=\"none\" stroke=\"#000\" stroke-width=\"\(width)\" stroke-linecap=\"round\" stroke-linejoin=\"round\"><path d=\"\(rawValue)\"/></svg>"
        let image = NSImage(data: Data(svg.utf8)) ?? NSImage()
        image.isTemplate = true
        Self.cache[key] = image
        return image
    }
}

struct Icon: View {
    let glyph: Glyph
    var size: CGFloat = 14
    var line: Double = 2
    init(_ glyph: Glyph, _ size: CGFloat = 14, line: Double = 2) { self.glyph = glyph; self.size = size; self.line = line }
    var body: some View {
        Image(nsImage: glyph.image(line)).resizable().renderingMode(.template).frame(width: size, height: size).accessibilityHidden(true)
    }
}

@MainActor enum Art {
    private static var cache: [String: NSImage] = [:]
    static func image(_ name: String) -> NSImage {
        if let hit = cache[name] { return hit }
        let image = Bundle.main.resourceURL.flatMap { NSImage(contentsOf: $0.appending(path: "art/\(name)")) } ?? NSImage()
        cache[name] = image
        return image
    }
}

struct Drawing: View {
    let name: String
    init(_ name: String) { self.name = name }
    var body: some View { Image(nsImage: Art.image(name)).resizable().interpolation(.high) }
}
