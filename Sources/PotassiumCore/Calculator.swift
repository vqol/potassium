import Foundation

public struct CalcAnswer: Equatable, Sendable {
    public var input: String
    public var inputTag: String
    public var output: String
    public var outputTag: String
    /// What goes on the clipboard: no thousands separators.
    public var copy: String
    /// 0xRRGGBB, when the answer is a colour.
    public var colour: UInt32?

    public init(input: String, inputTag: String, output: String, outputTag: String, copy: String? = nil, colour: UInt32? = nil) {
        self.input = input
        self.inputTag = inputTag
        self.output = output
        self.outputTag = outputTag
        self.copy = copy ?? output
        self.colour = colour
    }
}

/// Sums, percentages, units, currency, time zones, dates, durations and colours.
public struct Calculator {
    public var now: Date
    public var timeZone: TimeZone
    public var locale: Locale
    /// How much of each currency one euro buys.
    public var rates: [String: Double]
    public var localCurrency: String

    public init(now: Date = Date(), timeZone: TimeZone = .current, locale: Locale = .current,
                rates: [String: Double] = [:], localCurrency: String? = nil) {
        self.now = now
        self.timeZone = timeZone
        self.locale = locale
        self.rates = rates
        self.localCurrency = localCurrency ?? locale.currency?.identifier ?? "GBP"
    }

    public func answer(_ raw: String) -> CalcAnswer? {
        let q = Self.tidy(raw)
        guard q.count >= 2, q.count <= 120 else { return nil }
        return colours(q) ?? zones(q) ?? dates(q) ?? durations(q) ?? conversion(q) ?? sum(q)
    }

    /// True when the query is a currency sum but there are no rates to answer it with.
    public func wantsRates(_ raw: String) -> Bool {
        guard rates.isEmpty else { return false }
        var probe = self
        probe.rates = Dictionary(uniqueKeysWithValues: UnitTable.currencyCodes.map { ($0, 1.0) })
        guard let a = probe.conversion(Self.tidy(raw)) else { return false }
        return a.outputTag == "currency"
    }

    static func tidy(_ raw: String) -> String {
        var q = raw.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        for lead in ["what is ", "what's ", "whats ", "how much is ", "calculate ", "convert ", "="] where q.hasPrefix(lead) {
            q = String(q.dropFirst(lead.count))
        }
        while let last = q.last, last == "?" || last == "=" || last == " " { q.removeLast() }
        return q.trimmingCharacters(in: .whitespaces)
    }

    // MARK: sums

    func sum(_ q: String) -> CalcAnswer? {
        var parser = SumParser(q, commaIsDecimal: locale.decimalSeparator == ",")
        guard let v = parser.run(), parser.didWork, v.isFinite else { return nil }
        return CalcAnswer(input: q, inputTag: "sum", output: format(v), outputTag: "answer", copy: plain(v))
    }

    /// A number typed as part of a bigger question: "5", "2.5k", "(3+4)".
    func number(_ s: String) -> Double? {
        var parser = SumParser(s, commaIsDecimal: locale.decimalSeparator == ",")
        guard let v = parser.run(), v.isFinite else { return nil }
        return v
    }

    // MARK: units and currency

    func conversion(_ q: String) -> CalcAnswer? {
        // "in" is also inches, so try every place the question could split
        for word in [" in ", " to ", " into ", " as ", " = "] {
            var search = q.endIndex
            while let r = q.range(of: word, options: .backwards, range: q.startIndex..<search) {
                let left = String(q[..<r.lowerBound]), right = String(q[r.upperBound...])
                if let a = convert(left, to: right, asked: q) { return a }
                search = r.lowerBound
            }
        }
        return convert(q, to: nil, asked: q)
    }

    private func convert(_ left: String, to right: String?, asked: String) -> CalcAnswer? {
        for from in quantities(left) {
            var target: Unit?
            if let right {
                target = UnitTable.units(right, rates: rates).first { $0.dim == from.unit.dim }
            } else if from.unit.dim == .currency {
                if from.unit.id != localCurrency { target = UnitTable.units(localCurrency, rates: rates).first { $0.dim == .currency } }
            } else if let auto = from.unit.auto {
                target = UnitTable.units(auto, rates: rates).first { $0.dim == from.unit.dim }
            }
            guard let target else { continue }
            let v = target.fromBase(from.base)
            guard v.isFinite else { continue }
            if target.dim == .currency {
                return CalcAnswer(input: money(from.unit.fromBase(from.base), from.unit.id), inputTag: from.unit.id.lowercased(),
                                  output: money(v, target.id), outputTag: "currency", copy: plain((v * 100).rounded() / 100))
            }
            let shown = format(v, digits: abs(v) >= 1000 ? 2 : 4)
            return CalcAnswer(input: right == nil ? asked : left, inputTag: from.unit.dim.rawValue,
                              output: shown + (target.id == "°" ? "" : " ") + target.id, outputTag: "answer", copy: plain(v))
        }
        return nil
    }

    struct Quantity { var base: Double; var unit: Unit }

    /// "5 km", "5 ft 10 in", "£20", "(2+3) kg". Several answers when a name is
    /// ambiguous, like pounds.
    private func quantities(_ s: String) -> [Quantity] {
        let t = s.trimmingCharacters(in: .whitespaces)
        guard t.contains(where: \.isNumber) else { return [] }

        // symbol first: £20
        for n in [3, 2, 1] where t.count > n {
            let symbol = String(t.prefix(n))
            guard UnitTable.currencyNames[symbol] != nil, !symbol.contains(where: \.isNumber),
                  symbol.contains(where: { !$0.isLetter }) else { continue }
            if let v = number(String(t.dropFirst(n))), let u = UnitTable.units(symbol, rates: rates).last(where: { $0.dim == .currency }) {
                return [Quantity(base: u.toBase(v), unit: u)]
            }
        }

        // 5 ft 10 in
        let pair = /([0-9][0-9.,]*)\s*([a-z°"'][a-z°\/²³0-9]*?)(?=\s|[0-9]|$)\s*/
        let found = t.matches(of: pair)
        if found.count > 1, found.map({ $0.0.count }).reduce(0, +) == t.count {
            var total = 0.0, first: Unit?
            for m in found {
                guard let v = number(String(m.1)) else { return [] }
                let options = UnitTable.units(String(m.2), rates: rates)
                guard let u = first == nil ? options.first : options.first(where: { $0.dim == first!.dim }), u.dim != .temperature else { return [] }
                total += u.toBase(v)
                if first == nil { first = u }
            }
            if let first { return [Quantity(base: total, unit: first)] }
        }

        // longest unit name at the end wins: "3 us gallons" before "3 us" + "gallons"
        var i = t.startIndex
        while i < t.endIndex {
            let name = String(t[i...])
            let options = UnitTable.units(name, rates: rates)
            if !options.isEmpty, i > t.startIndex, let v = number(String(t[..<i])) {
                return options.map { Quantity(base: $0.toBase(v), unit: $0) }
            }
            i = t.index(after: i)
        }
        return []
    }

    // MARK: durations

    func durations(_ q: String) -> CalcAnswer? {
        // 9:15 to 17:45
        if let m = q.wholeMatch(of: /(.+?)\s*(?:to|until|-)\s*(.+)/),
           let a = Self.clock(String(m.1)), let b = Self.clock(String(m.2)),
           a.explicit, b.explicit {
            let mins = (b.minutes - a.minutes + 1440) % 1440
            return CalcAnswer(input: q, inputTag: "time", output: Self.span(Double(mins) * 60), outputTag: "duration")
        }

        return spans(q)
    }

    /// "1h 20m + 45m", "3 hours - 45 min", and "250 min" on its own.
    private func spans(_ q: String) -> CalcAnswer? {
        var total = 0.0, sign = 1.0, units = 0, ops = 0, biggest = 0.0
        var rest = q[...]
        while !rest.isEmpty {
            rest = rest.drop { $0 == " " }
            if rest.isEmpty { break }
            if let f = rest.first, f == "+" || f == "-" {
                guard units > 0 else { return nil }
                sign = f == "+" ? 1 : -1
                ops += 1
                rest = rest.dropFirst()
                continue
            }
            guard let m = rest.prefixMatch(of: /([0-9]+(?:\.[0-9]+)?)\s*([a-z]+)/),
                  let v = Double(String(m.1)), let u = Self.timeUnit(String(m.2)) else { return nil }
            total += sign * v * u
            biggest = max(biggest, u)
            units += 1
            rest = rest[m.range.upperBound...]
        }
        // one unit alone only counts if it reads better split up: 250 min, not 3d
        guard units > 0, ops > 0 || (units == 1 && biggest <= 60 && abs(total) >= 5400) else { return nil }
        return CalcAnswer(input: q, inputTag: "time", output: Self.span(total), outputTag: "duration")
    }

    private static func timeUnit(_ s: String) -> Double? {
        UnitTable.byName[s]?.first { $0.dim == .time && $0.factor >= 1 && $0.factor <= 604800 }?.factor
    }

    static func span(_ seconds: Double) -> String {
        let neg = seconds < 0
        var left = Int(abs(seconds).rounded())
        var out: [String] = []
        for (size, name) in [(86400, "d"), (3600, "h"), (60, "m"), (1, "s")] where left >= size {
            out.append("\(left / size)\(name)")
            left %= size
        }
        return (neg ? "-" : "") + (out.isEmpty ? "0m" : out.joined(separator: " "))
    }

    // MARK: numbers on screen

    func format(_ v: Double, digits: Int = 8) -> String {
        if v != 0, abs(v) >= 1e15 || abs(v) < 1e-6 {
            return String(format: "%.6g", v)
        }
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.maximumFractionDigits = digits
        let r = clean(v)
        return f.string(from: NSNumber(value: r == 0 ? 0 : r)) ?? String(r)
    }

    private func plain(_ v: Double) -> String {
        if v != 0, abs(v) >= 1e15 || abs(v) < 1e-6 { return String(format: "%.6g", v) }
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.usesGroupingSeparator = false
        f.maximumFractionDigits = 8
        let r = clean(v)
        return f.string(from: NSNumber(value: r == 0 ? 0 : r)) ?? String(r)
    }

    /// 0.1 + 0.2 is 0.3 to anyone reading it.
    private func clean(_ v: Double) -> Double { Double(String(format: "%.13g", v)) ?? v }

    private func money(_ v: Double, _ code: String) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .currency
        f.currencyCode = code
        return f.string(from: NSNumber(value: v)) ?? "\(v) \(code)"
    }
}

/// A small sum reader. No eval, nothing from the outside gets run.
struct SumParser {
    private enum Token: Equatable {
        case num(Double), op(Character), word(String), open, close, percent, bang
        var isNumber: Bool { if case .num = self { true } else { false } }
    }
    private struct Value { var v: Double; var percent = false; var plain: Double { percent ? v / 100 : v } }

    private var tokens: [Token] = []
    private var i = 0
    private var depth = 0
    private(set) var didWork = false
    private var bad = false

    static let functions: [String: (Double) -> Double] = [
        "sqrt": { $0.squareRoot() }, "cbrt": { cbrt($0) }, "abs": { abs($0) }, "round": { $0.rounded() }, "floor": { floor($0) },
        "ceil": { ceil($0) }, "ln": { log($0) }, "log": { log10($0) }, "log2": { log2($0) }, "exp": { exp($0) },
        "sin": { sin($0) }, "cos": { cos($0) }, "tan": { tan($0) }, "asin": { asin($0) }, "acos": { acos($0) }, "atan": { atan($0) },
    ]
    static let constants: [String: Double] = ["pi": .pi, "π": .pi, "tau": 2 * .pi, "e": exp(1.0)]
    static let suffix: [String: Double] = ["k": 1e3, "m": 1e6, "mn": 1e6, "million": 1e6, "bn": 1e9, "billion": 1e9, "thousand": 1e3, "trillion": 1e12]

    init(_ s: String, commaIsDecimal: Bool) {
        var text = s
        for (a, b) in [("divided by", "/"), ("multiplied by", "*"), ("to the power of", "^"), ("times", "*"), ("plus", "+"),
                       ("minus", "-"), ("over", "/"), ("squared", "^2"), ("cubed", "^3"), ("percent", "%"), ("**", "^"),
                       ("×", "*"), ("·", "*"), ("÷", "/"), ("−", "-"), ("²", "^2"), ("³", "^3"), ("√", "sqrt ")] {
            text = text.replacing(a, with: b)
        }
        let c = Array(text)
        var n = 0
        while n < c.count {
            let ch = c[n]
            if ch.isWhitespace { n += 1; continue }
            if ch.isASCII && ch.isNumber || (ch == "." && n + 1 < c.count && c[n + 1].isNumber) {
                var digits = ""
                while n < c.count {
                    let d = c[n]
                    if d.isASCII && d.isNumber { digits.append(d) }
                    else if d == (commaIsDecimal ? "," : "."), n + 1 < c.count, c[n + 1].isNumber, !digits.contains(".") { digits.append(".") }
                    else if d == (commaIsDecimal ? "." : ","), n + 3 < c.count, c[(n + 1)...(n + 3)].allSatisfy(\.isNumber),
                            n + 4 >= c.count || !c[n + 4].isNumber { }
                    else { break }
                    n += 1
                }
                guard let v = Double(digits) else { bad = true; return }
                tokens.append(.num(v))
                continue
            }
            if ch == "x", case .some(let last) = tokens.last, last == .close || last == .percent || last.isNumber,
               n + 1 < c.count, c[n + 1].isWhitespace || c[n + 1].isNumber || c[n + 1] == "(" {
                tokens.append(.op("*")); n += 1; continue
            }
            if ch.isLetter {
                var w = ""
                while n < c.count, c[n].isLetter || (!w.isEmpty && w == "log" && c[n] == "2") { w.append(c[n]); n += 1 }
                tokens.append(.word(w))
                continue
            }
            switch ch {
            case "+", "-", "*", "/", "^": tokens.append(.op(ch))
            case "(": tokens.append(.open)
            case ")": tokens.append(.close)
            case "%": tokens.append(.percent)
            case "!": tokens.append(.bang)
            default: bad = true; return
            }
            n += 1
        }
    }

    mutating func run() -> Double? {
        guard !bad, !tokens.isEmpty, tokens.count < 200 else { return nil }
        guard let v = expr(), i == tokens.count else { return nil }
        return v.plain
    }

    private var peek: Token? { i < tokens.count ? tokens[i] : nil }

    private mutating func expr() -> Value? {
        depth += 1
        defer { depth -= 1 }
        guard depth < 40, var l = term() else { return nil }
        while case .op(let o)? = peek, o == "+" || o == "-" {
            i += 1
            guard let r = term() else { return nil }
            didWork = true
            // 50 + 10% means ten percent of the fifty
            let add = r.percent && !l.percent ? l.v * r.v / 100 : (l.percent && r.percent ? r.v : r.plain)
            let base = l.percent && r.percent ? l.v : l.plain
            l = Value(v: o == "+" ? base + add : base - add, percent: l.percent && r.percent)
        }
        return l
    }

    private mutating func term() -> Value? {
        guard var l = unary() else { return nil }
        while let t = peek {
            switch t {
            case .op("*"), .op("/"):
                i += 1
                guard let r = unary() else { return nil }
                l = Value(v: t == .op("*") ? l.plain * r.plain : l.plain / r.plain)
            case .word("mod"):
                i += 1
                guard let r = unary() else { return nil }
                l = Value(v: l.plain.truncatingRemainder(dividingBy: r.plain))
            case .word("of"):
                guard l.percent else { return nil }
                i += 1
                guard let r = unary() else { return nil }
                l = Value(v: l.plain * r.plain)
            case .word("off"):
                guard l.percent else { return nil }
                i += 1
                guard let r = unary() else { return nil }
                l = Value(v: r.plain * (1 - l.plain))
            case .open:
                guard let r = unary() else { return nil }
                l = Value(v: l.plain * r.plain)
            case .word(let w) where Self.constants[w] != nil || Self.functions[w] != nil:
                guard let r = unary() else { return nil }
                l = Value(v: l.plain * r.plain)
            default:
                return l
            }
            didWork = true
        }
        return l
    }

    private mutating func unary() -> Value? {
        if peek == .op("-") {
            i += 1
            guard let v = unary() else { return nil }
            return Value(v: -v.v, percent: v.percent)
        }
        if peek == .op("+") { i += 1; return unary() }
        guard let base = postfix() else { return nil }
        if peek == .op("^") {
            i += 1
            guard let e = unary() else { return nil }
            didWork = true
            return Value(v: pow(base.plain, e.plain))
        }
        return base
    }

    private mutating func postfix() -> Value? {
        guard var v = primary() else { return nil }
        while let t = peek {
            if t == .percent { i += 1; v = Value(v: v.v, percent: true) }
            else if t == .bang {
                guard v.v >= 0, v.v <= 170, v.v == v.v.rounded() else { return nil }
                i += 1
                didWork = true
                v = Value(v: (0..<Int(v.v)).reduce(1.0) { $0 * Double($1 + 1) })
            } else { break }
        }
        return v
    }

    private mutating func primary() -> Value? {
        guard let t = peek else { return nil }
        i += 1
        switch t {
        case .num(let n):
            if case .word(let w)? = peek, let s = Self.suffix[w] { i += 1; return Value(v: n * s) }
            return Value(v: n)
        case .open:
            guard let v = expr(), peek == .close else { return nil }
            i += 1
            return v
        case .word(let w):
            if let c = Self.constants[w] { return Value(v: c) }
            guard let f = Self.functions[w] else { return nil }
            guard let v = peek == .open ? primary() : unary() else { return nil }
            didWork = true
            return Value(v: f(v.plain))
        default:
            return nil
        }
    }
}
