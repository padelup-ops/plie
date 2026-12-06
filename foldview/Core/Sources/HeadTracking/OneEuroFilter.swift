import Foundation
import Projection
import simd

/// Le filtre « 1 € » (Casiez, Roussel et Vogel) : il lisse beaucoup quand la tête est immobile, pour supprimer le
/// tremblement, et presque plus quand elle bouge, pour ne pas prendre de retard.
public struct OneEuroFilter: Sendable {
    /// La fréquence de coupure au repos, en hertz : plus elle est basse, plus l'image est calme.
    public var minCutoff: Float
    /// De combien la coupure monte avec la vitesse : plus c'est haut, moins il y a de retard en mouvement.
    public var beta: Float
    /// La coupure du filtre de la vitesse.
    public var derivativeCutoff: Float

    public private(set) var value: Float?
    /// La dernière mesure brute : la vitesse se lit entre deux mesures, pas entre une mesure et la valeur lissée
    /// (qui est en retard, ce qui gonflerait la vitesse).
    private var raw: Float = 0
    public private(set) var speed: Float = 0

    public init(minCutoff: Float, beta: Float, derivativeCutoff: Float = 1) {
        self.minCutoff = minCutoff
        self.beta = beta
        self.derivativeCutoff = derivativeCutoff
    }

    public mutating func reset() {
        value = nil
        raw = 0
        speed = 0
    }

    static func blend(cutoff: Float, dt: Float) -> Float {
        1 / (1 + 1 / (2 * Float.pi * cutoff * dt))
    }

    public mutating func step(_ x: Float, dt: Float) -> Float {
        guard let last = value, dt > 0 else {
            value = x
            raw = x
            return x
        }
        speed += ((x - raw) / dt - speed) * OneEuroFilter.blend(cutoff: derivativeCutoff, dt: dt)
        raw = x
        let out = last + (x - last) * OneEuroFilter.blend(cutoff: minCutoff + beta * abs(speed), dt: dt)
        value = out
        return out
    }
}

/// Le lissage de la position des yeux : un filtre par axe, plus calme sur la distance (c'est la mesure la plus bruitée).
public struct EyeFilter: Sendable {
    /// Le capteur de profondeur est précis : on filtre peu.
    public static let depthSensor = EyeFilter(minCutoff: 2.5, beta: 40)
    /// La caméra ordinaire tremble davantage.
    public static let camera = EyeFilter(minCutoff: 1.2, beta: 22)

    private var x: OneEuroFilter
    private var y: OneEuroFilter
    private var z: OneEuroFilter
    public let minCutoff: Float
    public let beta: Float

    /// Le même filtre, plus calme ou plus vif. `smoothing` : de 0 (deux fois plus vif) à 1 (deux fois plus calme) ;
    /// 0,5 le laisse tel quel. On ne touche qu'au repos : en mouvement, le filtre suit toujours la tête sans retard.
    public func tuned(smoothing: Float) -> EyeFilter {
        EyeFilter(minCutoff: minCutoff * pow(4, 0.5 - max(0, min(1, smoothing))), beta: beta)
    }

    public init(minCutoff: Float, beta: Float) {
        self.minCutoff = minCutoff
        self.beta = beta
        x = OneEuroFilter(minCutoff: minCutoff, beta: beta)
        y = OneEuroFilter(minCutoff: minCutoff, beta: beta)
        z = OneEuroFilter(minCutoff: minCutoff * 0.3, beta: beta * 0.15)
    }

    public mutating func reset() {
        x.reset()
        y.reset()
        z.reset()
    }

    /// La vitesse actuelle de la tête, en mètres par seconde.
    public var velocity: Vec3 { Vec3(x.speed, y.speed, z.speed) }

    public mutating func step(_ eye: Vec3, dt: Float) -> Vec3 {
        Vec3(x.step(eye.x, dt: dt), y.step(eye.y, dt: dt), z.step(eye.z, dt: dt))
    }
}
