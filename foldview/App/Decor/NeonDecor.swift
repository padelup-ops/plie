import Projection
import SceneKit
import UIKit
import simd

/// Le néon rétro : un damier laqué aux joints lumineux, des murs violet sombre, des tubes roses, cyan et violets le
/// long des arêtes, une frise de néons au pied du mur du fond (un triangle, un soleil rayé, un éclair), un palmier de
/// néon contre le mur gauche, un cube lumineux qui tourne dans un coin, une petite pyramide. Années 80, saturé.
///
/// Les tubes d'une même couleur partagent une matière et sont fondus en un seul nœud : quatre couleurs, quatre nœuds.
/// Ils respirent très légèrement dans `update`, sans rien allouer (on ne touche qu'à l'intensité de leur émission).
final class NeonDecor: Decor {
    let node = SCNNode()

    /// Les matières des tubes, dans l'ordre de `palette`.
    private var tubes: [SCNMaterial] = []
    /// Les lampes des néons (la frise, le palmier, le cube) et leur force à pleine puissance.
    private var lamps: [SCNNode] = []
    private var lampPower: [Float] = []
    private var lampLevel: Float = 0.7
    /// Le sol : ses joints lumineux sont dans son image d'émission.
    private var floorGlow: SCNMaterial?
    private var cube: SCNNode?
    private var cubeHome = Vec3(0, 0, 0)
    private var cubeBob: Float = 0
    private var light = RoomLight()

    /// Rose, cyan, or, violet.
    private static let palette: [SIMD3<Float>] = [SIMD3<Float>(1.0, 0.16, 0.58), SIMD3<Float>(0.12, 0.88, 1.0),
                                                  SIMD3<Float>(1.0, 0.8, 0.22), SIMD3<Float>(0.6, 0.34, 1.0)]
    private static let pink: Int = 0, cyan: Int = 1, gold: Int = 2, violet: Int = 3

    // Les images sont dessinées une fois pour toutes.
    private static let checkerImage = NeonDecor.drawChecker()
    private static let jointsImage = NeonDecor.drawJoints()
    private static let wallImage = NeonDecor.drawWall()
    private static let cubeImage = NeonDecor.drawCubeFace()

    // MARK: Construire

    func layout(_ anchors: RoomAnchors) {
        node.childNodes.forEach { $0.removeFromParentNode() }
        tubes = []
        lamps = []
        lampPower = []
        cube = nil
        let b = anchors.box
        guard b.width > 0.005, b.depth > 0.005, b.height > 0.005 else { return }
        // La taille de référence : tout est proportionné au petit côté de la pièce.
        let u: Float = anchors.unit
        let visible: Float = anchors.backWallVisible
        let x0: Float = b.minX, x1: Float = b.maxX, y0: Float = b.floorY, z0: Float = b.frontZ, z1: Float = b.backZ

        // Le sol : un damier laqué (les lampes des néons s'y reflètent) dont les joints luisent d'eux-mêmes.
        let tiles = Paint.image(NeonDecor.checkerImage, tile: true)
        tiles.lightingModel = .blinn
        tiles.specular.contents = UIColor(white: 0.6, alpha: 1)
        tiles.shininess = 70
        tiles.emission.contents = NeonDecor.jointsImage
        tiles.emission.wrapS = .repeat
        tiles.emission.wrapT = .repeat
        tiles.emission.mipFilter = .linear
        tiles.emission.maxAnisotropy = 16
        let wall = Paint.image(NeonDecor.wallImage, tile: true)
        // Une image de damier (deux carreaux sur deux) couvre 0,36 unité.
        let shell = Build.shell(anchors, floor: tiles, back: wall, sides: wall, tile: u * 0.36)
        node.addChildNode(shell)
        // `Build.shell` copie les matières : on reprend celle du sol (son premier pan) pour doser ses joints.
        floorGlow = shell.childNodes.first?.geometry?.firstMaterial

        // Une matière et un groupe par couleur de néon
        var neon: [SCNMaterial] = []
        var groups: [SCNNode] = []
        for rgb in NeonDecor.palette {
            neon.append(Paint.glow(NeonDecor.color(rgb, 0.5)))
            groups.append(SCNNode())
        }
        tubes = neon
        let pink: Int = NeonDecor.pink, cyan: Int = NeonDecor.cyan, gold: Int = NeonDecor.gold, violet: Int = NeonDecor.violet
        let r: Float = u * 0.009
        let dark = Paint.matte(UIColor(hex: 0x0D0818))

        // Les tubes le long des arêtes : rose au pied du mur du fond, cyan au pied des murs de côté, violet dans les angles
        let edge: Float = r * 1.3
        NeonDecor.strand([Vec3(x0 + edge, y0 + edge, z1 + edge), Vec3(x1 - edge, y0 + edge, z1 + edge)], radius: r,
                         material: neon[pink], into: groups[pink])
        for x in [x0 + edge, x1 - edge] {
            NeonDecor.strand([Vec3(x, y0 + edge, z0 - u * 0.03), Vec3(x, y0 + edge, z1 + edge * 3)], radius: r,
                             material: neon[cyan], into: groups[cyan])
            NeonDecor.strand([Vec3(x, y0 + edge * 3, z1 + edge), Vec3(x, b.ceilingY, z1 + edge)], radius: r,
                             material: neon[violet], into: groups[violet])
        }

        // La frise du mur du fond, derrière l'horloge. Elle se dessine dans un cadre de −1 à 1 en largeur et de 0 à 1 en
        // hauteur, assez bas et assez étroit pour laisser les cadres et la fenêtre de part et d'autre (ou au-dessus).
        let s: Float = min(b.width * 0.2, min(u * 0.24, b.height * visible * 0.7))
        let cx: Float = b.center.x
        // Dans le pli, l'horloge se dresse devant le bas du mur : la frise monte au-dessus d'elle.
        let baseY: Float = y0 + u * (anchors.folded ? 0.4 : 0.05)
        let wallZ: Float = z1 + r * 1.6
        func frieze(_ x: Float, _ y: Float) -> Vec3 { Vec3(cx + x * s, baseY + y * s, wallZ) }
        // Le soleil rayé : un demi-cercle rose, quatre barres d'or
        let sunRadius: Float = 0.46
        var arc: [Vec3] = []
        for k in 0...12 {
            let angle: Float = Float.pi * Float(k) / 12
            arc.append(frieze(cos(angle) * sunRadius, 0.04 + sin(angle) * sunRadius))
        }
        NeonDecor.strand(arc, radius: r * 0.9, material: neon[pink], into: groups[pink])
        for level in [0, 0.12, 0.24, 0.35] as [Float] {
            let half: Float = (sunRadius * sunRadius - level * level).squareRoot() * 0.84
            NeonDecor.strand([frieze(-half, 0.04 + level), frieze(half, 0.04 + level)], radius: r * 0.8, material: neon[gold], into: groups[gold])
        }
        // Le triangle, à gauche
        NeonDecor.strand([frieze(-0.98, 0.04), frieze(-0.56, 0.04), frieze(-0.77, 0.66)], closed: true, radius: r * 0.9,
                         material: neon[cyan], into: groups[cyan])
        // L'éclair, à droite
        let bolt: [Vec3] = [frieze(0.72, 0.94), frieze(0.6, 0.5), frieze(0.74, 0.5), frieze(0.64, 0.04), frieze(0.96, 0.62), frieze(0.8, 0.62),
                            frieze(0.9, 0.94)]
        NeonDecor.strand(bolt, closed: true, radius: r * 0.8, material: neon[gold], into: groups[gold])
        let friezeLamp = Build.lamp(color: NeonDecor.color(NeonDecor.palette[pink], 1), intensity: 400, reach: max(b.width, b.depth) * 0.9,
                                    at: Vec3(cx, baseY + s * 0.5, z1 + u * 0.16))

        // Le palmier de néon, debout contre le mur gauche, un peu tourné vers le milieu de la pièce. Il se dessine dans
        // son plan : x vers la droite, y vers le haut, 1 = sa hauteur.
        let palmHeight: Float = min(u * 0.46, b.height * 0.7)
        let foot = Vec3(x0 + min(b.width * 0.11, u * 0.11), y0, z0 - b.depth * 0.66)
        let turn: Float = 0.45
        let cosTurn: Float = cos(turn)
        let sinTurn: Float = sin(turn)
        func palm(_ x: Float, _ y: Float) -> Vec3 { foot + Vec3(x * cosTurn, y, -x * sinTurn) * palmHeight }
        let socle = Build.box(Vec3(u * 0.09, u * 0.02, u * 0.06), at: foot + Vec3(0, u * 0.01, 0), material: dark)
        socle.simdEulerAngles = Vec3(0, turn, 0)
        node.addChildNode(socle)
        let trunk: [Vec3] = [palm(0, 0.04), palm(0.05, 0.22), palm(0.12, 0.42), palm(0.2, 0.58), palm(0.28, 0.72)]
        NeonDecor.strand(trunk, radius: r, material: neon[pink], into: groups[pink])
        // Cinq palmes partent de la cime et retombent sous leur poids.
        for angle in [0.15, 0.9, 1.65, 2.4, 3.0] as [Float] {
            var frond: [Vec3] = []
            for k in 0...3 {
                let t: Float = Float(k) / 3
                let x: Float = 0.28 + cos(angle) * 0.36 * t
                let y: Float = 0.72 + sin(angle) * 0.36 * t - 0.2 * t * t
                frond.append(palm(x, y))
            }
            NeonDecor.strand(frond, radius: r * 0.9, material: neon[cyan], into: groups[cyan])
        }
        let palmLamp = Build.lamp(color: NeonDecor.color(NeonDecor.palette[cyan], 1), intensity: 260, reach: max(b.width, b.depth) * 0.8,
                                  at: palm(0.3, 0.7) + Vec3(sinTurn, 0, cosTurn) * (u * 0.06))

        // Le cube lumineux, au fond à gauche : il flotte au-dessus de son socle et tourne lentement (voir `update`).
        let cubeSide: Float = u * 0.12
        cubeHome = Vec3(x0 + min(b.width * 0.12, u * 0.13), y0 + u * 0.115, z1 + u * 0.14)
        cubeBob = u * 0.008
        node.addChildNode(Build.cylinder(radius: u * 0.05, height: u * 0.02, at: Vec3(cubeHome.x, y0 + u * 0.01, cubeHome.z), material: dark))
        let cubeNode = Build.box(Vec3(cubeSide, cubeSide, cubeSide), at: cubeHome, material: Paint.image(NeonDecor.cubeImage, lit: false),
                                 chamfer: cubeSide * 0.06)
        node.addChildNode(cubeNode)
        cube = cubeNode
        let cubeLamp = Build.lamp(color: NeonDecor.color(NeonDecor.palette[violet], 1), intensity: 220, reach: max(b.width, b.depth) * 0.6,
                                  at: cubeHome + Vec3(u * 0.05, u * 0.08, u * 0.08))

        // Une petite pyramide de tubes contre le mur droit, une bille d'or au milieu
        let center = Vec3(x1 - u * 0.09, y0, z0 - b.depth * 0.72)
        let halfSide: Float = u * 0.055
        var corners: [Vec3] = []
        for (dx, dz) in [(-1, 1), (1, 1), (1, -1), (-1, -1)] as [(Float, Float)] {
            corners.append(Vec3(center.x + dx * halfSide, center.y + r, center.z + dz * halfSide))
        }
        let apex = Vec3(center.x, center.y + u * 0.11, center.z)
        NeonDecor.strand(corners, closed: true, radius: r * 0.7, material: neon[violet], into: groups[violet])
        for corner in corners {
            NeonDecor.strand([corner, apex], radius: r * 0.7, material: neon[violet], into: groups[violet])
        }
        let orb = SCNSphere(radius: CGFloat(u * 0.017))
        orb.segmentCount = 14
        orb.materials = [neon[gold]]
        let orbNode = SCNNode(geometry: orb)
        orbNode.simdPosition = Vec3(center.x, center.y + u * 0.04, center.z)
        groups[gold].addChildNode(orbNode)

        // Chaque couleur devient un seul nœud. Les néons ne font pas d'ombre.
        for (i, group) in groups.enumerated() {
            let flat = group.flat()
            flat.geometry?.materials = [neon[i]]
            flat.castsShadow = false
            node.addChildNode(flat)
        }
        lamps = [friezeLamp, palmLamp, cubeLamp]
        lampPower = [420, 260, 220]
        for lamp in lamps { node.addChildNode(lamp) }

        apply(light)
    }

    // MARK: Où poser les objets

    func spots(_ anchors: RoomAnchors) -> [Slot: Placement] {
        let visible: Float = anchors.backWallVisible
        // Pièce en hauteur : les cadres et la fenêtre montent au-dessus de la frise. Pièce en largeur : ils l'encadrent.
        let tall: Bool = anchors.height > anchors.width * 1.15
        var places: [Slot: Placement] = [:]
        places[.clock] = Placement.floor(0.5, 0.52)
        places[.countdown] = Placement.floor(0.5, 0.16, scale: 0.7)
        // Le palmier et le cube tiennent le côté gauche : l'aquarium passe devant, le sablier à droite.
        places[.aquarium] = Placement.floor(0.21, 0.3, scale: 0.9)
        places[.focus] = Placement.floor(0.8, 0.22, scale: 0.8)
        places[.character] = Placement.floor(0.78, 0.5)
        places[.speaker] = Placement.floor(0.86, 0.88)
        places[.frames] = Placement.wall(.backWall, tall ? 0.24 : 0.19, visible * (tall ? 0.68 : 0.58))
        places[.window] = Placement.wall(.backWall, tall ? 0.76 : 0.81, visible * (tall ? 0.68 : 0.56))
        places[.note] = Placement.wall(.rightWall, 0.45, visible * 0.5)
        places[.poster] = Placement.wall(.leftWall, 0.3, visible * 0.55)
        return places
    }

    // MARK: Vivre

    func apply(_ light: RoomLight) {
        self.light = light
        // Plus la pièce est sombre, plus les néons comptent : les tubes et les joints du sol brillent davantage, et leurs
        // lampes portent plus fort.
        let dark: Float = max(0, min(1, 1.1 - light.brightness))
        let glow: Float = 0.42 + 0.16 * dark
        for (i, tube) in tubes.enumerated() where i < NeonDecor.palette.count {
            // La couleur est partagée entre la surface et son émission : leur somme donne la teinte, sans la brûler.
            let color = NeonDecor.color(NeonDecor.palette[i], glow)
            tube.diffuse.contents = color
            tube.emission.contents = color
        }
        lampLevel = 0.3 + 0.7 * dark
        for (i, lamp) in lamps.enumerated() where i < lampPower.count {
            lamp.light?.intensity = CGFloat(lampPower[i] * lampLevel)
        }
        floorGlow?.emission.intensity = CGFloat(0.4 + 0.6 * dark)
    }

    func update(_ frame: RoomFrame) {
        // Les néons respirent très légèrement, chaque couleur à son rythme, et leurs lampes avec eux.
        for (i, tube) in tubes.enumerated() {
            let breath: Float = Float(sin(frame.time * 0.9 + Double(i) * 1.7))
            tube.emission.intensity = CGFloat(0.9 + 0.1 * breath)
        }
        for (i, lamp) in lamps.enumerated() where i < lampPower.count {
            let breath: Float = Float(sin(frame.time * 0.9 + Double(i) * 1.7))
            lamp.light?.intensity = CGFloat(lampPower[i] * lampLevel * (1 + 0.06 * breath))
        }
        // Le cube tourne et flotte au-dessus de son socle.
        if let cube {
            let spin: Float = Float((frame.time * 0.3).truncatingRemainder(dividingBy: 2 * Double.pi))
            let lift: Float = Float(sin(frame.time * 0.8)) * cubeBob
            cube.simdEulerAngles = Vec3(0, spin, 0)
            cube.simdPosition = cubeHome + Vec3(0, lift, 0)
        }
    }

    // MARK: Les formes

    /// Une couleur de la palette, plus ou moins forte (1 : telle quelle).
    private static func color(_ rgb: SIMD3<Float>, _ level: Float) -> UIColor {
        let c: SIMD3<Float> = rgb * level
        return UIColor(red: CGFloat(min(1, c.x)), green: CGFloat(min(1, c.y)), blue: CGFloat(min(1, c.z)), alpha: 1)
    }

    /// Un tube de néon qui passe par ces points (`closed` : il revient au premier), ajouté au groupe de sa couleur.
    /// Chaque segment est une gélule : les bouts arrondis font les coudes.
    private static func strand(_ points: [Vec3], closed: Bool = false, radius: Float, material: SCNMaterial, into holder: SCNNode) {
        guard points.count > 1 else { return }
        let last: Int = closed ? points.count : points.count - 1
        for i in 0..<last {
            let a: Vec3 = points[i]
            let c: Vec3 = points[(i + 1) % points.count]
            let delta: Vec3 = c - a
            let length: Float = simd_length(delta)
            guard length > 0.00001 else { continue }
            let capsule = SCNCapsule(capRadius: CGFloat(radius), height: CGFloat(length + radius * 2))
            capsule.radialSegmentCount = 8
            capsule.capSegmentCount = 4
            capsule.materials = [material]
            let tube = SCNNode(geometry: capsule)
            tube.simdPosition = (a + c) * 0.5
            // Une gélule est debout (axe y) : on la couche le long du segment.
            let direction: Vec3 = delta / length
            if direction.y > -0.999 { tube.simdOrientation = simd_quatf(from: Vec3(0, 1, 0), to: direction) }
            holder.addChildNode(tube)
        }
    }

    // MARK: Les images

    /// Le damier : deux carreaux sur deux, violet sombre et presque noir.
    private static func drawChecker() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            let half: CGFloat = size.width / 2
            c.setFillColor(UIColor(red: 0.035, green: 0.02, blue: 0.075, alpha: 1).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            c.setFillColor(UIColor(red: 0.1, green: 0.055, blue: 0.19, alpha: 1).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: half, height: half))
            c.fill(CGRect(x: half, y: half, width: half, height: half))
        }
    }

    /// Les joints lumineux du damier, sur fond noir : l'image d'émission du sol. Trois passes, du halo au trait.
    private static func drawJoints() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor.black.cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            let passes: [(CGFloat, CGFloat)] = [(18, 0.1), (9, 0.28), (3, 1)]
            for (width, alpha) in passes {
                c.setFillColor(UIColor(red: 1, green: 0.22, blue: 0.72, alpha: alpha).cgColor)
                for k in 0...2 {
                    let p: CGFloat = CGFloat(k) * size.width / 2
                    c.fill(CGRect(x: p - width / 2, y: 0, width: width, height: size.height))
                    c.fill(CGRect(x: 0, y: p - width / 2, width: size.width, height: width))
                }
            }
        }
    }

    /// Le mur : un panneau violet sombre, strié de fines rainures horizontales.
    private static func drawWall() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor(red: 0.085, green: 0.04, blue: 0.17, alpha: 1).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            var y: CGFloat = 0
            while y < size.height {
                c.setFillColor(UIColor(white: 0, alpha: 0.35).cgColor)
                c.fill(CGRect(x: 0, y: y, width: size.width, height: 3))
                c.setFillColor(UIColor(red: 0.5, green: 0.3, blue: 0.9, alpha: 0.1).cgColor)
                c.fill(CGRect(x: 0, y: y + 3, width: size.width, height: 1.5))
                y += 32
            }
        }
    }

    /// Une face du cube : un cœur clair, un bord rose, un filet cyan.
    private static func drawCubeFace() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor(red: 0.3, green: 0.12, blue: 0.62, alpha: 1).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            // Le cœur s'éclaircit vers le centre : des disques presque transparents, de plus en plus petits.
            for k in 0..<10 {
                let radius: CGFloat = size.width * 0.5 * (1 - CGFloat(k) / 10)
                c.setFillColor(UIColor(red: 0.85, green: 0.5, blue: 1, alpha: 0.06).cgColor)
                c.fillEllipse(in: CGRect(x: size.width / 2 - radius, y: size.height / 2 - radius, width: radius * 2, height: radius * 2))
            }
            c.setStrokeColor(UIColor(red: 1, green: 0.25, blue: 0.7, alpha: 1).cgColor)
            c.setLineWidth(18)
            c.stroke(CGRect(origin: .zero, size: size))
            c.setStrokeColor(UIColor(red: 0.3, green: 0.95, blue: 1, alpha: 0.9).cgColor)
            c.setLineWidth(3)
            c.stroke(CGRect(x: 26, y: 26, width: size.width - 52, height: size.height - 52))
        }
    }
}
