import Foundation

// BlankFix.swift — Foldboard
//
// Le clavier vide au retour dans l'app, en écran partagé sur le Duo (retours d'un testeur, 20 décembre).
//
// Ce qu'on sait : deux apps côte à côte, le clavier ouvert dans l'une ; on touche l'autre, le clavier se masque ; on
// revient, iOS crée un contrôleur neuf et ne l'affiche pas (un panneau vide à la bonne taille). De l'intérieur, ce
// clavier-là est entier : rien ne le distingue d'un bon, sauf qu'il ne reçoit aucun doigt et qu'iOS le retire de
// lui-même une à deux secondes plus tard (1,09 s, 1,68 s et 1,31 s dans les rapports des builds 282, 284 et 285).
// Le clavier rouvert ensuite s'affiche. Même défaut avec un autre clavier tiers, pas avec celui d'Apple.
//
// Ce qu'on en fait, et seulement après avoir vu un tel clavier vide (les autres iPhone ne sont pas concernés) :
//  1. d'abord, on libère le champ de texte quand le clavier part sans raison connue (ni notre touche « masquer », ni
//     l'app qui passe en arrière-plan) : iOS n'a alors plus de clavier à ramener de lui-même, et celui qu'on rouvre
//     en touchant le champ est un clavier neuf ;
//  2. si un clavier vide revient quand même après cela, on change de méthode : le clavier qui revient juste après un
//     clavier affiché est fermé tout de suite (comme au dépli) ; il suffit de retoucher le champ.
// Le clavier qui suit un clavier vide ou fermé par nous n'est jamais fermé : jamais deux fois de suite.
//
// Ici, la décision seule (vérifiée par le banc d'essai) ; les gestes sont dans le contrôleur du clavier.

enum KBBlankFix {
    /// Comment le clavier précédent est parti.
    enum Kind: String {
        /// Pas de clavier précédent récent.
        case none
        /// Affiché pour de bon, parti sans raison connue.
        case shown
        /// Masqué par notre touche, ou parti avec l'app (arrière-plan).
        case hidden
        /// Parti sans raison connue, puis champ libéré par nous.
        case released
        /// Fermé par nous (iOS ne l'aurait pas affiché).
        case closed
        /// Retiré par iOS sans un doigt : un panneau vide.
        case blank

        var label: String {
            switch self {
            case .none: return "aucun"
            case .shown: return "affiché"
            case .hidden: return "masqué"
            case .released: return "champ libéré"
            case .closed: return "fermé par nous"
            case .blank: return "vide"
            }
        }
    }

    struct State: Equatable {
        /// Jusqu'à quand on surveille (heure du monde, en secondes) : une demi-heure après le dernier clavier vide.
        var armedUntil: Double = 0
        /// Claviers vides vus.
        var seen = 0
        /// Champs libérés au départ du clavier ; claviers affichés ensuite ; claviers vides quand même.
        var tries = 0
        var wins = 0
        var fails = 0
        /// Libérer le champ ne suffit pas sur cet iPhone : on ferme le clavier qui revient.
        var closeOnReturn = false
    }

    /// Un clavier « revient » s'il apparaît au plus tard tant de secondes après le départ du précédent.
    static let returnWindow: TimeInterval = 30
    /// La fermeture au retour (elle coûte un appui de plus quand elle se trompe) regarde moins loin.
    static let closeWindow: TimeInterval = 10
    static let armedFor: TimeInterval = 30 * 60

    /// Faux dans le banc d'essai : rien n'est écrit dans les préférences.
    static var persist = true
    private static var loaded = false
    private static var current = State()
    private static let prefix = "foldboard.blankFix."

    private(set) static var state: State {
        get {
            if !loaded {
                loaded = true
                let d = UserDefaults.standard
                current.armedUntil = d.double(forKey: prefix + "armedUntil")
                current.seen = d.integer(forKey: prefix + "seen")
                current.tries = d.integer(forKey: prefix + "tries")
                current.wins = d.integer(forKey: prefix + "wins")
                current.fails = d.integer(forKey: prefix + "fails")
                current.closeOnReturn = d.bool(forKey: prefix + "closeOnReturn")
            }
            return current
        }
        set {
            loaded = true
            current = newValue
            guard persist else { return }
            let d = UserDefaults.standard
            d.set(newValue.armedUntil, forKey: prefix + "armedUntil")
            d.set(newValue.seen, forKey: prefix + "seen")
            d.set(newValue.tries, forKey: prefix + "tries")
            d.set(newValue.wins, forKey: prefix + "wins")
            d.set(newValue.fails, forKey: prefix + "fails")
            d.set(newValue.closeOnReturn, forKey: prefix + "closeOnReturn")
        }
    }

    static func armed(_ now: Double) -> Bool { now < state.armedUntil }

    /// Ce clavier qui s'en va ressemble-t-il à un panneau vide retiré par iOS ? Revenu peu après le précédent, pas un
    /// doigt, retiré entre 0,8 et 2,5 s après son apparition. Jamais celui qui suit un clavier vide ou fermé par nous
    /// (celui-là s'affiche), ni celui que nous fermons nous-mêmes.
    static func looksBlank(prev: Kind, gap: TimeInterval, life: TimeInterval, touches: Int, closedByUs: Bool) -> Bool {
        guard !closedByUs, touches == 0, prev != .closed, prev != .blank, prev != .none else { return false }
        return gap >= 0.15 && gap <= returnWindow && life >= 0.8 && life <= 2.5
    }

    /// « explained » : masqué par notre touche, ou parti avec l'app.
    static func kindAtLeave(prev: Kind, gap: TimeInterval, life: TimeInterval, touches: Int, closedByUs: Bool, explained: Bool) -> Kind {
        if closedByUs { return .closed }
        if looksBlank(prev: prev, gap: gap, life: life, touches: touches, closedByUs: false) { return .blank }
        return explained ? .hidden : .shown
    }

    /// Faut-il libérer le champ au départ de ce clavier (méthode 1) ? Écran intérieur seulement.
    static func shouldRelease(kind: Kind, inner: Bool, now: Double) -> Bool {
        kind == .shown && inner && armed(now) && !state.closeOnReturn
    }

    /// Faut-il fermer ce clavier qui revient (méthode 2) ? L'écran intérieur est vérifié au moment de fermer.
    static func shouldClose(prev: Kind, gap: TimeInterval, now: Double) -> Bool {
        prev == .shown && gap >= 0.15 && gap <= closeWindow && armed(now) && state.closeOnReturn
    }

    /// Un clavier vide vient d'être vu. « afterRelease » : le champ avait pourtant été libéré au départ du précédent.
    static func sawBlank(afterRelease: Bool, now: Double) {
        var s = state
        s.seen += 1
        s.armedUntil = now + armedFor
        if afterRelease {
            s.fails += 1
            // Une fausse alerte isolée (clavier masqué à la main en une seconde, sans y toucher) ne suffit pas quand
            // la méthode a déjà fait ses preuves.
            if s.fails * 4 > s.wins { s.closeOnReturn = true }
        }
        state = s
    }

    static func released() {
        var s = state
        s.tries += 1
        state = s
    }

    /// Le clavier rouvert après un champ libéré s'est affiché (un doigt dessus, ou resté longtemps). Revenu vite :
    /// c'est le va-et-vient entre deux apps, on continue de surveiller.
    static func won(gap: TimeInterval, now: Double) {
        var s = state
        s.wins += 1
        if gap <= 6, now < s.armedUntil { s.armedUntil = now + armedFor }
        state = s
    }

    /// Pour le rapport.
    static func line(now: Double) -> String {
        let s = state
        let left = Int(((s.armedUntil - now) / 60).rounded(.up))
        let watch = now < s.armedUntil ? "surveillé encore \(left) min" : "pas surveillé"
        let mode = s.closeOnReturn ? "fermer le clavier qui revient" : "libérer le champ au départ"
        return "clavier vide au retour : vu \(s.seen) · \(watch) · champ libéré \(s.tries) fois (affiché ensuite \(s.wins), vide \(s.fails)) · méthode : \(mode)"
    }

    /// Banc d'essai : les rapports des builds 282, 284 et 285 rejoués, puis les deux méthodes.
    static func verify() -> Bool {
        let savedPersist = persist, savedState = state
        persist = false
        state = State()
        defer {
            current = savedState
            persist = savedPersist
        }
        let t0: Double = 1_000_000
        // Tant qu'aucun clavier vide n'a été vu, rien ne change pour personne.
        let quiet = !shouldRelease(kind: .shown, inner: true, now: t0) && !shouldClose(prev: .shown, gap: 1.3, now: t0)
        // Les trois claviers vides des rapports : revenu 0,25 / 1,58 / 1,31 s après, retiré 1,09 / 1,68 / 1,31 s plus tard.
        let reports: [(TimeInterval, TimeInterval)] = [(0.25, 1.09), (1.58, 1.68), (1.31, 1.31)]
        let spotted = reports.allSatisfy { kindAtLeave(prev: .shown, gap: $0.0, life: $0.1, touches: 0, closedByUs: false, explained: false) == .blank }
        // Pas pris pour un vide : un clavier qui a servi, le premier clavier, celui qui suit un vide ou une fermeture
        // (même masqué en une seconde sans y toucher), celui qu'iOS échange en un éclair, celui qu'on ferme nous-mêmes.
        let used = kindAtLeave(prev: .shown, gap: 1.3, life: 1.3, touches: 2, closedByUs: false, explained: false) == .shown
        let firstOne = kindAtLeave(prev: .none, gap: 999, life: 1.3, touches: 0, closedByUs: false, explained: false) == .shown
        let afterBlank = kindAtLeave(prev: .blank, gap: 2.2, life: 1.5, touches: 0, closedByUs: false, explained: false) == .shown
        let afterClosed = kindAtLeave(prev: .closed, gap: 2.2, life: 1.5, touches: 0, closedByUs: false, explained: false) == .shown
        let swapped = kindAtLeave(prev: .shown, gap: 0.05, life: 0.3, touches: 0, closedByUs: false, explained: false) == .shown
        let ours = kindAtLeave(prev: .shown, gap: 1.3, life: 0.5, touches: 0, closedByUs: true, explained: false) == .closed
        let byKey = kindAtLeave(prev: .shown, gap: 1.3, life: 4, touches: 3, closedByUs: false, explained: true) == .hidden
        let sorted = used && firstOne && afterBlank && afterClosed && swapped && ours && byKey
        // Un clavier vide vu : on surveille, écran intérieur seulement, et on commence par libérer le champ.
        sawBlank(afterRelease: false, now: t0)
        let armedNow = armed(t0 + 60) && shouldRelease(kind: .shown, inner: true, now: t0 + 60)
            && !shouldRelease(kind: .shown, inner: false, now: t0 + 60) && !shouldRelease(kind: .hidden, inner: true, now: t0 + 60)
            && !shouldRelease(kind: .blank, inner: true, now: t0 + 60) && !shouldClose(prev: .shown, gap: 1.3, now: t0 + 60)
        // Le clavier rouvert s'affiche : la surveillance continue.
        released()
        won(gap: 1.2, now: t0 + 100)
        let kept = state.wins == 1 && state.tries == 1 && state.armedUntil == t0 + 100 + armedFor && !state.closeOnReturn
        // Un clavier vide malgré le champ libéré : on passe à la fermeture au retour, jamais deux fois de suite.
        released()
        sawBlank(afterRelease: true, now: t0 + 200)
        let switched = state.closeOnReturn && state.fails == 1 && !shouldRelease(kind: .shown, inner: true, now: t0 + 260)
            && shouldClose(prev: .shown, gap: 1.3, now: t0 + 260) && !shouldClose(prev: .closed, gap: 1.3, now: t0 + 260)
            && !shouldClose(prev: .blank, gap: 1.3, now: t0 + 260) && !shouldClose(prev: .hidden, gap: 1.3, now: t0 + 260)
            && !shouldClose(prev: .shown, gap: 20, now: t0 + 260) && !shouldClose(prev: .shown, gap: 0.05, now: t0 + 260)
        // Une demi-heure sans clavier vide : plus rien.
        let expired = !shouldClose(prev: .shown, gap: 1.3, now: t0 + 200 + armedFor + 1) && !armed(t0 + 200 + armedFor + 1)
        // Une fausse alerte après beaucoup de réussites ne change pas de méthode.
        state = State()
        sawBlank(afterRelease: false, now: t0)
        for _ in 0..<8 { released(); won(gap: 20, now: t0 + 10) }
        released()
        sawBlank(afterRelease: true, now: t0 + 20)
        let steady = !state.closeOnReturn && state.fails == 1 && state.wins == 8 && state.armedUntil == t0 + 20 + armedFor
        let ok = quiet && spotted && sorted && armedNow && kept && switched && expired && steady
        print("RESULT clavier_vide_retour \(ok ? "yes" : "no") (calme \(quiet), vus \(spotted), triés \(sorted), surveillé \(armedNow), réussite \(kept), bascule \(switched), fin \(expired), fausse alerte \(steady))")
        return ok
    }
}
