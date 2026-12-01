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
    static let fullTilt = 17.0

    private let manager = CMMotionManager()
    private var gravity = SIMD3<Double>(0, 0, -1)
    private var axisX = SIMD3<Double>(1, 0, 0)
    private var axisY = SIMD3<Double>(0, 1, 0)
    private(set) var hasReading = false
    /// Le jeu lit depuis la boucle d'affichage, le bouton « Recentrer » agit depuis l'interface : ce verrou les départage.
    private let lock = NSLock()

    /// Dans quel sens l'écran est affiché (iPad en paysage, par exemple) : l'inclinaison suit l'image, pas le boîtier.
    var orientation: UIInterfaceOrientation = .portrait

    /// De combien de quarts de tour tourner la mesure pour cet écran, quand on le sait autrement que par le système.
    /// Sur l'écran intérieur de l'iPhone Duo, le sens annoncé par l'écran ne dit pas comment le capteur est posé :
    /// on le lit dans la pesanteur (voir `quarter(bottomAlong:)`), ou le joueur penche une fois vers la droite.
    /// `nil` : on se fie au sens annoncé par l'écran (tous les autres appareils).
    var quarter: Int?

    /// Le nombre de quarts de tour qui correspond au sens annoncé par l'écran.
    static func quarters(for orientation: UIInterfaceOrientation) -> Int {
        switch orientation {
        case .landscapeRight: return 1
        case .portraitUpsideDown: return 2
        case .landscapeLeft: return 3
        default: return 0
        }
    }

    /// Le joueur penche vers la droite : de combien de quarts de tour faut-il tourner la mesure brute pour qu'elle
    /// pointe à droite ? `nil` tant que le geste n'est pas assez net (trop faible, ou en biais).
    static func quarter(pointingRight raw: (x: Double, y: Double)) -> Int? {
        let major = max(abs(raw.x), abs(raw.y)), minor = min(abs(raw.x), abs(raw.y))
        guard major > 0.45, minor < major * 0.5 else { return nil }
        if abs(raw.x) >= abs(raw.y) { return raw.x > 0 ? 0 : 2 }
        return raw.y < 0 ? 1 : 3
    }

    var available: Bool { manager.isDeviceMotionAvailable }

    func start() {
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 100
        manager.startDeviceMotionUpdates()
    }

    func stop() {
        if manager.isDeviceMotionActive { manager.stopDeviceMotionUpdates() }
        lock.lock()
        hasReading = false
        lock.unlock()
    }

    /// L'accélération que la main donne à l'appareil vers le haut (à l'opposé de la pesanteur), en g.
    /// Un coup de poignet vers le haut la fait monter d'un coup : c'est ce qui fait sauter la crêpe.
    var lift: Double {
        guard let motion = manager.deviceMotion else { return 0 }
        let g = motion.gravity, a = motion.userAcceleration
        let weight = (g.x * g.x + g.y * g.y + g.z * g.z).squareRoot()
        guard weight > 0.1 else { return 0 }
        return -(a.x * g.x + a.y * g.y + a.z * g.z) / weight
    }

    /// La position actuelle de l'appareil devient la position de repos.
    func calibrate() {
        lock.lock()
        defer { lock.unlock() }
        settle()
    }

    private func settle() {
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

    /// La pesanteur telle que le capteur la donne, dans son propre repère. `nil` tant qu'il n'a rien mesuré.
    var gravityNow: SIMD3<Double>? {
        manager.deviceMotion.map { SIMD3<Double>($0.gravity.x, $0.gravity.y, $0.gravity.z) }
    }

    /// Quand l'appareil est tenu incliné, le système garde l'image à l'endroit : le bas de l'image est donc du côté
    /// où la pesanteur tire dans le plan de l'écran. On en déduit de combien de quarts de tour tourner la mesure,
    /// sans rien demander au système. `facing` vaut 1 si l'axe z du capteur sort de l'écran regardé, -1 s'il y entre.
    /// `nil` si l'appareil est trop à plat (`minimum`) ou tenu en biais : on ne peut alors rien conclure.
    static func quarter(bottomAlong g: SIMD3<Double>, facing: Double, minimum: Double) -> Int? {
        let x = g.x, y = facing * g.y
        let major = max(abs(x), abs(y)), minor = min(abs(x), abs(y))
        guard major > minimum, minor < major * 0.5 else { return nil }
        if abs(y) >= abs(x) { return y < 0 ? 0 : 2 }
        return x < 0 ? 1 : 3
    }

    /// L'écart par rapport au repos dans le repère du boîtier (x vers sa droite, y vers son haut), sans tenir compte
    /// du sens de l'écran ni de la zone morte. Sert au réglage du sens. À appeler verrou pris.
    private func measure() -> (x: Double, y: Double)? {
        // La dernière mesure du capteur ; la toute première sert de position de repos.
        guard let g = manager.deviceMotion?.gravity else { return nil }
        gravity = SIMD3<Double>(g.x, g.y, g.z)
        if !hasReading {
            hasReading = true
            settle()
        }
        let full = sin(TiltSensor.fullTilt * Double.pi / 180)
        return (simd_dot(gravity, axisX) / full, simd_dot(gravity, axisY) / full)
    }

    /// La mesure brute, pour le réglage du sens (voir `quarter`).
    var raw: (x: Double, y: Double) {
        lock.lock()
        defer { lock.unlock() }
        return measure() ?? (0, 0)
    }

    var value: (x: Double, y: Double) {
        lock.lock()
        defer { lock.unlock() }
        // L'écart dans le repère du boîtier (x vers sa droite, y vers son haut)…
        guard let along = measure() else { return (0, 0) }
        // …puis dans celui de l'image affichée (x vers la droite, y vers le haut de l'écran).
        var right = along.x, top = along.y
        switch ((quarter ?? TiltSensor.quarters(for: orientation)) % 4 + 4) % 4 {
        case 1:
            right = -along.y
            top = along.x
        case 2:
            right = -along.x
            top = -along.y
        case 3:
            right = along.y
            top = -along.x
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
