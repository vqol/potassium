import Foundation

/// One solid colour, read from css and written back another way.
struct Colour: Equatable {
    enum Form: String { case hex, rgb, hsl }
    var r: Int, g: Int, b: Int

    var number: UInt32 { UInt32(r) << 16 | UInt32(g) << 8 | UInt32(b) }

    /// "#f80", "#ff8800", "rgb(255, 136, 0)", "hsl(32 100% 50%)", all in small letters.
    /// `bare` also takes a hex without its #, which is only safe when a format was asked for.
    static func read(_ s: String, bare: Bool = false) -> (colour: Colour, form: Form)? {
        if let m = s.wholeMatch(of: /(#?)([0-9a-f]{6}|[0-9a-f]{3})/), bare || !m.1.isEmpty {
            let full = m.2.count == 3 ? m.2.map { "\($0)\($0)" }.joined() : String(m.2)
            guard let n = Int(full, radix: 16) else { return nil }
            return (Colour(r: n >> 16, g: n >> 8 & 255, b: n & 255), .hex)
        }
        if let m = s.wholeMatch(of: /rgb\(\s*(\d{1,3})\s*[, ]\s*(\d{1,3})\s*[, ]\s*(\d{1,3})\s*\)/),
           let r = Int(m.1), let g = Int(m.2), let b = Int(m.3), max(r, g, b) <= 255 {
            return (Colour(r: r, g: g, b: b), .rgb)
        }
        if let m = s.wholeMatch(of: /hsl\(\s*(\d{1,3}(?:\.\d+)?)(?:deg|°)?\s*[, ]\s*(\d{1,3}(?:\.\d+)?)%?\s*[, ]\s*(\d{1,3}(?:\.\d+)?)%?\s*\)/),
           let h = Double(m.1), let sat = Double(m.2), let l = Double(m.3), h <= 360, sat <= 100, l <= 100 {
            return (Colour(hue: h, saturation: sat / 100, lightness: l / 100), .hsl)
        }
        return nil
    }

    init(r: Int, g: Int, b: Int) { self.r = r; self.g = g; self.b = b }

    init(hue: Double, saturation: Double, lightness: Double) {
        let a = saturation * min(lightness, 1 - lightness)
        func part(_ n: Double) -> Int {
            let k = (n + hue / 30).truncatingRemainder(dividingBy: 12)
            return Int(((lightness - a * max(-1, min(k - 3, 9 - k, 1))) * 255).rounded())
        }
        self.init(r: part(0), g: part(8), b: part(4))
    }

    func written(_ form: Form) -> String {
        switch form {
        case .hex: return String(format: "#%06X", number)
        case .rgb: return "rgb(\(r), \(g), \(b))"
        case .hsl:
            let top = max(r, g, b), low = min(r, g, b), d = Double(top - low)
            let l = Double(top + low) / 510
            guard d > 0 else { return "hsl(0, 0%, \(Int((l * 100).rounded()))%)" }
            let s = d / 255 / (1 - abs(2 * l - 1))
            let h = top == r ? Double(g - b) / d : top == g ? Double(b - r) / d + 2 : Double(r - g) / d + 4
            let hue = (Int((h * 60).rounded()) + 360) % 360
            return "hsl(\(hue), \(Int((s * 100).rounded()))%, \(Int((l * 100).rounded()))%)"
        }
    }
}

extension Calculator {
    /// "#ff8800" on its own gives rgb, anything else on its own gives hex.
    func colours(_ q: String) -> CalcAnswer? {
        var left = q, want: Colour.Form?
        if let m = q.wholeMatch(of: /(.+?) (?:in|to|into|as) (hex|rgb|hsl)/) {
            left = String(m.1)
            want = Colour.Form(rawValue: String(m.2))
        }
        guard let (c, form) = Colour.read(left, bare: want != nil) else { return nil }
        let to = want ?? (form == .hex ? .rgb : .hex)
        return CalcAnswer(input: left, inputTag: form.rawValue, output: c.written(to), outputTag: to.rawValue, colour: c.number)
    }
}
