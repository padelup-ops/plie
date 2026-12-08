import Foundation
import simd

// MARK: - Le champ de vision d'un œil à travers un écran
//
// L'écran est une fenêtre, l'œil est quelque part devant : le volume vu est une pyramide penchée (« hors axe »).
// Méthode de Kooima, « Generalized Perspective Projection ».

/// Les bords du champ de vision, mesurés sur le plan proche, dans le repère de l'écran.
struct Frustum: Equatable {
    var left: Float
    var right: Float
    var bottom: Float
    var top: Float
    var near: Float
    var far: Float
    /// La distance de l'œil au plan de l'écran, en mètres.
    var distance: Float

    var isFinite: Bool {
        left.isFinite && right.isFinite && bottom.isFinite && top.isFinite && near.isFinite && far.isFinite && distance.isFinite
    }

    /// Un champ de vision utilisable : rien d'infini, rien de retourné, rien d'écrasé.
    var isValid: Bool {
        isFinite && right - left > 1e-7 && top - bottom > 1e-7 && near > 0 && far > near && distance > 0
    }
}

enum FrustumError: Error, Equatable {
    /// L'écran n'est pas un vrai rectangle.
    case degenerateScreen
    /// L'œil est derrière l'écran, ou collé dessus.
    case eyeTooClose
    /// Une valeur n'est pas un nombre.
    case notFinite
    /// Le plan proche ou le plan lointain n'a pas de sens.
    case badPlanes
}

enum FrustumCalculator {
    /// L'œil ne s'approche jamais plus de l'écran : il ne traverse pas la vitre.
    static let minimumDistance: Float = 0.03

    /// Le champ de vision de `eye` à travers `screen`.
    ///
    ///     d = −vn · (pa − pe)
    ///     l = vr · (pa − pe) · n / d        r = vr · (pb − pe) · n / d
    ///     b = vu · (pa − pe) · n / d        t = vu · (pc − pe) · n / d
    ///
    /// Version de tous les instants : une distance trop petite est ramenée à `minimumDistance`, pour que l'image
    /// ne se retourne jamais même si la mesure de l'œil s'égare.
    static func offAxis(screen: ScreenRect, eye: SIMD3<Float>, near: Float, far: Float,
                        minimumDistance: Float = FrustumCalculator.minimumDistance) -> Frustum {
        let vr = screen.right, vu = screen.up, vn = screen.normal
        let va = screen.pa - eye, vb = screen.pb - eye, vc = screen.pc - eye
        let d = max(minimumDistance, -simd_dot(va, vn))
        let k = near / d
        return Frustum(left: simd_dot(vr, va) * k, right: simd_dot(vr, vb) * k,
                       bottom: simd_dot(vu, va) * k, top: simd_dot(vu, vc) * k,
                       near: near, far: far, distance: d)
    }

    /// La même chose, mais qui refuse au lieu de corriger : pour les vérifications.
    static func checked(screen: ScreenRect, eye: SIMD3<Float>, near: Float, far: Float,
                        minimumDistance: Float = FrustumCalculator.minimumDistance) throws -> Frustum {
        guard eye.x.isFinite, eye.y.isFinite, eye.z.isFinite else { throw FrustumError.notFinite }
        guard screen.isValid else { throw FrustumError.degenerateScreen }
        guard near > 0, far > near, near.isFinite, far.isFinite else { throw FrustumError.badPlanes }
        guard screen.distance(to: eye) >= minimumDistance else { throw FrustumError.eyeTooClose }
        let f = offAxis(screen: screen, eye: eye, near: near, far: far, minimumDistance: minimumDistance)
        guard f.isValid else { throw FrustumError.notFinite }
        return f
    }
}
