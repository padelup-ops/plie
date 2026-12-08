import Foundation

// MARK: - Les transitions
//
// Ouvrir, plier ou fermer l'appareil ne doit rien faire perdre : ni l'objet exposé, ni sa rotation, ni les réglages
// de profondeur. Une transition ne touche donc qu'à ce qui dépend vraiment de l'écran :
//   1. la calibration (chaque écran a la sienne) ;
//   2. la géométrie, la projection et la disposition du rendu ;
//   3. le suivi du visage (la caméra en face du spectateur n'est plus forcément la même).
// Dans cet ordre, et seulement si l'état a réellement changé. La scène, elle, n'est jamais reconstruite.

/// Ce qu'un changement d'état demande de refaire. Ce qui n'est pas dans cette liste n'est pas touché.
struct FoldTransition: Equatable {
    var from: FoldState
    var to: FoldState
    /// L'app a changé d'écran : la calibration propre à l'écran change de main.
    var displayChanged = false
    /// Les écrans vus par la scène ont changé : la projection et la disposition du rendu sont recalculées.
    var geometryChanged = false
    /// Le suivi du visage repart de zéro : la caméra en face du spectateur a pu changer.
    var restartTracking = false
    /// Le suivi continue, mais « bien en face » est à reprendre : l'objectif n'est plus placé pareil.
    var recenter = false

    var isEmpty: Bool { !displayChanged && !geometryChanged && !restartTracking && !recenter }
}

final class FoldTransitionCoordinator {
    /// Les étapes d'une transition, fournies par le chef d'orchestre. Appelées sur le fil principal, dans l'ordre.
    var adoptCalibration: ((DisplayRole) -> Void)?
    var relayout: (() -> Void)?
    var recenter: (() -> Void)?
    var restartTracking: (() -> Void)?
    /// La vue rejoint sa nouvelle place en douceur pendant ce nombre de secondes.
    var soften: ((TimeInterval) -> Void)?

    private(set) var current = FoldState()
    private(set) var last: FoldTransition?
    private(set) var count = 0

    /// Après une transition, combien de fois on a relancé un suivi resté sans caméra, et quand la suivante est due.
    private var retries = 0
    private var retryAt: TimeInterval?

    /// Ce qu'il faut refaire pour passer d'un état à l'autre.
    static func plan(from: FoldState, to: FoldState) -> FoldTransition {
        var t = FoldTransition(from: from, to: to)
        guard from != to else { return t }
        t.displayChanged = from.role != to.role
        t.geometryChanged = t.displayChanged || from.posture != to.posture || from.fold != to.fold || from.holographic != to.holographic
        // Autre écran : autre caméra, peut-être d'une autre sorte. Même écran mais autre posture : même caméra,
        // mais elle ne regarde plus le spectateur sous le même angle.
        t.restartTracking = t.displayChanged
        t.recenter = !t.displayChanged && from.posture != to.posture
        return t
    }

    /// Passe à l'état `new`. Rend ce qui a été refait, ou `nil` si rien n'a changé.
    @discardableResult
    func move(to new: FoldState, now: TimeInterval) -> FoldTransition? {
        guard new != current else { return nil }
        let t = FoldTransitionCoordinator.plan(from: current, to: new)
        current = new
        last = t
        count += 1
        if t.displayChanged { adoptCalibration?(new.role) }
        if t.geometryChanged {
            soften?(0.6)
            relayout?()
        }
        if t.restartTracking {
            restartTracking?()
            // La caméra peut être indisponible le temps que le système bascule d'un écran à l'autre.
            retries = 0
            retryAt = now + 3
        } else if t.recenter {
            recenter?()
        }
        return t
    }

    /// À appeler de temps en temps. Si, après un changement d'écran, le suivi est resté sans caméra alors que le
    /// spectateur en veut une, on le relance : deux essais, pas plus.
    /// - `cameraLess` : le suivi tourne sans caméra (inclinaison de l'appareil) ou ne tourne pas du tout.
    func recover(now: TimeInterval, wanted: Bool, cameraLess: Bool) {
        guard let due = retryAt, now >= due else { return }
        guard wanted, cameraLess, retries < 2 else {
            retryAt = nil
            return
        }
        retries += 1
        retryAt = retries < 2 ? now + 6 : nil
        restartTracking?()
    }
}
