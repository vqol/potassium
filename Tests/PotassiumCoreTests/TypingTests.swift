import Testing
@testable import PotassiumCore

@Test func typesAndSelects() {
    var t = TypedText("hello big world")
    t.delete(.wordLeft)
    #expect(t.text == "hello big " && t.caret == 10)
    t.move(.start); t.move(.wordRight, selecting: true)
    #expect(t.selected == "hello ")
    t.insert("a\nb")
    #expect(t.text == "a bbig " && t.before == "a b")
    t.selectAll(); t.move(.left)
    #expect(t.caret == 0 && t.range.isEmpty)
    t.delete(.left)
    #expect(t.text == "a bbig ")
    t.delete(.right)
    #expect(t.text == " bbig ")
    t.selectAll(); t.delete(.left)
    #expect(t.text.isEmpty && t.caret == 0)
}

@Test func piecesOfOneLetterJoinUp() {
    var t = TypedText("e")
    t.insert("\u{301}")
    #expect(t.letters.count == 1 && t.caret == 1)
    t = TypedText("ab")
    t.move(.left); t.insert("👩"); t.insert("\u{200D}"); t.insert("🚀")
    #expect(t.letters.count == 3 && t.caret == 2 && t.before == "a👩‍🚀")
    t.put(at: 99)
    #expect(t.caret == 3)
}

@Test func readsIconPaths() {
    #expect(LinePath.read("M8 5H7a1 1 0 0 0-1 1v14z") == [.move(8, 5), .line(7, 5), .arc(1, 1, false, false, 6, 6), .line(6, 20), .close])
    #expect(LinePath.read("M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12") == [.move(2.5, 12), .curve(2.5, 12, 6, 5.5, 12, 5.5), .curve(18, 5.5, 21.5, 12, 21.5, 12)])
    #expect(LinePath.read("M1 1l2 2-1.5.5") == [.move(1, 1), .line(3, 3), .line(1.5, 3.5)])
    #expect(LinePath.read("M1") == nil && LinePath.read("1 2") == nil && LinePath.read("M1 1x") == nil && LinePath.read("M1 1z 4") == nil && LinePath.read("")! == [])
}

@Test func aPcIsAComputerToo() {
    #expect(Phrase.read("keep my pc awake for 2 hours") == .awake(7200))
    #expect(Phrase.read("don't let my pc sleep") == .awake(nil))
    #expect(Phrase.read("lock my pc") == .command("command:lock") && Phrase.read("restart the pc") == .command("command:restart"))
    #expect(Phrase.read("mute my pc") == .mute(true))
}
