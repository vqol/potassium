import Foundation

/// Several numbers that travel together. They leave slowly, arrive slowly, never go past where they're going,
/// and can be sent somewhere else halfway without a jolt.
public struct Glide: Sendable {
    public var to: [Double]
    public private(set) var at: [Double]
    /// How fast each one is going, a second.
    public private(set) var speed: [Double]
    // each one follows a leader that is itself easing towards the end
    private var lead: [Double], leadSpeed: [Double]

    public init(_ start: [Double]) { to = start; at = start; lead = start; speed = start.map { _ in 0 }; leadSpeed = speed }

    public var resting: Bool { at == to }

    /// Straight there.
    public mutating func jump() { at = to; lead = to; speed = to.map { _ in 0 }; leadSpeed = speed }
    public mutating func put(_ i: Int, _ v: Double) { to[i] = v; at[i] = v; lead[i] = v; speed[i] = 0; leadSpeed[i] = 0 }

    /// A bigger pace is quicker. It's nine tenths of the way after about 6.7 / pace seconds.
    public mutating func step(_ time: Double, pace w: Double) {
        guard time > 0, !resting else { return }
        let n = max(1, Int((time * 480).rounded(.up))), dt = time / Double(n), e = exp(-w * dt)
        func follow(_ x: inout Double, _ v: inout Double, _ goal: Double) {
            let d = x - goal, k = v + w * d
            x = goal + (d + k * dt) * e
            v = (v - w * k * dt) * e
        }
        for _ in 0..<n { for i in at.indices { follow(&lead[i], &leadSpeed[i], to[i]); follow(&at[i], &speed[i], lead[i]) } }
        if at.indices.allSatisfy({ abs(at[$0] - to[$0]) < 0.06 && abs(lead[$0] - to[$0]) < 0.06 && abs(speed[$0]) < 1.5 }) { jump() }
    }
}
