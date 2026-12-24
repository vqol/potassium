import Testing
@testable import PotassiumCore

@Test func splitsAnswers() {
    let b = Markdown.blocks("## Hi there\nsome **bold**\nmore\n\n- one\n  - two\n1. three\n   still three\n\n> a\n> b\n\n---\n```swift\nlet a = 1\n\n  b\n```\ndone")
    #expect(b == [.heading(2, "Hi there"), .text("some **bold**\nmore"), .item(0, "•", "one"), .item(1, "•", "two"), .item(0, "1.", "three\nstill three"), .quote("a\nb"), .rule, .code("swift", "let a = 1\n\n  b"), .text("done")])
    #expect(Markdown.blocks("| a | b |\n|---|:-:|\n| 1 |\n| 2 | 3 | 4 |") == [.table([["a", "b"], ["1", ""], ["2", "3"]])])
}

@Test func copesWithHalfAnAnswer() {
    #expect(Markdown.blocks("look:\n```py\nprint(") == [.text("look:"), .code("py", "print(")])
    #expect(Markdown.blocks("#nope\n2026. was -5") == [.text("#nope\n2026. was -5")])
    let s = "# a\n- b\n```\nc\n```\n| d |\n|---|\n| e |"
    for i in 0...s.count { _ = Markdown.blocks(String(s.prefix(i))) }
}
