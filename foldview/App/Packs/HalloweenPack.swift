import Projection
import SceneKit
import UIKit
import simd

/// Le grenier hanté (gentil) : plancher sombre, murs de planches violet nuit, une toile d'araignée dans l'angle du
/// fond à gauche et son araignée au bout d'un fil, trois citrouilles sculptées dont l'intérieur vacille, des bougies,
/// un chaudron qui fume dans le coin de devant à gauche, et un petit fantôme en drap qui flotte près du mur du fond,
/// à droite. La pièce est sombre : ce sont les citrouilles qui l'éclairent. Tout est dessiné en code.
final class HalloweenDecor: Decor {
    let node = SCNNode()

    /// La matière lumineuse du visage de chaque citrouille, et les lampes des deux plus grosses (dans le même ordre).
    private var glows: [SCNMaterial] = []
    private var lamps: [SCNNode] = []
    private var flames: [SCNNode] = []
    /// Les volutes du chaudron, et l'endroit d'où elles partent.
    private var puffs: [SCNNode] = []
    private var smokeFoot = Vec3(0, 0, 0)
    private var ghost: SCNNode?
    private var ghostHome = Vec3(0, 0, 0)
    private var ghostPose = simd_quatf(angle: 0, axis: Vec3(0, 1, 0))
    private var spider: SCNNode?
    private var spiderHome = Vec3(0, 0, 0)
    private var unit: Float = 0.08
    private var lampLevel: CGFloat = 300
    private var light = RoomLight()

    // Les images sont dessinées une fois pour toutes.
    private static let planks = Season.planks(lames: 4, tone: UIColor(hex: 0x4A362C), grain: UIColor(hex: 0x1E130E),
                                              joint: UIColor(hex: 0x120B08, alpha: 0.9), seed: 31)
    private static let boards = HalloweenDecor.drawBoards()
    private static let rind = HalloweenDecor.drawRind()
    private static let web = HalloweenDecor.drawWeb()
    private static let puff = HalloweenDecor.drawPuff()

    // MARK: Construire

    func layout(_ anchors: RoomAnchors) {
        node.childNodes.forEach { $0.removeFromParentNode() }
        glows = []
        lamps = []
        flames = []
        puffs = []
        ghost = nil
        spider = nil
        let b = anchors.box
        guard b.width > 0.005, b.depth > 0.005, b.height > 0.005 else { return }
        // La taille de référence : tout est proportionné au petit côté de la pièce.
        let u: Float = anchors.unit
        unit = u

        // Les murs et le sol. Une image couvre les trois quarts du petit côté de la pièce.
        let wall = Paint.image(HalloweenDecor.boards, tile: true)
        node.addChildNode(Build.shell(anchors, floor: Paint.image(HalloweenDecor.planks, tile: true), back: wall, sides: wall, tile: u * 0.75))

        // Tout ce qui ne bouge pas est réuni ici, puis aplati : une seule géométrie par matière.
        let props = SCNNode()
        Season.skirting(anchors, height: u * 0.04, thick: u * 0.012, material: Paint.matte(UIColor(hex: 0x1A122C)), into: props)

        // Les coins dont partent les objets : le fond à gauche, le devant à droite, le devant à gauche.
        let backLeft = Vec3(b.minX, b.floorY, b.backZ), frontRight = Vec3(b.maxX, b.floorY, b.frontZ)
        let frontLeft = Vec3(b.minX, b.floorY, b.frontZ)

        // Les citrouilles : la grosse et la petite au fond à gauche, la moyenne devant à droite. Chacune regarde le
        // milieu de la pièce.
        let reach: Float = max(b.width, b.depth) * 0.9
        let skin = Paint.image(HalloweenDecor.rind)
        addPumpkin(radius: u * 0.12, at: backLeft + Vec3(0.17, 0, 0.18) * u, turn: 0.5, skin: skin, lampReach: reach, to: props)
        addPumpkin(radius: u * 0.085, at: frontRight + Vec3(-0.14, 0, -0.22) * u, turn: -0.55, skin: skin, lampReach: reach, to: props)
        addPumpkin(radius: u * 0.06, at: backLeft + Vec3(0.375, 0, 0.11) * u, turn: 0.25, skin: skin, lampReach: nil, to: props)

        // Les bougies, près des citrouilles
        let ivory = Paint.matte(UIColor(hex: 0xE9E1CF)), plum = Paint.matte(UIColor(hex: 0x6A4A9C))
        flames.append(Season.candle(at: backLeft + Vec3(0.07, 0, 0.34) * u, radius: u * 0.02, height: u * 0.12, wax: ivory, into: props))
        flames.append(Season.candle(at: backLeft + Vec3(0.475, 0, 0.085) * u, radius: u * 0.017, height: u * 0.085, wax: plum, into: props))
        flames.append(Season.candle(at: frontRight + Vec3(-0.29, 0, -0.14) * u, radius: u * 0.018, height: u * 0.07, wax: ivory, into: props))
        flames.forEach { node.addChildNode($0) }

        addCauldron(at: frontLeft + Vec3(0.14, 0, -0.17) * u, u: u, to: props)
        node.addChildNode(props.flat())

        // La toile d'araignée, dans l'angle du fond à gauche : elle descend de plus haut que ce qu'on voit du mur.
        let top: Float = min(b.ceilingY, b.floorY + b.height * anchors.backWallVisible * 1.03)
        let span: Float = min(u * 0.42, b.width * 0.4)
        let off: Float = u * 0.004
        let zw: Float = b.backZ + off, xw: Float = b.minX + off
        node.addChildNode(Season.decal(HalloweenDecor.web, corners: [Vec3(b.minX, top - span, zw), Vec3(b.minX + span, top - span, zw),
                                                                     Vec3(b.minX + span, top, zw), Vec3(b.minX, top, zw)]))
        node.addChildNode(Season.decal(HalloweenDecor.web, corners: [Vec3(xw, top - span, b.backZ), Vec3(xw, top - span, b.backZ + span),
                                                                     Vec3(xw, top, b.backZ + span), Vec3(xw, top, b.backZ)]))
        addSpider(at: Vec3(b.minX + u * 0.31, top - u * 0.2, b.backZ + u * 0.03), u: u)

        // Le fantôme, près du mur du fond, à droite : il flotte au-dessus de l'enceinte.
        addGhost(at: Vec3(b.maxX - u * 0.15, b.floorY + u * 0.3, b.backZ + u * 0.13), u: u)

        apply(light)
    }

    /// Une citrouille sculptée posée en `foot`, tournée de `turn` autour de la verticale et penchée en arrière pour
    /// qu'on lise son visage d'en haut. Le corps rejoint les objets fixes ; le visage reste à part, car sa matière
    /// vacille dans `update`. `lampReach` : la portée de sa lampe, ou `nil` si elle n'en a pas.
    private func addPumpkin(radius r: Float, at foot: Vec3, turn: Float, skin: SCNMaterial, lampReach: Float?, to props: SCNNode) {
        let pose: simd_quatf = simd_quatf(angle: turn, axis: Vec3(0, 1, 0)) * simd_quatf(angle: -0.32, axis: Vec3(1, 0, 0))
        let center: Vec3 = foot + Vec3(0, r * 0.76, 0)
        // Le corps et la queue sont posés directement parmi les objets fixes, chacun à sa place dans la pièce : une
        // pièce rangée dans un nœud intermédiaire perdait sa position quand le tout est aplati.
        let shell = Season.ball(r, at: center, material: skin, segments: 24)
        shell.simdOrientation = pose
        shell.simdScale = Vec3(1, 0.78, 1)
        props.addChildNode(shell)
        let stalk = Season.cone(top: r * 0.07, bottom: r * 0.13, height: r * 0.3, at: center + pose.act(Vec3(0, r * 0.88, 0)),
                                material: Paint.matte(UIColor(hex: 0x4E5A2A)), segments: 8)
        stalk.simdOrientation = pose
        props.addChildNode(stalk)
        // Un point de la peau, un peu au-dessus : `a` autour de la citrouille (0 = en face), `e` vers le haut.
        func onSkin(_ a: Float, _ e: Float) -> Vec3 {
            Vec3(sin(a) * cos(e), sin(e) * 0.78, cos(a) * cos(e)) * (r * 1.035)
        }
        // Le visage : des triangles. Deux yeux, un nez…
        var cuts: [Vec3] = []
        for side in [-1, 1] as [Float] {
            cuts += [onSkin(side * 0.44, 0.18), onSkin(side * 0.14, 0.18), onSkin(side * 0.29, 0.46)]
        }
        cuts += [onSkin(-0.08, -0.02), onSkin(0.08, -0.02), onSkin(0, 0.12)]
        // … et un sourire : un croissant découpé en bandes. `depth` : de combien le bord descend au milieu.
        let steps: Int = 6
        func lip(_ i: Int, _ depth: Float) -> Vec3 {
            let s: Float = Float(i) / Float(steps) * 2 - 1
            return onSkin(s * 0.52, -0.16 - depth * (1 - s * s))
        }
        for i in 0..<steps {
            cuts += [lip(i, 0.08), lip(i + 1, 0.08), lip(i + 1, 0.3)]
            cuts += [lip(i, 0.08), lip(i + 1, 0.3), lip(i, 0.3)]
        }
        // Sa matière : un fond orange sombre, plus une lueur jaune dont `update` règle la force.
        let glow = SCNMaterial()
        glow.lightingModel = .constant
        glow.diffuse.contents = UIColor(hex: 0x8A3300)
        glow.emission.contents = UIColor(hex: 0xFFB52E)
        let face = Season.sheet(cuts, material: glow)
        face.simdPosition = center
        face.simdOrientation = pose
        face.castsShadow = false
        node.addChildNode(face)
        glows.append(glow)
        // La lampe, juste devant le visage : la lumière semble sortir de la citrouille et se répand sur le plancher.
        guard let lampReach else { return }
        let lamp = Build.lamp(color: UIColor(hex: 0xFF8A2A), intensity: 300, reach: lampReach, at: center + pose.act(Vec3(0, r * 0.2, r * 1.5)))
        node.addChildNode(lamp)
        lamps.append(lamp)
    }

    /// Le chaudron : une panse de fonte sur trois pieds, un bord, un bouillon vert qui luit, et quatre volutes qui montent.
    private func addCauldron(at foot: Vec3, u: Float, to props: SCNNode) {
        let iron = Paint.gloss(UIColor(hex: 0x1B1A22), shine: 0.35)
        let pot = Season.ball(u * 0.09, at: foot + Vec3(0, u * 0.072, 0), material: iron, segments: 24)
        pot.simdScale = Vec3(1, 0.76, 1)
        props.addChildNode(pot)
        props.addChildNode(Season.ring(radius: u * 0.07, pipe: u * 0.012, at: foot + Vec3(0, u * 0.134, 0), material: iron))
        for k in 0..<3 {
            let a: Float = Float(k) * 2.094 + 0.5
            props.addChildNode(Season.cone(top: u * 0.014, bottom: u * 0.006, height: u * 0.03,
                                           at: foot + Vec3(cos(a) * 0.055, 0.012, sin(a) * 0.055) * u, material: iron, segments: 8))
        }
        // Le bouillon affleure sous le bord ; deux bulles à sa surface.
        let brew = Paint.glow(UIColor(hex: 0x7DF08A))
        props.addChildNode(Build.cylinder(radius: u * 0.062, height: u * 0.02, at: foot + Vec3(0, u * 0.133, 0), material: brew))
        let foam = Paint.glow(UIColor(hex: 0xD6FFD0))
        props.addChildNode(Season.ball(u * 0.012, at: foot + Vec3(0.02, 0.143, 0.012) * u, material: foam, segments: 10))
        props.addChildNode(Season.ball(u * 0.008, at: foot + Vec3(-0.025, 0.143, -0.01) * u, material: foam, segments: 8))

        // La fumée : quatre petits plans translucides, penchés vers le spectateur, que `update` fait monter.
        smokeFoot = foot + Vec3(0, u * 0.15, 0)
        let plane = SCNPlane(width: CGFloat(u * 0.11), height: CGFloat(u * 0.11))
        let mist = Paint.image(HalloweenDecor.puff)
        mist.isDoubleSided = true
        mist.writesToDepthBuffer = false
        plane.materials = [mist]
        for _ in 0..<4 {
            let puff = SCNNode(geometry: plane)
            puff.simdOrientation = simd_quatf(angle: -0.6, axis: Vec3(1, 0, 0))
            puff.castsShadow = false
            puff.renderingOrder = 6
            puff.opacity = 0
            node.addChildNode(puff)
            puffs.append(puff)
        }
    }

    /// Le fantôme : un drap blanc à l'ourlet bosselé, deux petits bras, deux yeux, une bouche ronde.
    private func addGhost(at home: Vec3, u: Float) {
        let sheet = Paint.matte(UIColor(hex: 0xF4F1FA))
        // Il luit un peu : on le distingue encore quand la pièce est presque noire.
        sheet.emission.contents = UIColor(white: 0.2, alpha: 1)
        let ink = Paint.matte(UIColor(hex: 0x1B1730))
        let figure = SCNNode()
        let capsule = SCNCapsule(capRadius: CGFloat(u * 0.055), height: CGFloat(u * 0.16))
        capsule.radialSegmentCount = 20
        capsule.materials = [sheet]
        let body = SCNNode(geometry: capsule)
        body.simdPosition = Vec3(0, u * 0.095, 0)
        figure.addChildNode(body)
        for k in 0..<7 {
            let a: Float = Float(k) / 7 * 2 * Float.pi
            figure.addChildNode(Season.ball(u * 0.023, at: Vec3(cos(a) * 0.04, 0.02, sin(a) * 0.04) * u, material: sheet, segments: 10))
        }
        for side in [-1, 1] as [Float] {
            let arm = Season.ball(u * 0.022, at: Vec3(side * 0.058, 0.09, 0.012) * u, material: sheet, segments: 10)
            arm.simdScale = Vec3(0.8, 1.3, 0.8)
            figure.addChildNode(arm)
            let eye = Season.ball(u * 0.011, at: Vec3(side * 0.02, 0.125, 0.05) * u, material: ink, segments: 10)
            eye.simdScale = Vec3(0.8, 1.25, 0.5)
            figure.addChildNode(eye)
        }
        let mouth = Season.ball(u * 0.008, at: Vec3(0, 0.098, 0.054) * u, material: ink, segments: 8)
        mouth.simdScale = Vec3(1.3, 0.8, 0.5)
        figure.addChildNode(mouth)
        // Il regarde le milieu de la pièce, la tête un peu en arrière.
        let spirit = figure.flat()
        ghostHome = home
        ghostPose = simd_quatf(angle: -0.45, axis: Vec3(0, 1, 0)) * simd_quatf(angle: -0.25, axis: Vec3(1, 0, 0))
        spirit.simdPosition = home
        spirit.simdOrientation = ghostPose
        node.addChildNode(spirit)
        ghost = spirit
    }

    /// L'araignée, pendue à son fil devant le mur du fond. Le fil monte plus haut que ce qu'on voit.
    private func addSpider(at home: Vec3, u: Float) {
        let ink = Paint.gloss(UIColor(hex: 0x15131C), shine: 0.4)
        let figure = SCNNode()
        figure.addChildNode(Season.rod(from: Vec3(0, 0, 0), to: Vec3(0, u * 0.3, 0), radius: u * 0.0016, material: Paint.matte(UIColor(hex: 0xD8D4E6))))
        figure.addChildNode(Season.ball(u * 0.016, at: Vec3(0, 0, 0), material: ink, segments: 10))
        figure.addChildNode(Season.ball(u * 0.009, at: Vec3(0, -u * 0.018, 0), material: ink, segments: 8))
        // Quatre tiges qui traversent le corps : huit pattes.
        for angle in [-0.9, -0.3, 0.3, 0.9] as [Float] {
            let reach: Vec3 = Vec3(cos(angle), sin(angle), 0) * (u * 0.032)
            figure.addChildNode(Season.rod(from: -reach, to: reach, radius: u * 0.002, material: ink))
        }
        let hanging = figure.flat()
        hanging.castsShadow = false
        hanging.simdPosition = home
        spiderHome = home
        node.addChildNode(hanging)
        spider = hanging
    }

    // MARK: Où poser les objets

    func spots(_ anchors: RoomAnchors) -> [Slot: Placement] {
        let visible: Float = anchors.backWallVisible
        // L'aquarium se pose entre la grosse citrouille et le chaudron, sans toucher le mur gauche.
        let aquarium: Float = max(0.2, anchors.unit * 0.24 / max(0.001, anchors.width))
        return [
            .clock: .floor(0.5, 0.55),
            .aquarium: .floor(aquarium, 0.52, scale: 0.9),
            // Le sablier laisse le coin de devant au chaudron.
            .focus: .floor(0.2, 0.34, scale: 0.8),
            .character: .floor(0.8, 0.54),
            .frames: .wall(.backWall, 0.44, visible * 0.5),
            .window: .wall(.backWall, 0.72, visible * 0.5),
        ]
    }

    // MARK: Vivre

    func apply(_ light: RoomLight) {
        self.light = light
        // Plus la pièce est sombre, plus les citrouilles comptent.
        let dark: Float = max(0, min(1, 1.1 - light.brightness))
        lampLevel = CGFloat(180 + 420 * dark)
        for lamp in lamps { lamp.light?.intensity = lampLevel }
    }

    func update(_ frame: RoomFrame) {
        // L'intérieur des citrouilles vacille : la lueur du visage et, pour les deux grosses, la lampe.
        for (i, glow) in glows.enumerated() {
            let k: Float = 0.68 + 0.32 * Season.waver(frame.time * 0.6, Double(i) * 1.9)
            glow.emission.intensity = CGFloat(k)
            if i < lamps.count { lamps[i].light?.intensity = lampLevel * CGFloat(0.7 + 0.4 * k) }
        }
        for (i, flame) in flames.enumerated() { Season.dance(flame, time: frame.time, phase: Double(i) * 2.3) }
        // La fumée : chaque volute monte, grossit et s'efface, puis repart du chaudron.
        for (i, puff) in puffs.enumerated() {
            let turn: Double = frame.time * 0.11 + Double(i) * 0.25
            let p: Float = Float(turn - turn.rounded(.down))
            let drift: Float = Float(sin(frame.time * 0.5 + Double(i) * 1.9)) * 0.025
            puff.simdPosition = smokeFoot + Vec3(drift * p, p * 0.2, -p * 0.04) * unit
            puff.simdScale = Vec3(repeating: 0.55 + p * 0.9)
            puff.opacity = CGFloat(sin(p * Float.pi) * 0.42)
        }
        // Le fantôme flotte lentement, en se balançant.
        if let ghost {
            let sway: Float = Float(sin(frame.time * 0.31))
            let bob: Float = Float(sin(frame.time * 0.53 + 1.2))
            ghost.simdPosition = ghostHome + Vec3(sway * 0.04, bob * 0.022, 0) * unit
            ghost.simdOrientation = ghostPose * simd_quatf(angle: sway * 0.14, axis: Vec3(0, 0, 1))
        }
        // L'araignée monte et descend au bout de son fil.
        let climb: Float = Float(sin(frame.time * 0.4))
        spider?.simdPosition = spiderHome + Vec3(0, climb * 0.025 * unit, 0)
    }

    // MARK: Les images

    /// Les murs : de larges planches peintes en violet nuit, chacune d'un ton à peine différent, et quelques taches.
    private static func drawBoards() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor(hex: 0x2B1F47).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            var dice = Season.Dice(41)
            for i in 0..<4 {
                c.setFillColor(UIColor(white: dice.next() > 0.5 ? 1 : 0, alpha: 0.05).cgColor)
                c.fill(CGRect(x: CGFloat(i) * 64, y: 0, width: 64, height: size.height))
                c.setFillColor(UIColor(hex: 0x120B22, alpha: 0.7).cgColor)
                c.fill(CGRect(x: CGFloat(i) * 64, y: 0, width: 2.5, height: size.height))
            }
            c.setFillColor(UIColor(hex: 0x4A3A78, alpha: 0.06).cgColor)
            for _ in 0..<60 {
                let r: CGFloat = 3 + dice.next() * 14
                let x: CGFloat = dice.next() * size.width, y: CGFloat = dice.next() * size.height
                c.fillEllipse(in: CGRect(x: x, y: y, width: r, height: r * 1.6))
            }
        }
    }

    /// La peau d'une citrouille, enroulée autour d'une boule : dix côtes d'un pôle à l'autre, un reflet sur chacune.
    private static func drawRind() -> UIImage {
        Paint.draw(width: 256, height: 128) { c, size in
            c.setFillColor(UIColor(hex: 0xE5741B).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            let ribs: Int = 10
            let w: CGFloat = size.width / CGFloat(ribs)
            for i in 0..<ribs {
                c.setFillColor(UIColor(hex: 0xFF9A3C, alpha: 0.35).cgColor)
                c.fill(CGRect(x: (CGFloat(i) + 0.3) * w, y: 0, width: w * 0.4, height: size.height))
                c.setFillColor(UIColor(hex: 0x8F3D0C, alpha: 0.55).cgColor)
                c.fill(CGRect(x: CGFloat(i) * w - 2, y: 0, width: 4, height: size.height))
            }
            // Le dessus et le dessous, plus sombres
            c.setFillColor(UIColor(hex: 0x7A3208, alpha: 0.35).cgColor)
            c.fill(CGRect(x: 0, y: 0, width: size.width, height: 10))
            c.fill(CGRect(x: 0, y: size.height - 14, width: size.width, height: 14))
        }
    }

    /// Un quart de toile d'araignée : les rayons partent du coin en haut à gauche de l'image. Le fond est transparent.
    private static func drawWeb() -> UIImage {
        Paint.draw(width: 256, height: 256, opaque: false) { c, size in
            let spokes: Int = 6
            func point(_ k: Int, _ radius: CGFloat) -> CGPoint {
                let angle: CGFloat = CGFloat(k) / CGFloat(spokes - 1) * CGFloat.pi / 2
                return CGPoint(x: cos(angle) * radius, y: sin(angle) * radius)
            }
            c.setStrokeColor(UIColor(white: 1, alpha: 0.7).cgColor)
            c.setLineCap(.round)
            c.setLineWidth(2)
            for k in 0..<spokes {
                c.move(to: CGPoint(x: 0, y: 0))
                c.addLine(to: point(k, size.width))
            }
            c.strokePath()
            // Les fils tendus d'un rayon à l'autre pendent un peu vers le coin.
            c.setLineWidth(1.5)
            for ring in 1...5 {
                let radius: CGFloat = CGFloat(ring) * 46
                for k in 0..<(spokes - 1) {
                    let a: CGPoint = point(k, radius), b: CGPoint = point(k + 1, radius)
                    c.move(to: a)
                    c.addQuadCurve(to: b, control: CGPoint(x: (a.x + b.x) * 0.43, y: (a.y + b.y) * 0.43))
                }
            }
            c.strokePath()
        }
    }

    /// Une volute : des disques de plus en plus petits, à peine opaques, pour que le bord s'estompe.
    private static func drawPuff() -> UIImage {
        Paint.draw(width: 64, height: 64, opaque: false) { c, size in
            c.setFillColor(UIColor(hex: 0xDCE6DA, alpha: 0.07).cgColor)
            for i in 0..<14 {
                let r: CGFloat = size.width / 2 * (1 - CGFloat(i) / 14)
                c.fillEllipse(in: CGRect(x: size.width / 2 - r, y: size.height / 2 - r, width: r * 2, height: r * 2))
            }
        }
    }
}

// MARK: - Le pack

extension Pack {
    static let halloween = Pack(
        id: "halloween", name: T("Halloween", "Halloween"),
        blurb: T("Un grenier hanté, mais gentil : des citrouilles qui vacillent, un chaudron, et des chauves-souris quand le minuteur sonne.",
                 "A haunted (but friendly) attic: flickering pumpkins, a cauldron, and bats when the timer rings."),
        symbol: "moon.stars",
        decors: [DecorEntry(id: "halloween", name: T("Grenier hanté", "Haunted attic"), symbol: "moon.stars", access: .pack("halloween"),
                            mood: RoomLight(brightness: 0.62, warmth: 0.25, azimuth: 0.6, height: 0.8), make: { HalloweenDecor() })],
        effects: [EffectEntry(id: "bats", name: T("Chauves-souris", "Bats"), symbol: "moon.haze", access: .pack("halloween"))])
}
