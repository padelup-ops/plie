import Foundation

/// La classe du diagnostic de performance énergétique (DPE).
public enum EnergyClass: String, Codable, CaseIterable, Sendable { case a = "A", b = "B", c = "C", d = "D", e = "E", f = "F", g = "G" }

/// Ce que le bail dit de la révision du loyer.
public struct RevisionTerms: Hashable, Sendable {
    public var hasClause: Bool
    /// Le jour à partir duquel on compte les années : la date de révision du bail, sinon sa date de prise d'effet.
    public var anchor: Day
    /// Le trimestre de référence écrit dans le bail, avec son année : c'est l'indice de départ.
    public var referenceQuarter: Quarter
    /// Le jour d'effet de la dernière révision.
    public var lastRevision: Day?
    public var zone: Zone
    /// Nil si le bailleur ne connaît pas la classe du logement.
    public var energyClass: EnergyClass?
    public var leaseStart: Day
    /// La durée du bail, en années : 3 pour un logement vide, 1 pour un meublé, 6 si le bailleur est une société.
    public var leaseYears: Int

    public init(
        hasClause: Bool, anchor: Day, referenceQuarter: Quarter, lastRevision: Day?, zone: Zone, energyClass: EnergyClass?,
        leaseStart: Day, leaseYears: Int
    ) {
        self.hasClause = hasClause
        self.anchor = anchor
        self.referenceQuarter = referenceQuarter
        self.lastRevision = lastRevision
        self.zone = zone
        self.energyClass = energyClass
        self.leaseStart = leaseStart
        self.leaseYears = leaseYears
    }

    /// Le dernier jour où le bail a été signé, renouvelé ou reconduit tacitement.
    func lastRenewal(asOf day: Day) -> Day {
        let years = max(leaseYears, 1)
        let elapsed = max(leaseStart.anniversaries(upTo: day), 0)
        return leaseStart.adding(years: elapsed / years * years)
    }
}

/// Ce qu'on peut faire un jour donné : réviser le loyer, avec quels indices, ou pourquoi pas.
public struct RevisionOutlook: Hashable, Sendable {
    public enum Obstacle: Hashable, Sendable {
        /// Sans clause de révision dans le bail, le loyer ne bouge pas.
        case noClause
        /// Logement classé F ou G.
        case energyClass(EnergyClass)
        /// La première date de révision n'est pas encore arrivée.
        case tooEarly(until: Day)
        /// Le loyer a déjà été révisé pour cette année.
        case alreadyRevised(until: Day)
    }

    /// La date de révision en cours : le dernier anniversaire passé, ou le premier à venir.
    public let dueOn: Day
    /// L'indice du trimestre de référence, et celui du même trimestre un an avant.
    public let newQuarter: Quarter
    public let oldQuarter: Quarter
    public let obstacles: [Obstacle]
    /// À afficher tant que le bailleur n'a pas indiqué la classe du logement : F et G interdisent la révision.
    public let energyClassUnknown: Bool

    public var isAllowed: Bool { obstacles.isEmpty }

    public init(terms: RevisionTerms, on day: Day) {
        let passed = terms.anchor.anniversaries(upTo: day)
        let year = max(passed, 1)
        dueOn = terms.anchor.adding(years: year)
        // Une année sautée est perdue : on compare toujours deux indices séparés d'un an, jamais plus.
        newQuarter = terms.referenceQuarter.adding(years: year)
        oldQuarter = terms.referenceQuarter.adding(years: year - 1)
        energyClassUnknown = terms.energyClass == nil

        var obstacles: [Obstacle] = []
        if !terms.hasClause { obstacles.append(.noClause) }
        if let energyClass = terms.energyClass, [.f, .g].contains(energyClass),
           terms.lastRenewal(asOf: day) >= RevisionOutlook.energyRuleStart(in: terms.zone) {
            obstacles.append(.energyClass(energyClass))
        }
        if passed < 1 {
            obstacles.append(.tooEarly(until: dueOn))
        } else if let last = terms.lastRevision, last >= dueOn {
            obstacles.append(.alreadyRevised(until: terms.anchor.adding(years: year + 1)))
        }
        self.obstacles = obstacles
    }

    /// Les baux signés, renouvelés ou reconduits depuis ce jour ne sont plus révisables si le logement est classé F ou G.
    static func energyRuleStart(in zone: Zone) -> Day {
        zone == .outreMer ? Day(unchecked: 2024, 7, 1) : Day(unchecked: 2022, 8, 24)
    }
}

/// Le calcul : loyer hors charges × nouvel indice ÷ indice du même trimestre un an avant, arrondi au centime.
public struct Revision: Hashable, Codable, Sendable {
    public let currentRent: Money
    public let quarter: Quarter
    public let newIndex: IndexValue
    public let oldIndex: IndexValue

    public init(currentRent: Money, quarter: Quarter, newIndex: IndexValue, oldIndex: IndexValue) {
        self.currentRent = currentRent
        self.quarter = quarter
        self.newIndex = newIndex
        self.oldIndex = oldIndex
    }

    /// Avec les indices du tableau. Nil s'il en manque un : le bailleur peut alors les saisir.
    public init?(currentRent: Money, quarter: Quarter, zone: Zone, table: RentIndexTable = .bundled) {
        guard let new = table.value(quarter, in: zone), let old = table.value(quarter.adding(years: -1), in: zone) else { return nil }
        self.init(currentRent: currentRent, quarter: quarter, newIndex: new, oldIndex: old)
    }

    public var newRent: Money { currentRent.scaled(by: newIndex.hundredths, over: oldIndex.hundredths) }
    public var increase: Money { newRent - currentRent }
}
