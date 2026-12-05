import Foundation
import Projection
import simd

/// Où est la caméra par rapport à la vitre. La mesure du suivi est donnée dans le repère de la caméra ;
/// il faut la ramener dans celui de la pièce pour que la projection soit juste.
public enum CameraMount: Equatable, Sendable {
    /// La caméra est dans le plan de la vitre et regarde le spectateur. `offset` : sa position par rapport au centre de
    /// la vitre, dans le repère de l'écran, en mètres.
    case window(offset: Vec3)
    /// iPhone Duo à moitié plié, posé comme un ordinateur portable : la caméra est sur la moitié couchée sur le bureau
    /// et regarde le plafond. `lateral` : son décalage vers la droite ; `fromHinge` : sa distance à la pliure.
    case deck(lateral: Float, fromHinge: Float)

    /// Le bord de l'écran où se trouve la caméra.
    public enum Edge: Sendable { case top, bottom, left, right }

    /// La caméra d'un iPhone ordinaire : au milieu d'un bord de l'écran, à quelques millimètres à l'intérieur.
    public static func onEdge(_ edge: Edge, width: Float, height: Float, inset: Float = 0.005) -> CameraMount {
        switch edge {
        case .top: return .window(offset: Vec3(0, height / 2 - inset, 0))
        case .bottom: return .window(offset: Vec3(0, -height / 2 + inset, 0))
        case .left: return .window(offset: Vec3(-width / 2 + inset, 0, 0))
        case .right: return .window(offset: Vec3(width / 2 - inset, 0, 0))
        }
    }

    /// Le milieu des yeux dans la pièce. `measured` est dans le repère de la caméra remis d'aplomb : x vers la droite du
    /// spectateur, y vers le haut du visage dans l'image, z la distance le long de l'axe de la caméra.
    public func roomEye(measured: Vec3, pose: ScreenPose, quad: ScreenQuad) -> Vec3 {
        switch self {
        case .window(let offset):
            return pose.roomPoint(fromCenter: measured + offset, of: quad)
        case .deck(let lateral, let fromHinge):
            // Vue depuis la moitié couchée : ce qui est loin de la caméra est en hauteur, et le haut du visage dans
            // l'image pointe vers la pliure, donc vers le fond de la pièce.
            return Vec3(measured.x + lateral, measured.z, fromHinge - measured.y)
        }
    }
}

/// Les réglages de l'utilisateur, appliqués à la mesure avant la projection.
public struct EyeAdjustment: Equatable, Sendable {
    /// Multiplie la distance mesurée (1 : telle quelle). Utile quand la caméra ordinaire estime mal la distance.
    public var distanceScale: Float
    /// Décalage du centre, en mètres : vers la droite et vers le haut.
    public var center: Vec2
    /// La force de l'effet : 1 pour la perspective exacte, 0 pour une image fixe, plus de 1 pour l'exagérer.
    public var strength: Float

    public init(distanceScale: Float = 1, center: Vec2 = .zero, strength: Float = 1) {
        self.distanceScale = distanceScale
        self.center = center
        self.strength = strength
    }

    /// La mesure corrigée, toujours dans le repère de la caméra.
    public func applied(to measured: Vec3) -> Vec3 {
        measured * distanceScale + Vec3(center.x, center.y, 0)
    }

    /// La force de l'effet : on écarte plus ou moins l'œil de sa position de repos, sans toucher à la distance à l'écran.
    public func amplified(_ eye: Vec3, around rest: Vec3, screenNormal: Vec3) -> Vec3 {
        let delta = eye - rest
        let along = screenNormal * simd_dot(delta, screenNormal)
        return rest + along + (delta - along) * strength
    }
}
