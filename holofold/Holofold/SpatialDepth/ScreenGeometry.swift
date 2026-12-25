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

// MARK: - Le coin à points

/// Le coin de l'iPhone Duo plié : la taille de l'objet, sa place dans son décor (un sol et un mur à points), de
/// combien ce décor est reculé derrière les deux moitiés de l'écran, et le demi-cercle qui sert à tourner l'objet
/// du doigt. Tout est en mètres ; z va vers le spectateur.
struct CornerShow: Equatable {
    /// La taille de l'objet.
    var size: Float
    /// La distance de l'objet au mur de son décor, sur le sol de ce décor.
    var standDepth: Float
    /// L'objet est fixé sur le pli : le décor entier (le sol, le mur, l'objet) est reculé de `anchor` pour que le
    /// milieu de l'objet tombe au milieu de la charnière. C'est le seul endroit qui appartient aux deux moitiés de
    /// l'écran à la fois : ce qui s'y trouve se dessine au même endroit d'où qu'on le regarde. Le spectateur peut
    /// bouger la tête, l'objet ne glisse pas sur l'écran ; il le voit seulement sous un autre angle, et c'est le
    /// décor, plus loin derrière la vitre, qui défile. `anchor.y` : de combien le sol du décor est sous la moitié
    /// à plat ; `anchor.z` : de combien son mur est derrière la moitié relevée.
    var anchor: SIMD3<Float>
    /// Le demi-cercle que le doigt peut suivre sur la moitié à plat pour tourner l'objet d'un angle exact : son
    /// centre est sur l'axe de l'écran, à `dialDepth` de la charnière ; `dialRadius` est le rayon du milieu de sa
    /// bande, `dialBand` la largeur de la bande. Il s'ouvre vers la charnière. Il n'est plus dessiné.
    var dialDepth: Float
    var dialRadius: Float
    var dialBand: Float
    /// Le rayon de l'anneau de lumière posé sous l'objet, sur le sol du décor. Il ne dépasse pas la distance de
    /// l'objet au mur : l'anneau reste tout entier sur le sol.
    var haloRadius: Float
    /// L'écart entre deux points du semis.
    var pitch: Float

    /// De combien de degrés tourne une graduation complète du demi-cercle (un grand trait, deux moyens, des fins).
    static let tick: Float = 30

    /// L'œil tant qu'aucun visage n'est suivi, dans le monde (l'origine au milieu de la charnière, y vers le
    /// haut, z vers le spectateur) : il regarde le milieu de l'objet de haut et de face.
    var restEye: SIMD3<Float> {
        SIMD3<Float>(0, Layout.cornerDistance * sin(Layout.cornerRise),
                     standDepth - anchor.z + Layout.cornerDistance * cos(Layout.cornerRise))
    }

    /// Où l'anneau de lumière se dessine sur la moitié à plat pour un œil placé en `eye` (dans le monde) : son
    /// centre, en mètres depuis le milieu de la charnière (x vers la droite, y vers le bord avant), et son rayon.
    /// L'anneau est sur le sol du décor, sous la vitre et parallèle à elle : son image sur la vitre est un cercle,
    /// un peu plus petit que lui. `nil` : l'œil n'est pas au-dessus de la table.
    func haloSeen(from eye: SIMD3<Float>) -> (centre: SIMD2<Float>, radius: Float)? {
        let below = max(0, anchor.y)
        guard eye.x.isFinite, eye.y.isFinite, eye.z.isFinite, eye.y > 0.01 else { return nil }
        let k = eye.y / (eye.y + below)
        let z = standDepth - anchor.z
        return (SIMD2<Float>(eye.x * (1 - k), eye.z + (z - eye.z) * k), haloRadius * k)
    }

    /// La direction d'un point de la moitié à plat vu du centre du demi-cercle, en radians : 0 vers le spectateur,
    /// positif vers la droite. Glisser le doigt d'un angle le long du demi-cercle tourne l'objet du même angle.
    func bearing(x: Float, z: Float) -> Float { atan2(x, z - dialDepth) }

    /// Ce point de la moitié à plat est-il sur la bande du demi-cercle ? `slack` : la marge autour, en mètres.
    func onDial(x: Float, z: Float, slack: Float) -> Bool {
        let reach = dialBand / 2 + slack
        guard z >= max(0, dialDepth - reach) else { return false }
        let away = (x * x + (z - dialDepth) * (z - dialDepth)).squareRoot()
        return abs(away - dialRadius) <= reach
    }
}

extension Layout {
    /// Les grossissements que le spectateur peut donner à l'objet dans le coin à points.
    static let cornerZoom: ClosedRange<Float> = 0.5...1.8
    /// D'où l'on regarde le coin tant qu'aucun visage n'est suivi : la hauteur du regard au-dessus de
    /// l'horizon, en radians, et la distance au point regardé, en mètres.
    static let cornerRise: Float = 0.87
    static let cornerDistance: Float = 0.42
    /// La hauteur du point que l'on regarde sur l'objet, en hauteurs d'objet : son milieu, pour un objet ordinaire.
    static let cornerPivot: Float = 0.45
    /// Le rayon des appuis d'un objet ordinaire, en hauteurs d'objet.
    static let cornerStance: Float = 0.3
    /// L'écart voulu entre deux points du semis, en mètres. Le décor est reculé derrière l'écran : vu du point de
    /// vue par défaut, cet écart se dessine sur la moitié à plat à 4 mm environ.
    static let cornerPitch: Float = 0.0044

    /// Le coin à points pour cette disposition.
    /// - `spread` : le rayon que l'objet balaie en tournant, en hauteurs d'objet ;
    /// - `zoom` : le grossissement choisi par le spectateur (1 : l'objet remplit le coin) ;
    /// - `advance` : de combien l'objet est avancé vers le spectateur, en mètres ;
    /// - `middle` : la hauteur du milieu de l'objet, en hauteurs d'objet ;
    /// - `stance` : le rayon de ses appuis au sol, en hauteurs d'objet.
    func cornerShow(spread: Float, zoom: Float, advance: Float, middle: Float = Layout.cornerPivot,
                    stance: Float = Layout.cornerStance) -> CornerShow {
        // L'objet remplit le coin : il tourne sans sortir de l'écran par les côtés, ses parties hautes peuvent
        // dépasser un peu le bord avant (vues d'en haut, elles se dessinent encore sur la moitié à plat), et il
        // n'est pas plus haut que la moitié relevée.
        let sweep = 2 * max(0.3, spread)
        let fit = min(min(width * 0.9, floorDepth * 1.35) / sweep, wallHeight)
        let wanted = zoom.isFinite ? zoom : 1
        let size = fit * max(Layout.cornerZoom.lowerBound, min(Layout.cornerZoom.upperBound, wanted))
        // Sa place dans le décor : à une distance du mur telle que, vue du point de vue par défaut, l'arête où le
        // sol du décor rejoint son mur se dessine exactement sur le pli. Chaque moitié de l'écran montre alors sa
        // moitié du décor, et l'objet est à cheval sur les deux. Un animal bas (un dinosaure) a son milieu plus
        // près du sol : il est plus près du mur. Ses appuis restent devant le mur.
        let waist = size * (middle.isFinite ? max(0, middle) : Layout.cornerPivot)
        let centred = waist / tan(Layout.cornerRise)
        let feet = size * (stance.isFinite ? max(0, stance) : Layout.cornerStance)
        let nearest = min(floorDepth / 2, feet), farthest = max(floorDepth / 2, floorDepth - feet)
        let rest = max(nearest, min(farthest, centred))
        let depth = max(nearest, min(farthest, centred + (advance.isFinite ? advance : 0)))
        // Le demi-cercle : une bande large comme un doigt, qui tient entre les deux bords de l'écran, ses bouts
        // arrondis à distance de la charnière, son creux à distance du bord avant (le système y réserve ses
        // propres gestes).
        let band = min(0.011, floorDepth * 0.14)
        let side: Float = 0.003, front: Float = 0.006, hinge = band / 2 + 0.004
        let radius = max(band, min(width / 2 - band / 2 - side, floorDepth - front - band / 2 - hinge))
        let centre = max(hinge, floorDepth - front - band / 2 - radius)
        // L'anneau de lumière sous l'objet : un cinquième de la largeur de l'écran, sans toucher le mur.
        let halo = max(0.004, min(width * 0.2, depth * 0.96))
        // Le semis : fin, et un nombre entier de colonnes sur la largeur de l'écran.
        let columns = max(6, (width / Layout.cornerPitch).rounded())
        return CornerShow(size: size, standDepth: depth, anchor: SIMD3<Float>(0, waist, rest), dialDepth: centre,
                          dialRadius: radius, dialBand: band, haloRadius: halo, pitch: width / columns)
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
