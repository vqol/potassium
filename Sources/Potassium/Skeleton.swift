import SwiftUI

/// Grey shapes where something is about to be, with a slow light passing over them.
struct Bone: View {
    var width: CGFloat?
    var height: CGFloat = 12
    var radius: CGFloat?

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: Motion.off)) { t in
            // timed by the clock, so every bone on screen shines together
            let at = Motion.off ? -1 : t.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.6) / 1.6 * 2.4 - 0.7
            RoundedRectangle(cornerRadius: radius ?? min(height / 2, 6), style: .continuous).fill(Theme.over(0.09))
                .overlay { RoundedRectangle(cornerRadius: radius ?? min(height / 2, 6), style: .continuous).fill(LinearGradient(stops: [.init(color: .clear, location: 0), .init(color: Theme.over(0.13), location: 0.5), .init(color: .clear, location: 1)], startPoint: .init(x: at - 0.4, y: 0.4), endPoint: .init(x: at + 0.4, y: 0.6))) }
        }
        .frame(width: width, height: height).accessibilityHidden(true)
    }
}

/// Lines of text that haven't arrived. Widths are parts of the space there is.
struct BoneLines: View {
    var widths: [Double] = [0.9, 0.7, 0.8]
    var height: CGFloat = 11, gap: CGFloat = 11
    var body: some View {
        GeometryReader { g in
            VStack(alignment: .leading, spacing: gap) { ForEach(widths.indices, id: \.self) { Bone(width: g.size.width * widths[$0], height: height) } }
        }
        .frame(height: CGFloat(widths.count) * (height + gap) - gap)
        .accessibilityElement().accessibilityLabel("loading")
    }
}
