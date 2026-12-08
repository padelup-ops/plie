import SceneKit
import UIKit
import simd

// MARK: - Les objets exposés
//
// Chaque objet est construit dans un repère où il mesure 1 de haut, posé sur y = 0, et tient dans un cylindre de
// rayon 0,42. La scène le met ensuite à la bonne taille (en mètres) et à sa place. Presque tout est fait de formes
// simples ; seuls les deux dinosaures animés viennent de fichiers embarqués (voir Dinosaurs.swift).

final class Exhibit {
    let node = SCNNode()
    /// La couleur de la lumière que l'objet répand autour de lui : les néons de la pièce la reprennent.
    var accent = UIColor(hex: 0x7AD7FF)
    /// Appelé à chaque image avec le temps écoulé depuis que l'objet est exposé, en secondes. Ne dépend que du
    /// temps : deux exemplaires du même objet (le vrai et son reflet) bougent donc exactement ensemble.
    var animate: ((Float) -> Void)?
    /// La taille réelle de l'objet au carré. Une lampe éclaire en raison inverse du carré de la distance : dans une
    /// scène de quelques centimètres, il lui faut des milliers de fois moins de puissance que dans une pièce.
    var gain: Float = 0.0025
    /// Vrai : l'objet ne tourne pas sur lui-même (la grille de réglage, la scène de test).
    var still = false
    /// Jusqu'où l'objet s'avance vers le spectateur depuis son origine, en hauteurs d'objet.
    var reach: Float = 0.5
    /// Vrai : l'objet ne fait aucun bruit. Un reflet se tait toujours : seul le vrai objet se fait entendre.
    var silent = false
    /// Le rayon du socle qu'il lui faut, en hauteurs d'objet. Le reflet vit sous le dessus du socle : un objet
    /// plus large que son socle laisserait dépasser son reflet sur les côtés.
    var spread: Float = Exhibit.footprint
    /// Le rayon du socle ordinaire.
    static let footprint: Float = 0.52

    /// Règle une lampe de l'objet. `unit` : sa puissance si l'objet mesurait un mètre de haut.
    func power(_ light: SCNLight, _ unit: Float) {
        light.intensity = CGFloat(unit * gain)
    }

    /// Le reflet dans le sol : le même objet, sans lumière, sans ombre et sans bruit.
    func asReflection() -> Exhibit {
        silent = true
        node.enumerateHierarchy { child, _ in
            child.light = nil
            child.castsShadow = false
        }
        node.castsShadow = false
        return self
    }
}

struct ExhibitInfo: Identifiable, Equatable {
    let id: String
    let symbol: String
    let name: String
}

enum Gallery {
    static let imported = "model"
    static let grid = "grid"

    static var all: [ExhibitInfo] {
        [
            ExhibitInfo(id: "planet", symbol: "moon.stars.fill", name: T("Planète", "Planet")),
            ExhibitInfo(id: "trex", symbol: "pawprint.fill", name: T("T-Rex", "T-Rex")),
            ExhibitInfo(id: "diplodocus", symbol: "lizard.fill", name: T("Diplodocus", "Diplodocus")),
            ExhibitInfo(id: "gyro", symbol: "gyroscope", name: T("Astrolabe", "Astrolabe")),
            ExhibitInfo(id: "lighthouse", symbol: "light.beacon.max.fill", name: T("Phare", "Lighthouse")),
            ExhibitInfo(id: "crystal", symbol: "diamond.fill", name: T("Cristaux", "Crystals")),
            ExhibitInfo(id: "rocket", symbol: "airplane.departure", name: T("Fusée", "Rocket")),
            ExhibitInfo(id: "bonsai", symbol: "tree.fill", name: T("Bonsaï", "Bonsai")),
            ExhibitInfo(id: DepthScene.id, symbol: "cube.transparent", name: T("Scène test", "Test scene")),
        ]
    }

    /// Où est rangé le modèle 3D choisi par le spectateur.
    static var modelURL: URL { ModelLoader.url }

    static var hasModel: Bool { ModelLoader.exists }

    static func build(_ id: String) -> Exhibit {
        switch id {
        case "gyro": return gyro()
        case "lighthouse": return lighthouse()
        case "crystal": return crystal()
        case "rocket": return rocket()
        case "bonsai": return bonsai()
        case "trex", "diplodocus": return Dinosaur.exhibit(id) ?? planet()
        case grid: return testGrid()
        case DepthScene.id: return DepthScene.build()
        case imported: return model() ?? planet()
        default: return planet()
        }
    }

    // MARK: Planète

    private static func planet() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xFFB36B)
        let float = SCNNode()
        e.node.addChildNode(float)
        let tilt = SCNNode()
        tilt.eulerAngles = SCNVector3(0.32, 0, 0.22)
        float.addChildNode(tilt)

        let globe = SCNSphere(radius: 0.24)
        globe.segmentCount = 72
        let skin = Mat.solid(0xFFFFFF, rough: 0.62)
        skin.diffuse.contents = Tex.bands([0xE8C28A, 0xD9A066, 0xF2DDB0, 0xC98850, 0xEFD0A0, 0xB9744A], seed: 11)
        let body = part(globe, skin, in: tilt)

        // Les anneaux : trois couronnes plates, un peu transparentes.
        for (inner, outer, hex, alpha) in [(0.30, 0.345, 0x9A8A70, 0.9), (0.355, 0.42, 0xB8A888, 0.8), (0.43, 0.47, 0x7D6F5A, 0.6)] as [(Double, Double, UInt32, Double)] {
            let ring = SCNTube(innerRadius: inner, outerRadius: outer, height: 0.003)
            ring.radialSegmentCount = 96
            let m = Mat.solid(hex, rough: 1)
            m.transparency = alpha
            m.isDoubleSided = true
            part(ring, m, in: tilt)
        }

        // Deux lunes : elles passent devant puis derrière la planète, c'est ce qui donne le plus de relief.
        let moonA = part(SCNSphere(radius: 0.042), Mat.solid(0xCFD3DA, rough: 0.9), in: float)
        let moonB = part(SCNSphere(radius: 0.028), Mat.solid(0x9FC4E8, rough: 0.7, glow: 0x3A6FA8, glowPower: 0.4), in: float)

        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = e.accent
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = SIMD3<Float>(0, 0, 0)
        tilt.addChildNode(lampNode)

        e.animate = { [unowned e] t in
            e.power(lamp, 22)
            float.simdPosition = SIMD3<Float>(0, 0.56 + 0.018 * sin(t * 0.8), 0)
            body.eulerAngles.y = t * 0.35
            let a = t * 0.9, b = t * 0.55 + 2
            moonA.simdPosition = SIMD3<Float>(cos(a) * 0.40, sin(a) * 0.10, sin(a) * 0.40)
            moonB.simdPosition = SIMD3<Float>(cos(b) * 0.36, 0.2 * cos(b) + 0.05, -sin(b) * 0.36)
        }
        return e
    }

    // MARK: Astrolabe

    private static func gyro() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0x6FE3FF)
        let dark = Mat.solid(0x1B1E24, rough: 0.35, metal: 1)
        part(SCNCylinder(radius: 0.2, height: 0.035), dark, at: SIMD3<Float>(0, 0.0175, 0), in: e.node)
        part(SCNCylinder(radius: 0.06, height: 0.03), dark, at: SIMD3<Float>(0, 0.05, 0), in: e.node)
        part(SCNCylinder(radius: 0.016, height: 0.15), Mat.solid(0xC9D1DC, rough: 0.25, metal: 1), at: SIMD3<Float>(0, 0.125, 0), in: e.node)

        let core = SCNNode()
        core.simdPosition = SIMD3<Float>(0, 0.585, 0)
        e.node.addChildNode(core)
        func ring(_ radius: CGFloat, _ hex: UInt32, in parent: SCNNode) -> SCNNode {
            let torus = SCNTorus(ringRadius: radius, pipeRadius: 0.015)
            torus.ringSegmentCount = 96
            torus.pipeSegmentCount = 24
            return part(torus, Mat.solid(hex, rough: 0.2, metal: 1), in: parent)
        }
        let outer = ring(0.36, 0xE8B04A, in: core)
        let middle = ring(0.29, 0xC9D1DC, in: outer)
        let inner = ring(0.22, 0xD9825B, in: middle)

        let orb = SCNSphere(radius: 0.075)
        orb.segmentCount = 48
        let heart = part(orb, Mat.glow(e.accent, power: 3), in: core)
        heart.castsShadow = false
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = e.accent
        heart.light = lamp

        e.animate = { [unowned e] t in
            outer.eulerAngles = SCNVector3(t * 0.55 + 1.2, 0, 0.3)
            middle.eulerAngles = SCNVector3(0, 0, t * 0.85)
            inner.eulerAngles = SCNVector3(t * 1.25, 0, 0.6)
            e.power(lamp, 70 + 14 * sin(t * 2.1))
        }
        return e
    }

    // MARK: Phare

    private static func lighthouse() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xFFD88A)
        let rock = Mat.solid(0x3A3F47, rough: 0.95)
        for (x, z, r) in [(0.0, 0.0, 0.24), (0.14, 0.06, 0.15), (-0.13, -0.05, 0.16), (-0.02, 0.15, 0.12)] as [(Float, Float, CGFloat)] {
            let lump = SCNSphere(radius: r)
            lump.segmentCount = 24
            let n = part(lump, rock, at: SIMD3<Float>(x, 0.03, z), in: e.node)
            n.scale = SCNVector3(1, 0.42, 1)
        }
        let tower = SCNCone(topRadius: 0.072, bottomRadius: 0.118, height: 0.56)
        tower.radialSegmentCount = 48
        let paint = Mat.solid(0xFFFFFF, rough: 0.55)
        paint.diffuse.contents = Tex.stripes(0xF4F1EA, 0xD6453D, count: 5)
        part(tower, paint, at: SIMD3<Float>(0, 0.38, 0), in: e.node)
        part(SCNCylinder(radius: 0.105, height: 0.02), Mat.solid(0x23262B, rough: 0.5, metal: 0.6), at: SIMD3<Float>(0, 0.67, 0), in: e.node)
        let lantern = part(SCNCylinder(radius: 0.058, height: 0.09), Mat.glow(e.accent, power: 3.5), at: SIMD3<Float>(0, 0.725, 0), in: e.node)
        lantern.castsShadow = false
        part(SCNCone(topRadius: 0, bottomRadius: 0.088, height: 0.09), Mat.solid(0xD6453D, rough: 0.45), at: SIMD3<Float>(0, 0.815, 0), in: e.node)
        part(SCNSphere(radius: 0.013), Mat.solid(0xE8B04A, rough: 0.2, metal: 1), at: SIMD3<Float>(0, 0.868, 0), in: e.node)

        // Le faisceau tourne : sa lumière balaie les murs et le sol.
        let pivot = SCNNode()
        pivot.simdPosition = SIMD3<Float>(0, 0.725, 0)
        e.node.addChildNode(pivot)
        let haze = SCNMaterial()
        haze.lightingModel = .constant
        haze.diffuse.contents = e.accent
        haze.transparency = 0.09
        haze.blendMode = .add
        haze.isDoubleSided = true
        haze.writesToDepthBuffer = false
        for side: Float in [1, -1] {
            let beam = SCNCone(topRadius: 0.1, bottomRadius: 0.012, height: 0.4)
            beam.radialSegmentCount = 32
            let n = part(beam, haze, at: SIMD3<Float>(side * 0.255, 0, 0), in: pivot)
            n.eulerAngles.z = -side * Float.pi / 2
            n.castsShadow = false
        }
        let beamLight = SCNLight()
        beamLight.type = .spot
        beamLight.color = e.accent
        beamLight.spotInnerAngle = 8
        beamLight.spotOuterAngle = 30
        let beamNode = SCNNode()
        beamNode.light = beamLight
        beamNode.eulerAngles.y = -Float.pi / 2
        pivot.addChildNode(beamNode)
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = e.accent
        lantern.light = lamp

        e.animate = { [unowned e] t in
            pivot.eulerAngles.y = t * 0.9
            e.power(beamLight, 60)
            e.power(lamp, 6)
        }
        return e
    }

    // MARK: Cristaux

    private static func crystal() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xA98BFF)
        let base = SCNSphere(radius: 0.25)
        base.segmentCount = 32
        let rock = part(base, Mat.solid(0x25232C, rough: 0.9), at: SIMD3<Float>(0, 0.02, 0), in: e.node)
        rock.scale = SCNVector3(1, 0.22, 1)

        // (x, z, hauteur, largeur, penché vers l'avant, penché de côté)
        let shards: [(Float, Float, Float, Float, Float, Float)] = [
            (0, 0, 0.80, 0.12, 0.05, -0.04), (0.13, 0.04, 0.52, 0.085, 0.10, -0.45), (-0.14, 0.02, 0.58, 0.09, -0.05, 0.40),
            (0.03, 0.14, 0.40, 0.07, 0.50, 0.05), (-0.05, -0.13, 0.47, 0.075, -0.45, -0.10), (0.17, -0.10, 0.30, 0.055, -0.30, -0.60),
            (-0.17, 0.12, 0.28, 0.055, 0.40, 0.55),
        ]
        var skins: [SCNMaterial] = []
        for (i, s) in shards.enumerated() {
            let m = Mat.solid(i % 2 == 0 ? 0x6B4CE6 : 0x4C7BE6, rough: 0.12, glow: i % 2 == 0 ? 0x9B7BFF : 0x6FA8FF, glowPower: 0.9)
            m.transparency = 0.93
            skins.append(m)
            let shard = SCNNode()
            shard.simdPosition = SIMD3<Float>(s.0, 0.035, s.1)
            shard.eulerAngles = SCNVector3(s.4, Float(i) * 0.7, s.5)
            e.node.addChildNode(shard)
            let h = CGFloat(s.2), w = CGFloat(s.3)
            part(SCNBox(width: w, height: h * 0.8, length: w, chamferRadius: 0), m, at: SIMD3<Float>(0, s.2 * 0.4, 0), in: shard)
            part(SCNPyramid(width: w, height: h * 0.2, length: w), m, at: SIMD3<Float>(0, s.2 * 0.8, 0), in: shard)
        }
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = e.accent
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = SIMD3<Float>(0, 0.3, 0.42)
        e.node.addChildNode(lampNode)

        e.animate = { [unowned e] t in
            for (i, m) in skins.enumerated() {
                m.emission.intensity = CGFloat(0.8 + 0.45 * sin(t * 1.3 + Float(i) * 0.9))
            }
            e.power(lamp, 45 + 14 * sin(t * 1.3))
        }
        return e
    }

    // MARK: Fusée

    private static func rocket() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xFF9A4D)
        let hover = SCNNode()
        e.node.addChildNode(hover)
        let white = Mat.solid(0xF2F4F7, rough: 0.28, metal: 0.1)
        let red = Mat.solid(0xE5484D, rough: 0.35)
        let steel = Mat.solid(0xAEB6C2, rough: 0.25, metal: 1)

        let hull = SCNCylinder(radius: 0.1, height: 0.42)
        hull.radialSegmentCount = 48
        part(hull, white, at: SIMD3<Float>(0, 0.30, 0), in: hover)
        let nose = SCNCone(topRadius: 0.012, bottomRadius: 0.1, height: 0.2)
        nose.radialSegmentCount = 48
        part(nose, red, at: SIMD3<Float>(0, 0.61, 0), in: hover)
        part(SCNSphere(radius: 0.014), steel, at: SIMD3<Float>(0, 0.712, 0), in: hover)
        let band = SCNCylinder(radius: 0.102, height: 0.035)
        band.radialSegmentCount = 48
        part(band, red, at: SIMD3<Float>(0, 0.45, 0), in: hover)

        let rim = part(SCNTorus(ringRadius: 0.036, pipeRadius: 0.008), steel, at: SIMD3<Float>(0, 0.35, 0.098), in: hover)
        rim.eulerAngles.x = Float.pi / 2
        part(SCNSphere(radius: 0.031), Mat.solid(0x18324A, rough: 0.05, glow: 0x7AD7FF, glowPower: 0.7), at: SIMD3<Float>(0, 0.35, 0.082), in: hover)

        for k in 0..<3 {
            let a = Float(k) * 2 * Float.pi / 3 + 0.5
            let fin = part(SCNBox(width: 0.012, height: 0.17, length: 0.13, chamferRadius: 0.004), red,
                           at: SIMD3<Float>(sin(a) * 0.135, 0.15, cos(a) * 0.135), in: hover)
            fin.eulerAngles = SCNVector3(0, a, 0)
        }
        part(SCNCone(topRadius: 0.05, bottomRadius: 0.075, height: 0.06), Mat.solid(0x2A2D33, rough: 0.4, metal: 1), at: SIMD3<Float>(0, 0.06, 0), in: hover)

        let flame = SCNNode()
        flame.simdPosition = SIMD3<Float>(0, 0.035, 0)
        hover.addChildNode(flame)
        let outer = part(SCNCone(topRadius: 0.055, bottomRadius: 0, height: 0.2), Mat.glow(UIColor(hex: 0xFF7A2E), power: 2.6), at: SIMD3<Float>(0, -0.1, 0), in: flame)
        let inner = part(SCNCone(topRadius: 0.03, bottomRadius: 0, height: 0.12), Mat.glow(UIColor(hex: 0xFFF0B0), power: 4), at: SIMD3<Float>(0, -0.06, 0), in: flame)
        outer.castsShadow = false
        inner.castsShadow = false
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = e.accent
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = SIMD3<Float>(0, -0.08, 0)
        flame.addChildNode(lampNode)

        e.animate = { [unowned e] t in
            hover.simdPosition = SIMD3<Float>(0, 0.21 + 0.022 * sin(t * 1.4), 0)
            hover.eulerAngles = SCNVector3(0.025 * sin(t * 0.9), 0, 0.03 * cos(t * 1.1))
            let flicker = 1 + 0.16 * sin(t * 23) + 0.1 * sin(t * 37 + 1)
            flame.scale = SCNVector3(1, flicker, 1)
            e.power(lamp, 26 * flicker)
        }
        return e
    }

    // MARK: Bonsaï

    private static func bonsai() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xC8F0A0)
        let glaze = Mat.solid(0x2F4858, rough: 0.22)
        let pot = SCNCone(topRadius: 0.2, bottomRadius: 0.15, height: 0.11)
        pot.radialSegmentCount = 48
        part(pot, glaze, at: SIMD3<Float>(0, 0.055, 0), in: e.node)
        let lip = SCNTorus(ringRadius: 0.2, pipeRadius: 0.012)
        lip.ringSegmentCount = 64
        part(lip, glaze, at: SIMD3<Float>(0, 0.11, 0), in: e.node)
        part(SCNCylinder(radius: 0.19, height: 0.01), Mat.solid(0x2B2019, rough: 1), at: SIMD3<Float>(0, 0.108, 0), in: e.node)

        let bark = Mat.solid(0x5B4030, rough: 0.9)
        func spine(_ s: Float) -> SIMD3<Float> {
            SIMD3<Float>(0.1 * sin(s * 2.6) * (1 - 0.3 * s) - 0.02, 0.11 + 0.5 * s, 0.05 * sin(s * 4 + 1))
        }
        func girth(_ s: Float) -> Float { 0.042 * (1 - 0.65 * s) }
        let steps = 9
        for i in 0..<steps {
            let s0 = Float(i) / Float(steps), s1 = Float(i + 1) / Float(steps)
            limb(from: spine(s0), to: spine(s1), r0: girth(s0), r1: girth(s1), bark, in: e.node)
        }
        let tips = [spine(1) + SIMD3<Float>(0, 0.03, 0), SIMD3<Float>(0.22, 0.47, 0.06), SIMD3<Float>(-0.2, 0.6, -0.05)]
        limb(from: spine(0.42), to: tips[1] - SIMD3<Float>(0, 0.03, 0), r0: 0.02, r1: 0.008, bark, in: e.node)
        limb(from: spine(0.68), to: tips[2] - SIMD3<Float>(0, 0.03, 0), r0: 0.016, r1: 0.007, bark, in: e.node)

        // Le feuillage : des coussins faits de quelques boules aplaties.
        let greens: [UInt32] = [0x4E9A51, 0x3F8346, 0x6DB56B]
        var pads: [SCNNode] = []
        var rng = Dice(seed: 5)
        for (k, tip) in tips.enumerated() {
            let pad = SCNNode()
            pad.simdPosition = tip
            e.node.addChildNode(pad)
            pads.append(pad)
            let count = k == 0 ? 7 : 5
            for j in 0..<count {
                let r = 0.06 + rng.unit() * 0.035
                let leaf = SCNSphere(radius: CGFloat(r))
                leaf.segmentCount = 20
                let a = Float(j) / Float(count) * 2 * Float.pi
                let spread: Float = j == 0 ? 0 : 0.085
                let n = part(leaf, Mat.solid(greens[(j + k) % 3], rough: 0.85),
                             at: SIMD3<Float>(cos(a) * spread, rng.unit() * 0.03, sin(a) * spread), in: pad)
                n.scale = SCNVector3(1, 0.62, 1)
            }
        }

        // Des lucioles tournent autour de l'arbre.
        var flies: [SCNNode] = []
        for _ in 0..<5 {
            let fly = part(SCNSphere(radius: 0.008), Mat.glow(e.accent, power: 4), in: e.node)
            fly.castsShadow = false
            flies.append(fly)
        }
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = e.accent
        flies[0].light = lamp

        e.animate = { [unowned e] t in
            e.power(lamp, 14)
            for (k, pad) in pads.enumerated() {
                pad.eulerAngles = SCNVector3(0.03 * sin(t * 0.7 + Float(k)), 0, 0.035 * sin(t * 0.9 + Float(k) * 2))
            }
            for (k, fly) in flies.enumerated() {
                let f = Float(k)
                let a = t * (0.5 + 0.13 * f) + f * 1.3
                fly.simdPosition = SIMD3<Float>(cos(a) * (0.26 + 0.03 * f), 0.4 + 0.18 * sin(t * 0.6 + f * 2), sin(a) * (0.26 + 0.03 * f))
            }
        }
        return e
    }

    // MARK: Grille de réglage

    /// Un cube en fil de fer, un mât vertical et deux rails qui filent du spectateur vers le fond. Si l'angle du pli
    /// est mal réglé, les rails ont l'air cassés au niveau du pli ; si le regard est mal placé, le mât penche.
    private static func testGrid() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0x6FE3FF)
        let wire = Mat.glow(e.accent, power: 1.6)
        let hot = Mat.glow(UIColor(hex: 0xFFD27A), power: 1.8)
        let t: CGFloat = 0.012, side: Float = 0.5, h = side / 2
        for a in [-h, h] {
            for b in [-h, h] {
                part(SCNBox(width: CGFloat(side), height: t, length: t, chamferRadius: 0), wire, at: SIMD3<Float>(0, h + a, b), in: e.node)
                part(SCNBox(width: t, height: CGFloat(side), length: t, chamferRadius: 0), wire, at: SIMD3<Float>(a, h, b), in: e.node)
                part(SCNBox(width: t, height: t, length: CGFloat(side), chamferRadius: 0), wire, at: SIMD3<Float>(a, h + b, 0), in: e.node)
            }
        }
        part(SCNCylinder(radius: 0.009, height: 1), hot, at: SIMD3<Float>(0, 0.5, 0), in: e.node)
        for x in [-0.36, 0.36] as [Float] {
            part(SCNBox(width: 0.008, height: 0.004, length: 2.6, chamferRadius: 0), hot, at: SIMD3<Float>(x, 0.002, -0.8), in: e.node)
        }
        e.node.enumerateHierarchy { child, _ in child.castsShadow = false }
        e.still = true
        return e
    }

    // MARK: Le modèle du spectateur

    /// Un fichier USDZ choisi par le spectateur, ramené à la taille des autres objets et posé au centre.
    private static func model() -> Exhibit? {
        guard let holder = ModelLoader.load() else { return nil }
        let e = Exhibit()
        e.accent = UIColor(hex: 0xFFFFFF)
        e.node.addChildNode(holder)
        let lamp = SCNLight()
        lamp.type = .omni
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = SIMD3<Float>(0.2, 0.9, 0.5)
        e.node.addChildNode(lampNode)
        e.animate = { [unowned e] _ in e.power(lamp, 350) }
        return e
    }
}

// MARK: - Les briques

@discardableResult
func part(_ geometry: SCNGeometry, _ material: SCNMaterial, at position: SIMD3<Float> = SIMD3<Float>(0, 0, 0), in parent: SCNNode) -> SCNNode {
    geometry.materials = [material]
    let node = SCNNode(geometry: geometry)
    node.simdPosition = position
    parent.addChildNode(node)
    return node
}

/// Une branche : un tronc de cône tendu d'un point à un autre, avec une boule à chaque bout pour arrondir les coudes.
func limb(from a: SIMD3<Float>, to b: SIMD3<Float>, r0: Float, r1: Float, _ material: SCNMaterial, in parent: SCNNode) {
    let d = b - a
    let length = simd_length(d)
    guard length > 0.0001 else { return }
    let cone = SCNCone(topRadius: CGFloat(r1), bottomRadius: CGFloat(r0), height: CGFloat(length))
    cone.radialSegmentCount = 20
    let node = part(cone, material, at: (a + b) / 2, in: parent)
    node.simdOrientation = simd_quatf(from: SIMD3<Float>(0, 1, 0), to: d / length)
    let knot = SCNSphere(radius: CGFloat(r1))
    knot.segmentCount = 16
    part(knot, material, at: b, in: parent)
}

/// Des nombres au hasard, toujours les mêmes pour une même graine : le reflet d'un objet lui ressemble trait pour trait.
struct Dice {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 6364136223846793005 &+ 1442695040888963407 }

    mutating func next() -> UInt64 {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return state >> 33
    }

    /// Entre 0 et 1.
    mutating func unit() -> Float { Float(next() % 10000) / 10000 }
}

enum Mat {
    /// Une matière ordinaire. `rough` : de 0 (miroir) à 1 (mat). `metal` : 1 pour un métal.
    static func solid(_ hex: UInt32, rough: Double = 0.5, metal: Double = 0, glow: UInt32? = nil, glowPower: CGFloat = 1) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: hex)
        m.roughness.contents = NSNumber(value: rough)
        m.metalness.contents = NSNumber(value: metal)
        if let glow {
            m.emission.contents = UIColor(hex: glow)
            m.emission.intensity = glowPower
        }
        return m
    }

    /// Une matière qui éclaire : un néon, une flamme. Au-dessus de 1, elle bave un peu autour d'elle (halo).
    static func glow(_ color: UIColor, power: CGFloat = 2.5) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor.black
        m.roughness.contents = NSNumber(value: 1.0)
        m.emission.contents = color
        m.emission.intensity = power
        return m
    }

    /// Du noir pur : sur un écran OLED, des points éteints.
    static var black: SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = UIColor.black
        return m
    }
}

enum Tex {
    private static func draw(_ width: CGFloat, _ height: CGFloat, _ body: (CGContext, CGSize) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = CGSize(width: width, height: height)
        return UIGraphicsImageRenderer(size: size, format: format).image { body($0.cgContext, size) }
    }

    private static func fill(_ c: CGContext, _ hex: UInt32, _ alpha: CGFloat = 1) {
        c.setFillColor(UIColor(hex: hex, alpha: alpha).cgColor)
    }

    /// Des bandes de nuages pour une planète géante.
    static func bands(_ colors: [UInt32], seed: UInt64) -> UIImage {
        draw(512, 256) { c, size in
            var dice = Dice(seed: seed)
            var y: CGFloat = 0
            while y < size.height {
                let h = CGFloat(5 + dice.next() % 22)
                fill(c, colors[Int(dice.next() % UInt64(colors.count))])
                c.fill(CGRect(x: 0, y: y, width: size.width, height: h))
                y += h
            }
            for _ in 0..<40 {
                fill(c, colors[Int(dice.next() % UInt64(colors.count))], 0.35)
                let w = CGFloat(30 + dice.next() % 90), h = CGFloat(3 + dice.next() % 7)
                c.fillEllipse(in: CGRect(x: CGFloat(dice.next() % 512), y: CGFloat(dice.next() % 256), width: w, height: h))
            }
            fill(c, 0xB5523A, 0.8)
            c.fillEllipse(in: CGRect(x: 300, y: 150, width: 46, height: 22))
        }
    }

    /// Des bandes horizontales de deux couleurs (la tour d'un phare).
    static func stripes(_ a: UInt32, _ b: UInt32, count: Int) -> UIImage {
        draw(8, 256) { c, size in
            let h = size.height / CGFloat(count)
            for i in 0..<count {
                fill(c, i % 2 == 0 ? a : b)
                c.fill(CGRect(x: 0, y: CGFloat(i) * h, width: size.width, height: h + 1))
            }
        }
    }

    /// Un carreau du sol : un centimètre de côté dans la scène, avec un trait fin sur deux bords.
    static let tile: UIImage = draw(128, 128) { c, size in
        fill(c, 0x1B2029)
        c.fill(CGRect(origin: .zero, size: size))
        fill(c, 0x3D4A5C)
        c.fill(CGRect(x: 0, y: 0, width: size.width, height: 3))
        c.fill(CGRect(x: 0, y: 0, width: 3, height: size.height))
    }

    /// Un point du semis posé sur les deux moitiés de l'écran plié : un disque clair au milieu d'un carreau noir.
    static let dot: UIImage = draw(128, 128) { c, size in
        fill(c, 0x000000)
        c.fill(CGRect(origin: .zero, size: size))
        fill(c, 0x9FB2FF)
        let r = size.width * 0.125
        c.fillEllipse(in: CGRect(x: size.width / 2 - r, y: size.height / 2 - r, width: 2 * r, height: 2 * r))
    }

    /// Une graduation du demi-cercle qui sert à tourner l'objet, large de 30° : un grand trait au milieu, un
    /// trait moyen tous les 10°, un trait fin tous les 5°, sur un gris clair. Les deux bords sont unis.
    static let dial: UIImage = draw(384, 96) { c, size in
        fill(c, 0xB4B9C4)
        c.fill(CGRect(origin: .zero, size: size))
        fill(c, 0xFFFFFF)
        func tick(_ place: CGFloat, _ width: CGFloat, _ length: CGFloat) {
            c.fill(CGRect(x: size.width * place - width / 2, y: size.height * (1 - length) / 2, width: width, height: size.height * length))
        }
        tick(0.5, 7, 0.56)
        for place in [1.0 / 6, 5.0 / 6] as [CGFloat] { tick(place, 5, 0.34) }
        // Le trait fin à 15° du grand est à cheval sur le bord de l'image : une moitié de chaque côté.
        for place in [0, 1.0 / 3, 2.0 / 3, 1] as [CGFloat] { tick(place, 3, 0.18) }
    }

    /// Ce qui se reflète dans les objets brillants : un studio sombre avec quelques panneaux lumineux.
    static let studio: UIImage = draw(512, 256) { c, size in
        let space = CGColorSpaceCreateDeviceRGB()
        let colors = [UIColor(hex: 0x1A2230).cgColor, UIColor(hex: 0x07090D).cgColor, UIColor(hex: 0x020203).cgColor] as CFArray
        if let sky = CGGradient(colorsSpace: space, colors: colors, locations: [0, 0.55, 1]) {
            c.drawLinearGradient(sky, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
        func panel(_ rect: CGRect, _ hex: UInt32, _ alpha: CGFloat) {
            for k in 0..<6 {
                fill(c, hex, alpha / 6)
                c.fillEllipse(in: rect.insetBy(dx: -CGFloat(k) * 5, dy: -CGFloat(k) * 4))
            }
        }
        panel(CGRect(x: 60, y: 30, width: 110, height: 44), 0xFFFFFF, 0.9)
        panel(CGRect(x: 330, y: 50, width: 70, height: 60), 0xCFE4FF, 0.7)
        panel(CGRect(x: 220, y: 8, width: 60, height: 18), 0xFFE9C8, 0.8)
        panel(CGRect(x: 440, y: 110, width: 40, height: 26), 0x9FB8FF, 0.35)
    }
}

enum Shape {
    /// Un rectangle (ou un quadrilatère plat) tendu entre quatre coins, donnés dans le sens inverse des aiguilles
    /// d'une montre quand on le regarde de face. La texture s'y répète `tiles` fois par mètre.
    static func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, tiles: Float = 100) -> SCNGeometry {
        let n = simd_normalize(simd_cross(b - a, d - a))
        let u = simd_normalize(b - a), v = simd_cross(n, u)
        let corners = [a, b, c, d]
        let vertices = SCNGeometrySource(vertices: corners.map { SCNVector3($0.x, $0.y, $0.z) })
        let normals = SCNGeometrySource(normals: [SCNVector3](repeating: SCNVector3(n.x, n.y, n.z), count: 4))
        let coords = SCNGeometrySource(textureCoordinates: corners.map {
            CGPoint(x: CGFloat(simd_dot($0 - a, u) * tiles), y: CGFloat(simd_dot($0 - a, v) * tiles))
        })
        let indices: [UInt16] = [0, 1, 2, 0, 2, 3]
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: [vertices, normals, coords], elements: [element])
    }

    /// Une bande plate posée sur le sol (y = 0), en arc de cercle autour du point de l'axe z situé à `depth` :
    /// de `-sweep` à `sweep` radians de part et d'autre de cet axe, les deux bouts arrondis. La texture se
    /// répète tous les `step` radians le long de la bande ; en travers, elle va de 0 (bord intérieur) à 1 (bord
    /// extérieur). Les bouts arrondis sont pris sur le bord de la texture.
    static func arc(radius: Float, band: Float, sweep: Float, depth: Float, step: Float, segments: Int = 96) -> SCNGeometry {
        var points: [SCNVector3] = [], coords: [CGPoint] = [], indices: [UInt16] = []
        func add(_ x: Float, _ z: Float, _ u: Float, _ v: Float) -> UInt16 {
            points.append(SCNVector3(x, 0, depth + z))
            coords.append(CGPoint(x: CGFloat(u), y: CGFloat(v)))
            return UInt16(points.count - 1)
        }
        let count = max(2, segments)
        for i in 0...count {
            let angle = -sweep + 2 * sweep * Float(i) / Float(count)
            let inner = add((radius - band / 2) * sin(angle), (radius - band / 2) * cos(angle), angle / step, 0)
            let outer = add((radius + band / 2) * sin(angle), (radius + band / 2) * cos(angle), angle / step, 1)
            if i > 0 { indices += [inner - 2, outer - 2, outer, inner - 2, outer, inner] }
        }
        // Les bouts : un demi-disque au-delà de chaque extrémité, du bord intérieur au bord extérieur.
        let fan = 12
        for end in [-1, 1] as [Float] {
            let angle = end * sweep
            let cx = radius * sin(angle), cz = radius * cos(angle)
            let centre = add(cx, cz, angle / step, 0)
            var last: UInt16?
            for j in 0...fan {
                let phi = Float.pi * Float(j) / Float(fan)
                let dx = -cos(phi) * sin(angle) + sin(phi) * end * cos(angle)
                let dz = -cos(phi) * cos(angle) - sin(phi) * end * sin(angle)
                let rim = add(cx + dx * band / 2, cz + dz * band / 2, angle / step, 0)
                if let last { indices += [centre, last, rim] }
                last = rim
            }
        }
        let normals = [SCNVector3](repeating: SCNVector3(0, 1, 0), count: points.count)
        return SCNGeometry(sources: [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: normals),
                                     SCNGeometrySource(textureCoordinates: coords)],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }
}
