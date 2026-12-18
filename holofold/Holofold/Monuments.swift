import SceneKit
import SwiftUI
import UIKit
import simd

// MARK: - Les monuments dorés
//
// Un nuage de paillettes dorées qui dessine la tour Eiffel ou la statue de la Liberté, posé dans le coin de
// l'iPhone Duo plié en équerre, avec son reflet sur la moitié à plat. Le monument dépend du point de vue : vu
// de la gauche, c'est la statue ; vu de la droite, la tour ; entre les deux, les paillettes s'éparpillent. Le
// point de vue est celui que suit déjà la perspective (le visage, ou l'inclinaison sans caméra). Un curseur en
// bas de l'écran reprend la main ; le bouton œil la rend au point de vue.
//
// Les deux formes sont faites ici, de traits et de surfaces tirés au hasard (avec une graine fixe : le nuage est
// le même à chaque fois), jamais d'un fichier. Les deux monuments sont dans le domaine public. Chaque paillette a
// une place dans chaque monument et une place dans le nuage éparpillé ; le passage ne fait que les mélanger
// (`place`), ce qui se vérifie sans écran (CornerTests).
//
// Tout est dans le repère des objets exposés : une hauteur d'objet vaut 1, y = 0 est le sol, z positif vient vers
// le spectateur. Le reflet est dessiné sous le sol, à l'envers et plus sombre : vu à travers la moitié à plat, il
// y paraît comme dans un miroir.

enum Monuments {
    static let id = "monuments"
    /// Le nombre de paillettes. Le reflet en ajoute autant.
    static let count = 6000
    /// Le nuage éparpillé : tout le volume au-dessus de la moitié à plat, devant et derrière le pli.
    static let spreadX: ClosedRange<Float> = -0.42...0.42
    static let spreadY: ClosedRange<Float> = 0.03...1.0
    static let spreadZ: ClosedRange<Float> = -0.38...0.42
    /// La vitesse du passage d'un monument à l'autre, en curseur entier par seconde.
    static let speed: Float = 0.7
    /// Quand c'est le point de vue qui choisit : plus vif, pour suivre la tête sans retard visible.
    static let lookSpeed: Float = 1.8
    /// L'angle (de part et d'autre du face-à-face) où le monument est entier : 10°.
    static let viewSpan: Float = 10 * .pi / 180

    /// Le curseur voulu pour un œil vu de `eye`, l'objet étant posé en `pivot` (le monde de la scène : x vers la
    /// droite, z vers le spectateur). L'angle se prend dans le plan horizontal : vu de la gauche, la statue (1) ;
    /// de la droite, la tour (0) ; de face, le nuage éparpillé (0,5). Rien si l'œil n'est pas devant l'objet.
    static func viewMorph(eye: SIMD3<Float>, pivot: SIMD3<Float>) -> Float? {
        let side = eye.x - pivot.x
        let ahead = eye.z - pivot.z
        guard ahead > 0.02, side.isFinite, ahead.isFinite else { return nil }
        let angle = atan2(side, ahead)
        let u = max(0, min(1, (1 - angle / viewSpan) / 2))
        return u * u * (3 - 2 * u)
    }

    /// Le curseur, partagé entre l'interface (qui le règle) et la scène (qui le suit, sur le fil qui dessine).
    static let morph = MonumentMorph()

    // MARK: Les paillettes

    struct Cloud {
        /// La place de chaque paillette dans la tour Eiffel, dans la statue, dans le nuage éparpillé.
        var eiffel: [SIMD3<Float>] = []
        var liberty: [SIMD3<Float>] = []
        var scatter: [SIMD3<Float>] = []
        /// Quand chacune part : de 0 (la première) à 1 (la dernière). Le nuage se défait et se refait peu à peu.
        var stagger: [Float] = []
        /// Sa couleur d'or (linéaire), sa vitesse et sa phase de scintillement.
        var gold: [SIMD3<Float>] = []
        var twinkle: [SIMD2<Float>] = []
    }

    /// Les paillettes, toujours les mêmes. Chaque monument est trié de bas en haut avant d'être apparié à l'autre :
    /// la paillette du pied de la tour va au pied de la statue, celle du sommet à la torche.
    static func cloud(count: Int = Monuments.count) -> Cloud {
        var dice = Dice(seed: 0x4D4F4E55)
        var c = Cloud()
        c.eiffel = sample(eiffelParts(), count: count, dice: &dice).sorted { $0.y < $1.y }
        c.liberty = sample(libertyParts(), count: count, dice: &dice).sorted { $0.y < $1.y }
        for _ in 0..<count {
            c.scatter.append(SIMD3<Float>(within(spreadX, dice.unit()), within(spreadY, dice.unit()), within(spreadZ, dice.unit())))
            c.stagger.append(dice.unit())
            let warm = dice.unit()
            c.gold.append(SIMD3<Float>(1.0, 0.6 + 0.26 * warm, 0.14 + 0.32 * warm * warm))
            c.twinkle.append(SIMD2<Float>(1.5 + 4 * dice.unit(), 6.283 * dice.unit()))
        }
        return c
    }

    /// Où est la paillette `i` quand le curseur est à `m` (0 : la tour Eiffel, 1 : la statue). Chacune part à son
    /// tour ; à mi-chemin elle est dans le nuage éparpillé, où elle flotte doucement (`age`, en secondes).
    static func place(_ c: Cloud, _ i: Int, morph m: Float, age: Float) -> SIMD3<Float> {
        let local = max(0, min(1, (m - 0.3 * c.stagger[i]) / 0.7))
        let eased = local * local * (3 - 2 * local)
        let away = sin(Float.pi * local)
        let phase = c.twinkle[i].y
        let drift = 0.025 * SIMD3<Float>(sin(age * 0.9 + phase), sin(age * 0.7 + phase * 1.3), cos(age * 0.8 + phase))
        let shape = c.eiffel[i] + (c.liberty[i] - c.eiffel[i]) * eased
        return shape * (1 - away) + (c.scatter[i] + drift) * away
    }

    /// L'éclat de la paillette `i` à l'instant `age` : un or franc, avec de brefs éclairs.
    static func sparkle(_ c: Cloud, _ i: Int, age: Float) -> Float {
        let wave = max(0, sin(age * c.twinkle[i].x + c.twinkle[i].y))
        return 0.7 + 0.3 * pow(wave, 8)
    }

    // MARK: La scène

    static func exhibit() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xFFB54A)
        e.silent = true
        e.spread = 0.48
        e.bare = true

        let c = cloud()
        let n = c.eiffel.count
        let skin = SCNMaterial()
        skin.lightingModel = .constant
        skin.diffuse.contents = UIColor.white
        skin.isDoubleSided = true
        skin.writesToDepthBuffer = false
        skin.blendMode = .add
        let element = SCNGeometryElement(indices: (0..<UInt32(2 * n)).map { $0 }, primitiveType: .point)
        element.pointSize = 0.017
        element.minimumPointScreenSpaceRadius = 2
        element.maximumPointScreenSpaceRadius = 7

        var points = [SCNVector3](repeating: SCNVector3Zero, count: 2 * n)
        var colors = [SIMD4<Float>](repeating: .zero, count: 2 * n)
        func shape(morph m: Float, age: Float) -> SCNGeometry {
            for i in 0..<n {
                let p = place(c, i, morph: m, age: age)
                let glow = c.gold[i] * sparkle(c, i, age: age)
                points[i] = SCNVector3(p.x, p.y, p.z)
                colors[i] = SIMD4<Float>(glow.x, glow.y, glow.z, 1)
                // Le reflet : sous le sol, à l'envers, d'autant plus pâle que la paillette est haut.
                let dim = 0.3 * exp(-1.8 * max(0, p.y))
                points[n + i] = SCNVector3(p.x, -p.y, p.z)
                colors[n + i] = SIMD4<Float>(glow.x * dim, glow.y * dim, glow.z * dim, 1)
            }
            let vertices = SCNGeometrySource(vertices: points)
            let data = colors.withUnsafeBufferPointer { Data(buffer: $0) }
            let tints = SCNGeometrySource(data: data, semantic: .color, vectorCount: colors.count, usesFloatComponents: true,
                                          componentsPerVector: 4, bytesPerComponent: MemoryLayout<Float>.size, dataOffset: 0,
                                          dataStride: MemoryLayout<SIMD4<Float>>.stride)
            let made = SCNGeometry(sources: [vertices, tints], elements: [element])
            made.materials = [skin]
            return made
        }

        let node = SCNNode(geometry: shape(morph: morph.current, age: 0))
        node.name = "monuments"
        node.castsShadow = false
        e.node.addChildNode(node)
        // Le vrai et son reflet sont appelés avec le même âge : le curseur n'avance qu'une fois par image.
        e.animate = { age in
            node.geometry = shape(morph: morph.advance(to: age), age: age)
        }
        return e
    }

    // MARK: Les formes

    /// Une partie d'un monument : son poids (sa part des paillettes) et de quoi tirer un point au hasard dessus.
    struct Part {
        let weight: Float
        let pick: (inout Dice) -> SIMD3<Float>
    }

    static func sample(_ parts: [Part], count: Int, dice: inout Dice) -> [SIMD3<Float>] {
        let total = parts.reduce(0) { $0 + $1.weight }
        var out: [SIMD3<Float>] = []
        out.reserveCapacity(count)
        for _ in 0..<count {
            var roll = dice.unit() * total
            var chosen = parts[parts.count - 1]
            for part in parts {
                if roll < part.weight { chosen = part; break }
                roll -= part.weight
            }
            out.append(chosen.pick(&dice))
        }
        return out
    }

    private static func within(_ range: ClosedRange<Float>, _ u: Float) -> Float {
        range.lowerBound + (range.upperBound - range.lowerBound) * u
    }

    /// Un point du segment de `a` à `b`, un peu secoué : les paillettes ne sont pas alignées au cordeau.
    private static func along(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ dice: inout Dice, shake: Float = 0.004) -> SIMD3<Float> {
        let t = dice.unit()
        return a + (b - a) * t + jitter(&dice, shake)
    }

    private static func jitter(_ dice: inout Dice, _ amount: Float) -> SIMD3<Float> {
        SIMD3<Float>(dice.unit() - 0.5, dice.unit() - 0.5, dice.unit() - 0.5) * (2 * amount)
    }

    /// Un point de la surface d'un tube de `a` à `b`, de rayon `r`.
    private static func tube(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ r: Float, _ dice: inout Dice) -> SIMD3<Float> {
        let axis = simd_normalize(b - a)
        let side = simd_normalize(simd_cross(axis, abs(axis.y) < 0.9 ? SIMD3<Float>(0, 1, 0) : SIMD3<Float>(1, 0, 0)))
        let up = simd_cross(axis, side)
        let turn = dice.unit() * 2 * .pi
        return a + (b - a) * dice.unit() + (side * cos(turn) + up * sin(turn)) * r
    }

    /// Un point de la surface d'une boîte de centre `c`, de demi-côtés `h`, tournée de `tilt` autour de z.
    private static func box(_ c: SIMD3<Float>, _ h: SIMD3<Float>, tilt: Float = 0, _ dice: inout Dice) -> SIMD3<Float> {
        var p = SIMD3<Float>(dice.unit() * 2 - 1, dice.unit() * 2 - 1, dice.unit() * 2 - 1)
        let face = Int(dice.unit() * 3) % 3
        p[face] = dice.unit() < 0.5 ? -1 : 1
        p *= h
        let s = sin(tilt), k = cos(tilt)
        return c + SIMD3<Float>(p.x * k - p.y * s, p.x * s + p.y * k, p.z)
    }

    // La tour Eiffel, à l'échelle : 330 m antenne comprise pour une hauteur de 1. Premier étage à 57 m, deuxième à
    // 115 m, sommet à 276 m, base de 125 m de côté.

    /// La demi-largeur de la tour à la hauteur `h`, de l'extérieur des piliers.
    static func eiffelHalfWidth(_ h: Float) -> Float {
        0.17 * pow(max(0, 1 - h / 0.9), 2.2) + 0.02
    }

    /// Le demi-côté d'un pilier, sous le deuxième étage où les quatre piliers se rejoignent.
    private static func legHalf(_ h: Float) -> Float {
        0.042 * (1 - h / 0.35) + 0.012
    }

    static func eiffelParts() -> [Part] {
        let corners: [SIMD2<Float>] = [SIMD2(-1, -1), SIMD2(1, -1), SIMD2(1, 1), SIMD2(-1, 1)]
        let join: Float = 0.35, top: Float = 0.84
        var parts: [Part] = []
        // Les quatre piliers, du sol au deuxième étage : leurs arêtes et leurs croisillons.
        for s in corners {
            parts.append(Part(weight: 0.05) { dice in
                let h = dice.unit() * join
                let half = legHalf(h), centre = eiffelHalfWidth(h) - half
                let ex: Float = dice.unit() < 0.5 ? -half : half
                let ez: Float = dice.unit() < 0.5 ? -half : half
                let p = SIMD3<Float>(s.x * centre + ex, h, s.y * centre + ez)
                return p + jitter(&dice, 0.002)
            })
            parts.append(Part(weight: 0.055) { dice in
                let h = dice.unit() * join
                let half = legHalf(h), centre = eiffelHalfWidth(h) - half
                // Les croisillons : des diagonales qui se croisent tous les 3,5 cm de hauteur.
                let cell = (h / 0.035).truncatingRemainder(dividingBy: 1)
                let lean: Float = dice.unit() < 0.5 ? 1 : -1
                let across: Float = lean * (cell * 2 - 1) * half
                let face: Float = dice.unit() < 0.5 ? -half : half
                let x: Float, z: Float
                if dice.unit() < 0.5 {
                    x = s.x * centre + across
                    z = s.y * (centre + face)
                } else {
                    x = s.x * (centre + face)
                    z = s.y * centre + across
                }
                return SIMD3<Float>(x, h, z) + jitter(&dice, 0.002)
            })
        }
        // Le fût, du deuxième étage au sommet : quatre arêtes et des croisillons.
        parts.append(Part(weight: 0.12) { dice in
            let h = join + dice.unit() * (top - join)
            let w = eiffelHalfWidth(h)
            let s = corners[Int(dice.unit() * 4) % 4]
            return SIMD3<Float>(s.x * w, h, s.y * w) + jitter(&dice, 0.002)
        })
        parts.append(Part(weight: 0.16) { dice in
            let h = join + dice.unit() * (top - join)
            let w = eiffelHalfWidth(h)
            let cell = (h / 0.045).truncatingRemainder(dividingBy: 1)
            let lean: Float = dice.unit() < 0.5 ? 1 : -1
            let u: Float = lean * (cell * 2 - 1) * w
            let side: Float = dice.unit() < 0.5 ? -w : w
            let p = dice.unit() < 0.5 ? SIMD3<Float>(u, h, side) : SIMD3<Float>(side, h, u)
            return p + jitter(&dice, 0.002)
        })
        // Les quatre arches entre les piliers, jusqu'à 39 m.
        parts.append(Part(weight: 0.09) { dice in
            let x = dice.unit() * 2 - 1
            let y = 0.025 + 0.095 * sqrt(max(0, 1 - x * x))
            let a = eiffelHalfWidth(y) - 2 * legHalf(y)
            let w = eiffelHalfWidth(y)
            let face = Int(dice.unit() * 4) % 4
            let p: SIMD3<Float>
            switch face {
            case 0: p = SIMD3<Float>(x * a, y, w)
            case 1: p = SIMD3<Float>(x * a, y, -w)
            case 2: p = SIMD3<Float>(w, y, x * a)
            default: p = SIMD3<Float>(-w, y, x * a)
            }
            return p + jitter(&dice, 0.002)
        })
        // Les étages : le tour de chaque plateforme, sur deux rangs.
        for (level, extra, weight) in [(Float(0.17), Float(0.016), Float(0.09)), (join, 0.01, 0.06), (top, 0.012, 0.03)] {
            parts.append(Part(weight: weight) { dice in
                let w = eiffelHalfWidth(level) + extra
                let u = dice.unit() * 2 - 1
                let y = level + (dice.unit() < 0.5 ? 0 : 0.014)
                let p: SIMD3<Float>
                switch Int(dice.unit() * 4) % 4 {
                case 0: p = SIMD3<Float>(u * w, y, w)
                case 1: p = SIMD3<Float>(u * w, y, -w)
                case 2: p = SIMD3<Float>(w, y, u * w)
                default: p = SIMD3<Float>(-w, y, u * w)
                }
                return p + jitter(&dice, 0.002)
            })
        }
        // Le campanile et l'antenne.
        parts.append(Part(weight: 0.035) { dice in
            tube(SIMD3<Float>(0, top + 0.014, 0), SIMD3<Float>(0, 0.9, 0), 0.012, &dice)
        })
        parts.append(Part(weight: 0.025) { dice in
            along(SIMD3<Float>(0, 0.9, 0), SIMD3<Float>(0, 1, 0), &dice, shake: 0.002)
        })
        return parts
    }

    // La statue de la Liberté, sans son piédestal : 46 m du talon à la torche. Elle regarde le spectateur ; son bras
    // droit, levé, est donc du côté gauche de l'écran (x négatif), la tablette de l'autre.

    static func libertyParts() -> [Part] {
        var parts: [Part] = []
        // Le socle sous ses pieds.
        parts.append(Part(weight: 0.05) { dice in box(SIMD3<Float>(0, 0.018, 0), SIMD3<Float>(0.12, 0.018, 0.11), &dice) })
        // La robe, plissée, qui s'affine jusqu'aux épaules.
        parts.append(Part(weight: 0.36) { dice in
            let y = 0.036 + dice.unit() * 0.56
            let f = (y - 0.036) / 0.56
            let r: Float = 0.12 - 0.04 * f + 0.018 * max(0, f - 0.85) / 0.15
            let turn = dice.unit() * 2 * .pi
            let fold = 1 + 0.07 * sin(9 * turn + 6 * y)
            return SIMD3<Float>(cos(turn) * r * fold, y, sin(turn) * r * 0.82 * fold)
        })
        // Le cou et la tête.
        parts.append(Part(weight: 0.012) { dice in tube(SIMD3<Float>(0, 0.6, 0), SIMD3<Float>(0, 0.64, 0.004), 0.03, &dice) })
        parts.append(Part(weight: 0.06) { dice in
            let d = simd_normalize(SIMD3<Float>(dice.unit() - 0.5, dice.unit() - 0.5, dice.unit() - 0.5) + 0.0001)
            return SIMD3<Float>(0, 0.675, 0.006) + d * SIMD3<Float>(0.045, 0.055, 0.048)
        })
        // La couronne : un bandeau et sept rayons en éventail.
        parts.append(Part(weight: 0.02) { dice in
            let turn = dice.unit() * 2 * .pi
            return SIMD3<Float>(cos(turn) * 0.05, 0.705, sin(turn) * 0.05) + jitter(&dice, 0.002)
        })
        parts.append(Part(weight: 0.055) { dice in
            let k = Float(Int(dice.unit() * 7) % 7)
            let angle: Float = (-72 + 24 * k) * Float.pi / 180
            let dir = simd_normalize(SIMD3<Float>(sin(angle), cos(angle), 0.35))
            let from = SIMD3<Float>(0, 0.705, 0.01) + dir * 0.045
            return along(from, from + dir * 0.075, &dice, shake: 0.0025)
        })
        // Le bras droit levé et la torche : la poignée, la coupe, la flamme.
        parts.append(Part(weight: 0.045) { dice in tube(SIMD3<Float>(-0.075, 0.585, 0), SIMD3<Float>(-0.1, 0.72, 0), 0.025, &dice) })
        parts.append(Part(weight: 0.035) { dice in tube(SIMD3<Float>(-0.1, 0.72, 0), SIMD3<Float>(-0.105, 0.84, 0.01), 0.02, &dice) })
        parts.append(Part(weight: 0.02) { dice in tube(SIMD3<Float>(-0.105, 0.84, 0.01), SIMD3<Float>(-0.105, 0.9, 0.01), 0.016, &dice) })
        parts.append(Part(weight: 0.02) { dice in
            let turn = dice.unit() * 2 * .pi, r = 0.032 * sqrt(dice.unit())
            return SIMD3<Float>(-0.105 + cos(turn) * r, 0.9 + 0.012 * dice.unit(), 0.01 + sin(turn) * r)
        })
        parts.append(Part(weight: 0.04) { dice in
            let f = dice.unit(), turn = dice.unit() * 2 * .pi
            let r: Float = 0.024 * sin(Float.pi * (0.15 + 0.85 * f)) * (1 - 0.6 * f)
            return SIMD3<Float>(-0.105 + cos(turn) * r, 0.915 + 0.07 * f, 0.01 + sin(turn) * r)
        })
        // Le bras gauche, plié, qui tient la tablette contre elle.
        parts.append(Part(weight: 0.025) { dice in tube(SIMD3<Float>(0.08, 0.575, 0), SIMD3<Float>(0.105, 0.47, 0.02), 0.022, &dice) })
        parts.append(Part(weight: 0.015) { dice in tube(SIMD3<Float>(0.105, 0.47, 0.02), SIMD3<Float>(0.085, 0.44, 0.075), 0.02, &dice) })
        parts.append(Part(weight: 0.06) { dice in
            box(SIMD3<Float>(0.1, 0.5, 0.06), SIMD3<Float>(0.03, 0.062, 0.01), tilt: -0.26, &dice)
        })
        return parts
    }
}

/// Le curseur des monuments : la valeur voulue (réglée par le point de vue, ou par le doigt) et la valeur montrée,
/// qui la rejoint à vitesse constante. Ainsi, même un geste brusque fait passer les paillettes par le nuage éparpillé.
final class MonumentMorph {
    private let lock = NSLock()
    private var wanted: Float = 0
    private var shown: Float = 0
    private var lastAge: Float = -1
    /// Vrai : c'est le point de vue qui choisit le monument. Le curseur, touché, le met à faux.
    private var following = true

    init() {
        #if DEBUG
        // Pour les captures : « -morph 0.5 » montre le nuage éparpillé, « -morph 1 » la statue.
        if let start = UserDefaults.standard.string(forKey: "morph").flatMap({ Float($0) }) {
            wanted = max(0, min(1, start))
            shown = wanted
            following = false
        }
        #endif
    }

    var follows: Bool {
        lock.lock()
        defer { lock.unlock() }
        return following
    }

    /// Rend le choix au point de vue (vrai) ou le laisse au curseur (faux).
    func follow(_ on: Bool) {
        lock.lock()
        following = on
        lock.unlock()
    }

    /// Le point de vue propose un monument : pris seulement si c'est lui qui choisit.
    func look(_ value: Float) {
        lock.lock()
        if following { wanted = max(0, min(1, value)) }
        lock.unlock()
    }

    var target: Float {
        lock.lock()
        defer { lock.unlock() }
        return wanted
    }

    var current: Float {
        lock.lock()
        defer { lock.unlock() }
        return shown
    }

    /// Le doigt règle le curseur : le point de vue ne choisit plus.
    func aim(_ value: Float) {
        lock.lock()
        wanted = max(0, min(1, value))
        following = false
        lock.unlock()
    }

    /// Avance la valeur montrée jusqu'à l'instant `age` (en secondes depuis que l'objet est exposé). Appelé deux
    /// fois avec le même âge (le vrai et son reflet), il ne bouge qu'une fois. Un âge qui recule (un objet de
    /// nouveau exposé) repart de là sans sauter.
    @discardableResult
    func advance(to age: Float) -> Float {
        lock.lock()
        defer { lock.unlock() }
        if age != lastAge {
            let dt = lastAge < 0 || age < lastAge ? 0 : min(0.1, age - lastAge)
            lastAge = age
            let step = (following ? Monuments.lookSpeed : Monuments.speed) * dt
            shown += max(-step, min(step, wanted - shown))
        }
        return shown
    }
}

/// Le curseur en bas de la moitié à plat : de la tour Eiffel à la statue de la Liberté. Le bouton œil rend le choix
/// au point de vue ; tant qu'il choisit, le curseur montre où en sont les paillettes.
struct MonumentSlider: View {
    let touched: () -> Void
    @State private var value = Double(Monuments.morph.target)
    @State private var following = Monuments.morph.follows

    var body: some View {
        HStack(spacing: 10) {
            Button {
                following.toggle()
                Monuments.morph.follow(following)
                if !following { Monuments.morph.aim(Monuments.morph.current); value = Double(Monuments.morph.current) }
                touched()
            } label: {
                Image(systemName: following ? "eye.fill" : "eye.slash")
                    .frame(width: 28, height: 28)
                    .foregroundStyle(following ? Color(hex: 0xFFB54A) : Color.white.opacity(0.7))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(T("Suivre le point de vue", "Follow your viewpoint"))
            .accessibilityAddTraits(following ? .isSelected : [])
            Text(T("Eiffel", "Eiffel"))
            TimelineView(.animation(minimumInterval: 1.0 / 20, paused: !following)) { _ in
                Slider(value: Binding(get: { following ? Double(Monuments.morph.current) : value },
                                      set: { new in
                                          value = new
                                          following = false
                                          Monuments.morph.aim(Float(new))
                                          touched()
                                      }), in: 0...1)
                    .tint(Color(hex: 0xFFB54A))
            }
            Text(T("Liberté", "Liberty"))
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(Color.white.opacity(0.85))
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color.black.opacity(0.45)))
        .frame(maxWidth: 420)
    }
}
