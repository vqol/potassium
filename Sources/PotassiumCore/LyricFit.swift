/// How the lyric beside the closed notch fits the gap before the menu bar icons.
public struct LyricFit: Equatable, Sendable {
    public let wing: Double, size: Double, limit: Int

    /// Nil when there's too little room to read anything.
    public init?(free: Double) {
        let w = min(320, free.rounded(.down))
        guard w >= 92 else { return nil }
        wing = w
        size = w >= 210 ? 15 : w >= 150 ? 14 : 12.5
        limit = max(8, Int((w - 22) / (size * 0.7)))
    }
    public var width: Double { wing - 22 }
}
