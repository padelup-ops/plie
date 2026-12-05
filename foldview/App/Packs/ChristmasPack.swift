import Projection
import SceneKit
import UIKit
import simd

/// Le salon de Noël : parquet chaud, tapis rouge, murs vert sapin au-dessus d'un lambris crème, un sapin illuminé dans
/// le coin du fond à gauche, des paquets à son pied et dans le coin de devant à droite, une guirlande de fanions sous
/// la limite de ce qu'on voit du mur du fond, et de la neige sur le rebord de la vitre, comme si l'on regardait la
/// pièce depuis le jardin. Tout est dessiné en code.
final class ChristmasDecor: Decor {
    let node = SCNNode()

    /// Les trois guirlandes d'ampoules du sapin : chacune scintille à son rythme.
    private var strings: [SCNNode] = []
    private var star: SCNNode?
    private var starSize: Float = 0
    private var treeLamp: SCNNode?
    private var lampLevel: CGFloat = 300
    private var light = RoomLight()

    // Les images sont dessinées une fois pour toutes.
    private static let parquet = Season.planks(lames: 5, tone: UIColor(hex: 0xA8733F), grain: UIColor(hex: 0x5A3515),
                                               joint: UIColor(hex: 0x3B2210, alpha: 0.85), seed: 11)
    private static let wallpaper = ChristmasDecor.drawWallpaper()
    private static let panelling = ChristmasDecor.drawPanelling()
    private static let carpet = ChristmasDecor.drawCarpet()
    private static let pennants = ChristmasDecor.drawPennants()
    private static let wrapping = ChristmasDecor.drawWrapping()

    // MARK: Construire

    func layout(_ anchors: RoomAnchors) {
        node.childNodes.forEach { $0.removeFromParentNode() }
        strings = []
        star = nil
        treeLamp = nil
        let b = anchors.box
        guard b.width > 0.005, b.depth > 0.005, b.height > 0.005 else { return }
        // La taille de référence : tout est proportionné au petit côté de la pièce.
        let u: Float = anchors.unit

        // Les murs et le sol. Une image couvre les trois quarts du petit côté de la pièce.
        let wall = Paint.image(ChristmasDecor.wallpaper, tile: true)
        node.addChildNode(Build.shell(anchors, floor: Paint.image(ChristmasDecor.parquet, tile: true), back: wall, sides: wall, tile: u * 0.75))

        // Tout ce qui ne bouge pas est réuni ici, puis aplati : une seule géométrie par matière.
        let props = SCNNode()
        addPanelling(anchors, to: props)

        // Le tapis rouge, sous l'horloge
        let rug = Vec3(min(b.width * 0.6, u * 0.85), u * 0.01, min(b.depth * 0.46, u * 0.56))
        props.addChildNode(Build.box(rug, at: anchors.floor(0.5, 0.53) + Vec3(0, rug.y / 2, 0),
                                     material: Paint.image(ChristmasDecor.carpet), chamfer: u * 0.003))

        // Le sapin, dans le coin du fond à gauche, et les paquets
        let foot = Vec3(b.minX + u * 0.19, b.floorY, b.backZ + u * 0.18)
        addTree(at: foot, u: u, reach: max(b.width, b.depth) * 1.3, to: props)
        addGifts(anchors, to: props)

        // La neige sur le rebord de la vitre : un bourrelet tout du long, des congères par-dessus. Elle reste basse
        // et en retrait, derrière le plan de la vitre.
        let snow = Paint.matte(UIColor(hex: 0xF5F8FB))
        let sillZ: Float = b.frontZ - u * 0.05
        props.addChildNode(Build.box(Vec3(b.width, u * 0.012, u * 0.06), at: Vec3(b.center.x, b.floorY + u * 0.006, sillZ),
                                     material: snow, chamfer: u * 0.005))
        var dice = Season.Dice(5)
        let mounds: Int = max(6, Int(b.width / (u * 0.13)))
        for i in 0..<mounds {
            let across: Float = (Float(i) + 0.2 + dice.float() * 0.6) / Float(mounds)
            let radius: Float = u * (0.028 + dice.float() * 0.02)
            let mound = Season.ball(radius, at: Vec3(b.minX + b.width * across, b.floorY + u * 0.004, sillZ), material: snow, segments: 12)
            mound.simdScale = Vec3(1.7, 0.42, 0.6)
            props.addChildNode(mound)
        }
        node.addChildNode(props.flattenedClone())

        // La guirlande de fanions, sur le mur du fond, juste sous la limite de ce qu'on voit
        let top: Float = b.floorY + b.height * anchors.backWallVisible * 0.96
        let drop: Float = u * 0.12
        let z: Float = b.backZ + u * 0.004
        let x0: Float = b.minX + b.width * 0.02, x1: Float = b.maxX - b.width * 0.02
        node.addChildNode(Season.decal(ChristmasDecor.pennants,
                                       corners: [Vec3(x0, top - drop, z), Vec3(x1, top - drop, z), Vec3(x1, top, z), Vec3(x0, top, z)]))

        apply(light)
    }

    /// Le lambris crème au bas des trois murs, coiffé d'une cimaise de bois, et la plinthe.
    private func addPanelling(_ anchors: RoomAnchors, to props: SCNNode) {
        let b = anchors.box
        let u: Float = anchors.unit
        let boards = Paint.image(ChristmasDecor.panelling, tile: true)
        let wood = Paint.matte(UIColor(hex: 0x6E4526))
        // Une image = une lame de lambris.
        let gap: Float = u * 0.008, rail: Float = u * 0.022, lame: Float = u * 0.09
        let y0: Float = b.floorY, y1: Float = b.floorY + u * 0.2
        let zb: Float = b.backZ + gap
        let across: Float = b.width / lame
        props.addChildNode(Build.panel([Vec3(b.minX, y0, zb), Vec3(b.maxX, y0, zb), Vec3(b.maxX, y1, zb), Vec3(b.minX, y1, zb)],
                                       uv: [Vec2(0, 1), Vec2(across, 1), Vec2(across, 0), Vec2(0, 0)], material: boards))
        props.addChildNode(Build.box(Vec3(b.width, rail, rail), at: Vec3(b.center.x, y1, b.backZ + rail / 2), material: wood))
        // Sur les côtés, le haut du lambris s'arrête à la vitre, qui penche en arrière.
        let front: Float = Season.paneZ(anchors, at: y1 + rail)
        let along: Float = b.depth / lame
        let cut: Float = (b.frontZ - front) / lame
        for side in [-1, 1] as [Float] {
            let wallX: Float = side < 0 ? b.minX : b.maxX
            let x: Float = wallX - side * gap
            props.addChildNode(Build.panel([Vec3(x, y0, b.frontZ), Vec3(x, y0, b.backZ), Vec3(x, y1, b.backZ), Vec3(x, y1, front)],
                                           uv: [Vec2(0, 1), Vec2(along, 1), Vec2(along, 0), Vec2(cut, 0)], material: boards))
            props.addChildNode(Build.box(Vec3(rail, rail, front - b.backZ), at: Vec3(wallX - side * rail / 2, y1, (front + b.backZ) / 2),
                                         material: wood))
        }
        Season.skirting(anchors, height: u * 0.04, thick: u * 0.014, material: wood, into: props)
    }

    /// Le sapin : un panier, quatre cônes empilés, des boules, trois guirlandes d'ampoules en spirale, une étoile.
    private func addTree(at foot: Vec3, u: Float, reach: Float, to props: SCNNode) {
        // Les étages, du bas vers le haut, en unités : rayon du bas, rayon du haut, hauteur du pied, hauteur de l'étage.
        let bottoms: [Float] = [0.150, 0.125, 0.098, 0.068]
        let tops: [Float] = [0.055, 0.042, 0.030, 0]
        let bases: [Float] = [0.07, 0.17, 0.27, 0.37]
        let heights: [Float] = [0.16, 0.15, 0.14, 0.14]
        // Le rayon du sapin à une hauteur donnée : celui de l'étage le plus large à cet endroit.
        func girth(_ y: Float) -> Float {
            var widest: Float = 0
            for i in 0..<4 {
                let t: Float = (y - bases[i]) / heights[i]
                if t >= 0, t <= 1 { widest = max(widest, bottoms[i] + (tops[i] - bottoms[i]) * t) }
            }
            return widest
        }
        // Un point de la surface du sapin : `angle` autour du tronc, `y` au-dessus du sol, `out` devant les aiguilles.
        func surface(_ angle: Float, _ y: Float, _ out: Float) -> Vec3 {
            let r: Float = girth(y) + out
            return foot + Vec3(cos(angle) * r, y, sin(angle) * r) * u
        }

        props.addChildNode(Build.cylinder(radius: u * 0.062, height: u * 0.075, at: foot + Vec3(0, u * 0.0375, 0),
                                          material: Paint.matte(UIColor(hex: 0x9A6B3A))))
        let needles: [SCNMaterial] = [Paint.matte(UIColor(hex: 0x1F6B3A)), Paint.matte(UIColor(hex: 0x2A7D45))]
        for i in 0..<4 {
            let center: Vec3 = foot + Vec3(0, (bases[i] + heights[i] / 2) * u, 0)
            props.addChildNode(Season.cone(top: tops[i] * u, bottom: bottoms[i] * u, height: heights[i] * u, at: center, material: needles[i % 2]))
        }

        // Les boules, du côté qu'on voit (vers la pièce)
        let baubles: [SCNMaterial] = [Paint.gloss(UIColor(hex: 0xC8202C), shine: 0.8), Paint.gloss(UIColor(hex: 0xE2B33C), shine: 0.9),
                                      Paint.gloss(UIColor(hex: 0xF3EEE2), shine: 0.7)]
        for k in 0..<11 {
            let y: Float = 0.10 + Float(k) * 0.034
            let angle: Float = -0.7 + (Float(k) * 2.53).truncatingRemainder(dividingBy: 3.3)
            props.addChildNode(Season.ball(u * 0.015, at: surface(angle, y, 0.006), material: baubles[k % 3], segments: 12))
        }

        // La guirlande lumineuse : une spirale d'ampoules, réparties en trois nœuds qui scintillent chacun à son rythme.
        let hues: [UInt32] = [0xFFE7A3, 0xFFB45E, 0xFF7A66]
        for g in 0..<3 {
            let bulb = Paint.glow(UIColor(hex: hues[g]))
            let group = SCNNode()
            for k in stride(from: g, to: 30, by: 3) {
                let y: Float = 0.09 + Float(k) / 29 * 0.38
                group.addChildNode(Season.ball(u * 0.009, at: surface(Float(k) * 0.82, y, 0.004), material: bulb, segments: 8))
            }
            let string = group.flattenedClone()
            string.castsShadow = false
            node.addChildNode(string)
            strings.append(string)
        }

        // L'étoile, tournée vers la pièce et un peu vers le haut
        let shape = SCNShape(path: ChristmasDecor.starPath(), extrusionDepth: 0.35)
        let gilt = Paint.glow(UIColor(hex: 0xFFD866))
        gilt.isDoubleSided = true
        shape.materials = [gilt]
        let top = SCNNode(geometry: shape)
        top.simdPosition = foot + Vec3(0, u * 0.545, 0)
        top.simdOrientation = simd_quatf(angle: 0.35, axis: Vec3(0, 1, 0)) * simd_quatf(angle: -0.3, axis: Vec3(1, 0, 0))
        starSize = u * 0.04
        top.simdScale = Vec3(repeating: starSize)
        node.addChildNode(top)
        star = top

        // La lueur dorée du sapin : c'est elle qui réchauffe la pièce quand il fait sombre.
        let lamp = Build.lamp(color: UIColor(hex: 0xFFC777), intensity: 300, reach: reach, at: foot + Vec3(u * 0.2, u * 0.34, u * 0.26))
        node.addChildNode(lamp)
        treeLamp = lamp
    }

    /// Les paquets : trois au pied du sapin, deux dans le coin de devant à droite.
    private func addGifts(_ anchors: RoomAnchors, to props: SCNNode) {
        let b = anchors.box
        let u: Float = anchors.unit
        let striped = Paint.image(ChristmasDecor.wrapping)
        let red = Paint.gloss(UIColor(hex: 0xB91F2B), shine: 0.4), green = Paint.gloss(UIColor(hex: 0x2E7D4F), shine: 0.4)
        let gold = Paint.gloss(UIColor(hex: 0xE2B33C), shine: 0.8), cream = Paint.gloss(UIColor(hex: 0xF3EAD3), shine: 0.4)
        let left = Vec3(b.minX, b.floorY, b.backZ), right = Vec3(b.maxX, b.floorY, b.frontZ)
        props.addChildNode(gift(Vec3(0.13, 0.09, 0.11) * u, paper: striped, ribbon: gold, at: left + Vec3(0.43, 0, 0.11) * u, turn: 0.2))
        props.addChildNode(gift(Vec3(0.07, 0.05, 0.07) * u, paper: cream, ribbon: red, at: left + Vec3(0.43, 0.09, 0.11) * u, turn: 0.7))
        props.addChildNode(gift(Vec3(0.10, 0.07, 0.10) * u, paper: green, ribbon: red, at: left + Vec3(0.13, 0, 0.41) * u, turn: -0.3))
        props.addChildNode(gift(Vec3(0.14, 0.10, 0.12) * u, paper: cream, ribbon: red, at: right + Vec3(-0.15, 0, -0.21) * u, turn: -0.25))
        props.addChildNode(gift(Vec3(0.08, 0.06, 0.08) * u, paper: red, ribbon: cream, at: right + Vec3(-0.30, 0, -0.14) * u, turn: 0.4))
    }

    /// Un paquet cadeau posé en `foot` : la boîte, deux rubans en croix, un nœud à deux coques.
    private func gift(_ size: Vec3, paper: SCNMaterial, ribbon: SCNMaterial, at foot: Vec3, turn: Float) -> SCNNode {
        let holder = SCNNode()
        holder.simdPosition = foot
        holder.simdOrientation = simd_quatf(angle: turn, axis: Vec3(0, 1, 0))
        let band: Float = min(size.x, size.z) * 0.16
        let middle = Vec3(0, size.y / 2, 0)
        holder.addChildNode(Build.box(size, at: middle, material: paper, chamfer: band * 0.15))
        holder.addChildNode(Build.box(Vec3(band, size.y * 1.03, size.z * 1.03), at: middle, material: ribbon))
        holder.addChildNode(Build.box(Vec3(size.x * 1.03, size.y * 1.03, band), at: middle, material: ribbon))
        for side in [-1, 1] as [Float] {
            let loop = Season.ball(band * 0.75, at: Vec3(side * band * 0.7, size.y * 1.03 + band * 0.3, 0), material: ribbon, segments: 10)
            loop.simdScale = Vec3(1, 0.6, 0.7)
            holder.addChildNode(loop)
        }
        return holder
    }

    // MARK: Où poser les objets

    func spots(_ anchors: RoomAnchors) -> [Slot: Placement] {
        let visible: Float = anchors.backWallVisible
        // L'aquarium se pose devant le sapin, sans toucher le mur gauche même dans une pièce étroite.
        let aquarium: Float = max(0.2, anchors.unit * 0.24 / max(0.001, anchors.width))
        return [
            .clock: .floor(0.5, 0.55),
            .aquarium: .floor(aquarium, 0.4, scale: 0.9),
            .focus: .floor(0.17, 0.17, scale: 0.8),
            .character: .floor(0.8, 0.52),
            // Les cadres et la fenêtre se tiennent à droite du sapin et sous les fanions.
            .frames: .wall(.backWall, 0.47, visible * 0.46),
            .window: .wall(.backWall, 0.77, visible * 0.5),
        ]
    }

    // MARK: Vivre

    func apply(_ light: RoomLight) {
        self.light = light
        // Plus la pièce est sombre, plus le sapin compte.
        let dark: Float = max(0, min(1, 1.1 - light.brightness))
        lampLevel = CGFloat(160 + 520 * dark)
        treeLamp?.light?.intensity = lampLevel
    }

    func update(_ frame: RoomFrame) {
        // Les ampoules scintillent doucement, chaque guirlande à son rythme.
        for (i, string) in strings.enumerated() {
            let wave: Double = sin(frame.time * (1.1 + Double(i) * 0.37) + Double(i) * 2.1)
            string.opacity = CGFloat(0.72 + 0.28 * wave)
        }
        // La lueur du sapin respire avec elles, et l'étoile palpite à peine.
        let breath: Double = sin(frame.time * 0.9)
        treeLamp?.light?.intensity = lampLevel * CGFloat(1 + 0.06 * breath)
        let pulse: Float = Float(sin(frame.time * 1.6))
        star?.simdScale = Vec3(repeating: starSize * (1 + 0.05 * pulse))
    }

    // MARK: Les images

    /// Une étoile à cinq branches, de rayon 1, pointe en haut.
    private static func starPath() -> UIBezierPath {
        let path = UIBezierPath()
        for i in 0..<10 {
            let radius: CGFloat = i % 2 == 0 ? 1 : 0.45
            let angle: CGFloat = CGFloat(i) * CGFloat.pi / 5 + CGFloat.pi / 2
            let point = CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            if i == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        path.close()
        return path
    }

    private static func drawWallpaper() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor(hex: 0x1E4A39).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            // De fines rayures ton sur ton
            c.setFillColor(UIColor(white: 1, alpha: 0.05).cgColor)
            for i in 0..<8 { c.fill(CGRect(x: CGFloat(i) * 32, y: 0, width: 3, height: size.height)) }
            // Un semis de points dorés, en quinconce entre les rayures
            c.setFillColor(UIColor(hex: 0xD9B45A, alpha: 0.55).cgColor)
            for row in 0..<8 {
                for column in 0..<4 {
                    let x: CGFloat = CGFloat(column) * 64 + (row % 2 == 0 ? 16 : 48)
                    let y: CGFloat = CGFloat(row) * 32 + 16
                    c.fillEllipse(in: CGRect(x: x - 2.5, y: y - 2.5, width: 5, height: 5))
                }
            }
        }
    }

    /// Une lame de lambris : crème, une rainure sombre d'un côté, un filet clair juste après.
    private static func drawPanelling() -> UIImage {
        Paint.draw(width: 64, height: 64) { c, size in
            c.setFillColor(UIColor(hex: 0xEDE0C8).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            c.setFillColor(UIColor(hex: 0x8C7758, alpha: 0.6).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: 3, height: size.height))
            c.setFillColor(UIColor(white: 1, alpha: 0.5).cgColor)
            c.fill(CGRect(x: 3, y: 0, width: 2, height: size.height))
        }
    }

    private static func drawCarpet() -> UIImage {
        Paint.draw(width: 384, height: 256) { c, size in
            c.setFillColor(UIColor(hex: 0xA3242B).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            // Les franges, aux deux bouts
            c.setFillColor(UIColor(hex: 0xF0E2C4).cgColor)
            var y: CGFloat = 2
            while y < size.height {
                c.fill(CGRect(x: 0, y: y, width: 12, height: 3))
                c.fill(CGRect(x: size.width - 12, y: y, width: 12, height: 3))
                y += 7
            }
            // Deux liserés
            c.setStrokeColor(UIColor(hex: 0xF0E2C4).cgColor)
            c.setLineWidth(4)
            c.stroke(CGRect(x: 26, y: 14, width: size.width - 52, height: size.height - 28))
            c.setStrokeColor(UIColor(hex: 0xD9A441).cgColor)
            c.setLineWidth(2)
            c.stroke(CGRect(x: 36, y: 24, width: size.width - 72, height: size.height - 48))
            // Une rangée de losanges au milieu
            for i in 0..<5 {
                let cx: CGFloat = 72 + CGFloat(i) * 60, cy: CGFloat = size.height / 2
                let half: CGFloat = i % 2 == 0 ? 22 : 14
                c.setFillColor(UIColor(hex: i % 2 == 0 ? 0x7C161D : 0xD9A441).cgColor)
                c.move(to: CGPoint(x: cx, y: cy - half))
                c.addLine(to: CGPoint(x: cx + half, y: cy))
                c.addLine(to: CGPoint(x: cx, y: cy + half))
                c.addLine(to: CGPoint(x: cx - half, y: cy))
                c.closePath()
                c.fillPath()
            }
        }
    }

    /// La guirlande : une ficelle qui retombe en trois festons, cinq fanions par feston. Le fond est transparent.
    private static func drawPennants() -> UIImage {
        Paint.draw(width: 1024, height: 128, opaque: false) { c, size in
            let swags: Int = 3, each: Int = 5
            let span: CGFloat = size.width / CGFloat(swags)
            // La hauteur de la ficelle à cet endroit (y vers le bas).
            func sag(_ x: CGFloat) -> CGFloat {
                let s: CGFloat = (x / span).truncatingRemainder(dividingBy: 1)
                return 10 + 104 * s * (1 - s)
            }
            c.setStrokeColor(UIColor(hex: 0x6B4A2A).cgColor)
            c.setLineWidth(3)
            c.move(to: CGPoint(x: 0, y: sag(0)))
            var x: CGFloat = 8
            while x <= size.width {
                c.addLine(to: CGPoint(x: x, y: sag(x)))
                x += 8
            }
            c.strokePath()
            let colors: [UInt32] = [0xC8202C, 0xF3EAD3, 0xE2B33C, 0x3F9A64]
            let count: Int = swags * each
            for i in 0..<count {
                let px: CGFloat = (CGFloat(i) + 0.5) * size.width / CGFloat(count)
                let py: CGFloat = sag(px)
                c.setFillColor(UIColor(hex: colors[i % colors.count]).cgColor)
                c.move(to: CGPoint(x: px - 26, y: py - 1))
                c.addLine(to: CGPoint(x: px + 26, y: py - 1))
                c.addLine(to: CGPoint(x: px, y: py + 62))
                c.closePath()
                c.fillPath()
            }
        }
    }

    /// Le papier cadeau : rouge à fines rayures blanches.
    private static func drawWrapping() -> UIImage {
        Paint.draw(width: 64, height: 64) { c, size in
            c.setFillColor(UIColor(hex: 0xC8202C).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            c.setFillColor(UIColor(hex: 0xFBF3E6).cgColor)
            for i in 0..<4 { c.fill(CGRect(x: CGFloat(i) * 16 + 5, y: 0, width: 5, height: size.height)) }
        }
    }
}

// MARK: - Le pack

extension Pack {
    static let christmas = Pack(
        id: "christmas", name: T("Noël", "Christmas"),
        blurb: T("Un salon d'hiver, son sapin qui scintille, et de la neige quand le minuteur sonne.",
                 "A winter living room, a twinkling tree, and snowfall when the timer rings."),
        symbol: "snowflake",
        decors: [DecorEntry(id: "christmas", name: T("Salon de Noël", "Christmas lounge"), symbol: "gift", access: .pack("christmas"),
                            mood: RoomLight(brightness: 0.9, warmth: 0.92, azimuth: -0.5, height: 0.85), make: { ChristmasDecor() })],
        effects: [EffectEntry(id: "snow", name: T("Neige", "Snow"), symbol: "snowflake", access: .pack("christmas"))])
}
