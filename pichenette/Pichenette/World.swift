import SceneKit
import SwiftUI
import UIKit

// MARK: - La scène 3D
//
// Une mailloche de fête foraine : un socle, un coussin qu'on frappe, une tour graduée de 0 à 10 g, un palet
// qui monte le long de la tour et une cloche tout en haut. Les ampoules des montants s'allument au passage
// du palet. Le décor autour dépend de l'ambiance (`Ambiance`).
//
// La caméra regarde d'abord la tour entière, de loin, pour qu'on voie le palet grimper ; à l'arrivée elle
// s'approche du palet pour le résultat.

final class World: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let cameraNode = SCNNode()

    /// Le chiffre qui monte avec le palet, en g. Appelé sur le fil principal.
    var onLevel: ((Double) -> Void)?
    /// Le palet a touché la cloche. Appelé sur le fil principal.
    var onBell: (() -> Void)?
    /// Le palet est arrivé. Appelé sur le fil principal.
    var onApex: (() -> Void)?

    private var ambiance: Ambiance
    private let rig = SCNNode()
    /// Tout le décor : vidé et remonté quand l'ambiance change.
    private let stage = SCNNode()
    private let weather = SCNNode()
    private let stars = SCNNode()
    private let skyMaterial = SCNMaterial()
    private let ambientLight = SCNLight()
    private let sunLight = SCNLight()

    private var puck = SCNNode()
    private var plate = SCNNode()
    private var ring = SCNNode()
    private var bell = SCNNode()
    private var dustNode = SCNNode()
    private var confettiNode = SCNNode()
    private var bulbs: [SCNNode] = []
    private var bulbOn = SCNMaterial()
    private var bulbOff = SCNMaterial()
    private var lit = 0

    private enum Mode { case idle, rising, apex }
    private var mode: Mode = .idle
    private var start: TimeInterval = 0
    private var force = 0.0
    private var duration = 1.0
    private var freeze: Double?
    private var rang = false
    private var lift: Float = 0
    private var squash: Float = 0
    private var zoom: Float = 0
    private var lastTime: TimeInterval = 0
    private var lastReport: TimeInterval = 0

    // Les ordres du jeu (fil principal) sont exécutés au début de l'image suivante (fil du rendu).
    private var commands: [(TimeInterval) -> Void] = []
    private let lock = NSLock()

    /// Le bas de la graduation (0 g) et sa longueur jusqu'à la cloche.
    private static let trackBase: Float = 0.9
    private static let trackLength = Float(Scale.top * Scale.unit)

    init(ambiance: Ambiance) {
        self.ambiance = ambiance
        super.init()
        buildCamera()
        buildLights()
        scene.rootNode.addChildNode(stage)
        build()
        place(time: 0, dt: 1.0 / 60)
    }

    // MARK: Les ordres du jeu

    /// Change de décor.
    func show(_ ambiance: Ambiance) {
        enqueue { [self] _ in
            self.ambiance = ambiance
            build()
        }
    }

    /// Le doigt vient de frapper : le coussin s'écrase et une onde part, tout de suite, avant même la mesure.
    func thump() {
        enqueue { [self] _ in
            squash = 1
            ring.removeAllActions()
            ring.scale = SCNVector3(1, 1, 1)
            ring.opacity = 0.95
            let spread = SCNAction.group([.scale(to: 3.6, duration: 0.5), .fadeOut(duration: 0.5)])
            spread.timingMode = .easeOut
            ring.runAction(spread)
        }
    }

    /// Le palet part pour un choc de `g`. `freeze` fige la montée à cette fraction (captures d'écran).
    func launch(g: Double, freeze: Double? = nil) {
        enqueue { [self] time in
            force = max(0, g)
            duration = Scale.duration(for: force)
            start = time
            self.freeze = freeze
            rang = false
            mode = .rising
            dustNode.removeAllParticleSystems()
            dustNode.addParticleSystem(World.dust(strong: force > 1))
        }
    }

    /// Le palet retombe ; la caméra recule toute seule.
    func reset() {
        enqueue { [self] _ in mode = .idle }
    }

    private func enqueue(_ command: @escaping (TimeInterval) -> Void) {
        lock.lock(); commands.append(command); lock.unlock()
    }

    // MARK: Chaque image

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        lock.lock(); let todo = commands; commands.removeAll(); lock.unlock()
        todo.forEach { $0(time) }
        let dt = lastTime == 0 ? 1.0 / 60 : min(0.05, max(0, time - lastTime))
        lastTime = time
        place(time: time, dt: Float(dt))
    }

    private func place(time: TimeInterval, dt: Float) {
        switch mode {
        case .idle:
            // Le palet retombe vite au pied de la tour.
            lift += (0 - lift) * min(1, dt * 9)
            if lift < 0.01 { lift = 0 }
        case .rising:
            var u = (time - start) / duration
            if let freeze { u = min(u, freeze) }
            u = min(1, max(0, u))
            let k = 1 - u
            let level = force * (1 - k * k * k)
            lift = min(World.trackLength, Float(level * Scale.unit))
            if time - lastReport > 1.0 / 30 {
                lastReport = time
                let report = onLevel
                DispatchQueue.main.async { report?(level) }
            }
            if level >= Scale.top && !rang {
                rang = true
                ringBell()
            }
            if u >= 1 {
                mode = .apex
                let done = onApex
                DispatchQueue.main.async { done?() }
            }
        case .apex:
            break
        }

        // Le coussin s'écrase sous le coup puis se redresse.
        squash = max(0, squash - dt * 5)
        plate.scale = SCNVector3(1 + 0.12 * squash, 1 - 0.5 * squash, 1 + 0.12 * squash)
        puck.position.y = World.trackBase + lift

        // Les ampoules s'allument jusqu'à la hauteur du palet (une paire par g).
        let wanted = lift > 0.05 ? min(bulbs.count / 2, Int(lift / Float(Scale.unit)) + 1) : 0
        if wanted != lit {
            for (i, bulb) in bulbs.enumerated() {
                let on = i / 2 < wanted
                if (i / 2 < lit) != on { bulb.geometry?.materials = [on ? bulbOn : bulbOff] }
            }
            lit = wanted
        }

        // La caméra : de loin pendant la montée, tout près du palet à l'arrivée.
        let target: Float = mode == .apex ? 1 : 0
        zoom += (target - zoom) * min(1, dt * 3.2)
        let nearY = World.trackBase + lift + 1.5
        cameraNode.position = SCNVector3(0, 14 + (nearY - 14) * zoom, 50 + (13 - 50) * zoom)
        cameraNode.eulerAngles.x = -(2 + 2 * zoom) * .pi / 180
        rig.eulerAngles.y = sin(Float(time) * 0.22) * 0.13
    }

    private func ringBell() {
        let swing = SCNAction.sequence([.rotateTo(x: 0, y: 0, z: 0.35, duration: 0.07), .rotateTo(x: 0, y: 0, z: -0.3, duration: 0.14),
                                        .rotateTo(x: 0, y: 0, z: 0.2, duration: 0.14), .rotateTo(x: 0, y: 0, z: -0.1, duration: 0.14),
                                        .rotateTo(x: 0, y: 0, z: 0, duration: 0.12)])
        bell.runAction(swing)
        confettiNode.removeAllParticleSystems()
        confettiNode.addParticleSystem(World.confetti())
        let done = onBell
        DispatchQueue.main.async { done?() }
    }

    // MARK: L'icône

    /// L'icône de l'app, rendue depuis la vraie scène : le palet qui frappe la cloche (captures : `-shot icon`).
    static func iconImage() -> UIImage {
        let world = World(ambiance: .fair)
        world.lift = World.trackLength
        world.mode = .apex
        world.place(time: 0, dt: 1.0 / 60)
        world.bell.eulerAngles.z = 0.3

        // Des confettis figés autour de la cloche (les particules ne se figent pas).
        var dice = Dice(seed: 4)
        let colors: [UInt32] = [0xFF5A4E, 0xFFC83D, 0x3DD6A3, 0x9B5DE5, 0xFFFFFF, 0x4DB8FF]
        for i in 0..<46 {
            let piece = World.flat(SCNBox(width: 0.22, height: 0.22, length: 0.02, chamferRadius: 0), UIColor(hex: colors[i % colors.count]))
            let angle = dice.next() * 2 * .pi
            let reach = 1.3 + dice.next() * 2.6
            piece.position = SCNVector3(cos(angle) * reach, World.trackBase + World.trackLength + 1.2 + sin(angle) * reach * 0.8, 0.6 + dice.next() * 1.5)
            piece.eulerAngles = SCNVector3(dice.next() * 3, dice.next() * 3, dice.next() * 3)
            world.stage.addChildNode(piece)
        }

        world.rig.eulerAngles.y = 0.32
        world.cameraNode.position = SCNVector3(0, 19.4, 8.6)
        world.cameraNode.eulerAngles.x = 7 * .pi / 180
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = world.scene
        renderer.pointOfView = world.cameraNode
        return renderer.snapshot(atTime: 0, with: CGSize(width: 1024, height: 1024), antialiasingMode: .multisampling4X)
    }

    // MARK: La caméra, le ciel, les lumières

    private func buildCamera() {
        let camera = SCNCamera()
        camera.fieldOfView = 50
        camera.zNear = 0.5
        camera.zFar = 2400
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 14, 50)
        rig.addChildNode(cameraNode)
        scene.rootNode.addChildNode(rig)

        // Le ciel : un panneau qui remplit l'image, loin derrière tout le reste.
        let distance: CGFloat = 1600
        let tall = 2 * distance * tan(25 * .pi / 180) * 1.02
        skyMaterial.lightingModel = .constant
        skyMaterial.diffuse.wrapT = .clamp
        skyMaterial.diffuse.wrapS = .clamp
        skyMaterial.writesToDepthBuffer = false
        skyMaterial.readsFromDepthBuffer = false
        let panel = SCNNode(geometry: SCNPlane(width: tall * 2, height: tall))
        panel.geometry?.materials = [skyMaterial]
        panel.position = SCNVector3(0, 0, Float(-distance))
        panel.renderingOrder = -1000
        panel.castsShadow = false
        cameraNode.addChildNode(panel)

        let starMaterial = SCNMaterial()
        starMaterial.lightingModel = .constant
        starMaterial.diffuse.contents = World.starImage()
        starMaterial.diffuse.wrapT = .repeat
        starMaterial.diffuse.wrapS = .repeat
        starMaterial.diffuse.contentsTransform = SCNMatrix4MakeScale(4, 1, 1)
        starMaterial.writesToDepthBuffer = false
        starMaterial.readsFromDepthBuffer = false
        starMaterial.blendMode = .alpha
        stars.geometry = SCNPlane(width: tall * 2, height: tall)
        stars.geometry?.materials = [starMaterial]
        stars.position = SCNVector3(0, 0, Float(-distance) + 5)
        stars.renderingOrder = -999
        stars.castsShadow = false
        cameraNode.addChildNode(stars)

        // La neige tombe devant la caméra.
        weather.position = SCNVector3(0, 16, -22)
        cameraNode.addChildNode(weather)
    }

    private func buildLights() {
        ambientLight.type = .ambient
        let ambientNode = SCNNode()
        ambientNode.light = ambientLight
        scene.rootNode.addChildNode(ambientNode)

        sunLight.type = .directional
        sunLight.castsShadow = true
        sunLight.shadowColor = UIColor(white: 0, alpha: 0.28)
        sunLight.shadowRadius = 3
        sunLight.shadowMapSize = CGSize(width: 2048, height: 2048)
        let sunNode = SCNNode()
        sunNode.light = sunLight
        sunNode.eulerAngles = SCNVector3(-0.95, 0.7, 0)
        scene.rootNode.addChildNode(sunNode)
    }

    // MARK: Monter le décor

    private func build() {
        stage.childNodes.forEach { $0.removeFromParentNode() }
        weather.removeAllParticleSystems()
        bulbs = []
        lit = 0
        puck = SCNNode(); plate = SCNNode(); ring = SCNNode(); bell = SCNNode()
        dustNode = SCNNode(); confettiNode = SCNNode()

        scene.background.contents = UIColor(hex: ambiance.sky.last?.1 ?? 0)
        skyMaterial.diffuse.contents = World.skyImage(ambiance.sky)
        stars.isHidden = !ambiance.stars
        ambientLight.color = UIColor(hex: ambiance.ambient.0)
        ambientLight.intensity = ambiance.ambient.1
        sunLight.color = UIColor(hex: ambiance.sun.0)
        sunLight.intensity = ambiance.sun.1

        buildGround()
        buildFair()
        buildStriker()
        buildTower()
        if ambiance.extra == .snow { weather.addParticleSystem(World.snow()) }
    }

    private func buildGround() {
        let a = ambiance
        let sea = World.node(SCNCylinder(radius: 1500, height: 0.2), a.sea, at: SCNVector3(0, -1.5, 0))
        sea.castsShadow = false
        stage.addChildNode(sea)
        let shore = SCNCylinder(radius: 40, height: 2.4)
        shore.radialSegmentCount = 72
        stage.addChildNode(World.node(shore, a.shore, at: SCNVector3(0, -1.45, 0)))
        let ground = SCNCylinder(radius: 37, height: 2.4)
        ground.radialSegmentCount = 72
        stage.addChildNode(World.node(ground, a.ground, at: SCNVector3(0, -1.2, 0)))

        // Des collines derrière, deux îlots au loin.
        for (x, z, r, h) in [(-17.0, -19.0, 10.0, 0.42), (15.0, -23.0, 12.0, 0.36), (-90.0, -190.0, 30.0, 0.3), (120.0, -260.0, 40.0, 0.26)] {
            let hill = World.node(SCNSphere(radius: CGFloat(r)), a.hill, at: SCNVector3(Float(x), r > 20 ? -1.4 : -0.3, Float(z)))
            hill.scale = SCNVector3(1, Float(h), 1)
            stage.addChildNode(hill)
        }

        // Les arbres : partout sauf dans l'axe de la caméra.
        var dice = Dice(seed: 7)
        var planted = 0
        while planted < 28 && a.trees != .none {
            let angle = dice.next() * 2 * .pi
            let radius = 9 + dice.next() * 24
            let x = cos(angle) * radius, z = sin(angle) * radius
            if z > -3 && abs(x) < 9 { continue }
            let tree: SCNNode
            switch a.trees {
            case .palm: tree = World.palm(a, lean: dice.next() - 0.5)
            default: tree = World.pine(a, dark: dice.next() > 0.5)
            }
            let tall = 0.9 + dice.next() * 0.9
            tree.scale = SCNVector3(tall, tall, tall)
            tree.position = SCNVector3(x, 0, z)
            tree.eulerAngles.y = dice.next() * 6
            stage.addChildNode(tree)
            planted += 1
        }

        // Des rochers ; sur la Lune, des cratères.
        let rock: UInt32 = a.trees == .none ? 0x8E929E : 0xA9B0BC
        for _ in 0..<12 {
            let angle = dice.next() * 2 * .pi
            let radius = 7 + dice.next() * 27
            let stone = World.node(SCNSphere(radius: CGFloat(0.3 + dice.next() * 0.6)), rock, at: SCNVector3(cos(angle) * radius, 0.05, sin(angle) * radius))
            stone.scale = SCNVector3(1.2, 0.6, 1)
            stage.addChildNode(stone)
        }
        if a.extra == .earth {
            for _ in 0..<16 {
                let angle = dice.next() * 2 * .pi
                let radius = 8 + dice.next() * 26
                let size = CGFloat(1 + dice.next() * 2.6)
                let x = cos(angle) * radius, z = sin(angle) * radius
                let rim = World.node(SCNTorus(ringRadius: size, pipeRadius: size * 0.12), 0xC9CDD6, at: SCNVector3(x, 0, z))
                rim.scale = SCNVector3(1, 0.5, 1)
                stage.addChildNode(rim)
                let pit = World.node(SCNCylinder(radius: size, height: 0.02), 0x8E929E, at: SCNVector3(x, 0.015, z))
                pit.castsShadow = false
                stage.addChildNode(pit)
            }
        }

        // Des nuages bas sur l'horizon.
        if let tint = a.clouds {
            for (x, y, z, s) in [(-60.0, 26.0, -150.0, 7.0), (55.0, 32.0, -190.0, 9.0), (-10.0, 44.0, -240.0, 9.0), (-130.0, 40.0, -260.0, 11.0), (130.0, 46.0, -280.0, 11.0)] {
                let cloud = World.cloud(seed: UInt64(abs(x) + y), tint: tint)
                cloud.position = SCNVector3(Float(x), Float(y), Float(z))
                cloud.scale = SCNVector3(Float(s), Float(s) * 0.75, Float(s))
                stage.addChildNode(cloud)
            }
        }

        // Ce qu'il y a dans le ciel.
        switch a.extra {
        case .sunset:
            let sun = World.flat(SCNSphere(radius: 70), UIColor(hex: 0xFFF0B8))
            sun.position = SCNVector3(-150, 18, -1100)
            stage.addChildNode(sun)
        case .bigMoon:
            let disc = World.flat(SCNSphere(radius: 40), UIColor(hex: 0xF4EEFF))
            disc.position = SCNVector3(-170, 196, -1100)
            stage.addChildNode(disc)
        case .earth:
            let ball = SCNSphere(radius: 60)
            ball.segmentCount = 64
            let surface = SCNMaterial()
            surface.lightingModel = .lambert
            surface.diffuse.contents = World.earthImage()
            surface.emission.contents = UIColor(white: 0.12, alpha: 1)
            ball.materials = [surface]
            let earth = SCNNode(geometry: ball)
            earth.position = SCNVector3(-150, 186, -1100)
            earth.castsShadow = false
            earth.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 90)))
            stage.addChildNode(earth)
        default:
            break
        }
    }

    /// Les chapiteaux et les ballons : la fête autour de la mailloche.
    private func buildFair() {
        let spots: [(Float, Float, Float)] = [(-11, -9, 1), (12, -13, 1.25)]
        for (i, colors) in ambiance.tents.enumerated() where i < spots.count {
            let (x, z, size) = spots[i]
            let tent = SCNNode()
            let wall = SCNCylinder(radius: 3, height: 2.6)
            wall.radialSegmentCount = 24
            tent.addChildNode(World.node(wall, colors.1, at: SCNVector3(0, 1.3, 0)))
            let roof = SCNCone(topRadius: 0.15, bottomRadius: 3.6, height: 2.8)
            roof.radialSegmentCount = 24
            tent.addChildNode(World.node(roof, colors.0, at: SCNVector3(0, 4, 0)))
            tent.addChildNode(World.node(SCNCylinder(radius: 0.05, height: 1.4), 0x14234B, at: SCNVector3(0, 6, 0)))
            tent.addChildNode(World.node(SCNBox(width: 0.9, height: 0.5, length: 0.04, chamferRadius: 0), colors.0, at: SCNVector3(0.47, 6.4, 0)))
            tent.addChildNode(World.node(SCNBox(width: 1.1, height: 1.8, length: 0.1, chamferRadius: 0), 0x14234B, at: SCNVector3(0, 0.9, 2.98)))
            tent.position = SCNVector3(x, 0, z)
            tent.scale = SCNVector3(size, size, size)
            stage.addChildNode(tent)
        }
        if ambiance.balloons {
            for (x, z, tall, color) in [(3.3, 1.2, 3.4, 0xFF5A4E), (3.8, 0.7, 4.1, 0xFFC83D), (3.0, 0.4, 4.6, 0x3DD6A3),
                                        (-3.4, 1.0, 3.7, 0x9B5DE5), (-3.9, 0.5, 4.4, 0x4DB8FF)] as [(Float, Float, Float, UInt32)] {
                stage.addChildNode(World.node(SCNCylinder(radius: 0.02, height: CGFloat(tall)), 0xFFFFFF, at: SCNVector3(x, tall / 2, z)))
                let balloon = World.node(SCNSphere(radius: 0.55), color, at: SCNVector3(x, tall + 0.5, z), shiny: true)
                balloon.scale = SCNVector3(1, 1.2, 1)
                stage.addChildNode(balloon)
            }
        }
        if ambiance.extra == .earth {
            // Un drapeau planté là.
            stage.addChildNode(World.node(SCNCylinder(radius: 0.05, height: 4), 0xDADDE4, at: SCNVector3(4.2, 2, 0.6)))
            stage.addChildNode(World.node(SCNBox(width: 1.6, height: 1, length: 0.04, chamferRadius: 0), 0xFF5A4E, at: SCNVector3(5.05, 3.5, 0.6)))
        }
    }

    // MARK: La mailloche

    /// Le socle et le coussin qu'on frappe.
    private func buildStriker() {
        let a = ambiance
        stage.addChildNode(World.node(SCNBox(width: 3.6, height: 0.6, length: 3.4, chamferRadius: 0.08), a.wood, at: SCNVector3(0, 0.3, 0.8)))

        // Le coussin : son origine est en bas, pour qu'il s'écrase vers le socle.
        let cushion = SCNCylinder(radius: 0.95, height: 0.34)
        cushion.radialSegmentCount = 40
        plate.addChildNode(World.node(cushion, 0xFFC83D, at: SCNVector3(0, 0.17, 0)))
        plate.addChildNode(World.node(SCNTorus(ringRadius: 0.95, pipeRadius: 0.08), 0xFF5A4E, at: SCNVector3(0, 0.17, 0)))
        plate.position = SCNVector3(0, 0.6, 1.5)
        stage.addChildNode(plate)

        // L'onde du coup.
        ring.geometry = SCNTorus(ringRadius: 1.2, pipeRadius: 0.06)
        ring.geometry?.materials = [World.constant(UIColor.white)]
        ring.position = SCNVector3(0, 0.75, 1.5)
        ring.opacity = 0
        ring.castsShadow = false
        stage.addChildNode(ring)

        dustNode.position = SCNVector3(0, 0.7, 1.5)
        stage.addChildNode(dustNode)
    }

    /// La tour : la planche, les bandes des rangs, la rainure du palet, les ampoules, les inscriptions, la cloche.
    private func buildTower() {
        let a = ambiance
        let base = World.trackBase, length = World.trackLength
        let top = base + length

        stage.addChildNode(World.node(SCNBox(width: 1.9, height: CGFloat(top + 0.5), length: 0.36, chamferRadius: 0.04), a.board,
                                      at: SCNVector3(0, (top + 0.5) / 2 + 0.3, -0.2)))
        for side in [-1, 1] as [Float] {
            stage.addChildNode(World.node(SCNBox(width: 0.16, height: CGFloat(top + 0.7), length: 0.46, chamferRadius: 0.03), a.rail,
                                          at: SCNVector3(side * 1.03, (top + 0.7) / 2 + 0.3, -0.2)))
        }

        // Une bande de couleur par rang, son nom à droite de la tour, son seuil à gauche.
        for (i, tier) in Tier.all.enumerated() {
            let low = base + Float(min(tier.floor, Scale.top) * Scale.unit)
            if tier.floor < Scale.top {
                let next = i + 1 < Tier.all.count ? Tier.all[i + 1].floor : Scale.top
                let high = base + Float(min(next, Scale.top) * Scale.unit)
                let band = SCNBox(width: 1.74, height: CGFloat(high - low - 0.06), length: 0.06, chamferRadius: 0)
                let node = a.glow ? World.flat(band, UIColor(hex: tier.color)) : World.node(band, tier.color, at: SCNVector3Zero)
                node.position = SCNVector3(0, (low + high) / 2, 0)
                stage.addChildNode(node)
            }
            let name = World.label(tier.name, size: 0.62, color: a.label)
            name.position = SCNVector3(1.35 - name.boundingBox.min.x * name.scale.x, low + 0.12, 0)
            stage.addChildNode(name)
            if tier.floor > 0 {
                let mark = World.label(Force.short(tier.floor), size: 0.5, color: a.label)
                mark.position = SCNVector3(-1.35 - mark.boundingBox.max.x * mark.scale.x, low + 0.04, 0)
                stage.addChildNode(mark)
                let line = World.flat(SCNBox(width: 2.5, height: 0.05, length: 0.02, chamferRadius: 0), UIColor(hex: a.label, alpha: 0.85))
                line.position = SCNVector3(0, low, 0.05)
                stage.addChildNode(line)
            }
        }

        // La rainure où glisse le palet.
        let groove = World.flat(SCNBox(width: 0.3, height: CGFloat(length + 0.5), length: 0.03, chamferRadius: 0), UIColor(hex: 0x14234B))
        groove.position = SCNVector3(0, base + length / 2, 0.045)
        stage.addChildNode(groove)

        // Le palet.
        let disc = SCNCylinder(radius: 0.38, height: 0.24)
        disc.radialSegmentCount = 36
        let body = World.node(disc, 0xFF5A4E, at: SCNVector3Zero, shiny: true)
        body.eulerAngles.x = .pi / 2
        puck.addChildNode(body)
        let cap = World.node(SCNCylinder(radius: 0.2, height: 0.28), 0xFFC83D, at: SCNVector3Zero, shiny: true)
        cap.eulerAngles.x = .pi / 2
        puck.addChildNode(cap)
        puck.position = SCNVector3(0, base, 0.2)
        stage.addChildNode(puck)

        // Les ampoules des montants : une paire par g.
        bulbOff = World.material(0x6E6650)
        bulbOn = World.constant(UIColor(hex: a.bulb))
        for k in 0...Int(Scale.top) {
            for side in [-1, 1] as [Float] {
                let lamp = SCNSphere(radius: 0.13)
                lamp.segmentCount = 16
                lamp.materials = [bulbOff]
                let node = SCNNode(geometry: lamp)
                node.position = SCNVector3(side * 1.03, base + Float(Double(k) * Scale.unit), 0.07)
                node.castsShadow = false
                stage.addChildNode(node)
                bulbs.append(node)
            }
        }

        // La cloche, pendue à sa potence : elle se balance autour de son attache.
        stage.addChildNode(World.node(SCNBox(width: 2.9, height: 0.3, length: 0.5, chamferRadius: 0.05), a.rail, at: SCNVector3(0, top + 2.15, -0.2)))
        let dome = World.node(SCNSphere(radius: 0.85), 0xFFC83D, at: SCNVector3(0, -0.95, 0), shiny: true)
        dome.scale = SCNVector3(1, 0.9, 1)
        bell.addChildNode(dome)
        bell.addChildNode(World.node(SCNTorus(ringRadius: 0.84, pipeRadius: 0.1), 0xE9A91C, at: SCNVector3(0, -1.2, 0), shiny: true))
        bell.addChildNode(World.node(SCNSphere(radius: 0.2), 0x3A4460, at: SCNVector3(0, -1.55, 0)))
        bell.addChildNode(World.node(SCNCylinder(radius: 0.07, height: 0.3), 0x3A4460, at: SCNVector3(0, -0.1, 0)))
        bell.position = SCNVector3(0, top + 2.05, 0.25)
        stage.addChildNode(bell)

        confettiNode.position = SCNVector3(0, top + 1, 0.6)
        stage.addChildNode(confettiNode)
    }

    // MARK: Les pièces

    private static func material(_ hex: UInt32, shiny: Bool = false) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = shiny ? .blinn : .lambert
        m.diffuse.contents = UIColor(hex: hex)
        if shiny {
            m.specular.contents = UIColor(white: 1, alpha: 0.5)
            m.shininess = 0.35
        }
        return m
    }

    /// Une matière qui ne prend pas la lumière : elle garde sa couleur, de jour comme de nuit.
    private static func constant(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = color
        m.isDoubleSided = true
        return m
    }

    private static func node(_ geometry: SCNGeometry, _ hex: UInt32, at position: SCNVector3, shiny: Bool = false) -> SCNNode {
        geometry.materials = [material(hex, shiny: shiny)]
        let n = SCNNode(geometry: geometry)
        n.position = position
        return n
    }

    private static func flat(_ geometry: SCNGeometry, _ color: UIColor) -> SCNNode {
        geometry.materials = [constant(color)]
        let n = SCNNode(geometry: geometry)
        n.castsShadow = false
        return n
    }

    private static func label(_ string: String, size: Float, color: UInt32) -> SCNNode {
        let text = SCNText(string: string, extrusionDepth: 0)
        let base = UIFont.systemFont(ofSize: 10, weight: .heavy)
        text.font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 10) } ?? base
        text.flatness = 0.1
        let n = flat(text, UIColor(hex: color))
        // Une lettre de corps 10 fait environ 7 unités de haut : on ramène à `size`.
        let s = size / 7
        n.scale = SCNVector3(s, s, s)
        return n
    }

    private static func pine(_ a: Ambiance, dark: Bool) -> SCNNode {
        let tree = SCNNode()
        let green = dark ? a.leafDark : a.leaf
        tree.addChildNode(node(SCNCylinder(radius: 0.18, height: 0.9), 0x8A5A3C, at: SCNVector3(0, 0.45, 0)))
        tree.addChildNode(node(SCNCone(topRadius: 0, bottomRadius: 0.95, height: 1.6), green, at: SCNVector3(0, 1.5, 0)))
        tree.addChildNode(node(SCNCone(topRadius: 0, bottomRadius: 0.7, height: 1.3), green, at: SCNVector3(0, 2.3, 0)))
        if a.trees == .snowyPine {
            // La neige sur les branches : un chapeau blanc sur chaque étage.
            tree.addChildNode(node(SCNCone(topRadius: 0, bottomRadius: 0.5, height: 0.92), 0xFFFFFF, at: SCNVector3(0, 2.52, 0)))
            tree.addChildNode(node(SCNCone(topRadius: 0.36, bottomRadius: 0.72, height: 0.5), 0xFFFFFF, at: SCNVector3(0, 1.72, 0)))
        }
        return tree
    }

    private static func palm(_ a: Ambiance, lean: Float) -> SCNNode {
        let palm = SCNNode()
        palm.addChildNode(node(SCNCylinder(radius: 0.14, height: 3.4), 0x9B6B43, at: SCNVector3(0, 1.7, 0)))
        for k in 0..<7 {
            let frond = node(SCNSphere(radius: 1), k % 2 == 0 ? a.leaf : a.leafDark, at: SCNVector3(0.9, -0.12, 0))
            frond.scale = SCNVector3(1, 0.1, 0.3)
            let arm = SCNNode()
            arm.addChildNode(frond)
            arm.position = SCNVector3(0, 3.4, 0)
            arm.eulerAngles = SCNVector3(0, Float(k) / 7 * 2 * .pi, -0.35)
            palm.addChildNode(arm)
        }
        palm.eulerAngles.z = lean * 0.3
        return palm
    }

    private static func cloud(seed: UInt64, tint: UInt32) -> SCNNode {
        var dice = Dice(seed: seed)
        let cloud = SCNNode()
        let white = SCNMaterial()
        white.lightingModel = .lambert
        white.diffuse.contents = UIColor(hex: tint)
        white.emission.contents = UIColor(white: 0.35, alpha: 1)
        for i in 0..<5 {
            let puff = SCNSphere(radius: CGFloat(0.55 + dice.next() * 0.5))
            puff.materials = [white]
            let n = SCNNode(geometry: puff)
            n.position = SCNVector3((Float(i) - 2) * 0.62, dice.next() * 0.35, dice.next() * 0.4)
            n.castsShadow = false
            cloud.addChildNode(n)
        }
        return cloud
    }

    // MARK: Les particules

    /// Le nuage de poussière du coup.
    private static func dust(strong: Bool) -> SCNParticleSystem {
        let dust = SCNParticleSystem()
        dust.particleImage = puffImage()
        dust.birthRate = strong ? 380 : 140
        dust.emissionDuration = 0.14
        dust.loops = false
        dust.particleLifeSpan = 0.8
        dust.particleLifeSpanVariation = 0.3
        dust.particleSize = strong ? 0.6 : 0.35
        dust.particleSizeVariation = 0.3
        dust.particleColor = UIColor(hex: 0xFFF7E8, alpha: 0.9)
        dust.emittingDirection = SCNVector3(0, 1, 0)
        dust.spreadingAngle = 88
        dust.particleVelocity = strong ? 6 : 3
        dust.particleVelocityVariation = 2.5
        dust.dampingFactor = 2.5
        dust.blendMode = .alpha
        dust.isLightingEnabled = false
        dust.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade())]
        return dust
    }

    /// Les confettis de la cloche.
    private static func confetti() -> SCNParticleSystem {
        let confetti = SCNParticleSystem()
        confetti.particleImage = squareImage()
        confetti.birthRate = 900
        confetti.emissionDuration = 0.25
        confetti.loops = false
        confetti.particleLifeSpan = 2.4
        confetti.particleLifeSpanVariation = 0.6
        confetti.particleSize = 0.22
        confetti.particleSizeVariation = 0.1
        confetti.particleColor = UIColor(hex: 0xFF5A4E)
        confetti.particleColorVariation = SCNVector4(1, 0.1, 0.1, 0)
        confetti.emittingDirection = SCNVector3(0, 1, 0)
        confetti.spreadingAngle = 70
        confetti.particleVelocity = 9
        confetti.particleVelocityVariation = 4
        confetti.acceleration = SCNVector3(0, -7, 0)
        confetti.dampingFactor = 0.6
        confetti.particleAngleVariation = 180
        confetti.particleAngularVelocityVariation = 360
        confetti.blendMode = .alpha
        confetti.isLightingEnabled = false
        return confetti
    }

    /// La neige qui tombe devant la caméra.
    private static func snow() -> SCNParticleSystem {
        let snow = SCNParticleSystem()
        snow.particleImage = puffImage()
        snow.birthRate = 190
        snow.loops = true
        snow.warmupDuration = 8
        snow.particleLifeSpan = 8
        snow.particleSize = 0.22
        snow.particleSizeVariation = 0.12
        snow.particleColor = UIColor(white: 1, alpha: 0.95)
        snow.emitterShape = SCNBox(width: 60, height: 1, length: 44, chamferRadius: 0)
        snow.emittingDirection = SCNVector3(0.15, -1, 0)
        snow.spreadingAngle = 8
        snow.particleVelocity = 4.5
        snow.particleVelocityVariation = 1.5
        snow.blendMode = .alpha
        snow.isLightingEnabled = false
        return snow
    }

    private static func fade() -> CAKeyframeAnimation {
        let fade = CAKeyframeAnimation()
        fade.values = [0.0, 0.85, 0.0]
        fade.keyTimes = [0, 0.15, 1]
        return fade
    }

    // MARK: Les images, dessinées au lancement

    private static func draw(_ width: CGFloat, _ height: CGFloat, opaque: Bool, _ actions: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = opaque
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { actions($0.cgContext) }
    }

    /// Le ciel d'une ambiance : un dégradé du haut de l'écran au bas.
    private static func skyImage(_ stops: [(CGFloat, UInt32)]) -> UIImage {
        draw(8, 512, opaque: true) { ctx in
            let colors = stops.map { UIColor(hex: $0.1).cgColor } as CFArray
            let places = stops.map { $0.0 }
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: places) else { return }
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 512), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
    }

    private static func starImage() -> UIImage {
        draw(512, 1024, opaque: false) { ctx in
            var dice = Dice(seed: 99)
            for _ in 0..<320 {
                let x = CGFloat(dice.next()) * 512, y = CGFloat(dice.next()) * 1024
                let r = 0.5 + CGFloat(dice.next() * dice.next()) * 2.0
                let tint: UInt32 = dice.next() > 0.8 ? 0xFFE9B0 : (dice.next() > 0.8 ? 0xBFD9FF : 0xFFFFFF)
                ctx.setFillColor(UIColor(hex: tint, alpha: 0.45 + CGFloat(dice.next()) * 0.55).cgColor)
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            }
        }
    }

    /// Une boule blanche aux bords flous : la poussière, la neige.
    private static func puffImage() -> UIImage {
        draw(64, 64, opaque: false) { ctx in
            let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.35, 1]) else { return }
            ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                                   endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
        }
    }

    /// Un carré blanc : un confetti, teinté par les particules.
    private static func squareImage() -> UIImage {
        draw(8, 8, opaque: true) { ctx in
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 8, height: 8))
        }
    }

    /// La Terre vue de la Lune : des océans, des continents, des nuages.
    private static func earthImage() -> UIImage {
        draw(512, 256, opaque: true) { ctx in
            ctx.setFillColor(UIColor(hex: 0x2B6FD6).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 256))
            var dice = Dice(seed: 8)
            for (color, count, alpha) in [(0x4FB36A, 26, 0.95), (0xFFFFFF, 34, 0.6)] as [(UInt32, Int, CGFloat)] {
                for _ in 0..<count {
                    let x = CGFloat(dice.next()) * 512, y = 30 + CGFloat(dice.next()) * 196
                    let r = 8 + CGFloat(dice.next() * dice.next()) * 34
                    ctx.setFillColor(UIColor(hex: color, alpha: alpha).cgColor)
                    ctx.fillEllipse(in: CGRect(x: x - r * 1.5, y: y - r * 0.7, width: 3 * r, height: 1.4 * r))
                }
            }
            ctx.setFillColor(UIColor.white.cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 18))
            ctx.fill(CGRect(x: 0, y: 240, width: 512, height: 16))
        }
    }
}

/// Un hasard qui se répète : le décor est le même à chaque lancement.
struct Dice {
    private var state: UInt64

    init(seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 &+ 0x1234567 }

    /// Un nombre entre 0 et 1.
    mutating func next() -> Float {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Float((state >> 40) & 0xFFFF) / 65536
    }
}

// MARK: - La vue

struct WorldView: UIViewRepresentable {
    let world: World

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: nil)
        view.scene = world.scene
        view.pointOfView = world.cameraNode
        view.delegate = world
        view.isPlaying = true
        view.rendersContinuously = true
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = 60
        view.backgroundColor = .black
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {}
}
