import SceneKit
import SwiftUI
import UIKit

// MARK: - La scène 3D
//
// Une île, une plaque de lancement, une fusée de jouet. Au-dessus, tout ce qu'on croise en montant, posé à sa
// hauteur de scène (`Flight.height`) : montgolfières, nuages, avion, ballon-sonde, satellites, Lune, Mars,
// Jupiter, et une ligne de repère à chaque palier.
//
// Le ciel est un grand panneau accroché à la caméra : une seule image en dégradé, du bleu clair au noir,
// qu'on fait glisser à mesure que la fusée monte. Les étoiles sont un second panneau qui apparaît en altitude.

final class World: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let cameraNode = SCNNode()

    /// L'altitude de la fusée pendant la montée, en mètres. Appelé sur le fil principal.
    var onAltitude: ((Double) -> Void)?
    /// La fusée est arrivée en haut. Appelé sur le fil principal.
    var onApex: (() -> Void)?

    private let rig = SCNNode()
    private let ground = SCNNode()
    private let markers = SCNNode()
    private let rocket = SCNNode()
    private let flame = SCNNode()
    private let plate = SCNNode()
    private let ring = SCNNode()
    private let shadow = SCNNode()
    private let dustNode = SCNNode()
    private let stars = SCNNode()
    private let skyMaterial = SCNMaterial()
    private let starMaterial = SCNMaterial()
    private let smoke = SCNParticleSystem()

    private enum Mode { case idle, flying, apex }
    private var mode: Mode = .idle
    private var flightStart: TimeInterval = 0
    private var flightHeight: Float = 0
    private var flightTime: Double = 1
    private var hop = false
    private var freeze: Double?
    private var apexTime: TimeInterval = 0
    private var lift: Float = 0
    private var squash: Float = 0
    private var lastTime: TimeInterval = 0
    private var lastReport: TimeInterval = 0

    // Les ordres du jeu (fil principal) sont exécutés au début de l'image suivante (fil du rendu).
    private var commands: [(TimeInterval) -> Void] = []
    private let lock = NSLock()

    /// Le dessus de la plaque de lancement : là où la fusée est posée.
    private let padTop: Float = 0.6

    override init() {
        super.init()
        buildCamera()
        buildLights()
        buildIsland()
        buildPad()
        buildRocket()
        buildSkyline()
        buildMarkers()
        place(time: 0, dt: 1.0 / 60)
    }

    // MARK: Les ordres du jeu

    /// Le doigt vient de frapper : la plaque s'écrase et une onde part, tout de suite, avant même la mesure.
    func thump() {
        enqueue { [self] _ in
            squash = 1
            ring.removeAllActions()
            ring.scale = SCNVector3(1, 1, 1)
            ring.opacity = 0.95
            let spread = SCNAction.group([.scale(to: 3.4, duration: 0.5), .fadeOut(duration: 0.5)])
            spread.timingMode = .easeOut
            ring.runAction(spread)
        }
    }

    /// La fusée part pour `altitude` mètres. `freeze` fige la montée à cette fraction (captures d'écran).
    func launch(altitude: Double, freeze: Double? = nil) {
        enqueue { [self] time in
            let height = Flight.height(for: altitude)
            flightHeight = Float(height)
            hop = height < Flight.hopHeight
            flightTime = hop ? 0.7 : Flight.duration(height: height)
            flightStart = time
            self.freeze = freeze
            mode = .flying
            dustNode.removeAllParticleSystems()
            dustNode.addParticleSystem(World.dust(strong: !hop))
        }
    }

    /// La fusée revient sur sa plaque ; la caméra redescend toute seule.
    func reset() {
        enqueue { [self] _ in
            mode = .idle
            lift = 0
            rocket.eulerAngles.y = 0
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
        var thrust: Float = 0

        switch mode {
        case .idle:
            lift = 0
        case .flying:
            var u = (time - flightStart) / flightTime
            if let freeze { u = min(u, freeze) }
            u = min(1, max(0, u))
            if hop {
                lift = flightHeight * Float(4 * u * (1 - u))
            } else {
                let k = 1 - u
                lift = flightHeight * Float(1 - k * k * k)
                thrust = Float(k)
            }
            rocket.eulerAngles.y += dt * 1.6
            if time - lastReport > 1.0 / 30 {
                lastReport = time
                let altitude = Flight.altitude(atHeight: Double(lift))
                let report = onAltitude
                DispatchQueue.main.async { report?(altitude) }
            }
            if u >= 1 {
                mode = .apex
                apexTime = time
                let done = onApex
                DispatchQueue.main.async { done?() }
            }
        case .apex:
            if hop {
                lift = 0
            } else {
                lift = flightHeight + sin(Float(time - apexTime) * 1.5) * 0.16
                rocket.eulerAngles.y += dt * 0.5
            }
        }

        // La plaque s'écrase sous le coup puis se redresse.
        squash = max(0, squash - dt * 5)
        plate.scale = SCNVector3(1 + 0.12 * squash, 1 - 0.5 * squash, 1 + 0.12 * squash)
        rocket.position.y = padTop + lift - 0.15 * squash
        shadow.opacity = CGFloat(max(0, 0.32 - lift * 0.07))

        // La flamme tremble ; la fumée suit la poussée.
        flame.isHidden = thrust < 0.06
        if !flame.isHidden {
            let flicker = 0.75 + 0.5 * Float.random(in: 0...1)
            flame.scale = SCNVector3(1, (0.5 + thrust) * flicker, 1)
        }
        smoke.birthRate = thrust > 0.06 ? CGFloat(30 + 110 * thrust) : 0

        // La caméra suit la fusée, sans jamais la laisser sortir de l'image par le haut.
        let follow: Float = mode == .idle ? 3.5 : 7
        var y = rig.position.y + (lift - rig.position.y) * min(1, dt * follow)
        if mode != .idle { y = max(y, lift - 2.4) }
        rig.position.y = y
        rig.eulerAngles.y = sin(Float(time) * 0.22) * 0.16
        let shake = thrust * thrust * 0.1
        cameraNode.position.x = shake * Float.random(in: -1...1)

        // Le ciel : on fait glisser le dégradé, les étoiles arrivent en altitude.
        let haze = 1 - min(1, max(0, (y - 45) / 40))
        ground.opacity = CGFloat(haze)
        ground.isHidden = haze <= 0
        markers.eulerAngles.y = rig.eulerAngles.y
        let sky = pow(min(1, max(0, (y - 60) / 105)), 2.2)
        let window: Float = 0.16
        let top = (1 - window) * (1 - sky)
        skyMaterial.diffuse.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(1, window, 1), SCNMatrix4MakeTranslation(0, top, 0))
        stars.opacity = CGFloat(min(1, max(0, (y - 125) / 35)))
        starMaterial.diffuse.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(4, 1, 1), SCNMatrix4MakeTranslation(0, -y * 0.0015, 0))
    }

    // MARK: L'icône

    /// L'icône de l'app, rendue depuis la vraie scène : la fusée qui décolle de sa plaque (captures : `-shot icon`).
    static func iconImage() -> UIImage {
        let world = World()
        world.rocket.position.y = world.padTop + 1.7
        world.rocket.eulerAngles = SCNVector3(0, 0.5, -0.2)
        world.flame.isHidden = false
        world.flame.scale = SCNVector3(1, 1.1, 1)
        world.ring.opacity = 0.9
        world.ring.scale = SCNVector3(1.5, 1.5, 1.5)
        world.shadow.opacity = 0.15

        world.ground.childNode(withName: "hut", recursively: false)?.isHidden = true

        // La fumée du décollage : des boules blanches de part et d'autre de la plaque (les particules ne se figent pas).
        let white = SCNMaterial()
        white.lightingModel = .lambert
        white.diffuse.contents = UIColor.white
        white.emission.contents = UIColor(white: 0.45, alpha: 1)
        let puffs: [(Float, Float, Float, CGFloat)] = [(-2.2, 0.85, 0.3, 0.6), (-1.5, 0.8, -0.9, 0.7), (-3.0, 0.65, -0.2, 0.45),
                                                       (2.1, 0.85, 0.2, 0.55), (1.5, 0.8, -1.0, 0.7), (2.9, 0.65, -0.4, 0.45),
                                                       (0, 0.9, -1.7, 0.8), (-0.8, 1.35, -1.4, 0.5), (0.9, 1.25, -1.3, 0.5)]
        for (x, y, z, radius) in puffs {
            let puff = SCNSphere(radius: radius)
            puff.materials = [white]
            let node = SCNNode(geometry: puff)
            node.position = SCNVector3(x, y, z)
            node.castsShadow = false
            world.scene.rootNode.addChildNode(node)
        }

        world.rig.eulerAngles.y = 0.3
        world.cameraNode.position = SCNVector3(0.35, 3.0, 7.4)
        world.cameraNode.eulerAngles.x = 4 * .pi / 180
        let renderer = SCNRenderer(device: nil, options: nil)
        renderer.scene = world.scene
        renderer.pointOfView = world.cameraNode
        return renderer.snapshot(atTime: 0, with: CGSize(width: 1024, height: 1024), antialiasingMode: .multisampling4X)
    }

    // MARK: La caméra et le ciel

    private func buildCamera() {
        let camera = SCNCamera()
        camera.fieldOfView = 50
        camera.zNear = 0.5
        camera.zFar = 2200
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 4.6, 16)
        cameraNode.eulerAngles.x = -5 * .pi / 180
        rig.addChildNode(cameraNode)
        scene.rootNode.addChildNode(rig)
        scene.background.contents = UIColor(hex: 0x58B4F0)

        // Le ciel : un panneau qui remplit l'image, loin derrière tout le reste.
        let distance: CGFloat = 1500
        let tall = 2 * distance * tan(25 * .pi / 180) * 1.02
        skyMaterial.lightingModel = .constant
        skyMaterial.diffuse.contents = World.skyImage()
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

        starMaterial.lightingModel = .constant
        starMaterial.diffuse.contents = World.starImage()
        starMaterial.diffuse.wrapT = .repeat
        starMaterial.diffuse.wrapS = .repeat
        starMaterial.writesToDepthBuffer = false
        starMaterial.readsFromDepthBuffer = false
        starMaterial.blendMode = .alpha
        stars.geometry = SCNPlane(width: tall * 2, height: tall)
        stars.geometry?.materials = [starMaterial]
        stars.position = SCNVector3(0, 0, Float(-distance) + 5)
        stars.renderingOrder = -999
        stars.castsShadow = false
        stars.opacity = 0
        cameraNode.addChildNode(stars)
    }

    private func buildLights() {
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 620
        ambient.color = UIColor(hex: 0xEAF2FF)
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = 950
        sun.color = UIColor(hex: 0xFFF4DC)
        sun.castsShadow = true
        sun.shadowColor = UIColor(white: 0, alpha: 0.28)
        sun.shadowRadius = 3
        sun.shadowMapSize = CGSize(width: 2048, height: 2048)
        let sunNode = SCNNode()
        sunNode.light = sun
        sunNode.eulerAngles = SCNVector3(-0.95, 0.7, 0)
        scene.rootNode.addChildNode(sunNode)
    }

    // MARK: L'île

    private func buildIsland() {
        // Tout ce qui est au sol tient dans un seul noeud : il se fond dans la brume quand la fusée monte.
        scene.rootNode.addChildNode(ground)
        let root = ground

        let sea = World.node(SCNCylinder(radius: 1400, height: 0.2), 0x2A95D8, at: SCNVector3(0, -1.5, 0))
        sea.castsShadow = false
        root.addChildNode(sea)

        let sandShape = SCNCylinder(radius: 35, height: 2.4)
        sandShape.radialSegmentCount = 64
        root.addChildNode(World.node(sandShape, 0xF3DDA4, at: SCNVector3(0, -1.45, 0)))
        let grassShape = SCNCylinder(radius: 32, height: 2.4)
        grassShape.radialSegmentCount = 64
        root.addChildNode(World.node(grassShape, 0x6FCB5F, at: SCNVector3(0, -1.2, 0)))

        // Des collines derrière, deux îlots au loin.
        for (x, z, r, h, color) in [(-15.0, -17.0, 9.0, 0.42, 0x58B74F), (13.0, -20.0, 11.0, 0.36, 0x4FAE4A),
                                    (-70.0, -150.0, 26.0, 0.3, 0x5DB85A), (95.0, -210.0, 34.0, 0.26, 0x5DB85A)] as [(Double, Double, Double, Double, UInt32)] {
            let hill = World.node(SCNSphere(radius: CGFloat(r)), color, at: SCNVector3(Float(x), r > 20 ? -1.4 : -0.3, Float(z)))
            hill.scale = SCNVector3(1, Float(h), 1)
            root.addChildNode(hill)
        }

        // Les arbres : partout sauf dans l'axe de la caméra.
        var dice = Dice(seed: 7)
        var planted = 0
        while planted < 30 {
            let angle = dice.next() * 2 * .pi
            let radius = 7 + dice.next() * 22
            let x = cos(angle) * radius, z = sin(angle) * radius
            if z > 2 && abs(x) < 5 { continue }
            let tree = World.tree(tall: 0.8 + dice.next() * 0.9, dark: dice.next() > 0.5)
            tree.position = SCNVector3(x, 0, z)
            root.addChildNode(tree)
            planted += 1
        }

        // Quelques rochers et la cabane du pas de tir.
        for _ in 0..<9 {
            let angle = dice.next() * 2 * .pi
            let radius = 5 + dice.next() * 24
            let rock = World.node(SCNSphere(radius: CGFloat(0.3 + dice.next() * 0.5)), 0xA9B0BC,
                                  at: SCNVector3(cos(angle) * radius, 0.05, sin(angle) * radius))
            rock.scale = SCNVector3(1.2, 0.6, 1)
            root.addChildNode(rock)
        }
        let hut = SCNNode()
        hut.addChildNode(World.node(SCNBox(width: 2.2, height: 1.5, length: 2, chamferRadius: 0.05), 0xFFF3DC, at: SCNVector3(0, 0.75, 0)))
        hut.addChildNode(World.node(SCNPyramid(width: 2.7, height: 1.1, length: 2.5), 0xFF5A4E, at: SCNVector3(0, 1.5, 0)))
        hut.addChildNode(World.node(SCNBox(width: 0.5, height: 0.9, length: 0.06, chamferRadius: 0), 0x14234B, at: SCNVector3(0, 0.45, 1.01)))
        hut.position = SCNVector3(-6.2, 0, -4.5)
        hut.eulerAngles.y = 0.35
        hut.name = "hut"
        root.addChildNode(hut)

        // Des nuages bas sur l'horizon.
        for (x, y, z, s) in [(-48.0, 10.0, -110.0, 5.0), (40.0, 13.0, -140.0, 6.5), (6.0, 16.0, -170.0, 6.0), (-95.0, 14.0, -190.0, 8.0)] {
            let cloud = World.cloud(seed: UInt64(abs(x) + y))
            cloud.position = SCNVector3(Float(x), Float(y), Float(z))
            cloud.scale = SCNVector3(Float(s), Float(s), Float(s))
            root.addChildNode(cloud)
        }
    }

    private func buildPad() {
        let root = ground
        let baseShape = SCNCylinder(radius: 3.1, height: 0.3)
        baseShape.radialSegmentCount = 40
        root.addChildNode(World.node(baseShape, 0xC9CFDA, at: SCNVector3(0, 0.15, 0)))
        let edge = World.node(SCNTorus(ringRadius: 2.75, pipeRadius: 0.09), 0xFF5A4E, at: SCNVector3(0, 0.3, 0))
        root.addChildNode(edge)

        // La plaque jaune : son origine est en bas, pour qu'elle s'écrase vers le sol.
        let plateShape = SCNCylinder(radius: 1.5, height: 0.3)
        plateShape.radialSegmentCount = 40
        plate.addChildNode(World.node(plateShape, 0xFFC83D, at: SCNVector3(0, 0.15, 0)))
        plate.position = SCNVector3(0, 0.3, 0)
        root.addChildNode(plate)

        // L'ombre sous la fusée, qui s'efface quand elle décolle.
        let disc = SCNCylinder(radius: 0.95, height: 0.01)
        let dark = SCNMaterial()
        dark.lightingModel = .constant
        dark.diffuse.contents = UIColor(hex: 0x14234B)
        disc.materials = [dark]
        shadow.geometry = disc
        shadow.position = SCNVector3(0, padTop + 0.012, 0)
        shadow.castsShadow = false
        root.addChildNode(shadow)

        // L'onde du coup.
        let wave = SCNTorus(ringRadius: 1.7, pipeRadius: 0.07)
        let white = SCNMaterial()
        white.lightingModel = .constant
        white.diffuse.contents = UIColor.white
        wave.materials = [white]
        ring.geometry = wave
        ring.position = SCNVector3(0, 0.45, 0)
        ring.opacity = 0
        ring.castsShadow = false
        root.addChildNode(ring)

        dustNode.position = SCNVector3(0, padTop, 0)
        root.addChildNode(dustNode)
    }

    // MARK: La fusée

    private func buildRocket() {
        let white: UInt32 = 0xFDFDFD, coral: UInt32 = 0xFF5A4E
        rocket.addChildNode(World.node(SCNCone(topRadius: 0.3, bottomRadius: 0.42, height: 0.3), 0x3A4460, at: SCNVector3(0, 0.15, 0)))
        let body = SCNCylinder(radius: 0.55, height: 1.9)
        body.radialSegmentCount = 36
        rocket.addChildNode(World.node(body, white, at: SCNVector3(0, 1.25, 0), shiny: true))
        for y in [0.55, 2.06] as [Float] {
            let band = SCNCylinder(radius: 0.565, height: 0.16)
            band.radialSegmentCount = 36
            rocket.addChildNode(World.node(band, coral, at: SCNVector3(0, y, 0)))
        }
        let nose = SCNCone(topRadius: 0.07, bottomRadius: 0.55, height: 1.05)
        nose.radialSegmentCount = 36
        rocket.addChildNode(World.node(nose, coral, at: SCNVector3(0, 2.725, 0), shiny: true))
        rocket.addChildNode(World.node(SCNSphere(radius: 0.1), coral, at: SCNVector3(0, 3.24, 0), shiny: true))

        // Le hublot, face à la caméra.
        let frame = World.node(SCNTorus(ringRadius: 0.25, pipeRadius: 0.06), 0x14234B, at: SCNVector3(0, 1.5, 0.54))
        frame.eulerAngles.x = .pi / 2
        rocket.addChildNode(frame)
        let glass = World.node(SCNCylinder(radius: 0.24, height: 0.05), 0x9FE3FF, at: SCNVector3(0, 1.5, 0.535), shiny: true)
        glass.eulerAngles.x = .pi / 2
        rocket.addChildNode(glass)

        // Trois ailerons.
        let profile = UIBezierPath()
        profile.move(to: CGPoint(x: 0, y: 1.05))
        profile.addLine(to: CGPoint(x: 0.62, y: 0.2))
        profile.addLine(to: CGPoint(x: 0.62, y: -0.14))
        profile.addLine(to: CGPoint(x: 0, y: 0.12))
        profile.close()
        for k in 0..<3 {
            let pivot = SCNNode()
            pivot.eulerAngles.y = (Float(k) * 120 + 90) * .pi / 180
            pivot.addChildNode(World.node(SCNShape(path: profile, extrusionDepth: 0.1), coral, at: SCNVector3(0.5, 0.2, 0)))
            rocket.addChildNode(pivot)
        }

        // La flamme : deux cônes pointe en bas, qui ne prennent pas la lumière.
        for (radius, height, color) in [(0.36, 1.7, 0xFF8A1E), (0.2, 1.05, 0xFFE27A)] as [(Double, Double, UInt32)] {
            let cone = SCNCone(topRadius: CGFloat(radius), bottomRadius: 0, height: CGFloat(height))
            let glow = SCNMaterial()
            glow.lightingModel = .constant
            glow.diffuse.contents = UIColor(hex: color)
            glow.readsFromDepthBuffer = radius > 0.3
            cone.materials = [glow]
            let part = SCNNode(geometry: cone)
            part.renderingOrder = radius > 0.3 ? 0 : 10
            part.position = SCNVector3(0, Float(-height / 2), 0)
            part.castsShadow = false
            flame.addChildNode(part)
        }
        flame.isHidden = true
        rocket.addChildNode(flame)

        // La fumée reste dans le monde derrière la fusée.
        smoke.particleImage = World.puffImage()
        smoke.birthRate = 0
        smoke.particleLifeSpan = 1.1
        smoke.particleLifeSpanVariation = 0.3
        smoke.particleSize = 0.6
        smoke.particleSizeVariation = 0.25
        smoke.particleColor = UIColor(white: 1, alpha: 0.9)
        smoke.emittingDirection = SCNVector3(0, -1, 0)
        smoke.spreadingAngle = 24
        smoke.particleVelocity = 3.5
        smoke.particleVelocityVariation = 1.5
        smoke.blendMode = .alpha
        smoke.isLightingEnabled = false
        smoke.isLocal = false
        smoke.loops = true
        smoke.propertyControllers = [.opacity: SCNParticlePropertyController(animation: World.fade())]
        let exhaust = SCNNode()
        exhaust.position = SCNVector3(0, -0.2, 0)
        exhaust.addParticleSystem(smoke)
        rocket.addChildNode(exhaust)

        rocket.position = SCNVector3(0, padTop, 0)
        scene.rootNode.addChildNode(rocket)
    }

    // MARK: Ce qu'on croise en montant

    private func buildSkyline() {
        let root = scene.rootNode
        func y(_ altitude: Double) -> Float { Float(Flight.height(for: altitude)) }

        // Les montgolfières, de 300 m à 1,5 km.
        for (altitude, x, z, color) in [(350.0, 2.7, -4.0, 0xFF5A4E), (700.0, -3.4, -8.0, 0xFFC83D), (1400.0, 3.6, -11.0, 0x3DD6A3)] as [(Double, Float, Float, UInt32)] {
            let balloon = World.balloon(color)
            balloon.position = SCNVector3(x, y(altitude), z)
            balloon.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.5, z: 0, duration: 2.4), .moveBy(x: 0, y: -0.5, z: 0, duration: 2.4)])))
            root.addChildNode(balloon)
        }

        // Les nuages, de 1,5 à 6 km.
        var dice = Dice(seed: 21)
        for i in 0..<11 {
            let cloud = World.cloud(seed: UInt64(40 + i))
            let side: Float = i % 2 == 0 ? -1 : 1
            cloud.position = SCNVector3(side * (1.5 + dice.next() * 5), y(1500) + Float(i) * 2.3 + dice.next(), -3 - dice.next() * 12)
            let s = 0.8 + dice.next() * 0.9
            cloud.scale = SCNVector3(s, s, s)
            root.addChildNode(cloud)
        }

        // L'avion de ligne passe à 11 km.
        let plane = World.airliner()
        plane.position = SCNVector3(-14, y(11_000), -12)
        plane.runAction(.repeatForever(.sequence([.moveBy(x: 28, y: 0, z: 0, duration: 15), .moveBy(x: -28, y: 0, z: 0, duration: 0)])))
        root.addChildNode(plane)

        // Le ballon-sonde, à 48 km.
        let probe = SCNNode()
        let skin = World.node(SCNSphere(radius: 0.9), 0xFFFFFF, at: SCNVector3(0, 0, 0), shiny: true)
        skin.opacity = 0.85
        probe.addChildNode(skin)
        probe.addChildNode(World.node(SCNCylinder(radius: 0.015, height: 1.6), 0xFFFFFF, at: SCNVector3(0, -1.7, 0)))
        probe.addChildNode(World.node(SCNBox(width: 0.3, height: 0.3, length: 0.3, chamferRadius: 0.03), 0xFFC83D, at: SCNVector3(0, -2.6, 0)))
        probe.position = SCNVector3(2.8, y(48_000), -5)
        root.addChildNode(probe)

        // Les satellites : un en orbite basse, un autre en orbite haute.
        for (altitude, x, z, color) in [(650_000.0, 2.6, -4.0, 0xFFC83D), (70_000_000.0, -2.9, -6.0, 0xE9EDF5)] as [(Double, Float, Float, UInt32)] {
            let satellite = World.satellite(color)
            satellite.position = SCNVector3(x, y(altitude), z)
            satellite.eulerAngles = SCNVector3(0.4, 0, 0.3)
            satellite.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 14)))
            root.addChildNode(satellite)
        }

        // Des cailloux qui traînent entre les deux.
        for _ in 0..<10 {
            let rock = World.node(SCNSphere(radius: CGFloat(0.25 + dice.next() * 0.5)), 0x8C8FA0,
                                  at: SCNVector3((dice.next() - 0.5) * 12, y(1_500_000) + dice.next() * 50, -4 - dice.next() * 12))
            rock.scale = SCNVector3(1, 0.7 + dice.next() * 0.3, 0.8)
            rock.runAction(.repeatForever(.rotateBy(x: 1, y: 2, z: 0.5, duration: 9)))
            root.addChildNode(rock)
        }

        // La Lune, Mars, Jupiter.
        for (altitude, x, z, radius, image) in [(384_400_000.0, -7.5, -15.0, 5.0, World.moonImage()),
                                                (55_000_000_000.0, 8.0, -17.0, 6.0, World.marsImage()),
                                                (630_000_000_000.0, -12.0, -28.0, 11.0, World.jupiterImage())] as [(Double, Float, Float, CGFloat, UIImage)] {
            let ball = SCNSphere(radius: radius)
            ball.segmentCount = 64
            let surface = SCNMaterial()
            surface.lightingModel = .lambert
            surface.diffuse.contents = image
            ball.materials = [surface]
            let planet = SCNNode(geometry: ball)
            planet.position = SCNVector3(x, y(altitude) + Float(radius) * 0.6, z)
            planet.eulerAngles.z = 0.2
            planet.runAction(.repeatForever(.rotateBy(x: 0, y: 2 * .pi, z: 0, duration: 60)))
            root.addChildNode(planet)
        }
    }

    /// Une ligne de repère à chaque palier, avec son nom à gauche et son altitude à droite.
    private func buildMarkers() {
        for zone in Zone.all.dropFirst(2) {
            let marker = SCNNode()
            let bar = World.flat(SCNBox(width: 9, height: 0.05, length: 0.02, chamferRadius: 0), UIColor.white)
            bar.opacity = 0.5
            marker.addChildNode(bar)
            let name = World.label(zone.name, size: 0.36)
            name.position = SCNVector3(-4.2, 0.12, 0)
            marker.addChildNode(name)
            let height = World.label(Altitude.short(zone.floor), size: 0.36)
            let (low, high) = height.boundingBox
            height.position = SCNVector3(4.2 - (high.x - low.x) * height.scale.x - low.x * height.scale.x, 0.12, 0)
            marker.addChildNode(height)
            marker.position = SCNVector3(0, padTop + Float(Flight.height(for: zone.floor)), -6)
            marker.castsShadow = false
            markers.addChildNode(marker)
        }
        // Les repères tournent avec la caméra : ils restent bien en face, pendant que le décor défile.
        scene.rootNode.addChildNode(markers)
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

    private static func node(_ geometry: SCNGeometry, _ hex: UInt32, at position: SCNVector3, shiny: Bool = false) -> SCNNode {
        geometry.materials = [material(hex, shiny: shiny)]
        let n = SCNNode(geometry: geometry)
        n.position = position
        return n
    }

    /// Une pièce qui ne prend pas la lumière (repères, textes).
    private static func flat(_ geometry: SCNGeometry, _ color: UIColor) -> SCNNode {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = color
        m.isDoubleSided = true
        geometry.materials = [m]
        let n = SCNNode(geometry: geometry)
        n.castsShadow = false
        return n
    }

    private static func label(_ string: String, size: Float) -> SCNNode {
        let text = SCNText(string: string, extrusionDepth: 0)
        let base = UIFont.systemFont(ofSize: 10, weight: .heavy)
        text.font = base.fontDescriptor.withDesign(.rounded).map { UIFont(descriptor: $0, size: 10) } ?? base
        text.flatness = 0.1
        let n = flat(text, UIColor.white)
        n.opacity = 0.9
        // Une lettre de corps 10 fait environ 7 unités de haut : on ramène à `size`.
        let s = size / 7
        n.scale = SCNVector3(s, s, s)
        return n
    }

    private static func tree(tall: Float, dark: Bool) -> SCNNode {
        let tree = SCNNode()
        let green: UInt32 = dark ? 0x2F9E58 : 0x45B866
        tree.addChildNode(node(SCNCylinder(radius: 0.18, height: 0.9), 0x8A5A3C, at: SCNVector3(0, 0.45, 0)))
        tree.addChildNode(node(SCNCone(topRadius: 0, bottomRadius: 0.95, height: 1.6), green, at: SCNVector3(0, 1.5, 0)))
        tree.addChildNode(node(SCNCone(topRadius: 0, bottomRadius: 0.7, height: 1.3), green, at: SCNVector3(0, 2.3, 0)))
        tree.scale = SCNVector3(tall, tall, tall)
        return tree
    }

    private static func cloud(seed: UInt64) -> SCNNode {
        var dice = Dice(seed: seed)
        let cloud = SCNNode()
        let white = SCNMaterial()
        white.lightingModel = .lambert
        white.diffuse.contents = UIColor.white
        white.emission.contents = UIColor(white: 0.35, alpha: 1)
        for i in 0..<5 {
            let puff = SCNSphere(radius: CGFloat(0.55 + dice.next() * 0.5))
            puff.materials = [white]
            let n = SCNNode(geometry: puff)
            n.position = SCNVector3((Float(i) - 2) * 0.62, dice.next() * 0.35, dice.next() * 0.4)
            n.castsShadow = false
            cloud.addChildNode(n)
        }
        cloud.scale = SCNVector3(1, 0.75, 1)
        return cloud
    }

    private static func balloon(_ color: UInt32) -> SCNNode {
        let balloon = SCNNode()
        let envelope = node(SCNSphere(radius: 1), color, at: SCNVector3(0, 0, 0), shiny: true)
        envelope.scale = SCNVector3(1, 1.15, 1)
        balloon.addChildNode(envelope)
        balloon.addChildNode(node(SCNTorus(ringRadius: 0.99, pipeRadius: 0.07), 0xFFF7E8, at: SCNVector3(0, 0, 0)))
        balloon.addChildNode(node(SCNCone(topRadius: 0.55, bottomRadius: 0.2, height: 0.6), color, at: SCNVector3(0, -1.2, 0)))
        balloon.addChildNode(node(SCNBox(width: 0.36, height: 0.3, length: 0.36, chamferRadius: 0.04), 0x8A5A3C, at: SCNVector3(0, -1.85, 0)))
        return balloon
    }

    private static func airliner() -> SCNNode {
        let plane = SCNNode()
        let fuselage = node(SCNCapsule(capRadius: 0.36, height: 3.4), 0xFDFDFD, at: SCNVector3(0, 0, 0), shiny: true)
        fuselage.eulerAngles.z = .pi / 2
        plane.addChildNode(fuselage)
        plane.addChildNode(node(SCNBox(width: 0.8, height: 0.07, length: 3.6, chamferRadius: 0.03), 0xE4E8F0, at: SCNVector3(0.1, -0.05, 0)))
        plane.addChildNode(node(SCNBox(width: 0.5, height: 0.06, length: 1.3, chamferRadius: 0.03), 0xE4E8F0, at: SCNVector3(-1.45, 0.1, 0)))
        plane.addChildNode(node(SCNBox(width: 0.55, height: 0.7, length: 0.07, chamferRadius: 0.03), 0xFF5A4E, at: SCNVector3(-1.45, 0.45, 0)))
        return plane
    }

    private static func satellite(_ color: UInt32) -> SCNNode {
        let satellite = SCNNode()
        satellite.addChildNode(node(SCNBox(width: 0.6, height: 0.6, length: 0.6, chamferRadius: 0.06), color, at: SCNVector3(0, 0, 0), shiny: true))
        for side in [-1, 1] as [Float] {
            satellite.addChildNode(node(SCNBox(width: 1.3, height: 0.03, length: 0.5, chamferRadius: 0), 0x2B5BD7, at: SCNVector3(side * 1.05, 0, 0), shiny: true))
        }
        satellite.addChildNode(node(SCNCone(topRadius: 0.3, bottomRadius: 0.05, height: 0.25), 0xE9EDF5, at: SCNVector3(0, 0.45, 0)))
        return satellite
    }

    /// Le nuage de poussière du décollage.
    private static func dust(strong: Bool) -> SCNParticleSystem {
        let dust = SCNParticleSystem()
        dust.particleImage = puffImage()
        dust.birthRate = strong ? 420 : 140
        dust.emissionDuration = 0.14
        dust.loops = false
        dust.particleLifeSpan = 0.8
        dust.particleLifeSpanVariation = 0.3
        dust.particleSize = strong ? 0.7 : 0.4
        dust.particleSizeVariation = 0.3
        dust.particleColor = UIColor(hex: 0xFFF7E8, alpha: 0.9)
        dust.emittingDirection = SCNVector3(0, 1, 0)
        dust.spreadingAngle = 88
        dust.particleVelocity = strong ? 6.5 : 3
        dust.particleVelocityVariation = 2.5
        dust.dampingFactor = 2.5
        dust.blendMode = .alpha
        dust.isLightingEnabled = false
        dust.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade())]
        return dust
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

    /// Le ciel, de l'espace (en haut de l'image) à l'horizon (en bas).
    private static func skyImage() -> UIImage {
        draw(8, 1024, opaque: true) { ctx in
            let stops: [(CGFloat, UInt32)] = [(0, 0x02030A), (0.30, 0x02030A), (0.48, 0x0B1647), (0.64, 0x1B48A8),
                                              (0.80, 0x3B8FE0), (0.92, 0x7CC6F5), (1, 0xC9ECFF)]
            let colors = stops.map { UIColor(hex: $0.1).cgColor } as CFArray
            let places = stops.map { $0.0 }
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: places) else { return }
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 1024), options: [])
        }
    }

    private static func starImage() -> UIImage {
        draw(512, 1024, opaque: false) { ctx in
            var dice = Dice(seed: 99)
            for _ in 0..<300 {
                let x = CGFloat(dice.next()) * 512, y = CGFloat(dice.next()) * 1024
                let r = 0.5 + CGFloat(dice.next() * dice.next()) * 2.0
                let tint: UInt32 = dice.next() > 0.8 ? 0xFFE9B0 : (dice.next() > 0.8 ? 0xBFD9FF : 0xFFFFFF)
                ctx.setFillColor(UIColor(hex: tint, alpha: 0.45 + CGFloat(dice.next()) * 0.55).cgColor)
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            }
        }
    }

    /// Une boule blanche aux bords flous : la fumée et la poussière.
    private static func puffImage() -> UIImage {
        draw(64, 64, opaque: false) { ctx in
            let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.35, 1]) else { return }
            ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                                   endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
        }
    }

    private static func spots(base: UInt32, marks: [UInt32], count: Int, seed: UInt64, cap: Bool = false) -> UIImage {
        draw(512, 256, opaque: true) { ctx in
            ctx.setFillColor(UIColor(hex: base).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 256))
            var dice = Dice(seed: seed)
            for _ in 0..<count {
                let x = CGFloat(dice.next()) * 512, y = 20 + CGFloat(dice.next()) * 216
                let r = 4 + CGFloat(dice.next() * dice.next()) * 26
                let color = marks[Int(dice.next() * Float(marks.count)) % marks.count]
                ctx.setFillColor(UIColor(hex: color, alpha: 0.75).cgColor)
                ctx.fillEllipse(in: CGRect(x: x - r * 1.3, y: y - r, width: 2.6 * r, height: 2 * r))
            }
            if cap {
                ctx.setFillColor(UIColor(white: 1, alpha: 0.9).cgColor)
                ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 16))
            }
        }
    }

    private static func moonImage() -> UIImage { spots(base: 0xCBCED6, marks: [0xA4A8B3, 0xB5B9C3, 0xDADDE4], count: 70, seed: 3) }

    private static func marsImage() -> UIImage { spots(base: 0xC9573B, marks: [0x9E3B25, 0xE08A5C, 0xB24A30], count: 50, seed: 5, cap: true) }

    private static func jupiterImage() -> UIImage {
        draw(512, 256, opaque: true) { ctx in
            let bands: [UInt32] = [0xD9B48A, 0xEAD9BC, 0xB97C54, 0xE3C9A0, 0xC99B6E, 0xEAD9BC, 0xB97C54, 0xE3C9A0, 0xC99B6E, 0xD9B48A]
            let tall = 256 / CGFloat(bands.count)
            for (i, color) in bands.enumerated() {
                ctx.setFillColor(UIColor(hex: color).cgColor)
                ctx.fill(CGRect(x: 0, y: CGFloat(i) * tall, width: 512, height: tall + 1))
            }
            ctx.setFillColor(UIColor(hex: 0xC2452D).cgColor)
            ctx.fillEllipse(in: CGRect(x: 300, y: 150, width: 70, height: 34))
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
        view.backgroundColor = UIColor(hex: 0x58B4F0)
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {}
}
