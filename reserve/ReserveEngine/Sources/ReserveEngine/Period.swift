/// Une période de déclaration et sa date limite.
public struct Period: Hashable, Sendable {
    public let first: Day
    public let last: Day
    /// Le dernier jour du mois qui suit la période : fin du mois suivant en mensuel ; fin avril, juillet, octobre
    /// ou janvier en trimestriel. Un report officiel (week-end, jour férié) n'est pas compté : mieux vaut un jour trop tôt.
    public let due: Day

    /// La période qui contient ce jour.
    public init(containing day: Day, frequency: Frequency) {
        let length = frequency == .monthly ? 1 : 3
        let firstMonth = (day.month - 1) / length * length + 1
        first = Day.firstDay(ofMonth: firstMonth, year: day.year)
        last = Day.lastDay(ofMonth: firstMonth + length - 1, year: day.year)
        due = Day.lastDay(ofMonth: firstMonth + length, year: day.year)
    }

    public func contains(_ day: Day) -> Bool { first <= day && day <= last }

    /// La prochaine déclaration à faire : la période terminée dont la date limite n'est pas passée, sinon celle en cours.
    public static func nextDue(from today: Day, frequency: Frequency) -> Period {
        let current = Period(containing: today, frequency: frequency)
        let dayBefore = Day.lastDay(ofMonth: current.first.month - 1, year: current.first.year)
        let previous = Period(containing: dayBefore, frequency: frequency)
        return today <= previous.due ? previous : current
    }
}
