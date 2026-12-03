import SceneKit
import SwiftUI
import UIKit

// MARK: - La scène 3D
//
// Un punching-ball de fête foraine, vu de près : une borne, et dans sa niche une poire de frappe pendue à son
// bras. Le coup envoie la poire en arrière, elle cogne le plafond et revient en se balançant ; une onde et des
// étincelles partent, la caméra tremble. Vingt ampoules bordent la niche (une par demi-g, de 0 à 10 g) et
// s'allument une à une jusqu'à la force mesurée ; à 10 g la cloche posée sur la borne sonne.
// Le décor derrière dépend de l'ambiance (`Ambiance`).

final class World: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let cameraNode = SCNNode()

    /// Le chiffre qui monte avec les ampoules, en g. Appelé sur le fil principal.
    var onLevel: ((Double) -> Void)?
    /// La dernière ampoule s'allume : la cloche sonne. Appelé sur le fil principal.
    var onBell: (() -> Void)?
    /// Le compteur est arrivé. Appelé sur le fil principal.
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

    /// Le bras de la poire : il tourne autour de son attache.
    private var arm = SCNNode()
    /// La poire elle-même, qui s'écrase un peu sous le coup.
    private var bag = SCNNode()
    private var rings: [SCNNode] = []
    private var bell = SCNNode()
    private var sparkNode = SCNNode()
    private var confettiNode = SCNNode()
    private var bulbs: [SCNNode] = []
    private var bulbOn: [SCNMaterial] = []
    private var bulbOff = SCNMaterial()
    private var lit = 0

    private enum Mode { case idle, counting, done }
    private var mode: Mode = .idle
    private var start: TimeInterval = 0
    private var force = 0.0
    private var duration = 1.0
    private var freeze: Double?
    private var rang = false
    private var level = 0.0
    /// Le dernier coup : son instant et sa force (de 0 à 1), pour la secousse de la caméra.
    private var kickTime: TimeInterval = -10
    private var kick: Float = 0
    /// Le balancement de la poire : son angle (vers le fond de la niche) et sa vitesse, en radians.
    private var swing: Float = 0
    private var swingSpeed: Float = 0
    private var zoom: Float = 0
    private var lastTime: TimeInterval = 0
    private var lastReport: TimeInterval = 0

    // Les ordres du jeu (fil principal) sont exécutés au début de l'image suivante (fil du rendu).
    private var commands: [(TimeInterval) -> Void] = []
    private let lock = NSLock()

    /// Le centre de la poire au repos, l'attache de son bras, et le nombre d'ampoules.
    private static let center: Float = 5.0
    private static let pivot = SCNVector3(0, 7.4, 0.2)
    private static let bulbCount = 20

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

    /// Le doigt vient de toucher : la poire part déjà un peu, tout de suite, avant même la mesure.
    func thump() {
        enqueue { [self] time in
            kickTime = time
            kick = 0.3
            swingSpeed += 3
        }
    }

    /// Le coup est mesuré : `g`. La poire part en arrière, l'onde et les étincelles partent, les ampoules s'allument.
    /// `freeze` fige le compteur à cette fraction (captures d'écran).
    func launch(g: Double, freeze: Double? = nil) {
        enqueue { [self] time in
            force = max(0, g)
            duration = Scale.duration(for: force)
            start = time
            self.freeze = freeze
            rang = false
            mode = .counting
            kickTime = time
            kick = Float(min(1, 0.35 + force / 8))
            swingSpeed += 3 + Float(min(force, 12))
            // L'onde : trois anneaux qui s'écartent, l'un derrière l'autre.
            for (i, ring) in rings.enumerated() {
                ring.removeAllActions()
                ring.scale = SCNVector3(1, 1, 1)
                ring.opacity = 0
                let reach = CGFloat(1.6 + 2.2 * kick) * (1 + CGFloat(i) * 0.25)
                let spread = SCNAction.group([.scale(to: reach, duration: 0.55), .sequence([.fadeOpacity(to: 0.95, duration: 0.03), .fadeOut(duration: 0.5)])])
                spread.timingMode = .easeOut
                ring.runAction(.sequence([.wait(duration: Double(i) * 0.07), spread]))
            }
            sparkNode.removeAllParticleSystems()
            sparkNode.addParticleSystem(World.sparks(strength: kick, color: ambiance.bulb))
        }
    }

    /// Tout s'éteint pour le coup suivant.
    func reset() {
        enqueue { [self] _ in
            mode = .idle
            level = 0
        }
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
        if mode == .counting {
            var u = (time - start) / duration
            if let freeze { u = min(u, freeze) }
            u = min(1, max(0, u))
            let k = 1 - u
            level = force * (1 - k * k * k)
            if time - lastReport > 1.0 / 30 {
                lastReport = time
                let report = onLevel, value = level
                DispatchQueue.main.async { report?(value) }
            }
            if level >= Scale.top && !rang {
                rang = true
                ringBell()
            }
            if u >= 1 {
                mode = .done
                let done = onApex
                DispatchQueue.main.async { done?() }
            }
        }

        // La poire est un pendule : le coup lui donne de l'élan, elle cogne le plafond de la niche et rebondit,
        // puis se balance de moins en moins.
        swingSpeed += (-46 * swing - 2.6 * swingSpeed) * dt
        swing += swingSpeed * dt
        if swing > 1.1 { swing = 1.1; swingSpeed = -0.45 * swingSpeed }
        if swing < -0.8 { swing = -0.8; swingSpeed = -0.45 * swingSpeed }
        arm.eulerAngles.x = swing
        let since = Float(time - kickTime)
        let squash = since < 1 ? kick * exp(-since * 9) : 0
        let punch = since < 2 ? kick * exp(-since * 5) : 0
        bag.scale = SCNVector3(1 + 0.12 * squash, 1 + 0.12 * squash, 1 - 0.3 * squash)

        // Les ampoules : une par demi-g, allumées jusqu'à la force affichée.
        let wanted = min(bulbs.count, Int(level / (Scale.top / Double(World.bulbCount)) + 0.0001))
        if wanted != lit {
            for (i, bulb) in bulbs.enumerated() where (i < wanted) != (i < lit) {
                bulb.geometry?.materials = [i < wanted ? bulbOn[i] : bulbOff]
                let size: Float = i < wanted ? 1.3 : 1
                bulb.scale = SCNVector3(size, size, size)
            }
            lit = wanted
        }

        // La caméra : secouée par le coup, puis elle s'approche pendant que le compteur monte.
        let target: Float = mode == .idle ? 0 : 1
        zoom += (target - zoom) * min(1, dt * 2.5)
        let shake = 0.28 * punch
        cameraNode.position = SCNVector3(shake * Float.random(in: -1...1), 3.4 + shake * Float.random(in: -1...1), 15 - 1.1 * zoom - 1.4 * punch)
        rig.eulerAngles.y = sin(Float(time) * 0.3) * 0.06
    }

    private func ringBell() {
        bell.removeAllActions()
        bell.runAction(SCNAction.sequence([SCNAction.rotateTo(x: 0, y: 0, z: 0.35, duration: 0.07), SCNAction.rotateTo(x: 0, y: 0, z: -0.3, duration: 0.14),
                                           SCNAction.rotateTo(x: 0, y: 0, z: 0.2, duration: 0.14), SCNAction.rotateTo(x: 0, y: 0, z: -0.1, duration: 0.14),
                                           SCNAction.rotateTo(x: 0, y: 0, z: 0, duration: 0.12)]))
        confettiNode.removeAllParticleSystems()
        confettiNode.addParticleSystem(World.confetti())
        let done = onBell
        DispatchQueue.main.async { done?() }
    }

    // MARK: L'icône

    /// L'icône de l'app, rendue depuis la vraie scène : la poire dans sa borne allumée (captures : `-shot icon`).
    static func iconImage() -> UIImage {
        let world = World(ambiance: .fair)
        world.level = Scale.top
        world.mode = .done
        world.place(time: 0, dt: 1.0 / 60)

        // Des étincelles figées autour de la poire (les particules ne se figent pas).
        var dice = Dice(seed: 4)
        let colors: [UInt32] = [0xFFFFFF, 0xFFE27A, 0xFFC83D, 0xFFFFFF]
        for i in 0..<14 {
            let piece = World.flat(SCNSphere(radius: CGFloat(0.07 + dice.next() * 0.13)), UIColor(hex: colors[i % colors.count]))
            let angle = (Float(i) + dice.next() * 0.6) / 14 * 2 * .pi
            let reach = 1.75 + dice.next() * 0.5
            piece.position = SCNVector3(cos(angle) * reach, World.center + sin(angle) * reach * 1.1, 1.5)
            world.stage.addChildNode(piece)
        }

        world.rig.eulerAngles.y = 0
        world.cameraNode.position = SCNVector3(0, 5.6, 7.6)
        world.cameraNode.eulerAngles.x = 0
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
        cameraNode.position = SCNVector3(0, 3.4, 15)
        cameraNode.eulerAngles.x = 8 * .pi / 180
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
        weather.position = SCNVector3(0, 13, -16)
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
        bulbOn = []
        rings = []
        arm = SCNNode(); bag = SCNNode(); bell = SCNNode(); sparkNode = SCNNode(); confettiNode = SCNNode()

        scene.background.contents = UIColor(hex: ambiance.sky.last?.1 ?? 0)
        skyMaterial.diffuse.contents = World.skyImage(ambiance.sky)
        stars.isHidden = !ambiance.stars
        ambientLight.color = UIColor(hex: ambiance.ambient.0)
        ambientLight.intensity = ambiance.ambient.1
        sunLight.color = UIColor(hex: ambiance.sun.0)
        sunLight.intensity = ambiance.sun.1

        buildGround()
        buildFair()
        buildMachine()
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
            if z > -4 && abs(x) < 7 { continue }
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
            for (x, y, z, s) in [(-34.0, 62.0, -210.0, 9.0), (36.0, 80.0, -240.0, 10.0), (-6.0, 104.0, -260.0, 9.0), (30.0, 40.0, -200.0, 8.0), (-40.0, 26.0, -230.0, 9.0)] {
                let cloud = World.cloud(seed: UInt64(abs(x) + y), tint: tint)
                cloud.position = SCNVector3(Float(x), Float(y), Float(z))
                cloud.scale = SCNVector3(Float(s), Float(s) * 0.75, Float(s))
                stage.addChildNode(cloud)
            }
        }

        // Ce qu'il y a dans le ciel.
        switch a.extra {
        case .sunset:
            let sun = World.flat(SCNSphere(radius: 230), UIColor(hex: 0xFFE9A8))
            sun.position = SCNVector3(0, 40, -1100)
            stage.addChildNode(sun)
        case .bigMoon:
            let disc = World.flat(SCNSphere(radius: 40), UIColor(hex: 0xF4EEFF))
            disc.position = SCNVector3(185, 430, -1100)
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
            earth.position = SCNVector3(-180, 440, -1100)
            earth.castsShadow = false
            earth.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 90)))
            stage.addChildNode(earth)
        default:
            break
        }
    }

    /// Les chapiteaux et les ballons : la fête autour de la machine.
    private func buildFair() {
        let spots: [(Float, Float, Float)] = [(-7, -26, 1.5), (8, -32, 1.8)]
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
            for (x, z, tall, color) in [(-4.0, -6.0, 8.8, 0xFF5A4E), (-4.6, -7.0, 9.9, 0xFFC83D), (4.1, -6.0, 9.2, 0x3DD6A3),
                                        (4.7, -7.5, 10.3, 0x9B5DE5), (-3.6, -8.5, 11.0, 0x4DB8FF)] as [(Float, Float, Float, UInt32)] {
                stage.addChildNode(World.node(SCNCylinder(radius: 0.02, height: CGFloat(tall)), 0xFFFFFF, at: SCNVector3(x, tall / 2, z)))
                let balloon = World.node(SCNSphere(radius: 0.6), color, at: SCNVector3(x, tall + 0.55, z), shiny: true)
                balloon.scale = SCNVector3(1, 1.2, 1)
                stage.addChildNode(balloon)
            }
        }
        if ambiance.extra == .earth {
            // Un drapeau planté là.
            stage.addChildNode(World.node(SCNCylinder(radius: 0.05, height: 4), 0xDADDE4, at: SCNVector3(5.5, 2, -9)))
            stage.addChildNode(World.node(SCNBox(width: 1.6, height: 1, length: 0.04, chamferRadius: 0), 0xFF5A4E, at: SCNVector3(6.35, 3.5, -9)))
        }
    }

    // MARK: La borne

    /// La borne, sa niche bordée d'ampoules, la poire pendue à son bras et la cloche au sommet.
    private func buildMachine() {
        let a = ambiance
        let dark: UInt32 = a.glow ? 0x0A0820 : 0x1A2140

        // L'estrade et le bas de la borne, avec sa plaque.
        stage.addChildNode(World.node(SCNBox(width: 6.6, height: 0.5, length: 5, chamferRadius: 0.08), a.wood, at: SCNVector3(0, 0.25, -1.9)))
        stage.addChildNode(World.node(SCNBox(width: 5.4, height: 2.4, length: 3.6, chamferRadius: 0.1), a.rail, at: SCNVector3(0, 1.7, -2)))
        stage.addChildNode(World.node(SCNBox(width: 3.8, height: 1.3, length: 0.1, chamferRadius: 0.04), a.board, at: SCNVector3(0, 1.75, -0.18)))
        for (x, color) in [(-1.2, 0xFF5A4E), (0, 0xFFC83D), (1.2, 0x3DD6A3)] as [(Float, UInt32)] {
            let knob = World.node(SCNCylinder(radius: 0.32, height: 0.14), color, at: SCNVector3(x, 1.75, -0.1), shiny: true)
            knob.eulerAngles.x = .pi / 2
            stage.addChildNode(knob)
        }

        // La niche : un fond sombre, deux montants, un plafond et un bandeau devant.
        stage.addChildNode(World.node(SCNBox(width: 5.4, height: 5.1, length: 0.3, chamferRadius: 0), dark, at: SCNVector3(0, 5.45, -3.65)))
        for side in [-1, 1] as [Float] {
            stage.addChildNode(World.node(SCNBox(width: 0.8, height: 5.1, length: 3.6, chamferRadius: 0.06), a.board, at: SCNVector3(side * 2.3, 5.45, -2)))
        }
        stage.addChildNode(World.node(SCNBox(width: 5.4, height: 0.3, length: 3.6, chamferRadius: 0.04), a.board, at: SCNVector3(0, 7.85, -2)))
        stage.addChildNode(World.node(SCNBox(width: 5.4, height: 0.6, length: 0.4, chamferRadius: 0.04), a.board, at: SCNVector3(0, 7.7, -0.4)))
        stage.addChildNode(World.node(SCNBox(width: 5.6, height: 0.16, length: 3.8, chamferRadius: 0.05), a.rail, at: SCNVector3(0, 8.06, -2)))

        // Vingt ampoules bordent la niche : elles montent à gauche, passent sur le bandeau, redescendent à droite.
        // Chacune prend la couleur du rang qu'elle représente.
        var spots: [(Float, Float)] = []
        for k in 0..<8 { spots.append((-2.3, 3.3 + Float(k) * 0.54)) }
        for k in 0..<4 { spots.append((-1.2 + Float(k) * 0.8, 7.7)) }
        for k in 0..<8 { spots.append((2.3, 7.08 - Float(k) * 0.54)) }
        bulbOff = World.material(0x6E6650)
        for (i, spot) in spots.enumerated() {
            let g = Double(i + 1) * Scale.top / Double(World.bulbCount)
            bulbOn.append(World.constant(UIColor(hex: Tier.all[Tier.index(at: g)].color)))
            let lamp = SCNSphere(radius: 0.17)
            lamp.segmentCount = 20
            lamp.materials = [bulbOff]
            let node = SCNNode(geometry: lamp)
            node.position = SCNVector3(spot.0, spot.1, -0.14)
            node.castsShadow = false
            stage.addChildNode(node)
            bulbs.append(node)
        }

        // La poire : une boule de cuir rouge qui s'affine vers son bras, une pastille étoilée devant.
        // Le bras tourne autour de son attache, sous le bandeau.
        let reach = World.pivot.y - World.center
        stage.addChildNode(World.node(SCNBox(width: 0.5, height: 0.3, length: 0.9, chamferRadius: 0.04), a.rail, at: SCNVector3(0, World.pivot.y + 0.1, World.pivot.z - 0.25)))
        arm.addChildNode(World.node(SCNSphere(radius: 0.2), 0x3A4460, at: SCNVector3(0, 0, 0), shiny: true))
        arm.addChildNode(World.node(SCNCylinder(radius: 0.09, height: 0.7), 0x3A4460, at: SCNVector3(0, -0.35, 0), shiny: true))
        let leather: UInt32 = 0xE5383B
        let round = SCNSphere(radius: 1.25)
        round.segmentCount = 64
        let body = World.node(round, leather, at: SCNVector3(0, 0, 0), shiny: true)
        body.scale = SCNVector3(1, 1.1, 1)
        bag.addChildNode(body)
        let taper = SCNCone(topRadius: 0.22, bottomRadius: 1.0, height: 1.3)
        taper.radialSegmentCount = 48
        let neck = World.node(taper, leather, at: SCNVector3(0, 1.15, 0), shiny: true)
        bag.addChildNode(neck)
        let strap = World.node(SCNTorus(ringRadius: 0.5, pipeRadius: 0.08), 0x14234B, at: SCNVector3(0, 1.42, 0))
        bag.addChildNode(strap)
        let patchShape = SCNCylinder(radius: 0.78, height: 0.16)
        patchShape.radialSegmentCount = 48
        let patch = World.node(patchShape, 0xFFF7E8, at: SCNVector3(0, 0, 1.13))
        patch.eulerAngles.x = .pi / 2
        bag.addChildNode(patch)
        let star = UIBezierPath()
        for k in 0..<10 {
            let angle = CGFloat(k) * .pi / 5 + .pi / 2
            let far: CGFloat = k % 2 == 0 ? 0.6 : 0.26
            let point = CGPoint(x: cos(angle) * far, y: sin(angle) * far)
            if k == 0 { star.move(to: point) } else { star.addLine(to: point) }
        }
        star.close()
        let badge = World.node(SCNShape(path: star, extrusionDepth: 0.06), 0xFFC83D, at: SCNVector3(0, 0, 1.23))
        bag.addChildNode(badge)
        bag.position = SCNVector3(0, -reach, 0)
        arm.addChildNode(bag)
        arm.position = World.pivot
        stage.addChildNode(arm)

        // L'onde du coup : trois anneaux face à la caméra, devant la poire.
        for _ in 0..<3 {
            let wave = SCNTorus(ringRadius: 1.4, pipeRadius: 0.05)
            wave.ringSegmentCount = 64
            let ring = World.flat(wave, UIColor.white)
            ring.eulerAngles.x = .pi / 2
            ring.position = SCNVector3(0, World.center, 1.7)
            ring.opacity = 0
            stage.addChildNode(ring)
            rings.append(ring)
        }
        sparkNode.position = SCNVector3(0, World.center, 1.8)
        stage.addChildNode(sparkNode)

        // La cloche, posée sur la borne comme celle d'un réveil : elle se secoue autour de son pied.
        let top: Float = 8.14
        bell.addChildNode(World.node(SCNCylinder(radius: 0.2, height: 0.3), a.rail, at: SCNVector3(0, 0.15, 0)))
        let dome = World.node(SCNSphere(radius: 0.6), 0xFFC83D, at: SCNVector3(0, 0.45, 0), shiny: true)
        dome.scale = SCNVector3(1, 0.82, 1)
        bell.addChildNode(dome)
        bell.addChildNode(World.node(SCNSphere(radius: 0.12), 0xE9A91C, at: SCNVector3(0, 0.98, 0), shiny: true))
        bell.position = SCNVector3(0, top, -0.9)
        stage.addChildNode(bell)

        // La nuit, la poire et la cloche brillent d'elles-mêmes.
        if a.glow {
            for (part, hex) in [(body, leather), (neck, leather), (patch, 0xFFF7E8), (badge, 0xFFC83D), (dome, 0xFFC83D)] as [(SCNNode, UInt32)] {
                part.geometry?.firstMaterial?.emission.contents = UIColor(hex: hex).scaled(0.7)
            }
        }

        confettiNode.position = SCNVector3(0, top + 0.6, -0.4)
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

    /// Les étincelles du coup : elles jaillissent de la poire vers la caméra, d'autant plus loin que le coup est fort.
    private static func sparks(strength: Float, color: UInt32) -> SCNParticleSystem {
        let sparks = SCNParticleSystem()
        sparks.particleImage = puffImage()
        sparks.birthRate = CGFloat(260 + 900 * strength)
        sparks.emissionDuration = 0.1
        sparks.loops = false
        sparks.particleLifeSpan = 0.55
        sparks.particleLifeSpanVariation = 0.25
        sparks.particleSize = 0.26
        sparks.particleSizeVariation = 0.16
        sparks.particleColor = UIColor(hex: color)
        sparks.emitterShape = SCNSphere(radius: 0.9)
        sparks.emittingDirection = SCNVector3(0, 0, 1)
        sparks.spreadingAngle = 84
        sparks.particleVelocity = CGFloat(5 + 13 * strength)
        sparks.particleVelocityVariation = CGFloat(3 + 5 * strength)
        sparks.dampingFactor = 2.2
        sparks.blendMode = .additive
        sparks.isLightingEnabled = false
        sparks.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade())]
        return sparks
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
        snow.birthRate = 120
        snow.loops = true
        snow.warmupDuration = 8
        snow.particleLifeSpan = 8
        snow.particleSize = 0.12
        snow.particleSizeVariation = 0.06
        snow.particleColor = UIColor(white: 1, alpha: 0.95)
        snow.emitterShape = SCNBox(width: 44, height: 1, length: 30, chamferRadius: 0)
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
            // L'ambiance place l'horizon à 0,5 ; la caméra regarde un peu vers le haut, il tombe plus bas à l'écran.
            let places = stops.map { min(1, $0.0 * 1.3) }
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

    /// Une boule blanche aux bords flous : les étincelles, la neige.
    private static func puffImage() -> UIImage {
        draw(64, 64, opaque: false) { ctx in
            let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.35, 1]) else { return }
            ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                                   endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
        }
    }

    /// Un carré blanc : un confetti, teinté par les particules. Avec une couche alpha : Metal refuse de faire
    /// une texture de particules d'une image qui n'en a pas.
    private static func squareImage() -> UIImage {
        draw(8, 8, opaque: false) { ctx in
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
