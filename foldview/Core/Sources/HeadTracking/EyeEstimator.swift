import Foundation
import Projection
import simd

/// Quel œil on suit. La projection n'a qu'un point de vue : entre les deux yeux par défaut ; avec un seul œil ouvert,
/// suivre celui-là rend l'illusion exacte.
public enum TrackedEye: String, Sendable, CaseIterable {
    case both, left, right

    /// Le point de vue, d'après les deux yeux donnés dans le repère du spectateur (x vers sa droite).
    public func pick(_ a: Vec3, _ b: Vec3) -> Vec3 {
        switch self {
        case .both: return (a + b) / 2
        case .left: return a.x <= b.x ? a : b
        case .right: return a.x <= b.x ? b : a
        }
    }
}

/// Sans capteur de profondeur, la caméra ne donne qu'une image : la direction du visage se lit à sa place dans l'image,
/// sa distance à sa taille. On raisonne par rapport à une distance de référence de 55 cm : à cette distance, l'écart
/// entre les deux yeux a une certaine taille dans l'image ; s'il paraît deux fois plus petit, le visage est à 1,10 m.
public struct EyeEstimator: Equatable, Sendable {
    public static let referenceDistance: Float = 0.55
    /// L'écart moyen entre les pupilles d'un adulte, en mètres.
    public static let averageEyeSpacing: Float = 0.063

    /// L'écart des yeux dans l'image à 55 cm, en fraction de la focale. Par défaut, celui d'un visage moyen ;
    /// « Je suis à 55 cm » le remplace par celui de l'utilisateur.
    public var referenceSpan: Float

    public init(referenceSpan: Float = EyeEstimator.averageEyeSpacing / EyeEstimator.referenceDistance) {
        self.referenceSpan = referenceSpan
    }

    /// L'écart des yeux dans l'image, en fraction de la focale.
    public static func span(leftEye: Vec2, rightEye: Vec2, focalPixels: Float) -> Float {
        simd_distance(leftEye, rightEye) / focalPixels
    }

    /// La focale en pixels pour une image de cette largeur et ce champ horizontal (en degrés).
    public static func focalPixels(imageWidth: Float, horizontalFieldOfView: Float) -> Float {
        imageWidth / 2 / tan(horizontalFieldOfView * .pi / 360)
    }

    /// Le milieu des deux yeux dans le repère de la caméra, en mètres : x vers la droite de l'image, y vers le haut de
    /// l'image, z la distance. Les points sont en pixels, origine en bas à gauche. `nil` si le visage est trop petit.
    public func estimate(leftEye: Vec2, rightEye: Vec2, imageSize: Vec2, focalPixels: Float) -> Vec3? {
        let apart = simd_distance(leftEye, rightEye)
        guard apart > 6, focalPixels > 0 else { return nil }
        let distance = max(0.15, min(1.6, EyeEstimator.referenceDistance * referenceSpan / (apart / focalPixels)))
        let offset = ((leftEye + rightEye) / 2 - imageSize / 2) / focalPixels * distance
        return Vec3(offset.x, offset.y, distance)
    }

    /// L'utilisateur est en ce moment à la distance de référence : son écart des yeux devient l'étalon.
    public mutating func calibrate(leftEye: Vec2, rightEye: Vec2, focalPixels: Float) {
        let span = EyeEstimator.span(leftEye: leftEye, rightEye: rightEye, focalPixels: focalPixels)
        if span > 0.02, span < 0.5 { referenceSpan = span }
    }
}
