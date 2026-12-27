import Foundation

/// An event in plain words: "lunch with sam tomorrow 1pm", "dentist 3 march at 10:30 for 45 min".
public struct Happening: Equatable, Sendable {
    public let title: String, start: Date, end: Date

    /// It needs a name and a time of day, and either a day or to start with "add" or "schedule".
    /// Anything less could just be a search.
    static func read(_ s: String, now: Date, calendar cal: Calendar) -> Happening? {
        var rest = s

        var asked = false
        if let m = rest.prefixMatch(of: /(?i)(?:add|create|make|schedule|put|book|new)(?: (?:a|an|the))?(?: new)?(?: (?:calendar )?event)?(?: (?:called|named|for))?:? +/) { asked = true; rest.removeSubrange(m.range) }
        if let m = rest.firstMatch(of: /(?i) (?:to|in|on|into) (?:my |the )?calendar$/) { asked = true; rest.removeSubrange(m.range) }

        // "for 45 min" at the end. Anywhere else it could be part of the name
        var minutes: Double?
        if let m = rest.firstMatch(of: /(?i) for (.+)$/), case let long = String(m.1), let l = Phrase.length(in: long), l.range == long.startIndex..<long.endIndex {
            minutes = l.seconds / 60
            rest.removeSubrange(m.range)
        }

        // "2-3:30pm", "from 14:00 to 15:00"
        var from: Int?, to: Int?
        let range = /(?i)(?:\b(?:from|at|between) )?\b(\d{1,2}(?::\d{2})?) ?(am|pm)? ?(?:-|–|to|until|till|and) ?(\d{1,2}(?::\d{2})?) ?(am|pm)?\b/
        let one = /(?i)(?:\b(?:at|from) |@ ?)?\b(noon|midday|midnight|\d{1,2}(?::\d{2})? ?(?:am|pm)|\d{1,2}:\d{2})\b/
        if let m = rest.firstMatch(of: range), m.2 != nil || m.4 != nil || (m.1.contains(":") && m.3.contains(":")) {
            let late = String(m.4 ?? m.2 ?? "").lowercased(), early = m.2.map { $0.lowercased() } ?? late
            guard var a = Calculator.clock(String(m.1).lowercased() + early)?.minutes, let b = Calculator.clock(String(m.3).lowercased() + late)?.minutes else { return nil }
            // "11-1pm" starts in the morning
            if m.2 == nil, a > b, a >= 720 { a -= 720 }
            from = a; to = b
            rest.replaceSubrange(m.range, with: " | ")
        } else if let m = rest.firstMatch(of: one) {
            from = Calculator.clock(String(m.1).lowercased())?.minutes
            rest.replaceSubrange(m.range, with: " | ")
        }
        guard let from else { return nil }

        guard let (day, named) = day(&rest, now, cal), asked || named else { return nil }
        func at(_ d: Date, _ minutes: Int) -> Date? { cal.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: d) }
        guard var start = at(day, from) else { return nil }
        if start <= now {
            // with no day given it's the next time it's that hour. "today at 9am" in the afternoon is a slip
            guard !named, let next = cal.date(byAdding: .day, value: 1, to: day), let s = at(next, from) else { return nil }
            start = s
        }
        var end = start.addingTimeInterval((minutes ?? 60) * 60)
        if let to { end = at(start, to) ?? end; if end <= start { end = cal.date(byAdding: .day, value: 1, to: end) ?? end } }
        guard end > start, end.timeIntervalSince(start) <= 86400 else { return nil }

        // the name is what's left, and it has to be in one piece
        let small: Set<String> = ["on", "at", "from", "for", "the", "-", "–", ","]
        let parts = rest.split(separator: "|").map { p in
            var w = p.split(whereSeparator: \.isWhitespace).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: ",\"“”")) }.filter { !$0.isEmpty }
            while let l = w.last, small.contains(l.lowercased()) { w.removeLast() }
            while let f = w.first, small.contains(f.lowercased()) { w.removeFirst() }
            return w.joined(separator: " ")
        }.filter { !$0.isEmpty }
        guard parts.count == 1, let title = parts.first, title.contains(where: \.isLetter), title.count <= 100,
              !title.lowercased().contains(/^(?:in|to|as|is|until|till|since|after|before|(?:what|when|who|where|how)(?:.s)?|days?|weeks?|hours?|time|weather)\b/) else { return nil }
        return Happening(title: title, start: start, end: end)
    }

    /// Takes the day out of the text. Today when there isn't one, and then the second part is false.
    private static func day(_ rest: inout String, _ now: Date, _ cal: Calendar) -> (Date, Bool)? {
        let today = cal.startOfDay(for: now)
        let word = /(?i)\b(?:on |next |this )?(today|tonight|tomorrow|mon(?:day)?|tue(?:s|sday)?|wed(?:nesday)?|thu(?:rs|rsday)?|fri(?:day)?|sat(?:urday)?|sun(?:day)?)\b/
        let month = "(?:jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)"
        let year = "(?:,? \\d{4})?"
        if let r = rest.range(of: "\\b(?:on )?(?:the )?(?:\\d{1,2}(?:st|nd|rd|th)?(?: of)? \(month)|\(month) \\d{1,2}(?:st|nd|rd|th)?|\\d{4}-\\d{1,2}-\\d{1,2})\\b\(year)", options: [.regularExpression, .caseInsensitive]) {
            var t = rest[r].lowercased()
            for p in ["on ", "the "] where t.hasPrefix(p) { t = String(t.dropFirst(p.count)) }
            guard let d = Calculator(now: now, timeZone: cal.timeZone).date(t), d >= today else { return nil }
            rest.replaceSubrange(r, with: " | ")
            return (d, true)
        }
        // the last one: "friday drinks thursday 6pm" is on thursday
        guard let m = rest.matches(of: word).last else { return (today, false) }
        let w = m.1.lowercased()
        var ahead = w == "tomorrow" ? 1 : 0
        if let n = Calculator.weekdays[w] { ahead = (n - cal.component(.weekday, from: now) + 7) % 7; if ahead == 0 { ahead = 7 } }
        rest.replaceSubrange(m.range, with: " | ")
        return cal.date(byAdding: .day, value: ahead, to: today).map { ($0, true) }
    }
}
