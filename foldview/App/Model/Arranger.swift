import Observation
import Projection
import SwiftUI
import simd

/// Déplacer un objet de la pièce au doigt : on glisse pour le déplacer sur sa surface (le sol ou un mur), on pince pour
/// changer sa taille, on tourne deux doigts pour le faire pivoter.
@Observable
final class Arranger {
    @ObservationIgnored private let stage: RoomStage

    /// Le nom de l'objet en cours de déplacement (`nil` : on ne déplace rien).
    private(set) var key: String?
    /// Son nom pour l'utilisateur : « l'horloge », « la photo ».
    private(set) var title = ""
    /// Peut-il changer de mur ? (Les cadres, les affiches.)
    private(set) var onWall = false

    @ObservationIgnored private var start: Placement?
    @ObservationIgnored private var grab: Vec2?

    init(stage: RoomStage) {
        self.stage = stage
    }

    var active: Bool { key != nil }

    func begin(_ key: String, title: String) {
        self.key = key
        self.title = title
        onWall = (stage.placement(of: key)?.surface ?? .floor) != .floor
        start = nil
        grab = nil
    }

    func done() {
        key = nil
        start = nil
        grab = nil
    }

    /// Retour à la place prévue par le décor.
    func reset() {
        guard let key else { return }
        stage.place(key, at: nil)
        start = nil
        grab = nil
    }

    /// Le doigt glisse de `from` à `to`, dans une vue de taille `size` qui couvre la fenêtre. `deck` : la vue couvre
    /// la moitié couchée de l'iPhone Duo plié ; on n'y déplace que ce qui est posé sur le sol.
    func drag(from: CGPoint, to: CGPoint, in size: CGSize, deck: Bool = false) {
        guard let key, size.width > 0, size.height > 0 else { return }
        if start == nil { start = stage.placement(of: key) }
        guard let start else { return }
        if deck, start.surface != .floor { return }
        func spot(_ p: CGPoint) -> Vec2? {
            guard let anchors = stage.anchors,
                  let hit = stage.point(under: Float(p.x / size.width), Float(1 - p.y / size.height), on: start.surface, deck: deck) else { return nil }
            return anchors.coordinates(of: hit, on: start.surface)
        }
        if grab == nil { grab = spot(from) }
        guard let grab, let now = spot(to) else { return }
        var moved = start
        moved.u = max(0.03, min(0.97, start.u + now.x - grab.x))
        moved.v = max(0.03, min(0.97, start.v + now.y - grab.y))
        moved.scale = current(key)?.scale ?? start.scale
        moved.turn = current(key)?.turn ?? start.turn
        stage.place(key, at: moved)
    }

    func dragEnded() {
        start = nil
        grab = nil
    }

    @ObservationIgnored private var scaleStart: Float?
    @ObservationIgnored private var turnStart: Float?

    /// On pince : `factor` vaut 1 au début du geste.
    func pinch(_ factor: CGFloat) {
        guard let key, var placement = current(key) else { return }
        if scaleStart == nil { scaleStart = placement.scale }
        placement.scale = max(0.35, min(2.5, (scaleStart ?? 1) * Float(factor)))
        stage.place(key, at: placement)
    }

    func pinchEnded() { scaleStart = nil }

    /// On tourne deux doigts : `radians` vaut 0 au début du geste.
    func twist(_ radians: Double) {
        guard let key, var placement = current(key) else { return }
        if turnStart == nil { turnStart = placement.turn }
        // Vu d'en haut, tourner les doigts dans le sens des aiguilles d'une montre fait tourner l'objet de même.
        placement.turn = (turnStart ?? 0) - Float(radians)
        stage.place(key, at: placement)
    }

    func twistEnded() { turnStart = nil }

    /// Passe l'objet sur le mur suivant (fond, gauche, droite).
    func nextWall() {
        guard let key, var placement = current(key) else { return }
        switch placement.surface {
        case .backWall: placement.surface = .leftWall
        case .leftWall: placement.surface = .rightWall
        default: placement.surface = .backWall
        }
        placement.u = 0.5
        stage.place(key, at: placement)
        start = nil
        grab = nil
    }

    private func current(_ key: String) -> Placement? { stage.placement(of: key) }
}
