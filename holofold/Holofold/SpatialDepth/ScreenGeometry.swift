import Foundation
import simd

// MARK: - La géométrie des écrans
//
// Tout est en mètres, à l'échelle 1 : la scène 3D a la taille réelle de l'écran. Un écran est un vrai rectangle
// posé dans l'espace, et l'œil du spectateur est exprimé dans le même repère que lui.

/// Un écran physique dans l'espace, par ses coins tels que les voit le spectateur.
struct ScreenRect: Equatable {
    /// Bas gauche, bas droite, haut gauche.
    var pa: SIMD3<Float>
    var pb: SIMD3<Float>
    var pc: SIMD3<Float>

    /// Haut droite.
    var pd: SIMD3<Float> { pb + pc - pa }
    var right: SIMD3<Float> { simd_normalize(pb - pa) }
    var up: SIMD3<Float> { simd_normalize(pc - pa) }
    /// La normale, tournée vers le spectateur.
    var normal: SIMD3<Float> { simd_normalize(simd_cross(right, up)) }
    var width: Float { simd_length(pb - pa) }
    var height: Float { simd_length(pc - pa) }
    var center: SIMD3<Float> { (pb + pc) * 0.5 }

    /// À quelle distance devant l'écran se trouve ce point (négatif : derrière).
    func distance(to point: SIMD3<Float>) -> Float { simd_dot(point - pa, normal) }

    /// Un point du monde dans le repère de l'écran : vers la droite et vers le haut depuis son centre, puis vers
    /// le spectateur.
    func local(_ point: SIMD3<Float>) -> SIMD3<Float> {
        let v = point - center
        return SIMD3<Float>(simd_dot(v, right), simd_dot(v, up), simd_dot(v, normal))
    }

    func world(_ local: SIMD3<Float>) -> SIMD3<Float> {
        center + right * local.x + up * local.y + normal * local.z
    }

    /// Un vrai rectangle : des coins finis, des côtés non nuls et perpendiculaires.
    var isValid: Bool {
        for p in [pa, pb, pc] where !(p.x.isFinite && p.y.isFinite && p.z.isFinite) { return false }
        guard width > 0.0001, height > 0.0001 else { return false }
        return abs(simd_dot(right, up)) < 0.001
    }
}

/// Les écrans, en mètres. Avec `floorDepth` nul, il n'y a qu'un écran : une vitre debout. Sinon c'est un iPhone Duo
/// à moitié plié : une moitié à plat (le sol), l'autre relevée de `lift` radians (le mur).
struct Layout: Equatable {
    var width: Float = 0.07
    var wallHeight: Float = 0.15
    var floorDepth: Float = 0
    var lift: Float = .pi / 2
    /// La taille imposée à l'objet exposé, en mètres. 0 : la fenêtre choisit la taille qui lui va le mieux.
    /// Sur un appareil pliable elle est imposée : l'objet garde la même taille réelle d'un écran à l'autre.
    var objectSize: Float = 0

    var corner: Bool { floorDepth > 0 }
}

extension Layout {
    /// La largeur du cadre noir réellement dessiné : jamais plus d'un cinquième de la largeur.
    func frameWidth(_ frame: Float) -> Float { max(0, min(frame, width * 0.2)) }

    /// La taille que l'objet prend quand rien ne l'impose : au large dans la fenêtre, loin des bords.
    func fittedObjectSize(frame: Float) -> Float {
        let f = frameWidth(frame)
        if corner { return min(floorDepth * 0.8, width * 0.62, wallHeight * 0.8) }
        return min((width - 2 * f) * 0.72, (wallHeight - 2 * f) * 0.5, 0.09)
    }

    /// La plus grande taille que cette fenêtre peut montrer sans couper l'objet.
    func largestObjectSize(frame: Float) -> Float {
        let f = frameWidth(frame)
        if corner { return min(floorDepth * 0.8, width * 0.62, wallHeight * 0.8) }
        return min((width - 2 * f) * 0.85, (wallHeight - 2 * f) * 0.72)
    }

    /// La taille de l'objet dans cette fenêtre : celle qui est imposée si elle tient, sinon la plus grande qui tient.
    func resolvedObjectSize(frame: Float) -> Float {
        objectSize > 0 ? min(objectSize, largestObjectSize(frame: frame)) : fittedObjectSize(frame: frame)
    }
}

/// Ce que l'on sait de l'écran physique à cet instant. Les points de l'interface, les points d'image et les mètres
/// sont trois unités différentes : on ne passe de l'une à l'autre que par ces valeurs.
struct ScreenGeometry: Equatable {
    /// La zone dessinée, en points de l'interface puis en points d'image.
    var points = SIMD2<Float>(390, 844)
    var pixels = SIMD2<Float>(1170, 2532)
    /// Points d'image par point d'interface.
    var scale: Float = 3
    var pixelsPerInch: Float = 460
    /// Vrai si la densité vient d'une valeur connue pour ce modèle précis ; faux si c'est celle de sa famille.
    var densityVerified = false
    /// La zone dessinée, en mètres (largeur, hauteur).
    var size = SIMD2<Float>(0.0646, 0.1397)
    var pointsPerMeter: Float = 6040
    var pixelsPerMeter: Float = 18110
    /// Les marges à éviter (haut, gauche, bas, droite), en mètres.
    var safeArea = SIMD4<Float>(0, 0, 0, 0)
    /// L'orientation de l'interface (la valeur brute de UIInterfaceOrientation).
    var orientation = 1
    /// L'angle de la charnière en degrés, sur un appareil qui en a une.
    var hinge: Float?
    /// Où est l'objectif de la caméra avant par rapport au centre de la zone dessinée, en mètres (vers la droite,
    /// vers le haut). C'est une position nominale : la calibration d'un toucher la remplace.
    var cameraMount = SIMD2<Float>(0, 0.066)
}

/// Les écrans de l'appareil, posés dans le monde.
enum Rig {
    /// Un seul écran : une vitre debout. L'origine est au milieu de son bord du bas : x vers la droite, y vers le haut,
    /// z vers le spectateur.
    static func window(width w: Float, height h: Float) -> ScreenRect {
        ScreenRect(pa: SIMD3<Float>(-w / 2, 0, 0), pb: SIMD3<Float>(w / 2, 0, 0), pc: SIMD3<Float>(-w / 2, h, 0))
    }

    /// iPhone Duo à moitié plié, posé comme un petit ordinateur portable. L'origine est au milieu de la charnière :
    /// x vers la droite, y vers le haut (la table est le plan y = 0), z vers le spectateur.
    /// - `floorDepth` : la profondeur de la moitié posée à plat, de la charnière vers le spectateur.
    /// - `wallHeight` : la hauteur de la moitié relevée.
    /// - `lift` : de combien la moitié relevée est redressée, en radians (un quart de tour : bien droite ; zéro : à plat).
    static func corner(width w: Float, floorDepth: Float, wallHeight: Float, lift: Float) -> (floor: ScreenRect, wall: ScreenRect) {
        let floor = ScreenRect(pa: SIMD3<Float>(-w / 2, 0, floorDepth), pb: SIMD3<Float>(w / 2, 0, floorDepth), pc: SIMD3<Float>(-w / 2, 0, 0))
        let rise = SIMD3<Float>(0, sin(lift), -cos(lift)) * wallHeight
        let wall = ScreenRect(pa: SIMD3<Float>(-w / 2, 0, 0), pb: SIMD3<Float>(w / 2, 0, 0), pc: SIMD3<Float>(-w / 2, 0, 0) + rise)
        return (floor, wall)
    }

    /// Les écrans d'une disposition : le mur (ou la vitre) et, s'il y en a un, le sol.
    static func screens(_ layout: Layout, lift: Float) -> (wall: ScreenRect, floor: ScreenRect?) {
        if layout.corner {
            let rig = corner(width: layout.width, floorDepth: layout.floorDepth, wallHeight: layout.wallHeight, lift: lift)
            return (rig.wall, rig.floor)
        }
        return (window(width: layout.width, height: layout.wallHeight), nil)
    }
}
