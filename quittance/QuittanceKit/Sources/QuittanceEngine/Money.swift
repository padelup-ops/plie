import Foundation

/// Un montant en centimes entiers : aucune erreur d'arrondi cachée, les totaux tombent toujours juste.
public struct Money: Hashable, Comparable, Codable, Sendable, AdditiveArithmetic {
    public var cents: Int

    public init(cents: Int) { self.cents = cents }
    public init(euros: Int) { cents = euros * 100 }

    public static let zero = Money(cents: 0)

    /// Lit un montant tapé au clavier : « 650 », « 650,5 », « 1 234,50 € ». Nil si ce n'est pas un montant, ou s'il dépasse
    /// un million d'euros.
    public init?(typed text: String) {
        let kept = text.filter { !$0.isWhitespace && $0 != "€" }.replacingOccurrences(of: ",", with: ".")
        let parts = kept.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 1 || parts.count == 2, parts.allSatisfy({ $0.allSatisfy { $0.isASCII && $0.isNumber } }),
              !parts[0].isEmpty, parts[0].count <= 7, let euros = Int(parts[0]) else { return nil }
        let decimals = parts.count == 2 ? String(parts[1]) : ""
        guard decimals.count <= 2, let cents = Int(decimals.padding(toLength: 2, withPad: "0", startingAt: 0)),
              euros <= 1_000_000 else { return nil }
        self.cents = euros * 100 + cents
    }

    /// Le montant tel qu'on le taperait : « 650 » ou « 650,50 ». Vide pour zéro.
    public var typed: String {
        if cents == 0 { return "" }
        return cents % 100 == 0 ? "\(cents / 100)" : String(format: "%d,%02d", cents / 100, cents % 100)
    }

    /// Pour l'affichage, jamais pour le calcul.
    public var decimal: Decimal { Decimal(cents) / 100 }

    /// Le montant × numérateur ÷ dénominateur, arrondi au centime le plus proche.
    public func scaled(by numerator: Int, over denominator: Int) -> Money {
        precondition(denominator > 0, "le dénominateur doit être positif")
        let product = cents * numerator
        let half = product < 0 ? -denominator : denominator
        return Money(cents: (2 * product + half) / (2 * denominator))
    }

    public static func + (a: Money, b: Money) -> Money { Money(cents: a.cents + b.cents) }
    public static func - (a: Money, b: Money) -> Money { Money(cents: a.cents - b.cents) }
    public static func < (a: Money, b: Money) -> Bool { a.cents < b.cents }
}
