import Testing
@testable import PotassiumCore

private func vt(_ s: String, _ c: Int = 10, _ r: Int = 4) -> VT { let v = VT(cols: c, rows: r); v.feed(s); return v }

@Test func writesWrapsAndScrolls() {
    let v = vt("hello world!\r\ntwo\r\nthree\r\nfour")
    #expect(v.history.count == 1 && v.screen == ["d!", "two", "three", "four"])
    #expect(v.text(from: (0, 0), to: (1, 9)) == "hello world!")
    // a full line doesn't wrap until the next letter comes
    let w = vt("1234567890")
    #expect(w.y == 0 && w.x == 9); w.feed("\r\nx"); #expect(w.screen[1] == "x")
}

@Test func movesAndErases() {
    let v = vt("aaaaa\r\nbbbbb\r\nccccc\u{1B}[2A\u{1B}[3G\u{1B}[K\u{1B}[1B\rX")
    #expect(v.screen == ["aa", "Xbbbb", "ccccc", ""])
    v.feed("\u{1B}[2J\u{1B}[H\u{1B}[2;3Hhi"); #expect(v.screen == ["", "  hi", "", ""])
    v.feed("\u{1B}[1;1Habc\u{1B}[1G\u{1B}[2@\u{1B}[1P"); #expect(v.screen[0] == " abc")
}

@Test func keepsScrollRegions() {
    let v = vt("1\r\n2\r\n3\r\n4\u{1B}[2;3r\u{1B}[3;1H\n5")
    #expect(v.screen == ["1", "3", "5", "4"] && v.history.isEmpty)
    v.feed("\u{1B}[2;1H\u{1B}M0"); #expect(v.screen == ["1", "0", "3", "4"])
}

@Test func fullScreenProgramsComeAndGo() {
    let v = vt("shell\u{1B}[?1049h\u{1B}[H\u{1B}[2Jvim\n\n\n\n\n")
    #expect(v.isAlt && v.history.isEmpty)
    v.feed("\u{1B}[?1049l$"); #expect(!v.isAlt && v.screen[0] == "shell$")
}

@Test func readsColours() {
    let v = vt("\u{1B}[1;38;2;1;2;3ma\u{1B}[48;5;200mb\u{1B}[0mc\u{1B}[38:2::9:8:7md\u{1B}[>4;2me\u{1B}[4:0mf")
    let s = v.grid[0].cells.map(\.style)
    #expect(s[0].bold && s[0].fg == 0x1010203 && s[1].bg == 200 && s[2] == VT.Style() && s[3].fg == 0x1090807)
    #expect(!s[4].underline && s[5].fg == s[3].fg)
}

@Test func handlesWideLetters() {
    let v = vt("日本a❤️b👨‍👩‍👧c")
    #expect(v.screen[0] == "日本a❤️b👨‍👩‍👧" && v.screen[1] == "c")
    #expect(v.grid[0].cells[0].width == 2 && v.grid[0].cells[1].width == 0)
    v.feed("\u{1B}[H\u{1B}[2Gx"); #expect(v.screen[0].hasPrefix(" x本"))
    // a letter split between two reads
    let w = VT(cols: 10, rows: 2), b = Array("é✻".utf8); for x in b { w.feed([x]) }; #expect(w.screen[0] == "é✻")
}

@Test func titlesAndAnswers() {
    let v = VT(cols: 10, rows: 4); var said = ""; v.reply = { said += $0 }
    v.feed("\u{1B}]0;✳ fix bug\u{7}\u{1B}]52;c;aGk=\u{7}\u{1B}[3;4H\u{1B}[6n\u{1B}]2;two\u{1B}\\ok\u{1B}[?2004h\u{1B}[?1006h\u{1B}[?1000h\u{1B}[?u")
    #expect(v.title == "two" && said == "\u{1B}[3;4R" && v.screen[2] == "   ok" && v.pastes && v.mouse == 1 && v.mouseSGR)
}

@Test func resizesWithoutLosingLines() {
    let v = vt("1\r\n2\r\n3\r\n4"); v.resize(cols: 6, rows: 2)
    #expect(v.screen == ["3", "4"] && v.history.count == 2 && v.y == 1)
    v.resize(cols: 12, rows: 5); v.feed("!"); #expect(v.screen[1] == "4!")
}

@Test func survivesRubbish() {
    var g = SystemRandomNumberGenerator()
    for _ in 0..<300 {
        let v = VT(cols: 7, rows: 3)
        for _ in 0..<40 {
            if Bool.random() { v.feed("\u{1B}[" + (Bool.random() ? "?" : "") + "\(Int.random(in: 0...70000));\(Int.random(in: 0...9))" + String(Unicode.Scalar(UInt8.random(in: 0x40...0x7E)))) }
            v.feed((0..<12).map { _ in UInt8.random(in: 0...255, using: &g) }); v.feed("日e\u{301}")
            if Int.random(in: 0..<5) == 0 { v.resize(cols: .random(in: 1...12), rows: .random(in: 1...6)) }
            #expect(v.grid.count == v.rows && v.grid.allSatisfy { $0.cells.count == v.cols } && v.x < v.cols && v.y < v.rows)
        }
    }
}
