import Foundation

// L'écriture française des montants, des dates et des listes, telle qu'elle est imprimée sur les documents.

extension Money {
    /// « 1 234,50 € »
    public var text: String {
        decimal.formatted(.currency(code: "EUR").locale(Locale(identifier: "fr_FR")))
    }
}

extension Day {
    static let monthNames = [
        "janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre",
    ]

    /// « 1er décembre 2026 »
    public var text: String { "\(ordinalDay) \(Day.monthNames[month - 1]) \(year)" }

    var ordinalDay: String { day == 1 ? "1er" : "\(day)" }
}

extension Array where Element == String {
    /// « Camille Martin, Alex Durand et Lou Petit »
    public var frenchList: String {
        count < 2 ? first ?? "" : dropLast().joined(separator: ", ") + " et " + last!
    }
}
