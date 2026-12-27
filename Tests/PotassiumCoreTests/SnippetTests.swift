import Testing
@testable import PotassiumCore

private let keys = ["date", "sig", "sign", ";addr", "two words", "", "!mail"]
/// Types it all, and gives back what it would look like with each snippet as "<keyword>".
private func typed(_ s: String, _ w: SnippetWatch = SnippetWatch()) -> String {
    var w = w, out = ""
    for c in s {
        if let h = w.type(c, keywords: keys) { out.removeLast(h.erase); out += "<\(h.keyword)>" + h.tail } else { out.append(c) }
    }
    return out
}

@Test(arguments: [
    (";date", "<date>"), ("on ;date ok", "on <date> ok"), (";DATE", "<date>"), ("(;date)", "(<date>)"), (";addr", "<;addr>"), (";!mail", "<!mail>"), (";date ;date", "<date> <date>"),
    // sig waits, as sign starts the same
    (";sig", ";sig"), (";sig ", "<sig> "), (";sig.", "<sig>."), (";sign", "<sign>"),
])
func snippetsFillIn(_ q: String, _ want: String) { #expect(typed(q) == want) }

@Test(arguments: ["date", "foo();date", "x;date", ";;date", "; date", ";dat e", ";two words", "https://a.b/;date", ";sigh ", "a; b; c", ";"])
func ordinaryTypingIsLeftAlone(_ q: String) { #expect(typed(q) == q) }

@Test func snippetsAndTheDeleteKey() {
    var w = SnippetWatch()
    for c in ";dax" { _ = w.type(c, keywords: keys) }
    w.delete()
    #expect(w.type("t", keywords: keys) == nil)     // the x already ended it

    w.reset()
    for c in ";da" { _ = w.type(c, keywords: keys) }
    w.delete()
    _ = w.type("a", keywords: keys); _ = w.type("t", keywords: keys)
    #expect(w.type("e", keywords: keys) == .init(keyword: "date", erase: 4, tail: ""))

    // a typo, taken all the way back, then typed again
    for c in ";dax" { _ = w.type(c, keywords: keys) }
    for _ in 0..<4 { w.delete() }
    #expect(typed(";date", w) == "<date>")

    w.lose()
    #expect(w.type(";", keywords: keys) == nil)
    #expect(w.type("s", keywords: keys) == nil)
}
