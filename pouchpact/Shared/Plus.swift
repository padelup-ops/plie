import Foundation

// PouchPact Premium : ce que l'abonnement débloque. Tout le reste est gratuit : le compteur, l'argent en direct, l'objectif,
// le plan de base sur 4 semaines (ou l'arrêt net), le SOS envie, l'écart honnête, le petit widget de l'écran d'accueil,
// et rejoindre le duo d'un partenaire.

enum Perk: String, CaseIterable {
    /// Inviter un partenaire à un duo (rejoindre celui d'un autre reste gratuit).
    case duoInvite
    /// Régler soi-même chaque semaine du plan de réduction.
    case customPlan
    /// Enchaîner les objectifs : en lancer un nouveau quand le précédent est atteint.
    case nextGoal
    /// Toutes les statistiques, et les quatre dernières semaines jour par jour.
    case fullStats
    /// Les widgets de l'écran verrouillé et le grand widget de l'écran d'accueil.
    case moreWidgets

    /// Pour rendre gratuite une de ces portes, l'ajouter ici suffit : elle s'ouvre partout dans l'appli et dans les
    /// widgets, et elle sort de l'écran d'abonnement.
    static let free: Set<Perk> = []

    /// Ce que l'écran d'abonnement annonce : exactement ce qui est fermé sans lui.
    static var sold: [Perk] { allCases.filter { !free.contains($0) } }

    var icon: String {
        switch self {
        case .duoInvite: return "person.2"
        case .customPlan: return "slider.horizontal.3"
        case .nextGoal: return "target"
        case .fullStats: return "chart.bar"
        case .moreWidgets: return "square.grid.2x2"
        }
    }

    var title: String {
        switch self {
        case .duoInvite: return "Invite a partner to a duo pact. They join free."
        case .customPlan: return "Custom taper plan: set every week yourself"
        case .nextGoal: return "Goal after goal: start a new one each time you fill the pouch"
        case .fullStats: return "Full stats and your last 4 weeks, day by day"
        case .moreWidgets: return "Lock Screen widgets and the wide Home Screen widget"
        }
    }
}

extension PactState {
    /// Cette porte est-elle ouverte ? `plus` est posé par l'appli d'après l'App Store (Shop.swift).
    func has(_ perk: Perk) -> Bool { plus || Perk.free.contains(perk) }
}
