import Foundation

// Le calcul des journées : quels éléments tombent quel jour (répétitions, rendez-vous de plusieurs jours),
// avec les filtres de l'écran. Rien d'autre que Foundation : ce fichier se teste aussi sur Linux.

enum Planner {

    /// Les jours (à minuit) où l'élément tombe, entre `from` et `to` compris.
    static func days(of item: Item, from: Date, to: Date) -> [Date] {
        falls(of: item, from: from, to: to).map(\.day)
    }

    /// Les mêmes jours, avec leur rang quand l'élément se répète et dure plusieurs jours.
    static func falls(of item: Item, from: Date, to: Date) -> [(day: Date, step: Int)] {
        if item.repeatRule == .none { return stretch(of: item, from: from, to: to).map { ($0, 0) } }
        let extra = span(of: item)
        let begins = starts(of: item, from: extra > 0 ? Cal.addDays(from, -extra) : from, to: to)
        if extra == 0 { return begins.map { ($0, 0) } }
        let lower = Cal.startOfDay(from), upper = Cal.startOfDay(to)
        return begins.flatMap { begin in (0...extra).map { (Cal.addDays(begin, $0), $0) } }.filter { $0.0 >= lower && $0.0 <= upper }
    }

    /// Combien de jours dure en plus du premier un élément qui se répète (moins que l'écart entre deux fois).
    static func span(of item: Item) -> Int {
        guard item.repeatRule != .none, let start = item.start, let end = item.end, end > start else { return 0 }
        let days = Cal.daysBetween(start, lastInstant(of: item))
        switch item.repeatRule {
        case .none, .daily: return 0
        case .weekly: return min(days, 6)
        case .biweekly: return min(days, 13)
        case .monthly: return min(days, 27)
        case .yearly: return min(days, 364)
        }
    }

    /// Tous les jours d'un élément qui ne se répète pas.
    private static func stretch(of item: Item, from: Date, to: Date) -> [Date] {
        guard let start = item.start else { return [] }
        let first = Cal.startOfDay(start)
        let last = max(first, Cal.startOfDay(lastInstant(of: item)))
        var out: [Date] = []
        var day = max(first, Cal.startOfDay(from))
        let stop = min(last, Cal.startOfDay(to))
        while day <= stop {
            out.append(day)
            day = Cal.addDays(day, 1)
        }
        return out
    }

    /// Le jour où commence la fois qui passe par `day` : un concert de 21 h 30 à 0 h 30, touché au lendemain, est celui de la veille.
    static func begin(of item: Item, at day: Date) -> Date {
        starts(of: item, from: Cal.addDays(day, -span(of: item)), to: day).last ?? day
    }

    /// Les jours où l'élément commence, entre `from` et `to` compris.
    static func starts(of item: Item, from: Date, to: Date) -> [Date] {
        let days = begins(of: item, from: from, to: to)
        return item.skipDays.isEmpty || item.repeatRule == .none ? days : days.filter { !item.skipDays.contains(Cal.key($0)) }
    }

    private static func begins(of item: Item, from: Date, to: Date) -> [Date] {
        guard let start = item.start else { return [] }
        let first = Cal.startOfDay(start)
        let lower = Cal.startOfDay(from), upper = Cal.startOfDay(to)
        if upper < lower { return [] }
        var limit = upper
        if let until = item.repeatUntil, item.repeatRule != .none { limit = min(limit, Cal.startOfDay(until)) }

        switch item.repeatRule {
        case .none:
            return first >= lower && first <= upper ? [first] : []
        case .daily, .weekly, .biweekly:
            let step = item.repeatRule == .daily ? 1 : (item.repeatRule == .weekly ? 7 : 14)
            if limit < first { return [] }
            var index = 0
            if lower > first {
                let gap = Cal.daysBetween(first, lower)
                index = (gap + step - 1) / step
            }
            var out: [Date] = []
            var day = Cal.addDays(first, index * step)
            while day <= limit {
                out.append(day)
                index += 1
                day = Cal.addDays(first, index * step)
            }
            return out
        case .monthly:
            let p = Cal.parts(first)
            var out: [Date] = []
            var y = Cal.parts(lower).y, m = Cal.parts(lower).m
            // Au plus les mois de l'intervalle, plus un de marge.
            for _ in 0..<(Cal.daysBetween(lower, limit) / 28 + 2) {
                // Le 31 d'un mois de 30 jours : le dernier jour du mois.
                let day = Cal.date(y, m, min(p.d, lastDay(y, m)))
                if day >= first, day >= lower, day <= limit { out.append(day) }
                m += 1
                if m > 12 { m = 1; y += 1 }
            }
            return out
        case .yearly:
            let p = Cal.parts(first)
            var out: [Date] = []
            for y in Cal.parts(lower).y...max(Cal.parts(lower).y, Cal.parts(limit).y) {
                // Un 29 février se fête le 28 les autres années.
                let day = Cal.date(y, p.m, min(p.d, lastDay(y, p.m)))
                if day >= first, day >= lower, day <= limit { out.append(day) }
            }
            return out
        }
    }

    private static func lastDay(_ year: Int, _ month: Int) -> Int {
        Cal.parts(Cal.addDays(month == 12 ? Cal.date(year + 1, 1, 1) : Cal.date(year, month + 1, 1), -1)).d
    }

    /// Le dernier instant d'un élément. Une fin à minuit pile compte pour la veille.
    static func lastInstant(of item: Item) -> Date {
        guard let start = item.start else { return Date(timeIntervalSince1970: 0) }
        guard let end = item.end, end > start else { return start }
        if !item.allDay, Cal.minutes(end) == 0, Cal.startOfDay(end) > Cal.startOfDay(start) {
            return end.addingTimeInterval(-60)
        }
        return end
    }

    static func passes(_ occ: Occ, status: Status, tags: Set<UUID>) -> Bool {
        let item = occ.item
        if item.inbox { return false }
        if !tags.isEmpty && tags.isDisjoint(with: item.tagIDs) { return false }
        switch status {
        case .open: return !item.hidden && !occ.done
        case .all: return !item.hidden
        case .hidden: return item.hidden
        }
    }

    /// Les éléments de chaque jour de l'intervalle, triés, par clé de jour (aaaammjj).
    static func agenda(_ items: [Item], from: Date, to: Date, status: Status, tags: Set<UUID>) -> [Int: [Occ]] {
        var out: [Int: [Occ]] = [:]
        let before = Cal.startOfDay(from), after = Cal.addDays(Cal.startOfDay(to), 1)
        for item in items where item.start != nil && item.kind != .memo {
            // Écarté tout de suite s'il est loin de l'intervalle : un calendrier importé compte des centaines de rendez-vous.
            if item.repeatRule == .none, let start = item.start,
               start >= after || max(item.end ?? start, start) < before { continue }
            let first = Cal.startOfDay(item.start ?? from)
            for (day, step) in falls(of: item, from: from, to: to) {
                let occ = Occ(item: item, day: day, first: item.repeatRule != .none ? step == 0 : day == first, step: step)
                if passes(occ, status: status, tags: tags) { out[Cal.key(day), default: []].append(occ) }
            }
        }
        for key in out.keys {
            out[key]?.sort { a, b in
                if a.sortKey != b.sortKey { return a.sortKey < b.sortKey }
                return a.item.title.localizedCompare(b.item.title) == .orderedAscending
            }
        }
        return out
    }

    /// Un rendez-vous qui prend toute la journée ce jour-là. Une tâche sans heure n'en est pas un.
    static func whole(_ occ: Occ) -> Bool { occ.item.kind == .event && occ.allDay }

    /// Les lignes d'une journée : à partir de `least` rendez-vous « toute la journée », une seule ligne les réunit,
    /// à la place du premier.
    static func lines(_ occs: [Occ], least: Int) -> [DayLine] {
        let long = occs.filter { Planner.whole($0) }
        guard !long.isEmpty, long.count >= least else { return occs.map { .one($0) } }
        var out: [DayLine] = []
        for occ in occs {
            if !Planner.whole(occ) { out.append(.one(occ)) } else if occ.id == long[0].id { out.append(.several(long)) }
        }
        return out
    }

    /// Le prochain jour où l'élément tombe, à partir de `from` (dans les deux ans).
    static func next(of item: Item, from: Date) -> Date? {
        days(of: item, from: from, to: Cal.addDays(from, 740)).first
    }

    /// Pour un élément qui se répète : le prochain jour qui n'est pas encore coché.
    static func nextOpen(of item: Item, from: Date) -> Date? {
        days(of: item, from: from, to: Cal.addDays(from, 740)).first { !item.doneDays.contains(Cal.key($0)) }
    }
}
