import Foundation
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
