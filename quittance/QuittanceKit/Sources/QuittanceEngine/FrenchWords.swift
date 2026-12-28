import Foundation

extension Money {
    /// Le montant en toutes lettres : « sept cent quatre-vingts euros et cinquante centimes ».
    public var inWords: String {
        if cents < 0 { return "moins " + Money(cents: -cents).inWords }
        let euros = cents / 100, rest = cents % 100
        let centimes = "\(FrenchNumber.words(rest)) \(rest > 1 ? "centimes" : "centime")"
        if euros == 0, rest > 0 { return centimes }
        // « un million d'euros », mais « un million deux cents euros ».
        let unit = euros >= 1_000_000 && euros % 1_000_000 == 0 ? "d’euros" : euros > 1 ? "euros" : "euro"
        let whole = "\(FrenchNumber.words(euros)) \(unit)"
        return rest == 0 ? whole : "\(whole) et \(centimes)"
    }
}

/// Les nombres en français de France, en orthographe traditionnelle : « soixante et onze », « quatre-vingts », « deux cent mille ».
enum FrenchNumber {
    private static let small = [
        "zéro", "un", "deux", "trois", "quatre", "cinq", "six", "sept", "huit", "neuf", "dix", "onze", "douze", "treize",
        "quatorze", "quinze", "seize", "dix-sept", "dix-huit", "dix-neuf",
    ]
    private static let tens = [2: "vingt", 3: "trente", 4: "quarante", 5: "cinquante", 6: "soixante"]

    static func words(_ number: Int) -> String {
        precondition(number >= 0, "nombre négatif")
        guard number > 0 else { return small[0] }
        var parts: [String] = []
        var rest = number
        // Million et milliard sont des noms : ils prennent un « s », et laissent celui de « quatre-vingts millions ».
        for (value, name) in [(1_000_000_000, "milliard"), (1_000_000, "million")] where rest >= value {
            let count = rest / value
            parts.append("\(words(count)) \(name)\(count > 1 ? "s" : "")")
            rest %= value
        }
        if rest >= 1000 {
            let count = rest / 1000
            // Mille est invariable, et fait perdre leur « s » à « cents » et « quatre-vingts ».
            parts.append(count == 1 ? "mille" : "\(belowThousand(count, last: false)) mille")
            rest %= 1000
        }
        if rest > 0 { parts.append(belowThousand(rest, last: true)) }
        return parts.joined(separator: " ")
    }

    /// `last` : aucun autre nombre ne suit, donc « deux cents » et « quatre-vingts » gardent leur « s ».
    private static func belowThousand(_ number: Int, last: Bool) -> String {
        let hundreds = number / 100, rest = number % 100
        guard hundreds > 0 else { return belowHundred(rest, last: last) }
        let head = hundreds == 1 ? "cent" : "\(small[hundreds]) cent"
        if rest == 0 { return hundreds > 1 && last ? head + "s" : head }
        return "\(head) \(belowHundred(rest, last: last))"
    }

    private static func belowHundred(_ number: Int, last: Bool) -> String {
        switch number {
        case 0..<20: return small[number]
        case 80: return last ? "quatre-vingts" : "quatre-vingt"
        case 81...99: return "quatre-vingt-\(small[number - 80])"
        default:
            // 70 à 79 se comptent à partir de soixante : soixante-dix, soixante et onze…
            let ten = min(number / 10, 6)
            let unit = number - ten * 10
            let name = tens[ten]!
            if unit == 0 { return name }
            return unit == 1 || unit == 11 ? "\(name) et \(small[unit])" : "\(name)-\(small[unit])"
        }
    }
}
