import Foundation
import simd

// MARK: - Le lissage de la position de la tête

/// Le filtre « 1 € » : il lisse beaucoup quand la tête est immobile (plus de tremblement) et presque plus quand
/// elle bouge (pas de retard). C'est le filtre habituel pour ce genre de suivi.
struct OneEuroFilter {
    var calm: Float
    var lively: Float
    /// À quelle fréquence (en hertz) on suit la vitesse qui sert à anticiper.
    var quick: Float
    private var value: Float?
    private(set) var speed: Float = 0
    /// La vitesse de la valeur lissée, suivie de près : c'est elle qui sert à placer l'œil un peu en avance.
    /// (`speed`, plus lente, ne sert qu'à régler le filtre.)
    private(set) var pace: Float = 0

    init(calm: Float, lively: Float, quick: Float = 3) {
        self.calm = calm
        self.lively = lively
        self.quick = quick
    }

    mutating func reset() {
        value = nil
        speed = 0
        pace = 0
    }

    private static func blend(_ cutoff: Float, _ dt: Float) -> Float {
        1 / (1 + 1 / (2 * Float.pi * cutoff * dt))
    }

    mutating func step(_ x: Float, dt: Float) -> Float {
        guard let last = value, dt > 0 else {
            value = x
            return x
        }
        speed += ((x - last) / dt - speed) * OneEuroFilter.blend(1, dt)
        let out = last + (x - last) * OneEuroFilter.blend(calm + lively * abs(speed), dt)
        pace += ((out - last) / dt - pace) * OneEuroFilter.blend(quick, dt)
        value = out
        return out
    }
}

/// Le lissage des deux yeux. On ne filtre pas chaque œil de son côté : on filtre leur milieu (vif, c'est lui qui
/// porte la perspective) et le demi-écart qui les sépare (très calme : il ne change que quand la tête tourne ou
/// penche). Les deux yeux bougent ainsi d'un seul bloc, sans que l'un tremble par rapport à l'autre.
struct HeadPoseFilter {
    struct Profile: Equatable {
        var calm: Float
        var lively: Float
        var quick: Float

        /// Le capteur de profondeur : des mesures propres, 60 fois par seconde.
        static let depth = Profile(calm: 2.5, lively: 40, quick: 3.5)
        /// La caméra ordinaire : plus de bruit, 30 fois par seconde.
        static let image = Profile(calm: 1.2, lively: 22, quick: 2)
    }

    var profile = Profile.depth {
        didSet { if oldValue != profile { retune() } }
    }
    /// De 0 (vif) à 1 (très calme).
    var smoothing: Float = 0.5 {
        didSet { if oldValue != smoothing { retune() } }
    }

    private var x = OneEuroFilter(calm: 2.5, lively: 40, quick: 3.5)
    private var y = OneEuroFilter(calm: 2.5, lively: 40, quick: 3.5)
    private var z = OneEuroFilter(calm: 0.75, lively: 6)
    private var hx = OneEuroFilter(calm: 1, lively: 4)
    private var hy = OneEuroFilter(calm: 1, lively: 4)
    private var hz = OneEuroFilter(calm: 1, lively: 4)

    mutating func reset() {
        x.reset()
        y.reset()
        z.reset()
        hx.reset()
        hy.reset()
        hz.reset()
    }

    /// Le réglage « lissage » : au milieu, les valeurs mises au point sur de vrais appareils ; aux bouts, deux fois
    /// plus vif ou deux fois plus calme.
    private mutating func retune() {
        let k = pow(4, 0.5 - max(0, min(1, smoothing)))
        x = OneEuroFilter(calm: profile.calm * k, lively: profile.lively * k, quick: profile.quick)
        y = OneEuroFilter(calm: profile.calm * k, lively: profile.lively * k, quick: profile.quick)
        z = OneEuroFilter(calm: profile.calm * k * 0.3, lively: profile.lively * k * 0.15)
        hx = OneEuroFilter(calm: k, lively: 4 * k)
        hy = OneEuroFilter(calm: k, lively: 4 * k)
        hz = OneEuroFilter(calm: k, lively: 4 * k)
    }

    /// Une nouvelle mesure, `dt` secondes après la précédente. Rend le milieu et le demi-écart lissés, et la
    /// vitesse du milieu en mètres par seconde.
    mutating func step(center: SIMD3<Float>, half: SIMD3<Float>, dt: Float)
        -> (center: SIMD3<Float>, half: SIMD3<Float>, velocity: SIMD3<Float>) {
        let c = SIMD3<Float>(x.step(center.x, dt: dt), y.step(center.y, dt: dt), z.step(center.z, dt: dt))
        let h = SIMD3<Float>(hx.step(half.x, dt: dt), hy.step(half.y, dt: dt), hz.step(half.z, dt: dt))
        return (c, h, SIMD3<Float>(x.pace, y.pace, z.pace))
    }

    /// Tête immobile, la vitesse mesurée n'est que du bruit : en dessous d'un centimètre par seconde on n'anticipe
    /// rien, et l'avance arrive progressivement jusqu'à quatre centimètres par seconde.
    static func eased(_ v: Float) -> Float {
        let k = max(0, min(1, (abs(v) - 0.01) / 0.03))
        return v * k * k * (3 - 2 * k)
    }
}
