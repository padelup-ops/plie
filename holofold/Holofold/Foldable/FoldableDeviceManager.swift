import CoreGraphics
import Foundation

// MARK: - L'appareil pliable
//
// Le gestionnaire reçoit ce que le système dit de l'appareil (la charnière, la fenêtre et ses zones réservées) et
// en tire l'état qui compte pour la mise en page : quel écran, quelle posture, où passe le pli. Il ne prévient que
// lorsque cet état change par paliers ; l'angle de la charnière, qui bouge sans cesse pendant qu'on plie, suit un
// autre chemin et ne redessine pas l'interface.

final class FoldableDeviceManager {
    /// L'état a changé (autre écran, autre posture, pli déplacé).
    var onState: ((FoldState) -> Void)?
    /// Seul l'angle a bougé.
    var onAngle: (() -> Void)?

    let machine: String
    /// Les dalles connues pour ce modèle (vide : pas un appareil pliable connu).
    let panels: [DisplayPanel]
    /// La taille imposée à l'objet sur cet appareil, pour qu'il garde sa taille réelle d'un écran à l'autre.
    let objectSize: Float

    private(set) var surface = FoldSurface()
    private(set) var state = FoldState()
    private var measured = HingeReading.none
    /// Une charnière imposée pour les essais et les captures : elle remplace celle du système.
    private var forced: HingeReading?

    init(machine: String = ScreenCalibrationEngine.machine) {
        self.machine = machine
        panels = FoldableCatalog.panels(machine: machine)
        objectSize = FoldGeometryEngine.objectSize(panels: panels)
    }

    /// La charnière en vigueur.
    var hinge: HingeReading { forced ?? measured }

    /// L'angle de la charnière en degrés, ou `nil` s'il n'y en a pas.
    var angle: Double? { hinge.present ? hinge.degrees : nil }

    /// Pour les essais et les captures : une charnière à cet angle (180 : à plat, 0 : fermée), ou `nil` pour
    /// revenir à celle du système.
    func force(degrees: Double?) {
        forced = degrees.map { FoldableDeviceManager.reading(degrees: $0) }
        refresh(angleMoved: true)
    }

    static func reading(degrees: Double) -> HingeReading {
        let status: HingeStatus = degrees >= 175 ? .fullyOpen : (degrees <= 5 ? .closed : .partiallyOpen)
        return HingeReading(status: status, degrees: degrees)
    }

    func update(hinge new: HingeReading) {
        guard new != measured else { return }
        measured = new
        if forced == nil { refresh(angleMoved: true) }
    }

    func update(surface new: FoldSurface) {
        guard new != surface else { return }
        surface = new
        refresh(angleMoved: false)
    }

    /// L'état pour une fenêtre donnée, sans rien modifier : la mise en page s'en sert pendant qu'elle se calcule.
    func resolve(surface: FoldSurface) -> FoldState {
        FoldableDeviceManager.settled(FoldGeometryEngine.state(hinge: hinge, surface: surface, panels: panels),
                                      previous: state, degrees: hinge.degrees)
    }

    /// Autour des angles limites, l'état ne doit pas clignoter : une fois l'objet dans le coin, il y reste tant
    /// que l'angle ne s'est pas éloigné de cinq degrés au-delà de la limite.
    static func settled(_ new: FoldState, previous: FoldState, degrees: Double) -> FoldState {
        guard previous.holographic, !new.holographic, new.posture == .laptop, previous.posture == .laptop else { return new }
        let range = FoldGeometryEngine.standing
        guard degrees > range.lowerBound - 5, degrees < range.upperBound + 5 else { return new }
        var kept = new
        kept.holographic = true
        return kept
    }

    private func refresh(angleMoved: Bool) {
        let new = resolve(surface: surface)
        if new != state {
            state = new
            onState?(new)
        } else if angleMoved {
            onAngle?()
        }
    }
}
