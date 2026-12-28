import Foundation

/// Un montant en centimes entiers : aucune erreur d'arrondi cachée, les totaux tombent toujours juste.
public struct Money: Hashable, Comparable, Codable, Sendable, AdditiveArithmetic {
    public var cents: Int

    public init(cents: Int) { self.cents = cents }
    public init(euros: Int) { cents = euros * 100 }

    public static let zero = Money(cents: 0)

    /// Pour l'affichage et la saisie, jamais pour le calcul.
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
