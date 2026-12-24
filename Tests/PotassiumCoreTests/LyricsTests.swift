import Testing
@testable import PotassiumCore

@Test func readsTimedLines() {
    let l = Lyrics(lrc: "[ar:someone]\n[00:10.50]second\n[00:01.00][00:20.00]twice\n\nno time")
    #expect(l.lines.map(\.text) == ["twice", "second", "twice"])
    #expect(l.index(at: 0.5) == nil)
    #expect(l.index(at: 10.5) == 1)
    #expect(l.index(at: 99) == 2)
    #expect(Lyrics(lrc: "[offset:500]\n[00:01.00]a").lines.first?.at == 0.5)
    #expect(Lyrics(lrc: "").index(at: 3) == nil)
}

@Test func cutsLyricsIntoPieces() {
    let l = Lyrics(lrc: "[00:10.00]one two three four five six seven\n[00:14.00]short\n[00:15.00]\n[00:40.00]end")
    let c = l.chunks(limit: 14, length: 60)
    #expect(c.allSatisfy { $0.text.count <= 14 || $0.words.count == 1 || $0.words.count == 2 })
    #expect(c.map(\.text).prefix(4).joined(separator: " ").hasPrefix("one two three four five six seven"))
    #expect(c.contains { $0.text == "♪" } && c.last?.end == 60)
    let times = c.flatMap(\.words).map(\.at)
    #expect(times == times.sorted() && times.first == 10 && times.filter { $0 > 10 && $0 < 14 }.count == 6)
    // a long rest after a line doesn't slow the words down
    #expect(Lyrics(lrc: "[00:01.00]hey you\n[01:00.00]x").chunks(limit: 20)[0].words[1].at < 3)
}

@Test func usesRealWordTimes() {
    let l = Lyrics(lrc: "[00:01.00]<00:01.00>so <00:02.50>slow <00:04.00>now")
    #expect(l.lines[0].text == "so slow now" && l.chunks(limit: 30)[0].words.map(\.at) == [1, 2.5, 4])
    #expect(Lyrics(lrc: "[00:01.00]i <3 you").lines[0].text == "i <3 you")
}
