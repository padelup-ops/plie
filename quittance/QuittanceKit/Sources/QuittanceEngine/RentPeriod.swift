import Foundation

/// Un mois de loyer, ou la partie du mois où le logement est loué (entrée ou départ en cours de mois).
public struct RentPeriod: Hashable, Comparable, Codable, Sendable {
    public let first: Day
    public let last: Day

    /// Un mois complet. Le mois doit aller de 1 à 12.
    public init(year: Int, month: Int) {
        precondition((1...12).contains(month), "le mois va de 1 à 12")
        first = Day(unchecked: year, month, 1)
        last = Day(unchecked: year, month, Day.length(ofMonth: month, year: year))
    }

    public init(containing day: Day) { self.init(year: day.year, month: day.month) }

    private init(first: Day, last: Day) {
        self.first = first
        self.last = last
    }

    /// La partie de ce mois comprise dans le bail. Nil si le logement n'est pas loué du tout ce mois-là.
    public func limited(from start: Day, to end: Day?) -> RentPeriod? {
        let first = max(first, start), last = min(last, end ?? last)
        return first <= last ? RentPeriod(first: first, last: last) : nil
    }

    public var year: Int { first.year }
    public var month: Int { first.month }
    public var days: Int { last.day - first.day + 1 }
    public var daysInMonth: Int { Day.length(ofMonth: month, year: year) }
    public var isFullMonth: Bool { days == daysInMonth }

    public var fullMonth: RentPeriod { RentPeriod(year: year, month: month) }
    public var next: RentPeriod { month == 12 ? RentPeriod(year: year + 1, month: 1) : RentPeriod(year: year, month: month + 1) }
    public var previous: RentPeriod { month == 1 ? RentPeriod(year: year - 1, month: 12) : RentPeriod(year: year, month: month - 1) }

    /// La part du montant mensuel due pour cette période : au nombre de jours réels du mois, arrondie au centime.
    public func prorated(_ monthly: Money) -> Money {
        isFullMonth ? monthly : monthly.scaled(by: days, over: daysInMonth)
    }

    public static func < (a: RentPeriod, b: RentPeriod) -> Bool { (a.first, a.last) < (b.first, b.last) }

    // MARK: Écriture

    /// « décembre 2026 »
    public var monthText: String { "\(Day.monthNames[month - 1]) \(year)" }

    /// « du 1er au 31 décembre 2026 », ou « le 31 décembre 2026 » pour un seul jour.
    public var rangeText: String {
        first == last ? "le \(first.text)" : "du \(first.ordinalDay) au \(last.text)"
    }

    /// Ce qui suit « au titre du loyer » : « de décembre 2026 », « d'avril 2026 », « pour la période du 15 au 31 décembre 2026 ».
    public var complement: String {
        guard isFullMonth else {
            return first == last ? "pour la journée du \(first.text)" : "pour la période \(rangeText)"
        }
        let vowel = "aeo".contains(monthText.first!) // avril, août, octobre
        return (vowel ? "d’" : "de ") + monthText
    }
}
