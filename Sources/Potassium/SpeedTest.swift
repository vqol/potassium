import Darwin
import Observation
import SwiftUI

/// Apple's own internet test, read live while it runs.
@MainActor @Observable final class SpeedTest {
    static let shared = SpeedTest()
    enum Stage { case idle, starting, down, up, done, failed }
    struct Sample { let t: Double, v: Double }

    private(set) var stage = Stage.idle
    private(set) var downs: [Sample] = []
    private(set) var ups: [Sample] = []
    /// The final answers, in megabits a second and milliseconds.
    private(set) var down: Double?
    private(set) var up: Double?
    private(set) var delay: Double?
    private(set) var busyDelay: Double?
    private(set) var ended: Date?
    @ObservationIgnored private(set) var began = Date()
    @ObservationIgnored private var process: Process?
    @ObservationIgnored private var run = 0

    var running: Bool { stage == .starting || stage == .down || stage == .up }

    func start() {
        guard !running else { return }
        run += 1
        let mine = run
        downs = []; ups = []; down = nil; up = nil; delay = nil; busyDelay = nil; ended = nil
        began = Date()
        stage = .starting
        // it only prints as it goes when it thinks it's in a terminal
        var master: Int32 = 0, slave: Int32 = 0
        guard openpty(&master, &slave, nil, nil, nil) == 0 else { stage = .failed; return }
        let p = Process(), tty = FileHandle(fileDescriptor: slave, closeOnDealloc: true), from = FileHandle(fileDescriptor: master, closeOnDealloc: true)
        p.executableURL = URL(filePath: "/usr/bin/networkQuality")
        p.arguments = ["-s", "-M", "20"]
        p.standardInput = FileHandle.nullDevice
        p.standardOutput = tty
        p.standardError = tty
        do { try p.run() } catch { stage = .failed; return }
        try? tty.close()
        process = p
        DispatchQueue.global().asyncAfter(deadline: .now() + 45) { if p.isRunning { p.terminate() } }
        Task.detached {
            var all = ""
            while true {
                let d = from.availableData
                if d.isEmpty { break }
                let s = String(decoding: d, as: UTF8.self)
                all += s
                await MainActor.run { if self.run == mine { self.heard(s) } }
            }
            p.waitUntilExit()
            let end = all
            await MainActor.run { if self.run == mine { self.finish(end) } }
        }
    }

    func stop() {
        guard running else { return }
        run += 1
        process?.terminate()
        process = nil
        stage = .idle
    }

    nonisolated private static func number(_ s: String, after label: String) -> Double? {
        guard let r = s.range(of: label, options: .backwards), let m = s[r.upperBound...].prefixMatch(of: /\s*([0-9.]+) ([KMG])bps/), let v = Double(m.1) else { return nil }
        return m.2 == "K" ? v / 1000 : m.2 == "G" ? v * 1000 : v
    }

    private func heard(_ s: String) {
        guard running, !s.contains("SUMMARY"), let d = Self.number(s, after: "Downlink:") else { return }
        let t = Date().timeIntervalSince(began), u = Self.number(s, after: "Uplink:") ?? 0
        if u > 0 {
            if stage != .up { stage = .up; Feedback.tick() }
            ups.append(.init(t: t, v: u))
        } else if d > 0 {
            if stage != .down { stage = .down; Feedback.tick() }
            downs.append(.init(t: t, v: d))
        }
    }

    private func finish(_ s: String) {
        process = nil
        ended = Date()
        guard let d = Self.number(s, after: "Downlink capacity:"), let u = Self.number(s, after: "Uplink capacity:") else {
            stage = .failed
            return Feedback.no()
        }
        func ms(_ m: Substring?) -> Double? { m.flatMap { Double($0) } }
        down = d; up = u
        delay = ms(s.firstMatch(of: /Idle Latency: ([0-9.]+) milli/)?.1)
        busyDelay = ms(s.firstMatch(of: /Downlink Responsiveness: \w+ \(([0-9.]+) milli/)?.1)
        stage = .done
        Feedback.done()
        if !LauncherWindow.shared.isOpen { HUD.show(short) }
    }

    var short: String { "\(Self.say(down ?? 0)) mbps down, \(Self.say(up ?? 0)) up" }
    static func say(_ v: Double) -> String { v >= 100 ? String(Int(v.rounded())) : String(format: v >= 10 ? "%.0f" : "%.1f", v) }
    var meaning: String {
        switch down ?? 0 {
        case 100...: "plenty for a whole house, even with 4k video"
        case 25...: "good for 4k video"
        case 8...: "good for hd video and calls"
        case 2...: "fine for music and browsing, slow for big downloads"
        default: "very slow. pages may struggle"
        }
    }
}

/// The line draws itself a moment behind the test, so it can glide between the numbers it gets.
struct SpeedView: View {
    let m: Metrics
    private var test: SpeedTest { .shared }
    private static let blue = Color(hex: 0x5AA9FF), violet = Color(hex: 0xB69CFF)
    private static let behind = 0.35
    /// How far the axes have moved, kept between frames.
    private final class Axes { var top = 0.0, last = Date.distantPast }
    @State private var axes = Axes()
    /// Nothing moves any more, so nothing needs drawing.
    @State private var settled = false

    var body: some View {
        // a little longer than the test, for the last of the line to land
        TimelineView(.animation(minimumInterval: Motion.off ? 0.25 : nil, paused: !test.running && settled)) { t in
            let at = head(t.date)
            VStack(spacing: 12 * m.s) {
                HStack(spacing: 12 * m.s) {
                    side("download", .arrow, 90, Self.blue, value(test.downs, at, test.down), test.stage == .down)
                    side("upload", .arrow, -90, Self.violet, value(test.ups, at, test.up), test.stage == .up)
                }
                graph(at, t.date).frame(maxHeight: .infinity)
                    .background(Theme.over(0.035), in: .rect(cornerRadius: 14 * m.s, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14 * m.s, style: .continuous).strokeBorder(Theme.over(0.06)))
                    .overlay { if test.stage == .starting || test.stage == .failed || test.stage == .idle { Text(note).font(.system(size: 13 * m.s, weight: .medium)).foregroundStyle(Theme.dim) } }
                HStack(spacing: 18 * m.s) {
                    if test.stage == .done {
                        Text(test.meaning).foregroundStyle(Theme.text)
                        Spacer()
                        if let d = test.delay { Text("delay \(Int(d.rounded())) ms") }
                        if let b = test.busyDelay { Text("\(Int(b.rounded())) ms when busy") }
                    } else {
                        Text(test.running ? "apple’s test, about 20 seconds. it uses real data" : " ")
                        Spacer()
                    }
                }
                .font(.system(size: 12 * m.s, weight: .medium)).monospacedDigit().foregroundStyle(Theme.dim).lineLimit(1).frame(height: 16 * m.s)
            }
        }
        .padding(.top, 4 * m.s).padding(.bottom, 58 * m.s)
        .task(id: test.running) {
            settled = false
            if !test.running { try? await Task.sleep(for: .seconds(1.5)); if !Task.isCancelled { settled = true } }
        }
    }

    private var note: String {
        switch test.stage {
        case .starting: "finding a server…"
        case .failed: "the test didn’t finish. check your connection, then try again"
        default: "stopped"
        }
    }

    private func head(_ now: Date) -> Double {
        let t = now.timeIntervalSince(test.began)
        guard let e = test.ended?.timeIntervalSince(test.began) else { return Motion.off ? t : t - Self.behind }
        return min(e, Motion.off ? e : t - Self.behind)
    }

    /// The speed at a moment, between the two numbers on either side of it.
    private func between(_ s: [SpeedTest.Sample], _ at: Double) -> Double? {
        guard let first = s.first, at >= first.t else { return nil }
        guard let i = s.firstIndex(where: { $0.t > at }) else { return s.last?.v }
        let a = s[i - 1], b = s[i], f = (at - a.t) / max(b.t - a.t, 0.001)
        return a.v + (b.v - a.v) * f * f * (3 - 2 * f)
    }
    private func value(_ s: [SpeedTest.Sample], _ at: Double, _ final: Double?) -> Double? {
        // once it's over, slide from the last reading to the official answer
        guard let final, let e = test.ended else { return between(s, at) }
        let f = Motion.off ? 1 : min(1, max(0, Date().timeIntervalSince(e) / 0.7)), was = s.last?.v ?? final
        return was + (final - was) * (1 - pow(1 - f, 3))
    }

    private func side(_ name: String, _ g: Glyph, _ turn: Double, _ tint: Color, _ v: Double?, _ on: Bool) -> some View {
        HStack(spacing: 12 * m.s) {
            Icon(g, 17 * m.s).rotationEffect(.degrees(turn)).foregroundStyle(tint).frame(width: 36 * m.s, height: 36 * m.s).background(tint.opacity(0.16), in: .circle)
            VStack(alignment: .leading, spacing: 0) {
                Text(name).font(.system(size: 11.5 * m.s, weight: .medium)).foregroundStyle(Theme.dim)
                HStack(alignment: .firstTextBaseline, spacing: 5 * m.s) {
                    Text(v.map(SpeedTest.say) ?? "–").font(.system(size: 28 * m.s, weight: .semibold)).monospacedDigit()
                    Text("mbps").font(.system(size: 12 * m.s, weight: .medium)).foregroundStyle(Theme.faint)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14 * m.s).frame(maxWidth: .infinity).frame(height: 68 * m.s)
        .background(on ? tint.opacity(0.09) : Theme.over(0.04), in: .rect(cornerRadius: 14 * m.s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14 * m.s, style: .continuous).strokeBorder(on ? tint.opacity(0.4) : Theme.over(0.06)))
        .animation(Motion.snap, value: on)
        .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(v.map { SpeedTest.say($0) + " megabits a second" } ?? "waiting")
    }

    /// 1, 2 or 5 and some noughts.
    private static func round(_ v: Double) -> Double {
        let p = pow(10, floor(log10(max(v, 0.1))))
        return [1, 2, 5, 10].map { $0 * p }.first { $0 >= v } ?? v
    }

    private func graph(_ at: Double, _ now: Date) -> some View {
        Canvas { c, size in
            let shown = (test.downs + test.ups).filter { $0.t <= at + 0.4 }
            guard let first = test.downs.first ?? test.ups.first, !shown.isEmpty else { return }
            // the top glides up as it gets faster
            let want = Self.round((shown.map(\.v).max() ?? 1) * 1.08), dt = min(max(now.timeIntervalSince(axes.last), 0), 0.1)
            axes.top = Motion.off || axes.top == 0 || axes.last < test.began ? want : axes.top + (want - axes.top) * (1 - exp(-dt * 6))
            axes.last = now
            let start = first.t, left = 14 * m.s, right = 46 * m.s, top = 14 * m.s, bottom = 14 * m.s
            // leaves room for what's coming, then closes up when it's done
            var end = max(17, at + 1)
            if let e = test.ended {
                let f = Motion.off ? 1 : min(1, max(0, now.timeIntervalSince(e) / 0.8)), stop = (test.ups.last ?? first).t
                end += (max(stop, start + 1) - end) * (1 - pow(1 - f, 3))
            }
            func x(_ t: Double) -> CGFloat { left + (size.width - left - right) * (t - start) / max(end - start, 1) }
            func y(_ v: Double) -> CGFloat { size.height - bottom - (size.height - top - bottom) * min(v / max(axes.top, 0.001), 1.04) }

            // steps that land on whole numbers: 0, 5, 10… or 0, 2, 4…
            let steps = String(format: "%.0e", want).hasPrefix("2") ? 4 : 5
            for i in 0...steps {
                let v = want * Double(i) / Double(steps), h = y(v)
                guard h >= top - 6 else { continue }
                c.stroke(Path { $0.move(to: .init(x: left, y: h)); $0.addLine(to: .init(x: size.width - right, y: h)) }, with: .color(Theme.over(i == 0 ? 0.12 : 0.05)), lineWidth: 1)
                c.draw(Text(want < 4 ? String(format: "%.1f", v) : String(Int(v.rounded()))).font(.system(size: 10 * m.s, weight: .medium)).monospacedDigit().foregroundStyle(Theme.faint), at: .init(x: size.width - right + 9 * m.s, y: h), anchor: .leading)
            }

            for (samples, tint, live) in [(test.downs, Self.blue, test.ups.first.map { $0.t > at } ?? true), (test.ups, Self.violet, true)] {
                var pts = samples.filter { $0.t <= at }.map { CGPoint(x: x($0.t), y: y($0.v)) }
                // the front of the line, between two readings
                if let v = between(samples, at), let lastT = samples.last?.t { pts.append(.init(x: x(min(at, lastT)), y: y(v))) }
                guard let a = pts.first, let z = pts.last, pts.count > 1 else { continue }
                var line = Path()
                line.move(to: a)
                for i in 1..<pts.count {
                    let p = pts[i - 1], q = pts[i], mid = (p.x + q.x) / 2
                    line.addCurve(to: q, control1: .init(x: mid, y: p.y), control2: .init(x: mid, y: q.y))
                }
                var under = line
                under.addLine(to: .init(x: z.x, y: size.height - bottom))
                under.addLine(to: .init(x: a.x, y: size.height - bottom))
                under.closeSubpath()
                c.fill(under, with: .linearGradient(Gradient(colors: [tint.opacity(0.38), tint.opacity(0.02)]), startPoint: .init(x: 0, y: top), endPoint: .init(x: 0, y: size.height - bottom)))
                c.drawLayer { g in
                    g.addFilter(.shadow(color: tint.opacity(0.7), radius: 6))
                    g.stroke(line, with: .color(tint), style: .init(lineWidth: 2.4 * m.s, lineCap: .round, lineJoin: .round))
                }
                if live, test.running {
                    let beat = Motion.off ? 0.5 : (sin(now.timeIntervalSinceReferenceDate * 5) + 1) / 2, r = (7 + 4 * beat) * m.s, d = 3.6 * m.s
                    c.fill(Path(ellipseIn: .init(x: z.x - r, y: z.y - r, width: r * 2, height: r * 2)), with: .color(tint.opacity(0.28)))
                    c.fill(Path(ellipseIn: .init(x: z.x - d, y: z.y - d, width: d * 2, height: d * 2)), with: .color(.white))
                }
            }
        }
        .accessibilityHidden(true)
    }
}
