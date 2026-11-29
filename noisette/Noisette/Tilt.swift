import CoreMotion
import Foundation
import simd
import UIKit

/// L'inclinaison de l'appareil, lue par le gyroscope et l'accéléromètre (CoreMotion fusionne les deux).
/// On ne demande aucune autorisation : ce sont les capteurs de mouvement de base.
///
/// Le joueur choisit sa position de repos : `calibrate()` retient la gravité du moment comme « poêle à plat ».
/// Ensuite `value` donne l'écart par rapport à ce repos, de -1 à 1 sur chaque axe (x vers la droite, y vers le bas de l'écran).
///
/// Le jeu vient lire la mesure la plus récente à chaque image (`value`) : rien n'attend dans une file,
/// donc le beurre ne prend jamais de retard sur la main, même si l'affichage est chargé.
final class TiltSensor {
    /// Angle (en degrés) qui donne l'inclinaison maximale.
    static let fullTilt = 20.0

    private let manager = CMMotionManager()
    private var gravity = SIMD3<Double>(0, 0, -1)
    private var axisX = SIMD3<Double>(1, 0, 0)
    private var axisY = SIMD3<Double>(0, 1, 0)
    private(set) var hasReading = false

    /// Dans quel sens l'écran est affiché (iPad en paysage, par exemple) : l'inclinaison suit l'image, pas le boîtier.
    var orientation: UIInterfaceOrientation = .portrait

    var available: Bool { manager.isDeviceMotionAvailable }

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 100
        manager.startDeviceMotionUpdates()
    }

    func stop() {
        if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() }
        hasReading = false
    }

    /// Prend la dernière mesure du capteur.
    private func refresh() {
        guard let g = manager.deviceMotion?.gravity else { return }
        gravity = SIMD3<Double>(g.x, g.y, g.z)
        if !hasReading {
            hasReading = true
            calibrate()
        }
    }

    /// La position actuelle de l'appareil devient la position de repos.
    func calibrate() {
        if let g = manager.deviceMotion?.gravity { gravity = SIMD3<Double>(g.x, g.y, g.z) }
        let length = simd_length(gravity)
        guard length > 0.1 else { return }
        let up = -gravity / length
        // L'axe x du boîtier, ramené dans le plan perpendiculaire à la gravité.
        var x = SIMD3<Double>(1, 0, 0) - up * up.x
        if simd_length(x) < 0.2 { x = simd_cross(SIMD3<Double>(0, 1, 0), up) }
        axisX = simd_normalize(x)
        axisY = simd_cross(up, axisX)
    }

    var value: (x: Double, y: Double) {
        refresh()
        guard hasReading else { return (0, 0) }
        let full = sin(TiltSensor.fullTilt * Double.pi / 180)
        // L'écart dans le repère du boîtier (x vers sa droite, y vers son haut)…
        let alongX = simd_dot(gravity, axisX) / full
        let alongY = simd_dot(gravity, axisY) / full
        // …puis dans celui de l'image affichée (x vers la droite, y vers le haut de l'écran).
        var right = alongX, top = alongY
        switch orientation {
        case .landscapeRight:
            right = -alongY
            top = alongX
        case .landscapeLeft:
            right = alongY
            top = -alongX
        case .portraitUpsideDown:
            right = -alongX
            top = -alongY
        default:
            break
        }
        var x = right, y = -top
        // Une petite zone morte : le beurre ne dérive pas quand la main tremble à peine.
        let m = hypot(x, y)
        let dead = 0.04
        if m < dead { return (0, 0) }
        let scale = min(1, (m - dead) / (1 - dead)) / m
        x *= scale
        y *= scale
        return (x, y)
    }
}
