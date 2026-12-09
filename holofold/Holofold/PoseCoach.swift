import Foundation
import Combine
import simd

// MARK: - La bonne position

/// Ce qu'il faut corriger pour que l'illusion soit la meilleure : l'ouverture de l'écran d'abord, puis la place
/// du spectateur.
enum PoseAdvice: Equatable {
    /// L'écran est trop fermé, ou trop ouvert.
    case openMore, closeMore
    /// Le spectateur est trop loin, ou trop près.
    case comeCloser, moveBack
    /// Il regarde de trop bas, ou de trop haut.
    case lookHigher, lookLower
    /// Rien à corriger.
    case ideal

    var text: String {
        switch self {
        case .openMore: return T("Ouvrez un peu plus l'écran", "Open the screen a little more")
        case .closeMore: return T("Refermez un peu l'écran", "Close the screen a little")
        case .comeCloser: return T("Approchez-vous un peu", "Come a little closer")
        case .moveBack: return T("Reculez un peu", "Move back a little")
        case .lookHigher: return T("Regardez d'un peu plus haut", "Look from a little higher")
        case .lookLower: return T("Regardez d'un peu plus bas", "Look from a little lower")
        case .ideal: return T("Position idéale", "Ideal position")
        }
    }
}

/// La scène du coin est composée pour un écran plié à angle droit, regardé de face, d'un peu plus haut que lui,
/// à une quarantaine de centimètres (`Layout.cornerRise`, `Layout.cornerDistance`) : c'est de là que l'arête du
/// décor se dessine sur le pli et que l'objet se tient droit. Ces plages sont celles de la mise en scène ; elles
/// n'ont pas été vérifiées sur un iPhone Duo réel.
enum PoseCoach {
    /// L'ouverture de la charnière, en degrés : la meilleure, et la plage où l'illusion reste bonne.
    static let rightAngle = 90
    static let hinge: ClosedRange<Int> = 82...100
    /// La distance de l'œil au milieu de l'objet, en mètres.
    static let distance: ClosedRange<Float> = 0.27...0.62
    /// La hauteur du regard au-dessus de l'horizon, en radians (de 29° à 72°).
    static let rise: ClosedRange<Float> = 0.5...1.25
    /// Une fois la position jugée bonne, elle le reste un peu au-delà de ces plages : le conseil ne clignote
    /// pas quand on est juste au bord.
    static let slack = (hinge: 3, distance: Float(0.04), rise: Float(0.07))

    /// Ce qu'il faut corriger.
    /// - `degrees` : l'ouverture lue sur la charnière, si elle est connue ;
    /// - `eye` : l'œil suivi, dans le monde, s'il y en a un ; `pivot` : le milieu de l'objet ;
    /// - `last` : le conseil d'avant.
    /// Rend `nil` quand on ne sait rien de la position.
    static func advice(degrees: Int?, eye: SIMD3<Float>?, pivot: SIMD3<Float>, last: PoseAdvice? = nil) -> PoseAdvice? {
        let eased = last == .ideal
        if let degrees {
            let margin = eased ? slack.hinge : 0
            if degrees < hinge.lowerBound - margin { return .openMore }
            if degrees > hinge.upperBound + margin { return .closeMore }
        }
        if let eye, eye.x.isFinite, eye.y.isFinite, eye.z.isFinite {
            let arm = eye - pivot
            let length = simd_length(arm)
            if length > 0.01 {
                let far = eased ? slack.distance : 0
                if length > distance.upperBound + far { return .comeCloser }
                if length < distance.lowerBound - far { return .moveBack }
                let height = asin(max(-1, min(1, arm.y / length)))
                let tilt = eased ? slack.rise : 0
                if height < rise.lowerBound - tilt { return .lookHigher }
                if height > rise.upperBound + tilt { return .lookLower }
                return .ideal
            }
        }
        return degrees == nil ? nil : .ideal
    }
}

/// Le conseil du moment, à part : il change quand le spectateur bouge, et seule sa ligne se redessine alors.
final class PoseReadout: ObservableObject {
    @Published private(set) var advice: PoseAdvice?

    func set(_ new: PoseAdvice?) {
        if new != advice { advice = new }
    }
}
