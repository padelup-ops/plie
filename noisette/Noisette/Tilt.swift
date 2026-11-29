import CoreMotion
import Foundation
import simd

/// L'inclinaison du téléphone, lue par le gyroscope et l'accéléromètre (CoreMotion fusionne les deux).
/// On ne demande aucune autorisation : ce sont les capteurs de mouvement de base.
///
/// Le joueur choisit sa position de repos : `calibrate()` retient la gravité du moment comme « poêle à plat ».
/// Ensuite `value` donne l'écart par rapport à ce repos, de -1 à 1 sur chaque axe (x vers la droite, y vers le bas de l'écran).
final class TiltSensor {
    /// Angle (en degrés) qui donne l'inclinaison maximale.
    static let fullTilt = 20.0

    private let manager = CMMotionManager()
    private var gravity = SIMD3<Double>(0, 0, -1)
    private var axisX = SIMD3<Double>(1, 0, 0)
    private var axisY = SIMD3<Double>(0, 1, 0)
    private(set) var hasReading = false

    var available: Bool { manager.isDeviceMotionAvailable }

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 100
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let g = motion?.gravity else { return }
            self.gravity = SIMD3<Double>(g.x, g.y, g.z)
            if !self.hasReading {
                self.hasReading = true
                self.calibrate()
            }
        }
    }

    func stop() {
        if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() }
        hasReading = false
    }

    /// La position actuelle du téléphone devient la position de repos.
    func calibrate() {
        let length = simd_length(gravity)
        guard length > 0.1 else { return }
        let up = -gravity / length
        // L'axe x de l'écran, ramené dans le plan perpendiculaire à la gravité.
        var x = SIMD3<Double>(1, 0, 0) - up * up.x
        if simd_length(x) < 0.2 { x = simd_cross(SIMD3<Double>(0, 1, 0), up) }
        axisX = simd_normalize(x)
        axisY = simd_cross(up, axisX)
    }

    var value: (x: Double, y: Double) {
        guard hasReading else { return (0, 0) }
        let full = sin(TiltSensor.fullTilt * Double.pi / 180)
        var x = simd_dot(gravity, axisX) / full
        var y = -simd_dot(gravity, axisY) / full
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
