import Foundation
import Testing
@testable import PotassiumCore

/// People type all sorts of things into a launcher. None of it may crash.
@Test func randomTypingNeverCrashes() {
    let bits = ["1", "0", "9999999999999", "3.5", ".", ",", "%", "of", "in", "to", "+", "-", "*", "/", "^", "(", ")", "ft", "cm", "usd", "gbp", "£", "$", "°c", "f", "time", "tokyo", "days", "until", "25", "dec", "31/2",
                "13:77", "noon", "friday", "next", "ago", "week", "hours", "sqrt", "pi", "e", ":", "~", "/", "\\", "\"", "*", "é", "👩‍👩‍👧", "🏴", "\u{0301}", "ß", "ﬁ", " ", "", "nan", "inf", "0x", "1e999", "!", "mod"]
    var random = SystemRandomNumberGenerator()
    let calc = Calculator(rates: ["EUR": 1, "USD": 1.1, "GBP": 0.85])
    let end = Date().addingTimeInterval(4)
    var n = 0
    while Date() < end {
        let text = (0..<Int.random(in: 1...7, using: &random)).map { _ in bits.randomElement(using: &random)! }.joined(separator: Bool.random() ? " " : "")
        _ = calc.answer(text)
        _ = calc.wantsRates(text)
        _ = FileRules.spotlight(text, filter: .names)
        _ = FileRules.full(text)
        _ = Fuzzy.score(folded: Fuzzy.fold(text), in: "search files")
        if n % 200 == 0 { _ = EmojiIndex.shared.search(text, custom: [:], limit: 6) }
        n += 1
    }
    #expect(n > 100)
}
