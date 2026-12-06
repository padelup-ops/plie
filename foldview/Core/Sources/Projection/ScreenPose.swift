import Foundation
import simd

/// Comment l'écran est posé par rapport au bureau.
///
/// Deux repères : celui de l'écran (x vers la droite, y vers le haut de la vitre, z qui sort vers le spectateur) et
/// celui de la pièce (x vers la droite, y la vraie verticale, z horizontal vers le spectateur). La pièce virtuelle est
/// construite dans le second : son sol reste donc horizontal, dans le plan du vrai bureau, quelle que soit
/// l'inclinaison de l'écran, en arrière comme sur le côté.
public struct ScreenPose: Equatable, Sendable {
    /// Repère de l'écran vers repère de la pièce.
    public var rotation: simd_float3x3

    public init(rotation: simd_float3x3) {
        self.rotation = rotation
    }

    /// Un écran bien vertical.
    public static let upright = ScreenPose(rotation: matrix_identity_float3x3)

    /// À partir de la gravité mesurée dans le repère de l'écran (elle pointe vers le bas ; sa longueur ne compte pas).
    public init(gravity: Vec3) {
        let length = simd_length(gravity)
        guard length > 1e-5 else {
            self = .upright
            return
        }
        // La verticale, vue depuis l'écran.
        let up = -gravity / length
        func flat(_ v: Vec3) -> Vec3 { v - up * simd_dot(v, up) }
        // « Vers le spectateur », à l'horizontale : la normale de l'écran couchée sur le bureau. Quand l'écran est à plat
        // la normale est verticale et ne dit plus rien : c'est alors le bas de l'écran qui regarde le spectateur.
        // Les deux pointent du même côté pour toute inclinaison vers l'arrière, d'où leur somme.
        var toward = flat(Vec3(0, 0, 1)) + flat(Vec3(0, -1, 0))
        if simd_length(toward) < 1e-4 { toward = flat(Vec3(0, 0, 1)) }
        if simd_length(toward) < 1e-4 { toward = flat(Vec3(1, 0, 0)) }
        toward = simd_normalize(toward)
        let side = simd_cross(up, toward)
        rotation = simd_float3x3(rows: [side, up, toward])
    }

    /// `elevation` : l'angle entre l'écran et le bureau, en radians (0 à plat, π/2 bien droit, 60 à 75° conseillés).
    /// `roll` : l'inclinaison sur le côté, positive quand le côté droit est plus bas.
    public init(elevation: Float, roll: Float = 0) {
        self.init(gravity: Vec3(sin(roll) * sin(elevation), -cos(roll) * sin(elevation), -cos(elevation)))
    }

    /// La verticale, dans le repère de l'écran.
    private var upInScreen: Vec3 { rotation.transpose.columns.1 }

    /// L'angle entre l'écran et le bureau, en radians.
    public var elevation: Float {
        let up = upInScreen
        return atan2((up.x * up.x + up.y * up.y).squareRoot(), up.z)
    }

    /// L'inclinaison sur le côté, en radians.
    public var roll: Float {
        let up = upInScreen
        guard abs(up.x) > 1e-6 || abs(up.y) > 1e-6 else { return 0 }
        return atan2(-up.x, up.y)
    }

    /// La vitre dans la pièce, pour un écran de cette taille (en mètres) : son point le plus bas touche le bureau (y = 0)
    /// et le milieu de son bord bas est à l'aplomb de l'origine.
    public func quad(width: Float, height: Float) -> ScreenQuad {
        let a = rotation * Vec3(-width / 2, -height / 2, 0)
        let b = rotation * Vec3(width / 2, -height / 2, 0)
        let c = rotation * Vec3(-width / 2, height / 2, 0)
        let d = b + (c - a)
        let middle = (a + b) / 2
        let lowest = min(min(a.y, b.y), min(c.y, d.y))
        return ScreenQuad(bottomLeft: a, bottomRight: b, topLeft: c).translated(by: Vec3(-middle.x, -lowest, -middle.z))
    }

    /// Un point donné par rapport au centre de l'écran (repère de l'écran, en mètres), placé dans la pièce.
    public func roomPoint(fromCenter point: Vec3, of quad: ScreenQuad) -> Vec3 {
        quad.center + rotation * point
    }
}

/// Dans quel sens l'interface est tournée par rapport à l'appareil.
public enum InterfaceRotation: Int, Sendable {
    case portrait, landscapeLeft, landscapeRight, upsideDown

    /// Un vecteur mesuré dans le repère de l'appareil (celui de CoreMotion), donné dans celui de l'interface.
    public func toInterface(_ v: Vec3) -> Vec3 {
        switch self {
        case .portrait: return v
        case .landscapeRight: return Vec3(-v.y, v.x, v.z)
        case .landscapeLeft: return Vec3(v.y, -v.x, v.z)
        case .upsideDown: return Vec3(-v.x, -v.y, v.z)
        }
    }

    /// Le quart de tour pour lequel la gravité (mesurée dans le repère de l'appareil) tire vers le bas de l'interface.
    ///
    /// Sert quand l'orientation annoncée par l'interface ne dit pas comment le capteur est posé : c'est le cas de
    /// l'écran intérieur de l'iPhone Duo. Un appareil posé sur un bureau a toujours le bas de son image vers le bas.
    /// `current` est gardé tant qu'un autre quart de tour n'est pas nettement meilleur, pour ne pas basculer quand
    /// l'écran penche en diagonale. `nil` : l'écran est trop à plat pour le dire.
    public static func settling(_ gravity: Vec3, keeping current: InterfaceRotation? = nil) -> InterfaceRotation? {
        let length = simd_length(gravity)
        guard length > 1e-5 else { return current }
        let g = gravity / length
        // En dessous d'une quinzaine de degrés d'inclinaison, la gravité dans le plan de l'écran ne dit plus rien.
        guard (g.x * g.x + g.y * g.y).squareRoot() > 0.26 else { return current }
        let all: [InterfaceRotation] = [.portrait, .landscapeRight, .upsideDown, .landscapeLeft]
        var best = all[0]
        for candidate in all where candidate.toInterface(g).y < best.toInterface(g).y { best = candidate }
        guard let current, current != best else { return best }
        // Il faut dépasser la diagonale d'une vingtaine de degrés pour changer.
        let now = current.toInterface(g).y, other = best.toInterface(g).y
        return other < now - 0.26 * (g.x * g.x + g.y * g.y).squareRoot() * 2 ? best : current
    }
}

/// Le zéro de l'inclinaison. On pose l'appareil à plat sur le bureau, écran vers le haut, et on appuie sur « Calibrer » :
/// la gravité mesurée à ce moment devient « exactement vers le bas », ce qui efface le petit biais du capteur
/// et la pente éventuelle du bureau.
public struct TiltCalibration: Equatable, Sendable {
    /// La gravité mesurée à plat, dans le repère de l'appareil.
    public let reference: Vec3
    /// Au-delà de cet écart (en radians) avec la verticale, l'appareil n'est pas à plat : on refuse.
    public static let tolerance: Float = 15 * .pi / 180

    public init?(flatGravity: Vec3) {
        let length = simd_length(flatGravity)
        guard length > 1e-5 else { return nil }
        let g = flatGravity / length
        guard acos(max(-1, min(1, simd_dot(g, Vec3(0, 0, -1))))) <= TiltCalibration.tolerance else { return nil }
        reference = g
    }

    /// Une mesure, corrigée.
    public func corrected(_ gravity: Vec3) -> Vec3 {
        simd_quatf(from: reference, to: Vec3(0, 0, -1)).act(gravity)
    }
}
