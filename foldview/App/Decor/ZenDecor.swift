import Projection
import SceneKit
import UIKit
import simd

/// Le bureau zen : plancher de chêne clair, murs de plâtre chaud, un tapis de paille au milieu, un petit arbre dans un
/// coin, une lanterne de papier dans l'autre, trois galets empilés. Tout est dessiné en code.
///
/// Ce décor sert de modèle aux autres : il se reconstruit à chaque `layout` d'après la forme de la pièce, garde ses
/// lampes pour les régler dans `apply`, et dit dans `spots` où ses meubles laissent de la place.
final class ZenDecor: Decor {
    let node = SCNNode()

    private var lantern: SCNNode?
    private var lanternPaper: SCNMaterial?
    private var leaves: [SCNNode] = []
    private var light = RoomLight()

    // Les images sont dessinées une fois pour toutes.
    private static let planks = ZenDecor.drawPlanks()
    private static let plaster = ZenDecor.drawPlaster()
    private static let straw = ZenDecor.drawStraw()

    // MARK: Construire

    func layout(_ anchors: RoomAnchors) {
        node.childNodes.forEach { $0.removeFromParentNode() }
        leaves = []
        let b = anchors.box
        guard b.width > 0.005, b.depth > 0.005, b.height > 0.005 else { return }
        // La taille de référence : tout est proportionné au petit côté de la pièce.
        let u = anchors.unit

        // Les murs et le sol. Une image de plancher couvre 6 cm de vrai sol.
        let wall = Paint.image(ZenDecor.plaster, tile: true)
        node.addChildNode(Build.shell(anchors, floor: Paint.image(ZenDecor.planks, tile: true), back: wall, sides: wall, tile: 0.06))

        // Une plinthe de bois au pied des trois murs
        let wood = Paint.matte(UIColor(hex: 0x7A5230))
        let skirt = u * 0.035, thick = u * 0.012
        node.addChildNode(Build.box(Vec3(b.width, skirt, thick), at: Vec3(b.center.x, b.floorY + skirt / 2, b.backZ + thick / 2), material: wood))
        for x in [b.minX + thick / 2, b.maxX - thick / 2] {
            node.addChildNode(Build.box(Vec3(thick, skirt, b.depth), at: Vec3(x, b.floorY + skirt / 2, b.center.z), material: wood))
        }
        // Une baguette de bois sur le mur du fond, juste sous la limite de ce qu'on voit
        let railY = b.floorY + b.height * anchors.backWallVisible * 0.93
        node.addChildNode(Build.box(Vec3(b.width, u * 0.02, thick), at: Vec3(b.center.x, railY, b.backZ + thick / 2), material: wood))

        // Le tapis de paille, sous l'horloge. Sur l'iPhone Duo plié, il est surtout sur la moitié couchée : l'horloge
        // est posée à son bord arrière, sur la pliure.
        let matSize = Vec3(min(b.width * 0.62, u * 0.9), u * 0.012, min(b.depth * 0.5, u * (anchors.folded ? 0.62 : 0.55)))
        let mat = Build.box(matSize, at: anchors.floor(0.5, anchors.folded ? 0.4 : 0.52) + Vec3(0, matSize.y / 2, 0),
                            material: Paint.image(ZenDecor.straw, tile: false), chamfer: u * 0.004)
        node.addChildNode(mat)
        let border = Paint.matte(UIColor(hex: 0x2F3B2C))
        for side in [-1, 1] as [Float] {
            node.addChildNode(Build.box(Vec3(u * 0.03, matSize.y * 1.15, matSize.z), at: mat.simdPosition + Vec3(side * (matSize.x / 2 - u * 0.015), 0, 0),
                                        material: border))
        }

        // Le petit arbre, au fond à gauche
        let tree = SCNNode()
        tree.simdPosition = anchors.floor(0.13, 0.86)
        let pot = Paint.gloss(UIColor(hex: 0x39424A), shine: 0.3)
        tree.addChildNode(Build.box(Vec3(u * 0.17, u * 0.07, u * 0.12), at: Vec3(0, u * 0.035, 0), material: pot, chamfer: u * 0.012))
        tree.addChildNode(Build.box(Vec3(u * 0.15, u * 0.008, u * 0.10), at: Vec3(0, u * 0.071, 0), material: Paint.matte(UIColor(hex: 0x3A2A1C))))
        let bark = Paint.matte(UIColor(hex: 0x5B4030))
        let trunk = Build.cylinder(radius: u * 0.013, height: u * 0.17, at: Vec3(u * 0.01, u * 0.15, 0), material: bark)
        trunk.simdEulerAngles = Vec3(0, 0, -0.28)
        tree.addChildNode(trunk)
        let branch = Build.cylinder(radius: u * 0.008, height: u * 0.10, at: Vec3(-u * 0.02, u * 0.20, 0), material: bark)
        branch.simdEulerAngles = Vec3(0, 0, 0.9)
        tree.addChildNode(branch)
        let leaf = Paint.matte(UIColor(hex: 0x4F7D3A))
        let crowns: [(Vec3, Float)] = [(Vec3(0.045, 0.265, 0), 0.062), (Vec3(-0.065, 0.235, 0.01), 0.045), (Vec3(0.0, 0.30, -0.02), 0.04),
                                       (Vec3(0.085, 0.235, 0.015), 0.035)]
        for (at, radius) in crowns {
            let crown = Build.sphere(radius: u * radius, at: at * u, material: leaf)
            crown.simdScale = Vec3(1.25, 0.62, 1)
            tree.addChildNode(crown)
            leaves.append(crown)
        }
        node.addChildNode(tree)

        // La lanterne de papier, au fond à droite : c'est elle qui éclaire quand la pièce est sombre.
        let paper = Paint.glow(UIColor(hex: 0xFFE2B0))
        lanternPaper = paper
        let lamp = SCNNode()
        lamp.simdPosition = anchors.floor(0.88, 0.84)
        lamp.addChildNode(Build.cylinder(radius: u * 0.05, height: u * 0.012, at: Vec3(0, u * 0.006, 0), material: wood))
        let shade = Build.sphere(radius: u * 0.075, at: Vec3(0, u * 0.095, 0), material: paper)
        shade.simdScale = Vec3(1, 1.18, 1)
        lamp.addChildNode(shade)
        lamp.addChildNode(Build.cylinder(radius: u * 0.035, height: u * 0.01, at: Vec3(0, u * 0.185, 0), material: wood))
        let bulb = Build.lamp(color: UIColor(hex: 0xFFC98A), intensity: 300, reach: max(b.width, b.depth) * 1.4, at: Vec3(0, u * 0.12, u * 0.09))
        lamp.addChildNode(bulb)
        lantern = bulb
        node.addChildNode(lamp)

        // Trois galets empilés, devant à droite
        let stone = Paint.matte(UIColor(hex: 0x8C8F92))
        var y: Float = 0
        let cairn = SCNNode()
        cairn.simdPosition = anchors.floor(0.87, 0.2)
        for (i, radius) in ([0.055, 0.04, 0.027] as [Float]).enumerated() {
            let pebble = Build.sphere(radius: u * radius, at: Vec3(Float(i) * u * 0.004, y + u * radius * 0.55, 0), material: stone)
            pebble.simdScale = Vec3(1, 0.55, 0.9)
            cairn.addChildNode(pebble)
            y += u * radius * 1.05
        }
        node.addChildNode(cairn)

        apply(light)
    }

    // MARK: Où poser les objets

    func spots(_ anchors: RoomAnchors) -> [Slot: Placement] {
        let visible = anchors.backWallVisible
        return [
            .clock: .floor(0.5, 0.55),
            .aquarium: .floor(0.17, 0.42, scale: 0.9),
            .character: .floor(0.8, 0.52),
            .frames: .wall(.backWall, 0.42, visible * 0.5),
            .window: .wall(.backWall, 0.72, visible * 0.52),
        ]
    }

    // MARK: Vivre

    func apply(_ light: RoomLight) {
        self.light = light
        // Plus la pièce est sombre, plus la lanterne compte.
        let dark = max(0, min(1, 1.1 - light.brightness))
        lantern?.light?.intensity = CGFloat(120 + 620 * dark)
        let glow = 0.55 + 0.45 * dark
        lanternPaper?.emission.contents = UIColor(red: CGFloat(glow), green: CGFloat(glow * 0.86), blue: CGFloat(glow * 0.62), alpha: 1)
        lanternPaper?.diffuse.contents = lanternPaper?.emission.contents
    }

    func update(_ frame: RoomFrame) {
        // Le feuillage respire à peine.
        for (i, crown) in leaves.enumerated() {
            let sway = Float(sin(frame.time * 0.7 + Double(i) * 1.7)) * 0.02
            crown.simdEulerAngles = Vec3(0, 0, sway)
        }
    }

    // MARK: Les images

    private static func drawPlanks() -> UIImage {
        Paint.draw(width: 512, height: 512) { c, size in
            var seed: UInt64 = 7
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) % 10_000) / 10_000
            }
            // Quatre lames dans la largeur de l'image ; elles filent vers le fond de la pièce.
            let lames = 4
            let w = size.width / CGFloat(lames)
            for i in 0..<lames {
                let tone = 0.92 + random() * 0.14
                c.setFillColor(UIColor(red: 0.78 * tone, green: 0.62 * tone, blue: 0.43 * tone, alpha: 1).cgColor)
                c.fill(CGRect(x: CGFloat(i) * w, y: 0, width: w, height: size.height))
                // Le fil du bois
                for _ in 0..<26 {
                    let x = CGFloat(i) * w + random() * w
                    c.setStrokeColor(UIColor(red: 0.45, green: 0.32, blue: 0.2, alpha: 0.05 + random() * 0.1).cgColor)
                    c.setLineWidth(1 + random() * 2)
                    c.move(to: CGPoint(x: x, y: 0))
                    c.addLine(to: CGPoint(x: x + (random() - 0.5) * 6, y: size.height))
                    c.strokePath()
                }
                // Le joint entre deux lames, et un bout de lame
                c.setFillColor(UIColor(red: 0.33, green: 0.23, blue: 0.14, alpha: 0.85).cgColor)
                c.fill(CGRect(x: CGFloat(i) * w - 1.5, y: 0, width: 3, height: size.height))
                let cut = random() * size.height
                c.fill(CGRect(x: CGFloat(i) * w, y: cut, width: w, height: 2.5))
            }
        }
    }

    private static func drawPlaster() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor(hex: 0xE4D8C4).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            var seed: UInt64 = 21
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) % 10_000) / 10_000
            }
            // Un grain très léger
            for _ in 0..<900 {
                let light = random() > 0.5
                c.setFillColor(UIColor(white: light ? 1 : 0.4, alpha: 0.035).cgColor)
                let r = 1 + random() * 5
                c.fillEllipse(in: CGRect(x: random() * size.width, y: random() * size.height, width: r, height: r))
            }
        }
    }

    private static func drawStraw() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor(hex: 0xB9B27A).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            // Le tressage : des rangs serrés
            var y: CGFloat = 0
            var odd = false
            while y < size.height {
                c.setFillColor(UIColor(red: 0.55, green: 0.53, blue: 0.3, alpha: odd ? 0.35 : 0.12).cgColor)
                c.fill(CGRect(x: 0, y: y, width: size.width, height: 2))
                y += 4
                odd.toggle()
            }
        }
    }
}
