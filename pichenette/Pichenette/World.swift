import SceneKit
import SwiftUI
import UIKit

// MARK: - La scène 3D
//
// Une machine à coup de poing de fête foraine, dans un lieu sombre : une grande borne noire et laquée sous un
// projecteur. Tout en haut, le fronton : une enseigne éclairée au nom du jeu, sur des flammes, coiffée de deux
// gyrophares. Dessous, le logement où pend la poire de cuir, bordé d'ampoules ; puis le grand panneau avec le
// score en chiffres lumineux (de 000 à 999), le record et l'échelle graduée ; le pupitre et ses boutons ; et en
// bas la façade peinte de flammes, la porte de la caisse, la plinthe rayée.
// Comme sur une vraie machine, la poire attend rangée sous le chapeau : le bouton la décroche, elle tombe et
// se balance. Le coup la renvoie en arrière dans son logement, où elle claque contre sa butée et reste
// accrochée ; une onde et des étincelles partent, la caméra tremble. L'afficheur compte jusqu'à la force
// mesurée et l'échelle monte avec lui ; à 999 la cloche sonne et les ampoules s'affolent. Le lieu dépend de
// l'ambiance (`Ambiance`).
// Le spectacle : la borne est cerclée de néons qui respirent, ses ampoules courent en chenillard, deux
// faisceaux balaient la salle et le sol poli renvoie tout. Pendant que le compteur monte, un stroboscope bat.

final class World: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let cameraNode = SCNNode()

    /// Le chiffre qui monte sur l'afficheur, en g. Appelé sur le fil principal.
    var onLevel: ((Double) -> Void)?
    /// Le compteur atteint 999 : la cloche sonne. Appelé sur le fil principal.
    var onBell: (() -> Void)?
    /// Le compteur est arrivé. Appelé sur le fil principal.
    var onApex: (() -> Void)?

    private var ambiance: Ambiance
    private let rig = SCNNode()
    /// Tout le décor : vidé et remonté quand l'ambiance change.
    private let stage = SCNNode()
    private let stars = SCNNode()
    private let skyMaterial = SCNMaterial()
    private let ambientLight = SCNLight()
    private let keyLight = SCNLight()
    private let leftLight = SCNLight()
    private let rightLight = SCNLight()

    /// Le bras de la poire : il tourne autour de son attache.
    private var arm = SCNNode()
    /// La poire elle-même, qui s'écrase un peu sous le coup.
    private var bag = SCNNode()
    private var rings: [SCNNode] = []
    private var sparkNode = SCNNode()
    private var confettiNode = SCNNode()
    /// L'échelle graduée du panneau : dix ampoules, une par centaine de points.
    private var bulbs: [SCNNode] = []
    private var bulbOn: [SCNMaterial] = []
    private var bulbOff = SCNMaterial()
    private var lit = 0
    /// Les deux afficheurs du panneau : le score et le record, trois chiffres de sept segments chacun.
    private var segments: [[SCNNode]] = []
    private var recordSegments: [[SCNNode]] = []
    private var ledOn = SCNMaterial()
    private var ledOff = SCNMaterial()
    private var shown = -1
    private var shownRecord = -1
    private var record = 0.0
    /// Les ampoules de fête autour du logement, qui clignotent une sur deux.
    private var marquee: [SCNNode] = []
    private var lampOn = SCNMaterial()
    private var lampOff = SCNMaterial()
    private var beat = -1
    private var jackpotUntil: TimeInterval = 0
    /// Les néons de la borne : une seule matière, dont l'éclat respire au repos et bat pendant le spectacle.
    private var neon = SCNMaterial()
    /// La lueur des néons sur le sol, devant la borne.
    private var glowLight = SCNLight()
    /// Le stroboscope : une lumière blanche devant la borne.
    private let strobeLight = SCNLight()
    /// Les deux gyrophares du fronton : de petits feux blancs qui s'affolent pendant le spectacle.
    private var beacons: [SCNNode] = []
    private var beaconOn = SCNMaterial()
    private var beaconOff = SCNMaterial()
    private var beaconLit = false
    /// Les faisceaux qui balaient la salle, et l'avancée de leur balayage.
    private var beams: [SCNNode] = []
    private var sweep: Float = 0
    /// Le spectacle de lumière (stroboscope, néons, faisceaux) : son début et sa fin.
    private var showStart: TimeInterval = 0
    private var showUntil: TimeInterval = 0
    /// Pas de stroboscope pour qui a demandé moins d'animations dans les réglages de l'iPhone.
    private let calm = UIAccessibility.isReduceMotionEnabled
    /// Les éclairs du stroboscope par seconde : jamais plus de trois, la limite admise pour les yeux sensibles.
    private static let flashes = 2.8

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
    /// Le balancement de la poire : son angle (vers le fond de la borne) et sa vitesse, en radians.
    private var swing: Float = 0
    private var swingSpeed: Float = 0
    /// L'angle où la poire revient d'elle-même : 0 quand elle pend, `World.up` quand elle est rangée.
    private var rest: Float = 0
    /// Le frein du balancement : plus fort quand la poire descend, pour qu'elle se calme vite.
    private var damping: Float = 2.6
    private var zoom: Float = 0
    /// Le cadrage : 1 sur le menu (la borne plus loin, sous le titre), 0 en jeu (de près).
    private var wide: Float = 1
    private var wideTarget: Float = 1
    private var lastTime: TimeInterval = 0
    private var lastReport: TimeInterval = 0

    // Les ordres du jeu (fil principal) sont exécutés au début de l'image suivante (fil du rendu).
    private var commands: [(TimeInterval) -> Void] = []
    private let lock = NSLock()

    /// Le centre de la poire au repos, l'attache de son bras, et le nombre d'ampoules de l'échelle.
    private static let center: Float = 7.9
    private static let pivot = SCNVector3(0, 10.1, 0.2)
    /// L'angle de la poire rangée sous le chapeau : c'est aussi sa butée.
    private static let up: Float = 1.1
    private static let bulbCount = 10
    /// Les segments allumés de chaque chiffre : a en haut, puis b, c, d, e, f dans le sens des aiguilles, g au milieu.
    private static let glyphs = ["abcdef", "bc", "abdeg", "abcdg", "bcfg", "acdfg", "acdefg", "abc", "abcdefg", "abcdfg"]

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

    /// Le cadrage : sur le menu, la borne recule sous le titre.
    func frame(menu: Bool) {
        enqueue { [self] _ in wideTarget = menu ? 1 : 0 }
    }

    /// Le record à écrire sur le petit afficheur, en g.
    func best(_ g: Double) {
        enqueue { [self] _ in record = g }
    }

    /// Range la poire sous le chapeau : elle y remonte, ou y est posée d'emblée (`now`).
    func stow(now: Bool = false) {
        enqueue { [self] _ in
            rest = World.up
            damping = 2.6
            if now {
                swing = World.up
                swingSpeed = 0
            }
        }
    }

    /// Le bouton de la borne : la poire se décroche, tombe et se balance, prête à être frappée.
    func lower() {
        enqueue { [self] _ in
            rest = 0
            damping = 4.2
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

    /// Le coup est mesuré : `g`. La poire part en arrière et va s'accrocher sous le chapeau, l'onde et les
    /// étincelles partent, l'afficheur monte.
    /// `freeze` fige le compteur à cette fraction (captures d'écran).
    func launch(g: Double, freeze: Double? = nil) {
        enqueue { [self] time in
            force = max(0, g)
            duration = Scale.duration(for: force)
            start = time
            self.freeze = freeze
            rang = false
            mode = .counting
            showStart = time
            showUntil = time + duration + 1.0
            kickTime = time
            kick = Float(min(1, 0.35 + force / 8))
            swingSpeed += 3 + Float(min(force, 12))
            rest = World.up
            damping = 2.6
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
            sparkNode.addParticleSystem(World.sparks(strength: kick, color: ambiance.accent))
        }
    }

    /// Tout s'éteint pour le coup suivant.
    func reset() {
        enqueue { [self] _ in
            mode = .idle
            level = 0
            showUntil = 0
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
            if Scale.score(level) >= Scale.best && !rang {
                rang = true
                ringBell(time: time)
            }
            if u >= 1 {
                mode = .done
                let done = onApex
                DispatchQueue.main.async { done?() }
            }
        }

        // La poire est un pendule, rappelé vers le bas quand elle pend et vers sa butée quand elle est rangée :
        // le coup lui donne de l'élan, elle claque contre la butée, rebondit et s'y pose ; décrochée, elle tombe
        // et se balance de moins en moins.
        swingSpeed += (-46 * (swing - rest) - damping * swingSpeed) * dt
        swing += swingSpeed * dt
        if swing > World.up { swing = World.up; swingSpeed = -0.45 * swingSpeed }
        if swing < -0.8 { swing = -0.8; swingSpeed = -0.45 * swingSpeed }
        arm.eulerAngles.x = swing
        let since = Float(time - kickTime)
        let squash = since < 1 ? kick * exp(-since * 9) : 0
        let punch = since < 2 ? kick * exp(-since * 5) : 0
        bag.scale = SCNVector3(1 + 0.12 * squash, 1 + 0.12 * squash, 1 - 0.3 * squash)

        // L'échelle graduée : une ampoule par centaine, allumées jusqu'au score affiché.
        let wanted = min(bulbs.count, Int(level / (Scale.top / Double(World.bulbCount)) + 0.0001))
        if wanted != lit {
            for (i, bulb) in bulbs.enumerated() where (i < wanted) != (i < lit) {
                bulb.geometry?.materials = [i < wanted ? bulbOn[i] : bulbOff]
            }
            lit = wanted
        }

        // Les afficheurs : le compteur (zéro au repos), et le record.
        shown = display(mode == .idle ? 0 : level, on: segments, was: shown)
        shownRecord = display(record, on: recordSegments, was: shownRecord)

        // Le spectacle de lumière : pendant que le compteur monte et une seconde après, plus longtemps quand la
        // cloche sonne, un stroboscope bat. La salle tombe dans le noir, et un éclair blanc la rallume un court
        // instant : jamais plus de trois par seconde, et aucun si l'on a demandé moins d'animations. C'est toute
        // l'image qui s'assombrit et s'éclaire (l'exposition de la caméra), pas seulement une lampe.
        let show = mode == .counting || time < showUntil
        let turn = (time - showStart) * World.flashes
        let flash = show && !calm && (freeze.map { $0 > 0.5 } ?? (turn - turn.rounded(.down) < 0.3))
        strobeLight.intensity = flash ? 1800 : 0
        cameraNode.camera?.exposureOffset = show && !calm ? (flash ? 0.7 : -1.8) : 0
        // Les gyrophares du fronton : de tout petits feux, eux peuvent battre vite.
        let blink = show && (calm || Int(time * 14) % 2 == 0)
        if blink != beaconLit {
            beaconLit = blink
            beacons.forEach { $0.geometry?.materials = [blink ? beaconOn : beaconOff] }
        }
        // Les néons respirent au repos ; pendant le spectacle ils battent avec le stroboscope.
        let glow = show ? (calm || flash ? 1.0 : 0.5) : 0.74 + 0.26 * sin(time * 2.4)
        neon.diffuse.intensity = CGFloat(glow)
        glowLight.intensity = CGFloat(340 * glow)
        // Les faisceaux balaient lentement la salle ; pendant le spectacle ils s'allument en grand et s'affolent.
        sweep += dt * (show ? 3.2 : 0.5)
        for (i, beam) in beams.enumerated() {
            let side: Float = i % 2 == 0 ? -1 : 1
            beam.eulerAngles = SCNVector3(0.42 + 0.2 * sin(sweep * 0.8 + Float(i) * 2.1), 0,
                                          side * (0.3 + 0.34 * sin(sweep + Float(i) * 1.3)))
            beam.opacity = show ? (flash || calm ? 1 : 0.5) : 0.34
        }

        // Les ampoules de fête courent en chenillard autour du logement, deux allumées, deux éteintes ; plus vite
        // pendant le spectacle, et toutes ensemble avec le stroboscope quand la cloche sonne.
        let jackpot = time < jackpotUntil
        let pace = jackpot ? World.flashes * 2 : (show ? 16.0 : 5.0)
        let now = Int(time * pace)
        if now != beat {
            beat = now
            for (i, lamp) in marquee.enumerated() {
                let on = jackpot ? now % 2 == 0 : ((i - now) % 4 + 4) % 4 < 2
                lamp.geometry?.materials = [on ? lampOn : lampOff]
            }
        }

        // La caméra a trois cadrages : loin sur le menu, la borne entière sous son fronton avant le coup, puis de
        // près sur la poire et le score pendant que le compteur monte (le fronton sort alors tout entier du
        // cadre, plutôt que d'être coupé en deux). Le coup la secoue.
        wide += (wideTarget - wide) * min(1, dt * 3)
        let target: Float = mode == .idle ? 0 : 1
        zoom += (target - zoom) * min(1, dt * 2.5)
        let shake = 0.24 * punch
        cameraNode.position = SCNVector3(shake * Float.random(in: -1...1),
                                         5.6 - 0.7 * wide - 1.65 * zoom + shake * Float.random(in: -1...1),
                                         15.6 + 6.6 * wide - 2.1 * zoom - 1.2 * punch)
        cameraNode.eulerAngles.x = (4.1 - 1.1 * wide) * .pi / 180
        rig.eulerAngles.y = sin(Float(time) * 0.3) * 0.04
    }

    /// Écrit le score d'un choc de `g` sur un afficheur : « 045 », « 520 », « 999 ». Rien ne change tant que
    /// le score affiché (`was`) est le même. Rend le score affiché.
    private func display(_ g: Double, on segments: [[SCNNode]], was: Int) -> Int {
        let score = Scale.score(g)
        guard score != was, segments.count == 3 else { return was }
        for (place, digit) in [score / 100, score / 10 % 10, score % 10].enumerated() {
            let glyph = World.glyphs[digit]
            for (k, letter) in "abcdefg".enumerated() {
                segments[place][k].geometry?.materials = [glyph.contains(letter) ? ledOn : ledOff]
            }
        }
        return score
    }

    private func ringBell(time: TimeInterval) {
        jackpotUntil = time + 3.5
        showUntil = max(showUntil, time + 3.5)
        confettiNode.removeAllParticleSystems()
        confettiNode.addParticleSystem(World.confetti())
        let done = onBell
        DispatchQueue.main.async { done?() }
    }

    // MARK: L'icône

    /// L'icône de l'app, rendue depuis la vraie scène : la poire au-dessus du score (captures : `-shot icon`).
    static func iconImage() -> UIImage {
        let world = World(ambiance: .gym)
        world.level = Scale.top
        world.mode = .done
        world.place(time: 0, dt: 1.0 / 60)

        world.rig.eulerAngles.y = 0
        world.cameraNode.position = SCNVector3(0, 7.5, 8.5)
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
        // Les néons et les voyants bavent un peu, les coins de l'image s'assombrissent.
        camera.wantsHDR = true
        camera.wantsExposureAdaptation = false
        camera.bloomThreshold = 0.72
        camera.bloomIntensity = 0.9
        camera.bloomBlurRadius = 14
        camera.vignettingIntensity = 0.7
        camera.vignettingPower = 1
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
    }

    private func buildLights() {
        ambientLight.type = .ambient
        let ambientNode = SCNNode()
        ambientNode.light = ambientLight
        scene.rootNode.addChildNode(ambientNode)

        // Le projecteur : au-dessus et un peu devant la borne, il fait une flaque de lumière autour d'elle.
        keyLight.type = .spot
        keyLight.spotInnerAngle = 30
        keyLight.spotOuterAngle = 74
        keyLight.castsShadow = true
        keyLight.shadowColor = UIColor(white: 0, alpha: 0.7)
        keyLight.shadowRadius = 5
        keyLight.shadowMapSize = CGSize(width: 2048, height: 2048)
        keyLight.zNear = 1
        keyLight.zFar = 80
        let keyNode = SCNNode()
        keyNode.light = keyLight
        keyNode.position = SCNVector3(2.5, 14.5, 14)
        keyNode.look(at: SCNVector3(0, 6, -1))
        scene.rootNode.addChildNode(keyNode)

        // Deux lumières de couleur, une de chaque côté : elles dessinent les bords de la borne et de la poire.
        for (light, place) in [(leftLight, SCNVector3(-8, 7, 5)), (rightLight, SCNVector3(8, 6, -1))] {
            light.type = .omni
            let node = SCNNode()
            node.light = light
            node.position = place
            scene.rootNode.addChildNode(node)
        }
        // Le stroboscope : éteint tant que le compteur ne monte pas.
        strobeLight.type = .omni
        strobeLight.color = UIColor.white
        strobeLight.intensity = 0
        let strobeNode = SCNNode()
        strobeNode.light = strobeLight
        strobeNode.position = SCNVector3(0, 8, 11)
        scene.rootNode.addChildNode(strobeNode)
        scene.lightingEnvironment.contents = World.studioImage()
        scene.lightingEnvironment.intensity = 0.8
    }

    // MARK: Monter le décor

    private func build() {
        stage.childNodes.forEach { $0.removeFromParentNode() }
        bulbs = []
        lit = 0
        bulbOn = []
        rings = []
        segments = []
        recordSegments = []
        shown = -1
        shownRecord = -1
        marquee = []
        beat = -1
        beams = []
        beacons = []
        arm = SCNNode(); bag = SCNNode(); sparkNode = SCNNode(); confettiNode = SCNNode()

        let a = ambiance
        scene.background.contents = UIColor(hex: a.sky.last?.1 ?? 0)
        skyMaterial.diffuse.contents = World.skyImage(a.sky)
        stars.isHidden = !a.stars
        ambientLight.color = UIColor(hex: a.ambient.0)
        ambientLight.intensity = a.ambient.1
        keyLight.color = UIColor(hex: a.key.0)
        keyLight.intensity = a.key.1
        leftLight.color = UIColor(hex: a.left.0)
        leftLight.intensity = a.left.1
        rightLight.color = UIColor(hex: a.right.0)
        rightLight.intensity = a.right.1

        buildPlace()
        buildMachine()
    }

    // MARK: Les lieux

    private func buildPlace() {
        let a = ambiance
        // Un sol poli : il renvoie la borne, ses néons et ses ampoules.
        let floor = SCNFloor()
        floor.reflectivity = 0.3
        floor.reflectionFalloffEnd = 13
        floor.reflectionResolutionScaleFactor = 0.5
        floor.materials = [World.matte(a.floor, rough: a.rough, metal: 0.1)]
        stage.addChildNode(SCNNode(geometry: floor))
        // Un tapis de caoutchouc sous la borne.
        stage.addChildNode(World.node(SCNBox(width: 6.6, height: 0.1, length: 5.4, chamferRadius: 0.05), 0x101114, at: SCNVector3(0, 0.05, -1.5), rough: 0.9))

        // Deux faisceaux pendus derrière la borne, aux couleurs du lieu : des cônes de lumière qui s'effacent
        // en s'éloignant de leur source. `place` les fait balayer.
        let clear = SCNMaterial()
        clear.transparency = 0
        for (i, hex) in [a.accent, a.right.0].enumerated() {
            let light = SCNMaterial()
            light.lightingModel = .constant
            light.diffuse.contents = World.beamImage()
            light.multiply.contents = UIColor(hex: hex)
            light.blendMode = .add
            light.isDoubleSided = true
            light.writesToDepthBuffer = false
            let cone = SCNCone(topRadius: 0.1, bottomRadius: 2.0, height: 17)
            cone.radialSegmentCount = 32
            cone.materials = [light, clear, clear]
            let shaft = SCNNode(geometry: cone)
            shaft.position = SCNVector3(0, -8.5, 0)
            shaft.castsShadow = false
            let beam = SCNNode()
            beam.position = SCNVector3(i == 0 ? -4.2 : 4.2, 16.5, -6.5)
            beam.addChildNode(shaft)
            beam.renderingOrder = 50
            stage.addChildNode(beam)
            beams.append(beam)
        }

        switch a.place {
        case .gym: buildGym()
        case .arcade: buildArcade()
        case .fair: buildFair()
        case .roof: buildRoof()
        case .depot: buildDepot()
        }
    }

    /// Le mur du fond des lieux fermés.
    private func wall(_ image: UIImage, tiles: (Float, Float)) {
        let surface = World.matte(0xFFFFFF, rough: 0.92)
        surface.diffuse.contents = image
        surface.diffuse.wrapS = .repeat
        surface.diffuse.wrapT = .repeat
        surface.diffuse.contentsTransform = SCNMatrix4MakeScale(tiles.0, tiles.1, 1)
        let plane = SCNPlane(width: 120, height: 50)
        plane.materials = [surface]
        let node = SCNNode(geometry: plane)
        node.position = SCNVector3(0, 25, -9)
        node.castsShadow = false
        stage.addChildNode(node)
    }

    /// Un tube de lumière couché, de `length` de long.
    private func tube(_ color: UInt32, length: CGFloat, at position: SCNVector3, radius: CGFloat = 0.09) {
        let tube = World.flat(SCNCylinder(radius: radius, height: length), UIColor(hex: color))
        tube.eulerAngles.z = .pi / 2
        tube.position = position
        stage.addChildNode(tube)
    }

    private func buildGym() {
        wall(World.brickImage(ambiance.wall), tiles: (60, 25))
        // Deux sacs de frappe pendus de chaque côté, deux lampes d'atelier dans les coins.
        for side in [-1, 1] as [Float] {
            let sack = SCNCylinder(radius: 0.8, height: 3.8)
            sack.radialSegmentCount = 32
            stage.addChildNode(World.node(sack, side < 0 ? 0x2B2B30 : 0x5A1A1A, at: SCNVector3(side * 5.0, 5.2, -5.5), rough: 0.5))
            stage.addChildNode(World.node(SCNCylinder(radius: 0.04, height: 20), 0x8A8F99, at: SCNVector3(side * 5.0, 17.1, -5.5), rough: 0.4, metal: 0.8))
            stage.addChildNode(World.node(SCNCylinder(radius: 0.03, height: 12), 0x101114, at: SCNVector3(side * 4.1, 21.2, -4), rough: 0.8))
            stage.addChildNode(World.node(SCNCone(topRadius: 0.14, bottomRadius: 0.95, height: 0.7), 0x1D2024, at: SCNVector3(side * 4.1, 14.9, -4), rough: 0.4, metal: 0.6))
            let bulb = World.flat(SCNSphere(radius: 0.26), UIColor(hex: 0xFFE2B0))
            bulb.position = SCNVector3(side * 4.1, 14.55, -4)
            stage.addChildNode(bulb)
        }
    }

    private func buildArcade() {
        wall(World.concreteImage(ambiance.wall), tiles: (10, 4))
        tube(0xFF2E93, length: 60, at: SCNVector3(0, 10.4, -8.8))
        tube(0x29E7FF, length: 60, at: SCNVector3(0, 16.6, -8.8))
        tube(0xFF2E93, length: 60, at: SCNVector3(0, 17.2, -8.8), radius: 0.05)
        // Une borne allumée de chaque côté.
        for (side, screen) in [(-1, 0x29E7FF), (1, 0xFF2E93)] as [(Float, UInt32)] {
            stage.addChildNode(World.node(SCNBox(width: 2.2, height: 5.4, length: 1.6, chamferRadius: 0.06), 0x14131F, at: SCNVector3(side * 5.0, 2.7, -5.6), rough: 0.5, metal: 0.3))
            let glass = World.flat(SCNBox(width: 1.6, height: 1.3, length: 0.06, chamferRadius: 0.04), UIColor(hex: screen).scaled(0.8))
            glass.position = SCNVector3(side * 5.0, 3.7, -4.78)
            stage.addChildNode(glass)
            let sign = World.flat(SCNBox(width: 1.9, height: 0.34, length: 0.06, chamferRadius: 0.04), UIColor(hex: 0xFFFFFF).scaled(0.9))
            sign.position = SCNVector3(side * 5.0, 5.05, -4.78)
            stage.addChildNode(sign)
        }
    }

    private func buildFair() {
        var dice = Dice(seed: 12)
        // La grande roue, au loin sur la droite : un cercle, des rayons, une lumière par nacelle.
        let wheel = SCNNode()
        let hoop = SCNTorus(ringRadius: 12, pipeRadius: 0.16)
        hoop.ringSegmentCount = 72
        let rim = World.flat(hoop, UIColor(hex: 0x2A2D3A))
        rim.eulerAngles.x = .pi / 2
        wheel.addChildNode(rim)
        let colors: [UInt32] = [0xFFC43D, 0xFF4F9A, 0x4DD6FF, 0xFFFFFF]
        for k in 0..<12 {
            let angle = Float(k) / 12 * 2 * .pi
            let spoke = World.flat(SCNBox(width: 0.12, height: 12, length: 0.12, chamferRadius: 0), UIColor(hex: 0x2A2D3A))
            spoke.position = SCNVector3(cos(angle) * 6, sin(angle) * 6, 0)
            spoke.eulerAngles.z = angle - .pi / 2
            wheel.addChildNode(spoke)
            let lamp = World.flat(SCNSphere(radius: 0.5), UIColor(hex: colors[k % colors.count]))
            lamp.position = SCNVector3(cos(angle) * 12, sin(angle) * 12, 0)
            wheel.addChildNode(lamp)
        }
        wheel.position = SCNVector3(11, 15, -48)
        wheel.runAction(.repeatForever(.rotateBy(x: 0, y: 0, z: -2 * .pi, duration: 80)))
        stage.addChildNode(wheel)
        for side in [-1, 1] as [Float] {
            let leg = World.flat(SCNBox(width: 0.3, height: 17, length: 0.3, chamferRadius: 0), UIColor(hex: 0x2A2D3A))
            leg.position = SCNVector3(11 + side * 3.2, 7.4, -48)
            leg.eulerAngles.z = side * 0.36
            stage.addChildNode(leg)
        }
        // Les lumières de la fête, tout au fond.
        for _ in 0..<60 {
            let lamp = World.flat(SCNSphere(radius: CGFloat(0.16 + dice.next() * 0.2)), UIColor(hex: colors[Int(dice.next() * 3.99)]).scaled(0.85))
            lamp.position = SCNVector3((dice.next() - 0.5) * 90, 0.4 + dice.next() * 5, -55 - dice.next() * 30)
            stage.addChildNode(lamp)
        }
        // Deux guirlandes d'ampoules au-dessus de la borne.
        for (z, height, sag) in [(-3.0, 15.4, 1.5), (-6.0, 17.2, 1.9)] as [(Float, Float, Float)] {
            for k in 0...26 {
                let t = Float(k) / 26
                let lamp = World.flat(SCNSphere(radius: 0.11), UIColor(hex: k % 3 == 0 ? 0xFFC43D : 0xFFE9C2))
                lamp.position = SCNVector3(-8 + 16 * t, height - sag * 4 * t * (1 - t), z)
                stage.addChildNode(lamp)
            }
        }
    }

    private func buildRoof() {
        var dice = Dice(seed: 5)
        // La ville : des immeubles aux fenêtres allumées, plus bas que le toit.
        let windows = SCNMaterial()
        windows.lightingModel = .constant
        windows.diffuse.contents = World.windowsImage()
        windows.diffuse.wrapS = .repeat
        windows.diffuse.wrapT = .repeat
        for k in 0..<16 {
            let wide = 9 + dice.next() * 7
            let tall = 20 + dice.next() * 30
            let tower = SCNBox(width: CGFloat(wide), height: CGFloat(tall), length: CGFloat(wide), chamferRadius: 0)
            tower.materials = [windows]
            let node = SCNNode(geometry: tower)
            node.position = SCNVector3(-82 + Float(k) * 11 + dice.next() * 4, tall / 2 - 8, -75 - dice.next() * 40)
            node.castsShadow = false
            stage.addChildNode(node)
        }
        let moon = World.flat(SCNSphere(radius: 30), UIColor(hex: 0xE8EEFF))
        moon.position = SCNVector3(-185, 440, -1100)
        stage.addChildNode(moon)
        // Le parapet du toit, et un mât avec son feu rouge.
        stage.addChildNode(World.node(SCNBox(width: 80, height: 1.2, length: 0.6, chamferRadius: 0.04), ambiance.wall, at: SCNVector3(0, 0.6, -8.5), rough: 0.85))
        stage.addChildNode(World.node(SCNCylinder(radius: 0.07, height: 13), 0x3A3F4A, at: SCNVector3(4.9, 6.5, -7), rough: 0.5, metal: 0.6))
        let beacon = World.flat(SCNSphere(radius: 0.2), UIColor(hex: 0xFF3B2E))
        beacon.position = SCNVector3(4.9, 13.1, -7)
        beacon.runAction(.repeatForever(.sequence([.fadeOpacity(to: 0.15, duration: 0.9), .fadeOpacity(to: 1, duration: 0.9)])))
        stage.addChildNode(beacon)
    }

    private func buildDepot() {
        wall(World.concreteImage(ambiance.wall), tiles: (12, 5))
        for side in [-1, 1] as [Float] {
            // Des caisses empilées, et un tube au plafond.
            for (dx, y, turn) in [(0.0, 1.1, 0.12), (0.3, 3.3, -0.2), (-0.2, 5.5, 0.3)] as [(Float, Float, Float)] {
                let crate = World.node(SCNBox(width: 2.2, height: 2.2, length: 2.2, chamferRadius: 0.05), 0x6E4E2C, at: SCNVector3(side * (5.3 + dx), y, -5.8), rough: 0.85)
                crate.eulerAngles.y = turn * side
                stage.addChildNode(crate)
            }
            tube(0xEFFFF4, length: 4.6, at: SCNVector3(side * 4.4, 15.2, -5), radius: 0.07)
            stage.addChildNode(World.node(SCNBox(width: 4.9, height: 0.12, length: 0.5, chamferRadius: 0.02), 0x2A2D33, at: SCNVector3(side * 4.4, 15.34, -5), rough: 0.5, metal: 0.5))
        }
    }

    // MARK: La borne

    /// La machine à coup de poing : en haut le logement où pend la poire, dessous le grand panneau (le score,
    /// le record, l'échelle graduée), en bas le socle avec ses boutons et son monnayeur.
    private func buildMachine() {
        let a = ambiance
        let chrome: UInt32 = 0xB9BEC8
        func panel(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, at position: SCNVector3) {
            stage.addChildNode(World.node(SCNBox(width: w, height: h, length: d, chamferRadius: 0.07), a.cabinet, at: position, rough: 0.3, metal: 0.15))
        }
        func dark(_ w: CGFloat, _ h: CGFloat, _ d: CGFloat, at position: SCNVector3) {
            stage.addChildNode(World.node(SCNBox(width: w, height: h, length: d, chamferRadius: 0.07), 0x101114, at: position, rough: 0.26, metal: 0.35))
        }
        // Un néon : un tube allumé, plus clair que la couleur du lieu, qui bave sous l'effet de la caméra.
        neon = World.constant(World.hot(a.neon))
        func strip(_ w: CGFloat, _ h: CGFloat, at position: SCNVector3) {
            let tube = SCNNode(geometry: SCNBox(width: w, height: h, length: 0.08, chamferRadius: 0.03))
            tube.geometry?.materials = [neon]
            tube.position = position
            tube.castsShadow = false
            stage.addChildNode(tube)
        }
        func write(_ string: String, height: Float, color: UInt32, at position: SCNVector3) {
            let text = World.label(string, height: height, color: UIColor(hex: color))
            text.position = position
            stage.addChildNode(text)
        }

        // Le corps de la borne : noir laqué, du sol jusqu'au logement de la poire. De chaque côté, un montant à
        // la couleur de la borne monte du sol au fronton et porte un néon sur toute sa hauteur.
        dark(5.0, 6.4, 3.9, at: SCNVector3(0, 3.2, -1.45))
        for side in [-1, 1] as [Float] {
            panel(0.5, 10.75, 0.7, at: SCNVector3(side * 2.62, 5.375, 0.25))
            strip(0.09, 10.4, at: SCNVector3(side * 2.62, 5.4, 0.6))
        }
        strip(4.74, 0.09, at: SCNVector3(0, 6.38, 0.5))
        glowLight = SCNLight()
        glowLight.type = .omni
        glowLight.color = UIColor(hex: a.neon)
        glowLight.attenuationStartDistance = 0
        glowLight.attenuationEndDistance = 6.5
        glowLight.attenuationFalloffExponent = 2
        let glowNode = SCNNode()
        glowNode.light = glowLight
        // Basse et en avant de la borne : elle éclaire le sol, pas la façade.
        glowNode.position = SCNVector3(0, 0.5, 4.6)
        stage.addChildNode(glowNode)

        // Le bas de la façade : des flammes peintes, qui luisent un peu dans le noir ; au milieu, la porte de
        // la caisse avec ses deux monnayeurs ; au ras du sol, une plinthe rayée jaune et noir.
        let fire = [UIColor(hex: a.accent).scaled(0.5), UIColor(hex: a.accent), UIColor(hex: a.sign)]
        let flames = World.flameImage(fire, width: 940, height: 470, ground: UIColor(hex: 0x0B0B0D))
        let art = World.matte(0xFFFFFF, rough: 0.35)
        art.diffuse.contents = flames
        art.emission.contents = flames
        art.emission.intensity = 0.45
        let decal = SCNNode(geometry: SCNPlane(width: 4.7, height: 2.3))
        decal.geometry?.materials = [art]
        decal.position = SCNVector3(0, 1.5, 0.54)
        decal.castsShadow = false
        stage.addChildNode(decal)
        stage.addChildNode(World.node(SCNBox(width: 1.7, height: 1.4, length: 0.06, chamferRadius: 0.06), 0x5C606A, at: SCNVector3(0, 1.2, 0.55), rough: 0.45, metal: 0.7))
        stage.addChildNode(World.node(SCNBox(width: 1.56, height: 1.26, length: 0.06, chamferRadius: 0.04), 0x0E0F12, at: SCNVector3(0, 1.2, 0.58), rough: 0.45, metal: 0.4))
        for side in [-1, 1] as [Float] {
            stage.addChildNode(World.node(SCNBox(width: 0.4, height: 0.6, length: 0.05, chamferRadius: 0.03), chrome, at: SCNVector3(side * 0.38, 1.38, 0.62), rough: 0.3, metal: 0.9))
            let slot = World.flat(SCNBox(width: 0.07, height: 0.32, length: 0.03, chamferRadius: 0.01), UIColor(hex: a.accent))
            slot.position = SCNVector3(side * 0.38, 1.4, 0.65)
            stage.addChildNode(slot)
        }
        let lock = World.node(SCNCylinder(radius: 0.07, height: 0.06), chrome, at: SCNVector3(0, 0.82, 0.62), rough: 0.25, metal: 0.9)
        lock.eulerAngles.x = .pi / 2
        stage.addChildNode(lock)
        let stripes = World.matte(0xFFFFFF, rough: 0.5)
        stripes.diffuse.contents = World.hazardImage()
        stripes.diffuse.wrapS = .repeat
        stripes.diffuse.wrapT = .repeat
        stripes.diffuse.contentsTransform = SCNMatrix4MakeScale(16, 1, 1)
        let plinth = SCNNode(geometry: SCNBox(width: 5.74, height: 0.36, length: 0.3, chamferRadius: 0.03))
        plinth.geometry?.materials = [stripes]
        plinth.position = SCNVector3(0, 0.18, 0.5)
        stage.addChildNode(plinth)

        // Le pupitre : une tablette inclinée sous le panneau, avec le gros bouton qui fait descendre la poire
        // et deux petits boutons allumés.
        let deck = SCNNode()
        deck.position = SCNVector3(0, 2.8, 0.45)
        deck.eulerAngles.x = 0.34
        deck.addChildNode(World.node(SCNBox(width: 5.0, height: 0.26, length: 1.3, chamferRadius: 0.06), a.cabinet, at: SCNVector3(0, 0, 0.6), rough: 0.3, metal: 0.15))
        deck.addChildNode(World.node(SCNBox(width: 5.02, height: 0.1, length: 0.1, chamferRadius: 0.04), chrome, at: SCNVector3(0, 0.02, 1.25), rough: 0.25, metal: 0.9))
        deck.addChildNode(World.node(SCNCylinder(radius: 0.46, height: 0.1), chrome, at: SCNVector3(0, 0.17, 0.62), rough: 0.25, metal: 0.9))
        let start = World.flat(SCNCylinder(radius: 0.36, height: 0.2), UIColor(hex: a.accent))
        start.position = SCNVector3(0, 0.24, 0.62)
        deck.addChildNode(start)
        for side in [-1, 1] as [Float] {
            deck.addChildNode(World.node(SCNCylinder(radius: 0.24, height: 0.08), chrome, at: SCNVector3(side * 1.55, 0.16, 0.62), rough: 0.25, metal: 0.9))
            let small = World.flat(SCNCylinder(radius: 0.18, height: 0.14), UIColor(hex: side < 0 ? 0xFFE23A : 0xF2F4F8))
            small.position = SCNVector3(side * 1.55, 0.2, 0.62)
            deck.addChildNode(small)
        }
        stage.addChildNode(deck)

        // Le grand panneau : une plaque sombre cerclée de chrome, le nom du jeu en haut.
        stage.addChildNode(World.node(SCNBox(width: 4.5, height: 3.36, length: 0.06, chamferRadius: 0.2), chrome, at: SCNVector3(0, 4.6, 0.5), rough: 0.3, metal: 0.9))
        let plate = World.flat(SCNBox(width: 4.36, height: 3.22, length: 0.06, chamferRadius: 0.16), UIColor(hex: 0x0C0708))
        plate.position = SCNVector3(0, 4.6, 0.52)
        stage.addChildNode(plate)
        write("PUNCHING", height: 0.3, color: 0xFFFFFF, at: SCNVector3(-0.5, 5.92, 0.57))

        // Le score, en grands chiffres ; dessous, le record en petits.
        ledOn = World.constant(UIColor(hex: a.accent))
        ledOff = World.constant(UIColor(hex: a.accent).scaled(0.13))
        segments = digits(center: SCNVector3(-0.5, 5.0, 0.56), size: 0.92, glass: (3.1, 1.2))
        write("SCORE", height: 0.13, color: 0x9A9EA8, at: SCNVector3(-0.5, 4.25, 0.57))
        recordSegments = digits(center: SCNVector3(-0.5, 3.78, 0.56), size: 0.44, glass: (1.7, 0.62))
        write(T("RECORD", "BEST"), height: 0.13, color: 0x9A9EA8, at: SCNVector3(-0.5, 3.3, 0.57))

        // L'échelle graduée, sur le côté du panneau : une ampoule par centaine, de 100 en bas à 999 en haut,
        // à la couleur du rang qu'elle représente.
        bulbOff = World.constant(UIColor(hex: 0x2A2420))
        for i in 0..<World.bulbCount {
            let g = Double(i + 1) * Scale.top / Double(World.bulbCount)
            bulbOn.append(World.constant(UIColor(hex: Tier.all[Tier.index(at: g)].color)))
            let lamp = SCNSphere(radius: 0.105)
            lamp.segmentCount = 16
            lamp.materials = [bulbOff]
            let node = SCNNode(geometry: lamp)
            let y = 3.3 + Float(i) * 0.285
            node.position = SCNVector3(1.4, y, 0.56)
            node.castsShadow = false
            stage.addChildNode(node)
            bulbs.append(node)
            write(i == World.bulbCount - 1 ? String(Scale.best) : "\(i + 1)00", height: 0.14, color: 0xE8EAEE, at: SCNVector3(1.84, y, 0.57))
        }

        // Le logement de la poire : un fond noir, deux montants, un chapeau qui avance un peu.
        stage.addChildNode(World.node(SCNBox(width: 4.8, height: 4.0, length: 0.3, chamferRadius: 0), 0x08090B, at: SCNVector3(0, 8.35, -3.5), rough: 0.8))
        for side in [-1, 1] as [Float] {
            panel(0.9, 4.0, 3.9, at: SCNVector3(side * 1.95, 8.35, -1.45))
            strip(0.08, 3.9, at: SCNVector3(side * 1.46, 8.35, 0.5))
        }
        panel(5.2, 0.5, 4.0, at: SCNVector3(0, 10.5, -1.4))

        // Les ampoules de fête : une rangée sur le chapeau, une colonne sur chaque montant. Elles clignotent.
        lampOn = World.constant(UIColor(hex: 0xFFE2A8))
        lampOff = World.matte(0x6A5A3A, rough: 0.4)
        var spots: [SCNVector3] = []
        for k in 0..<9 { spots.append(SCNVector3(-2.32 + Float(k) * 0.58, 10.5, 0.62)) }
        for k in 0..<7 { spots.append(SCNVector3(1.98, 9.75 - Float(k) * 0.5, 0.52)) }
        for k in 0..<7 { spots.append(SCNVector3(-1.98, 6.75 + Float(k) * 0.5, 0.52)) }
        for spot in spots {
            let lamp = SCNSphere(radius: 0.13)
            lamp.segmentCount = 16
            lamp.materials = [lampOff]
            let node = SCNNode(geometry: lamp)
            node.position = spot
            node.castsShadow = false
            stage.addChildNode(node)
            marquee.append(node)
        }

        // Le fronton : une enseigne éclairée de l'intérieur, penchée vers le joueur, avec le nom du jeu sur des
        // flammes ; une rangée d'ampoules au-dessus, et deux gyrophares qui s'affolent pendant le spectacle.
        let head = SCNNode()
        head.position = SCNVector3(0, 10.75, -0.1)
        head.eulerAngles.x = 0.1
        head.addChildNode(World.node(SCNBox(width: 6.0, height: 1.9, length: 1.6, chamferRadius: 0.08), a.cabinet, at: SCNVector3(0, 0.95, -0.3), rough: 0.3, metal: 0.15))
        let sign = World.flat(SCNPlane(width: 5.6, height: 1.5), UIColor.white)
        sign.geometry?.firstMaterial?.diffuse.contents = World.signImage(title: UIColor(hex: a.sign), fire: fire)
        sign.position = SCNVector3(0, 0.9, 0.53)
        head.addChildNode(sign)
        for k in 0..<11 {
            let lamp = SCNSphere(radius: 0.1)
            lamp.segmentCount = 16
            lamp.materials = [lampOff]
            let node = SCNNode(geometry: lamp)
            node.position = SCNVector3(-2.7 + Float(k) * 0.54, 1.78, 0.52)
            node.castsShadow = false
            head.addChildNode(node)
            marquee.append(node)
        }
        beaconOn = World.constant(UIColor.white)
        beaconOff = World.matte(0x7A1512, rough: 0.25)
        beaconLit = false
        for side in [-1, 1] as [Float] {
            head.addChildNode(World.node(SCNCylinder(radius: 0.32, height: 0.14), 0x101114, at: SCNVector3(side * 2.2, 1.95, -0.3), rough: 0.4, metal: 0.5))
            let lamp = SCNNode(geometry: SCNCapsule(capRadius: 0.24, height: 0.8))
            lamp.geometry?.materials = [beaconOff]
            lamp.position = SCNVector3(side * 2.2, 2.1, -0.3)
            lamp.castsShadow = false
            head.addChildNode(lamp)
            beacons.append(lamp)
        }
        stage.addChildNode(head)

        // La poire : une vraie poire de vitesse, ventrue en bas et resserrée vers son col, en cuir à quartiers
        // d'une couleur sur deux, frappée d'un éclair. Son bras tourne autour de son attache, sous le chapeau.
        let reach = World.pivot.y - World.center
        stage.addChildNode(World.node(SCNBox(width: 0.6, height: 0.3, length: 1.0, chamferRadius: 0.04), chrome, at: SCNVector3(0, World.pivot.y + 0.08, World.pivot.z - 0.2), rough: 0.35, metal: 0.9))
        arm.addChildNode(World.node(SCNSphere(radius: 0.22), chrome, at: SCNVector3(0, 0, 0), rough: 0.3, metal: 0.9))
        arm.addChildNode(World.node(SCNCylinder(radius: 0.1, height: 0.8), chrome, at: SCNVector3(0, -0.4, 0), rough: 0.3, metal: 0.9))
        let hide = World.matte(0xFFFFFF, rough: 0.4)
        hide.diffuse.contents = World.bagImage(leather: a.leather)
        let pear = World.pear()
        pear.materials = [hide]
        bag.addChildNode(SCNNode(geometry: pear))
        let collar = SCNTorus(ringRadius: 0.3, pipeRadius: 0.07)
        bag.addChildNode(World.node(collar, chrome, at: SCNVector3(0, 1.42, 0), rough: 0.3, metal: 0.9))
        bag.position = SCNVector3(0, -reach, 0)
        arm.addChildNode(bag)
        arm.position = World.pivot
        stage.addChildNode(arm)

        // L'onde du coup : trois anneaux face à la caméra, devant la poire.
        for _ in 0..<3 {
            let wave = SCNTorus(ringRadius: 1.4, pipeRadius: 0.04)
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

        // La gerbe d'étincelles de la cloche part du haut de la borne.
        confettiNode.position = SCNVector3(0, 10.8, 0.4)
        stage.addChildNode(confettiNode)
    }

    /// Un afficheur : sa vitre noire et trois chiffres de sept segments. `size` est l'échelle des chiffres
    /// (1 : un chiffre fait 1,1 de haut). Rend les segments, chiffre par chiffre.
    private func digits(center: SCNVector3, size: Float, glass: (CGFloat, CGFloat)) -> [[SCNNode]] {
        let pane = World.flat(SCNBox(width: glass.0, height: glass.1, length: 0.04, chamferRadius: 0.04), UIColor(hex: 0x030303))
        pane.position = SCNVector3(center.x, center.y, center.z - 0.02)
        stage.addChildNode(pane)
        let long = CGFloat(0.4 * size), thin = CGFloat(0.1 * size)
        let across: [(Float, Float)] = [(0, 0.5), (0, -0.5), (0, 0)]          // a, d, g
        let upright: [(Float, Float)] = [(0.27, 0.25), (0.27, -0.25), (-0.27, -0.25), (-0.27, 0.25)]   // b, c, e, f
        var all: [[SCNNode]] = []
        for x in [-0.82, 0, 0.82] as [Float] {
            var digit = [SCNNode](repeating: SCNNode(), count: 7)
            for (k, spot) in across.enumerated() {
                let bar = SCNNode(geometry: SCNBox(width: long, height: thin, length: 0.03, chamferRadius: thin * 0.3))
                bar.position = SCNVector3(center.x + (x + spot.0) * size, center.y + spot.1 * size, center.z + 0.02)
                digit[[0, 3, 6][k]] = bar
            }
            for (k, spot) in upright.enumerated() {
                let bar = SCNNode(geometry: SCNBox(width: thin, height: long, length: 0.03, chamferRadius: thin * 0.3))
                bar.position = SCNVector3(center.x + (x + spot.0) * size, center.y + spot.1 * size, center.z + 0.02)
                digit[[1, 2, 4, 5][k]] = bar
            }
            for bar in digit {
                bar.geometry?.materials = [ledOff]
                bar.castsShadow = false
                stage.addChildNode(bar)
            }
            all.append(digit)
        }
        return all
    }

    // MARK: Les pièces

    /// Une matière éclairée : `rough` de 0 (poli) à 1 (mat), `metal` de 0 à 1.
    private static func matte(_ hex: UInt32, rough: CGFloat = 0.7, metal: CGFloat = 0) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: hex)
        m.roughness.contents = NSNumber(value: Double(rough))
        m.metalness.contents = NSNumber(value: Double(metal))
        return m
    }

    /// Une matière qui ne prend pas la lumière : elle garde sa couleur et paraît allumée.
    private static func constant(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = color
        m.isDoubleSided = true
        return m
    }

    /// La couleur d'un néon allumé : celle du lieu, tirée vers le blanc.
    private static func hot(_ hex: UInt32) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(hex: hex).getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: r + (1 - r) * 0.35, green: g + (1 - g) * 0.35, blue: b + (1 - b) * 0.35, alpha: 1)
    }

    private static func node(_ geometry: SCNGeometry, _ hex: UInt32, at position: SCNVector3, rough: CGFloat = 0.7, metal: CGFloat = 0) -> SCNNode {
        geometry.materials = [matte(hex, rough: rough, metal: metal)]
        let n = SCNNode(geometry: geometry)
        n.position = position
        return n
    }

    /// Une inscription du panneau, centrée sur sa position ; `height` est la hauteur d'une capitale.
    private static func label(_ string: String, height: Float, color: UIColor) -> SCNNode {
        let text = SCNText(string: string, extrusionDepth: 0.2)
        text.font = UIFont(name: "AvenirNextCondensed-Heavy", size: 10) ?? UIFont.systemFont(ofSize: 10, weight: .black)
        text.flatness = 0.15
        text.materials = [constant(color)]
        let node = SCNNode(geometry: text)
        let (low, high) = node.boundingBox
        node.pivot = SCNMatrix4MakeTranslation((low.x + high.x) / 2, (low.y + high.y) / 2, 0)
        let size = height / 7.1
        node.scale = SCNVector3(size, size, size)
        node.castsShadow = false
        return node
    }

    private static func flat(_ geometry: SCNGeometry, _ color: UIColor) -> SCNNode {
        geometry.materials = [constant(color)]
        let n = SCNNode(geometry: geometry)
        n.castsShadow = false
        return n
    }

    // MARK: Les particules

    /// Les étincelles du coup : elles jaillissent de la poire vers la caméra, d'autant plus loin que le coup est fort.
    private static func sparks(strength: Float, color: UInt32) -> SCNParticleSystem {
        let sparks = SCNParticleSystem()
        sparks.particleImage = puffImage()
        sparks.birthRate = CGFloat(260 + 900 * strength)
        sparks.emissionDuration = 0.1
        sparks.loops = false
        sparks.particleLifeSpan = 0.5
        sparks.particleLifeSpanVariation = 0.25
        sparks.particleSize = 0.16
        sparks.particleSizeVariation = 0.1
        sparks.particleColor = UIColor(hex: color)
        sparks.emitterShape = SCNSphere(radius: 0.9)
        sparks.emittingDirection = SCNVector3(0, 0, 1)
        sparks.spreadingAngle = 84
        sparks.particleVelocity = CGFloat(6 + 14 * strength)
        sparks.particleVelocityVariation = CGFloat(3 + 5 * strength)
        sparks.dampingFactor = 2.2
        sparks.blendMode = .additive
        sparks.isLightingEnabled = false
        sparks.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade())]
        return sparks
    }

    /// La gerbe d'étincelles dorées de la cloche.
    private static func confetti() -> SCNParticleSystem {
        let shower = SCNParticleSystem()
        shower.particleImage = puffImage()
        shower.birthRate = 900
        shower.emissionDuration = 0.3
        shower.loops = false
        shower.particleLifeSpan = 1.8
        shower.particleLifeSpanVariation = 0.6
        shower.particleSize = 0.12
        shower.particleSizeVariation = 0.07
        shower.particleColor = UIColor(hex: 0xFFC43D)
        shower.emittingDirection = SCNVector3(0, 1, 0)
        shower.spreadingAngle = 75
        shower.particleVelocity = 10
        shower.particleVelocityVariation = 4
        shower.acceleration = SCNVector3(0, -9, 0)
        shower.dampingFactor = 0.5
        shower.blendMode = .additive
        shower.isLightingEnabled = false
        shower.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade())]
        return shower
    }

    private static func fade() -> CAKeyframeAnimation {
        let fade = CAKeyframeAnimation()
        fade.values = [0.0, 0.9, 0.0]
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

    private static func gradient(_ ctx: CGContext, _ stops: [(CGFloat, UInt32)], height: CGFloat) {
        let colors = stops.map { UIColor(hex: $0.1).cgColor } as CFArray
        let places = stops.map { $0.0 }
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: places) else { return }
        ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: height), options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    /// Le ciel d'une ambiance : un dégradé du haut de l'écran au bas. L'ambiance place l'horizon à 0,5 ; la
    /// caméra regarde un peu vers le haut, il tombe plus bas à l'écran.
    private static func skyImage(_ stops: [(CGFloat, UInt32)]) -> UIImage {
        draw(8, 512, opaque: true) { ctx in gradient(ctx, stops.map { (min(1, $0.0 * 1.3), $0.1) }, height: 512) }
    }

    /// Ce que le métal reflète : un plafond sombre, une bande claire à mi-hauteur, un sol noir.
    private static func studioImage() -> UIImage {
        draw(64, 32, opaque: true) { ctx in gradient(ctx, [(0, 0x2A2D33), (0.5, 0x7B818D), (1, 0x0C0D10)], height: 32) }
    }

    private static func starImage() -> UIImage {
        draw(512, 1024, opaque: false) { ctx in
            var dice = Dice(seed: 99)
            for _ in 0..<260 {
                let x = CGFloat(dice.next()) * 512, y = CGFloat(dice.next()) * 1024
                let r = 0.5 + CGFloat(dice.next() * dice.next()) * 1.6
                let tint: UInt32 = dice.next() > 0.8 ? 0xFFE9B0 : (dice.next() > 0.8 ? 0xBFD9FF : 0xFFFFFF)
                ctx.setFillColor(UIColor(hex: tint, alpha: 0.35 + CGFloat(dice.next()) * 0.5).cgColor)
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            }
        }
    }

    /// Un faisceau : clair à sa source (en haut), il s'efface en s'éloignant.
    private static func beamImage() -> UIImage {
        draw(4, 128, opaque: false) { ctx in
            let colors = [UIColor(white: 1, alpha: 0.5).cgColor, UIColor(white: 1, alpha: 0.12).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.45, 1]) else { return }
            ctx.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: 128), options: [])
        }
    }

    /// Des flammes qui montent du bas de l'image : des nappes de langues, de la plus sombre (la plus haute) à
    /// la plus claire. `ground` est le fond ; sans lui l'image est transparente autour des flammes.
    private static func flameImage(_ colors: [UIColor], width: CGFloat, height: CGFloat, ground: UIColor?) -> UIImage {
        draw(width, height, opaque: ground != nil) { ctx in
            if let ground {
                ctx.setFillColor(ground.cgColor)
                ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
            var dice = Dice(seed: 11)
            for (layer, color) in colors.enumerated() {
                let tall = height * (0.96 - 0.27 * CGFloat(layer))
                let count = 8 + layer * 3
                let step = width / CGFloat(count)
                let path = UIBezierPath()
                path.move(to: CGPoint(x: 0, y: height))
                path.addLine(to: CGPoint(x: 0, y: height - tall * 0.12))
                for k in 0..<count {
                    let left = CGFloat(k) * step
                    let peak = tall * (0.5 + 0.5 * CGFloat(dice.next()))
                    let lean = step * (CGFloat(dice.next()) - 0.35) * 0.9
                    path.addCurve(to: CGPoint(x: left + step / 2 + lean, y: height - peak),
                                  controlPoint1: CGPoint(x: left + step * 0.1, y: height - peak * 0.55),
                                  controlPoint2: CGPoint(x: left + step * 0.6 + lean, y: height - peak * 0.6))
                    path.addCurve(to: CGPoint(x: left + step, y: height - tall * 0.12),
                                  controlPoint1: CGPoint(x: left + step * 0.62 + lean * 0.5, y: height - peak * 0.45),
                                  controlPoint2: CGPoint(x: left + step * 0.92, y: height - peak * 0.42))
                }
                path.addLine(to: CGPoint(x: width, y: height))
                path.close()
                ctx.setFillColor(color.cgColor)
                ctx.addPath(path.cgPath)
                ctx.fillPath()
            }
        }
    }

    /// L'enseigne du fronton : le nom du jeu en grandes capitales penchées, cernées de noir, sur des flammes.
    private static func signImage(title: UIColor, fire: [UIColor]) -> UIImage {
        let width: CGFloat = 1120, height: CGFloat = 300
        let flames = flameImage(fire, width: width, height: height * 0.66, ground: nil)
        return draw(width, height, opaque: true) { ctx in
            ctx.setFillColor(UIColor(hex: 0x08080A).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
            flames.draw(at: CGPoint(x: 0, y: height * 0.34), blendMode: .normal, alpha: 0.85)
            let big = UIFont(name: "AvenirNextCondensed-HeavyItalic", size: 214) ?? UIFont.systemFont(ofSize: 190, weight: .black)
            let name = NSAttributedString(string: "PUNCHING", attributes: [
                .font: big, .foregroundColor: title, .strokeColor: UIColor(hex: 0x140404), .strokeWidth: -4.5, .kern: 6])
            ctx.setShadow(offset: CGSize(width: 0, height: 9), blur: 0, color: UIColor.black.cgColor)
            name.draw(at: CGPoint(x: (width - name.size().width) / 2, y: 20 - (big.ascender - big.capHeight)))
            ctx.setShadow(offset: .zero, blur: 0, color: nil)
            let small = UIFont(name: "AvenirNextCondensed-Heavy", size: 50) ?? UIFont.systemFont(ofSize: 46, weight: .heavy)
            let motto = NSAttributedString(string: "WHO'S THE STRONGEST?", attributes: [
                .font: small, .foregroundColor: UIColor.white, .strokeColor: UIColor(hex: 0x140404), .strokeWidth: -3, .kern: 13])
            motto.draw(at: CGPoint(x: (width - motto.size().width) / 2, y: height - 28 - small.capHeight - (small.ascender - small.capHeight)))
        }
    }

    /// La plinthe : des rayures jaunes et noires, en biais.
    private static func hazardImage() -> UIImage {
        draw(64, 64, opaque: true) { ctx in
            ctx.setFillColor(UIColor(hex: 0xF2C21A).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 64, height: 64))
            ctx.setFillColor(UIColor(hex: 0x101114).cgColor)
            for start in [-64, 0, 64] as [CGFloat] {
                ctx.move(to: CGPoint(x: start, y: 64))
                ctx.addLine(to: CGPoint(x: start + 32, y: 64))
                ctx.addLine(to: CGPoint(x: start + 96, y: 0))
                ctx.addLine(to: CGPoint(x: start + 64, y: 0))
                ctx.closePath()
            }
            ctx.fillPath()
        }
    }

    /// Le cuir de la poire, déroulé : huit quartiers, un de couleur, un noir, des coutures blanches entre eux,
    /// un col noir en haut, et un éclair blanc sur le quartier qui fait face au joueur.
    private static func bagImage(leather: UInt32) -> UIImage {
        let width: CGFloat = 1024, height: CGFloat = 512, gore: CGFloat = 128
        return draw(width, height, opaque: true) { ctx in
            for k in -1..<8 {
                ctx.setFillColor(UIColor(hex: k % 2 == 0 ? 0x17181C : leather).cgColor)
                ctx.fill(CGRect(x: 64 + CGFloat(k) * gore, y: 0, width: gore, height: height))
            }
            for k in 0..<8 {
                let x = 64 + CGFloat(k) * gore
                ctx.setFillColor(UIColor(hex: 0x0A0A0C).cgColor)
                ctx.fill(CGRect(x: x - 3, y: 0, width: 6, height: height))
                ctx.setFillColor(UIColor(hex: 0xE8E2D2).cgColor)
                for row in stride(from: CGFloat(60), to: height - 30, by: 22) {
                    ctx.fill(CGRect(x: x - 9, y: row, width: 18, height: 3))
                }
            }
            ctx.setFillColor(UIColor(hex: 0x0E0E11).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: width, height: 54))
            // L'éclair, au milieu du quartier de face (aux trois quarts de l'image), à la hauteur du ventre.
            let corners: [(CGFloat, CGFloat)] = [(0.16, -0.5), (-0.3, 0.06), (-0.03, 0.06), (-0.18, 0.5), (0.3, -0.09), (0.04, -0.09)]
            for (k, corner) in corners.enumerated() {
                let point = CGPoint(x: 768 + corner.0 * 120, y: 300 + corner.1 * 150)
                if k == 0 { ctx.move(to: point) } else { ctx.addLine(to: point) }
            }
            ctx.closePath()
            ctx.setFillColor(UIColor(hex: 0xF4F4F0).cgColor)
            ctx.fillPath()
        }
    }

    /// La poire : un solide de révolution autour de son axe, de son fond rond (en bas) à son col (en haut).
    /// L'image de son cuir s'enroule autour, son milieu vertical face au joueur.
    private static func pear() -> SCNGeometry {
        let rings = 32, around = 48
        let radius: Float = 1.2, neck: Float = 0.3, belly: Float = -0.25, bottom: Float = -1.45, top: Float = 1.45
        // Le profil : `t` va de 0 (le fond) à 1 (le col). Un demi-cercle en bas, puis une épaule qui se resserre.
        func profile(_ t: Float) -> (r: Float, y: Float) {
            if t < 0.4 {
                let angle = (t / 0.4 - 1) * .pi / 2
                return (radius * cos(angle), belly + (belly - bottom) * sin(angle))
            }
            let s = (t - 0.4) / 0.6
            return (neck + (radius - neck) * (cos(.pi * s) + 1) / 2, belly + (top - belly) * s)
        }
        var points: [SCNVector3] = [], normals: [SCNVector3] = [], marks: [CGPoint] = []
        var indices: [Int32] = []
        for i in 0...rings {
            let t = Float(i) / Float(rings)
            let here = profile(t), before = profile(max(0, t - 0.01)), after = profile(min(1, t + 0.01))
            let dr = after.r - before.r, dy = after.y - before.y
            let length = max(0.0001, sqrt(dr * dr + dy * dy))
            for j in 0...around {
                let turn = Float(j) / Float(around)
                let angle = turn * 2 * .pi
                points.append(SCNVector3(here.r * cos(angle), here.y, here.r * sin(angle)))
                normals.append(SCNVector3(dy / length * cos(angle), -dr / length, dy / length * sin(angle)))
                marks.append(CGPoint(x: CGFloat(1 - turn), y: CGFloat(1 - t)))
            }
        }
        for i in 0..<rings {
            for j in 0..<around {
                let a = Int32(i * (around + 1) + j), b = a + 1, c = a + Int32(around + 1), d = c + 1
                indices += [a, c, d, a, d, b]
            }
        }
        return SCNGeometry(sources: [SCNGeometrySource(vertices: points), SCNGeometrySource(normals: normals),
                                     SCNGeometrySource(textureCoordinates: marks)],
                           elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
    }

    /// Une boule blanche aux bords flous : une étincelle.
    private static func puffImage() -> UIImage {
        draw(64, 64, opaque: false) { ctx in
            let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0.35, 1]) else { return }
            ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: 32, y: 32), startRadius: 0,
                                   endCenter: CGPoint(x: 32, y: 32), endRadius: 32, options: [])
        }
    }

    /// Un mur de briques : quatre briques de large, huit rangs, chacune un peu plus claire ou plus sombre.
    private static func brickImage(_ hex: UInt32) -> UIImage {
        draw(512, 512, opaque: true) { ctx in
            ctx.setFillColor(UIColor(hex: hex).scaled(0.32).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 512, height: 512))
            var dice = Dice(seed: 21)
            for row in 0..<8 {
                let shift: CGFloat = row % 2 == 0 ? 0 : 64
                for col in -1..<4 {
                    ctx.setFillColor(UIColor(hex: hex).scaled(CGFloat(0.68 + dice.next() * 0.42)).cgColor)
                    ctx.fill(CGRect(x: CGFloat(col) * 128 + shift + 3, y: CGFloat(row) * 64 + 3, width: 122, height: 58))
                }
            }
        }
    }

    /// Du béton, ou un mur peint : une teinte, des taches à peine plus claires ou plus sombres.
    private static func concreteImage(_ hex: UInt32) -> UIImage {
        draw(256, 256, opaque: true) { ctx in
            ctx.setFillColor(UIColor(hex: hex).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 256, height: 256))
            var dice = Dice(seed: 33)
            for _ in 0..<700 {
                let x = CGFloat(dice.next()) * 256, y = CGFloat(dice.next()) * 256
                let r = 1 + CGFloat(dice.next()) * 7
                ctx.setFillColor(UIColor(hex: hex).scaled(CGFloat(0.8 + dice.next() * 0.4)).withAlphaComponent(0.35).cgColor)
                ctx.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            }
        }
    }

    /// La façade d'un immeuble la nuit : presque noire, quelques fenêtres allumées.
    private static func windowsImage() -> UIImage {
        draw(256, 512, opaque: true) { ctx in
            ctx.setFillColor(UIColor(hex: 0x080A10).cgColor)
            ctx.fill(CGRect(x: 0, y: 0, width: 256, height: 512))
            var dice = Dice(seed: 17)
            for row in 0..<28 {
                for col in 0..<12 where dice.next() < 0.26 {
                    let tint: UInt32 = dice.next() > 0.7 ? 0xBFE3FF : 0xFFD27A
                    ctx.setFillColor(UIColor(hex: tint, alpha: 0.3 + CGFloat(dice.next()) * 0.6).cgColor)
                    ctx.fill(CGRect(x: 8 + CGFloat(col) * 20.5, y: 8 + CGFloat(row) * 18, width: 12, height: 9))
                }
            }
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
