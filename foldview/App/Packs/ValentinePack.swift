import Projection
import SceneKit
import UIKit
import simd

/// Le salon de la Saint-Valentin : parquet clair, murs rose poudré semés de petits cœurs, une guirlande de cœurs en
/// papier sous la limite de ce qu'on voit du mur du fond, un tapis rond crème sous l'horloge, un bouquet de roses dans
/// un vase au fond à gauche avec ses bougies, une boîte de chocolats ouverte devant à droite, trois ballons en forme
/// de cœur attachés dans le coin du fond à droite, et des pétales au sol. Tout est dessiné en code.
final class ValentineDecor: Decor {
    let node = SCNNode()

    /// Les trois ballons : chacun pivote autour de son attache, au sol.
    private var balloons: [SCNNode] = []
    private var flames: [SCNNode] = []
    private var candleLamp: SCNNode?
    private var lampLevel: CGFloat = 300
    private var light = RoomLight()

    // Les images sont dessinées une fois pour toutes.
    private static let parquet = Season.planks(lames: 5, tone: UIColor(hex: 0xEAD9C6), grain: UIColor(hex: 0xB79C82),
                                               joint: UIColor(hex: 0xA38A72, alpha: 0.8), seed: 53)
    private static let wallpaper = ValentineDecor.drawWallpaper()
    private static let garland = ValentineDecor.drawGarland()
    private static let carpet = ValentineDecor.drawCarpet()
    private static let lid = ValentineDecor.drawLid()

    // MARK: Construire

    func layout(_ anchors: RoomAnchors) {
        node.childNodes.forEach { $0.removeFromParentNode() }
        balloons = []
        flames = []
        candleLamp = nil
        let b = anchors.box
        guard b.width > 0.005, b.depth > 0.005, b.height > 0.005 else { return }
        // La taille de référence : tout est proportionné au petit côté de la pièce.
        let u: Float = anchors.unit

        // Les murs et le sol. Une image couvre les trois quarts du petit côté de la pièce.
        let wall = Paint.image(ValentineDecor.wallpaper, tile: true)
        node.addChildNode(Build.shell(anchors, floor: Paint.image(ValentineDecor.parquet, tile: true), back: wall, sides: wall, tile: u * 0.75))

        // Tout ce qui ne bouge pas est réuni ici, puis aplati : une seule géométrie par matière.
        let props = SCNNode()
        Season.skirting(anchors, height: u * 0.045, thick: u * 0.012, material: Paint.matte(UIColor(hex: 0xFBF4EC)), into: props)

        // Le tapis rond, sous l'horloge
        let rugCenter: Vec3 = anchors.floor(0.5, 0.53)
        let rugRadius: Float = min(u * 0.33, min(b.width * 0.34, b.depth * 0.3))
        let rugHeight: Float = u * 0.008
        props.addChildNode(Build.cylinder(radius: rugRadius, height: rugHeight, at: rugCenter + Vec3(0, rugHeight / 2, 0),
                                          material: Paint.image(ValentineDecor.carpet)))

        // Le bouquet et ses bougies, dans le coin du fond à gauche
        let backLeft = Vec3(b.minX, b.floorY, b.backZ)
        addBouquet(at: backLeft + Vec3(0.17, 0, 0.17) * u, u: u, to: props)
        let blush = Paint.matte(UIColor(hex: 0xF2A9BA)), cream = Paint.matte(UIColor(hex: 0xFBF1E4))
        flames.append(Season.candle(at: backLeft + Vec3(0.40, 0, 0.10) * u, radius: u * 0.022, height: u * 0.11, wax: blush, into: props))
        flames.append(Season.candle(at: backLeft + Vec3(0.49, 0, 0.15) * u, radius: u * 0.02, height: u * 0.07, wax: cream, into: props))
        flames.append(Season.candle(at: backLeft + Vec3(0.08, 0, 0.40) * u, radius: u * 0.02, height: u * 0.09, wax: cream, into: props))
        flames.forEach { node.addChildNode($0) }
        let lamp = Build.lamp(color: UIColor(hex: 0xFFB48A), intensity: 300, reach: max(b.width, b.depth) * 1.1,
                              at: backLeft + Vec3(0.44, 0.2, 0.22) * u)
        node.addChildNode(lamp)
        candleLamp = lamp

        // La boîte de chocolats, devant à droite ; les ballons, attachés à un petit poids dans le coin du fond à droite
        addChocolates(at: Vec3(b.maxX, b.floorY, b.frontZ) + Vec3(-0.2, 0, -0.22) * u, u: u, to: props)
        let anchor = Vec3(b.maxX - u * 0.05, b.floorY, b.backZ + u * 0.05)
        props.addChildNode(Build.box(Vec3(repeating: u * 0.04), at: anchor + Vec3(0, u * 0.02, 0),
                                     material: Paint.gloss(UIColor(hex: 0xE58CA4), shine: 0.5), chamfer: u * 0.006))
        addBalloons(at: anchor, u: u)
        node.addChildNode(props.flattenedClone())

        addPetals(anchors, rugCenter: rugCenter, rugRadius: rugRadius, rugHeight: rugHeight)

        // La guirlande de cœurs, sur le mur du fond, juste sous la limite de ce qu'on voit
        let top: Float = b.floorY + b.height * anchors.backWallVisible * 0.96
        let drop: Float = u * 0.12
        let z: Float = b.backZ + u * 0.004
        let x0: Float = b.minX + b.width * 0.02, x1: Float = b.maxX - b.width * 0.02
        node.addChildNode(Season.decal(ValentineDecor.garland,
                                       corners: [Vec3(x0, top - drop, z), Vec3(x1, top - drop, z), Vec3(x1, top, z), Vec3(x0, top, z)]))

        apply(light)
    }

    /// Le bouquet : un vase de porcelaine ceint de rose, sept roses en dôme au bout de leurs tiges, quatre feuilles.
    private func addBouquet(at foot: Vec3, u: Float, to props: SCNNode) {
        let china = Paint.gloss(UIColor(hex: 0xFBF6F0), shine: 0.7)
        props.addChildNode(Season.cone(top: u * 0.052, bottom: u * 0.034, height: u * 0.09, at: foot + Vec3(0, u * 0.045, 0), material: china))
        props.addChildNode(Season.cone(top: u * 0.03, bottom: u * 0.052, height: u * 0.05, at: foot + Vec3(0, u * 0.115, 0), material: china))
        props.addChildNode(Season.ring(radius: u * 0.03, pipe: u * 0.006, at: foot + Vec3(0, u * 0.14, 0), material: china))
        props.addChildNode(Build.cylinder(radius: u * 0.0535, height: u * 0.012, at: foot + Vec3(0, u * 0.088, 0),
                                          material: Paint.gloss(UIColor(hex: 0xE58CA4), shine: 0.6)))

        // Une rose, vue d'en haut : une boule aplatie, un anneau plus sombre, un bouton au milieu.
        let green = Paint.matte(UIColor(hex: 0x3F7A45))
        let blooms: [SCNMaterial] = [Paint.matte(UIColor(hex: 0xC2203E)), Paint.matte(UIColor(hex: 0xE8587C)), Paint.matte(UIColor(hex: 0xF4A7B9))]
        let swirls: [SCNMaterial] = [Paint.matte(UIColor(hex: 0x8E1630)), Paint.matte(UIColor(hex: 0xC2203E)), Paint.matte(UIColor(hex: 0xE8587C))]
        let neck: Vec3 = foot + Vec3(0, u * 0.135, 0)
        for k in 0..<7 {
            // Six roses en couronne, la septième au sommet.
            let a: Float = Float(k) * 1.047 + 0.3
            var head: Vec3 = foot + Vec3(0, u * 0.315, 0)
            if k < 6 { head = foot + Vec3(cos(a) * 0.075, 0.255 + Float(k % 2) * 0.02, sin(a) * 0.075) * u }
            props.addChildNode(Season.rod(from: neck, to: head, radius: u * 0.004, material: green))
            let bloom = Season.ball(u * 0.034, at: head, material: blooms[k % 3], segments: 14)
            bloom.simdScale = Vec3(1, 0.8, 1)
            props.addChildNode(bloom)
            props.addChildNode(Season.ring(radius: u * 0.017, pipe: u * 0.008, at: head + Vec3(0, u * 0.022, 0), material: swirls[k % 3]))
            props.addChildNode(Season.ball(u * 0.009, at: head + Vec3(0, u * 0.028, 0), material: blooms[k % 3], segments: 8))
        }
        for k in 0..<4 {
            let a: Float = Float(k) * 1.571 + 0.9
            let leaf = Season.ball(u * 0.03, at: foot + Vec3(cos(a) * 0.085, 0.19, sin(a) * 0.085) * u, material: green, segments: 10)
            // La feuille s'allonge vers l'extérieur du bouquet.
            leaf.simdOrientation = simd_quatf(angle: -a, axis: Vec3(0, 1, 0))
            leaf.simdScale = Vec3(1.5, 0.25, 0.8)
            props.addChildNode(leaf)
        }
    }

    /// La boîte de chocolats, ouverte : neuf chocolats dans leur boîte, le couvercle debout derrière elle.
    private func addChocolates(at foot: Vec3, u: Float, to props: SCNNode) {
        let holder = SCNNode()
        holder.simdPosition = foot
        holder.simdOrientation = simd_quatf(angle: -0.3, axis: Vec3(0, 1, 0))
        let card = Paint.gloss(UIColor(hex: 0xB5223C), shine: 0.5)
        holder.addChildNode(Build.box(Vec3(0.2, 0.03, 0.16) * u, at: Vec3(0, 0.015, 0) * u, material: card, chamfer: u * 0.004))
        holder.addChildNode(Build.box(Vec3(0.18, 0.004, 0.14) * u, at: Vec3(0, 0.031, 0) * u, material: Paint.matte(UIColor(hex: 0x3A2116))))
        let dark = Paint.gloss(UIColor(hex: 0x4B2A1B), shine: 0.5), milk = Paint.gloss(UIColor(hex: 0x7A4A2B), shine: 0.5)
        let white = Paint.gloss(UIColor(hex: 0xF1E3CF), shine: 0.5)
        for row in 0..<3 {
            for column in 0..<3 {
                // Trois sortes, en alternance : un dôme noir, un palet au lait, un carré blanc.
                let at: Vec3 = Vec3(Float(column - 1) * 0.058, 0.033, Float(row - 1) * 0.044) * u
                let kind: Int = (row + column) % 3
                if kind == 0 {
                    let dome = Season.ball(u * 0.02, at: at, material: dark, segments: 12)
                    dome.simdScale = Vec3(1, 0.7, 1)
                    holder.addChildNode(dome)
                } else if kind == 1 {
                    holder.addChildNode(Build.cylinder(radius: u * 0.018, height: u * 0.018, at: at + Vec3(0, u * 0.004, 0), material: milk))
                } else {
                    holder.addChildNode(Build.box(Vec3(0.032, 0.016, 0.032) * u, at: at + Vec3(0, u * 0.004, 0), material: white, chamfer: u * 0.004))
                }
            }
        }
        // Le couvercle penche en arrière : son dessus décoré regarde le spectateur.
        let cover = Build.box(Vec3(0.2, 0.012, 0.16) * u, at: Vec3(0, 0.078, -0.125) * u, material: Paint.image(ValentineDecor.lid), chamfer: u * 0.003)
        cover.simdOrientation = simd_quatf(angle: 1.15, axis: Vec3(1, 0, 0))
        holder.addChildNode(cover)
        props.addChildNode(holder)
    }

    /// Les ballons en forme de cœur : deux boules pour les lobes, un cône pour la pointe, un fil jusqu'à l'attache.
    /// Chaque ballon et son fil pendent d'un pivot posé sur l'attache : `update` incline le pivot, le ballon se balance.
    private func addBalloons(at anchor: Vec3, u: Float) {
        let thread = Paint.matte(UIColor(hex: 0xFFFFFF))
        let skins: [SCNMaterial] = [Paint.gloss(UIColor(hex: 0xE0263F), shine: 0.9), Paint.gloss(UIColor(hex: 0xF4739A), shine: 0.9),
                                    Paint.gloss(UIColor(hex: 0xFBD3DC), shine: 0.9)]
        // Où flotte la pointe de chaque ballon, depuis l'attache, en unités.
        let ends: [Vec3] = [Vec3(-0.11, 0.47, 0.05), Vec3(-0.035, 0.36, 0.12), Vec3(-0.19, 0.34, 0.09)]
        for (i, end) in ends.enumerated() {
            let tip: Vec3 = end * u
            let r: Float = u * (0.036 - Float(i) * 0.003)
            let content = SCNNode()
            content.addChildNode(Season.rod(from: Vec3(0, 0, 0), to: tip, radius: u * 0.0018, material: thread))
            // Le cœur, la pointe sur le bout du fil, un peu renversé en arrière et aplati comme un ballon.
            let heart = SCNNode()
            heart.simdPosition = tip
            heart.simdOrientation = simd_quatf(angle: -0.25, axis: Vec3(1, 0, 0))
            heart.simdScale = Vec3(1, 1, 0.8)
            for side in [-1, 1] as [Float] {
                heart.addChildNode(Season.ball(r, at: Vec3(side * r * 0.6, r * 1.6, 0), material: skins[i], segments: 20))
            }
            // Le cône est tangent aux deux lobes ; il est aplati pour ne pas dépasser devant eux.
            let point = Season.cone(top: r * 1.154, bottom: 0, height: r * 0.767, at: Vec3(0, r * 0.3835, 0), material: skins[i], segments: 24)
            point.simdScale = Vec3(1, 1, 0.56)
            heart.addChildNode(point)
            content.addChildNode(heart)
            let pivot = SCNNode()
            pivot.simdPosition = anchor
            pivot.addChildNode(content.flattenedClone())
            node.addChildNode(pivot)
            balloons.append(pivot)
        }
    }

    /// Les pétales : de petits losanges couchés au sol (ou sur le tapis), semés au hasard, en deux roses.
    private func addPetals(_ anchors: RoomAnchors, rugCenter: Vec3, rugRadius: Float, rugHeight: Float) {
        let u: Float = anchors.unit
        var dice = Season.Dice(77)
        var red: [Vec3] = []
        var pink: [Vec3] = []
        for i in 0..<24 {
            let across: Float = 0.04 + dice.float() * 0.92
            let back: Float = 0.08 + dice.float() * 0.86
            var c: Vec3 = anchors.floor(across, back) + Vec3(0, u * 0.002, 0)
            let fromRug: Vec3 = c - rugCenter
            if simd_length(Vec2(fromRug.x, fromRug.z)) < rugRadius { c.y += rugHeight }
            let length: Float = u * (0.022 + dice.float() * 0.014)
            let angle: Float = dice.float() * 6.283
            let along: Vec3 = Vec3(cos(angle), 0, sin(angle)) * (length / 2)
            let aside: Vec3 = Vec3(-sin(angle), 0, cos(angle)) * (length * 0.32)
            let waist: Vec3 = c - along * 0.25
            let kite: [Vec3] = [c + along, waist + aside, c - along, c + along, c - along, waist - aside]
            if i % 2 == 0 { red += kite } else { pink += kite }
        }
        for (points, hex) in [(red, 0xC2203E), (pink, 0xF07A9A)] as [([Vec3], UInt32)] {
            let petals = Season.sheet(points, material: Paint.matte(UIColor(hex: hex)))
            petals.castsShadow = false
            node.addChildNode(petals)
        }
    }

    // MARK: Où poser les objets

    func spots(_ anchors: RoomAnchors) -> [Slot: Placement] {
        let visible: Float = anchors.backWallVisible
        // L'aquarium se pose devant le bouquet, sans toucher le mur gauche même dans une pièce étroite.
        let aquarium: Float = max(0.2, anchors.unit * 0.24 / max(0.001, anchors.width))
        return [
            .clock: .floor(0.5, 0.55),
            .aquarium: .floor(aquarium, 0.4, scale: 0.9),
            .focus: .floor(0.17, 0.17, scale: 0.8),
            .character: .floor(0.8, 0.54),
            // L'enceinte s'écarte un peu du coin, où les ballons sont attachés.
            .speaker: .floor(0.84, 0.82),
            // Les cadres à droite du bouquet, la fenêtre à gauche des ballons, tous deux sous la guirlande.
            .frames: .wall(.backWall, 0.45, visible * 0.48),
            .window: .wall(.backWall, 0.7, visible * 0.5),
        ]
    }

    // MARK: Vivre

    func apply(_ light: RoomLight) {
        self.light = light
        // Plus la pièce est sombre, plus les bougies comptent.
        let dark: Float = max(0, min(1, 1.1 - light.brightness))
        lampLevel = CGFloat(120 + 480 * dark)
        candleLamp?.light?.intensity = lampLevel
    }

    func update(_ frame: RoomFrame) {
        // Les ballons se balancent au bout de leur fil, chacun à son rythme.
        for (i, balloon) in balloons.enumerated() {
            let side: Float = Float(sin(frame.time * 0.8 + Double(i) * 2.1)) * 0.055
            let depth: Float = Float(sin(frame.time * 0.63 + Double(i) * 1.3)) * 0.035
            balloon.simdOrientation = simd_quatf(angle: side, axis: Vec3(0, 0, 1)) * simd_quatf(angle: depth, axis: Vec3(1, 0, 0))
        }
        for (i, flame) in flames.enumerated() {
            Season.dance(flame, time: frame.time, phase: Double(i) * 2.3)
        }
        let flicker: Float = Season.waver(frame.time * 0.5, 0.7)
        candleLamp?.light?.intensity = lampLevel * CGFloat(1 + 0.08 * flicker)
    }

    // MARK: Les images

    /// Un cœur inscrit dans un carré de côté `size`, centré en `center` (y vers le bas, comme les images), pointe en bas.
    private static func heart(at center: CGPoint, size: CGFloat) -> CGPath {
        let s: CGFloat = size / 2
        func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: center.x + x * s, y: center.y + y * s) }
        let path = UIBezierPath()
        path.move(to: point(0, 0.95))
        path.addCurve(to: point(-1, -0.35), controlPoint1: point(-0.55, 0.55), controlPoint2: point(-1, 0.1))
        path.addCurve(to: point(0, -0.45), controlPoint1: point(-1, -1), controlPoint2: point(-0.15, -1))
        path.addCurve(to: point(1, -0.35), controlPoint1: point(0.15, -1), controlPoint2: point(1, -1))
        path.addCurve(to: point(0, 0.95), controlPoint1: point(1, 0.1), controlPoint2: point(0.55, 0.55))
        path.close()
        return path.cgPath
    }

    private static func drawWallpaper() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor(hex: 0xF3C9D2).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            // Un semis de petits cœurs ton sur ton, en quinconce
            for row in 0..<4 {
                for column in 0..<4 {
                    let x: CGFloat = CGFloat(column) * 64 + (row % 2 == 0 ? 16 : 48)
                    let y: CGFloat = CGFloat(row) * 64 + 32
                    c.addPath(ValentineDecor.heart(at: CGPoint(x: x, y: y), size: 18))
                }
            }
            c.setFillColor(UIColor(hex: 0xF9DFE5).cgColor)
            c.fillPath()
        }
    }

    /// La guirlande : une ficelle qui retombe en trois festons, cinq cœurs de papier par feston. Le fond est transparent.
    private static func drawGarland() -> UIImage {
        Paint.draw(width: 1024, height: 128, opaque: false) { c, size in
            let swags: Int = 3, each: Int = 5
            let span: CGFloat = size.width / CGFloat(swags)
            // La hauteur de la ficelle à cet endroit (y vers le bas).
            func sag(_ x: CGFloat) -> CGFloat {
                let s: CGFloat = (x / span).truncatingRemainder(dividingBy: 1)
                return 10 + 104 * s * (1 - s)
            }
            c.setStrokeColor(UIColor(hex: 0xFFFDF8).cgColor)
            c.setLineWidth(3)
            c.move(to: CGPoint(x: 0, y: sag(0)))
            var x: CGFloat = 8
            while x <= size.width {
                c.addLine(to: CGPoint(x: x, y: sag(x)))
                x += 8
            }
            c.strokePath()
            let colors: [UInt32] = [0xD8344F, 0xFFF6F2, 0xB5294A, 0xF58CA6]
            let count: Int = swags * each
            for i in 0..<count {
                let px: CGFloat = (CGFloat(i) + 0.5) * size.width / CGFloat(count)
                c.addPath(ValentineDecor.heart(at: CGPoint(x: px, y: sag(px) + 27), size: 56))
                c.setFillColor(UIColor(hex: colors[i % colors.count]).cgColor)
                c.fillPath()
            }
        }
    }

    /// Le tapis rond, vu de dessus : crème, un large galon rose au bord, un filet, une ronde de pois.
    private static func drawCarpet() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor(hex: 0xF9EFE6).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            func ring(_ radius: CGFloat, _ width: CGFloat, _ hex: UInt32) {
                c.setStrokeColor(UIColor(hex: hex).cgColor)
                c.setLineWidth(width)
                c.strokeEllipse(in: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
            }
            ring(118, 14, 0xE9A3B4)
            ring(102, 3, 0xD8607F)
            ring(58, 2, 0xF1C6D0)
            c.setFillColor(UIColor(hex: 0xE58CA4).cgColor)
            for k in 0..<20 {
                let a: CGFloat = CGFloat(k) / 20 * 2 * CGFloat.pi
                c.fillEllipse(in: CGRect(x: center.x + cos(a) * 82 - 5, y: center.y + sin(a) * 82 - 5, width: 10, height: 10))
            }
        }
    }

    /// Le dessus du couvercle : rouge, un filet doré, un ruban crème en croix, une rosette au milieu.
    private static func drawLid() -> UIImage {
        Paint.draw(width: 128, height: 128) { c, size in
            c.setFillColor(UIColor(hex: 0xB5223C).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            c.setStrokeColor(UIColor(hex: 0xE2B33C).cgColor)
            c.setLineWidth(3)
            c.stroke(CGRect(x: 8, y: 8, width: size.width - 16, height: size.height - 16))
            c.setFillColor(UIColor(hex: 0xFBF1E4).cgColor)
            c.fill(CGRect(x: size.width / 2 - 7, y: 0, width: 14, height: size.height))
            c.fill(CGRect(x: 0, y: size.height / 2 - 7, width: size.width, height: 14))
            c.fillEllipse(in: CGRect(x: size.width / 2 - 20, y: size.height / 2 - 20, width: 40, height: 40))
            c.setFillColor(UIColor(hex: 0xE2B33C).cgColor)
            c.fillEllipse(in: CGRect(x: size.width / 2 - 8, y: size.height / 2 - 8, width: 16, height: 16))
        }
    }
}

// MARK: - Le pack

extension Pack {
    static let valentine = Pack(
        id: "valentine", name: T("Saint-Valentin", "Valentine's Day"),
        blurb: T("Un salon rose poudré, des roses, des chocolats, des ballons, et une pluie de cœurs quand le minuteur sonne.",
                 "A powder-pink lounge with roses, chocolates and balloons, and a shower of hearts when the timer rings."),
        symbol: "heart",
        decors: [DecorEntry(id: "valentine", name: T("Salon rose", "Rose lounge"), symbol: "heart.fill", access: .pack("valentine"),
                            mood: RoomLight(brightness: 1.05, warmth: 0.78, azimuth: -0.5, height: 1.0), make: { ValentineDecor() })],
        effects: [EffectEntry(id: "hearts", name: T("Cœurs", "Hearts"), symbol: "heart", access: .pack("valentine"))])
}
