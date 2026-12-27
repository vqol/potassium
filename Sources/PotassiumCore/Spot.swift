#if canImport(CoreGraphics)
import CoreGraphics
#endif
import Foundation

/// Somewhere on the screen a window can go. Measured from the top left, the way Accessibility does.
public enum Spot: String, CaseIterable, Sendable {
    case left = "left half", right = "right half", top = "top half", bottom = "bottom half"
    case topLeft = "top left corner", topRight = "top right corner", bottomLeft = "bottom left corner", bottomRight = "bottom right corner"
    case leftThird = "left third", middleThird = "middle third", rightThird = "right third"
    case fill = "maximise window", centre = "centre window"

    /// `window` is only used to keep its size when centring.
    public func frame(in s: CGRect, window: CGRect) -> CGRect {
        func part(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
            // both edges are rounded, so neighbours meet with no gap between them
            let l = (s.minX + s.width * x).rounded(), t = (s.minY + s.height * y).rounded()
            return CGRect(x: l, y: t, width: (s.minX + s.width * (x + w)).rounded() - l, height: (s.minY + s.height * (y + h)).rounded() - t)
        }
        switch self {
        case .left: return part(0, 0, 0.5, 1)
        case .right: return part(0.5, 0, 0.5, 1)
        case .top: return part(0, 0, 1, 0.5)
        case .bottom: return part(0, 0.5, 1, 0.5)
        case .topLeft: return part(0, 0, 0.5, 0.5)
        case .topRight: return part(0.5, 0, 0.5, 0.5)
        case .bottomLeft: return part(0, 0.5, 0.5, 0.5)
        case .bottomRight: return part(0.5, 0.5, 0.5, 0.5)
        case .leftThird: return part(0, 0, 1 / 3, 1)
        case .middleThird: return part(1 / 3, 0, 1 / 3, 1)
        case .rightThird: return part(2 / 3, 0, 1 / 3, 1)
        case .fill: return part(0, 0, 1, 1)
        case .centre:
            let w = min(window.width, s.width), h = min(window.height, s.height)
            return CGRect(x: (s.midX - w / 2).rounded(), y: (s.midY - h / 2).rounded(), width: w, height: h)
        }
    }

    /// The screen that holds most of the window, or the nearest when it's off all of them.
    public static func screen(of w: CGRect, in screens: [CGRect]) -> Int? {
        func shared(_ s: CGRect) -> Double { let i = s.intersection(w); return i.isNull ? 0 : i.width * i.height }
        func away(_ s: CGRect) -> Double { hypot(s.midX - w.midX, s.midY - w.midY) }
        return screens.indices.max { a, b in
            let x = shared(screens[a]), y = shared(screens[b])
            return x != y ? x < y : away(screens[a]) > away(screens[b])
        }
    }

    /// The same place and share of another screen.
    public static func carry(_ w: CGRect, from a: CGRect, to b: CGRect) -> CGRect {
        let width = min(w.width / a.width, 1) * b.width, height = min(w.height / a.height, 1) * b.height
        let x = b.minX + (w.minX - a.minX) / a.width * b.width, y = b.minY + (w.minY - a.minY) / a.height * b.height
        return CGRect(x: min(max(x, b.minX), b.maxX - width).rounded(), y: min(max(y, b.minY), b.maxY - height).rounded(), width: width.rounded(), height: height.rounded())
    }
}
