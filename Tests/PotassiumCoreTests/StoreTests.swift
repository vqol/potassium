import Foundation
import Testing
@testable import PotassiumCore

private let good = Manifest(id: "hello", name: "hello", about: "a test", icon: "spark", by: "me", github: nil, sites: ["api.example.com"].map { $0.replacingOccurrences(of: "example.com", with: "github.com") }, search: nil, settings: nil, every: nil)
private func with(_ f: (inout Manifest) -> Void) -> Manifest { var m = good; f(&m); return m }

@Test func manifestsAreChecked() {
    #expect(good.problem == nil)
    for id in ["", "a", "../x", "a/b", "A", "x+y", "a.b", String(repeating: "a", count: 41)] { #expect(with { $0.id = id }.problem != nil, "\(id)") }
    for s in ["localhost", "127.0.0.1", "10.0.0.1", "printer.local", "a.com/x", "*.com", "a.com:80", "http://a.com", "[::1]", "nas.lan", "x.internal", "A.com", ".com", "com"] { #expect(with { $0.sites = [s] }.problem != nil, "\(s)") }
    for i in ["coin", "icon.svg"] { #expect(with { $0.icon = i }.problem == nil, "\(i)") }
    for i in ["", "../a.svg", "a b", "x.svg", "icon.png", "⭐"] { #expect(with { $0.icon = i }.problem != nil, "\(i)") }
    #expect(with { $0.name = "a\u{202E}b" }.problem != nil)
    #expect(with { $0.github = "vqol/x" }.problem != nil)
    #expect(with { $0.settings = [.init(key: "a", name: "a"), .init(key: "a", name: "b")] }.problem != nil)
    #expect(with { $0.every = 0 }.problem != nil)
}

@Test func iconsAreOnlyShapes() {
    func ok(_ s: String) -> Bool { Manifest.isIcon(Data(s.utf8)) }
    #expect(ok(#"<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24"><path d="M1 1h2"/></svg>"#))
    for s in ["", "png", "<svg><script>1</script></svg>", "<svg><image href='x'/></svg>", "<!DOCTYPE svg><svg/>", "<svg><path fill='url(#a)'/></svg>", "<svg><use/></svg>"] { #expect(!ok(s), "\(s)") }
}

@Test func onlyListedSitesAreAllowed() {
    func ok(_ s: String) -> Bool { URL(string: s).map(good.allows) ?? false }
    #expect(ok("https://api.github.com/repos/a/b?c=d"))
    #expect(ok("https://API.github.com:443/"))
    for s in ["http://api.github.com", "https://github.com", "https://x.api.github.com", "https://api.github.com.evil.com", "https://api.github.com@evil.com", "https://a:b@api.github.com", "https://api.github.com:8080", "file:///etc/passwd", "https://api.github.com%00.evil.com", ""] { #expect(!ok(s), "\(s)") }
    let slash = "https://api.github.com\\@evil.com"
    #if os(Windows)
    // here a backslash is read as a slash, so it really is a page on the site that was listed
    #expect(URL(string: slash)?.absoluteString == "https://api.github.com/@evil.com")
    #else
    #expect(!ok(slash))
    #endif
}

@Test func rowsAreTidied() {
    let r = ExtRow.read([["name": " a\n\tb ", "value": 12, "part": 4, "link": "https://a.com", "tint": "good"], ["detail": "no name"], "just text", 7, ["name": "x", "link": "javascript:alert(1)", "tint": "red", "part": Double.nan], NSNull()])
    #expect(r.count == 4)
    #expect(r[0] == ExtRow(name: "a b", detail: "", value: "12", part: 1, tint: "good", link: URL(string: "https://a.com"), copy: nil))
    #expect(r[1].name == "just text" && r[2].name == "7")
    #expect(r[3].link == nil && r[3].tint == nil && r[3].part == nil)
    #expect(ExtRow.read(nil).isEmpty && ExtRow.read(["name": "one"]).count == 1)
    #expect(ExtRow.read(Array(repeating: "a", count: 900)).count == 50)
}

/// Everything really in the store has to work in the app.
@Test func theStoreIsFine() throws {
    let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    let d = try Data(contentsOf: root.appending(path: "store/index.json"))
    let i = try #require(StoreIndex.read(d)), j = try #require(try JSONSerialization.jsonObject(with: d) as? [String: [Any]])
    #expect(i.extensions.count == j["extensions"]?.count && i.themes.count == j["themes"]?.count)
    #expect(try FileManager.default.contentsOfDirectory(atPath: root.appending(path: "store/extensions").path).filter { !$0.hasPrefix(".") }.count == i.extensions.count)
    let hello = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: root.appending(path: "sdk/hello/extension.json")))
    #expect(hello.problem == nil)
}

@Test func oneBrokenEntryDoesntHideTheRest() {
    let j = ##"{"themes":[{"id":"x"},{"id":"ok-one","name":"ok","by":"me","window":"#101010","setup":"#101010","tile":"#303030","accent":"#ffffff"},{"id":"bright","name":"b","by":"me","window":"#ffffff","setup":"#101010","tile":"#303030","accent":"#ffffff"}],"extensions":[7]}"##
    let i = StoreIndex.read(Data(j.utf8))
    #expect(i?.themes.map(\.id) == ["ok-one"] && i?.extensions.isEmpty == true)
    #expect(StoreIndex.read(Data("[]".utf8)) == nil)
}
