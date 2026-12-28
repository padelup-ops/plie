/// Ce que la version gratuite permet. Le calcul et les seuils, eux, restent toujours complets.
public enum FreePlan {
    /// Encaissements notés par mois, comptés au mois de leur date.
    public static let incomesPerMonth = 5

    /// Combien il en reste à noter dans le mois de `day`, sachant les dates déjà notées.
    public static func remaining(inMonthOf day: Day, noted days: [Day]) -> Int {
        max(0, incomesPerMonth - days.count { $0.year == day.year && $0.month == day.month })
    }

    /// Le début de l'historique affiché : le trimestre en cours et le précédent, donc toujours ce qu'il reste à déclarer.
    public static func historyStart(today: Day) -> Day {
        Day.firstDay(ofMonth: (today.quarter - 1) * 3 + 1 - 3, year: today.year)
    }
}
