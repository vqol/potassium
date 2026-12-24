/// What to draw for a weather code. Every amount is 0 to 1.
public struct SkyLook: Equatable, Sendable {
    public var cover = 0.0, rain = 0.0, snow = 0.0, fog = 0.0, storm = false, day = true

    public init(code: Int, day: Bool) {
        self.day = day
        switch code {
        case 0: cover = 0
        case 1: cover = 0.28
        case 2: cover = 0.50
        case 45, 48: (cover, fog) = (0.9, 1)
        case 51...57: (cover, rain) = (0.80, 0.30)
        case 58...62, 66: (cover, rain) = (0.88, 0.50)
        case 63, 64: (cover, rain) = (0.95, 0.75)
        case 65, 67: (cover, rain) = (1, 1)
        case 71, 72, 77: (cover, snow) = (0.80, 0.40)
        case 73, 74: (cover, snow) = (0.90, 0.70)
        case 75, 76: (cover, snow) = (1, 1)
        // showers come with gaps, so the sun gets through
        case 80: (cover, rain) = (0.52, 0.45)
        case 81: (cover, rain) = (0.62, 0.70)
        case 82: (cover, rain) = (0.80, 1)
        case 85: (cover, snow) = (0.55, 0.50)
        case 86: (cover, snow) = (0.75, 0.90)
        case 95...: (cover, rain, storm) = (1, 0.95, true)
        default: cover = 0.88
        }
    }
}
