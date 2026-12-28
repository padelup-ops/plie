import Foundation

// Le calcul des journées : quels éléments tombent quel jour (répétitions, rendez-vous de plusieurs jours),
// avec les filtres de l'écran. Rien d'autre que Foundation : ce fichier se teste aussi sur Linux.

enum Planner {

    /// Les jours (à minuit) où l'élément tombe, entre `from` et `to` compris.
    static func days(of item: Item, from: Date, to: Date) -> [Date] {
        guard let start = item.start else { return [] }
        let first = Cal.startOfDay(start)
        let lower = Cal.startOfDay(from), upper = Cal.startOfDay(to)
        if upper < lower { return [] }
        var limit = upper
        if let until = item.repeatUntil, item.repeatRule != .none { limit = min(limit, Cal.startOfDay(until)) }

        switch item.repeatRule {
        case .none:
            let last = max(first, Cal.startOfDay(lastInstant(of: item)))
            var out: [Date] = []
            var day = max(first, lower)
            let stop = min(last, upper)
            while day <= stop {
                out.append(day)
                day = Cal.addDays(day, 1)
            }
            return out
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
                let day = Cal.date(y, m, p.d)
                // Un 31 dans un mois de 30 jours : le mois est sauté.
                if Cal.parts(day).m == m, day >= first, day >= lower, day <= limit { out.append(day) }
                m += 1
                if m > 12 { m = 1; y += 1 }
            }
            return out
        case .yearly:
            let p = Cal.parts(first)
            var out: [Date] = []
            for y in Cal.parts(lower).y...max(Cal.parts(lower).y, Cal.parts(limit).y) {
                let day = Cal.date(y, p.m, p.d)
                if Cal.parts(day).m == p.m, day >= first, day >= lower, day <= limit { out.append(day) }
            }
            return out
        }
    }

    /// Le dernier instant d'un élément qui ne se répète pas. Une fin à minuit pile compte pour la veille.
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
            for day in days(of: item, from: from, to: to) {
                let occ = Occ(item: item, day: day, first: item.repeatRule != .none || day == first)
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

    /// Le prochain jour où l'élément tombe, à partir de `from` (dans les deux ans).
    static func next(of item: Item, from: Date) -> Date? {
        days(of: item, from: from, to: Cal.addDays(from, 740)).first
    }
}
