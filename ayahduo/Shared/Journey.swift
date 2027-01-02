import Foundation

// Le parcours : Al-Fatiha puis les sourates courtes de Juz Amma, de la plus simple à la plus longue. Chaque sourate
// est coupée en morceaux de trois ou quatre versets, un par séance de cinq minutes. Hors Ramadan : une sourate par
// semaine, et des révisions espacées (1, 3, 7, 14, 30 jours…). Rien n'est jamais repris à l'enfant : un jour manqué
// ne casse rien, la séance attend.
// Ce fichier ne dépend que de Foundation.

enum Journey {
    /// L'ordre d'apprentissage.
    static let path = [1, 112, 113, 114, 108, 103, 110, 106, 105, 111, 109, 107, 97, 102, 94, 93, 95, 101, 99, 104, 100, 96, 98]

    /// Le nombre de versets de chaque sourate du parcours (vérifié contre le contenu dans les essais).
    static let counts: [Int: Int] = [
        1: 7, 93: 11, 94: 8, 95: 8, 96: 19, 97: 5, 98: 8, 99: 8, 100: 11, 101: 11, 102: 8, 103: 3, 104: 9,
        105: 5, 106: 4, 107: 7, 108: 3, 109: 6, 110: 3, 111: 5, 112: 4, 113: 5, 114: 6,
    ]

    /// Les sourates dont le parcours guidé est gratuit. Lire et écouter toutes les sourates est toujours gratuit.
    static let free: Set<Int> = [1, 112, 113, 114]

    /// Les jours entre deux révisions d'une sourate finie.
    static let intervals = [1, 3, 7, 14, 30, 60, 120]

    /// Coupe `n` versets en morceaux de quatre au plus, de tailles voisines : 7 → 4 + 3, 11 → 4 + 4 + 3.
    static func split(_ n: Int) -> [ClosedRange<Int>] {
        guard n > 0 else { return [] }
        if n <= 4 { return [1...n] }
        let parts = (n + 3) / 4
        let base = n / parts, extra = n % parts
        var out: [ClosedRange<Int>] = [], start = 1
        for i in 0..<parts {
            let size = base + (i < extra ? 1 : 0)
            out.append(start...(start + size - 1))
            start += size
        }
        return out
    }

    static func portions(_ surah: Int) -> [Portion] {
        split(counts[surah] ?? 0).map { Portion(surah: surah, from: $0.lowerBound, to: $0.upperBound) }
    }

    /// La sourate entière.
    static func whole(_ surah: Int) -> Portion { Portion(surah: surah, from: 1, to: max(1, counts[surah] ?? 1)) }

    static func previous(_ surah: Int) -> Int? {
        guard let i = path.firstIndex(of: surah), i > 0 else { return nil }
        return path[i - 1]
    }
}

/// Où en est une sourate pour un enfant.
enum Stage: Equatable {
    /// Le parcours guidé de cette sourate demande l'abonnement (la lire reste gratuit).
    case locked
    case open
    case started
    /// Tous les versets sont enregistrés.
    case done
    /// Tous les versets ont leur étoile.
    case starred
}

/// Ce que l'accueil propose aujourd'hui.
struct Today: Equatable {
    enum Main: Equatable {
        /// La lanterne du jour.
        case lantern(day: Int)
        /// La lanterne du jour demande l'abonnement.
        case lanternLocked(day: Int)
        /// Un morceau à refaire (« encore une fois »).
        case redo(Portion)
        /// Un nouveau morceau.
        case new(Portion)
        /// Une sourate entière à réciter.
        case review(Int)
        /// La suite du parcours demande l'abonnement.
        case locked(Int)
        /// La séance du jour est faite : à demain.
        case rest
        /// Tout le parcours est fini, rien à réviser aujourd'hui.
        case finished
    }

    var main: Main
    /// La sourate suivante s'ouvre ce jour-là (rythme d'une sourate par semaine).
    var opens: DayKey?
    /// Les séances déjà finies aujourd'hui.
    var feats: Int
    var season: Season
    var phase: Phase
}

extension FamilyState {
    func isDone(_ p: Portion, _ child: String) -> Bool {
        let t = track(child)
        return !p.keys.isEmpty && p.keys.allSatisfy { t.verses[$0]?.done ?? false }
    }

    func isStarred(_ p: Portion, _ child: String) -> Bool {
        let t = track(child)
        return !p.keys.isEmpty && p.keys.allSatisfy { t.verses[$0]?.starred ?? false }
    }

    func needsRedo(_ p: Portion, _ child: String) -> Bool {
        let t = track(child)
        return p.keys.contains { t.verses[$0]?.redo ?? false }
    }

    /// Le parcours guidé de cette sourate est-il ouvert ?
    func canLearn(_ surah: Int) -> Bool { Journey.free.contains(surah) || has(.fullPath) }

    func stage(_ surah: Int, _ child: String) -> Stage {
        let whole = Journey.whole(surah)
        if isStarred(whole, child) { return .starred }
        if isDone(whole, child) { return .done }
        if !canLearn(surah) { return .locked }
        let t = track(child)
        return whole.keys.contains { t.verses[$0]?.taped != nil } ? .started : .open
    }

    /// La part de la sourate déjà enregistrée, de 0 à 1.
    func progress(_ surah: Int, _ child: String) -> Double {
        let keys = Journey.whole(surah).keys, t = track(child)
        guard !keys.isEmpty else { return 0 }
        return Double(keys.filter { t.verses[$0]?.done ?? false }.count) / Double(keys.count)
    }

    /// Le nombre d'étoiles de la sourate (une par verset validé).
    func stars(_ surah: Int, _ child: String) -> Int {
        let t = track(child)
        return Journey.whole(surah).keys.filter { t.verses[$0]?.starred ?? false }.count
    }

    func surahsDone(_ child: String) -> Int { Journey.path.filter { isDone(Journey.whole($0), child) }.count }

    /// La sourate en cours : la première du parcours qui n'est pas finie.
    func currentSurah(_ child: String) -> Int? { Journey.path.first { !isDone(Journey.whole($0), child) } }

    /// Le prochain morceau nouveau.
    func nextPortion(_ child: String) -> Portion? {
        guard let s = currentSurah(child) else { return nil }
        return Journey.portions(s).first { !isDone($0, child) }
    }

    /// Un morceau que le parent a demandé de refaire.
    func redoPortion(_ child: String) -> Portion? {
        for s in Journey.path {
            if let p = Journey.portions(s).first(where: { needsRedo($0, child) }) { return p }
        }
        return nil
    }

    /// Le jour où la révision d'une sourate finie est due.
    func reviewDue(_ surah: Int, _ child: String, _ cal: Calendar = .current) -> DayKey? {
        let t = track(child), s = String(surah)
        guard let ended = t.ended[s] else { return nil }
        let made = t.reviews[s] ?? []
        let last = made.last.map { max($0, ended) } ?? ended
        let gap = Journey.intervals[min(made.count, Journey.intervals.count - 1)]
        return Day.shift(Day.key(last, cal), by: gap, cal)
    }

    /// La sourate à réviser aujourd'hui : celle dont la révision attend depuis le plus longtemps.
    func dueReview(_ child: String, _ now: Date, _ cal: Calendar = .current) -> Int? {
        let today = Day.key(now, cal)
        var best: (surah: Int, due: DayKey)?
        for s in Journey.path {
            guard let due = reviewDue(s, child, cal), due <= today else { continue }
            if best == nil || due < (best?.due ?? due) { best = (s, due) }
        }
        return best?.surah
    }

    /// Avec le rythme d'une sourate par semaine : le jour où la sourate en cours s'ouvre, s'il n'est pas encore venu.
    func opens(_ child: String, _ now: Date, _ cal: Calendar = .current) -> DayKey? {
        guard settings.weekly, let s = currentSurah(child), let before = Journey.previous(s) else { return nil }
        let t = track(child)
        // Une sourate déjà entamée ne se referme pas.
        if Journey.whole(s).keys.contains(where: { t.verses[$0]?.taped != nil }) { return nil }
        guard let begun = t.begun[String(before)] else { return nil }
        let day = Day.shift(Day.key(begun, cal), by: 7, cal)
        return day > Day.key(now, cal) ? day : nil
    }

    /// Ce que l'accueil propose.
    func today(_ child: String, _ now: Date, _ cal: Calendar = .current) -> Today {
        let season = Ramadan.season(settings, now, cal), phase = Ramadan.phase(season, now, cal)
        let feats = track(child).feats[Day.key(now, cal)] ?? 0
        let wait = opens(child, now, cal)
        func result(_ main: Today.Main) -> Today { Today(main: main, opens: wait, feats: feats, season: season, phase: phase) }

        // Pendant le Ramadan : la lanterne du jour d'abord.
        if !settings.ramadanOff, case .day(let n) = phase, !lit(n, season, child) {
            return result(lanternOpen(n) ? .lantern(day: n) : .lanternLocked(day: n))
        }
        if let redo = redoPortion(child) { return result(.redo(redo)) }
        if feats > 0 { return result(.rest) }
        if case .day = phase, !settings.ramadanOff { return result(.rest) }
        return result(more(child, now, cal) ?? .finished)
    }

    /// Ce qui peut encore se faire, même après la séance du jour : le prochain morceau s'il est ouvert, sinon une révision.
    func more(_ child: String, _ now: Date, _ cal: Calendar = .current) -> Today.Main? {
        let wait = opens(child, now, cal)
        if let s = currentSurah(child) {
            if wait == nil {
                if let p = nextPortion(child), canLearn(s) { return .new(p) }
            }
            if let due = dueReview(child, now, cal) { return .review(due) }
            // En attendant la sourate suivante : la sourate de la semaine.
            if wait != nil, let before = Journey.previous(s) { return .review(before) }
            return canLearn(s) ? nil : .locked(s)
        }
        if let due = dueReview(child, now, cal) { return .review(due) }
        return nil
    }
}
