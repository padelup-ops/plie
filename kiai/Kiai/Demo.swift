import Foundation

// Un mannequin dessiné qui exécute chaque technique en boucle.
// Il produit les mêmes données qu'une caméra (points des mains, points du corps, silhouette) :
// la démo passe donc par le vrai moteur de gestes.

private let RAD = Double.pi / 180

private let OPEN: [Double] = [0, 0, 0, 0, 0]
private let FIST: [Double] = [1, 1, 1, 1, 1]
private let POINT: [Double] = [1, 0, 1, 1, 1]
private let RELAX: [Double] = [0.3, 0.55, 0.55, 0.6, 0.6]
private let CUP: [Double] = [0.1, 0.3, 0.3, 0.3, 0.3]
private let TWO: [Double] = [1, 0, 0, 1, 1]
private let TUBE: [Double] = [0.6, 0.8, 0.8, 0.85, 0.85]

// Base des doigts et longueur des phalanges, en unités poignet → articulation du majeur.
private struct Finger {
    let base: [Double]
    let splay: Double
    let len: [Double]
}
private let FINGERS: [Finger] = [
    Finger(base: [0.27, 0.95], splay: 7, len: [0.42, 0.26, 0.22]),
    Finger(base: [0.0, 1.0], splay: 0, len: [0.46, 0.29, 0.23]),
    Finger(base: [-0.23, 0.93], splay: -7, len: [0.42, 0.27, 0.22]),
    Finger(base: [-0.44, 0.8], splay: -15, len: [0.33, 0.2, 0.19]),
]
private let THUMB_OPEN: [[Double]] = [[0.3, 0.2, 0.05], [0.55, 0.42, 0.08], [0.72, 0.62, 0.08], [0.84, 0.8, 0.08]]
private let THUMB_SHUT: [[Double]] = [[0.28, 0.22, 0.1], [0.42, 0.48, 0.25], [0.3, 0.68, 0.36], [0.1, 0.78, 0.38]]

/// Une main à fabriquer : centre de la paume et taille en pixels, angles en degrés,
/// repli de chaque doigt (pouce → auriculaire, 0 = tendu, 1 = fermé), côté (+1 / −1).
struct HandSpec {
    var x: Double
    var y: Double
    var size: Double
    var rot: Double = 0
    var roll: Double = 0
    var pitch: Double = 0
    var curl: [Double]
    var side: Double = 1
}

func handLandmarks(_ spec: HandSpec) -> HandInput {
    let curl = spec.curl, side = spec.side
    var loc: [[Double]] = [[0, 0, 0]]
    for i in 0..<4 {
        let a = THUMB_OPEN[i], b = THUMB_SHUT[i], k = curl[0]
        loc.append([lerp(a[0], b[0], k), lerp(a[1], b[1], k), lerp(a[2], b[2], k)])
    }
    for (fi, f) in FINGERS.enumerated() {
        let c = curl[fi + 1], phi = f.splay * RAD
        var y = 0.0, z = 0.0, th = 0.0
        let bends = [1.45, 1.75, 1.2]
        var pts: [[Double]] = [[f.base[0], f.base[1], 0]]
        for j in 0..<3 {
            th += c * bends[j]
            y += f.len[j] * cos(th); z += f.len[j] * sin(th)
            pts.append([f.base[0] - sin(phi) * y, f.base[1] + cos(phi) * y, z])
        }
        loc.append(contentsOf: pts)
    }
    let roll = spec.roll * RAD, pitch = spec.pitch * RAD, rot = spec.rot * RAD
    let cr = cos(roll), sr = sin(roll), cp = cos(pitch), sp = sin(pitch)
    let cz = cos(rot), sz = sin(rot)
    let out: [[Double]] = loc.map { q in
        var x = q[0] * side, y = q[1], z = q[2]
        (x, z) = (x * cr + z * sr, -x * sr + z * cr)
        (y, z) = (y * cp - z * sp, y * sp + z * cp)
        (x, y) = (x * cz + y * sz, -x * sz + y * cz)
        return [x, -y, -z]
    }
    var cx = 0.0, cy = 0.0
    for i in [0, 5, 9, 13, 17] { cx += out[i][0] / 5; cy += out[i][1] / 5 }
    let S = spec.size
    return HandInput(
        pts: out.map { Vec(x: spec.x + ($0[0] - cx) * S, y: spec.y + ($0[1] - cy) * S) },
        world: out.map { Vec3(x: $0[0] * 0.095, y: $0[1] * 0.095, z: $0[2] * 0.095) }
    )
}

/// La cible d'une main : décalage depuis la poitrine, en hauteurs de scène.
struct HandPose {
    var x: Double
    var y: Double
    var rot: Double
    var curl: [Double]
    var roll: Double = 0
    var pitch: Double = 0
    var sc: Double = 1
}

private func H_(_ x: Double, _ y: Double, _ rot: Double, _ curl: [Double], roll: Double = 0, sc: Double = 1) -> HandPose {
    HandPose(x: x, y: y, rot: rot, curl: curl, roll: roll, pitch: 0, sc: sc)
}

/// Une pose clé. `tech` et `cap` absents (nil) : la technique et la légende en cours continuent.
private struct Key {
    let t: Double
    let L: HandPose
    let R: HandPose
    let tech: String?
    let cap: String?
}

private func K(_ t: Double, _ L: HandPose, _ R: HandPose, tech: String? = nil, cap: String? = nil) -> Key {
    Key(t: t, L: L, R: R, tech: tech, cap: cap)
}

private let REST = (L: H_(-0.17, 0.27, 185, RELAX), R: H_(0.17, 0.27, 175, RELAX))
private let SCRIPT: [Key] = [
    K(0.0, REST.L, REST.R, cap: ""),
    K(0.7, REST.L, REST.R),
    K(1.3, H_(0.1, 0.225, 95, CUP, roll: -35), H_(0.155, 0.245, -75, CUP, roll: 35), tech: "wave", cap: "Mains jointes : la charge monte"),
    K(3.5, H_(0.1, 0.225, 95, CUP, roll: -35), H_(0.155, 0.245, -75, CUP, roll: 35)),
    K(3.62, H_(-0.33, 0.03, -80, OPEN), H_(-0.3, 0.075, -100, OPEN), cap: "Pousse d’un coup sec"),
    K(6.7, H_(-0.33, 0.03, -80, OPEN), H_(-0.3, 0.075, -100, OPEN)),
    K(7.4, REST.L, REST.R),
    K(8.0, REST.L, H_(0.26, 0.0, 80, OPEN, roll: 50), tech: "orb", cap: "Main ouverte : l’orbe se forme"),
    K(10.0, REST.L, H_(0.26, 0.0, 80, OPEN, roll: 50)),
    K(10.1, REST.L, H_(0.05, -0.16, -40, OPEN), cap: "Un geste vif le lance"),
    K(10.45, REST.L, H_(0.05, -0.16, -40, OPEN)),
    K(11.1, REST.L, REST.R),
    K(12.0, H_(-0.22, -0.02, 0, FIST), REST.R, tech: "fist", cap: "Poing serré : la foudre crépite"),
    K(13.8, H_(-0.22, -0.02, 0, FIST), REST.R),
    K(13.92, H_(-0.12, 0.03, 0, FIST, sc: 1.55), REST.R, cap: "Frappe vers la caméra"),
    K(14.2, H_(-0.12, 0.03, 0, FIST, sc: 1.55), REST.R),
    K(14.75, REST.L, REST.R),
    K(15.6, REST.L, H_(0.2, -0.04, 55, POINT), tech: "ray", cap: "Index tendu : le rayon suit ton doigt"),
    K(16.4, REST.L, H_(0.2, -0.04, 55, POINT)),
    K(18.2, REST.L, H_(0.16, -0.08, -65, POINT)),
    K(18.8, REST.L, H_(0.16, -0.08, -65, POINT)),
    K(19.4, REST.L, REST.R),
    K(19.9, H_(-0.2, 0.17, 170, FIST), H_(0.2, 0.17, 190, FIST), tech: "aura", cap: "Deux poings serrés, bras écartés"),
    K(23.4, H_(-0.2, 0.17, 170, FIST), H_(0.2, 0.17, 190, FIST)),
    K(24.0, REST.L, REST.R),
    K(24.6, H_(-0.12, -0.36, -12, OPEN), H_(0.12, -0.36, 12, OPEN), tech: "sun", cap: "Mains ouvertes au-dessus de la tête"),
    K(28.2, H_(-0.12, -0.36, -12, OPEN), H_(0.12, -0.36, 12, OPEN)),
    K(28.36, H_(-0.11, 0.04, -150, RELAX), H_(0.11, 0.04, 150, RELAX), cap: "Abats les bras"),
    K(29.6, H_(-0.11, 0.04, -150, RELAX), H_(0.11, 0.04, 150, RELAX)),
    K(30.4, REST.L, REST.R, cap: ""),
    K(31.0, H_(-0.25, 0.02, -80, OPEN, roll: -50), H_(0.25, 0.02, 80, OPEN, roll: 50), tech: "fusion", cap: "Un orbe dans chaque main : un bleu, un rouge"),
    K(33.3, H_(-0.25, 0.02, -80, OPEN, roll: -50), H_(0.25, 0.02, 80, OPEN, roll: 50)),
    K(33.85, H_(-0.04, 0.06, -20, OPEN), H_(0.04, 0.06, 20, OPEN), cap: "Rapproche-les : ils fusionnent"),
    K(35.3, H_(-0.04, 0.06, -20, OPEN), H_(0.04, 0.06, 20, OPEN)),
    K(35.42, H_(-0.33, 0.0, -80, OPEN), H_(-0.3, 0.06, -100, OPEN), cap: "Pousse : tout part"),
    K(39.0, H_(-0.33, 0.0, -80, OPEN), H_(-0.3, 0.06, -100, OPEN)),
    K(39.7, REST.L, REST.R, cap: ""),
    K(40.3, REST.L, REST.R),
    K(41.0, H_(-0.062, -0.082, 25, RELAX), REST.R, tech: "breath", cap: "Poing devant la bouche : les flammes partent"),
    K(41.3, H_(-0.062, -0.082, 25, TUBE), REST.R),
    K(44.4, H_(-0.062, -0.082, 25, TUBE), REST.R),
    K(45.1, REST.L, REST.R, cap: ""),
    K(45.8, H_(0.068, 0.035, 35, RELAX), H_(-0.068, 0.035, -35, RELAX), tech: "shield", cap: "Avant-bras croisés : le bouclier tient"),
    K(46.3, H_(0.068, 0.035, 35, FIST), H_(-0.068, 0.035, -35, FIST)),
    K(48.9, H_(0.068, 0.035, 35, FIST), H_(-0.068, 0.035, -35, FIST)),
    K(49.2, H_(0.068, 0.035, 35, RELAX), H_(-0.068, 0.035, -35, RELAX)),
    K(49.9, REST.L, REST.R, cap: ""),
    K(50.6, REST.L, H_(0.25, -0.12, 20, RELAX), tech: "slash", cap: "Index et majeur tendus : la lame apparaît"),
    K(50.9, REST.L, H_(0.25, -0.12, 20, TWO)),
    K(52.3, REST.L, H_(0.25, -0.12, 20, TWO)),
    K(52.41, REST.L, H_(-0.1, -0.03, -70, TWO), cap: "Un coup sec lance le croissant"),
    K(53.3, REST.L, H_(-0.1, -0.03, -70, TWO)),
    K(53.41, REST.L, H_(0.24, -0.2, 40, TWO)),
    K(54.4, REST.L, H_(0.24, -0.2, 40, TWO)),
    K(54.7, REST.L, H_(0.24, -0.2, 40, RELAX)),
    K(55.3, REST.L, REST.R, cap: ""),
    K(56.0, H_(-0.4, -0.012, -90, OPEN), H_(0.4, -0.012, 90, OPEN), tech: "wings", cap: "Bras grands ouverts, mains ouvertes"),
    K(60.2, H_(-0.4, -0.012, -90, OPEN), H_(0.4, -0.012, 90, OPEN)),
    K(60.9, REST.L, REST.R, cap: ""),
    K(61.6, REST.L, H_(0.03, 0.07, 0, RELAX), tech: "terr-nuit", cap: "Mudra : index et majeur dressés, sans bouger"),
    K(61.9, REST.L, H_(0.03, 0.07, 0, TWO)),
    K(63.5, REST.L, H_(0.03, 0.07, 0, TWO), cap: "Territoire : le décor bascule"),
    K(63.8, REST.L, H_(0.03, 0.07, 0, RELAX)),
    K(64.5, REST.L, REST.R),
    K(71.6, REST.L, REST.R, cap: ""),
    K(72.4, H_(-0.022, 0.06, 0, RELAX), H_(0.022, 0.06, 0, RELAX), tech: "terr-braise", cap: "Mudra : mains jointes, index dressés"),
    K(72.7, H_(-0.022, 0.06, 0, POINT), H_(0.022, 0.06, 0, POINT)),
    K(74.3, H_(-0.022, 0.06, 0, POINT), H_(0.022, 0.06, 0, POINT), cap: "Territoire : une plaine de braises"),
    K(74.6, H_(-0.022, 0.06, 0, RELAX), H_(0.022, 0.06, 0, RELAX)),
    K(75.3, REST.L, REST.R),
    K(82.4, REST.L, REST.R, cap: ""),
    K(83.2, H_(-0.02, 0.06, 0, RELAX), H_(0.02, 0.06, 0, RELAX), tech: "terr-abysse", cap: "Mudra : paumes jointes, doigts vers le haut"),
    K(83.5, H_(-0.02, 0.06, 0, OPEN), H_(0.02, 0.06, 0, OPEN)),
    K(85.1, H_(-0.02, 0.06, 0, OPEN), H_(0.02, 0.06, 0, OPEN), cap: "Territoire : les profondeurs"),
    K(85.4, H_(-0.02, 0.06, 0, RELAX), H_(0.02, 0.06, 0, RELAX)),
    K(86.1, REST.L, REST.R),
    K(93.2, REST.L, REST.R, cap: ""),
    K(94.0, H_(-0.012, 0.085, 0, RELAX), H_(0.05, 0.035, -90, RELAX), tech: "clones", cap: "Mudra : deux doigts croisés sur deux doigts"),
    K(94.3, H_(-0.012, 0.085, 0, TWO), H_(0.05, 0.035, -90, TWO)),
    K(95.6, H_(-0.012, 0.085, 0, TWO), H_(0.05, 0.035, -90, TWO), cap: "Tes doubles apparaissent"),
    K(95.9, H_(-0.012, 0.085, 0, RELAX), H_(0.05, 0.035, -90, RELAX)),
    K(96.6, REST.L, REST.R),
    K(102.4, REST.L, REST.R, cap: ""),
    K(103.0, REST.L, REST.R),
]

/// L'instant de départ de chaque technique dans la boucle, dans l'ordre du script.
let DEMO_START_LIST: [(id: String, t: Double)] = SCRIPT.compactMap { k in k.tech.map { (id: $0, t: k.t - 0.6) } }
let DEMO_STARTS: [String: Double] = Dictionary(DEMO_START_LIST.map { ($0.id, $0.t) }, uniquingKeysWith: { _, last in last })

private func mixHand(_ a: HandPose, _ b: HandPose, _ k: Double) -> HandPose {
    HandPose(
        x: lerp(a.x, b.x, k), y: lerp(a.y, b.y, k), rot: lerp(a.rot, b.rot, k),
        curl: a.curl.enumerated().map { lerp($0.element, b.curl[$0.offset], k) },
        roll: lerp(a.roll, b.roll, k), pitch: lerp(a.pitch, b.pitch, k), sc: lerp(a.sc, b.sc, k)
    )
}

private func elbow(_ s: Vec, _ w: Vec, _ l1: Double, _ l2: Double, _ bend: Double) -> Vec {
    let dx = w.x - s.x, dy = w.y - s.y
    let d = min(max(hypot(dx, dy), abs(l1 - l2) + 1e-3), l1 + l2 - 1e-3)
    let a = (l1 * l1 - l2 * l2 + d * d) / (2 * d)
    let h = max(l1 * l1 - a * a, 0).squareRoot()
    let ux = dx / orOne(hypot(dx, dy)), uy = dy / orOne(hypot(dx, dy))
    return Vec(x: s.x + ux * a - uy * h * bend, y: s.y + uy * a + ux * h * bend)
}

// MARK: - Le mannequin, pièce par pièce

struct DemoShoulders {
    var l: Vec
    var r: Vec
}

/// Les articulations du mannequin à la dernière image, en pixels de la scène.
/// `l` et `r` nomment les membres du mannequin : avec `flip`, ils changent de côté à l'écran.
struct DemoFig {
    var chest: Vec
    var sh: DemoShoulders
    var el: Vec
    var er: Vec
    var hl: [Vec]
    var hr: [Vec]
    var nose: Vec
    var u: Double
}

/// Un segment épais à bouts ronds.
struct DemoLimb {
    var a: Vec
    var b: Vec
    var width: Double
}

/// Une main : la paume est le polygone `Demo.PALM` rempli et cerné d'un trait ; chaque doigt est une ligne
/// brisée `Demo.CHAINS`. Même épaisseur partout, bouts et angles ronds.
struct DemoHand {
    var pts: [Vec]
    var width: Double
}

/// Tout ce que peint une passe du mannequin, dans l'ordre : torse, cou, tête, puis pour chaque bras
/// le haut du bras, l'avant-bras et la main.
struct DemoShapes {
    var grow: Double
    /// Le torse, contour fermé : de torso[0] à torso[1] une courbe quadratique de point de contrôle `torsoCtrl`,
    /// puis des segments droits jusqu'à torso[5], et retour à torso[0].
    var torso: [Vec]
    var torsoCtrl: Vec
    /// Épaisseur du trait autour du torse ; 0 : torse rempli seulement.
    var torsoStroke: Double
    var neck: DemoLimb
    var headCentre: Vec
    var headRx: Double
    var headRy: Double
    var upperArms: [DemoLimb]
    var foreArms: [DemoLimb]
    var hands: [DemoHand]

    /// Le contour du torse en polygone, la courbe du haut découpée en `n` segments.
    func torsoPolygon(_ n: Int = 12) -> [Vec] {
        let p0 = torso[0], p1 = torsoCtrl, p2 = torso[1]
        var out: [Vec] = []
        for i in 0...max(1, n) {
            let s = Double(i) / Double(max(1, n)), r = 1 - s
            out.append(Vec(x: r * r * p0.x + 2 * r * s * p1.x + s * s * p2.x, y: r * r * p0.y + 2 * r * s * p1.y + s * s * p2.y))
        }
        out.append(contentsOf: torso[2...])
        return out
    }
}

/// Le fond derrière le mannequin.
struct DemoBackdrop {
    /// Dégradé radial : même centre pour les deux cercles, couleurs prolongées en dedans et au-delà.
    var centre: Vec
    var r0: Double
    var r1: Double
}

// MARK: - La démo

final class Demo {
    static let LOOP = SCRIPT[SCRIPT.count - 1].t

    /// Les points de la paume, dans l'ordre du contour.
    static let PALM = [0, 1, 2, 5, 9, 13, 17]
    /// Les doigts, du pouce à l'auriculaire : indices des points de chaque ligne brisée.
    static let CHAINS = [[1, 2, 3, 4], [5, 6, 7, 8], [9, 10, 11, 12], [13, 14, 15, 16], [17, 18, 19, 20]]

    // Couleurs et mesures du dessin (0xRRGGBB, pixels).
    static let BG_STOPS: [(at: Double, rgb: UInt32)] = [(0, 0x232840), (0.55, 0x12141f), (1, 0x07080c)]
    static let DOT_TILE = 14.0
    static let DOT_RADIUS = 1.5
    static let DOT_CENTRES = [Vec(x: 3.5, y: 3.5), Vec(x: 10.5, y: 10.5)]
    static let DOT_ALPHA = 0.09
    static let OUTLINE_RGB: UInt32 = 0x8d98cc
    static let OUTLINE_GROW = 1.6
    static let BODY_RGB: UInt32 = 0x2a3050
    static let MASK_WIDTH = 192

    var t = 0.0
    var cx = 0.5
    var cy = 0.52
    /// L'unité du mannequin en pixels ; 0 : choisie d'après la scène.
    var u = 0.0
    var flip = false
    var caption = ""
    var tech: String? = nil
    var fig: DemoFig? = nil
    /// La tuile de la trame de points du fond, fabriquée au premier dessin (une image Core Graphics).
    var dots: AnyObject? = nil

    init() {}

    func seek(_ t: Double) {
        let L = Demo.LOOP
        self.t = (t.truncatingRemainder(dividingBy: L) + L).truncatingRemainder(dividingBy: L)
    }

    func step(_ dt: Double, _ W: Double, _ H: Double) -> FrameInput {
        t = (t + dt).truncatingRemainder(dividingBy: Demo.LOOP)
        var i = 0
        while i < SCRIPT.count - 2 && SCRIPT[i + 1].t <= t { i += 1 }
        let a = SCRIPT[i], b = SCRIPT[i + 1]
        var k = (t - a.t) / orOne(b.t - a.t)
        k = k * k * (3 - 2 * k)
        var j = i
        while j >= 0 {
            if let cap = SCRIPT[j].cap { caption = cap; break }
            j -= 1
        }
        j = i
        while j >= 0 {
            if SCRIPT[j].tech != nil || SCRIPT[j].cap == "" { tech = SCRIPT[j].tech; break }
            j -= 1
        }

        let u = self.u == 0 || self.u.isNaN ? min(H, W * 1.45) : self.u
        let chest = Vec(x: W * cx, y: H * cy)
        let size = 0.052 * u
        func mk(_ h: HandPose, _ side: Double) -> HandInput {
            handLandmarks(HandSpec(
                x: chest.x + h.x * u, y: chest.y + h.y * u, size: size * h.sc,
                rot: h.rot, roll: h.roll, pitch: h.pitch, curl: h.curl, side: side
            ))
        }
        var hl = mk(mixHand(a.L, b.L, k), 1), hr = mk(mixHand(a.R, b.R, k), -1)
        var sh = DemoShoulders(l: Vec(x: chest.x - 0.105 * u, y: chest.y), r: Vec(x: chest.x + 0.105 * u, y: chest.y))
        var el = elbow(sh.l, hl.pts[0], 0.15 * u, 0.14 * u, 1), er = elbow(sh.r, hr.pts[0], 0.15 * u, 0.14 * u, -1)
        if flip {
            // Tout le mannequin en miroir : le faisceau part de l'autre côté.
            func mx(_ p: inout Vec) { p.x = 2 * chest.x - p.x }
            mx(&sh.l); mx(&sh.r); mx(&el); mx(&er)
            for n in hl.pts.indices { mx(&hl.pts[n]) }
            for n in hr.pts.indices { mx(&hr.pts[n]) }
            for n in hl.world!.indices { hl.world![n].x = -hl.world![n].x }
            for n in hr.world!.indices { hr.world![n].x = -hr.world![n].x }
        }
        let nose = Vec(x: chest.x, y: chest.y - 0.1 * u)
        fig = DemoFig(chest: chest, sh: sh, el: el, er: er, hl: hl.pts, hr: hr.pts, nose: nose, u: u)

        var P = [PosePoint](repeating: PosePoint(x: chest.x, y: chest.y, v: 0), count: 33)
        func set(_ i2: Int, _ p: Vec) { P[i2] = PosePoint(x: p.x, y: p.y, v: 1) }
        set(0, nose); set(7, Vec(x: nose.x - 0.04 * u, y: nose.y)); set(8, Vec(x: nose.x + 0.04 * u, y: nose.y))
        set(9, Vec(x: nose.x - 0.012 * u, y: nose.y + 0.022 * u)); set(10, Vec(x: nose.x + 0.012 * u, y: nose.y + 0.022 * u))
        set(11, sh.l); set(12, sh.r); set(13, el); set(14, er); set(15, hl.pts[0]); set(16, hr.pts[0])
        set(23, Vec(x: chest.x - 0.07 * u, y: chest.y + 0.3 * u)); set(24, Vec(x: chest.x + 0.07 * u, y: chest.y + 0.3 * u))

        // La silhouette en basse résolution : l'aura, les ailes et le ciel de nuit sont découpés autour d'elle.
        // Ici on n'en donne que la taille ; elle se peint avec `shapes(0)` en blanc.
        let m = Demo.maskSize(W, H)
        return FrameInput(
            W: W, H: H, fresh: true, dtDet: dt,
            hands: [hl, hr], pose: PoseInput(pts: P),
            mask: MaskInput(w: m.w, h: m.h)
        )
    }

    /// La taille de l'image de silhouette pour une scène W × H.
    static func maskSize(_ W: Double, _ H: Double) -> (w: Int, h: Int) {
        let mw = MASK_WIDTH
        // Une scène pas encore mesurée (largeur nulle) ne doit pas faire planter la conversion en entier.
        let r = ((Double(mw) * H) / W + 0.5).rounded(.down)
        let mh = r.isFinite ? max(8, Int(r)) : 8
        return (mw, mh)
    }

    /// Ce que peint une passe du mannequin, épaissi de `grow` pixels tout autour (0 : le corps lui-même).
    /// nil tant qu'aucune image n'a été produite.
    func shapes(_ grow: Double) -> DemoShapes? {
        guard let f = fig else { return nil }
        let u = f.u, c = f.chest
        var upper: [DemoLimb] = [], fore: [DemoLimb] = [], hands: [DemoHand] = []
        for (s, e, h) in [(f.sh.l, f.el, f.hl), (f.sh.r, f.er, f.hr)] {
            upper.append(DemoLimb(a: s, b: e, width: 0.05 * u + grow * 2))
            fore.append(DemoLimb(a: e, b: h[0], width: 0.04 * u + grow * 2))
            hands.append(DemoHand(pts: h, width: 0.0125 * u + grow * 2))
        }
        return DemoShapes(
            grow: grow,
            torso: [
                Vec(x: c.x - 0.115 * u, y: c.y - 0.012 * u),
                Vec(x: c.x + 0.115 * u, y: c.y - 0.012 * u),
                Vec(x: c.x + 0.085 * u, y: c.y + 0.34 * u),
                Vec(x: c.x + 0.1 * u, y: c.y + 0.6 * u),
                Vec(x: c.x - 0.1 * u, y: c.y + 0.6 * u),
                Vec(x: c.x - 0.085 * u, y: c.y + 0.34 * u),
            ],
            torsoCtrl: Vec(x: c.x, y: c.y - 0.04 * u),
            torsoStroke: grow * 2,
            neck: DemoLimb(a: Vec(x: c.x, y: c.y - 0.01 * u), b: Vec(x: c.x, y: c.y - 0.07 * u), width: 0.045 * u + grow * 2),
            headCentre: Vec(x: c.x, y: c.y - 0.115 * u),
            headRx: 0.05 * u + grow,
            headRy: 0.062 * u + grow,
            upperArms: upper, foreArms: fore, hands: hands
        )
    }

    /// Le fond : un dégradé radial centré sur le mannequin, puis une trame de points (voir les constantes DOT_*).
    func backdrop(_ W: Double, _ H: Double) -> DemoBackdrop {
        DemoBackdrop(centre: Vec(x: W * cx, y: H * cy), r0: H * 0.05, r1: max(W, H) * 0.75)
    }

    /// Une couleur 0xRRGGBB en composantes 0…1.
    static func rgb(_ hex: UInt32) -> (r: Double, g: Double, b: Double) {
        (Double((hex >> 16) & 0xff) / 255, Double((hex >> 8) & 0xff) / 255, Double(hex & 0xff) / 255)
    }
}
