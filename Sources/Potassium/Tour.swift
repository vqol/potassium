import IOKit.ps
import SwiftUI

/// "What you get". Everything that moves stops with Reduce Motion or the pause button.
struct Tour: View {
    @State private var paused = Motion.off
    private let faint = Color(hex: 0x6F6F78)

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: paused)) { t in
            let now = paused && Motion.off ? 0 : t.date.timeIntervalSinceReferenceDate
            ZStack(alignment: .topLeading) {
                key(now).cell(0, 0, 333, 150)
                hotkeys(now).cell(333, 0, 334, 150)
                music(now).cell(667, 0, 333, 462, right: false)
                extensions(now).cell(0, 150, 333, 462, bottom: false)
                middle(now).cell(333, 150, 334, 312)
                lock.cell(333, 462, 334, 150, bottom: false)
                price.cell(667, 462, 333, 150, right: false, bottom: false)
                footer.frame(width: 1000, height: 60).offset(y: 612)
            }
            .frame(width: 1000, height: 672, alignment: .topLeading)
        }
    }

    private func bob(_ now: Double, _ period: Double, _ shift: Double, _ by: CGFloat = 5) -> CGFloat { by * CGFloat(sin((now + shift) / period * 2 * .pi)) }

    private func words(_ title: String, _ sub: String, _ size: CGFloat = 27, soon: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 10) { Text(title).font(.system(size: size, weight: .semibold)).tracking(-0.6); if soon { Soon() } }
            Text(sub).font(.system(size: 13)).foregroundStyle(faint)
        }
        .lineLimit(1).padding(.leading, 30).padding(.bottom, 22).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
    }

    private func key(_ now: Double) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear.overlay(alignment: .topLeading) {
                Ellipse().fill(RadialGradient(colors: [Theme.over(0.13), .clear], center: .center, startRadius: 0, endRadius: 120)).frame(width: 300, height: 170).rotationEffect(.degrees(-24)).offset(x: 90, y: -90)
            }
            Color.clear.overlay(alignment: .topLeading) { Drawing("icon.png").aspectRatio(contentMode: .fit).frame(width: 165).offset(x: 165, y: -4 + bob(now, 7, 0)) }
            words(Store.shared.prefs.launcherKey.spoken, "opens it, anywhere")
        }
    }

    private func hotkeys(_ now: Double) -> some View {
        ZStack(alignment: .topLeading) {
            Group {
                k("key-opt.png", 52, 168, -18, bob(now, 6.2, 1))
                k("key-v.png", 56, 282, -8, bob(now, 7.4, 3))
                k("key-her.png", 80, 214, 14, bob(now, 6.8, 2))
                k("key-cmd.png", 54, 284, 72, bob(now, 5.8, 4))
                k("key-space.png", 92, 192, 104, bob(now, 8.1, 2))
            }
            words("hotkeys", "for any command")
        }
    }
    private func k(_ name: String, _ w: CGFloat, _ x: CGFloat, _ y: CGFloat, _ dy: CGFloat) -> some View { Drawing(name).aspectRatio(contentMode: .fit).frame(width: w).offset(x: x, y: y + dy) }

    private func music(_ now: Double) -> some View {
        ZStack(alignment: .topLeading) {
            Canvas { c, _ in
                let base = [3, 5, 4, 7, 9, 8, 12, 15, 13, 10, 14, 18, 21, 17, 13, 16, 12, 9, 11, 7, 5, 4]
                var dim = Path(), lit = Path()
                for x in 0..<22 {
                    let swing = now == 0 ? 0 : sin(now * (2.2 + Double(x % 4) * 0.5) + Double(x) * 1.7) * 3.4
                    let high = max(1, min(22, base[x] + Int(swing.rounded())))
                    for y in 0..<22 {
                        let r = CGRect(x: CGFloat(x) * 13 + 5, y: CGFloat(21 - y) * 13 + 5, width: 3, height: 3)
                        if y < high { lit.addEllipse(in: r) } else { dim.addEllipse(in: r) }
                    }
                }
                c.fill(dim, with: .color(.white.opacity(0.14)))
                c.fill(lit, with: .color(.white))
            }
            .frame(width: 286, height: 286).offset(x: 24, y: 26)
            Text("spotify, apple music, tidal, youtube and the rest").font(.system(size: 11)).foregroundStyle(faint).padding(.leading, 30).padding(.bottom, 82).frame(maxHeight: .infinity, alignment: .bottomLeading)
            words("any music app", "art, controls and lyrics in the notch", 30, soon: true)
        }
    }

    private func extensions(_ now: Double) -> some View {
        ZStack(alignment: .topLeading) {
            Drawing("tiles.png").aspectRatio(contentMode: .fit).frame(width: 350).offset(x: -8, y: 30 + bob(now, 8, 0))
            Text("extensions").font(.system(size: 11, weight: .semibold)).tracking(0.4).foregroundStyle(faint).padding(.leading, 30).padding(.bottom, 86).frame(maxHeight: .infinity, alignment: .bottomLeading)
            words("17 on the way", "download only what you use.", soon: true)
        }
    }

    private func middle(_ now: Double) -> some View {
        ZStack(alignment: .topLeading) {
            Drawing("ribbons.jpg").aspectRatio(contentMode: .fill).frame(width: 334, height: 312).scaleEffect(1.08).offset(x: bob(now, 16, 0, 9), y: bob(now, 21, 3, 6))
            LinearGradient(stops: [.init(color: Color(hex: 0x08080A, 0.55), location: 0), .init(color: Color(hex: 0x08080A, 0.05), location: 0.26), .init(color: Color(hex: 0x08080A, 0.15), location: 0.46), .init(color: Color(hex: 0x08080A, 0.93), location: 0.86)], startPoint: .top, endPoint: .bottom)
            HStack(spacing: 9) { Drawing("eyes-white.svg").frame(width: 22, height: 22); Text("potassium").font(.system(size: 16, weight: .semibold)) }.offset(x: 30, y: 30)
            VStack(alignment: .trailing, spacing: 0) { Text("tour"); Text("[\(Updates.version)]") }.font(.system(size: 11.5, weight: .bold, design: .monospaced)).padding(.trailing, 28).padding(.top, 26).frame(maxWidth: .infinity, alignment: .topTrailing)
            VStack(alignment: .leading, spacing: 8) {
                Text("what you get").font(.system(size: 34, weight: .bold)).tracking(-1.2)
                Text("a quick look inside. all of it is free, and none of it needs an account.").font(.system(size: 14)).lineSpacing(3).foregroundStyle(Color(hex: 0xD6D6DC))
            }
            .padding(.leading, 30).padding(.trailing, 26).padding(.bottom, 30).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
        }
    }

    private var lock: some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 6) {
                Text(Date().formatted(date: .omitted, time: .shortened)).font(.system(size: 34, weight: .semibold)).tracking(-1.4).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 4)
                chip(.cloud, "weather")
                if let b = Self.battery { chip(text: "\(b)%", "battery") } else { chip(.bolt, "battery") }
                chip(.calendar, "next up")
            }
            .frame(height: 42).padding(.leading, 30).padding(.trailing, 22).padding(.top, 18)
            words("lock screen", "widgets, music and lyrics", soon: true)
        }
    }

    private func chip(_ g: Glyph? = nil, text: String = "", _ label: String) -> some View {
        VStack(spacing: 2) {
            if let g { Icon(g, 14) } else { Text(text).font(.system(size: 13.5, weight: .semibold)) }
            Text(label).font(.system(size: 9)).foregroundStyle(Theme.dim)
        }
        .frame(width: 52, height: 42).background(LinearGradient(colors: [Theme.over(0.14), Theme.over(0.06)], startPoint: .top, endPoint: .bottom), in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(LinearGradient(colors: [Theme.over(0.32), Theme.over(0.12)], startPoint: .top, endPoint: .center)))
    }

    private static let battery: Int? = {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(), let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for s in list { if let d = IOPSGetPowerSourceDescription(info, s)?.takeUnretainedValue() as? [String: Any], let n = d[kIOPSCurrentCapacityKey] as? Int { return n } }
        return nil
    }()

    private var price: some View {
        ZStack(alignment: .topLeading) {
            Color.clear.overlay(alignment: .topLeading) { Beam().fill(LinearGradient(colors: [Theme.over(0.11), .clear], startPoint: .top, endPoint: .bottom)).frame(width: 130, height: 170).blur(radius: 5).offset(x: 4, y: -30) }
            VStack(spacing: 0) {
                item(.search, "file search", "⌥⌘F")
                item(.window, "switch windows", "free")
                item(.calc, "calculator", "free")
                item(.smile, "emoji", "free")
                item(.clip, "clipboard history", "soon")
            }
            .frame(width: 172).padding(.trailing, 22).padding(.top, 18).frame(maxWidth: .infinity, alignment: .topTrailing)
            words("£0", "no account")
        }
    }
    private func item(_ g: Glyph, _ name: String, _ right: String) -> some View {
        HStack(spacing: 8) { Tile(glyph: g, size: 17); Text(name).lineLimit(1); Spacer(minLength: 2); Text(right).font(.system(size: 11)).foregroundStyle(faint) }.font(.system(size: 12)).frame(height: 23).opacity(right == "soon" ? 0.6 : 1)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 7) {
                Text("what you get").font(.system(size: 11.5)).foregroundStyle(Theme.dim)
                HStack(spacing: 6) { ForEach(0..<5, id: \.self) { i in Capsule().fill(i == 0 ? Color(hex: 0xF4F4F6) : Theme.over(0.16)).frame(width: i == 0 ? 46 : 14, height: 3) } }
            }
            Spacer()
            square("back", nil, strong: false, width: 63) { SetupWindow.go(0) }
            square("continue", .arrow, strong: true, width: 108) { SetupWindow.go(2) }.keyboardShortcut(.defaultAction)
            Button { paused.toggle(); Feedback.tap() } label: {
                Group { if paused { Icon(.play, 13) } else { HStack(spacing: 3) { Capsule().frame(width: 2.5, height: 11); Capsule().frame(width: 2.5, height: 11) } } }
                    .frame(width: 40, height: 34).background(Theme.over(0.08), in: .rect(cornerRadius: 11)).contentShape(.rect)
            }
            .buttonStyle(Press()).accessibilityLabel(paused ? "play" : "pause")
        }
        .padding(.leading, 30).padding(.trailing, 14).frame(height: 60).background(Theme.setup)
        .overlay(alignment: .top) { Rectangle().fill(Theme.over(0.075)).frame(height: 1) }
    }

    private func square(_ t: String, _ g: Glyph?, strong: Bool, width: CGFloat, _ act: @escaping () -> Void) -> some View {
        Button(action: act) {
            HStack(spacing: 9) { Text(t).font(.system(size: 13, weight: .semibold)); if let g { Icon(g, 13) } }
                .foregroundStyle(strong ? Theme.onAccent : Theme.text).frame(width: width, height: 34).background(strong ? Color(hex: 0xF4F4F6) : Theme.over(0.08), in: .rect(cornerRadius: 11)).contentShape(.rect)
        }
        .buttonStyle(Press())
    }
}

private struct Beam: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: .init(x: r.width * 0.38, y: 0))
        p.addLine(to: .init(x: r.width * 0.62, y: 0))
        p.addLine(to: .init(x: r.width, y: r.height))
        p.addLine(to: .init(x: 0, y: r.height))
        p.closeSubpath()
        return p
    }
}

private extension View {
    func cell(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, right: Bool = true, bottom: Bool = true) -> some View {
        frame(width: w, height: h, alignment: .topLeading).clipped()
            .overlay(alignment: .trailing) { if right { Rectangle().fill(Theme.over(0.075)).frame(width: 1) } }
            .overlay(alignment: .bottom) { if bottom { Rectangle().fill(Theme.over(0.075)).frame(height: 1) } }
            .accessibilityElement(children: .combine).offset(x: x, y: y)
    }
}
