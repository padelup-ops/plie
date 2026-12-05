import Foundation
import Projection
import simd

/// Remet d'aplomb une position mesurée dans l'image de la caméra.
///
/// On ne se fie pas à l'orientation annoncée par l'interface, qui ne dit pas toujours comment la caméra est posée
/// (c'est le cas de l'écran intérieur de l'iPhone Duo). C'est le visage qui donne le haut : la direction
/// « menton vers front » dans l'image est le haut de l'écran. On tourne la mesure d'autant de quarts de tour qu'il faut.
public struct FaceUpright: Equatable, Sendable {
    /// Vers où pointe le haut du visage dans l'image : 0 vers le haut, 1 vers la droite, 2 vers le bas, 3 vers la gauche.
    public private(set) var quarter = 0
    /// Vrai quand la caméra voit le visage par en dessous (iPhone Duo à moitié plié, caméra sur la moitié posée) :
    /// une tête qui se redresse ne doit alors pas faire croire à un demi-tour.
    public var seenFromBelow = false

    public init() {}

    /// `point` et `faceUp` sont dans le repère de l'image (x vers la droite, y vers le haut). Le résultat est dans le
    /// repère du spectateur : x vers sa droite quand il regarde l'écran, y vers le haut.
    public mutating func upright(_ point: Vec2, faceUp: Vec2) -> Vec2 {
        let length = simd_length(faceUp)
        if length > 1e-4 {
            let u = faceUp / length
            let now = abs(u.y) >= abs(u.x) ? (u.y > 0 ? 0 : 2) : (u.x > 0 ? 1 : 3)
            // On ne change de quart de tour que si c'est net : une tête penchée ne doit pas faire basculer la vue.
            let along: Float
            switch quarter {
            case 0: along = u.y
            case 1: along = u.x
            case 2: along = -u.y
            default: along = -u.x
            }
            let halfTurn = seenFromBelow && now == (quarter + 2) % 4
            if now != quarter, along < 0.45, !halfTurn { quarter = now }
        }
        let turned: Vec2
        switch quarter {
        case 0: turned = point
        case 1: turned = Vec2(-point.y, point.x)
        case 2: turned = Vec2(-point.x, -point.y)
        default: turned = Vec2(point.y, -point.x)
        }
        // La caméra regarde le spectateur : ce qui est à sa droite à elle est à gauche de l'écran.
        return Vec2(-turned.x, turned.y)
    }
}
