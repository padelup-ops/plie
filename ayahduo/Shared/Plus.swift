import Foundation

// L'abonnement Famille : ce qu'il débloque. Le texte du Coran n'est jamais une de ces portes : toutes les sourates de
// l'appli se lisent et s'écoutent gratuitement. Gratuit aussi : le parcours guidé d'Al-Fatiha et de trois sourates
// courtes, le duo sur un même appareil, les sept premières lanternes du Ramadan, et rejoindre la famille d'un autre
// appareil.

enum Perk: String, CaseIterable {
    /// Le parcours guidé de toutes les sourates (au-delà des quatre gratuites).
    case fullPath
    /// Les lanternes 8 à 30 du Ramadan et leurs badges.
    case ramadan
    /// Relier un deuxième appareil par iCloud (le rejoindre reste gratuit).
    case cloudDuo
    /// Jusqu'à quatre enfants.
    case children
    /// Les rapports du parent : semaine par semaine, et les enregistrements gardés.
    case reports

    /// Pour rendre gratuite une de ces portes, l'ajouter ici suffit : elle s'ouvre partout et sort de l'écran d'abonnement.
    static let free: Set<Perk> = []

    /// Ce que l'écran d'abonnement annonce : exactement ce qui est fermé sans lui.
    static var sold: [Perk] { allCases.filter { !free.contains($0) } }

    var icon: String {
        switch self {
        case .fullPath: return "map.fill"
        case .ramadan: return "moon.stars.fill"
        case .cloudDuo: return "person.2.fill"
        case .children: return "figure.2.and.child.holdinghands"
        case .reports: return "chart.bar.fill"
        }
    }

    var title: String {
        switch self {
        case .fullPath: return tr("The full guided path: every short surah, step by step", "Tout le parcours guidé : chaque sourate courte, pas à pas")
        case .ramadan: return tr("All 30 Ramadan lanterns and their badges", "Les 30 lanternes du Ramadan et leurs badges")
        case .cloudDuo: return tr("Link a second device: listen and give stars from your own phone", "Relier un deuxième appareil : écouter et donner l'étoile depuis votre téléphone")
        case .children: return tr("Up to 4 children, each with their own path", "Jusqu'à 4 enfants, chacun son parcours")
        case .reports: return tr("Parent reports and kept recordings", "Les rapports parent et les enregistrements gardés")
        }
    }
}

extension FamilyState {
    /// L'abonnement est actif ici (App Store), ou chez un autre appareil de la famille reliée.
    var premium: Bool { plus || (duo != nil && plusShared != nil) }

    /// Cette porte est-elle ouverte ?
    func has(_ perk: Perk) -> Bool { premium || Perk.free.contains(perk) }
}
