import Testing
@testable import PotassiumCore

@Test func glideEasesBothWaysAndNeverOvershoots() {
    var g = Glide([100])
    g.to = [700]
    var path: [Double] = []
    while !g.resting, path.count < 400 { g.step(1 / 120, pace: 12); path.append(g.at[0]) }
    #expect(path.count < 200)
    #expect(path.last == 700)
    #expect(zip(path, path.dropFirst()).allSatisfy { $0 <= $1 } && path.allSatisfy { $0 <= 700 })
    let steps = zip(path, path.dropFirst()).map { $1 - $0 }, most = steps.max()!
    #expect(steps[0] < most * 0.05 && steps[path.count - 3] < most * 0.05)
}

/// The notch's own pace: nearly there in a third of a second, and the same whether frames are smooth or dropped.
@Test func glideIsQuickEvenWhenFramesAreLate() {
    for frame in [1.0 / 120, 1.0 / 20] {
        var g = Glide([0])
        g.to = [100]
        for _ in 0..<Int((0.35 / frame).rounded()) { g.step(frame, pace: 22) }
        #expect(g.at[0] > 90 && g.at[0] <= 100)
    }
}

@Test func glideTurnsRoundWithoutAJolt() {
    var g = Glide([100])
    g.to = [700]
    for _ in 0..<30 { g.step(1 / 120, pace: 12) }
    g.to = [100]
    let was = g.speed[0], top = g.at[0]
    g.step(1 / 120, pace: 13)
    #expect(abs(g.speed[0] - was) < was * 0.2)
    var most = top
    for _ in 0..<300 { g.step(1 / 120, pace: 13); most = max(most, g.at[0]); #expect(g.at[0] >= 100) }
    #expect(g.resting && most < 520)
}
