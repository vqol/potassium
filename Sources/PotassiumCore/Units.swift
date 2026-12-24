import Foundation

public enum Dimension: String, Sendable {
    case length, mass, volume, temperature, area, speed, time, data, energy, power, pressure, angle, currency
}

public struct Unit: Sendable, Equatable {
    public let id: String          // shown after the number
    public let dim: Dimension
    let factor: Double             // to the base unit
    let offset: Double             // only temperature
    let auto: String?              // where "5 miles" goes when you don't say
    func toBase(_ v: Double) -> Double { (v + offset) * factor }
    func fromBase(_ v: Double) -> Double { v / factor - offset }
}

enum UnitTable {
    static let byName: [String: [Unit]] = {
        var map: [String: [Unit]] = [:]
        func add(_ id: String, _ dim: Dimension, _ factor: Double, _ names: String, auto: String? = nil, offset: Double = 0) {
            let u = Unit(id: id, dim: dim, factor: factor, offset: offset, auto: auto)
            for n in [id.lowercased()] + names.split(separator: ",").map(String.init) {
                if map[n]?.contains(u) != true { map[n, default: []].append(u) }
            }
        }
        add("mm", .length, 0.001, "millimetre,millimetres,millimeter,millimeters", auto: "in")
        add("cm", .length, 0.01, "centimetre,centimetres,centimeter,centimeters", auto: "in")
        add("m", .length, 1, "metre,metres,meter,meters", auto: "ft")
        add("km", .length, 1000, "kilometre,kilometres,kilometer,kilometers,kms", auto: "mi")
        add("in", .length, 0.0254, "inch,inches,\"", auto: "cm")
        add("ft", .length, 0.3048, "foot,feet,'", auto: "m")
        add("yd", .length, 0.9144, "yard,yards", auto: "m")
        add("mi", .length, 1609.344, "mile,miles", auto: "km")
        add("nmi", .length, 1852, "nautical mile,nautical miles", auto: "km")
        add("ly", .length, 9.4607304725808e15, "light year,light years", auto: "km")

        add("mg", .mass, 1e-6, "milligram,milligrams")
        add("g", .mass, 0.001, "gram,grams,gramme,grammes", auto: "oz")
        add("kg", .mass, 1, "kilo,kilos,kilogram,kilograms", auto: "lb")
        add("t", .mass, 1000, "tonne,tonnes")
        add("oz", .mass, 0.028349523125, "ounce,ounces", auto: "g")
        add("lb", .mass, 0.45359237, "lbs,pound,pounds", auto: "kg")
        add("st", .mass, 6.35029318, "stone,stones", auto: "kg")

        add("ml", .volume, 0.001, "millilitre,millilitres,milliliter,milliliters", auto: "fl oz")
        add("cl", .volume, 0.01, "centilitre,centilitres")
        add("l", .volume, 1, "litre,litres,liter,liters", auto: "pt")
        add("m³", .volume, 1000, "m3,cubic metre,cubic metres,cubic meters")
        add("tsp", .volume, 0.00492892159375, "teaspoon,teaspoons", auto: "ml")
        add("tbsp", .volume, 0.01478676478125, "tablespoon,tablespoons", auto: "ml")
        add("cup", .volume, 0.2365882365, "cups", auto: "ml")
        add("fl oz", .volume, 0.0284130625, "floz,fluid ounce,fluid ounces", auto: "ml")
        add("pt", .volume, 0.56826125, "pint,pints", auto: "l")
        add("qt", .volume, 0.946352946, "quart,quarts", auto: "l")
        add("gal", .volume, 4.54609, "gallon,gallons,uk gallon,uk gallons", auto: "l")
        add("us gal", .volume, 3.785411784, "us gallon,us gallons", auto: "l")

        add("°C", .temperature, 1, "c,celsius,degc,centigrade", auto: "°F", offset: 273.15)
        add("°F", .temperature, 5.0 / 9.0, "f,fahrenheit,degf", auto: "°C", offset: 459.67)
        add("K", .temperature, 1, "kelvin")

        add("cm²", .area, 0.0001, "cm2,sq cm")
        add("m²", .area, 1, "m2,sq m,square metre,square metres,square meters", auto: "ft²")
        add("km²", .area, 1e6, "km2,sq km,square kilometres")
        add("ft²", .area, 0.09290304, "ft2,sq ft,sqft,square foot,square feet", auto: "m²")
        add("mi²", .area, 2589988.110336, "mi2,sq mi,square miles")
        add("acre", .area, 4046.8564224, "acres", auto: "ha")
        add("ha", .area, 10000, "hectare,hectares", auto: "acre")

        add("m/s", .speed, 1, "mps,metres per second")
        add("km/h", .speed, 1 / 3.6, "kmh,kph,kmph", auto: "mph")
        add("mph", .speed, 0.44704, "mi/h,miles per hour", auto: "km/h")
        add("knots", .speed, 0.514444444444, "kn,knot,kt", auto: "km/h")

        add("ms", .time, 0.001, "millisecond,milliseconds")
        add("sec", .time, 1, "s,secs,second,seconds")
        add("min", .time, 60, "m,mins,minute,minutes")
        add("hours", .time, 3600, "h,hr,hrs,hour")
        add("days", .time, 86400, "d,day")
        add("weeks", .time, 604800, "w,wk,wks,week")
        add("months", .time, 2629746, "month")
        add("years", .time, 31556952, "y,yr,yrs,year")

        add("bits", .data, 0.125, "bit")
        add("B", .data, 1, "byte,bytes")
        for (i, p) in ["k", "m", "g", "t", "p"].enumerated() {
            let names = ["kilobyte", "megabyte", "gigabyte", "terabyte", "petabyte"][i]
            add(p.uppercased() + "B", .data, pow(1000, Double(i + 1)), names + "," + names + "s")
            add(p.uppercased() + "iB", .data, pow(1024, Double(i + 1)), "")
            add(p.uppercased() + "bit", .data, pow(1000, Double(i + 1)) / 8, p + "bits")
        }

        add("J", .energy, 1, "joule,joules")
        add("kJ", .energy, 1000, "kilojoule,kilojoules", auto: "kcal")
        add("cal", .energy, 4.184, "calorie")
        add("kcal", .energy, 4184, "calories,kilocalories", auto: "kJ")
        add("kWh", .energy, 3.6e6, "kilowatt hour,kilowatt hours")
        add("W", .power, 1, "watt,watts")
        add("kW", .power, 1000, "kilowatt,kilowatts")
        add("hp", .power, 745.699871582, "horsepower", auto: "kW")
        add("Pa", .pressure, 1, "pascal,pascals")
        add("kPa", .pressure, 1000, "")
        add("bar", .pressure, 100000, "bars", auto: "psi")
        add("psi", .pressure, 6894.757293168, "", auto: "bar")
        add("atm", .pressure, 101325, "atmosphere,atmospheres")
        add("°", .angle, .pi / 180, "deg,degree,degrees")
        add("rad", .angle, 1, "radian,radians")
        return map
    }()

    static let currencyNames: [String: String] = [
        "$": "USD", "£": "GBP", "€": "EUR", "¥": "JPY", "₹": "INR", "₩": "KRW", "₺": "TRY", "₪": "ILS", "฿": "THB",
        "a$": "AUD", "c$": "CAD", "nz$": "NZD", "hk$": "HKD", "s$": "SGD", "r$": "BRL", "zł": "PLN",
        "dollar": "USD", "dollars": "USD", "bucks": "USD", "pound": "GBP", "pounds": "GBP", "quid": "GBP", "sterling": "GBP",
        "euro": "EUR", "euros": "EUR", "yen": "JPY", "yuan": "CNY", "rmb": "CNY", "rupee": "INR", "rupees": "INR",
        "won": "KRW", "franc": "CHF", "francs": "CHF", "lira": "TRY", "real": "BRL", "reais": "BRL", "zloty": "PLN",
        "rand": "ZAR", "krona": "SEK", "krone": "NOK", "baht": "THB", "shekel": "ILS", "shekels": "ILS", "peso": "MXN", "pesos": "MXN",
    ]

    /// Every currency the European Central Bank publishes. Known up front so
    /// a currency sum can be spotted before any rates are downloaded.
    static let currencyCodes: Set<String> = [
        "EUR", "USD", "JPY", "BGN", "CZK", "DKK", "GBP", "HUF", "PLN", "RON", "SEK", "CHF", "ISK", "NOK", "TRY", "AUD", "BRL",
        "CAD", "CNY", "HKD", "IDR", "ILS", "INR", "KRW", "MXN", "MYR", "NZD", "PHP", "SGD", "THB", "ZAR",
    ]

    static func currencyCode(_ name: String) -> String? {
        if let c = currencyNames[name] { return c }
        let up = name.uppercased()
        return currencyCodes.contains(up) ? up : nil
    }

    static func units(_ name: String, rates: [String: Double]) -> [Unit] {
        let key = name.lowercased().trimmingCharacters(in: .whitespaces)
        var out = byName[key] ?? []
        if let code = currencyCode(key), let perEuro = rates[code], perEuro > 0 {
            out.append(Unit(id: code, dim: .currency, factor: 1 / perEuro, offset: 0, auto: nil))
        }
        return out
    }
}
