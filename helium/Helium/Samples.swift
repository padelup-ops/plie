import Foundation

// L'exemple proposé au premier lancement (et les captures) : une journée inventée de compléments.

enum Samples {
    static func book(today: Int) -> Book {
        let start = Day.add(today, -30)
        func time(_ h: Int, _ m: Int, _ moment: Moment) -> DoseTime { DoseTime(minutes: h * 60 + m, moment: moment) }
        func part(_ n: String, _ a: Double, _ u: Unit) -> Component { Component(name: n, amount: a, unit: u) }
        let vitamin = Treatment(name: L("Vitamine D"), note: L("Prescrite pour l’hiver"), shape: .round, tint: .yellow,
                                times: [time(9, 30, .withBreakfast)], start: start,
                                components: [part(L("Vitamine D3"), 5, .ug), part(L("Vitamine K2"), 45, .ug), part("Calcium", 160, .mg)], stock: 42)
        let omega = Treatment(name: L("Oméga 3"), note: L("Une au déjeuner, une au dîner"), shape: .softgel, tint: .amber,
                              times: [time(13, 0, .withLunch), time(19, 30, .withDinner)], start: start,
                              components: [part("EPA", 330, .mg), part("DHA", 220, .mg)], stock: 24)
        let iron = Treatment(name: L("Fer"), note: L("Cure de trois mois"), shape: .round, tint: .red,
                             times: [time(16, 0, .betweenMeals)], start: start,
                             components: [part(L("Fer"), 14, .mg), part(L("Vitamine C"), 40, .mg)], stock: 6)
        let probiotic = Treatment(name: L("Probiotique"), note: L("Deux mois, puis pause"), shape: .capsule, tint: .blue, tint2: .white,
                                  times: [time(18, 30, .beforeDinner)], start: start,
                                  components: [part("Acidophilus", 4.5, .billion), part("Lactis", 3.5, .billion), part("Rhamnosus", 2, .billion)], stock: 31)
        let magnesium = Treatment(name: L("Magnésium"), note: L("Le soir, avec un verre d’eau"), shape: .long, tint: .white,
                                  times: [time(22, 0, .bed)], start: start,
                                  components: [part(L("Magnésium"), 300, .mg), part(L("Vitamine B6"), 1.4, .mg)], stock: 50)
        var book = Book(treatments: [vitamin, omega, iron, probiotic, magnesium])
        // Les six jours d'avant : presque tout est pris.
        for n in 1...6 {
            let day = Day.add(today, -n)
            for (i, d) in Planner.doses(book, day).enumerated() where !(n == 4 && i > 3) {
                book.marks[d.id] = Mark(takenAt: Day.date(day, d.minutes + (i * 7 + n * 3) % 18))
            }
        }
        return book
    }
}
