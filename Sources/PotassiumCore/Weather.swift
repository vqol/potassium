import Foundation

/// A forecast from Open-Meteo.
public struct Forecast: Equatable, Sendable {
    public struct Hour: Equatable, Sendable { public let at: Date, temp: Int, rain: Int, code: Int }
    public let temp: Int, code: Int, day: Bool
    public let hours: [Hour]
    public let high: Int?, low: Int?
    public let sunsets: [Date]

    public init?(_ data: Data) {
        struct Raw: Decodable {
            struct Now: Decodable { let temperature_2m: Double, weather_code: Int, is_day: Int }
            struct Hours: Decodable { let time: [Double], temperature_2m: [Double?], precipitation_probability: [Double?], weather_code: [Int?] }
            struct Days: Decodable { let temperature_2m_max: [Double?], temperature_2m_min: [Double?], sunset: [Double?] }
            let current: Now, hourly: Hours, daily: Days
        }
        guard let r = try? JSONDecoder().decode(Raw.self, from: data), r.current.temperature_2m.isFinite, abs(r.current.temperature_2m) < 200 else { return nil }
        func whole(_ d: Double?) -> Int? { d.flatMap { abs($0) < 1000 ? Int($0.rounded()) : nil } }
        temp = whole(r.current.temperature_2m) ?? 0
        code = r.current.weather_code
        day = r.current.is_day == 1
        let h = r.hourly, n = min(h.time.count, h.temperature_2m.count, h.precipitation_probability.count, h.weather_code.count)
        hours = (0..<n).compactMap { i in whole(h.temperature_2m[i]).map { Hour(at: Date(timeIntervalSince1970: h.time[i]), temp: $0, rain: whole(h.precipitation_probability[i]) ?? 0, code: h.weather_code[i] ?? 0) } }
        high = whole(r.daily.temperature_2m_max.first ?? nil)
        low = whole(r.daily.temperature_2m_min.first ?? nil)
        sunsets = r.daily.sunset.compactMap { $0.map { Date(timeIntervalSince1970: $0) } }
    }

    public static func isWet(_ code: Int) -> Bool { (51...67).contains(code) || (80...82).contains(code) || code >= 95 }

    public func next(_ now: Date, _ count: Int) -> [Hour] { Array(hours.filter { $0.at > now }.prefix(count)) }

    /// "rain at 14:00", "rain until 16:00", or what the sky is doing.
    public func line(_ now: Date, time: (Date) -> String) -> String {
        let soon = next(now, 12)
        func wet(_ h: Hour) -> Bool { h.rain >= 50 || Self.isWet(h.code) }
        if Self.isWet(code) { return soon.first { !wet($0) }.map { "rain until " + time($0.at) } ?? "rain all day" }
        if let r = soon.first(where: wet) { return "rain at " + time(r.at) }
        return Self.words(code)
    }

    public static func words(_ code: Int) -> String {
        switch code {
        case 0: "clear"
        case 1, 2: "some cloud"
        case 3: "cloudy"
        case 45, 48: "fog"
        case 51...67, 80...82: "rain"
        case 71...77, 85, 86: "snow"
        case 95...: "storms"
        default: "cloudy"
        }
    }

    public static func symbol(_ code: Int, day: Bool) -> String {
        switch code {
        case 0: day ? "sun.max" : "moon.stars"
        case 1, 2: day ? "cloud.sun" : "cloud.moon"
        case 45, 48: "cloud.fog"
        case 51...67, 80...82: "cloud.rain"
        case 71...77, 85, 86: "cloud.snow"
        case 95...: "cloud.bolt.rain"
        default: "cloud"
        }
    }
}
