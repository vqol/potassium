import Testing
@testable import PotassiumCore

@Test func clipboardHistoryLetsGoOfTheOldest() {
    func e(_ n: Int, pinned: Bool = false, picture: Bool = false) -> (id: String, pinned: Bool, picture: Bool) { ("\(n)", pinned, picture) }
    #expect(ClipRules.extra([]).isEmpty)
    #expect(ClipRules.extra((0..<300).map { e($0) }).isEmpty)
    #expect(ClipRules.extra((0..<302).map { e($0) }) == ["300", "301"])
    #expect(ClipRules.extra((0..<32).map { e($0, picture: true) }) == ["30", "31"])
    // pinned ones stay, and don't use up the room
    #expect(ClipRules.extra((0..<40).map { e($0, pinned: $0 < 10, picture: true) }).isEmpty)
    // text behind a pile of pictures isn't pushed out by the ones that go
    #expect(ClipRules.extra((0..<50).map { e($0, picture: true) } + (50..<320).map { e($0) }).count == 20)
}
