import Foundation

extension Calculator {
    var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = timeZone
        c.locale = locale
        return c
    }

    // MARK: dates

    func dates(_ q: String) -> CalcAnswer? {
        let cal = calendar
        let today = cal.startOfDay(for: now)

        func count(_ from: Date, _ to: Date, _ tag: String) -> CalcAnswer {
            let days = cal.dateComponents([.day], from: from, to: to).day ?? 0
            let n = abs(days)
            var out = "\(format(Double(n))) day" + (n == 1 ? "" : "s")
            if days < 0 { out += " ago" }
            return CalcAnswer(input: q, inputTag: tag, output: out, outputTag: longDate(days < 0 && tag == "until" ? to : (tag == "since" ? from : to)), copy: "\(n)")
        }

        if let m = q.wholeMatch(of: /(?:how many )?(days|weeks) (?:until|till|to) (.+)/), let d = date(String(m.2)) {
            if m.1 == "weeks" {
                let days = cal.dateComponents([.day], from: today, to: d).day ?? 0
                return CalcAnswer(input: q, inputTag: "until", output: weeks(days), outputTag: longDate(d))
            }
            return count(today, d, "until")
        }
        if let m = q.wholeMatch(of: /(?:how many )?days since (.+)/), let d = date(String(m.1), past: true) {
            return count(d, today, "since")
        }
        if let m = q.wholeMatch(of: /(?:how many )?days between (.+) and (.+)/), let a = date(String(m.1)), let b = date(String(m.2)) {
            return count(min(a, b), max(a, b), "between")
        }
        if let m = q.wholeMatch(of: /(\d{1,5}) (day|week|month|year)s? (ago|from now|from today|after today)/), let n = Int(String(m.1)) {
            return shifted(today, by: m.3 == "ago" ? -n : n, unit: String(m.2), asked: q)
        }
        if let m = q.wholeMatch(of: /in (\d{1,5}) (day|week|month|year)s?/), let n = Int(String(m.1)) {
            return shifted(today, by: n, unit: String(m.2), asked: q)
        }
        if let m = q.wholeMatch(of: /(.+?)\s*([+-])\s*(\d{1,5}) (day|week|month|year)s?/), let d = date(String(m.1)), let n = Int(String(m.3)) {
            return shifted(d, by: m.2 == "-" ? -n : n, unit: String(m.4), asked: q)
        }
        if let m = q.wholeMatch(of: /(\w+) in (\d{1,4}) weeks?/), let wd = Self.weekdays[String(m.1)], let n = Int(String(m.2)) {
            guard let base = cal.date(byAdding: .day, value: 7 * n, to: today) else { return nil }
            let back = (cal.component(.weekday, from: base) - wd + 7) % 7
            guard let d = cal.date(byAdding: .day, value: -back, to: base) else { return nil }
            return CalcAnswer(input: q, inputTag: "date", output: longDate(d), outputTag: "answer")
        }
        return nil
    }

    private func weeks(_ days: Int) -> String {
        let w = abs(days) / 7, d = abs(days) % 7
        return "\(w) week\(w == 1 ? "" : "s")" + (d > 0 ? " \(d) day\(d == 1 ? "" : "s")" : "") + (days < 0 ? " ago" : "")
    }

    private func shifted(_ d: Date, by n: Int, unit: String, asked: String) -> CalcAnswer? {
        let part: Calendar.Component = unit == "day" ? .day : unit == "week" ? .weekOfYear : unit == "month" ? .month : .year
        guard let r = calendar.date(byAdding: part, value: n, to: d) else { return nil }
        return CalcAnswer(input: asked, inputTag: "date", output: longDate(r), outputTag: "answer")
    }

    func longDate(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = timeZone
        f.setLocalizedDateFormatFromTemplate(calendar.isDate(d, equalTo: now, toGranularity: .year) ? "EEEdMMMM" : "EEEdMMMMy")
        return f.string(from: d)
    }

    static let weekdays: [String: Int] = [
        "sunday": 1, "sun": 1, "monday": 2, "mon": 2, "tuesday": 3, "tue": 3, "tues": 3, "wednesday": 4, "wed": 4,
        "thursday": 5, "thu": 5, "thur": 5, "thurs": 5, "friday": 6, "fri": 6, "saturday": 7, "sat": 7,
    ]
    static let months: [String: Int] = {
        var m: [String: Int] = [:]
        for (i, n) in ["january", "february", "march", "april", "may", "june", "july", "august", "september", "october", "november", "december"].enumerated() {
            m[n] = i + 1
            m[String(n.prefix(3))] = i + 1
        }
        m["sept"] = 9
        return m
    }()

    /// "25 dec", "dec 25 2027", "25/12/2026", "2026-12-25", "friday", "tomorrow".
    /// A date with no year is the next one, or the last one when `past`.
    func date(_ raw: String, past: Bool = false) -> Date? {
        let cal = calendar
        let today = cal.startOfDay(for: now)
        let s = raw.trimmingCharacters(in: .whitespaces)
        switch s {
        case "today", "now": return today
        case "tomorrow": return cal.date(byAdding: .day, value: 1, to: today)
        case "yesterday": return cal.date(byAdding: .day, value: -1, to: today)
        case "christmas", "xmas": return dayMonth(25, 12, nil, past)
        case "christmas eve": return dayMonth(24, 12, nil, past)
        case "new year", "new years", "new year's day": return dayMonth(1, 1, nil, past)
        case "new year's eve", "new years eve", "nye": return dayMonth(31, 12, nil, past)
        case "halloween": return dayMonth(31, 10, nil, past)
        default: break
        }
        let bare = s.hasPrefix("next ") ? String(s.dropFirst(5)) : s.hasPrefix("last ") ? String(s.dropFirst(5)) : s
        if let wd = Self.weekdays[bare] {
            var ahead = (wd - cal.component(.weekday, from: today) + 7) % 7
            if ahead == 0 { ahead = 7 }
            if past || s.hasPrefix("last ") { ahead -= 7; if ahead == 0 { ahead = -7 } }
            return cal.date(byAdding: .day, value: ahead, to: today)
        }
        if let m = s.wholeMatch(of: /(\d{4})-(\d{1,2})-(\d{1,2})/) {
            return dayMonth(Int(m.3), Int(m.2), Int(m.1), past)
        }
        if let m = s.wholeMatch(of: /(\d{1,2})[\/.](\d{1,2})(?:[\/.](\d{2,4}))?/), let a = Int(m.1), let b = Int(m.2) {
            let monthFirst = locale.region?.identifier == "US"
            return dayMonth(monthFirst ? b : a, monthFirst ? a : b, year(m.3), past)
        }
        if let m = s.wholeMatch(of: /(\d{1,2})(?:st|nd|rd|th)?(?: of)? ([a-z]+)\.?,?(?: (\d{4}))?/), let mo = Self.months[String(m.2)] {
            return dayMonth(Int(m.1), mo, year(m.3), past)
        }
        if let m = s.wholeMatch(of: /([a-z]+)\.? (\d{1,2})(?:st|nd|rd|th)?,?(?: (\d{4}))?/), let mo = Self.months[String(m.1)] {
            return dayMonth(Int(m.2), mo, year(m.3), past)
        }
        return nil
    }

    private func year(_ s: Substring?) -> Int? {
        guard let s, let y = Int(s) else { return nil }
        return y < 100 ? 2000 + y : y
    }

    private func dayMonth(_ d: Int?, _ m: Int?, _ y: Int?, _ past: Bool) -> Date? {
        guard let d, let m, (1...12).contains(m), (1...31).contains(d) else { return nil }
        let cal = calendar
        let today = cal.startOfDay(for: now)
        let thisYear = cal.component(.year, from: now)
        func make(_ year: Int) -> Date? {
            guard let r = cal.date(from: DateComponents(year: year, month: m, day: d)), cal.component(.day, from: r) == d else { return nil }
            return r
        }
        if let y { return make(y) }
        // 29 feb needs a few tries
        for step in 0...8 {
            guard let r = make(past ? thisYear - step : thisYear + step) else { continue }
            if past ? r <= today : r >= today { return r }
        }
        return nil
    }

    // MARK: time zones

    func zones(_ q: String) -> CalcAnswer? {
        if let m = q.wholeMatch(of: /(?:time|now|the time|current time) in (.+)/), let z = Self.zone(String(m.1)) {
            return clockAnswer(now, z.zone, z.name, asked: q)
        }
        if let m = q.wholeMatch(of: /(.+) time/), let z = Self.zone(String(m.1)) {
            return clockAnswer(now, z.zone, z.name, asked: q)
        }
        guard let m = q.wholeMatch(of: /(\S+(?: ?[ap]m)?)(?: (?:in )?(.+?))? (?:in|to) (.+)/),
              let clock = Self.clock(String(m.1)), clock.explicit,
              let to = Self.zone(String(m.3)) else { return nil }
        var from = timeZone
        if let named = m.2 {
            guard let z = Self.zone(String(named)) else { return nil }
            from = z.zone
        }
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = from
        let day = cal.dateComponents([.year, .month, .day], from: now)
        guard let when = cal.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: clock.minutes / 60, minute: clock.minutes % 60)) else { return nil }
        return clockAnswer(when, to.zone, to.name, asked: q)
    }

    private func clockAnswer(_ d: Date, _ z: TimeZone, _ name: String, asked: String) -> CalcAnswer {
        let t = DateFormatter()
        t.locale = locale
        t.timeZone = z
        t.timeStyle = .short
        t.dateStyle = .none
        let day = DateFormatter()
        day.locale = locale
        day.timeZone = z
        day.setLocalizedDateFormatFromTemplate("EEEdMMM")
        return CalcAnswer(input: asked, inputTag: "time", output: t.string(from: d), outputTag: "\(name) · \(day.string(from: d).lowercased())", copy: t.string(from: d))
    }

    /// "3pm", "15:30", "3:30 pm". `explicit` is false for a bare number.
    static func clock(_ raw: String) -> (minutes: Int, explicit: Bool)? {
        let s = raw.replacing(" ", with: "")
        if s == "noon" || s == "midday" { return (720, true) }
        if s == "midnight" { return (0, true) }
        guard let m = s.wholeMatch(of: /(\d{1,2})(?::(\d{2}))?(am|pm)?/), var h = Int(m.1) else { return nil }
        let mins = m.2.flatMap { Int($0) } ?? 0
        if let half = m.3 {
            guard (1...12).contains(h) else { return nil }
            h = h % 12 + (half == "pm" ? 12 : 0)
        }
        guard h < 24, mins < 60 else { return nil }
        return (h * 60 + mins, m.2 != nil || m.3 != nil)
    }

    static func zone(_ raw: String) -> (zone: TimeZone, name: String)? {
        let s = raw.trimmingCharacters(in: .whitespaces)
        guard let id = zoneNames[s], let z = TimeZone(identifier: id) else { return nil }
        return (z, s)
    }

    private static let zoneNames: [String: String] = {
        var out: [String: String] = [:]
        for id in TimeZone.knownTimeZoneIdentifiers {
            if let city = id.split(separator: "/").last, id.contains("/") {
                out[city.lowercased().replacing("_", with: " ")] = id
            }
        }
        let more: [String: String] = [
            "utc": "GMT", "gmt": "GMT", "zulu": "GMT", "bst": "Europe/London", "uk": "Europe/London", "england": "Europe/London",
            "edinburgh": "Europe/London", "manchester": "Europe/London", "bristol": "Europe/London", "glasgow": "Europe/London", "cardiff": "Europe/London",
            "cet": "Europe/Paris", "cest": "Europe/Paris", "eet": "Europe/Helsinki", "france": "Europe/Paris", "germany": "Europe/Berlin",
            "munich": "Europe/Berlin", "hamburg": "Europe/Berlin", "frankfurt": "Europe/Berlin", "barcelona": "Europe/Madrid", "spain": "Europe/Madrid",
            "milan": "Europe/Rome", "italy": "Europe/Rome", "geneva": "Europe/Zurich",
            "est": "America/New_York", "edt": "America/New_York", "et": "America/New_York", "nyc": "America/New_York", "ny": "America/New_York",
            "boston": "America/New_York", "washington": "America/New_York", "miami": "America/New_York", "atlanta": "America/New_York", "philadelphia": "America/New_York",
            "cst": "America/Chicago", "cdt": "America/Chicago", "ct": "America/Chicago", "dallas": "America/Chicago", "houston": "America/Chicago", "austin": "America/Chicago",
            "mst": "America/Denver", "mdt": "America/Denver", "pst": "America/Los_Angeles", "pdt": "America/Los_Angeles", "pt": "America/Los_Angeles",
            "la": "America/Los_Angeles", "sf": "America/Los_Angeles", "san francisco": "America/Los_Angeles", "seattle": "America/Los_Angeles",
            "california": "America/Los_Angeles", "las vegas": "America/Los_Angeles", "san diego": "America/Los_Angeles", "hawaii": "Pacific/Honolulu",
            "ist": "Asia/Kolkata", "india": "Asia/Kolkata", "delhi": "Asia/Kolkata", "new delhi": "Asia/Kolkata", "mumbai": "Asia/Kolkata", "bangalore": "Asia/Kolkata",
            "jst": "Asia/Tokyo", "japan": "Asia/Tokyo", "osaka": "Asia/Tokyo", "kst": "Asia/Seoul", "korea": "Asia/Seoul",
            "china": "Asia/Shanghai", "beijing": "Asia/Shanghai", "shenzhen": "Asia/Shanghai", "abu dhabi": "Asia/Dubai", "tel aviv": "Asia/Jerusalem",
            "aest": "Australia/Sydney", "aedt": "Australia/Sydney", "canberra": "Australia/Sydney", "wellington": "Pacific/Auckland", "new zealand": "Pacific/Auckland",
            "rio": "America/Sao_Paulo", "brazil": "America/Sao_Paulo", "cape town": "Africa/Johannesburg", "hanoi": "Asia/Bangkok",
        ]
        out.merge(more) { _, new in new }
        return out
    }()
}
