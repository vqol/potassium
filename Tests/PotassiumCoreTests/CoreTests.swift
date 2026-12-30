import Foundation
import Testing
@testable import PotassiumCore

private let calc: Calculator = {
    var c = Calendar(identifier: .gregorian)
    c.timeZone = TimeZone(identifier: "Europe/London")!
    // thursday 24 december 2026, 10:42
    let now = c.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 10, minute: 42))!
    return Calculator(now: now, timeZone: c.timeZone, locale: Locale(identifier: "en_GB"),
                      rates: ["EUR": 1, "USD": 1.10, "GBP": 0.85, "JPY": 160], localCurrency: "GBP")
}()

@Test(arguments: [
    ("2+2", "4"), ("12*4.5", "54"), ("0.1+0.2", "0.3"), ("2+3*4", "14"), ("(2+3)*4", "20"), ("2^3^2", "512"), ("-2^2", "-4"),
    ("10/4", "2.5"), ("1,200 * 3", "3,600"), ("5k * 3", "15,000"), ("3 x 4", "12"), ("sqrt 16", "4"), ("sqrt(16) + 1", "5"), ("5!", "120"),
    ("20% of 50", "10"), ("50 + 10%", "55"), ("80 - 25%", "60"), ("20% off 80", "64"), ("100 * 5%", "5"), ("what is 7 times 6?", "42"),
    ("2(3+4)", "14"), ("17 mod 5", "2"), ("2 pi", "6.28318531"), ("1/3", "0.33333333"), ("log 1000", "3"), ("10 divided by 4", "2.5"),
])
func sums(_ q: String, _ want: String) { #expect(calc.answer(q)?.output == want) }

@Test(arguments: ["safari", "5", "2026", "1password", "e", "pi", "log", "20%", "-", "c", "invoice 2", "(", "1/0", "vs code", "time", "in", "x", "f1", "3d", "24", "m4", "a+b", "mail in", "notes to self"])
func notSums(_ q: String) { #expect(calc.answer(q) == nil) }

@Test(arguments: [
    ("10 km in miles", "6.2137 mi"), ("5 ft 10 in to cm", "177.8 cm"), ("5 in in cm", "12.7 cm"), ("100 f to c", "37.7778 °C"), ("0 c in f", "32 °F"),
    ("5 miles", "8.0467 km"), ("2 kg in lbs", "4.4092 lb"), ("1 gb in mb", "1,000 MB"), ("60 mph to km/h", "96.5606 km/h"), ("90 min in hours", "1.5 hours"),
    ("3 us gallons in litres", "11.3562 l"), ("180 deg in rad", "3.1416 rad"), ("10 pounds in kg", "4.5359 kg"), ("(2+3) km in m", "5,000 m"),
])
func units(_ q: String, _ want: String) { #expect(calc.answer(q)?.output == want) }

@Test(arguments: [
    ("110 usd in gbp", "£85.00"), ("$110 to gbp", "£85.00"), ("£85 in eur", "€100.00"), ("110 usd", "£85.00"), ("10 pounds in usd", "US$12.94"), ("1600 yen to euros", "€10.00"),
])
func currency(_ q: String, _ want: String) { #expect(calc.answer(q)?.output == want) }

@Test(arguments: [
    ("#ff8800", "rgb(255, 136, 0)"), ("#F80", "rgb(255, 136, 0)"), ("rgb(255, 136, 0)", "#FF8800"), ("rgb(255 136 0)", "#FF8800"), ("hsl(32, 100%, 50%)", "#FF8800"),
    ("#ff8800 to hsl", "hsl(32, 100%, 50%)"), ("convert ff8800 to rgb", "rgb(255, 136, 0)"), ("rgb(0,0,255) in hsl", "hsl(240, 100%, 50%)"), ("#ff0001 as hsl", "hsl(0, 100%, 50%)"),
    ("#fff in hsl", "hsl(0, 0%, 100%)"), ("#000 in hsl", "hsl(0, 0%, 0%)"), ("#808080 in hsl", "hsl(0, 0%, 50%)"), ("hsl(360, 100%, 50%)", "#FF0000"), ("#000001", "rgb(0, 0, 1)"),
])
func colours(_ q: String, _ want: String) { #expect(calc.answer(q)?.output == want) }

@Test(arguments: ["ff8800", "fff", "decade", "#ff", "#ffff", "#1 hit", "rgb(256, 0, 0)", "rgb(1, 2)", "hsl(400, 10%, 10%)", "bad to the bone", "hex", "safari to hex"])
func notColours(_ q: String) { #expect(calc.answer(q) == nil) }

@Test func coloursSurviveARoundTrip() {
    for n in stride(from: 0, through: 0xFFFFFF, by: 4099) {
        let c = Colour(r: n >> 16, g: n >> 8 & 255, b: n & 255)
        #expect(Colour.read(c.written(.hex).lowercased())?.colour == c)
        #expect(Colour.read(c.written(.rgb))?.colour == c)
    }
    #expect(calc.answer("#ff8800")?.colour == 0xFF8800)
    #expect(calc.answer("2+2")?.colour == nil)
}

@Test func currencyWithoutRates() {
    var c = calc
    c.rates = [:]
    #expect(c.answer("20 usd in gbp") == nil)
    #expect(c.wantsRates("20 usd in gbp"))
    #expect(!c.wantsRates("10 km in miles"))
    #expect(!c.wantsRates("safari"))
}

@Test(arguments: [
    ("days until 25 dec", "1 day"), ("days until christmas", "1 day"), ("days until 1 jan", "8 days"), ("days since 1 dec", "23 days"),
    ("today + 3 weeks", "Thu, 14 January 2027"), ("2 days ago", "Tue 22 December"), ("monday in 3 weeks", "Mon, 11 January 2027"),
    ("days between 1 jan 2026 and 1 feb 2026", "31 days"), ("weeks until 1 jan", "1 week 1 day"), ("days until 29 feb", "432 days"),
])
func dates(_ q: String, _ want: String) {
    #expect(calc.answer(q)?.output.replacing(",", with: "") == want.replacing(",", with: ""))
}

@Test(arguments: [
    ("1h 20m + 45m", "2h 5m"), ("1 hour 20 min + 45 min", "2h 5m"), ("3h - 45m", "2h 15m"), ("250 min", "4h 10m"), ("9:15 to 17:45", "8h 30m"), ("22:00 to 6:30", "8h 30m"),
])
func durations(_ q: String, _ want: String) { #expect(calc.answer(q)?.output == want) }

@Test(arguments: [
    ("time in tokyo", "19:42"), ("3pm in tokyo", "00:00"), ("3pm london in new york", "10:00"), ("9am pst to gmt", "17:00"), ("tokyo time", "19:42"), ("15:30 paris to london", "14:30"),
])
func timeZones(_ q: String, _ want: String) { #expect(calc.answer(q)?.output == want) }

@Test func ranking() {
    #expect(Fuzzy.score("saf", "Safari")! > Fuzzy.score("saf", "Unsafe")!)
    #expect(Fuzzy.score("vsc", "Visual Studio Code") != nil)
    #expect(Fuzzy.score("code", "Visual Studio Code")! > Fuzzy.score("code", "Barcodes")!)
    #expect(Fuzzy.score("cafe", "Café") == 1)
    #expect(Fuzzy.score("zzz", "Safari") == nil)
    #expect(Fuzzy.score("", "Safari") == nil)
    #expect(Fuzzy.score("new win", "New Finder Window") != nil)
}

@Test func addresses() {
    #expect(WebAddress.url(from: "github.com/vqol")?.absoluteString == "https://github.com/vqol")
    #expect(WebAddress.url(from: "localhost:3000")?.absoluteString == "http://localhost:3000")
    #expect(WebAddress.url(from: "https://example.com/a?b=c") != nil)
    for no in ["safari", "notes.md", "invoice.pdf", "3.14", "a b.com", "me@example.com", "javascript://x", "file:///etc/passwd", "http://"] {
        #expect(WebAddress.url(from: no) == nil, "\(no)")
    }
}

@Test func emoji() {
    let e = EmojiIndex.shared
    #expect(e.all.count > 1800)
    #expect(Set(e.all.map(\.text)).count == e.all.count, "no doubles")
    #expect(e.search("tada").first?.text == "🎉")
    #expect(e.search("thumbs up").first?.text == "👍")
    #expect(e.search("lol").first?.text == "😂")
    #if canImport(CoreText)
    #expect(e.search("flag japan").first?.text == "🇯🇵")
    #endif
    #expect(e.search("arrow", limit: 200).contains { $0.text == "→" })
    #expect(e.search("zebra", custom: ["🚀": ["zebra"]]).first?.text == "🚀")
    let up = e.search("thumbs up").first!
    #expect(up.with(tone: 0) == "👍")
    #expect(up.with(tone: 5) == "👍🏿")
    #expect(e.search("woman technologist").first?.with(tone: 3) == "👩🏽‍💻")
    #expect(e.search("tada").first?.with(tone: 3) == "🎉")
}

@Test func fileRules() {
    #expect(FileRules.spotlight("inv dec", filter: .names) == "kMDItemFSName == \"*inv*\"cd && kMDItemFSName == \"*dec*\"cd")
    #expect(FileRules.spotlight("a\"b*", filter: .names) == "kMDItemFSName == \"*a\\\"b\\**\"cd")
    #expect(FileRules.spotlight("  ", filter: .names) == nil)
    let ig = FileRules.defaultIgnored
    #expect(FileRules.isIgnored("/Users/a/Library/x", ig, home: "/Users/a"))
    #expect(!FileRules.isIgnored("/Users/a/Library of books/x", ig, home: "/Users/a"))
    #expect(FileRules.isIgnored("/Users/a/web/node_modules/x/y.js", ig, home: "/Users/a"))
    #expect(!FileRules.isIgnored("/Users/a/Desktop/x", ig, home: "/Users/a"))
    #expect(FileRules.short("/Users/a/Desktop", home: "/Users/a") == "~/Desktop")
    #expect(FileRules.short("/Users/ab/Desktop", home: "/Users/a") == "/Users/ab/Desktop")
    #expect(FileRules.full("~/x", home: "/Users/a") == "/Users/a/x")
}

@Test func usageLearns() {
    let path = NSTemporaryDirectory() + "potassium-test-\(UUID().uuidString).db"
    defer { for s in ["", "-wal", "-shm"] { try? FileManager.default.removeItem(atPath: path + s) } }
    let now = Date()
    var store: UsageStore? = UsageStore(path: path)
    store!.record("a", query: "s", now: now)
    store!.record("b", query: "s", now: now)
    store!.record("b", query: "s", now: now)
    #expect(store!.boost("b", query: "s", now: now) > store!.boost("a", query: "s", now: now))
    #expect(store!.boost("b", query: "other", now: now) < store!.boost("b", query: "s", now: now))
    #expect(store!.boost("b", query: "", now: now.addingTimeInterval(90 * 86400)) < 0.05)
    store = nil
    let again = UsageStore(path: path)
    #expect(again.top(1, now: now) == ["b"])
    again.clear()
    #expect(again.count == 0)
}
