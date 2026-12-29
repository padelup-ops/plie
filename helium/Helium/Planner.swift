import Foundation

// Le calcul des journées : quelles prises, à quelle heure, et ce qu'il en reste. Aucune interface ici.

enum Planner {
    static func key(_ treatment: UUID, _ time: UUID, _ day: Int) -> String {
        "\(day)|\(treatment.uuidString)|\(time.uuidString)"
    }

    /// Ce traitement se prend-il ce jour-là ?
    static func due(_ t: Treatment, _ day: Int) -> Bool {
        if day < t.start { return false }
        if let end = t.end, day > end { return false }
        switch t.rhythm.kind {
        case .daily: return true
        case .weekdays: return t.rhythm.weekdays.contains(Day.weekday(day))
        case .interval: return Day.between(t.start, day) % max(1, t.rhythm.interval) == 0
        }
    }

    static func doses(_ book: Book, _ day: Int) -> [Dose] {
        var out: [Dose] = []
        for t in book.treatments where due(t, day) {
            for time in t.times {
                if let from = time.from, day < from { continue }
                if let until = time.until, day > until { continue }
                let id = key(t.id, time.id, day)
                let mark = book.marks[id]
                let planned = Day.order(time.minutes)
                out.append(Dose(id: id, treatment: t, time: time, day: day, minutes: mark?.movedTo ?? planned, planned: planned, mark: mark))
            }
        }
        return out.sorted { ($0.minutes, $0.treatment.name, $0.id) < ($1.minutes, $1.treatment.name, $1.id) }
    }

    /// La première prise à venir après ce jour.
    static func next(_ book: Book, after day: Int) -> Dose? {
        for n in 1...62 {
            if let d = doses(book, Day.add(day, n)).first(where: { $0.status == .pending }) { return d }
        }
        return nil
    }

    /// Les heures proposées pour reporter : à partir de l'heure prévue, ou de maintenant si elle est passée.
    static func later(_ dose: Dose, _ delay: Int, now: Date) -> Int {
        let current = Day.key(of: now) == dose.day ? Day.minutes(of: now, in: dose.day) : 0
        return max(dose.minutes, current) + delay
    }

    /// Les rappels à programmer, du plus proche au plus lointain.
    static func upcoming(_ book: Book, from now: Date, limit: Int) -> [(Date, Dose)] {
        var out: [(Date, Dose)] = []
        let today = Day.key(of: now)
        for n in 0..<62 {
            for d in doses(book, Day.add(today, n)) where d.status == .pending && d.treatment.reminders {
                let at = Day.date(d.day, d.minutes)
                if at > now { out.append((at, d)) }
            }
            if out.count > limit + 20 { break }
        }
        return Array(out.sorted { $0.0 < $1.0 }.prefix(limit))
    }

    /// Ce que l'on lit sous le nom de la prochaine prise.
    static func caption(_ d: Dose, now: Date) -> String {
        let place = d.time.moment == .none ? "" : ", " + d.time.moment.label
        guard Day.key(of: now) == d.day else { return Show.time(d.minutes) + place }
        let gap = Day.minutes(of: now, in: d.day) - d.minutes
        if gap >= -15 && gap <= 60 { return L("Maintenant") + place }
        if gap > 60 { return LF("Prévue à %@", Show.time(d.minutes)) + place }
        return Show.time(d.minutes) + place
    }

    /// Ce que l'on lit sous une prise dans la liste du jour.
    static func line(_ d: Dose) -> String {
        var s: String
        switch d.status {
        case .taken: s = LF("Prise à %@", Show.time(d.mark?.takenAt ?? Date()))
        case .skipped: s = L("Pas ce jour-là")
        case .pending:
            s = Show.time(d.minutes)
            if d.moved { s += ", " + LF("au lieu de %@", Show.time(d.planned)) } else if d.time.moment != .none { s += ", " + d.time.moment.label }
        }
        if d.time.count > 1 { s += " · ×\(d.time.count)" }
        return s
    }

    /// Un tableau de toutes les prises, à partager.
    static func csv(_ book: Book, days: Int = 90) -> String {
        func cell(_ s: String) -> String { "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\"" }
        var rows = [[L("Jour"), L("Traitement"), L("Quantité"), L("Heure prévue"), L("État"), L("Heure de prise")].map(cell).joined(separator: ";")]
        let today = Day.today
        for n in stride(from: -days, through: 0, by: 1) {
            let day = Day.add(today, n)
            for d in doses(book, day) {
                let state = d.status == .taken ? L("Prise") : d.status == .skipped ? L("Sautée") : L("Non notée")
                let date = String(format: "%04d-%02d-%02d", day / 10_000, day / 100 % 100, day % 100)
                rows.append([date, d.treatment.name, "\(d.time.count)", Show.time(d.planned), state,
                             d.mark?.takenAt.map { Show.time($0) } ?? ""].map(cell).joined(separator: ";"))
            }
        }
        return rows.joined(separator: "\n") + "\n"
    }
}
