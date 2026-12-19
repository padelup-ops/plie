import Foundation
import simd

// MARK: - D'un repère à l'autre
//
// Quatre repères se suivent, et aucun n'est supposé égal à un autre :
//
// 1. le monde d'ARKit, où ARKit place le visage. Il ne sert que d'intermédiaire (voir `ARKitFaceProvider`) ;
// 2. le repère du capteur : x vers la droite de l'image, y vers le haut de l'image, z = distance à l'objectif ;
// 3. le repère de l'écran, centré sur l'objectif : x vers la droite de l'écran tel que le voit le spectateur,
//    y vers son haut, z vers le spectateur. On y passe par des quarts de tour (comment l'appareil est tenu) et un
//    retournement gauche-droite (la caméra regarde le spectateur) ;
// 4. le monde de la scène, en mètres, où sont posés les écrans (`Rig`). On y passe en sachant où est l'objectif
//    sur l'appareil et comment la moitié d'écran qui le porte est tournée (`CameraPose`).

/// Comment lire la mesure pour cet écran : quel axe mesuré va vers la droite, et dans quel sens.
/// Sur un appareil ordinaire, il n'y a rien à tourner. Sur l'écran intérieur de l'iPhone Duo, l'orientation
/// annoncée ne dit pas comment la caméra est posée : si la vue part du mauvais côté, on l'inverse dans les réglages.
struct AxisMapping: Equatable {
    var swapped = false
    var signX: Float = 1
    var signY: Float = 1

    func apply(_ v: SIMD2<Float>) -> SIMD2<Float> {
        swapped ? SIMD2<Float>(v.y * signX, v.x * signY) : SIMD2<Float>(v.x * signX, v.y * signY)
    }
}

/// Un visage dans le repère de l'écran, les yeux remis dans l'ordre : `left` est l'œil gauche du spectateur.
struct AlignedFace {
    var left: SIMD3<Float>
    var right: SIMD3<Float>
    var forward: SIMD3<Float>?
    /// Vrai : l'œil que la source nommait « gauche » est à droite de l'écran, les deux ont été échangés.
    var swapped = false
}

/// La caméra avant dans le monde de la scène : où est l'objectif, et vers où pointent les trois axes du repère
/// de l'écran centré sur lui.
struct CameraPose: Equatable {
    var origin: SIMD3<Float>
    var right: SIMD3<Float>
    var up: SIMD3<Float>
    var out: SIMD3<Float>

    func point(_ p: SIMD3<Float>) -> SIMD3<Float> { origin + right * p.x + up * p.y + out * p.z }
    func vector(_ v: SIMD3<Float>) -> SIMD3<Float> { right * v.x + up * v.y + out * v.z }

    /// Une vitre seule : l'objectif est dans le plan de l'écran, décalé de `mount` par rapport à son centre.
    static func window(layout: Layout, mount: SIMD2<Float> = SIMD2<Float>(0, 0)) -> CameraPose {
        CameraPose(origin: SIMD3<Float>(mount.x, layout.wallHeight / 2 + mount.y, 0),
                   right: SIMD3<Float>(1, 0, 0), up: SIMD3<Float>(0, 1, 0), out: SIMD3<Float>(0, 0, 1))
    }

    /// iPhone Duo à moitié plié. L'objectif est au milieu de la moitié qui le porte, et ce qu'il mesure « vers le
    /// haut de l'image » et « en profondeur » se lit dans le repère de cette moitié.
    static func corner(layout: Layout, lift: Float, onWall: Bool) -> CameraPose {
        if onWall {
            let up = SIMD3<Float>(0, sin(lift), -cos(lift))
            return CameraPose(origin: up * (layout.wallHeight * 0.5), right: SIMD3<Float>(1, 0, 0),
                              up: up, out: SIMD3<Float>(0, cos(lift), sin(lift)))
        }
        // Posé à plat, il regarde le plafond : sa profondeur est notre hauteur, et le haut de son image (le front
        // du spectateur) pointe vers le fond.
        return CameraPose(origin: SIMD3<Float>(0, 0, layout.floorDepth * 0.5), right: SIMD3<Float>(1, 0, 0),
                          up: SIMD3<Float>(0, 0, -1), out: SIMD3<Float>(0, 1, 0))
    }
}

struct CoordinateConverter {
    var mapping = AxisMapping()
    /// iPhone Duo à moitié plié, posé comme un petit ordinateur portable : la caméra est sur la moitié couchée sur la
    /// table et voit le visage par en dessous.
    var fromBelow = false
    /// Vers où pointe le haut du visage dans l'image de la caméra : 0 vers le haut, 1 vers la droite, 2 vers le bas,
    /// 3 vers la gauche. C'est ce qui dit comment l'appareil est tenu.
    private(set) var quarter = 0

    /// Note comment l'appareil est tenu, d'après la direction « menton vers front » dans l'image.
    ///
    /// Le spectateur tient l'écran droit devant son visage : cette direction est donc le haut de l'écran. On ne
    /// demande rien à l'orientation de l'interface, qui trompe sur l'écran intérieur de l'iPhone Duo.
    mutating func settle(faceUp: SIMD2<Float>) {
        let length = simd_length(faceUp)
        guard length > 0.0001 else { return }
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
        // Vue d'en dessous (écran à moitié plié), une tête qui se redresse ne doit pas faire croire à un demi-tour.
        let flip = fromBelow && now == (quarter + 2) % 4
        if now != quarter, along < 0.45, !flip { quarter = now }
    }

    /// Du repère du capteur au repère de l'écran, pour les deux premières coordonnées : les quarts de tour, puis
    /// le retournement gauche-droite (ce qui est à la droite de la caméra est à la gauche de l'écran).
    func turned(_ p: SIMD2<Float>) -> SIMD2<Float> {
        let t: SIMD2<Float>
        switch quarter {
        case 0: t = p
        case 1: t = SIMD2<Float>(-p.y, p.x)
        case 2: t = SIMD2<Float>(-p.x, -p.y)
        default: t = SIMD2<Float>(p.y, -p.x)
        }
        return SIMD2<Float>(-t.x, t.y)
    }

    /// Un point de l'image déjà remise droite (le haut du visage en haut, centrée), ramené au repère de l'écran :
    /// x vers la droite du spectateur. C'est la fin de `turned` (le retournement gauche-droite), puis les mêmes
    /// corrections que pour les yeux : une main qui va vers la droite du spectateur va dans le même sens que ses
    /// yeux quand il se penche à droite.
    func screen(upright p: SIMD2<Float>) -> SIMD2<Float> {
        mapping.apply(SIMD2<Float>(-p.x, p.y))
    }

    /// Un visage vu par une source, ramené au repère de l'écran centré sur l'objectif.
    mutating func align(_ face: FaceObservation) -> AlignedFace {
        if face.upright {
            return AlignedFace.ordered(face.leftEye, face.rightEye, forward: face.forward)
        }
        settle(faceUp: face.faceUp)
        let now = self
        func bring(_ p: SIMD3<Float>) -> SIMD3<Float> {
            let xy = now.mapping.apply(now.turned(SIMD2<Float>(p.x, p.y)))
            return SIMD3<Float>(xy.x, xy.y, p.z)
        }
        return AlignedFace.ordered(bring(face.leftEye), bring(face.rightEye), forward: face.forward.map(bring))
    }
}

extension AlignedFace {
    /// L'œil gauche du spectateur est celui qui est le plus à gauche de l'écran. On le décide par la géométrie,
    /// pas par le nom que la source lui donne : les sources ne nomment pas toutes « gauche » le même œil.
    static func ordered(_ a: SIMD3<Float>, _ b: SIMD3<Float>, forward: SIMD3<Float>?) -> AlignedFace {
        a.x <= b.x ? AlignedFace(left: a, right: b, forward: forward) : AlignedFace(left: b, right: a, forward: forward, swapped: true)
    }
}
