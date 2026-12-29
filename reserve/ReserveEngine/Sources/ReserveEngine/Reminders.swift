/// Un rappel de déclaration : le jour où il doit sonner, et la période concernée.
public struct Reminder: Hashable, Sendable {
    public let day: Day
    public let period: Period
    /// Le nombre de jours avant la date limite.
    public let daysBefore: Int
}

extension Engine {
    /// Les rappels des prochaines déclarations, du plus proche au plus lointain. Ceux du jour même sont compris :
    /// c'est à l'app de voir si l'heure est passée.
    public func reminders(from today: Day, daysBefore: [Int], declarations: Int = 12) -> [Reminder] {
        var reminders: [Reminder] = []
        var period = nextDeclaration(from: today)
        for _ in 0..<declarations {
            for days in daysBefore {
                let day = period.due.adding(days: -days)
                if day >= today { reminders.append(Reminder(day: day, period: period, daysBefore: days)) }
            }
            period = Period(containing: period.last.adding(days: 1), frequency: profile.frequency)
        }
        return reminders.sorted { $0.day < $1.day }
    }

    /// Les seuils qu'un changement vient de faire franchir (80 %, 100 % ou seuil majoré), avec leur nouveau niveau.
    public func crossedThresholds(from before: [Receipt], to after: [Receipt], year: Int) -> [ThresholdGauge] {
        [ThresholdGauge.Kind.microCeiling, .vatExemption].flatMap { kind in
            let old = gauges(kind, receipts: before, year: year)
            return gauges(kind, receipts: after, year: year).filter { gauge in
                let previous = old.first { $0.scope == gauge.scope }?.level ?? .calm
                return gauge.level > previous
            }
        }
    }
}
