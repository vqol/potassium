import Foundation
import Testing
@testable import PotassiumCore

private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!; return c }()
/// 14:00
private let now = cal.date(from: DateComponents(year: 2026, month: 3, day: 4, hour: 14))!
private func read(_ s: String) -> Phrase? { Phrase.read(s, now: now, calendar: cal) }

@Test func timersInPlainWords() {
    let all: [(String, Double, String)] = [
        ("create a timer for 3 mins", 180, ""), ("create a timer for 3m", 180, ""), ("create a timer for 180s", 180, ""), ("3 minute timer", 180, ""), ("timer 5", 300, ""), ("set a timer for 10", 600, ""),
        ("Set a 1h30m timer", 5400, ""), ("timer 1h30", 5400, ""), ("timer for an hour and a half", 5400, ""), ("timer for one and a half hours", 5400, ""), ("timer for 1.5 hours", 5400, ""), ("timer for 1 hour and 20 minutes", 4800, ""),
        ("half an hour timer", 1800, ""), ("start a timer for a quarter of an hour", 900, ""), ("timer for twenty five minutes", 1500, ""), ("a timer for 1:30", 90, ""), ("timer for a couple of minutes", 120, ""),
        ("can you set a timer for five minutes please?", 300, ""), ("10 minute pasta timer", 600, "pasta"), ("tea timer 3m", 180, "tea"), ("set a timer for 5 minutes called Green Tea", 300, "Green Tea"), ("timer for eggs 6 min", 360, "eggs"),
        ("timer 5 tea", 300, "tea"), ("remind me in 10 minutes to call mum", 600, "call mum"), ("remind me to call mum in 10 minutes", 600, "call mum"), ("remind me to set the table in 5 min", 300, "set the table"),
        ("remind me at 5pm to leave", 10800, "leave"), ("remind me to leave at 17:30", 12600, "leave"), ("wake me at 7am", 61200, ""), ("set an alarm for 3pm", 3600, ""), ("in 10 minutes call mum", 600, "call mum"), ("5 minute nine vicious listening sesh", 300, "nine vicious listening sesh"), ("20 min nap", 1200, "nap"), ("3m", 180, ""), ("180s", 180, ""), ("20 minutes", 1200, ""),
    ]
    for (s, t, l) in all { #expect(read(s) == .timer(t, l), "\(s)") }
    #expect(read("cancel the timer") == .stopTimers)
}

@Test func remindersOnAnotherDay() {
    // now is wednesday 4 march, 14:00
    let hour = 3600.0
    let all: [(String, Double, String)] = [
        ("remind me tomorrow at 5pm to leave", 27 * hour, "leave"), ("remind me at 5pm tomorrow to leave", 27 * hour, "leave"), ("remind me to leave at 5pm tomorrow", 27 * hour, "leave"),
        ("remind me tomorrow to leave at 5pm", 27 * hour, "leave"), ("remind me tomorrow at 9am to call mum", 19 * hour, "call mum"), ("remind me on friday at 9am to call mum", 43 * hour, "call mum"),
        ("remind me at 5pm today to leave", 3 * hour, "leave"), ("remind me next wednesday at 2pm to leave", 168 * hour, "leave"),
        // the day is part of the message, not of the time
        ("remind me at 5pm to plan tomorrow", 3 * hour, "plan tomorrow"), ("remind me in 10 minutes to plan friday", 600, "plan friday"),
    ]
    for (s, t, l) in all { #expect(read(s) == .timer(t, l), "\(s): \(String(describing: read(s)))") }
    #expect(read("remind me today at 9am to leave") == nil)
}

@Test func savedTimers() throws {
    func t(_ label: String, _ s: Double) -> SavedTimer { SavedTimer(id: UUID(), label: label, end: now.addingTimeInterval(s), length: 60) }
    let all = [t("late", -10), t("tea", 30), t("later", -500), t("now", 0)]
    let kept = try JSONDecoder().decode([SavedTimer].self, from: JSONEncoder().encode(all))
    #expect(kept == all)
    let (running, missed) = SavedTimer.sort(kept, now: now)
    #expect(running.map(\.label) == ["tea"])
    #expect(missed.map(\.label) == ["later", "late", "now"])
}

@Test func otherThingsInPlainWords() {
    let all: [(String, Phrase)] = [
        ("keep my mac awake for 2 hours", .awake(7200)), ("stay awake for 30 min", .awake(1800)), ("keep awake until 5pm", .awake(10800)), ("don't let my mac sleep for an hour", .awake(3600)), ("don’t go to sleep", .awake(nil)), ("stop keeping my mac awake", .sleepAgain),
        ("set the volume to 40%", .volume(40)), ("volume max", .volume(100)), ("turn the volume to half", .volume(50)), ("turn it up", .louder), ("turn the music down a bit", .quieter), ("mute my mac", .mute(true)), ("unmute it", .mute(false)),
        ("turn on dark mode", .dark(true)), ("switch to light mode", .dark(false)), ("turn off dark mode", .dark(false)), ("pause the music", .play(false)), ("play some music", .play(true)), ("skip this song", .command("command:next")),
        ("what does ephemeral mean?", .define("ephemeral")), ("define petrichor", .define("petrichor")), ("download https://example.com/A.zip", .download("https://example.com/A.zip")),
        ("lock my mac", .command("command:lock")), ("will it rain today?", .command("command:weather")), ("how much battery is left", .command("command:batteries")),
        ("move this window to the left", .command("command:tile-left")), ("snap window right", .command("command:tile-right")), ("maximise this window", .command("command:tile-fill")), ("send this window to the other screen", .command("command:tile-next")),
    ]
    for (s, p) in all { #expect(read(s) == p, "\(s)") }
}

@Test func leavesOrdinarySearchesAlone() {
    for s in ["timer", "remind", "safari", "3 + 4", "12", "5 km in miles", "3 minutes in seconds", "in 3 weeks", "days until christmas", "5pm london in tokyo", "volume", "mute", "dark mode", "minecraft", "1:30", "weather in tokyo", "keep", "system settings", "one", "a", "half", "timer for 40 hours", "volume 400", "what's the weather in tokyo", "time in 3 hours", "alarm clock", "awake", "10m to ft", "5 min to hours", "5 minute in seconds", "1 hour ago", "5 km run"] {
        #expect(read(s) == nil, "\(s): \(String(describing: read(s)))")
    }
}
