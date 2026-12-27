import Foundation
import Testing
@testable import PotassiumCore

private let cal: Calendar = { var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/London")!; return c }()
/// wednesday 4 march 2026, 14:00
private let now = cal.date(from: DateComponents(year: 2026, month: 3, day: 4, hour: 14))!
private func read(_ s: String) -> Phrase? { Phrase.read(s, now: now, calendar: cal) }
private func event(_ title: String, _ day: Int, _ h: Int, _ m: Int, _ minutes: Double, month: Int = 3) -> Phrase {
    let start = cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: h, minute: m))!
    return .event(Happening(title: title, start: start, end: start.addingTimeInterval(minutes * 60)))
}

@Test func eventsInPlainWords() {
    let all: [(String, Phrase)] = [
        ("lunch with sam tomorrow 1pm", event("lunch with sam", 5, 13, 0, 60)), ("Lunch with Sam tomorrow at 1pm", event("Lunch with Sam", 5, 13, 0, 60)), ("tomorrow 1pm lunch with sam", event("lunch with sam", 5, 13, 0, 60)),
        ("dentist 12 march at 10:30 for 45 min", event("dentist", 12, 10, 30, 45)), ("dentist on march 12th at 10:30", event("dentist", 12, 10, 30, 60)), ("dinner friday 7:30pm", event("dinner", 6, 19, 30, 60)),
        ("team sync monday 2-3:30pm", event("team sync", 9, 14, 0, 90)), ("standup thursday 9:15 to 9:30", event("standup", 5, 9, 15, 15)), ("brunch saturday 11-1pm", event("brunch", 7, 11, 0, 120)), ("party friday 10pm-2am", event("party", 6, 22, 0, 240)),
        ("drinks tonight 8pm", event("drinks", 4, 20, 0, 60)), ("lunch next wednesday noon", event("lunch", 11, 12, 0, 60)), ("friday drinks thursday 6pm", event("friday drinks", 5, 18, 0, 60)),
        // no day, but asked for
        ("add gym at 6pm", event("gym", 4, 18, 0, 60)), ("add gym at 9am", event("gym", 5, 9, 0, 60)), ("schedule a call with jo at 4pm", event("call with jo", 4, 16, 0, 60)), ("gym at 6pm to my calendar", event("gym", 4, 18, 0, 60)),
        // summer time has started by then
        ("picnic 5 april 1pm", event("picnic", 5, 13, 0, 60, month: 4)),
    ]
    for (s, p) in all { #expect(read(s) == p, "\(s): \(String(describing: read(s)))") }
}

@Test func thingsThatArentEvents() {
    for s in ["lunch", "lunch with sam", "lunch tomorrow", "gym at 6pm", "5pm london in tokyo", "3pm in new york", "tomorrow 1pm", "friday", "invoice 12 march", "9:15 to 17:45", "lunch today at 9am", "today + 3 weeks", "days until friday",
              "report 2026-03-12", "photo 4:3", "add a snippet", "new note", "dentist 40 march 10am", "blink 182 friday", "monday in 3 weeks", "new york time", "what's on tomorrow at 5pm", "when’s lunch tomorrow 1pm", "1h 20m + 45m", "25:00 friday thing", "make a qr code", "dinner 1 march 7pm 1999"] {
        if case .event = read(s) { Issue.record("\(s): \(String(describing: read(s)))") }
    }
    // reminders stay reminders
    if case .timer = read("remind me at 5pm to leave") {} else { Issue.record("reminder") }
}
