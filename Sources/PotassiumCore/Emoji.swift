#if canImport(CoreText)
import CoreText
#endif
import Foundation

public struct Emoji: Sendable, Equatable, Identifiable {
    public let text: String
    public let name: String
    public let words: [String]
    public let toned: Bool          // takes a skin tone
    public let isSymbol: Bool
    public var id: String { text }

    /// tone 0 is the plain yellow one, 1...5 light to dark.
    public func with(tone: Int) -> String {
        guard toned, (1...5).contains(tone), let mod = Unicode.Scalar(0x1F3FA + UInt32(tone)) else { return text }
        var out = String.UnicodeScalarView()
        for s in text.unicodeScalars {
            if s.value == 0xFE0F, let last = out.last, last == mod { continue }
            out.append(s)
            if s.properties.isEmojiModifierBase { out.append(mod) }
        }
        return String(out)
    }
}

/// Built from the names in Unicode itself, so there is no list to download.
/// Only made when something asks for it.
public final class EmojiIndex: @unchecked Sendable {
    public static let shared = EmojiIndex()
    public let all: [Emoji]
    private let folded: [(name: String, words: [String])]

    init() {
        #if canImport(CoreText)
        let font = CTFontCreateWithName("AppleColorEmoji" as CFString, 16, nil)
        #else
        let font: Void = ()
        #endif
        var out: [Emoji] = []

        // sections in the order people expect: faces, people, nature, food, travel, things, symbols
        let order: [ClosedRange<UInt32>] = [
            0x1F600...0x1F64F, 0x1F910...0x1F92F, 0x1F970...0x1F97A, 0x1FAE0...0x1FAEF, 0x1F440...0x1F4FF, 0x1F90C...0x1F90F, 0x1F930...0x1F96F,
            0x1F97B...0x1F9FF, 0x1F400...0x1F43F, 0x1F300...0x1F3FA, 0x1F500...0x1F5FF, 0x1F680...0x1F6FF, 0x1FA70...0x1FADF, 0x1FAF0...0x1FAFF,
            0x1F7E0...0x1F7F0, 0x1F170...0x1F251, 0x1F004...0x1F0CF, 0x2600...0x27BF, 0x2194...0x21AA, 0x231A...0x23FF, 0x25AA...0x25FE,
            0x2934...0x2935, 0x2B05...0x2B55, 0x3030...0x303D, 0x3297...0x3299, 0x203C...0x2049, 0x2122...0x2139,
        ]
        var seen = Set<UInt32>()
        for range in order {
            for v in range where !seen.contains(v) {
                guard let s = Unicode.Scalar(v), s.properties.isEmoji, !s.properties.isEmojiModifier, !(0x1F1E6...0x1F1FF).contains(v),
                      let raw = s.properties.name, Self.draws(s, font) else { continue }
                seen.insert(v)
                let text = s.properties.isEmojiPresentation ? String(s) : String(s) + "\u{FE0F}"
                let name = raw.lowercased().replacing(" sign", with: "")
                out.append(Emoji(text: text, name: name, words: Self.extra[String(s)] ?? [], toned: s.properties.isEmojiModifierBase, isSymbol: false))
            }
        }

        for (text, name, words) in Self.joined where Self.oneGlyph(text, font) {
            out.append(Emoji(text: text, name: name, words: words, toned: text.unicodeScalars.contains { $0.properties.isEmojiModifierBase }, isSymbol: false))
        }

        for region in Locale.Region.isoRegions where region.identifier.count == 2 {
            let flag = String(String.UnicodeScalarView(region.identifier.unicodeScalars.compactMap { Unicode.Scalar(0x1F1E6 + $0.value - 65) }))
            guard Self.oneGlyph(flag, font), let name = Locale(identifier: "en_GB").localizedString(forRegionCode: region.identifier) else { continue }
            out.append(Emoji(text: flag, name: "flag " + name.lowercased(), words: ["flag", region.identifier.lowercased()], toned: false, isSymbol: false))
        }

        var have = Set(out.map(\.text))
        let symbols: [ClosedRange<UInt32>] = [
            0x2010...0x2027, 0x2030...0x205E, 0x20A0...0x20C0, 0x2100...0x214F, 0x2150...0x218B, 0x2190...0x21FF, 0x2200...0x22FF,
            0x2300...0x23FF, 0x2460...0x24FF, 0x2500...0x257F, 0x25A0...0x25FF, 0x2600...0x26FF, 0x2700...0x27BF, 0x00A1...0x00BF, 0x00D7...0x00D7,
            0x00F7...0x00F7, 0x0391...0x03C9, 0x2070...0x209C,
        ]
        for range in symbols {
            for v in range {
                guard let s = Unicode.Scalar(v), let raw = s.properties.name, !have.contains(String(s)), !have.contains(String(s) + "\u{FE0F}") else { continue }
                switch s.properties.generalCategory {
                case .format, .spaceSeparator, .control, .unassigned, .nonspacingMark, .lineSeparator, .paragraphSeparator: continue
                default: break
                }
                have.insert(String(s))
                out.append(Emoji(text: String(s), name: raw.lowercased().replacing(" sign", with: ""), words: Self.extra[String(s)] ?? [], toned: false, isSymbol: true))
            }
        }
        all = out
        folded = out.map { ($0.name, $0.words) }
    }

    /// Best matches first. `custom` is your own keywords, by emoji.
    public func search(_ query: String, custom: [String: [String]] = [:], limit: Int = 60) -> [Emoji] {
        let q = Fuzzy.fold(query.replacing("_", with: " ")).trimmingCharacters(in: .whitespaces)
        if q.isEmpty { return Array(all.prefix(limit)) }
        var hits: [(Double, Int)] = []
        for (i, e) in folded.enumerated() {
            var best = 0.0
            if let mine = custom[all[i].text], let s = mine.compactMap({ Self.word(q, Fuzzy.fold($0)) }).max() { best = s + 0.6 }
            if let s = e.words.compactMap({ Self.word(q, $0) }).max() { best = max(best, s + 0.25) }
            if let s = Self.word(q, e.name) { best = max(best, s) }
            else if let s = Fuzzy.score(folded: q, in: e.name), s >= 0.55 { best = max(best, s * 0.9) }
            if best > 0 { hits.append((best - (all[i].isSymbol ? 0.15 : 0), i)) }
        }
        return hits.sorted { $0.0 != $1.0 ? $0.0 > $1.0 : $0.1 < $1.1 }.prefix(limit).map { all[$0.1] }
    }

    private static func word(_ q: String, _ w: String) -> Double? {
        if w == q { return 1 }
        if w.hasPrefix(q) { return 0.8 + 0.1 * Double(q.count) / Double(w.count) }
        return nil
    }

    #if canImport(CoreText)
    private static func draws(_ s: Unicode.Scalar, _ font: CTFont) -> Bool {
        var units = Array(String(s).utf16)
        var glyphs = [CGGlyph](repeating: 0, count: units.count)
        return CTFontGetGlyphsForCharacters(font, &units, &glyphs, units.count)
    }

    private static func oneGlyph(_ s: String, _ font: CTFont) -> Bool {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: [.init(kCTFontAttributeName as String): font]))
        return CTLineGetGlyphCount(line) == 1
    }
    #else
    /// Windows can't be asked this way, so go by what its emoji font is known to have: up to unicode 13, and no flags of countries.
    private static func draws(_ s: Unicode.Scalar, _ font: Void) -> Bool { (s.properties.age?.major ?? 99) <= 13 }
    private static func oneGlyph(_ s: String, _ font: Void) -> Bool {
        s.unicodeScalars.contains { $0.value == 0x200D } && s.unicodeScalars.allSatisfy { ($0.properties.age?.major ?? 99) <= 13 }
    }
    #endif

    private static let joined: [(String, String, [String])] = {
        var out: [(String, String, [String])] = []
        let z = "\u{200D}", people = [("🧑", "person"), ("👩", "woman"), ("👨", "man")]
        let jobs: [(String, String, [String])] = [
            ("💻", "technologist", ["developer", "coder", "programmer"]), ("🎨", "artist", []), ("🍳", "cook", ["chef"]), ("🔬", "scientist", []),
            ("🎓", "student", ["graduate"]), ("🏫", "teacher", []), ("⚕️", "health worker", ["doctor", "nurse"]), ("🚀", "astronaut", []),
            ("🚒", "firefighter", []), ("✈️", "pilot", []), ("⚖️", "judge", []), ("🌾", "farmer", []), ("🔧", "mechanic", []), ("🏭", "factory worker", []),
            ("💼", "office worker", []), ("🎤", "singer", []), ("🦰", "red hair", []), ("🦱", "curly hair", []), ("🦳", "white hair", []), ("🦲", "bald", []),
        ]
        for (thing, job, words) in jobs { for (p, who) in people { out.append((p + z + thing, who + " " + job, words)) } }
        for (base, name) in [("🤷", "shrugging"), ("🤦", "facepalming"), ("🙋", "raising hand"), ("🙅", "gesturing no"), ("🙆", "gesturing ok"), ("💁", "tipping hand"),
                             ("🏃", "running"), ("🚶", "walking"), ("🏊", "swimming"), ("🚴", "cycling"), ("🏋️", "lifting weights"), ("🧘", "in lotus position")] {
            out.append((base + z + "♀️", "woman " + name, []))
            out.append((base + z + "♂️", "man " + name, []))
        }
        out += [
            ("❤️\u{200D}🔥", "heart on fire", ["love"]), ("❤️\u{200D}🩹", "mending heart", ["better"]), ("😮\u{200D}💨", "face exhaling", ["sigh", "phew"]),
            ("😵\u{200D}💫", "face with spiral eyes", ["dizzy"]), ("😶\u{200D}🌫️", "face in clouds", ["fog"]), ("🙂\u{200D}↔️", "head shaking", ["no"]),
            ("🙂\u{200D}↕️", "head nodding", ["yes"]), ("🏳️\u{200D}🌈", "rainbow flag", ["pride", "flag"]), ("🏳️\u{200D}⚧️", "transgender flag", ["trans", "flag"]),
            ("🏴\u{200D}☠️", "pirate flag", ["flag"]), ("🐻\u{200D}❄️", "polar bear", []), ("🐈\u{200D}⬛", "black cat", []), ("🐦\u{200D}🔥", "phoenix", []),
            ("👨\u{200D}👩\u{200D}👧", "family", []), ("👩\u{200D}❤️\u{200D}👨", "couple with heart", []), ("👁️\u{200D}🗨️", "eye in speech bubble", []),
            ("🏴󠁧󠁢󠁥󠁮󠁧󠁿", "flag england", ["flag"]), ("🏴󠁧󠁢󠁳󠁣󠁴󠁿", "flag scotland", ["flag"]), ("🏴󠁧󠁢󠁷󠁬󠁳󠁿", "flag wales", ["flag"]),
        ]
        return out
    }()

    /// The words people type that Unicode's own names miss.
    private static let extra: [String: [String]] = [
        "😂": ["lol", "laugh", "joy", "haha"], "🤣": ["rofl", "lmao", "laugh"], "😊": ["smile", "happy", "blush"], "🙂": ["smile"], "😀": ["smile", "happy"],
        "😃": ["smile", "happy"], "😄": ["smile", "happy"], "😁": ["grin", "beam"], "😅": ["sweat", "nervous", "phew"], "😍": ["love", "heart eyes"], "🥰": ["love", "hearts"],
        "😘": ["kiss"], "😎": ["cool", "sunglasses"], "🤔": ["think", "thinking", "hmm"], "😐": ["meh", "neutral"], "😑": ["expressionless"], "🙄": ["eyeroll", "roll eyes"],
        "😏": ["smirk"], "😴": ["sleep", "tired", "zzz"], "😭": ["sob", "cry", "crying"], "😢": ["cry", "sad", "tear"], "😞": ["sad"], "😔": ["sad", "pensive"], "🥺": ["please", "puppy eyes", "plead"],
        "😡": ["angry", "mad", "rage"], "😠": ["angry", "mad"], "🤬": ["swear", "cursing"], "😱": ["scream", "shock", "omg"], "😳": ["flushed", "embarrassed"], "🤯": ["mind blown", "wow"],
        "🥳": ["party", "celebrate", "birthday"], "🤩": ["star struck", "wow"], "😬": ["grimace", "awkward", "yikes"], "🤮": ["sick", "vomit"], "🤢": ["sick", "nausea"], "🤒": ["ill", "sick"],
        "😷": ["mask", "ill"], "🤗": ["hug"], "🤫": ["shh", "quiet", "secret"], "🤐": ["zip", "secret"], "😇": ["angel", "innocent"], "😈": ["devil", "evil"], "💀": ["dead", "skull"], "👻": ["ghost", "halloween"],
        "🤡": ["clown"], "💩": ["poop", "shit"], "🤖": ["robot", "bot"], "👽": ["alien"], "🙈": ["monkey", "see no evil"], "🫠": ["melt"], "🫡": ["salute", "yes sir"], "🫶": ["heart hands", "love"],
        "👍": ["+1", "yes", "like", "ok", "thumbsup", "good"], "👎": ["-1", "no", "dislike", "thumbsdown", "bad"], "👏": ["clap", "applause", "well done"], "🙏": ["pray", "please", "thanks", "thank you"],
        "👋": ["wave", "hello", "hi", "bye"], "🤝": ["deal", "agree"], "💪": ["strong", "muscle", "flex"], "🤞": ["luck", "fingers crossed"], "👌": ["ok", "perfect"], "✌": ["peace"],
        "🤙": ["call me", "shaka"], "👀": ["eyes", "look", "see"], "🤷": ["shrug", "dunno", "idk"], "🤦": ["facepalm", "doh"], "🙌": ["hooray", "praise", "yay"], "✋": ["stop", "high five"], "👉": ["point right"], "👈": ["point left"],
        "☝": ["point up"], "👇": ["point down"], "✍": ["write"], "💅": ["nails", "sass"], "❤": ["love", "red heart", "heart"], "🧡": ["love"], "💛": ["love"], "💚": ["love"], "💙": ["love"], "💜": ["love"], "🖤": ["love"], "🤍": ["love"],
        "💔": ["breakup", "sad"], "💖": ["love"], "💯": ["100", "perfect", "agree"], "🔥": ["lit", "hot", "flame"], "✨": ["sparkle", "magic", "new", "shiny"], "⭐": ["star", "favourite"], "🌟": ["star"], "💥": ["boom", "bang"],
        "🎉": ["tada", "party", "celebrate", "congrats", "hooray"], "🎊": ["party", "celebrate"], "🎂": ["birthday", "cake"], "🎁": ["gift", "present"], "🎄": ["christmas", "xmas", "tree"], "🎅": ["santa", "christmas"], "🎃": ["halloween", "pumpkin"],
        "🚀": ["ship", "launch", "fast"], "✅": ["done", "tick", "check", "yes"], "✔": ["tick", "check", "done"], "❌": ["no", "x", "wrong", "cancel"], "⚠": ["warning", "caution"], "🚨": ["alert", "siren", "emergency"], "🐛": ["bug"], "🔧": ["fix", "tool"],
        "🔨": ["fix", "tool", "build"], "💡": ["idea", "light"], "📌": ["pin"], "📎": ["attach"], "🔗": ["link", "url"], "🔒": ["locked", "secure"], "🔑": ["password"], "📅": ["date", "calendar"], "📈": ["up", "growth", "graph"], "📉": ["down", "graph"],
        "📊": ["graph", "stats"], "📝": ["note", "write"], "📷": ["photo"], "💻": ["computer", "mac"], "📱": ["phone", "iphone"], "⏰": ["alarm", "time"], "⏳": ["wait", "time"], "💰": ["money", "rich"], "💸": ["money", "spend"], "💳": ["card", "pay"],
        "🛒": ["shop", "basket"], "📦": ["parcel", "box", "delivery"], "🏠": ["home"], "🚗": ["car", "drive"], "🚌": ["bus"], "🚆": ["train"], "✈": ["plane", "flight", "travel"], "🚲": ["bike", "cycle"], "☕": ["coffee", "tea", "cafe"], "🍺": ["beer", "pint", "pub"],
        "🍻": ["cheers", "beers"], "🥂": ["cheers", "champagne"], "🍷": ["wine"], "🍕": ["pizza"], "🍔": ["burger"], "🍟": ["chips", "fries"], "🌮": ["taco"], "🍌": ["potassium"], "🥑": ["avocado"], "🌧": ["rain"], "☀": ["sun", "sunny"], "🌈": ["pride"],
        "❄": ["snow", "cold", "winter"], "⚡": ["lightning", "fast", "zap"], "🌙": ["moon", "night"], "🌍": ["earth", "world"], "🐶": ["dog"], "🐱": ["cat"], "🦊": ["fox"], "🌹": ["flower", "rose"], "🌸": ["flower", "blossom"], "⚽": ["football", "soccer"],
        "🏆": ["win", "winner", "trophy"], "🥇": ["first", "gold", "winner"], "🎮": ["game", "gaming", "controller"], "🎧": ["music", "headphones"], "🎵": ["music", "note"], "🎶": ["music", "notes"], "♻": ["recycle"], "ℹ": ["info"], "❓": ["question"], "❗": ["exclamation"],
        "⌘": ["command", "cmd"], "⌥": ["option", "alt"], "⌃": ["control", "ctrl"], "⇧": ["shift"], "⏎": ["return", "enter"], "⌫": ["backspace", "delete"], "⎋": ["escape", "esc"], "→": ["arrow", "right"], "←": ["arrow", "left"], "↑": ["arrow", "up"], "↓": ["arrow", "down"],
        "—": ["em dash"], "–": ["en dash"], "…": ["ellipsis", "dots"], "•": ["bullet"], "°": ["degrees"], "±": ["plus minus"], "×": ["times", "multiply"], "÷": ["divide"], "≠": ["not equal"], "≈": ["approx"], "≤": ["less than or equal"], "≥": ["greater than or equal"],
        "∞": ["infinity"], "√": ["square root"], "™": ["trademark", "tm"], "©": ["copyright"], "®": ["registered"], "€": ["euro"], "£": ["pound"], "¥": ["yen"], "§": ["section"], "½": ["half"], "π": ["pi"],
    ]
}
