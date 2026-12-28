import Foundation

/// Un montant en centimes entiers : aucune erreur d'arrondi cachée, les totaux tombent toujours juste.
public struct Money: Hashable, Comparable, Codable, Sendable, AdditiveArithmetic {
    public var cents: Int

    public init(cents: Int) { self.cents = cents }
    public init(euros: Int) { cents = euros * 100 }

    public static let zero = Money(cents: 0)

    /// Pour l'affichage (`formatted(.currency(code: "EUR"))`), jamais pour le calcul.
    public var decimal: Decimal { Decimal(cents) / 100 }

    /// Lit ce qui est tapé dans le champ du montant : « 1 234,5 », « 1234.50 », « 12, ». Nil si ce n'est pas un montant,
    /// s'il a plus de deux décimales ou s'il atteint dix millions d'euros.
    public init?(typed text: String) {
        let compact = text.filter { !$0.isWhitespace && $0 != "€" }.replacingOccurrences(of: ",", with: ".")
        let parts = compact.split(separator: ".", omittingEmptySubsequences: false)
        guard compact.contains(where: \.isNumber), parts.count <= 2, parts[0].count <= 7,
              parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }) else { return nil }
        let decimals = parts.count == 2 ? String(parts[1]) : ""
        guard decimals.count <= 2 else { return nil }
        cents = (Int(parts[0]) ?? 0) * 100 + (Int(decimals.padding(toLength: 2, withPad: "0", startingAt: 0)) ?? 0)
    }

    public static func + (a: Money, b: Money) -> Money { Money(cents: a.cents + b.cents) }
    public static func - (a: Money, b: Money) -> Money { Money(cents: a.cents - b.cents) }
    public static func < (a: Money, b: Money) -> Bool { a.cents < b.cents }
}

/// Un pourcentage exact, gardé en millionièmes : 25,6 % = 256 000.
public struct Rate: Hashable, Comparable, Codable, Sendable {
    public let millionths: Int

    public init(millionths: Int) { self.millionths = millionths }

    /// Lit « 25,6 » ou « 25.6 » (en pour cent, quatre décimales au plus). Nil si le texte n'est pas un pourcentage de 0 à 100.
    public init?(percent text: String) {
        let parts = text.replacingOccurrences(of: ",", with: ".").split(separator: ".", omittingEmptySubsequences: false)
        let digits = parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
        guard digits, parts.count == 1 || parts.count == 2, let whole = Int(parts[0]), whole <= 100 else { return nil }
        let decimals = parts.count == 2 ? String(parts[1]) : ""
        guard decimals.count <= 4,
              let fraction = Int(decimals.padding(toLength: 4, withPad: "0", startingAt: 0)) else { return nil }
        let value = whole * 10_000 + fraction
        guard value <= 1_000_000 else { return nil }
        millionths = value
    }

    /// Le taux en pour cent, pour l'affichage : 25,6.
    public var percent: Decimal { Decimal(millionths) / 10_000 }

    /// La part du montant, arrondie au centime le plus proche.
    public func of(_ amount: Money) -> Money {
        let product = amount.cents * millionths
        let half = product < 0 ? -500_000 : 500_000
        return Money(cents: (product + half) / 1_000_000)
    }

    public static func < (a: Rate, b: Rate) -> Bool { a.millionths < b.millionths }
    public static func + (a: Rate, b: Rate) -> Rate { Rate(millionths: a.millionths + b.millionths) }

    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let text = try container.decode(String.self)
        guard let rate = Rate(percent: text) else {
            throw DecodingError.dataCorruptedError(in: container, debugDescription: "« \(text) » n'est pas un pourcentage")
        }
        self = rate
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode("\(percent)")
    }
}
