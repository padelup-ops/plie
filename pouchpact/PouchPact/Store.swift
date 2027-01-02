import SwiftUI
import WidgetKit

// Le pacte en mémoire : l'écran le lit ici, chaque changement est enregistré sur l'appareil et rafraîchit les widgets.

/// L'heure de l'appli. Les captures d'écran peuvent la décaler.
enum Clock {
    static var shift: TimeInterval = 0
    static var now: Date { Date().addingTimeInterval(shift) }
}

@Observable
final class PactStore {
    private(set) var state = PactState()
    /// Faux pour les captures d'écran : rien n'est enregistré.
    @ObservationIgnored var persists = true
    /// Jusqu'à quand le dernier sachet déclaré peut être annulé d'un toucher.
    private(set) var undoUntil: Date?

    func load() {
        if let s = PactVault.load() { state = s }
    }

    func update(_ change: (inout PactState) -> Void) {
        var s = state
        change(&s)
        guard s != state else { return }
        state = s
        save()
    }

    func replace(_ new: PactState) {
        state = new
        undoUntil = nil
        save()
    }

    private func save() {
        guard persists else { return }
        PactVault.save(state)
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Déclare des sachets pris. Un toucher de trop s'annule pendant quelques secondes.
    func log(_ count: Int) {
        update { $0.log(count, Clock.now) }
        undoUntil = Clock.now.addingTimeInterval(8)
    }

    func undo() {
        update { _ = $0.undoLast(Clock.now) }
        undoUntil = nil
    }

    func forgetUndo() { undoUntil = nil }

    /// Tout effacer : l'appli repart de l'accueil.
    func startOver() {
        // L'abonnement appartient au compte Apple, pas au pacte : il survit à l'effacement.
        let plus = state.plus
        state = PactState()
        state.plus = plus
        undoUntil = nil
        guard persists else { return }
        PactVault.erase()
        WidgetCenter.shared.reloadAllTimelines()
    }
}
