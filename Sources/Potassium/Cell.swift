import IOKit
import SwiftUI

/// What the Mac's own battery is doing, read only while its page is open.
@MainActor @Observable final class Cell {
    static let shared = Cell()
    struct Now: Equatable {
        var level = 0.0, charging = false, plugged = false, full = false
        /// To full or to empty. Nil when macOS is still working it out.
        var minutes: Int?
        /// From the charger, and in or out of the battery (minus is out).
        var fed: Double?, stored: Double?
        var charger: Int?, health: Int?, cycles: Int?, heat: Double?
    }
    private(set) var now: Now?
    @ObservationIgnored private var clock: Timer?
    @ObservationIgnored private var watching = 0

    func watch() {
        watching += 1
        read()
        guard clock == nil else { return }
        let c = Timer(timeInterval: 2, repeats: true) { _ in MainActor.assumeIsolated { Cell.shared.read() } }
        RunLoop.main.add(c, forMode: .common)
        clock = c
    }

    func leave() {
        watching = max(0, watching - 1)
        if watching == 0 { clock?.invalidate(); clock = nil }
    }

    private func read() {
        guard clock != nil || now == nil || watching > 0 else { return }
        let n = Self.look()
        if n != now { now = n }
    }

    private static func look() -> Now? {
        guard let b = Stats.readBattery() else { return nil }
        var n = Now(level: b.level, charging: b.charging, plugged: b.plugged)
        let s = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard s != 0 else { return n }
        defer { IOObjectRelease(s) }
        var raw: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(s, &raw, kCFAllocatorDefault, 0) == KERN_SUCCESS, let d = raw?.takeRetainedValue() as? [String: Any] else { return n }
        func num(_ k: String, _ from: [String: Any]) -> Double? { (from[k] as? NSNumber).map { Double($0.int64Value) } }
        n.full = d["FullyCharged"] as? Bool ?? false
        n.minutes = num("TimeRemaining", d).flatMap { $0 > 0 && $0 < 65535 ? Int($0) : nil }
        if let v = num("Voltage", d), let a = num("InstantAmperage", d) ?? num("Amperage", d) { let w = v * a / 1_000_000; if abs(w) < 300 { n.stored = w } }
        if b.plugged, let t = d["PowerTelemetryData"] as? [String: Any], let w = num("SystemPowerIn", t), w > 0, w < 300_000 { n.fed = w / 1000 }
        if b.plugged, let a = d["AdapterDetails"] as? [String: Any], let w = num("Watts", a), w > 0 { n.charger = Int(w) }
        if let most = num("NominalChargeCapacity", d) ?? num("AppleRawMaxCapacity", d), let new = num("DesignCapacity", d), new > 0 { n.health = min(100, Int((most / new * 100).rounded())) }
        n.cycles = num("CycleCount", d).map { Int($0) }
        // in tenths of a kelvin
        n.heat = num("Temperature", d).map { $0 / 10 - 273.15 }.flatMap { (-20...90).contains($0) ? $0 : nil }
        return n
    }
}

extension Cell.Now {
    var tint: Color { charging || full ? Theme.dot : level <= 0.2 ? Theme.danger : Color(hex: 0x6FB7FF) }

    var says: String {
        if full || (plugged && level >= 0.995) { return "full" }
        guard let m = minutes else { return charging ? "charging" : plugged ? "plugged in, not charging" : "on battery" }
        let t = m > 600 ? "more than 10 hours" : m >= 60 ? "\(m / 60)h \(m % 60)m" : "\(m) minutes"
        return charging ? "\(t) until full" : plugged ? "plugged in, not charging" : "\(t) left"
    }

    /// Something worth knowing, when there is something.
    var hint: String? {
        if charging, let s = stored, let f = fed, s < 1 { return "your mac is using all \(Int(f.rounded())) watts, so hardly any reaches the battery" }
        if let h = heat, h >= 40 { return "it’s warm, so it charges slower to look after itself" }
        return nil
    }
}

/// The batteries page: the Mac's battery as a tank with something in it, and everything else beneath.
struct CellPage: View {
    let m: Metrics
    private var cell: Cell { .shared }
    private var others: [Charges.One] { Charges.shared.all.filter { $0.name != "mac" } }

    var body: some View {
        VStack(spacing: 12 * m.s) {
            if let n = cell.now {
                Tank(now: n, m: m)
                HStack(spacing: 12 * m.s) {
                    if n.plugged { fact("from the charger", n.fed.map { "\(Int($0.rounded())) W" } ?? "–", n.charger.map { "of \($0) W" }) } else { fact("using now", n.stored.map { "\(Int(abs($0).rounded())) W" } ?? "–", nil) }
                    fact("health", n.health.map { "\($0)%" } ?? "–", nil)
                    fact("charged", n.cycles.map { "\($0)" } ?? "–", "times")
                    fact("heat", n.heat.map { "\(Int($0.rounded()))°" } ?? "–", nil)
                }
            }
            if !others.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12 * m.s), GridItem(.flexible())], spacing: 12 * m.s) {
                    ForEach(others) { o in
                        HStack(spacing: 12 * m.s) {
                            Ring(part: Double(o.level) / 100, tint: o.level <= 20 ? Theme.danger : Theme.dot, size: 30 * m.s)
                            Text(o.name).font(.system(size: 13.5 * m.s, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                            Spacer(minLength: 6)
                            Text("\(o.level)%").font(.system(size: 16 * m.s, weight: .semibold)).monospacedDigit()
                        }
                        .padding(14 * m.s).background(Theme.over(0.045), in: .rect(cornerRadius: 16 * m.s, style: .continuous))
                    }
                }
            } else if Charges.shared.looking {
                HStack(spacing: 12 * m.s) { Bone(height: 58 * m.s, radius: 16 * m.s); Bone(height: 58 * m.s, radius: 16 * m.s) }
            }
        }
        .onAppear { cell.watch() }.onDisappear { cell.leave() }
    }

    private func fact(_ name: String, _ value: String, _ after: String?) -> some View {
        VStack(alignment: .leading, spacing: 3 * m.s) {
            HStack(alignment: .firstTextBaseline, spacing: 4 * m.s) {
                Text(value).font(.system(size: 20 * m.s, weight: .semibold)).monospacedDigit().contentTransition(.numericText())
                if let after { Text(after).font(.system(size: 12 * m.s, weight: .medium)).foregroundStyle(Theme.dim) }
            }
            Text(name).font(.system(size: 12 * m.s, weight: .medium)).foregroundStyle(Theme.dim)
        }
        .lineLimit(1).minimumScaleFactor(0.7).padding(14 * m.s).frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.over(0.045), in: .rect(cornerRadius: 16 * m.s, style: .continuous))
        .animation(Motion.off ? nil : .easeInOut(duration: 0.4), value: value).accessibilityElement(children: .combine)
    }
}

/// Fills to where the battery is. Charging sends light and bubbles along it, on battery it just sways.
private struct Tank: View {
    let now: Cell.Now, m: Metrics
    @State private var born = Date()

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 26 * m.s, style: .continuous)
        HStack(spacing: 5 * m.s) {
            ZStack(alignment: .leading) {
                shape.fill(Theme.over(0.05))
                TimelineView(.animation(minimumInterval: Motion.saving ? 1.0 / 12 : now.charging ? 1.0 / 40 : 1.0 / 24, paused: Motion.off)) { t in
                    let age = Motion.off ? 9 : t.date.timeIntervalSince(born)
                    Canvas { g, size in draw(&g, size, age) }
                }
                .clipShape(shape)
                shape.strokeBorder(Theme.over(0.12))
                VStack(alignment: .leading, spacing: 2 * m.s) {
                    HStack(alignment: .firstTextBaseline, spacing: 8 * m.s) {
                        Text("\(Int((now.level * 100).rounded()))%").font(.system(size: 62 * m.s, weight: .semibold)).tracking(-2).monospacedDigit().contentTransition(.numericText())
                        if now.charging { Icon(.bolt, 26 * m.s).foregroundStyle(now.tint) }
                    }
                    Text(now.says).font(.system(size: 15 * m.s, weight: .semibold))
                    if let h = now.hint { Text(h).font(.system(size: 12.5 * m.s, weight: .medium)).opacity(0.75).padding(.top, 2 * m.s) }
                }
                .shadow(color: .black.opacity(0.35), radius: 6, y: 1).padding(.leading, 26 * m.s)
            }
            .frame(height: 178 * m.s)
            Capsule().fill(Theme.over(now.level >= 0.995 ? 0.4 : 0.14)).frame(width: 6 * m.s, height: 52 * m.s)
        }
        .animation(Motion.off ? nil : .easeInOut(duration: 0.6), value: now.level)
        .accessibilityElement(children: .ignore).accessibilityLabel("mac battery \(Int((now.level * 100).rounded())) percent, \(now.says)")
    }

    private func draw(_ g: inout GraphicsContext, _ size: CGSize, _ age: Double) {
        // pours in when the page opens
        let x = min(1, age / 1.5), pour = x * x * x * (x * (x * 6 - 15) + 10)
        let edge = size.width * max(0.03, min(1, now.level)) * pour, full = now.level >= 0.995
        // more power, more life
        let force = now.charging ? min(1, 0.45 + (now.fed ?? 10) / 100) : 0.22, swell = full ? 0 : (3 + 7 * force) * m.s * (1 + 2 * (1 - pour))
        func front(_ y: Double, _ shift: Double) -> Double { edge + sin(y / size.height * 5.2 + age * (0.9 + force * 1.3) + shift) * swell + sin(y / size.height * 9.7 - age * (0.6 + force) + shift * 2) * swell * 0.4 }
        func body(_ shift: Double, _ back: Double) -> Path {
            Path { p in
                p.move(to: .zero)
                for i in 0...36 { let y = size.height * Double(i) / 36; p.addLine(to: CGPoint(x: front(y, shift) - back, y: y)) }
                p.addLine(to: CGPoint(x: 0, y: size.height)); p.closeSubpath()
            }
        }
        let tint = now.tint, from = CGPoint.zero, to = CGPoint(x: max(edge, 1), y: 0)
        g.fill(body(2.1, -7 * m.s), with: .color(tint.opacity(0.16)))
        let main = body(0, 0)
        g.fill(main, with: .linearGradient(Gradient(colors: [tint.opacity(0.22), tint.opacity(0.62)]), startPoint: from, endPoint: to))
        g.stroke(Path { p in for i in 0...36 { let y = size.height * Double(i) / 36, q = CGPoint(x: front(y, 0), y: y); i == 0 ? p.move(to: q) : p.addLine(to: q) } }, with: .color(tint.opacity(0.9)), lineWidth: 1.6 * m.s)

        // a soft light behind the surface, breathing
        let glow = 0.10 + 0.06 * sin(age * 1.6), r = size.height * 0.9
        g.fill(Path(ellipseIn: CGRect(x: edge - r, y: size.height / 2 - r, width: r * 2, height: r * 2)), with: .radialGradient(Gradient(colors: [tint.opacity(glow + (now.charging ? 0.08 : 0)), .clear]), center: CGPoint(x: edge, y: size.height / 2), startRadius: 0, endRadius: r))

        guard now.charging, !Motion.off else { return }
        var inside = g
        inside.clip(to: main)
        // light running from the charger to the surface
        for i in 0..<3 {
            let at = (age * (0.22 + force * 0.25) + Double(i) / 3).truncatingRemainder(dividingBy: 1), w = max(60 * m.s, edge * 0.4), c = at * (edge + w) - w / 2
            inside.fill(Path(CGRect(x: c - w / 2, y: 0, width: w, height: size.height)), with: .linearGradient(Gradient(colors: [.clear, .white.opacity(0.10), .clear]), startPoint: CGPoint(x: c - w / 2, y: 0), endPoint: CGPoint(x: c + w / 2, y: 0)))
        }
        // bubbles, each on its own path, popping at the surface
        for i in 0..<26 {
            let a = part(Double(i) * 12.9898), b = part(Double(i) * 78.233), c = part(Double(i) * 37.719)
            let t = (age * (0.10 + a * 0.16) * (0.6 + force) + b).truncatingRemainder(dividingBy: 1), y = size.height * (0.06 + 0.88 * c) + sin(age * (0.8 + a) + b * 6) * 6 * m.s
            let px = t * front(y, 0), d = (1.6 + a * 4.4) * m.s * (0.6 + 0.4 * t), seen = min(1, t * 6) * min(1, (1 - t) * 9)
            inside.fill(Path(ellipseIn: CGRect(x: px - d / 2, y: y - d / 2, width: d, height: d)), with: .color(.white.opacity(0.42 * seen)))
        }
    }

    private func part(_ v: Double) -> Double { let s = sin(v) * 43758.5453; return s - s.rounded(.down) }
}
