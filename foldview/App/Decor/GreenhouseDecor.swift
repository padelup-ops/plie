import Projection
import SceneKit
import UIKit
import simd

/// La serre au clair de lune : des murs de verre tenus par des montants de métal vert sombre, derrière lesquels on
/// devine le jardin, le ciel de nuit et la lune ; un sol de dalles de pierre gagné par la mousse ; une fougère, un
/// monstera, un cactus, un arrosoir ; des lucioles qui dérivent. Bleu lunaire froid, verts profonds.
///
/// Le dehors est en retrait derrière les vitres : quand la tête bouge, la lune glisse derrière les montants. Ceux-ci
/// sont du côté extérieur des murs (un cadre accroché passe devant) et, sous une lumière de côté, leur ombre raye le sol.
final class GreenhouseDecor: Decor {
    let node = SCNNode()

    /// La lune derrière la verrière, et la clarté qu'elle jette dans la serre.
    private var moon: SCNNode?
    private var moonLamp: SCNNode?
    /// Les lucioles, le point autour duquel chacune dérive, et jusqu'où.
    private var fireflies: [SCNNode] = []
    private var homes: [Vec3] = []
    private var drift = Vec3(0, 0, 0)
    /// Les feuilles du monstera : leur orientation commune, et l'angle de chacune dans son plan (elle y tourne un peu).
    private var leaves: [SCNNode] = []
    private var leafRoll: [Float] = []
    private var leafFacing = simd_quatf(angle: 0, axis: Vec3(0, 1, 0))
    private var light = RoomLight()

    private static let slabImage = GreenhouseDecor.drawSlabs()
    private static let skyImage = GreenhouseDecor.drawSky()
    private static let moonImage = GreenhouseDecor.drawMoon()

    /// Le contour d'une demi-feuille, de la base (0, 0) à la pointe (0, 1) : la palme de fougère, la feuille de monstera.
    private static let frondOutline: [(CGFloat, CGFloat)] = [(0.03, 0), (0.12, 0.12), (0.06, 0.16), (0.14, 0.28), (0.07, 0.32), (0.13, 0.44),
                                                             (0.06, 0.48), (0.11, 0.6), (0.05, 0.64), (0.08, 0.76), (0.03, 0.8), (0.04, 0.9)]
    private static let monsteraOutline: [(CGFloat, CGFloat)] = [(0.16, 0.02), (0.34, 0.1), (0.43, 0.24), (0.24, 0.3), (0.45, 0.36), (0.44, 0.5),
                                                                (0.22, 0.52), (0.4, 0.6), (0.32, 0.76), (0.14, 0.72), (0.2, 0.88)]

    // MARK: Construire

    func layout(_ anchors: RoomAnchors) {
        node.childNodes.forEach { $0.removeFromParentNode() }
        fireflies = []
        homes = []
        leaves = []
        leafRoll = []
        let b = anchors.box
        guard b.width > 0.005, b.depth > 0.005, b.height > 0.005 else { return }
        let u: Float = anchors.unit
        let visible: Float = anchors.backWallVisible
        let x0: Float = b.minX, x1: Float = b.maxX, y0: Float = b.floorY, z0: Float = b.frontZ, z1: Float = b.backZ

        // Dehors : le sol du jardin et la nuit, en retrait derrière les vitres et bien plus larges que la pièce (on les
        // voit aussi par les murs de côté). L'image du ciel couvre 1,2 unité ; plus haut, sa première ligne se prolonge.
        let gap: Float = u * 0.35
        let xa: Float = x0 - u * 1.2, xb: Float = x1 + u * 1.2, zb: Float = z1 - gap
        let top: Float = b.ceilingY + gap, lawnY: Float = y0 - u * 0.004
        let span: Float = u * 1.2
        let rise: Float = 1 - (top - y0) / span
        let sky = Paint.image(GreenhouseDecor.skyImage, tile: true, lit: false)
        sky.diffuse.wrapT = .clamp
        let lawn = Build.panel([Vec3(xa, lawnY, z0), Vec3(xb, lawnY, z0), Vec3(xb, lawnY, zb), Vec3(xa, lawnY, zb)],
                               material: Paint.matte(UIColor(hex: 0x0A1611)))
        let night = Build.panel([Vec3(xa, y0, zb), Vec3(xb, y0, zb), Vec3(xb, top, zb), Vec3(xa, top, zb)],
                                uv: [Vec2(xa / span, 1), Vec2(xb / span, 1), Vec2(xb / span, rise), Vec2(xa / span, rise)], material: sky)
        // La lune : au repos, on la voit entre les cadres et la fenêtre. Elle se dessine après le ciel, avant les vitres.
        let eye: Vec3 = WindowRig.restEye(for: anchors.layout.window)
        let seen: Vec3 = anchors.backWall(0.55, visible * 0.78)
        let stretch: Float = gap * 0.85 / max(0.05, eye.z - z1)
        let beyond: Vec3 = seen + (seen - eye) * stretch
        let moonY: Float = max(beyond.y, y0 + u * 0.2), halo: Float = u * 0.18
        let moonPaint = Paint.image(GreenhouseDecor.moonImage, lit: false)
        moonPaint.writesToDepthBuffer = false
        let disc = Build.panel([Vec3(beyond.x - halo, moonY - halo, beyond.z), Vec3(beyond.x + halo, moonY - halo, beyond.z),
                                Vec3(beyond.x + halo, moonY + halo, beyond.z), Vec3(beyond.x - halo, moonY + halo, beyond.z)], material: moonPaint)
        disc.renderingOrder = 1
        moon = disc
        // Rien de ce qui est dehors ne fait d'ombre : sinon le ciel cacherait la lumière.
        for part in [lawn, night, disc] {
            part.castsShadow = false
            node.addChildNode(part)
        }
        let moonGlow = Build.lamp(color: UIColor(hex: 0xBFD4FF), intensity: 300, reach: max(b.width, b.depth) * 1.6,
                                  at: Vec3(b.center.x + b.width * 0.1, y0 + b.height * 0.85, z1 + u * 0.1))
        node.addChildNode(moonGlow)
        moonLamp = moonGlow

        // Le sol de dalles (trois pour 0,6 unité) et les vitres, à peine un voile, sans ombre, dessinées en dernier.
        let shell = Build.shell(anchors, floor: Paint.image(GreenhouseDecor.slabImage, tile: true), back: Paint.glass(opacity: 0.08),
                                sides: Paint.glass(opacity: 0.08), tile: u * 0.6)
        for (i, pane) in shell.childNodes.enumerated() {
            pane.castsShadow = false
            if i > 0 { pane.renderingOrder = 10 }
        }
        node.addChildNode(shell)

        // La verrière, du côté extérieur des trois murs : un muret, des montants, une traverse tous les 0,34.
        let frame = SCNNode()
        let metal = Paint.gloss(UIColor(hex: 0x1D3B2C), shine: 0.25)
        let stone = Paint.matte(UIColor(hex: 0x46524E))
        let bar: Float = u * 0.03, sill: Float = u * 0.09
        let outset: Float = bar / 2 + u * 0.002
        let rails: [Float] = Array(stride(from: sill, to: b.height - bar, by: u * 0.34))
        frame.addChildNode(Build.box(Vec3(b.width + bar * 2, sill, bar), at: Vec3(b.center.x, y0 + sill / 2, z1 - outset), material: stone))
        let panesBack: Int = max(2, Int((b.width / (u * 0.36)).rounded()))
        for i in 0...panesBack {
            let x: Float = x0 + b.width * Float(i) / Float(panesBack)
            frame.addChildNode(Build.box(Vec3(bar, b.height, bar), at: Vec3(x, y0 + b.height / 2, z1 - outset), material: metal))
        }
        for y in rails {
            frame.addChildNode(Build.box(Vec3(b.width, bar * 0.8, bar * 0.8), at: Vec3(b.center.x, y0 + y, z1 - outset), material: metal))
        }
        // Sur les côtés, rien ne passe devant l'écran, qui penche en arrière : près de lui, tout s'arrête plus bas.
        let lean: Float = max(0, z0 - anchors.layout.ceilingFrontZ)
        let panesSide: Int = max(2, Int((b.depth / (u * 0.36)).rounded()))
        for x in [x0 - outset, x1 + outset] {
            let sillLength: Float = b.depth - lean * sill / b.height
            frame.addChildNode(Build.box(Vec3(bar, sill, sillLength), at: Vec3(x, y0 + sill / 2, z1 + sillLength / 2), material: stone))
            for i in 1..<panesSide {
                let z: Float = z1 + b.depth * Float(i) / Float(panesSide)
                let reach: Float = lean > 0.0001 ? min(b.height, b.height * (z0 - z) / lean) : b.height
                guard reach > sill else { continue }
                frame.addChildNode(Build.box(Vec3(bar, reach, bar), at: Vec3(x, y0 + reach / 2, z), material: metal))
            }
            for y in rails {
                let length: Float = b.depth - lean * y / b.height
                frame.addChildNode(Build.box(Vec3(bar * 0.8, bar * 0.8, length), at: Vec3(x, y0 + y, z1 + length / 2), material: metal))
            }
        }
        node.addChildNode(frame.flattenedClone())

        // Les plantes et l'arrosoir. Ce qui ne bouge pas est fondu en un seul nœud à la fin.
        let props = SCNNode()
        let clay = Paint.matte(UIColor(hex: 0x9A5B3C)), green = Paint.matte(UIColor(hex: 0x2E6B3C))

        // La fougère, au fond à gauche : neuf palmes en rosette, qui montent de `lift` au-dessus de l'horizontale.
        let fernAt = Vec3(x0 + min(b.width * 0.2, u * 0.2), y0, z1 + u * 0.2)
        GreenhouseDecor.pot(radius: u * 0.05, height: u * 0.06, at: fernAt, clay: clay, into: props)
        let frondShape = GreenhouseDecor.leafShape(GreenhouseDecor.frondOutline)
        frondShape.materials = [green]
        for k in 0..<9 {
            let around: Float = Float(k) * 2 * Float.pi / 9 + 0.3
            let lift: Float = 0.35 + 0.3 * Float((k * 7) % 5) / 4
            let frond = SCNNode(geometry: frondShape)
            frond.simdPosition = fernAt + Vec3(0, u * 0.06, 0)
            frond.simdScale = Vec3(repeating: u * (0.15 + 0.02 * Float(k % 3)))
            frond.simdOrientation = simd_quatf(angle: around, axis: Vec3(0, 1, 0)) * simd_quatf(angle: Float.pi / 2 - lift, axis: Vec3(1, 0, 0))
            props.addChildNode(frond)
        }

        // Le monstera, contre le mur gauche. Pour chaque feuille : son angle dans l'éventail, sa tige, sa taille.
        let monsteraAt = Vec3(x0 + min(b.width * 0.15, u * 0.15), y0, z0 - b.depth * 0.62)
        GreenhouseDecor.pot(radius: u * 0.065, height: u * 0.09, at: monsteraAt, clay: clay, into: props)
        let monsteraShape = GreenhouseDecor.leafShape(GreenhouseDecor.monsteraOutline)
        monsteraShape.materials = [Paint.gloss(UIColor(hex: 0x2A6A44), shine: 0.25)]
        let potTop: Vec3 = monsteraAt + Vec3(0, u * 0.09, 0)
        let fan: [(Float, Float, Float)] = [(-1.35, 0.06, 0.15), (-0.85, 0.13, 0.17), (-0.4, 0.18, 0.19), (0.05, 0.12, 0.16), (0.4, 0.05, 0.14)]
        leafFacing = simd_quatf(angle: 0.3, axis: Vec3(0, 1, 0)) * simd_quatf(angle: 0.7 - Float.pi / 2, axis: Vec3(1, 0, 0))
        for (roll, stalk, size) in fan {
            let base: Vec3 = potTop + Vec3(-sin(roll) * u * 0.07, stalk * u, -u * 0.02)
            props.addChildNode(GreenhouseDecor.limb(from: potTop, to: base, radius: u * 0.006, material: green))
            let leaf = SCNNode(geometry: monsteraShape)
            leaf.simdPosition = base
            leaf.simdScale = Vec3(repeating: size * u)
            leaf.simdOrientation = leafFacing * simd_quatf(angle: roll, axis: Vec3(0, 0, 1))
            node.addChildNode(leaf)
            leaves.append(leaf)
            leafRoll.append(roll)
        }

        // Le cactus et l'arrosoir, le long du mur droit
        let cactusAt = Vec3(x1 - u * 0.085, y0, z0 - b.depth * 0.8)
        let elbow: Vec3 = cactusAt + Vec3(-u * 0.058, u * 0.11, 0)
        GreenhouseDecor.pot(radius: u * 0.045, height: u * 0.05, at: cactusAt, clay: clay, into: props)
        props.addChildNode(GreenhouseDecor.limb(from: cactusAt + Vec3(0, u * 0.06, 0), to: cactusAt + Vec3(0, u * 0.19, 0), radius: u * 0.032, material: green))
        props.addChildNode(GreenhouseDecor.limb(from: cactusAt + Vec3(0, u * 0.11, 0), to: elbow, radius: u * 0.016, material: green))
        props.addChildNode(GreenhouseDecor.limb(from: elbow, to: elbow + Vec3(0, u * 0.055, 0), radius: u * 0.016, material: green))
        props.addChildNode(Build.sphere(radius: u * 0.014, at: cactusAt + Vec3(0, u * 0.228, 0), material: Paint.matte(UIColor(hex: 0xE58BA6))))
        // L'arrosoir est en biais : le bec part vers le fond, l'anse (un anneau à demi pris dans le corps) vient vers nous.
        let canAt = Vec3(x1 - u * 0.08, y0, z0 - b.depth * 0.64)
        let zinc = Paint.gloss(UIColor(hex: 0x7F9099), shine: 0.45)
        let spout: Vec3 = canAt + Vec3(-u * 0.085, u * 0.1, -u * 0.085)
        props.addChildNode(Build.cylinder(radius: u * 0.048, height: u * 0.085, at: canAt + Vec3(0, u * 0.0425, 0), material: zinc))
        props.addChildNode(GreenhouseDecor.limb(from: canAt + Vec3(-u * 0.028, u * 0.025, -u * 0.028), to: spout, radius: u * 0.009, material: zinc))
        props.addChildNode(Build.sphere(radius: u * 0.017, at: spout, material: zinc))
        let ring = SCNTorus(ringRadius: CGFloat(u * 0.034), pipeRadius: CGFloat(u * 0.007))
        ring.materials = [zinc]
        let handle = SCNNode(geometry: ring)
        handle.simdPosition = canAt + Vec3(u * 0.035, u * 0.05, u * 0.035)
        handle.simdOrientation = simd_quatf(angle: -Float.pi / 4, axis: Vec3(0, 1, 0)) * simd_quatf(angle: Float.pi / 2, axis: Vec3(1, 0, 0))
        props.addChildNode(handle)
        node.addChildNode(props.flattenedClone())

        // Les lucioles : une seule boule, partagée. Où chacune se tient : en travers, hauteur (en unités), en profondeur.
        let spark = SCNSphere(radius: CGFloat(u * 0.007))
        spark.segmentCount = 8
        spark.materials = [Paint.glow(UIColor(hex: 0xC9F26A))]
        let perches: [Vec3] = [Vec3(0.2, 0.3, 0.75), Vec3(0.34, 0.24, 0.36), Vec3(0.1, 0.18, 0.46), Vec3(0.5, 0.36, 0.86), Vec3(0.66, 0.28, 0.66),
                               Vec3(0.88, 0.16, 0.36), Vec3(0.78, 0.32, 0.84), Vec3(0.5, 0.12, 0.3), Vec3(0.28, 0.4, 0.9)]
        for perch in perches {
            let home: Vec3 = anchors.floor(perch.x, perch.z) + Vec3(0, min(perch.y * u, b.height * 0.8), 0)
            let fly = SCNNode(geometry: spark)
            fly.simdPosition = home
            fly.castsShadow = false
            node.addChildNode(fly)
            fireflies.append(fly)
            homes.append(home)
        }
        drift = Vec3(min(u * 0.09, b.width * 0.08), u * 0.035, u * 0.09)

        apply(light)
    }

    // MARK: Où poser les objets

    func spots(_ anchors: RoomAnchors) -> [Slot: Placement] {
        let visible: Float = anchors.backWallVisible
        // Pièce en hauteur : les cadres et la fenêtre restent sous la lune. Pièce en largeur : ils s'écartent pour elle.
        let tall: Bool = anchors.height > anchors.width * 1.15
        let hang: Float = visible * (tall ? 0.42 : 0.55)
        var places: [Slot: Placement] = [:]
        places[.clock] = Placement.floor(0.5, 0.52)
        places[.countdown] = Placement.floor(0.5, 0.16, scale: 0.7)
        places[.aquarium] = Placement.floor(0.21, 0.3, scale: 0.9)
        places[.focus] = Placement.floor(0.8, 0.22, scale: 0.8)
        places[.character] = Placement.floor(0.76, 0.48)
        places[.speaker] = Placement.floor(0.78, 0.88)
        places[.frames] = Placement.wall(.backWall, tall ? 0.27 : 0.3, hang)
        places[.window] = Placement.wall(.backWall, tall ? 0.75 : 0.8, hang)
        places[.note] = Placement.wall(.rightWall, 0.4, visible * 0.5)
        places[.poster] = Placement.wall(.leftWall, 0.3, visible * 0.5)
        return places
    }

    // MARK: Vivre

    func apply(_ light: RoomLight) {
        self.light = light
        // Plus la serre est sombre, plus la lune compte : elle éclaire davantage et se détache mieux sur le ciel.
        let dark: Float = max(0, min(1, 1.1 - light.brightness))
        moonLamp?.light?.intensity = CGFloat(100 + 480 * dark)
        moon?.opacity = CGFloat(0.65 + 0.35 * dark)
    }

    func update(_ frame: RoomFrame) {
        let t: Double = frame.time
        // Les lucioles dérivent lentement autour de leur point et clignotent, chacune à son rythme.
        for (i, fly) in fireflies.enumerated() where i < homes.count {
            let n: Double = Double(i)
            let a: Float = Float(sin(t * (0.21 + 0.03 * n) + n * 1.9))
            let c: Float = Float(sin(t * (0.17 + 0.02 * n) + n * 0.7))
            let d: Float = Float(sin(t * (0.29 + 0.025 * n) + n * 2.6))
            let blink: Float = Float(sin(t * (0.9 + 0.11 * n) + n * 1.3))
            fly.simdPosition = homes[i] + Vec3(a * drift.x, d * drift.y, c * drift.z)
            fly.simdScale = Vec3(repeating: 0.5 + 0.5 * max(0, blink))
        }
        // Les grandes feuilles bougent à peine.
        for (i, leaf) in leaves.enumerated() where i < leafRoll.count {
            let sway: Float = Float(sin(t * 0.6 + Double(i) * 1.4)) * 0.025
            leaf.simdOrientation = leafFacing * simd_quatf(angle: leafRoll[i] + sway, axis: Vec3(0, 0, 1))
        }
    }

    // MARK: Les formes

    /// Un pot de terre cuite et son terreau, posés à cet endroit.
    private static func pot(radius: Float, height: Float, at foot: Vec3, clay: SCNMaterial, into holder: SCNNode) {
        let cone = SCNCone(topRadius: CGFloat(radius), bottomRadius: CGFloat(radius * 0.72), height: CGFloat(height))
        cone.materials = [clay]
        let body = SCNNode(geometry: cone)
        body.simdPosition = foot + Vec3(0, height / 2, 0)
        holder.addChildNode(body)
        holder.addChildNode(Build.cylinder(radius: radius * 1.08, height: height * 0.16, at: foot + Vec3(0, height * 0.92, 0), material: clay))
        holder.addChildNode(Build.cylinder(radius: radius * 0.9, height: height * 0.04, at: foot + Vec3(0, height, 0),
                                           material: Paint.matte(UIColor(hex: 0x1E1611))))
    }

    /// Une tige aux bouts ronds entre deux points : les tiges, les bras du cactus, le bec de l'arrosoir.
    private static func limb(from a: Vec3, to b: Vec3, radius: Float, material: SCNMaterial) -> SCNNode {
        let delta: Vec3 = b - a
        let length: Float = simd_length(delta)
        let capsule = SCNCapsule(capRadius: CGFloat(radius), height: CGFloat(length + radius * 2))
        capsule.radialSegmentCount = 12
        capsule.capSegmentCount = 6
        capsule.materials = [material]
        let node = SCNNode(geometry: capsule)
        node.simdPosition = (a + b) * 0.5
        if length > 0.00001 {
            // Une gélule est debout (axe y) : on la couche le long du segment.
            let direction: Vec3 = delta / length
            if direction.y > -0.999 { node.simdOrientation = simd_quatf(from: Vec3(0, 1, 0), to: direction) }
        }
        return node
    }

    /// Une feuille plate, dans le plan xy, découpée d'après son demi-contour (l'autre moitié est son reflet).
    private static func leafShape(_ half: [(CGFloat, CGFloat)]) -> SCNShape {
        let path = UIBezierPath()
        path.move(to: CGPoint(x: 0, y: 0))
        for (x, y) in half { path.addLine(to: CGPoint(x: x, y: y)) }
        path.addLine(to: CGPoint(x: 0, y: 1))
        for (x, y) in half.reversed() { path.addLine(to: CGPoint(x: -x, y: y)) }
        path.close()
        return SCNShape(path: path, extrusionDepth: 0.03)
    }

    /// Un hasard qui se répète : toujours la même valeur, de 0 à 1, pour le même rang.
    private static func chance(_ n: Int) -> CGFloat {
        let v: Double = sin(Double(n) * 12.9898) * 43758.5453
        return CGFloat(v - v.rounded(.down))
    }

    // MARK: Les images

    /// Les dalles : trois rangs de trois, posés en quinconce, la mousse dans les joints et sur quelques pierres.
    private static func drawSlabs() -> UIImage {
        Paint.draw(width: 512, height: 512) { c, size in
            c.setFillColor(UIColor(hex: 0x1C2A1F).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            let cell: CGFloat = size.width / 3
            for row in 0..<3 {
                let shift: CGFloat = row % 2 == 0 ? 0 : cell / 2
                // Une dalle de plus à gauche : celle qui dépasse à droite revient par là, et l'image se répète sans couture.
                for column in -1..<3 {
                    let tone: CGFloat = 0.85 + GreenhouseDecor.chance(row * 3 + (column + 3) % 3) * 0.3
                    let slab = CGRect(x: CGFloat(column) * cell + shift + 6, y: CGFloat(row) * cell + 6, width: cell - 12, height: cell - 12)
                    c.setFillColor(UIColor(red: 0.36 * tone, green: 0.4 * tone, blue: 0.43 * tone, alpha: 1).cgColor)
                    c.addPath(UIBezierPath(roundedRect: slab, cornerRadius: 14).cgPath)
                    c.fillPath()
                }
            }
            // La mousse, surtout le long des joints. Chaque touffe est dessinée trois fois, pour passer d'un bord à l'autre.
            for k in 0..<260 {
                let x: CGFloat = 14 + GreenhouseDecor.chance(k * 5 + 20) * (size.width - 28)
                let joint: CGFloat = CGFloat(k % 3) * cell
                let along: CGFloat = joint + (GreenhouseDecor.chance(k * 5 + 21) - 0.5) * 30
                let y: CGFloat = k % 5 == 0 ? GreenhouseDecor.chance(k * 5 + 22) * size.height : along
                let r: CGFloat = 3 + GreenhouseDecor.chance(k * 5 + 23) * 8
                let tint: CGFloat = 0.3 + GreenhouseDecor.chance(k * 5 + 24) * 0.22
                c.setFillColor(UIColor(red: 0.16, green: tint, blue: 0.14, alpha: 0.55).cgColor)
                for dy in [0, -size.height, size.height] as [CGFloat] {
                    c.fillEllipse(in: CGRect(x: x - r, y: y + dy - r, width: r * 2, height: r * 2))
                }
            }
        }
    }

    /// Le dehors : la nuit, plus claire vers l'horizon, des étoiles, et une haie tout en bas.
    private static func drawSky() -> UIImage {
        Paint.draw(width: 512, height: 512) { c, size in
            let bands: Int = 64
            let step: CGFloat = size.height / CGFloat(bands)
            for i in 0..<bands {
                let k: CGFloat = CGFloat(i) / CGFloat(bands - 1)
                let lift: CGFloat = k * k
                c.setFillColor(UIColor(red: 0.02 + 0.07 * lift, green: 0.035 + 0.16 * lift, blue: 0.09 + 0.22 * lift, alpha: 1).cgColor)
                c.fill(CGRect(x: 0, y: CGFloat(i) * step, width: size.width, height: step + 1))
            }
            for k in 0..<90 {
                let r: CGFloat = 0.8 + GreenhouseDecor.chance(k * 4) * 1.6
                let y: CGFloat = GreenhouseDecor.chance(k * 4 + 2) * size.height * 0.88
                c.setFillColor(UIColor(white: 1, alpha: 0.35 + GreenhouseDecor.chance(k * 4 + 3) * 0.6).cgColor)
                c.fillEllipse(in: CGRect(x: GreenhouseDecor.chance(k * 4 + 1) * size.width, y: y, width: r * 2, height: r * 2))
            }
            // La haie : deux ondes qui se referment sur la largeur de l'image.
            c.setFillColor(UIColor(red: 0.01, green: 0.035, blue: 0.03, alpha: 1).cgColor)
            var x: CGFloat = 0
            while x < size.width {
                let phase: CGFloat = x / size.width * 2 * CGFloat.pi
                let wide: CGFloat = sin(phase * 3) * 7
                let fine: CGFloat = sin(phase * 11 + 1) * 4
                c.fill(CGRect(x: x, y: size.height - 28 - wide - fine, width: 4, height: 28 + wide + fine))
                x += 4
            }
        }
    }

    /// La lune et son halo, sur fond transparent.
    private static func drawMoon() -> UIImage {
        Paint.draw(width: 256, height: 256, opaque: false) { c, size in
            let mid: CGFloat = size.width / 2
            // Le halo : des disques presque transparents, de plus en plus petits.
            for k in 0..<22 {
                let r: CGFloat = 126 - CGFloat(k) * 3
                c.setFillColor(UIColor(red: 0.72, green: 0.84, blue: 1, alpha: 0.022).cgColor)
                c.fillEllipse(in: CGRect(x: mid - r, y: mid - r, width: r * 2, height: r * 2))
            }
            c.setFillColor(UIColor(red: 0.93, green: 0.95, blue: 1, alpha: 1).cgColor)
            c.fillEllipse(in: CGRect(x: mid - 58, y: mid - 58, width: 116, height: 116))
            // Les mers : la place dans le disque (de −1 à 1), puis la taille.
            let seas: [(CGFloat, CGFloat, CGFloat)] = [(-0.3, -0.25, 0.3), (0.25, -0.4, 0.18), (0.3, 0.2, 0.26), (-0.2, 0.4, 0.16), (-0.55, 0.1, 0.12)]
            c.setFillColor(UIColor(red: 0.78, green: 0.83, blue: 0.93, alpha: 1).cgColor)
            for (sx, sy, part) in seas {
                let r: CGFloat = 58 * part
                c.fillEllipse(in: CGRect(x: mid + sx * 58 - r, y: mid + sy * 58 - r, width: r * 2, height: r * 2))
            }
        }
    }
}
