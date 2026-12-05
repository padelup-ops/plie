import Projection
import SceneKit
import UIKit
import simd

/// Un hasard qui se répète : les images sont les mêmes d'un lancement à l'autre.
private struct Dice {
    var seed: UInt64

    mutating func next() -> CGFloat {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return CGFloat((seed >> 33) % 10_000) / 10_000
    }
}

/// La chambre de nuit : murs bleu nuit, parquet de noyer sombre, un lit le long du mur du fond avec sa table de chevet
/// et sa veilleuse, une guirlande d'ampoules juste sous la limite de ce qu'on voit, des étoiles phosphorescentes
/// collées sur les murs de côté, un tapis rond sous l'horloge. Sombre et doux, chaud par touches.
///
/// Les étoiles ne sont pas des objets : elles sont dans l'image d'émission des murs de côté. Rien ne dépasse donc du
/// mur, et une affiche ou un pense-bête peut se poser par-dessus.
final class NightDecor: Decor {
    let node = SCNNode()

    /// L'ampoule de la veilleuse et son globe.
    private var nightLamp: SCNNode?
    private var globe: SCNMaterial?
    /// La lueur de la guirlande sur le mur, et ses deux séries d'ampoules, qui scintillent à tour de rôle.
    private var garlandLamp: SCNNode?
    private var bulbs: [SCNMaterial] = []
    /// Les matières des deux murs de côté, pour doser leurs étoiles.
    private var starWalls: [SCNMaterial] = []
    private var light = RoomLight()
    private var lampLevel: Float = 300
    private var garlandLevel: Float = 0.8

    // Les images sont dessinées une fois pour toutes.
    private static let parquetImage = NightDecor.drawParquet()
    private static let wallpaperImage = NightDecor.drawWallpaper()
    private static let starsImage = NightDecor.drawStars()
    private static let rugImage = NightDecor.drawRug()
    private static let quiltImage = NightDecor.drawQuilt()

    // MARK: Construire

    func layout(_ anchors: RoomAnchors) {
        node.childNodes.forEach { $0.removeFromParentNode() }
        bulbs = []
        starWalls = []
        let b = anchors.box
        guard b.width > 0.005, b.depth > 0.005, b.height > 0.005 else { return }
        let u: Float = anchors.unit
        let visible: Float = anchors.backWallVisible

        // Les murs et le sol. Les murs de côté portent en plus les étoiles, qui luisent sans être éclairées.
        let back = Paint.image(NightDecor.wallpaperImage, tile: true)
        let sides = Paint.image(NightDecor.wallpaperImage, tile: true)
        sides.emission.contents = NightDecor.starsImage
        sides.emission.wrapS = .repeat
        sides.emission.wrapT = .repeat
        sides.emission.mipFilter = .linear
        let shell = Build.shell(anchors, floor: Paint.image(NightDecor.parquetImage, tile: true), back: back, sides: sides, ceiling: back,
                                tile: u * 0.8)
        node.addChildNode(shell)
        // `Build.shell` copie les matières : on reprend celles des murs de côté (ses troisième et quatrième pans).
        let panels: [SCNNode] = shell.childNodes
        if panels.count >= 4 {
            for i in 2...3 {
                if let wall = panels[i].geometry?.firstMaterial { starWalls.append(wall) }
            }
        }

        // Tout ce qui ne bouge pas est fondu en un seul nœud à la fin.
        let furniture = SCNNode()

        // Une plinthe au pied des trois murs
        let skirting = Paint.matte(UIColor(hex: 0x2C3557))
        let skirt: Float = u * 0.04
        let thick: Float = u * 0.012
        furniture.addChildNode(Build.box(Vec3(b.width, skirt, thick), at: Vec3(b.center.x, b.floorY + skirt / 2, b.backZ + thick / 2),
                                         material: skirting))
        for x in [b.minX + thick / 2, b.maxX - thick / 2] {
            furniture.addChildNode(Build.box(Vec3(thick, skirt, b.depth), at: Vec3(x, b.floorY + skirt / 2, b.center.z), material: skirting))
        }

        // Le lit, le long du mur du fond, la tête contre le mur gauche. Il reste bas : les cadres s'accrochent au-dessus.
        let wood = Paint.matte(UIColor(hex: 0x4B3524))
        let bedLength: Float = min(b.width * 0.5, u * 0.78)
        let bedDepth: Float = min(b.depth * 0.3, u * 0.36)
        let bedX: Float = b.minX + thick + bedLength / 2
        let bedZ: Float = b.backZ + thick + bedDepth / 2
        let baseH: Float = u * 0.05
        let mattressH: Float = u * 0.06
        let mattressY: Float = b.floorY + baseH + mattressH / 2
        furniture.addChildNode(Build.box(Vec3(bedLength, baseH, bedDepth), at: Vec3(bedX, b.floorY + baseH / 2, bedZ), material: wood))
        furniture.addChildNode(Build.box(Vec3(bedLength * 0.97, mattressH, bedDepth * 0.96), at: Vec3(bedX, mattressY, bedZ),
                                         material: Paint.matte(UIColor(hex: 0xCFC8BC)), chamfer: u * 0.018))
        furniture.addChildNode(Build.box(Vec3(u * 0.025, u * 0.24, bedDepth), at: Vec3(b.minX + thick + u * 0.0125, b.floorY + u * 0.12, bedZ),
                                         material: wood, chamfer: u * 0.006))
        // La couette couvre le pied du lit et retombe un peu devant.
        let quiltLength: Float = bedLength * 0.62
        let quiltX: Float = bedX + (bedLength - quiltLength) / 2 + u * 0.004
        furniture.addChildNode(Build.box(Vec3(quiltLength, mattressH + u * 0.014, bedDepth + u * 0.012),
                                         at: Vec3(quiltX, mattressY + u * 0.004, bedZ + u * 0.002),
                                         material: Paint.image(NightDecor.quiltImage), chamfer: u * 0.02))
        let pillowX: Float = b.minX + thick + u * 0.035 + bedLength * 0.12
        let pillow = Build.box(Vec3(bedLength * 0.24, u * 0.04, bedDepth * 0.7), at: Vec3(pillowX, mattressY + mattressH / 2 + u * 0.014, bedZ),
                               material: Paint.matte(UIColor(hex: 0xE6E0D6)), chamfer: u * 0.016)
        pillow.simdEulerAngles = Vec3(0, 0, 0.12)
        furniture.addChildNode(pillow)
        // Une paire de chaussons au pied du lit
        let felt = Paint.matte(UIColor(hex: 0x8C6F7E))
        for k in 0..<2 {
            let slipperX: Float = bedX + u * (0.02 + 0.075 * Float(k))
            let slipper = NightDecor.ball(u * 0.03, at: Vec3(slipperX, b.floorY + u * 0.012, bedZ + bedDepth / 2 + u * 0.075), material: felt)
            let yaw: Float = k == 0 ? 0.12 : -0.2
            slipper.simdScale = Vec3(0.8, 0.42, 1.5)
            slipper.simdEulerAngles = Vec3(0, yaw, 0)
            furniture.addChildNode(slipper)
        }

        // La table de chevet, devant la tête du lit, avec un livre
        let side: Float = u * 0.15
        let tableH: Float = u * 0.13
        let tableX: Float = b.minX + thick + u * 0.015 + side / 2
        let tableZ: Float = bedZ + bedDepth / 2 + u * 0.03 + side / 2
        furniture.addChildNode(Build.box(Vec3(side, tableH, side), at: Vec3(tableX, b.floorY + tableH / 2, tableZ), material: wood, chamfer: u * 0.008))
        furniture.addChildNode(Build.box(Vec3(side * 0.8, tableH * 0.36, u * 0.006), at: Vec3(tableX, b.floorY + tableH * 0.66, tableZ + side / 2),
                                         material: Paint.matte(UIColor(hex: 0x5E4530))))
        let book = Build.box(Vec3(u * 0.06, u * 0.012, u * 0.045), at: Vec3(tableX + side * 0.2, b.floorY + tableH + u * 0.006, tableZ + side * 0.2),
                             material: Paint.matte(UIColor(hex: 0x8A3B3B)))
        book.simdEulerAngles = Vec3(0, 0.4, 0)
        furniture.addChildNode(book)

        // La veilleuse, sur la table : c'est elle qui éclaire quand la pièce est sombre.
        let lampAt = Vec3(tableX - side * 0.14, b.floorY + tableH, tableZ - side * 0.12)
        furniture.addChildNode(Build.cylinder(radius: u * 0.028, height: u * 0.014, at: lampAt + Vec3(0, u * 0.007, 0),
                                              material: Paint.gloss(UIColor(hex: 0xE9E2D4), shine: 0.3)))
        let glass = Paint.glow(UIColor(hex: 0xFFD79A))
        globe = glass
        let dome = Build.sphere(radius: u * 0.042, at: lampAt + Vec3(0, u * 0.05, 0), material: glass)
        dome.simdScale = Vec3(1, 0.9, 1)
        dome.castsShadow = false
        node.addChildNode(dome)
        let bulb = Build.lamp(color: UIColor(hex: 0xFFB872), intensity: 300, reach: max(b.width, b.depth) * 1.3,
                              at: lampAt + Vec3(u * 0.05, u * 0.09, u * 0.07))
        node.addChildNode(bulb)
        nightLamp = bulb

        // Trois livres empilés contre le mur droit
        let covers: [UInt32] = [0x355C7D, 0xC0A062, 0x6C4A6E]
        for (i, cover) in covers.enumerated() {
            let step: Float = Float(i)
            let pile = Build.box(Vec3(u * (0.11 - 0.012 * step), u * 0.018, u * (0.08 - 0.008 * step)),
                                 at: Vec3(b.maxX - thick - u * 0.07, b.floorY + u * (0.009 + 0.018 * step), b.frontZ - b.depth * 0.72),
                                 material: Paint.matte(UIColor(hex: cover)))
            pile.simdEulerAngles = Vec3(0, 0.25 * step - 0.2, 0)
            furniture.addChildNode(pile)
        }
        node.addChildNode(furniture.flattenedClone())

        // Le tapis rond, sous l'horloge
        let rugRadius: Float = min(b.width * 0.34, min(b.depth * 0.25, u * 0.46))
        let rug = Build.cylinder(radius: rugRadius, height: u * 0.008, at: anchors.floor(0.5, 0.52) + Vec3(0, u * 0.004, 0),
                                 material: Paint.image(NightDecor.rugImage))
        rug.castsShadow = false
        node.addChildNode(rug)

        // La guirlande : elle pend de clou en clou le long du mur du fond, juste sous la limite de ce qu'on voit.
        let glows: [SCNMaterial] = [Paint.glow(UIColor(hex: 0xFFC56B)), Paint.glow(UIColor(hex: 0xFF9C84))]
        let strings: [SCNNode] = [SCNNode(), SCNNode()]
        let wire = SCNNode()
        let cord = Paint.matte(UIColor(hex: 0x11162A))
        let garlandY: Float = b.floorY + b.height * visible * 0.98
        let spans: Int = max(2, Int((b.width / (u * 0.5)).rounded()))
        let perSpan: Int = 5
        let count: Int = spans * perSpan
        var previous: Vec3?
        for i in 0...count {
            let along: Float = Float(i) / Float(count)
            let within: Float = Float(i % perSpan) / Float(perSpan)
            let drop: Float = 4 * within * (1 - within) * u * 0.04
            let p = Vec3(b.minX + b.width * along, garlandY - drop, b.backZ + u * 0.014)
            if let q = previous { wire.addChildNode(NightDecor.rod(from: q, to: p, radius: u * 0.003, material: cord)) }
            previous = p
            if i % perSpan != 0 {
                strings[i % 2].addChildNode(NightDecor.ball(u * 0.013, at: p - Vec3(0, u * 0.012, 0), material: glows[i % 2]))
            }
        }
        let wires = wire.flattenedClone()
        wires.castsShadow = false
        node.addChildNode(wires)
        for k in 0..<2 {
            let flat = strings[k].flattenedClone()
            flat.geometry?.materials = [glows[k]]
            flat.castsShadow = false
            node.addChildNode(flat)
        }
        bulbs = glows
        let wash = Build.lamp(color: UIColor(hex: 0xFFB070), intensity: 100, reach: b.width * 0.9,
                              at: Vec3(b.center.x, garlandY - u * 0.06, b.backZ + u * 0.14))
        node.addChildNode(wash)
        garlandLamp = wash

        apply(light)
    }

    // MARK: Où poser les objets

    func spots(_ anchors: RoomAnchors) -> [Slot: Placement] {
        let visible: Float = anchors.backWallVisible
        var places: [Slot: Placement] = [:]
        places[.clock] = Placement.floor(0.5, 0.52)
        places[.countdown] = Placement.floor(0.5, 0.16, scale: 0.7)
        // Le lit occupe le fond à gauche : l'aquarium passe devant, le sablier à droite.
        places[.aquarium] = Placement.floor(0.21, 0.3, scale: 0.9)
        places[.focus] = Placement.floor(0.8, 0.22, scale: 0.8)
        places[.character] = Placement.floor(0.8, 0.52)
        places[.speaker] = Placement.floor(0.86, 0.86)
        // Les cadres au-dessus du lit, la fenêtre à droite ; la guirlande passe au-dessus des deux.
        places[.frames] = Placement.wall(.backWall, 0.3, visible * 0.62)
        places[.window] = Placement.wall(.backWall, 0.74, visible * 0.54)
        places[.note] = Placement.wall(.rightWall, 0.5, visible * 0.5)
        places[.poster] = Placement.wall(.leftWall, 0.42, visible * 0.55)
        return places
    }

    // MARK: Vivre

    func apply(_ light: RoomLight) {
        self.light = light
        // Plus la pièce est sombre, plus la veilleuse et la guirlande comptent, et mieux on voit les étoiles.
        let dark: Float = max(0, min(1, 1.1 - light.brightness))
        lampLevel = 140 + 660 * dark
        nightLamp?.light?.intensity = CGFloat(lampLevel)
        garlandLamp?.light?.intensity = CGFloat(30 + 200 * dark)
        garlandLevel = 0.6 + 0.4 * dark
        let glow: Float = 0.5 + 0.5 * dark
        let warm = UIColor(red: CGFloat(glow), green: CGFloat(glow * 0.8), blue: CGFloat(glow * 0.5), alpha: 1)
        globe?.emission.contents = warm
        globe?.diffuse.contents = warm
        let stars: CGFloat = CGFloat(0.12 + 0.88 * dark)
        for wall in starWalls { wall.emission.intensity = stars }
    }

    func update(_ frame: RoomFrame) {
        // La veilleuse respire à peine ; les deux séries d'ampoules scintillent à tour de rôle.
        let breath: Float = Float(sin(frame.time * 0.8))
        nightLamp?.light?.intensity = CGFloat(lampLevel * (1 + 0.04 * breath))
        for (i, bulb) in bulbs.enumerated() {
            let twinkle: Float = Float(sin(frame.time * 1.3 + Double(i) * Double.pi))
            let level: CGFloat = CGFloat(garlandLevel * (0.88 + 0.12 * twinkle))
            bulb.emission.intensity = level
            bulb.diffuse.intensity = level
        }
    }

    // MARK: Les formes

    /// Une petite boule peu facettée : pour ce qui est minuscule (ampoules, boutons).
    private static func ball(_ radius: Float, at center: Vec3, material: SCNMaterial) -> SCNNode {
        let sphere = SCNSphere(radius: CGFloat(radius))
        sphere.segmentCount = 14
        sphere.materials = [material]
        let node = SCNNode(geometry: sphere)
        node.simdPosition = center
        return node
    }

    /// Une tige fine entre deux points.
    private static func rod(from a: Vec3, to b: Vec3, radius: Float, material: SCNMaterial) -> SCNNode {
        let delta: Vec3 = b - a
        let length: Float = simd_length(delta)
        let cylinder = SCNCylinder(radius: CGFloat(radius), height: CGFloat(max(length, 0.00001)))
        cylinder.radialSegmentCount = 6
        cylinder.materials = [material]
        let node = SCNNode(geometry: cylinder)
        node.simdPosition = (a + b) * 0.5
        if length > 0.00001 {
            // Un cylindre est debout (axe y) : on le couche le long du segment.
            let direction: Vec3 = delta / length
            if direction.y > -0.999 { node.simdOrientation = simd_quatf(from: Vec3(0, 1, 0), to: direction) }
        }
        return node
    }

    // MARK: Les images

    private static func drawParquet() -> UIImage {
        Paint.draw(width: 512, height: 512) { c, size in
            var dice = Dice(seed: 91)
            // Six lames de noyer dans la largeur ; chacune est faite de deux planches mises bout à bout.
            let lames: Int = 6
            let w: CGFloat = size.width / CGFloat(lames)
            for i in 0..<lames {
                let x: CGFloat = CGFloat(i) * w
                let cut: CGFloat = dice.next() * size.height
                for piece in 0..<2 {
                    let tone: CGFloat = 0.8 + dice.next() * 0.4
                    let from: CGFloat = piece == 0 ? 0 : cut
                    let to: CGFloat = piece == 0 ? cut : size.height
                    c.setFillColor(UIColor(red: 0.27 * tone, green: 0.185 * tone, blue: 0.14 * tone, alpha: 1).cgColor)
                    c.fill(CGRect(x: x, y: from, width: w, height: to - from))
                }
                // Le fil du bois
                for _ in 0..<18 {
                    let vein: CGFloat = x + dice.next() * w
                    c.setStrokeColor(UIColor(red: 0.08, green: 0.05, blue: 0.04, alpha: 0.06 + dice.next() * 0.12).cgColor)
                    c.setLineWidth(1 + dice.next() * 1.5)
                    c.move(to: CGPoint(x: vein, y: 0))
                    c.addLine(to: CGPoint(x: vein + (dice.next() - 0.5) * 5, y: size.height))
                    c.strokePath()
                }
                // Le joint entre deux lames, et entre les deux planches
                c.setFillColor(UIColor(red: 0.05, green: 0.035, blue: 0.035, alpha: 0.9).cgColor)
                c.fill(CGRect(x: x - 1.5, y: 0, width: 3, height: size.height))
                c.fill(CGRect(x: x, y: cut, width: w, height: 2.5))
            }
        }
    }

    private static func drawWallpaper() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor(hex: 0x1B274B).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            // De fines rayures, ton sur ton
            c.setFillColor(UIColor(hex: 0x6F86C8, alpha: 0.07).cgColor)
            var x: CGFloat = 0
            while x < size.width {
                c.fill(CGRect(x: x, y: 0, width: 2, height: size.height))
                x += 32
            }
        }
    }

    /// Les étoiles phosphorescentes, sur fond noir : l'image d'émission des murs de côté.
    private static func drawStars() -> UIImage {
        Paint.draw(width: 512, height: 512) { c, size in
            c.setFillColor(UIColor.black.cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            var dice = Dice(seed: 5)
            for _ in 0..<15 {
                let cx: CGFloat = 36 + dice.next() * (size.width - 72)
                let cy: CGFloat = 36 + dice.next() * (size.height - 72)
                let radius: CGFloat = 6 + dice.next() * 9
                let turn: CGFloat = dice.next() * 2 * CGFloat.pi
                // Un halo, puis l'étoile à cinq branches
                let halo: CGFloat = radius * 1.9
                c.setFillColor(UIColor(red: 0.6, green: 1, blue: 0.55, alpha: 0.1).cgColor)
                c.fillEllipse(in: CGRect(x: cx - halo, y: cy - halo, width: halo * 2, height: halo * 2))
                c.setFillColor(UIColor(red: 0.8, green: 1, blue: 0.62, alpha: 1).cgColor)
                c.beginPath()
                for k in 0..<10 {
                    let angle: CGFloat = turn + CGFloat(k) * CGFloat.pi / 5
                    let reach: CGFloat = k % 2 == 0 ? radius : radius * 0.46
                    let p = CGPoint(x: cx + cos(angle) * reach, y: cy + sin(angle) * reach)
                    if k == 0 { c.move(to: p) } else { c.addLine(to: p) }
                }
                c.closePath()
                c.fillPath()
            }
        }
    }

    private static func drawRug() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            // Des anneaux, du bord vers le centre : la part du rayon, puis la couleur.
            let rings: [(CGFloat, UInt32)] = [(1.0, 0xD9CDB6), (0.93, 0x34446E), (0.74, 0xB5653A), (0.68, 0x34446E), (0.46, 0xD9CDB6),
                                              (0.4, 0x4A5C8C), (0.16, 0xE0B66A)]
            c.setFillColor(UIColor(hex: 0xD9CDB6).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            let half: CGFloat = size.width / 2
            for (part, hex) in rings {
                let r: CGFloat = half * part
                c.setFillColor(UIColor(hex: hex).cgColor)
                c.fillEllipse(in: CGRect(x: half - r, y: half - r, width: r * 2, height: r * 2))
            }
        }
    }

    private static func drawQuilt() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor(hex: 0xC46F45).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            // Le matelassage : des losanges piqués
            c.setStrokeColor(UIColor(hex: 0x7E3F26, alpha: 0.7).cgColor)
            c.setLineWidth(3)
            var offset: CGFloat = -size.height
            while offset < size.width {
                c.move(to: CGPoint(x: offset, y: 0))
                c.addLine(to: CGPoint(x: offset + size.height, y: size.height))
                c.move(to: CGPoint(x: offset + size.height, y: 0))
                c.addLine(to: CGPoint(x: offset, y: size.height))
                offset += 48
            }
            c.strokePath()
        }
    }
}
