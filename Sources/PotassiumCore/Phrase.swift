import Foundation

/// What a plain sentence is asking for: "create a timer for 3 mins", "keep my mac awake for 2 hours".
/// All of it is worked out here, on the Mac, without any ai.
public enum Phrase: Equatable, Sendable {
    /// In seconds. The label is empty when none was given.
    case timer(Double, String)
    case stopTimers
    /// Nil is until it's switched off.
    case awake(Double?)
    case sleepAgain
    case volume(Int)
    case louder, quieter
    case mute(Bool)
    case dark(Bool)
    case play(Bool)
    case download(String)
    case define(String)
    case event(Happening)
    /// One of the launcher's own commands.
    case command(String)

    public static func read(_ raw: String, now: Date = Date(), calendar: Calendar = .current) -> Phrase? {
        let text = tidy(raw)
        guard text.count > 1, text.count < 200 else { return nil }
        return timing(text, now, calendar) ?? sound(text) ?? simple(text) ?? Happening.read(text, now: now, calendar: calendar).map { .event($0) }
    }

    // MARK: getting it ready

    private static func tidy(_ raw: String) -> String {
        var t = raw.trimmingCharacters(in: .whitespacesAndNewlines).replacing("’", with: "'")
        while let l = t.last, "?!.,".contains(l) { t.removeLast() }
        var again = true
        while again {
            again = false
            for p in ["hey potassium", "potassium", "hey", "please", "can you", "could you", "would you", "will you", "i want to", "i want you to", "i'd like to", "i need to", "let's", "just"] where t.lowercased().hasPrefix(p + " ") {
                t = String(t.dropFirst(p.count)).trimmingCharacters(in: CharacterSet(charactersIn: " ,"))
                again = true
            }
        }
        for p in [" please", " for me", " now"] where t.lowercased().hasSuffix(p) { t = String(t.dropLast(p.count)) }
        return t
    }

    // MARK: timers and staying awake

    private static let small: [String: Double] = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10, "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14,
                                                  "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19, "couple": 2]
    private static let tens: [String: Double] = ["twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "ninety": 90]

    private struct Word { let text: String, range: Range<String.Index>; var number: Double? { Double(text.replacing(",", with: ".")) } }

    private static func words(_ s: String) -> [Word] {
        s.matches(of: /[0-9]+(?:[.,][0-9]+)?|[A-Za-z']+/).map { Word(text: $0.output.lowercased(), range: $0.range) }
    }

    private static func unit(_ w: String, digits: Bool) -> Double? {
        switch w {
        case "s": digits ? 1 : nil
        case "m": digits ? 60 : nil
        case "h": digits ? 3600 : nil
        case "sec", "secs", "second", "seconds": 1
        case "min", "mins", "minute", "minutes": 60
        case "hr", "hrs", "hour", "hours": 3600
        default: nil
        }
    }

    /// The first length of time in it: "3 mins", "1h30m", "an hour and a half", "1:30".
    static func length(in s: String) -> (seconds: Double, range: Range<String.Index>)? {
        if let m = s.firstMatch(of: /\b(\d{1,2}):([0-5]\d)(?::([0-5]\d))?\b(?!\s*(?:am|pm))/) {
            let a = Double(m.1)!, b = Double(m.2)!
            return (m.3.map { a * 3600 + b * 60 + Double($0)! } ?? a * 60 + b, m.range)
        }
        let w = words(s)
        for start in w.indices {
            var i = start, total = 0.0, end: Int?, last = 0.0
            while i < w.count {
                var j = i
                if end != nil, w[j].text == "and" { j += 1 }
                guard j < w.count else { break }
                // "an hour and a half"
                if end != nil, w[j].text == "a", j + 1 < w.count, w[j + 1].text == "half", j > i { total += last / 2; end = j + 1; break }
                guard let (n, after, digits) = amount(w, j) else { break }
                guard after < w.count, let u = unit(w[after].text, digits: digits) else {
                    // "1h30"
                    if end == i - 1, last == 3600, digits, j == i, s[w[i - 1].range.upperBound..<w[i].range.lowerBound].isEmpty { total += n * 60; end = i }
                    break
                }
                // each part is smaller than the one before
                guard end == nil || u < last else { break }
                total += n * u; last = u; end = after; i = after + 1
            }
            if let end, total > 0 { return (total, w[start].range.lowerBound..<w[end].range.upperBound) }
        }
        return nil
    }

    /// A number at that word, and the word after it.
    private static func amount(_ w: [Word], _ i: Int) -> (Double, Int, Bool)? {
        func next(_ n: Int, _ t: String) -> Bool { n < w.count && w[n].text == t }
        if let n = w[i].number { return next(i + 1, "and") && next(i + 2, "a") && next(i + 3, "half") ? (n + 0.5, i + 4, false) : (n, i + 1, true) }
        if w[i].text == "half" { return (0.5, next(i + 1, "a") || next(i + 1, "an") ? i + 2 : i + 1, false) }
        if w[i].text == "quarter" { return (0.25, next(i + 1, "of") ? i + 3 : next(i + 1, "a") || next(i + 1, "an") ? i + 2 : i + 1, false) }
        if w[i].text == "a" || w[i].text == "an" {
            if next(i + 1, "quarter") || next(i + 1, "half") { return amount(w, i + 1) }
            if next(i + 1, "couple") { return (2, next(i + 2, "of") ? i + 3 : i + 2, false) }
            return (1, i + 1, false)
        }
        var n = small[w[i].text], j = i + 1
        if n == nil, let t = tens[w[i].text] {
            n = t
            if j < w.count, let s = small[w[j].text], s < 10 { n = t + s; j += 1 }
        }
        guard let n else { return nil }
        return next(j, "and") && next(j + 1, "a") && next(j + 2, "half") ? (n + 0.5, j + 3, false) : (n, j, false)
    }

    /// "at 5pm", "until 17:30": how long until then.
    private static func clock(in s: String, _ now: Date, _ cal: Calendar) -> (seconds: Double, range: Range<String.Index>)? {
        let low = s.lowercased()
        guard low.count == s.count, let m = low.firstMatch(of: /\b(?:at|until|till|til|for)\s+(noon|midday|midnight|\d{1,2}(?::\d{2})?\s*(?:am|pm)?)\b/), let c = Calculator.clock(String(m.1)), c.explicit else { return nil }
        let t = cal.dateComponents([.hour, .minute, .second], from: now)
        let gone = ((t.hour ?? 0) * 60 + (t.minute ?? 0)) * 60 + (t.second ?? 0)
        var left = c.minutes * 60 - gone
        if left <= 0 { left += 86400 }
        let a = low.distance(from: low.startIndex, to: m.range.lowerBound), b = low.distance(from: low.startIndex, to: m.range.upperBound)
        return (Double(left), s.index(s.startIndex, offsetBy: a)..<s.index(s.startIndex, offsetBy: b))
    }

    /// The day a time belongs to: right before it, right after it, or straight after "remind me".
    /// Anywhere else it's part of what to be reminded about.
    private static func day(in s: String, by clock: Range<String.Index>, _ now: Date, _ cal: Calendar) -> (date: Date, range: Range<String.Index>)? {
        let name = /(?i)\b(?:on |next |this )?(today|tonight|tomorrow|mon(?:day)?|tue(?:s|sday)?|wed(?:nesday)?|thu(?:rs|rsday)?|fri(?:day)?|sat(?:urday)?|sun(?:day)?)\b/
        for m in s.matches(of: name) {
            let before = m.range.upperBound <= clock.lowerBound && s[m.range.upperBound..<clock.lowerBound].allSatisfy(\.isWhitespace)
            let after = m.range.lowerBound >= clock.upperBound && s[clock.upperBound..<m.range.lowerBound].allSatisfy { $0.isWhitespace || $0 == "," }
            let first = s[..<m.range.lowerBound].lowercased().trimmingCharacters(in: .whitespaces) == "remind me"
            guard before || after || first else { continue }
            let today = cal.startOfDay(for: now), w = m.1.lowercased()
            var ahead = w == "tomorrow" ? 1 : 0
            if let n = Calculator.weekdays[w] { ahead = (n - cal.component(.weekday, from: now) + 7) % 7; if ahead == 0 { ahead = 7 } }
            return cal.date(byAdding: .day, value: ahead, to: today).map { ($0, m.range) }
        }
        return nil
    }

    private static func timing(_ s: String, _ now: Date, _ cal: Calendar) -> Phrase? {
        let low = s.lowercased(), has = Set(words(s).map(\.text))
        let nap = low.contains("awake") || low.contains("caffeinate") || low.contains(/\b(?:don't|do not|dont|stop) (?:let )?(?:my |the )?(?:mac |screen |computer )?(?:from )?(?:go to |going to )?sleep(?:ing)?\b/)
        let timer = !has.isDisjoint(with: ["timer", "timers", "countdown", "alarm"]), remind = has.contains("remind") || has.contains("reminder") || low.hasPrefix("wake me")

        if nap {
            if low.contains(/\b(?:stop|don't|dont|turn off|cancel|end)\b.*\b(?:awake|caffeinate)\b|\bawake off\b/) { return .sleepAgain }
            if let l = clock(in: s, now, cal) ?? length(in: s) { return l.seconds >= 60 && l.seconds <= 86400 ? .awake(l.seconds) : nil }
            return low.contains("sleep") ? .awake(nil) : low.contains(/^(?:keep|stay)\b.*\bawake$/) ? .awake(nil) : nil
        }
        guard timer || remind else {
            // nothing but a length of time
            if let l = length(in: s), l.range == s.startIndex..<s.endIndex, !low.contains(":"), l.seconds <= 86400 { return .timer(l.seconds, "") }
            // "5 minute nap": a length written out, then what it's for. "5 minutes in seconds" is a sum
            if let m = s.firstMatch(of: /(?i)^\d+(?:\.\d+)?[ -](?:sec|second|min|minute|hr|hour) (?!(?:in|to|as|from|before|after|ago|until|till|per|and|is|are|or|x|sec|secs|second|seconds|min|mins|minute|minutes)\b)[a-z]/), let l = length(in: s), l.range.lowerBound == s.startIndex, l.range.upperBound < m.range.upperBound, l.seconds <= 86400 {
                return .timer(l.seconds, label(String(s[l.range.upperBound...])))
            }
            // "in 10 minutes call mum"
            if low.hasPrefix("in "), let l = length(in: s), s.distance(from: s.startIndex, to: l.range.lowerBound) == 3, l.seconds <= 86400 {
                let rest = String(s[l.range.upperBound...])
                return rest.contains(/[A-Za-z]/) ? .timer(l.seconds, label(rest)) : nil
            }
            return nil
        }
        if low.contains(/^(?:stop|cancel|end|clear|delete|remove|kill) (?:all )?(?:of )?(?:my |the )?(?:timers?|countdown|alarms?)$/) { return .stopTimers }
        var found = length(in: s) ?? clock(in: s, now, cal)
        // a time of day wins over the ":" in it
        if low.contains(/\bat\s+\d{1,2}:\d{2}/), let c = clock(in: s, now, cal) { found = c }
        var most = 86400.0, named: (date: Date, range: Range<String.Index>)?
        if let c = clock(in: s, now, cal), found?.range == c.range, let d = day(in: s, by: c.range, now, cal) {
            // the clock's own answer is the next time it's that hour, which is today or tomorrow
            let next = now.addingTimeInterval(c.seconds)
            guard let to = cal.date(byAdding: .day, value: cal.dateComponents([.day], from: cal.startOfDay(for: next), to: d.date).day ?? 0, to: next), to > now else { return nil }
            found = (to.timeIntervalSince(now), c.range)
            named = d
            most = 8 * 86400
        }
        // "timer 5" means minutes
        if found == nil, let w = words(s).first(where: { $0.number != nil }), let n = w.number { found = (n * 60, w.range) }
        guard let found, found.seconds >= 1, found.seconds <= most else { return nil }
        var rest = s
        // from the end, so the first range still fits once the second is gone
        for r in ([found.range] + (named.map { [$0.range] } ?? [])).sorted(by: { $0.lowerBound > $1.lowerBound }) { rest.replaceSubrange(r, with: " ") }
        if remind, let m = rest.firstMatch(of: /(?i)\b(?:to|about|that)\s+/) { return .timer(found.seconds, String(rest[m.range.upperBound...]).split(separator: " ").joined(separator: " ").trimming("in", "at", "after", "for")) }
        return .timer(found.seconds, label(rest))
    }

    private static let filler: Set<String> = ["a", "an", "the", "and", "for", "in", "of", "to", "at", "with", "on", "my", "me", "new", "called", "named", "labelled", "labeled", "about", "that", "up", "from", "long", "lasting", "it", "is", "as", "after", "until",
                                              "create", "make", "set", "start", "add", "begin", "run", "give", "put", "do", "get", "timer", "timers", "countdown", "count", "down", "alarm", "remind", "reminder", "wake", "please", "minute", "second", "hour", "call"]

    /// What's left once the asking is taken away.
    private static func label(_ rest: String) -> String {
        var w = rest.split(whereSeparator: { $0.isWhitespace || $0 == "," }).map { $0.trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'-–:.")) }.filter { !$0.isEmpty }
        while let f = w.first, filler.contains(f.lowercased()), !(f.lowercased() == "call" && w.count > 1) { w.removeFirst() }
        while let l = w.last, filler.contains(l.lowercased()) { w.removeLast() }
        return String(w.joined(separator: " ").prefix(60))
    }

    // MARK: sound

    private static func sound(_ s: String) -> Phrase? {
        let low = s.lowercased()
        if low.contains(/^(?:mute|silence)(?: (?:my |the )?(?:mac|sound|volume|audio|it|everything))?$|^(?:turn )?(?:the )?(?:sound|volume) off$|^turn off (?:the )?(?:sound|volume)$/), low != "mute" { return .mute(true) }
        if low.contains(/^unmute(?: (?:my |the )?(?:mac|sound|volume|audio|it))?$|^turn (?:the )?sound (?:back )?on$|^turn on (?:the )?sound$/), low != "unmute" { return .mute(false) }
        guard let m = low.firstMatch(of: /^(?:set |change |put |turn |make )?(?:my |the )?(?:mac's )?(?:volume|sound)(?: up| down| level)?(?: to| at)? (\d{1,3}|max|maximum|full|half|zero)(?: ?%| percent)?$/) else {
            if low.contains(/^turn (?:it|the (?:volume|sound|music)|(?:volume|sound|music)) up(?: a (?:bit|little))?$|^turn up (?:the )?(?:volume|sound|music)$|^(?:make it )?louder$/) { return .louder }
            if low.contains(/^turn (?:it|the (?:volume|sound|music)|(?:volume|sound|music)) down(?: a (?:bit|little))?$|^turn down (?:the )?(?:volume|sound|music)$|^(?:make it )?quieter$/) { return .quieter }
            return nil
        }
        let n = ["max": 100, "maximum": 100, "full": 100, "half": 50, "zero": 0][String(m.1)] ?? Int(m.1) ?? 101
        return n <= 100 ? .volume(n) : nil
    }

    // MARK: the rest

    private static func simple(_ s: String) -> Phrase? {
        let low = s.lowercased()
        if let m = s.firstMatch(of: /(?i)^download (?:this |the )?(?:file |link )?(?:from |at )?(https?:\/\/\S+)$/) { return .download(String(m.1)) }
        for r in [/^define (.+)$/, /^what does (.+) mean$/, /^what's (?:the )?(?:meaning|definition) of (.+)$/, /^(?:what is the |the )?(?:meaning|definition) of (.+)$/] {
            if let m = low.firstMatch(of: r) { return .define(String(m.1).trimmingCharacters(in: CharacterSet(charactersIn: "\"“”'"))) }
        }
        if low.contains(/^(?:turn on|switch to|enable|use|go|make it|switch on) dark(?: mode| theme)?$|^dark mode on$|^(?:turn off|disable|switch off) light mode$/) { return .dark(true) }
        if low.contains(/^(?:turn on|switch to|enable|use|go|make it|switch on) light(?: mode| theme)?$|^light mode on$|^dark mode off$|^(?:turn off|disable|switch off) dark mode$/) { return .dark(false) }
        if low.contains(/^(?:pause|stop) (?:the |my |this )?(?:music|song|playback|track)$/) { return .play(false) }
        if low.contains(/^(?:play|resume|unpause|start) (?:the |my |this |some )?(?:music|song|playback|track)$/) { return .play(true) }
        for (r, id) in commands where low.contains(r) { return .command("command:" + id) }
        return nil
    }

    nonisolated(unsafe) private static let commands: [(Regex<Substring>, String)] = [
        (/^(?:skip|play the next|go to the next|next)(?: this| the)? (?:song|track)$/, "next"),
        (/^(?:go back a|play the last|play the previous|go to the previous|last|previous) (?:song|track)$/, "previous"),
        (/^lock (?:my |the |this )?(?:mac|screen|computer|laptop)$/, "lock"),
        (/^(?:put (?:my |the |this )?(?:mac|computer|laptop) to sleep|go to sleep)$/, "sleep"),
        (/^(?:turn off|switch off) (?:my |the )?(?:screen|display)$/, "sleepdisplay"),
        (/^(?:restart|reboot) (?:my |the |this )?(?:mac|computer|laptop)$/, "restart"),
        (/^(?:shut down|turn off|switch off) (?:my |the |this )?(?:mac|computer|laptop)$/, "shutdown"),
        (/^empty (?:my |the )(?:bin|trash)$/, "emptybin"),
        (/^take a (?:screenshot|screen shot)$/, "shot"),
        (/^(?:take|make|write|start|create) (?:a |a new )?note$/, "newnote"),
        (/^(?:mute|unmute) my (?:mic|microphone)$/, "mic"),
        (/^(?:what's|what is|how's|how is) (?:the |my )?weather(?: like)?(?: today| outside)?$|^(?:will it|is it going to|is it) rain(?:ing)?(?: today| later)?$|^how (?:cold|hot|warm) is it(?: outside| today)?$/, "weather"),
        (/^(?:what's|what is) my battery(?: at| level)?$|^how much (?:battery|charge)(?: is left| do i have(?: left)?| have i got(?: left)?)?$/, "batteries"),
        (/^(?:what's|what is) my ip(?: address)?$/, "ip"),
        (/^how fast is my (?:internet|wifi|wi-fi|connection)$|^test my (?:internet|wifi|wi-fi|connection)(?: speed)?$/, "speed"),
        (/^(?:what's|what is|when is|when's) my next (?:meeting|event|call)$/, "event"),
        (/^(?:put|move|snap|send|tile) (?:this |the |my )?window (?:to |on )?(?:the )?left(?: half| side)?$/, "tile-left"),
        (/^(?:put|move|snap|send|tile) (?:this |the |my )?window (?:to |on )?(?:the )?right(?: half| side)?$/, "tile-right"),
        (/^(?:maximise|maximize) (?:this |the |my )window$|^make (?:this |the |my )window (?:bigger|full size|fill the screen)$/, "tile-fill"),
        (/^(?:centre|center) (?:this |the |my )window$/, "tile-centre"),
        (/^(?:put|move|send) (?:this |the |my )?window (?:to |on )?(?:the |my )?(?:other|next|second) (?:screen|display|monitor)$/, "tile-next"),
        (/^(?:close|quit) (?:all|all my|every|all of my) apps?$/, "quitall"),
    ]
}

private extension String {
    /// Without those words hanging off the end, as in "call mum in", once the time is taken out.
    func trimming(_ ends: String...) -> String {
        var w = split(separator: " ")
        while let l = w.last, ends.contains(l.lowercased()) { w.removeLast() }
        return String(w.joined(separator: " ").prefix(60))
    }
}
