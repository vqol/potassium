import Foundation

/// What an extension says about itself, in its extension.json.
public struct Manifest: Codable, Equatable, Sendable, Identifiable {
    public struct Setting: Codable, Equatable, Sendable { public var key: String, name: String; public var hint: String?, value: String? }
    public var id: String, name: String, about: String
    /// One of the app's icons by name, or icon.svg next to this file.
    public var icon: String
    /// Who made it, and their github name if they'd like a link.
    public var by: String, github: String?
    /// The only sites it may ask. Nothing else gets through.
    public var sites: [String]
    /// Set when it can be searched: what the empty search box says.
    public var search: String?
    public var settings: [Setting]?
    /// Minutes before what it showed counts as old.
    public var every: Int?

    /// What's wrong with it, or nil.
    public var problem: String? {
        if id.wholeMatch(of: /[a-z0-9][a-z0-9-]{1,39}/) == nil { return "id should be 2 to 40 small letters, numbers and dashes" }
        if name.isEmpty || name.count > 32 { return "name should be 1 to 32 letters" }
        if about.isEmpty || about.count > 90 { return "about should be 1 to 90 letters" }
        if by.isEmpty || by.count > 40 { return "by should be 1 to 40 letters" }
        if let g = github, !Self.isPerson(g) { return "github should be a github name, without the @" }
        if icon.isEmpty || icon.count > 24 || (icon != "icon.svg" && icon.wholeMatch(of: /[a-z]+/) == nil) { return "icon should be a name from the list, or icon.svg" }
        if [name, about, by, search ?? ""].contains(where: { $0.unicodeScalars.contains { $0.properties.generalCategory == .control || ($0.properties.generalCategory == .format && $0 != "\u{200D}") } }) { return "there are hidden characters in its texts" }
        if sites.count > 6 { return "up to 6 sites" }
        if let bad = sites.first(where: { !Self.isSite($0) }) { return "\(bad) isn’t a site name like api.example.com" }
        if let s = search, s.isEmpty || s.count > 50 { return "search should be 1 to 50 letters" }
        if let e = every, !(1...1440).contains(e) { return "every should be 1 to 1440 minutes" }
        if let s = settings {
            if s.count > 4 { return "up to 4 settings" }
            if s.contains(where: { $0.key.wholeMatch(of: /[a-zA-Z][a-zA-Z0-9]{0,23}/) == nil || $0.name.isEmpty || $0.name.count > 32 || ($0.hint?.count ?? 0) > 60 || ($0.value?.count ?? 0) > 200 }) { return "a setting needs a short key and name" }
            if Set(s.map(\.key)).count != s.count { return "two settings share a key" }
        }
        return nil
    }

    static func isPerson(_ g: String) -> Bool { g.wholeMatch(of: /[A-Za-z0-9](-?[A-Za-z0-9]){0,38}/) != nil }

    /// A public name. Not an address, and nothing on your own network.
    static func isSite(_ s: String) -> Bool {
        guard s.count <= 100, s.wholeMatch(of: /([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,24}/) != nil else { return false }
        return !["local", "localhost", "internal", "lan", "home", "test", "invalid", "example", "arpa", "onion"].contains(String(s.split(separator: ".").last!))
    }

    /// Shapes only: nothing that loads, links or runs.
    public static func isIcon(_ d: Data) -> Bool {
        guard d.count <= 50_000, let s = String(data: d, encoding: .utf8)?.lowercased(), s.contains("<svg") else { return false }
        return !["<!", "<?", "<script", "<image", "<use", "<foreignobject", "<style", "<text", "href", "url(", "javascript:", "&"].contains(where: s.contains)
    }

    public func allows(_ u: URL) -> Bool {
        guard u.scheme?.lowercased() == "https", u.user() == nil, u.password() == nil, u.port == nil || u.port == 443, let h = u.host()?.lowercased() else { return false }
        return sites.contains(h)
    }
}

/// One line an extension shows.
public struct ExtRow: Codable, Equatable, Sendable {
    public var name: String, detail: String, value: String
    /// 0 to 1, drawn as a ring.
    public var part: Double?
    public var tint: String?
    public var link: URL?
    public var copy: String?

    /// Whatever the script gave back, tidied up. Anything odd is left out.
    public static func read(_ json: Any?) -> [ExtRow] {
        ((json as? [Any]) ?? json.map { [$0] } ?? []).prefix(50).compactMap { r in
            if let s = text(r, 200), !(r is [String: Any]) { return s.isEmpty ? nil : ExtRow(name: s, detail: "", value: "") }
            guard let d = r as? [String: Any] else { return nil }
            let name = text(d["name"], 200) ?? "", value = text(d["value"], 40) ?? ""
            guard !name.isEmpty || !value.isEmpty else { return nil }
            let part = (d["part"] as? NSNumber).map(\.doubleValue).flatMap { $0.isFinite ? min(max($0, 0), 1) : nil }
            let link = (d["link"] as? String).flatMap { $0.count <= 2000 ? URL(string: $0) : nil }.flatMap { $0.scheme?.lowercased() == "https" && $0.host() != nil && $0.user() == nil ? $0 : nil }
            return ExtRow(name: name, detail: text(d["detail"], 200) ?? "", value: value, part: part,
                          tint: (d["tint"] as? String).flatMap { ["good", "bad", "warn"].contains($0) ? $0 : nil }, link: link,
                          copy: (d["copy"] as? String).flatMap { $0.isEmpty ? nil : String($0.prefix(10_000)) })
        }
    }

    private static func text(_ v: Any?, _ most: Int) -> String? {
        let s: String
        switch v { case let t as String: s = t; case let n as NSNumber: s = n.stringValue; default: return nil }
        let clean = String(String.UnicodeScalarView(s.unicodeScalars.map { [.control, .format, .lineSeparator, .paragraphSeparator].contains($0.properties.generalCategory) && $0 != "\u{200D}" ? " " : $0 }))
        return String(clean.split(separator: " ").joined(separator: " ").prefix(most))
    }
}

/// Colours, and nothing else.
public struct ThemeFile: Codable, Equatable, Sendable, Identifiable {
    public var id: String, name: String, by: String, github: String?
    public var window: String, setup: String, tile: String, accent: String

    public static func hex(_ s: String) -> UInt32? { s.wholeMatch(of: /#[0-9a-fA-F]{6}/) == nil ? nil : UInt32(s.dropFirst(), radix: 16) }
    /// How bright a colour looks, 0 to 1.
    public static func light(_ h: UInt32) -> Double {
        func c(_ v: UInt32) -> Double { let x = Double(v & 255) / 255; return x <= 0.04045 ? x / 12.92 : pow((x + 0.055) / 1.055, 2.4) }
        return 0.2126 * c(h >> 16) + 0.7152 * c(h >> 8) + 0.0722 * c(h)
    }
    public var problem: String? {
        if id.wholeMatch(of: /[a-z0-9][a-z0-9-]{1,39}/) == nil { return "id should be 2 to 40 small letters, numbers and dashes" }
        if name.isEmpty || name.count > 24 || by.isEmpty || by.count > 40 { return "it needs a short name and who it’s by" }
        if let g = github, !Manifest.isPerson(g) { return "github should be a github name, without the @" }
        guard let w = Self.hex(window), let s = Self.hex(setup), let t = Self.hex(tile), let a = Self.hex(accent) else { return "colours look like #0f0f11" }
        // the words on it are white, and the words on the accent are black
        if max(Self.light(w), Self.light(s)) > 0.05 || Self.light(t) > 0.12 { return "too light for white text" }
        if Self.light(a) < 0.25 { return "the accent is too dark" }
        return nil
    }
}

/// Everything in the store, in one small file.
public struct StoreIndex: Codable, Equatable, Sendable {
    public struct Ext: Codable, Equatable, Sendable, Identifiable { public var about: Manifest, sha256: String; public var id: String { about.id } }
    public var themes: [ThemeFile], extensions: [Ext]

    /// One broken entry shouldn't hide the rest.
    public static func read(_ d: Data) -> StoreIndex? {
        guard let j = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any], let t = j["themes"] as? [Any], let e = j["extensions"] as? [Any] else { return nil }
        func each<T: Decodable>(_ a: [Any]) -> [T] { a.prefix(500).compactMap { $0 as? [String: Any] }.compactMap { (try? JSONSerialization.data(withJSONObject: $0)).flatMap { try? JSONDecoder().decode(T.self, from: $0) } } }
        return StoreIndex(themes: (each(t) as [ThemeFile]).filter { $0.problem == nil }, extensions: (each(e) as [Ext]).filter { $0.about.problem == nil && $0.sha256.wholeMatch(of: /[0-9a-f]{64}/) != nil })
    }
}
