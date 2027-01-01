import Observation
import SwiftUI

/// Ce que l'on regarde en ce moment. Gardé à part des écrans : plier ou déplier l'iPhone Duo ne fait rien perdre.
@MainActor @Observable
final class Desk {
    static let shared = Desk()

    enum Page: Hashable { case car(UUID), compare }
    enum Tab: String, CaseIterable {
        case ad, reliability, proofs, visit
        var name: String {
            switch self {
            case .ad: return tr("Annonce")
            case .reliability: return tr("Fiabilité")
            case .proofs: return tr("Preuves")
            case .visit: return tr("Visite")
            }
        }
    }

    /// La page de droite (iPhone Duo ouvert), ou la page ouverte par-dessus la liste (écran étroit).
    var page: Page?
    /// Les voitures ouvertes depuis la comparaison.
    var deeper: [UUID] = []
    /// Écran étroit : la liste ou la page.
    var column: NavigationSplitViewColumn = .sidebar
    /// Écran large : deux pages, ou la comparaison en grand.
    var columns: NavigationSplitViewVisibility = .doubleColumn
    var tabs: [UUID: Tab] = [:]
    /// Les verdicts déjà vus : leur panneau ne tombe qu'une fois.
    var stamped: Set<UUID> = []

    /// Une capture est en train d'être lue depuis la fiche d'une voiture.
    var busy = false

    /// Les images reçues d'une autre appli (Partager, puis Tacot), en attente de lecture.
    var incoming: [URL] = []

    func show(_ page: Page) {
        self.page = page
        deeper = []
        column = .detail
        columns = page == .compare ? .detailOnly : .doubleColumn
    }

    func close(_ id: UUID) {
        deeper.removeAll { $0 == id }
        if page == .car(id) {
            page = nil
            column = .sidebar
        }
    }
}
