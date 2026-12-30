import Foundation
#if canImport(SQLite3)
import SQLite3
#endif
import Testing
@testable import PotassiumCore

@Test func changesCase() {
    let s = "myHTTPServer name-2"
    #expect(TextTools.turn(s, to: .snake) == "my_http_server_name_2")
    #expect(TextTools.turn(s, to: .camel) == "myHttpServerName2")
    #expect(TextTools.turn(s, to: .pascal) == "MyHttpServerName2")
    #expect(TextTools.turn(s, to: .constant) == "MY_HTTP_SERVER_NAME_2")
    #expect(TextTools.turn("hello big world", to: .title) == "Hello Big World")
    #expect(TextTools.turn("", to: .kebab) == "")
}

@Test func laysOutJSON() {
    let s = #"{"b":1.10,"a":[1, 2],"e":{},"s":"x, {y}: \"z\""}"#
    #expect(TextTools.json(s) == "{\n  \"b\": 1.10,\n  \"a\": [\n    1,\n    2\n  ],\n  \"e\": {},\n  \"s\": \"x, {y}: \\\"z\\\"\"\n}")
    #expect(TextTools.json(TextTools.json(s)!, small: true) == #"{"b":1.10,"a":[1,2],"e":{},"s":"x, {y}: \"z\""}"#)
    #expect(TextTools.json("{nope}") == nil)
}

@Test func smallTextJobs() {
    #expect(TextTools.count("one two\nthree") == (13, 3, 2))
    #expect(TextTools.unbase64("aGk") == "hi")
    #expect(TextTools.unbase64("!!") == nil)
    #expect(TextTools.date(unix: "1700000000") == TextTools.date(unix: "1700000000000"))
    #expect(TextTools.date(unix: "soon") == nil)
    let p = TextTools.ports("p12\ncnode\nf3\nn*:3000\nn[::1]:3000\np9\ncpg\nn127.0.0.1:543\n")
    #expect(p.map(\.port) == [543, 3000] && p[1].name == "node" && p[1].pid == 12)
}

@Test func readsAForecast() throws {
    let s = #"{"current":{"temperature_2m":3.6,"weather_code":3,"is_day":1},"hourly":{"time":[1000,4600,8200],"temperature_2m":[4,5.5,null],"precipitation_probability":[0,80,0],"weather_code":[3,61,3]},"daily":{"temperature_2m_max":[6.2],"temperature_2m_min":[-0.4],"sunset":[9000]}}"#
    let f = try #require(Forecast(Data(s.utf8)))
    #expect(f.temp == 4 && f.high == 6 && f.low == 0 && f.hours.count == 2)
    #expect(f.line(Date(timeIntervalSince1970: 2000)) { "\(Int($0.timeIntervalSince1970))" } == "rain at 4600")
    #expect(f.line(Date(timeIntervalSince1970: 5000)) { _ in "" } == "cloudy")
    #expect(Forecast(Data("{}".utf8)) == nil)
}

@Test func addsUpClaudeUsage() throws {
    func line(_ id: String, _ t: String, _ out: Int) -> Data { Data(#"{"timestamp":"\#(t)","cwd":"/a/site","message":{"id":"\#(id)","usage":{"input_tokens":10,"output_tokens":\#(out),"cache_creation_input_tokens":5,"cache_read_input_tokens":9999}}}"#.utf8) }
    let a = try #require(ClaudeReply(line: line("1", "2026-12-24T10:00:00.000Z", 5)))
    #expect(a.tokens == 20 && a.project == "site")
    let all = [a, a, ClaudeReply(line: line("2", "2026-12-20T10:00:00.000Z", 85))!, ClaudeReply(line: line("3", "2026-12-01T10:00:00.000Z", 85))!]
    let t = ClaudeTotals(all, now: a.at.addingTimeInterval(3600))
    #expect(t.fiveHours == 20 && t.week == 120 && t.projects == [.init(name: "site", tokens: 120)])
    #expect(ClaudeReply(line: Data(#"{"type":"user","message":{"content":"\"usage\""}}"#.utf8)) == nil)
    #expect([940, 12_400, 999_600, 3_440_000, 25_000_000].map(ClaudeTotals.short) == ["940", "12k", "1.0m", "3.4m", "25m"])
}

@Test func linksToFiles() {
    func n(_ s: String) -> String? { URL(string: s).flatMap(LinkFile.name) }
    #expect(n("https://a.com/x/My%20App-2.1.dmg?token=1") == "My App-2.1.dmg")
    #expect(n("https://a.com/get.php?file=thing.zip") == "thing.zip")
    #expect(n("https://a.com/page") == nil && n("https://a.com/index.html") == nil && n("ftp://a.com/x.zip") == nil)
    #expect(n("https://github.com/a/b/blob/main/x.pdf") == nil)
    #expect(n("https://github.com/a/b/releases/download/v1/x.zip") == "x.zip")
    #expect(LinkFile.safe("../../.ssh/keys").contains("/") == false && LinkFile.safe("../../a").hasPrefix(".") == false)
    #expect(LinkFile.safe("a\u{202E}gpj.exe") == "agpj.exe" && LinkFile.safe("...") == "download")
    #expect(LinkFile.safe(String(repeating: "é", count: 400) + ".zip").utf8.count < 200)
}

@Test func leftoversOnlyMatchTheirOwnApp() throws {
    let lib = FileManager.default.temporaryDirectory.appending(path: "left-" + UUID().uuidString, directoryHint: .isDirectory)
    defer { try? FileManager.default.removeItem(at: lib) }
    for p in ["Caches/com.maker.app", "Caches/com.maker.app.helper", "Caches/com.maker.app.pro", "Caches/com.maker.application", "Caches/com.maker", "Preferences/com.maker.app.plist", "Application Support/Thing", "Application Support/Something", "Group Containers/AB12.com.maker.app", "Containers/com.other.app"] {
        try FileManager.default.createDirectory(at: lib.appending(path: p), withIntermediateDirectories: true)
    }
    let f = Leftovers.find(id: "com.maker.app", name: "Thing", others: ["com.maker.app", "com.maker.app.pro", "com.other.app"], library: lib)
    #expect(Set(f.filter(\.sure).map(\.url.lastPathComponent)) == ["com.maker.app", "com.maker.app.helper", "com.maker.app.plist"])
    #expect(Set(f.filter { !$0.sure }.map(\.url.lastPathComponent)) == ["Thing", "AB12.com.maker.app"])
    #expect(Leftovers.find(id: "", name: "Thing", others: [], library: lib).isEmpty)
    #expect(Leftovers.isProtected(id: "com.apple.Safari", path: "/Applications/Safari.app", own: "x") && Leftovers.isProtected(id: "a.b", path: "/System/Applications/B.app", own: "x") && Leftovers.isProtected(id: "x", path: "/Applications/P.app", own: "x"))
    #expect(!Leftovers.isProtected(id: "com.maker.app", path: "/Applications/Thing.app", own: "x"))
}

@Test func appTimeSplitsAndReadsApples() throws {
    var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "UTC")!
    let night = c.date(from: DateComponents(year: 2025, month: 3, day: 1, hour: 23, minute: 50))!
    var t = AppTime()
    t.add("a", from: night, to: night.addingTimeInterval(1200), c)
    #expect(t.days["2025-03-01"]?.apps["a"] == 600 && t.days["2025-03-02"]?.hours[0] == 600)
    #if canImport(SQLite3)
    let path = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString + ".db").path
    defer { try? FileManager.default.removeItem(atPath: path) }
    var db: OpaquePointer?
    sqlite3_open(path, &db)
    let s = night.timeIntervalSinceReferenceDate
    sqlite3_exec(db, "CREATE TABLE ZOBJECT(ZSTREAMNAME, ZVALUESTRING, ZSTARTDATE, ZENDDATE); INSERT INTO ZOBJECT VALUES('/app/usage','x',\(s),\(s + 100)),('/app/usage','y',\(s + 50),\(s + 200)),('/other','z',\(s),\(s + 900))", nil, nil, nil)
    sqlite3_close(db)
    let a = AppTime.apple(path, since: night.addingTimeInterval(-60), c)
    #expect(a?.days["2025-03-01"]?.apps == ["x": 100, "y": 100])
    #expect(AppTime.apple("/nope/none.db", since: night, c) == nil)
    #endif
}

@Test func readsDefinitions() {
    let a = Definition(mac: "serendipity | ˌsɛr(ə)nˈdɪpɪti | noun [mass noun] the occurrence of events by chance: a fortunate stroke of serendipity | [count noun] : a series of small serendipities. ORIGIN 1754: coined by Horace Walpole.", word: "serendipity")
    #expect(a?.say == "ˌsɛr(ə)nˈdɪpɪti" && a?.parts == [.init(kind: "noun", senses: [.init(text: "the occurrence of events by chance", examples: ["a fortunate stroke of serendipity", "a series of small serendipities"])])])
    #expect(a?.origin == "1754: coined by Horace Walpole.")
    let b = Definition(mac: "bat1 | bat | noun 1 a stick with 2 ends. • a turn at it. 2 a second thing. verb (bats) hit: he bats well. PHRASES off one's own bat x", word: "bat")
    #expect(b?.word == "bat" && b?.parts.map(\.kind) == ["noun", "verb"] && b?.parts[0].senses.map(\.text) == ["a stick with 2 ends", "a turn at it", "a second thing"] && b?.parts[0].senses[1].minor == true)
    #expect(Definition(mac: "", word: "x") == nil && Definition(online: Data("{}".utf8)) == nil)
    #expect(Definition(online: Data(#"[{"word":"hi","phonetic":"/haɪ/","meanings":[{"partOfSpeech":"noun","definitions":[{"definition":"A greeting."}]}]}]"#.utf8))?.parts.first?.senses.first?.text == "A greeting")
}

@Test func readsClaudeLimits() {
    var c = Calendar(identifier: .gregorian); c.timeZone = TimeZone(identifier: "Europe/London")!
    let now = c.date(from: DateComponents(year: 2026, month: 12, day: 24, hour: 18, minute: 12))!
    let l = ClaudeLimit.read("You are\n\nCurrent session: 71% used · resets Dec 24 at 7:50pm (Europe/London)\nCurrent week (all models): 49% used · resets Dec 26 at 12pm (Europe/London)\nCurrent week (Sonnet only): 3% used\nLast 24h · 460", now: now)
    #expect(l.map(\.name) == ["5 hours", "7 days", "7 days, sonnet only"] && l.map(\.used) == [71, 49, 3])
    #expect(l[0].resets.map { ClaudeLimit.left($0, now) } == "1h 38m" && l[1].resets.map { ClaudeLimit.left($0, now) } == "1d 17h" && l[2].resets == nil)
    #expect(ClaudeLimit.read("nothing here").isEmpty)
}

@Test func picksASky() {
    #expect(SkyLook(code: 0, day: true).cover == 0 && !SkyLook(code: 0, day: false).day)
    for c in 0...99 {
        let l = SkyLook(code: c, day: true), w = Forecast.words(c)
        #expect((l.rain > 0) == ["rain", "storms"].contains(w) && (l.snow > 0) == (w == "snow") && (l.fog > 0) == (w == "fog") && l.storm == (w == "storms"))
    }
    #expect(SkyLook(code: 80, day: true).cover < SkyLook(code: 61, day: true).cover)
}

@Test func knowsTestFiles() { #expect(LinkFile.name(URL(string: "https://proof.ovh.net/files/100Mb.dat")!) == "100Mb.dat") }

@Test func arrangesTheLauncher() {
    let l = HomeLayout(["claude", "weather", "claude", "a+b+c", ""])
    #expect(l.rows == [["claude"], ["weather"], ["a", "b"], ["c"]] && HomeLayout(l.saved) == l)
    let two = HomeLayout(["claude", "weather"])
    #expect(two.dropping("weather", x: 0.9, y: 0.5).rows == [["claude", "weather"]])
    #expect(two.dropping("weather", x: 0.1, y: 0.5).rows == [["weather", "claude"]])
    #expect(two.dropping("weather", x: 0.1, y: 0.1).rows == [["weather"], ["claude"]])
    #expect(two.dropping("weather", x: 0.1, y: -3).rows == [["weather"], ["claude"]] && two.dropping("claude", x: 0.1, y: 40).rows == [["weather"], ["claude"]])
    let full = HomeLayout(["claude+weather", "next"])
    #expect(full.dropping("next", x: 0.5, y: 0.6).rows == [["claude", "weather"], ["next"]])     // no room for a third
    #expect(full.dropping("claude", x: 0.9, y: 1.5).rows == [["weather"], ["next", "claude"]])
    #expect(HomeLayout(["claude"]).dropping("claude", x: 0.5, y: 0.5).rows == [["claude"]])
    #expect(full.keeping { $0 != "claude" }.rows == [["weather"], ["next"]])
}

@Test func fitsLyricsBesideTheNotch() {
    #expect(LyricFit(free: 60) == nil && LyricFit(free: -40) == nil && LyricFit(free: 900)?.wing == 320)
    let all = stride(from: 92.0, through: 400, by: 4).compactMap { LyricFit(free: $0) }
    #expect(all.allSatisfy { $0.wing <= 320 && $0.limit >= 8 } && zip(all, all.dropFirst()).allSatisfy { $0.wing <= $1.wing && $0.size <= $1.size })
}
