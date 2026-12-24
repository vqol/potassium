import SwiftUI

/// The system overview, drawn the same way in the notch and in the launcher.
struct Dashboard: View {
    var big = false
    private var stats: Stats { Stats.shared }

    var body: some View {
        VStack(spacing: big ? 14 : 9) {
            HStack(spacing: big ? 12 : 8) {
                Gauge(name: "cpu", value: stats.cpu, shown: percent(stats.cpu), history: stats.cpuHistory, tint: Color(hex: 0x5AA9FF), big: big)
                Gauge(name: "gpu", value: stats.gpu ?? 0, shown: stats.gpu.map(percent) ?? "–", history: stats.gpuHistory, tint: Color(hex: 0xB69CFF), big: big)
                Gauge(name: "memory", value: stats.memory, shown: percent(stats.memory), history: [], tint: Color(hex: 0x63D68A), big: big)
                Gauge(name: "heat", value: stats.temperature.map { ($0 - 25) / 75 } ?? 0, shown: stats.temperature.map { "\(Int($0.rounded()))°" } ?? stats.heat, history: [], tint: heatColour, big: big)
            }
            if big {
                Cores(values: stats.cores).frame(height: 46)
                Spark(values: stats.netHistory, top: max(100_000, stats.netHistory.max() ?? 0), tint: Color(hex: 0xFF9F5A)).frame(height: 40)
                    .overlay(alignment: .topLeading) { Text("network").font(.system(size: 10, weight: .medium)).foregroundStyle(Theme.faint) }
            }
            HStack(spacing: 0) {
                fact("up for", stats.uptime)
                fact("down", rate(stats.down))
                fact("up", rate(stats.up))
                fact("disk free", ByteCountFormatter.string(fromByteCount: stats.diskFree, countStyle: .file))
                if let b = stats.battery { fact(b.charging ? "charging" : b.plugged ? "plugged in" : "battery", percent(b.level)) }
                if big { fact("memory used", ByteCountFormatter.string(fromByteCount: Int64(stats.memoryUsed), countStyle: .memory)) }
            }
        }
        .redacted(reason: stats.cpuHistory.isEmpty ? .placeholder : [])
        .onAppear { stats.watch() }
        .onDisappear { stats.unwatch() }
    }

    private var heatColour: Color {
        switch ProcessInfo.processInfo.thermalState {
        case .nominal: Color(hex: 0x6FE3D0)
        case .fair: Color(hex: 0xFFC65A)
        default: Theme.danger
        }
    }
    private func percent(_ v: Double) -> String { "\(Int((v * 100).rounded()))%" }
    private func rate(_ b: Double) -> String { b < 1_000_000 ? "\(Int(b / 1000)) KB/s" : String(format: "%.1f MB/s", b / 1_000_000) }

    private func fact(_ name: String, _ value: String) -> some View {
        VStack(spacing: 1) {
            Text(value).font(.system(size: big ? 13 : 11.5, weight: .semibold)).monospacedDigit().foregroundStyle(Theme.text)
            Text(name).font(.system(size: 9.5)).foregroundStyle(Theme.faint)
        }
        .frame(maxWidth: .infinity).lineLimit(1)
    }
}

/// A ring that fills, with the recent past drawn faintly behind it.
private struct Gauge: View {
    let name: String, value: Double, shown: String, history: [Double], tint: Color, big: Bool

    var body: some View {
        let v = min(1, max(0, value))
        ZStack {
            if !history.isEmpty { Spark(values: history, top: 1, tint: tint).opacity(0.35).frame(maxHeight: .infinity, alignment: .bottom).padding(.top, 34) }
            VStack(spacing: 4) {
                ZStack {
                    Circle().trim(from: 0, to: 0.75).stroke(Theme.over(0.09), style: .init(lineWidth: 5, lineCap: .round)).rotationEffect(.degrees(135))
                    Circle().trim(from: 0, to: max(0.004, 0.75 * v)).stroke(AngularGradient(colors: [tint.opacity(0.45), tint], center: .center, startAngle: .zero, endAngle: .degrees(270)), style: .init(lineWidth: 5, lineCap: .round))
                        .rotationEffect(.degrees(135)).shadow(color: tint.opacity(0.6), radius: 5)
                    Text(shown).font(.system(size: big ? 17 : 14, weight: .semibold)).monospacedDigit().contentTransition(.numericText())
                }
                .frame(width: big ? 74 : 56, height: big ? 74 : 56)
                Text(name).font(.system(size: 10.5, weight: .medium)).foregroundStyle(Theme.dim)
            }
            .padding(.vertical, 6)
        }
        .frame(maxWidth: .infinity).frame(height: big ? 116 : 90)
        .background(Theme.over(0.045), in: .rect(cornerRadius: 12))
        .clipShape(.rect(cornerRadius: 12))
        .animation(Motion.off ? nil : .easeInOut(duration: 0.8), value: v)
        .accessibilityElement(children: .ignore).accessibilityLabel(name).accessibilityValue(shown)
    }
}

struct Spark: View {
    let values: [Double], top: Double, tint: Color
    var body: some View {
        GeometryReader { g in
            let points = values.enumerated().map { i, v in CGPoint(x: g.size.width * CGFloat(48 - values.count + i) / 47, y: g.size.height * (1 - CGFloat(min(1, v / top)) * 0.92) - 1) }
            if let first = points.first, points.count > 1 {
                Path { p in p.move(to: .init(x: first.x, y: g.size.height)); points.forEach { p.addLine(to: $0) }; p.addLine(to: .init(x: g.size.width, y: g.size.height)) }
                    .fill(LinearGradient(colors: [tint.opacity(0.45), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                Path { p in p.move(to: first); points.dropFirst().forEach { p.addLine(to: $0) } }.stroke(tint, lineWidth: 1.3)
            }
        }
        .accessibilityHidden(true)
    }
}

/// One bar for each core.
private struct Cores: View {
    let values: [Double]
    var body: some View {
        HStack(alignment: .bottom, spacing: 4) {
            ForEach(Array(values.enumerated()), id: \.offset) { _, v in
                GeometryReader { g in
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 3).fill(Theme.over(0.06))
                        RoundedRectangle(cornerRadius: 3).fill(Color(hex: 0x5AA9FF).opacity(0.45 + 0.55 * v)).frame(height: max(3, g.size.height * v))
                    }
                }
            }
        }
        .animation(Motion.off ? nil : .easeInOut(duration: 0.6), value: values)
        .accessibilityHidden(true)
    }
}
