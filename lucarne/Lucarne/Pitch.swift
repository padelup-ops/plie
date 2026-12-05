import SceneKit
import simd
import SwiftUI
import UIKit

// MARK: - Les stades

/// L'ambiance d'un stade : la couleur de la pelouse, du ciel et de la lumière. On en change à chaque partie.
struct Theme {
    let grassA: UInt32
    let grassB: UInt32
    let around: UInt32
    let sky: UInt32
    let light: UInt32
    /// Force de la lumière du ciel et du soleil (ou des projecteurs).
    let ambient: CGFloat
    let sun: CGFloat
    /// Ce qui reste de la clarté des tribunes (elles s'assombrissent le soir).
    let stands: CGFloat
    /// La couleur des panneaux lumineux autour du terrain.
    let glow: UInt32

    static let all: [Theme] = [
        // La nocturne : pelouse sous les projecteurs, tribunes dans le noir.
        Theme(grassA: 0x4C8239, grassB: 0x437634, around: 0x2A4A26, sky: 0x070B14, light: 0xEEF4FF, ambient: 470, sun: 1050, stands: 0.55, glow: 0x19B8A6),
        // La fin d'après-midi : lumière dorée, ombres longues.
        Theme(grassA: 0x6B9038, grassB: 0x618634, around: 0x486628, sky: 0xE9C9A2, light: 0xFFE3BC, ambient: 560, sun: 1000, stands: 0.95, glow: 0xF08A24),
        // Le crépuscule.
        Theme(grassA: 0x4E8348, grassB: 0x467941, around: 0x315733, sky: 0x4B4A78, light: 0xFFD9CF, ambient: 540, sun: 820, stands: 0.7, glow: 0xD8527A),
        // Le plein jour, ciel couvert.
        Theme(grassA: 0x5B9040, grassB: 0x52863A, around: 0x3D6A2E, sky: 0xB4CCDA, light: 0xFFFFFF, ambient: 720, sun: 860, stands: 1.0, glow: 0x2F6FE4),
    ]
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    /// La même couleur, plus sombre (0) ou telle quelle (1).
    func dimmed(_ keep: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: r * keep, green: g * keep, blue: b * keep, alpha: a)
    }
}

// MARK: - Un joueur

/// Les couleurs d'une équipe, partagées par tous ses joueurs : changer d'équipe, c'est changer trois couleurs.
final class Kit {
    let shirt = SCNMaterial()
    let shorts = SCNMaterial()
    let socks = SCNMaterial()

    init() {
        for m in [shirt, shorts, socks] { m.lightingModel = .lambert }
    }

    func wear(_ team: Team) {
        shirt.diffuse.contents = UIColor(hex: team.kit)
        shorts.diffuse.contents = UIColor(hex: team.shorts)
        socks.diffuse.contents = UIColor(hex: team.kit).dimmed(0.85)
    }

    func wear(shirt color: UInt32, shorts other: UInt32) {
        shirt.diffuse.contents = UIColor(hex: color)
        shorts.diffuse.contents = UIColor(hex: other)
        socks.diffuse.contents = UIColor(hex: color).dimmed(0.85)
    }
}

/// Un joueur aux proportions d'un athlète, tout en rondeurs : un buste qui s'affine vers la taille, des membres
/// fuselés, des articulations pleines aux hanches, aux genoux, aux épaules et aux coudes. Il court en pliant
/// les jambes et en balançant les épaules, se jette pour tacler, reste à terre, se relève. Le gardien plonge.
final class Figure {
    enum Pose {
        case upright
        /// En plein tacle glissé.
        case slide
        /// À terre ; `left` est le temps qu'il lui reste avant de se relever.
        case down(left: Double)
        /// Gardien : plongeon ou au sol, vers la droite (1) ou la gauche (-1) du terrain.
        case dive(side: Double, left: Double)
        /// Gardien : ballon dans les mains.
        case hold
    }

    let root = SCNNode()
    /// Son ombre : posée à part dans la scène, parce qu'elle ne tourne pas avec lui.
    let shadow = Stage.cast()
    private let body = SCNNode()
    /// Le haut du corps, qui tourne un peu à chaque foulée.
    private let chest = SCNNode()
    private let hips = [SCNNode(), SCNNode()]
    private let knees = [SCNNode(), SCNNode()]
    private let shoulders = [SCNNode(), SCNNode()]
    private let elbows = [SCNNode(), SCNNode()]
    private let keeper: Bool
    /// Vers où regarde un gardien : le terrain. Celui d'en face nous fait face ; le nôtre nous tourne le dos.
    private let facing: Float
    private var stride = 0.0
    private var effort: Float = 0
    private var lean: Float = 0
    private var roll: Float = 0
    private var reach: Float = 0
    private var yaw: Float = 0
    private var lastX = 0.0
    private var lastY = 0.0
    private var placed = false

    private static let skins: [UInt32] = [0xE2B48C, 0xC08A5A, 0x8A5B3A, 0x5C3D27, 0xEBC4A0]
    private static let hairs: [UInt32] = [0x231710, 0x0F0F10, 0x6B4220, 0x3D2714, 0xB89A5A]

    private static func paint(_ color: UInt32, shine: CGFloat = 0) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = UIColor(hex: color)
        m.lightingModel = shine > 0 ? .blinn : .lambert
        if shine > 0 {
            m.specular.contents = UIColor(white: shine, alpha: 1)
            m.shininess = 0.2
        }
        return m
    }

    /// Une forme ronde étirée : un œuf plus ou moins large, haut et profond.
    private static func egg(_ wide: CGFloat, _ tall: CGFloat, _ deep: CGFloat, _ material: SCNMaterial, _ x: Float, _ y: Float, _ z: Float) -> SCNNode {
        let sphere = SCNSphere(radius: 0.5)
        sphere.segmentCount = 20
        sphere.firstMaterial = material
        let node = SCNNode(geometry: sphere)
        node.scale = SCNVector3(Float(wide), Float(tall), Float(deep))
        node.position = SCNVector3(x, y, z)
        return node
    }

    /// Un membre fuselé : plus épais en haut qu'en bas, pendu sous son articulation.
    private static func limb(_ top: CGFloat, _ bottom: CGFloat, _ long: CGFloat, _ material: SCNMaterial) -> SCNNode {
        let cone = SCNCone(topRadius: top, bottomRadius: bottom, height: long)
        cone.radialSegmentCount = 14
        cone.firstMaterial = material
        let node = SCNNode(geometry: cone)
        node.position = SCNVector3(0, -Float(long) / 2, 0)
        return node
    }

    init(kit: Kit, look: Int, keeper: Bool = false, ours: Bool = false) {
        self.keeper = keeper
        facing = ours ? 0 : Float.pi
        let skin = Figure.paint(Figure.skins[look % Figure.skins.count], shine: 0.12)
        let hair = Figure.paint(Figure.hairs[(look * 3 + 1) % Figure.hairs.count])
        let shoes: [UInt32] = [0x15171B, 0xF4F4F4, 0xE5484D, 0x2B6FE4]
        let boots = Figure.paint(shoes[look % shoes.count], shine: 0.3)

        root.addChildNode(Stage.shade(size: 0.95, strength: 0.5))
        root.addChildNode(body)

        // Le bassin et le short
        body.addChildNode(Figure.egg(0.34, 0.3, 0.25, kit.shorts, 0, 0.9, 0))
        // Le haut du corps : le ventre, la poitrine plus large, les épaules, le cou, la tête et ses cheveux.
        chest.position = SCNVector3(0, 0.98, 0)
        chest.addChildNode(Figure.egg(0.3, 0.36, 0.21, kit.shirt, 0, 0.12, 0))
        chest.addChildNode(Figure.egg(0.4, 0.38, 0.24, kit.shirt, 0, 0.33, 0))
        chest.addChildNode(Figure.egg(0.09, 0.12, 0.09, skin, 0, 0.55, 0))
        chest.addChildNode(Figure.egg(0.195, 0.235, 0.215, skin, 0, 0.69, -0.005))
        chest.addChildNode(Figure.egg(0.205, 0.17, 0.225, hair, 0, 0.745, 0.012))
        body.addChildNode(chest)

        for (k, side) in [Float(-1), Float(1)].enumerated() {
            // La jambe : le bas du short, la cuisse, le genou, le mollet en chaussette, la chaussure.
            let hip = hips[k]
            hip.position = SCNVector3(side * 0.09, 0.88, 0)
            hip.addChildNode(Figure.limb(0.092, 0.08, 0.2, kit.shorts))
            hip.addChildNode(Figure.limb(0.08, 0.058, 0.44, skin))
            let knee = knees[k]
            knee.position = SCNVector3(0, -0.43, 0)
            knee.addChildNode(Figure.egg(0.118, 0.118, 0.118, skin, 0, 0, 0))
            knee.addChildNode(Figure.limb(0.06, 0.04, 0.41, kit.socks))
            knee.addChildNode(Figure.egg(0.105, 0.16, 0.12, kit.socks, 0, -0.14, 0.012))
            knee.addChildNode(Figure.egg(0.1, 0.085, 0.25, boots, 0, -0.425, -0.055))
            hip.addChildNode(knee)
            body.addChildNode(hip)

            // Le bras : l'épaule, la manche, le coude, l'avant-bras, la main.
            let shoulder = shoulders[k]
            shoulder.position = SCNVector3(side * 0.2, 0.45, 0)
            shoulder.addChildNode(Figure.egg(0.13, 0.13, 0.13, kit.shirt, 0, 0, 0))
            shoulder.addChildNode(Figure.limb(0.056, 0.044, 0.27, keeper ? kit.shirt : skin))
            shoulder.addChildNode(Figure.limb(0.062, 0.056, 0.13, kit.shirt))
            let elbow = elbows[k]
            elbow.position = SCNVector3(0, -0.27, 0)
            elbow.addChildNode(Figure.egg(0.086, 0.086, 0.086, keeper ? kit.shirt : skin, 0, 0, 0))
            elbow.addChildNode(Figure.limb(0.042, 0.032, 0.25, keeper ? kit.shirt : skin))
            elbow.addChildNode(Figure.egg(keeper ? 0.12 : 0.075, keeper ? 0.13 : 0.09, keeper ? 0.1 : 0.06, keeper ? Figure.paint(0xF4F4F4) : skin, 0, -0.28, 0))
            shoulder.addChildNode(elbow)
            chest.addChildNode(shoulder)
        }
        root.scale = SCNVector3(1.16, 1.16, 1.16)
    }

    /// Place le joueur à (x, y), tourné vers (fx, fy), dans la posture voulue.
    func show(x: Double, y: Double, fx: Double, fy: Double, pose: Pose, dt: Double) {
        let moved = placed ? min(0.5, hypot(x - lastX, y - lastY)) : 0
        lastX = x
        lastY = y
        placed = true
        root.position = SCNVector3(Float(x), 0, Float(-y))
        let ease = Float(min(1, dt * 14))

        // Il se tourne vers là où il va, sans à-coup. Le gardien fait toujours face au terrain.
        if keeper {
            yaw = facing
        } else {
            var turn = Float(atan2(-fx, fy)) - yaw
            while turn > Float.pi { turn -= 2 * Float.pi }
            while turn < -Float.pi { turn += 2 * Float.pi }
            yaw += turn * Float(min(1, dt * 12))
        }
        root.eulerAngles = SCNVector3(0, yaw, 0)

        var leanTo: Float = 0, rollTo: Float = 0, reachTo: Float = 0
        var grounded = false
        switch pose {
        case .upright:
            break
        case .slide:
            leanTo = 1.32
            grounded = true
        case .down(let left):
            leanTo = 1.32 * Float(min(1, left / 0.35))
            grounded = left > 0.2
        case .dive(let side, let left):
            rollTo = Float(side) * 1.38 * Float(min(1, left / 0.3))
            reachTo = 1
        case .hold:
            reachTo = 0.45
        }
        lean += (leanTo - lean) * ease
        roll += (rollTo - roll) * ease
        reach += (reachTo - reach) * ease
        // Debout, l'ombre est longue et étroite ; couché, elle se ramasse sous lui.
        let flat = min(1, max(abs(lean), abs(roll)) / 1.3)
        let long = 2.3 - 1.2 * flat, wide = 0.8 + 0.75 * flat
        let far = Double(long) * 0.36
        shadow.position = SCNVector3(Float(x + Stage.castX * far / 0.71), 0.03, Float(-(y + Stage.castY * far / 0.71)))
        shadow.scale = SCNVector3(wide, 1, long)

        let speed = dt > 0 ? moved / dt : 0
        effort += (Float(min(1, speed / 3.2)) - effort) * Float(min(1, dt * 8))
        stride += moved * 2.9
        let a = Float(sin(stride)), b = Float(cos(stride))
        // Penché en avant quand il court, couché en arrière quand il tacle. Les épaules tournent à chaque foulée,
        // à contresens des hanches, et le corps monte et descend.
        body.eulerAngles = SCNVector3(lean - 0.24 * effort, 0, roll)
        body.position = SCNVector3(0, abs(a) * 0.05 * effort - (keeper ? 0.04 : 0.01), 0)
        chest.eulerAngles = SCNVector3(grounded ? 0 : -0.06 * effort, grounded ? 0 : -a * 0.3 * effort, 0)

        if grounded {
            // À terre : une jambe tendue vers le ballon, l'autre repliée, les bras en arrière.
            hips[0].eulerAngles = SCNVector3(0.3, 0, 0)
            knees[0].eulerAngles = SCNVector3(0, 0, 0)
            hips[1].eulerAngles = SCNVector3(1.0, 0, 0)
            knees[1].eulerAngles = SCNVector3(-1.7, 0, 0)
            shoulders[0].eulerAngles = SCNVector3(-0.7, 0, -0.9)
            shoulders[1].eulerAngles = SCNVector3(-0.7, 0, 0.9)
            elbows[0].eulerAngles = SCNVector3(0.5, 0, 0)
            elbows[1].eulerAngles = SCNVector3(0.5, 0, 0)
            return
        }
        // La foulée : la cuisse balance, le genou plie quand la jambe revient vers l'avant.
        // Même à l'arrêt il n'est pas au garde-à-vous : genoux fléchis, pieds un peu écartés, prêt à partir.
        let crouch: Float = keeper ? 0.26 : 0.1
        let apart: Float = 0.07 * (1 - effort)
        hips[0].eulerAngles = SCNVector3(a * 1.0 * effort + crouch, 0, -apart)
        hips[1].eulerAngles = SCNVector3(-a * 1.0 * effort + crouch, 0, apart)
        knees[0].eulerAngles = SCNVector3(-(0.15 + max(0, b) * 1.5) * effort - crouch * 2, 0, 0)
        knees[1].eulerAngles = SCNVector3(-(0.15 + max(0, -b) * 1.5) * effort - crouch * 2, 0, 0)
        // Les bras balancent à contretemps, coudes pliés. Ceux du gardien s'écartent, puis se tendent au-dessus de la tête.
        let spread: Float = keeper ? 0.6 * (1 - reach) : 0.16
        let up = reach * 2.85
        shoulders[0].eulerAngles = SCNVector3(-a * 0.95 * effort + up, 0, -spread)
        shoulders[1].eulerAngles = SCNVector3(a * 0.95 * effort + up, 0, spread)
        let bend = (keeper ? 0.6 : 0.4) + 1.2 * effort
        elbows[0].eulerAngles = SCNVector3(bend * (1 - reach), 0, 0)
        elbows[1].eulerAngles = SCNVector3(bend * (1 - reach), 0, 0)
    }
}

// MARK: - La scène en 3D

/// Le stade en 3D (SceneKit), vu de derrière le ballon comme une caméra de télévision : la pelouse tondue en bandes
/// avec son grain, les lignes, le but et son filet, les panneaux lumineux, les tribunes, les joueurs et leurs ombres.
///
/// Repère de la scène : x vers la droite, y vers le haut, z vers le joueur. Un point (x, y) du terrain, à la
/// hauteur h, se pose en (x, h, -y) : le but est au fond de l'écran.
///
/// La partie avance ici, dans la boucle d'affichage de SceneKit : chaque image montre l'état qu'on vient de calculer.
final class Stage: NSObject, SCNSceneRendererDelegate {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    let theme: Theme
    /// Le sport : il décide du sol (pelouse ou parquet), de la cible (but ou panier) et du ballon.
    let sport: Sport
    /// La partie montrée.
    var play: Play?
    /// Ce que le joueur a choisi au vestiaire (le but, la tenue du ballon) et sa caméra (vue de dessus ou de derrière).
    private let goalLook: GoalLook
    private let overhead: Bool

    private let ball = SCNNode()
    private let ballSkin = SCNNode()
    /// Le ballon est élastique : il s'étire dans le sens du coup de doigt, s'écrase en retombant ou quand on le frappe,
    /// puis tremble un instant avant de reprendre sa forme. `ballPull` porte l'étirement, tourné dans le sens du coup ;
    /// `ballBack` annule cette rotation pour que le ballon continue de rouler normalement.
    private let ballPull = SCNNode()
    private let ballBack = SCNNode()
    /// Deux ressorts : l'étirement couché (dans le sens `pullTurn`) et l'étirement debout, chacun avec sa vitesse.
    private var pull: Float = 0
    private var pullSpeed: Float = 0
    private var pullTurn: Float = 0
    private var bounce: Float = 0
    private var bounceSpeed: Float = 0
    private let ballShade: SCNNode
    private var spin = simd_quatf(angle: 0, axis: simd_float3(0, 1, 0))
    private let kit = Kit()
    private let keeperKit = Kit()
    private var figures: [Figure] = []
    /// En match : nos coéquipiers puis notre gardien, leurs couleurs, et notre but.
    private let mateKit = Kit()
    private let guardKit = Kit()
    private var mates: [Figure] = []
    private let ownGoal = SCNNode()
    private var shownTeam = -1
    private var lastTime: TimeInterval?
    private var eyeX = 0.0
    /// Le tremblement de la caméra après une frappe de feu (de 1 à 0).
    private var shake: Float = 0
    /// Le but (poteaux et filets) : une frappe de feu qui s'y écrase gonfle les filets.
    private let goalNode = SCNNode()
    /// Les flammes du ballon : quelques braises quand la jauge de feu est pleine, un brasier pendant la frappe de feu.
    private let flames = SCNParticleSystem()
    /// De combien la caméra regarde vers le bas, en radians (réglé selon la forme de l'écran).
    private var tilt = 33.0 * .pi / 180
    private var eyeY = Match.length / 2
    private let confetti = SCNNode()
    /// La frappe qu'on arme : la cible dans le but, la trajectoire en perles, et la caméra qui descend derrière le ballon.
    private let target = SCNNode()
    private let targetPaint = SCNMaterial()
    private var path: [SCNNode] = []
    /// Les traces laissées dans l'herbe par les tacles glissés : la dernière posée par chaque joueur, et toutes celles du terrain.
    private var lastMark: [Int: (x: Double, y: Double)] = [:]
    private var marks: [SCNNode] = []
    private static let markLimit = 320
    private var lowered = 0.0
    /// Les défis du niveau qu'on montre (un bit par défi), et leur habillage : la pluie qui tombe, le vent qu'on voit
    /// passer. Les deux suivent la caméra.
    private var shownTwist = -1
    private let weather = SCNNode()
    private let rain = SCNParticleSystem()
    private let gusts = SCNParticleSystem()

    init(theme index: Int, skin: String, sport: Sport = .foot, goal: String = "classic", outfit: String = "none", overhead: Bool = false) {
        theme = Theme.all[((index % Theme.all.count) + Theme.all.count) % Theme.all.count]
        self.sport = sport
        goalLook = GoalLook.of(goal)
        self.overhead = overhead
        ballShade = Stage.shade(size: 1.35, strength: 0.7)
        super.init()
        buildLight()
        buildGround()
        buildSurroundings()
        switch sport {
        case .foot: buildGoal(goalNode, ours: false)
        case .basket: buildHoop()
        case .match:
            buildGoal(goalNode, ours: false)
            buildGoal(ownGoal, ours: true)
        }
        buildTeam()
        if sport.versus { buildMates() }
        buildBall(skin: skin)
        buildOutfit(outfit)
        buildAim()
        buildWeather()
        scene.rootNode.addChildNode(confetti)
        sync(Match(sport: sport), dt: 0)
    }

    // MARK: Lumière, caméra

    private func buildLight() {
        scene.background.contents = UIColor(hex: theme.sky)
        scene.fogColor = UIColor(hex: theme.sky)
        scene.fogStartDistance = 60
        scene.fogEndDistance = 150

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = theme.ambient
        ambient.color = UIColor(hex: theme.light)
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)

        // Le soleil (ou les projecteurs) : il vient de derrière la caméra, à gauche. Les ombres des joueurs et du ballon
        // sont des taches douces couchées dans son sens (voir `Stage.cast`) : nettes à cette distance, et sans calcul.
        let sun = SCNLight()
        sun.type = .directional
        sun.intensity = theme.sun
        sun.color = UIColor(hex: theme.light)
        let sunNode = SCNNode()
        sunNode.light = sun
        sunNode.position = SCNVector3(-16, 36, 20)
        sunNode.look(at: SCNVector3(0, 0, 0), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
        scene.rootNode.addChildNode(sunNode)

        let camera = SCNCamera()
        camera.zNear = 1
        camera.zFar = 360
        cameraNode.camera = camera
        scene.rootNode.addChildNode(cameraNode)
    }

    /// Règle l'angle de vue selon la forme de l'écran : sur un écran haut on voit toute la largeur utile du terrain,
    /// sur un écran large on garde la même hauteur de champ qu'un iPad debout.
    func frame(size: CGSize) {
        guard size.width > 1, size.height > 1, let camera = cameraNode.camera else { return }
        let aspect = Double(size.width / size.height)
        // La moitié de l'angle de vue en hauteur, en degrés.
        let half: Double
        if aspect < 0.8 {
            let wide = aspect < 0.6 ? 34.0 : 40.0
            camera.projectionDirection = .horizontal
            camera.fieldOfView = wide
            half = atan(tan(wide / 2 * .pi / 180) / aspect) * 180 / .pi
        } else {
            camera.projectionDirection = .vertical
            camera.fieldOfView = 58
            half = 29
        }
        // Sur un écran très haut, la caméra plonge un peu plus : sinon le haut de l'écran ne montrerait que les tribunes.
        tilt = max(33, half + 2) * .pi / 180
    }

    private func aim(_ match: Match, dt: Double) {
        // La caméra suit le ballon de derrière, sans jamais tourner : un coup de doigt vers le haut, c'est toujours vers le but.
        // Elle se tient assez bas et regarde loin devant (une trentaine de degrés sous l'horizon) : le ballon est aux deux
        // tiers de l'écran, et on voit venir toute l'équipe jusqu'au but.
        // En arrivant près du but elle s'arrête et plonge vers la pelouse, pour ne pas filmer que les tribunes.
        // Le terrain est plus large que l'écran : elle glisse de côté avec lui, sans jamais montrer que les tribunes.
        // Au basket, le ballon part dans les gradins : elle le suit un peu plus loin, sur les côtés et derrière le panier.
        let hoops = sport == .basket
        if overhead {
            // La vue de dessus : haut au-dessus du ballon, elle regarde presque à la verticale, un peu vers l'avant.
            // Le haut de l'écran reste le côté du but ; elle ne descend pas pour armer une frappe.
            // Elle s'arrête avant la ligne de fond, pour ne pas filmer que les tribunes : de là-haut on voit encore
            // le but, et au basket les premiers rangs des gradins où le ballon rebondit.
            let slack = Match.width / 2 - (hoops ? -2 : 6)
            let wantX = max(-slack, min(slack, match.x * 0.75))
            let wantY = max(hoops ? 2 : 6, min(Match.length - (hoops ? 12 : 16), match.y))
            let ease = dt <= 0 || abs(wantY - eyeY) > 22 ? 1 : min(1, dt * 7)
            eyeX += (wantX - eyeX) * ease
            eyeY += (wantY - eyeY) * ease
            shake = max(0, shake - Float(dt) * 2.2)
            if match.blaze, match.state == .play { shake = max(shake, 0.45) }
            let jolt = min(1.3, shake * shake) * 0.55
            weather.position = SCNVector3(Float(eyeX), 0, Float(-(eyeY + 2)))
            cameraNode.position = SCNVector3(Float(eyeX) + Float.random(in: -1...1) * jolt, 30 + Float.random(in: -1...1) * jolt, -Float(eyeY - 6))
            cameraNode.look(at: SCNVector3(Float(eyeX), 0, -Float(eyeY + 5)), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
            return
        }
        let slack = Match.width / 2 + (hoops ? 4 : -6)
        let wantX = max(-slack, min(slack, match.x * 0.8))
        let wantY = max(4, min(Match.length - (hoops ? 3 : 7), match.y))
        // Un saut d'un temps fort à l'autre (au ralenti de fin de partie) : la caméra s'y pose d'un coup.
        let ease = dt <= 0 || abs(wantY - eyeY) > 22 ? 1 : min(1, dt * 7)
        eyeX += (wantX - eyeX) * ease
        eyeY += (wantY - eyeY) * ease
        let lookY = min(eyeY - 16.1 + 14.1 / tan(tilt), Match.length + (hoops ? 3 : -2))
        weather.position = SCNVector3(Float(eyeX), 0, Float(-(eyeY + 2)))
        // Quand on arme une frappe, elle descend derrière le ballon, face au but.
        lowered += ((match.state == .aim ? 1 : 0) - lowered) * (dt <= 0 ? 0 : min(1, dt * 5))
        let k = lowered * lowered * (3 - 2 * lowered)
        func blend(_ high: Double, _ low: Double) -> Float { Float(high + (low - high) * k) }
        shake = max(0, shake - Float(dt) * 2.2)
        // Pendant toute la frappe de feu, l'image vibre un peu ; au départ et à l'impact, beaucoup.
        if match.blaze, match.state == .play { shake = max(shake, 0.45) }
        let jolt = min(1.3, shake * shake) * 0.55
        // Où elle se pose pour armer une frappe, et ce qu'elle regarde alors.
        var low = (x: match.x * 0.85, high: 3.3, y: match.y - 7.5)
        var seen = (x: match.x * 0.35, high: 1.3, y: Match.length)
        if hoops {
            // Pour armer un tir au basket, elle reste plus haut, face au panier, et recule assez pour montrer à la fois
            // le ballon et l'anneau, même quand le ballon est sur un côté ou derrière le panier, dans le public.
            let back = max(11.5, (abs(match.x) * 0.5 + 2.5) / 0.3)
            low = (match.x * 0.5, 7.2 + (back - 11.5) * 0.45, min(match.y, Match.hoopY - 1) - back)
            seen = (low.x, 2.4, Match.hoopY)
        }
        cameraNode.position = SCNVector3(blend(eyeX, low.x) + Float.random(in: -1...1) * jolt,
                                         blend(14.1, low.high) + Float.random(in: -1...1) * jolt,
                                         -blend(eyeY - 16.1, low.y))
        cameraNode.look(at: SCNVector3(blend(eyeX, seen.x), blend(0, seen.high), -blend(lookY, seen.y)),
                        up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, -1))
    }

    // MARK: Les défis

    /// La pluie et le vent : deux nuages de traits clairs, éteints tant qu'aucun défi ne les demande.
    private func buildWeather() {
        rain.birthRate = 0
        rain.particleLifeSpan = 0.75
        rain.particleSize = 0.045
        rain.stretchFactor = 0.035
        rain.particleColor = UIColor(white: 0.92, alpha: 0.55)
        rain.emitterShape = SCNBox(width: 46, height: 0.2, length: 46, chamferRadius: 0)
        rain.birthLocation = .volume
        rain.emittingDirection = SCNVector3(0.06, -1, 0)
        rain.spreadingAngle = 0
        rain.particleVelocity = 24
        rain.isLocal = false
        rain.isLightingEnabled = false
        rain.blendMode = .alpha
        rain.writesToDepthBuffer = false
        let high = SCNNode()
        high.position = SCNVector3(0, 17, 0)
        high.addParticleSystem(rain)
        weather.addChildNode(high)

        gusts.birthRate = 0
        gusts.particleLifeSpan = 1.1
        gusts.particleSize = 0.05
        gusts.stretchFactor = 0.09
        gusts.particleColor = UIColor(white: 1, alpha: 0.4)
        gusts.emitterShape = SCNBox(width: 50, height: 5, length: 44, chamferRadius: 0)
        gusts.birthLocation = .volume
        gusts.emittingDirection = SCNVector3(1, 0, 0)
        gusts.spreadingAngle = 0
        gusts.particleVelocity = 18
        gusts.isLocal = false
        gusts.isLightingEnabled = false
        gusts.blendMode = .alpha
        gusts.writesToDepthBuffer = false
        let low = SCNNode()
        low.position = SCNVector3(0, 3, 0)
        low.addParticleSystem(gusts)
        weather.addChildNode(low)
        scene.rootNode.addChildNode(weather)
    }

    /// Habille le niveau selon ses défis : le brouillard tombe, la pluie se met à tomber, le colosse grandit.
    private func dress(_ match: Match) {
        let fog = match.has(.fog)
        scene.fogColor = fog ? UIColor(white: 0.3 + 0.5 * theme.stands, alpha: 1) : UIColor(hex: theme.sky)
        // (Vue de dessus, la caméra est plus loin de tout : le brouillard commence plus loin lui aussi.)
        scene.fogStartDistance = fog ? (overhead ? 30 : 15) : (overhead ? 90 : 60)
        scene.fogEndDistance = fog ? (overhead ? 52 : 40) : (overhead ? 220 : 150)
        // (Au basket on joue en salle : pas de pluie, le parquet est seulement ciré.)
        rain.birthRate = match.has(.rain) && sport != .basket ? 900 : 0
        let tall: Float = match.has(.giant) ? 1.16 * 1.75 : 1.16
        figures[Match.giantAt].root.scale = SCNVector3(tall, tall, tall)
    }

    /// Le vent qu'on voit passer : des traits qui filent dans son sens, d'autant plus nombreux qu'il souffle fort.
    private func blow(_ wind: Double) {
        let rate = CGFloat(abs(wind) * 22)
        if abs(gusts.birthRate - rate) > 8 { gusts.birthRate = rate }
        let side: Float = wind >= 0 ? 1 : -1
        if gusts.emittingDirection.x != side { gusts.emittingDirection = SCNVector3(side, 0, 0) }
    }

    // MARK: La pelouse

    private static let margin = 7.0
    private static let grain = 24.0

    /// Une ombre ronde et douce posée sous un joueur ou sous le ballon, en plus de l'ombre portée : elle l'ancre au sol.
    /// Elle flotte à trois centimètres de l'herbe et n'écrit pas dans la profondeur : les joueurs se dessinent par-dessus.
    static func shade(size: CGFloat, strength: CGFloat) -> SCNNode {
        let plane = SCNPlane(width: size, height: size)
        let m = SCNMaterial()
        m.diffuse.contents = shadeImage
        m.lightingModel = .constant
        m.writesToDepthBuffer = false
        m.transparency = strength
        plane.firstMaterial = m
        let node = SCNNode(geometry: plane)
        node.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        node.position = SCNVector3(0, 0.03, 0)
        node.renderingOrder = -5
        node.castsShadow = false
        return node
    }

    /// De combien l'ombre s'éloigne, en travers (x) et vers le but (y), pour chaque unité de hauteur.
    static let castX = 0.44
    static let castY = 0.56

    /// L'ombre portée d'un joueur : une tache allongée, couchée dans le sens de la lumière, qui part de ses pieds.
    static func cast() -> SCNNode {
        let blot = shade(size: 1, strength: 0.62)
        blot.position = SCNVector3(0, 0, 0)
        let holder = SCNNode()
        holder.addChildNode(blot)
        holder.eulerAngles = SCNVector3(0, -Float(atan2(castX, castY)), 0)
        holder.position = SCNVector3(0, 0.03, 0)
        return holder
    }

    /// Un flocon de lumière : un rond blanc qui s'efface vers ses bords (une flamme, une fois teinté et additionné).
    private static let glowImage: UIImage = {
        let side: CGFloat = 64
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            let colors = [UIColor(white: 1, alpha: 1).cgColor, UIColor(white: 1, alpha: 0.5).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.4, 1]) else { return }
            ctx.cgContext.drawRadialGradient(gradient, startCenter: CGPoint(x: side / 2, y: side / 2), startRadius: 0,
                                             endCenter: CGPoint(x: side / 2, y: side / 2), endRadius: side / 2, options: [])
        }
    }()

    private static let shadeImage: UIImage = {
        let side: CGFloat = 96
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            let colors = [UIColor(white: 0, alpha: 1).cgColor, UIColor(white: 0, alpha: 0.85).cgColor, UIColor(white: 0, alpha: 0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.55, 1]) else { return }
            ctx.cgContext.drawRadialGradient(gradient, startCenter: CGPoint(x: side / 2, y: side / 2), startRadius: 0,
                                             endCenter: CGPoint(x: side / 2, y: side / 2), endRadius: side / 2, options: [])
        }
    }()

    /// La pelouse d'un seul tenant : les bandes de tonte, le grain de l'herbe par-dessus, puis les lignes.
    private static func groundImage(_ theme: Theme) -> UIImage {
        let m = margin, g = CGFloat(grain)
        let width = Match.width, length = Match.length
        let size = CGSize(width: CGFloat(width + 2 * m) * g, height: CGFloat(length + 2 * m) * g)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        func px(_ x: Double) -> CGFloat { CGFloat(x + width / 2 + m) * g }
        func py(_ y: Double) -> CGFloat { CGFloat(length + m - y) * g }
        func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
            CGRect(x: px(x - w / 2), y: py(y + h / 2), width: CGFloat(w) * g, height: CGFloat(h) * g)
        }
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let c = ctx.cgContext
            UIColor(hex: theme.around).setFill()
            c.fill(CGRect(origin: .zero, size: size))
            // Les bandes de tonte, en travers du terrain
            let band = 5.0
            var k = 0
            while Double(k) * band < length {
                let from = Double(k) * band, to = min(length, from + band)
                UIColor(hex: k % 2 == 0 ? theme.grassA : theme.grassB).setFill()
                c.fill(rect(0, (from + to) / 2, width, to - from))
                k += 1
            }
            // Le grain de l'herbe : une image grise posée en « overlay », qui éclaircit et assombrit brin par brin.
            if let grass = UIImage(named: "grass")?.cgImage {
                c.saveGState()
                c.setBlendMode(.overlay)
                c.draw(grass, in: CGRect(x: 0, y: 0, width: 384, height: 384), byTiling: true)
                c.restoreGState()
            }
            // Les lignes : un peu usées, pas tout à fait blanches.
            UIColor(white: 0.96, alpha: 0.86).setStroke()
            UIColor(white: 0.96, alpha: 0.86).setFill()
            c.setLineWidth(g * 0.14)
            c.stroke(rect(0, length / 2, width, length))
            let boxWide = Match.goal * 2 + 9, boxDeep = 9.5
            let smallWide = Match.goal * 2 + 3, smallDeep = 3.2
            for end in [0.0, 1.0] {
                let sign = end == 0 ? 1.0 : -1.0, base = end == 0 ? 0.0 : length
                c.stroke(rect(0, base + sign * boxDeep / 2, boxWide, boxDeep))
                c.stroke(rect(0, base + sign * smallDeep / 2, smallWide, smallDeep))
                c.fillEllipse(in: rect(0, base + sign * 6.4, 0.34, 0.34))
                // L'arc de la surface
                let centre = CGPoint(x: px(0), y: py(base + sign * 6.4))
                let from: CGFloat = end == 0 ? -0.794 * .pi : 0.206 * .pi
                c.addArc(center: centre, radius: g * 5.2, startAngle: from, endAngle: from + 0.588 * .pi, clockwise: false)
                c.strokePath()
            }
            c.move(to: CGPoint(x: px(-width / 2), y: py(length / 2)))
            c.addLine(to: CGPoint(x: px(width / 2), y: py(length / 2)))
            c.strokePath()
            c.strokeEllipse(in: rect(0, length / 2, 11, 11))
            c.fillEllipse(in: rect(0, length / 2, 0.44, 0.44))
            // Les quarts de cercle des corners
            for cx in [-width / 2, width / 2] {
                for cy in [0.0, length] {
                    c.saveGState()
                    c.clip(to: rect(0, length / 2, width, length))
                    c.strokeEllipse(in: rect(cx, cy, 2, 2))
                    c.restoreGState()
                }
            }
        }
    }

    /// Le parquet du basket : des lattes de bois clair dans le sens de la longueur, les deux raquettes peintes, les lignes
    /// (touches, médiane, rond central, lignes à trois points).
    private static func courtImage(_ theme: Theme) -> UIImage {
        let m = margin, g = CGFloat(grain)
        let width = Match.width, length = Match.length
        let size = CGSize(width: CGFloat(width + 2 * m) * g, height: CGFloat(length + 2 * m) * g)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        func px(_ x: Double) -> CGFloat { CGFloat(x + width / 2 + m) * g }
        func py(_ y: Double) -> CGFloat { CGFloat(length + m - y) * g }
        func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGRect {
            CGRect(x: px(x - w / 2), y: py(y + h / 2), width: CGFloat(w) * g, height: CGFloat(h) * g)
        }
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let c = ctx.cgContext
            UIColor(hex: 0x1B1E26).setFill()
            c.fill(CGRect(origin: .zero, size: size))
            // Les lattes : des bandes étroites de trois teintes de bois, sur toute la longueur.
            let tones: [UInt32] = [0xD49A5C, 0xCB9052, 0xDCA468]
            let plank = 1.0
            var k = 0
            while Double(k) * plank < width {
                UIColor(hex: tones[(k * 7 + k / 3) % tones.count]).setFill()
                c.fill(rect(-width / 2 + (Double(k) + 0.5) * plank, length / 2, plank, length))
                k += 1
            }
            // Les joints entre les lattes, à peine visibles
            UIColor(white: 0, alpha: 0.07).setFill()
            for j in 1..<Int(width / plank) {
                c.fill(rect(-width / 2 + Double(j) * plank, length / 2, 0.05, length))
            }
            // Les raquettes, peintes à la couleur du stade
            UIColor(hex: theme.glow).withAlphaComponent(0.5).setFill()
            for base in [0.0, length] {
                let sign = base == 0 ? 1.0 : -1.0
                c.fill(rect(0, base + sign * Match.paintDeep / 2, Match.paintHalf * 2, Match.paintDeep))
            }
            UIColor(white: 0.98, alpha: 0.92).setStroke()
            c.setLineWidth(g * 0.16)
            c.stroke(rect(0, length / 2, width, length))
            c.move(to: CGPoint(x: px(-width / 2), y: py(length / 2)))
            c.addLine(to: CGPoint(x: px(width / 2), y: py(length / 2)))
            c.strokePath()
            c.strokeEllipse(in: rect(0, length / 2, 9, 9))
            for base in [0.0, length] {
                let sign = base == 0 ? 1.0 : -1.0
                c.stroke(rect(0, base + sign * Match.paintDeep / 2, Match.paintHalf * 2, Match.paintDeep))
                // Le rond des lancers francs, au sommet de la raquette
                c.strokeEllipse(in: rect(0, base + sign * Match.paintDeep, Match.paintHalf * 2, Match.paintHalf * 2))
                // La ligne à trois points : un arc autour du panier, coupé par les touches
                c.saveGState()
                c.clip(to: rect(0, length / 2, width, length))
                c.strokeEllipse(in: rect(0, base + sign * (length - Match.hoopY), Match.arc * 2, Match.arc * 2))
                c.restoreGState()
            }
        }
    }

    private func buildGround() {
        let m = Stage.margin
        // Très loin autour : la même herbe sombre, pour ne jamais voir le bord du monde.
        let far = SCNPlane(width: 500, height: 600)
        let farPaint = SCNMaterial()
        farPaint.diffuse.contents = UIColor(hex: theme.around).dimmed(0.8)
        farPaint.lightingModel = .lambert
        far.firstMaterial = farPaint
        let farNode = SCNNode(geometry: far)
        farNode.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        farNode.position = SCNVector3(0, -0.06, Float(-Match.length / 2))
        farNode.renderingOrder = -11
        farNode.castsShadow = false
        scene.rootNode.addChildNode(farNode)

        let plane = SCNPlane(width: CGFloat(Match.width + 2 * m), height: CGFloat(Match.length + 2 * m))
        let paint = SCNMaterial()
        switch sport {
        case .foot, .match: paint.diffuse.contents = Stage.groundImage(theme)
        case .basket: paint.diffuse.contents = Stage.courtImage(theme)
        }
        paint.diffuse.mipFilter = .linear
        paint.diffuse.maxAnisotropy = 8
        paint.lightingModel = .lambert
        plane.firstMaterial = paint
        let node = SCNNode(geometry: plane)
        node.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        node.position = SCNVector3(0, 0, Float(-Match.length / 2))
        node.renderingOrder = -10
        node.castsShadow = false
        scene.rootNode.addChildNode(node)
    }

    // MARK: Panneaux et tribunes

    /// Un panneau lumineux : fond sombre, une bande de couleur, un liseré clair.
    private func boardImage(_ k: Int) -> UIImage {
        let size = CGSize(width: 256, height: 48)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let glow = UIColor(hex: theme.glow)
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let c = ctx.cgContext
            UIColor(hex: 0x0C1016).setFill()
            c.fill(CGRect(origin: .zero, size: size))
            (k % 2 == 0 ? glow : UIColor(white: 0.9, alpha: 1)).withAlphaComponent(k % 2 == 0 ? 0.95 : 0.2).setFill()
            c.fill(CGRect(x: 8, y: 12, width: size.width - 16, height: 24))
            UIColor(white: 1, alpha: 0.5).setFill()
            c.fill(CGRect(x: 0, y: 0, width: size.width, height: 3))
        }
    }

    private func buildSurroundings() {
        // Au basket, les panneaux sont là où la règle les met, et les gradins commencent juste derrière.
        let hoops = sport == .basket
        let side = Match.width / 2 + 3.0
        let from = hoops ? -Match.boards : -5.0, to = Match.length + (hoops ? Match.boards : 5.0)
        let gap: Float = hoops ? 0.3 : 2.2
        let group = SCNNode()
        let faces = [boardImage(0), boardImage(1)]

        func panel(_ x: Double, _ y: Double, _ long: Double, alongX: Bool, _ k: Int) {
            let box = SCNBox(width: CGFloat(alongX ? long - 0.06 : 0.16), height: 0.9, length: CGFloat(alongX ? 0.16 : long - 0.06), chamferRadius: 0)
            let paint = SCNMaterial()
            paint.diffuse.contents = faces[k % 2]
            // Les panneaux éclairent d'eux-mêmes, surtout la nuit.
            paint.emission.contents = faces[k % 2]
            paint.emission.intensity = 0.55
            paint.lightingModel = .lambert
            box.firstMaterial = paint
            let node = SCNNode(geometry: box)
            node.position = SCNVector3(Float(x), 0.45, Float(-y))
            group.addChildNode(node)
        }
        let long = 5.0
        var y = from, k = 0
        while y < to - 0.01 {
            let piece = min(long, to - y)
            panel(-side, y + piece / 2, piece, alongX: false, k)
            panel(side, y + piece / 2, piece, alongX: false, k + 1)
            y += piece
            k += 1
        }
        var x = -side
        k = 0
        while x < side - 0.01 {
            let piece = min(long, side - x)
            panel(x + piece / 2, to, piece, alongX: true, k)
            panel(x + piece / 2, from, piece, alongX: true, k + 1)
            x += piece
            k += 1
        }
        let boards = group.flattenedClone()
        boards.castsShadow = false
        scene.rootNode.addChildNode(boards)

        // Les tribunes : un muret sombre, puis un grand plan incliné couvert de sièges et de spectateurs.
        func stand(width: Double, at position: SCNVector3, turn: Float) {
            let deep = 30.0, slope = 0.95
            let plane = SCNPlane(width: CGFloat(width), height: CGFloat(deep))
            let paint = SCNMaterial()
            paint.diffuse.contents = UIImage(named: "stand") ?? UIColor(hex: 0x1C222E)
            paint.diffuse.wrapS = .repeat
            paint.diffuse.wrapT = .repeat
            paint.diffuse.contentsTransform = SCNMatrix4MakeScale(Float(width / 14), Float(deep / 7), 1)
            paint.diffuse.mipFilter = .linear
            paint.diffuse.maxAnisotropy = 4
            paint.multiply.contents = UIColor(white: theme.stands, alpha: 1)
            paint.lightingModel = .constant
            plane.firstMaterial = paint
            let tilt = SCNNode(geometry: plane)
            tilt.eulerAngles = SCNVector3(-Float(slope), 0, 0)
            tilt.position = SCNVector3(0, Float(deep / 2 * cos(slope)) + 1.8, -Float(deep / 2 * sin(slope)))
            tilt.castsShadow = false
            let wall = SCNNode(geometry: SCNBox(width: CGFloat(width), height: 1.8, length: 0.3, chamferRadius: 0))
            wall.geometry?.firstMaterial = solid(UIColor(hex: 0x141922).dimmed(0.4 + 0.6 * theme.stands))
            wall.position = SCNVector3(0, 0.9, 0)
            wall.castsShadow = false
            let holder = SCNNode()
            holder.addChildNode(tilt)
            holder.addChildNode(wall)
            holder.position = position
            holder.eulerAngles = SCNVector3(0, turn, 0)
            scene.rootNode.addChildNode(holder)
        }
        let longSide = Match.length + 70
        stand(width: longSide, at: SCNVector3(Float(side) + gap, 0, Float(-Match.length / 2)), turn: -Float.pi / 2)
        stand(width: longSide, at: SCNVector3(-Float(side) - gap, 0, Float(-Match.length / 2)), turn: Float.pi / 2)
        stand(width: Match.width + 70, at: SCNVector3(0, 0, -Float(to) - (hoops ? gap : 4.5)), turn: 0)
    }

    private func solid(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.diffuse.contents = color
        m.lightingModel = .lambert
        return m
    }

    // MARK: Le but

    private static let netImage: UIImage = {
        let side: CGFloat = 64
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            UIColor(white: 1, alpha: 0.6).setStroke()
            ctx.cgContext.setLineWidth(4)
            ctx.cgContext.stroke(CGRect(x: 0, y: 0, width: side, height: side))
        }
    }()

    /// Le panier (au basket) : un pied derrière la ligne de fond, la planche, l'anneau orange et son filet.
    private func buildHoop() {
        let hoop = goalNode
        let dark = solid(UIColor(white: 0.16, alpha: 1))
        let far = Float(-Match.length)
        // Le pied et son bras
        let pole = SCNNode(geometry: SCNCylinder(radius: 0.16, height: 3.6))
        pole.geometry?.firstMaterial = dark
        pole.position = SCNVector3(0, 1.8, far - 1.6)
        hoop.addChildNode(pole)
        let arm = SCNNode(geometry: SCNBox(width: 0.22, height: 0.22, length: 2.0, chamferRadius: 0.04))
        arm.geometry?.firstMaterial = dark
        arm.position = SCNVector3(0, 3.5, far - 0.3)
        hoop.addChildNode(arm)
        // La planche : blanche, un peu translucide, avec son carré
        let tall = Match.boardTop - Match.boardLow
        let board = SCNNode(geometry: SCNBox(width: CGFloat(Match.boardHalf * 2), height: CGFloat(tall), length: 0.1, chamferRadius: 0.03))
        let glass = SCNMaterial()
        glass.diffuse.contents = UIColor(white: 0.97, alpha: 0.82)
        glass.lightingModel = .constant
        board.geometry?.firstMaterial = glass
        board.position = SCNVector3(0, Float(Match.boardLow + tall / 2), Float(-(Match.boardY + 0.05)))
        hoop.addChildNode(board)
        let orange = solid(UIColor(hex: 0xF0621F))
        for (w, h, x, y) in [(1.5, 0.08, 0.0, 0.5), (1.5, 0.08, 0.0, -0.45), (0.08, 1.0, -0.71, 0.03), (0.08, 1.0, 0.71, 0.03)] {
            let bar = SCNNode(geometry: SCNBox(width: CGFloat(w), height: CGFloat(h), length: 0.02, chamferRadius: 0))
            bar.geometry?.firstMaterial = orange
            bar.position = SCNVector3(Float(x), Float(Match.hoopHigh + 0.55 + y), Float(-(Match.boardY - 0.02)))
            hoop.addChildNode(bar)
        }
        // L'anneau
        let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.78, pipeRadius: 0.065))
        ring.geometry?.firstMaterial = orange
        ring.position = SCNVector3(0, Float(Match.hoopHigh), Float(-Match.hoopY))
        hoop.addChildNode(ring)
        // Le filet : un cône ouvert qui se resserre vers le bas
        let cone = SCNCone(topRadius: 0.76, bottomRadius: 0.48, height: 1.0)
        let mesh = SCNMaterial()
        mesh.diffuse.contents = Stage.netImage
        mesh.diffuse.wrapS = .repeat
        mesh.diffuse.wrapT = .repeat
        mesh.diffuse.contentsTransform = SCNMatrix4MakeScale(14, 3, 1)
        mesh.lightingModel = .constant
        mesh.isDoubleSided = true
        mesh.writesToDepthBuffer = false
        let clear = SCNMaterial()
        clear.diffuse.contents = UIColor.clear
        clear.writesToDepthBuffer = false
        // Le flanc du cône porte le filet ; ses deux fonds restent ouverts.
        cone.materials = [mesh, clear, clear]
        let net = SCNNode(geometry: cone)
        net.position = SCNVector3(0, Float(Match.hoopHigh - 0.5), Float(-Match.hoopY))
        net.renderingOrder = 5
        net.castsShadow = false
        hoop.addChildNode(net)
        scene.rootNode.addChildNode(hoop)
    }

    /// Un but : celui d'en face, au fond du terrain, ou (en match) le nôtre, derrière nous, tourné dans l'autre sens.
    private func buildGoal(_ goal: SCNNode, ours: Bool) {
        let tall = 2.5, deep = 2.2
        // Les poteaux et les filets prennent les couleurs du but choisi au vestiaire ; certains luisent.
        let white = solid(UIColor(hex: goalLook.post))
        if goalLook.glows {
            white.emission.contents = UIColor(hex: goalLook.post)
            white.emission.intensity = 0.7
        }
        let netTint = UIColor(hex: goalLook.net)
        for side in [-1.0, 1.0] {
            let post = SCNNode(geometry: SCNCylinder(radius: 0.11, height: CGFloat(tall)))
            post.geometry?.firstMaterial = white
            post.position = SCNVector3(Float(side * Match.goal), Float(tall / 2), 0)
            goal.addChildNode(post)
        }
        let bar = SCNNode(geometry: SCNCylinder(radius: 0.11, height: CGFloat(Match.goal * 2 + 0.22)))
        bar.geometry?.firstMaterial = white
        bar.eulerAngles = SCNVector3(0, 0, Float.pi / 2)
        bar.position = SCNVector3(0, Float(tall), 0)
        goal.addChildNode(bar)

        func net(_ width: Double, _ height: Double) -> SCNNode {
            let plane = SCNPlane(width: CGFloat(width), height: CGFloat(height))
            let paint = SCNMaterial()
            paint.diffuse.contents = Stage.netImage
            paint.multiply.contents = netTint
            paint.diffuse.wrapS = .repeat
            paint.diffuse.wrapT = .repeat
            paint.diffuse.contentsTransform = SCNMatrix4MakeScale(Float(width / 0.32), Float(height / 0.32), 1)
            paint.diffuse.mipFilter = .linear
            paint.lightingModel = .constant
            paint.isDoubleSided = true
            paint.writesToDepthBuffer = false
            plane.firstMaterial = paint
            let node = SCNNode(geometry: plane)
            node.renderingOrder = 5
            node.castsShadow = false
            return node
        }
        let back = net(Match.goal * 2, tall)
        back.position = SCNVector3(0, Float(tall / 2), Float(-deep))
        goal.addChildNode(back)
        let roof = net(Match.goal * 2, deep)
        roof.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        roof.position = SCNVector3(0, Float(tall), Float(-deep / 2))
        goal.addChildNode(roof)
        for side in [-1.0, 1.0] {
            let wall = net(deep, tall)
            wall.eulerAngles = SCNVector3(0, Float.pi / 2, 0)
            wall.position = SCNVector3(Float(side * Match.goal), Float(tall / 2), Float(-deep / 2))
            goal.addChildNode(wall)
        }
        if ours {
            goal.eulerAngles = SCNVector3(0, Float.pi, 0)
        } else {
            goal.position = SCNVector3(0, 0, Float(-Match.length))
        }
        scene.rootNode.addChildNode(goal)
    }

    // MARK: L'équipe et le ballon

    private func buildTeam() {
        keeperKit.wear(shirt: 0xB6F03C, shorts: 0x1B1E24)
        for i in 0..<Match.spots.count {
            let figure = Figure(kit: kit, look: i)
            figures.append(figure)
            scene.rootNode.addChildNode(figure.root)
            scene.rootNode.addChildNode(figure.shadow)
        }
        let keeper = Figure(kit: keeperKit, look: 7, keeper: true)
        figures.append(keeper)
        scene.rootNode.addChildNode(keeper.root)
        scene.rootNode.addChildNode(keeper.shadow)
    }

    /// Les nôtres, en match : les coéquipiers en rouge et blanc, et notre gardien.
    private func buildMates() {
        mateKit.wear(shirt: 0xE5343A, shorts: 0xF4F4F4)
        guardKit.wear(shirt: 0x35D6F5, shorts: 0x1B1E24)
        for j in 0...Match.guardAt {
            let last = j == Match.guardAt
            let figure = Figure(kit: last ? guardKit : mateKit, look: j + 2, keeper: last, ours: true)
            mates.append(figure)
            scene.rootNode.addChildNode(figure.root)
            scene.rootNode.addChildNode(figure.shadow)
        }
    }

    /// La peau d'un ballon de basket : orange, avec ses coutures noires (l'équateur et quatre méridiens).
    private static let basketballImage: UIImage = {
        let size = CGSize(width: 512, height: 256)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let c = ctx.cgContext
            UIColor(hex: 0xE2702A).setFill()
            c.fill(CGRect(origin: .zero, size: size))
            // Un grain léger, pour que le ballon ne soit pas lisse
            UIColor(white: 0, alpha: 0.05).setFill()
            for k in 0..<900 {
                let x = CGFloat((k * 7919) % 512), y = CGFloat((k * 104729) % 256)
                c.fillEllipse(in: CGRect(x: x, y: y, width: 3, height: 3))
            }
            UIColor(white: 0.08, alpha: 1).setFill()
            c.fill(CGRect(x: 0, y: 125, width: 512, height: 6))
            for x in stride(from: 0, to: 512, by: 128) {
                c.fill(CGRect(x: CGFloat(x) - 3, y: 0, width: 6, height: 256))
            }
            c.fill(CGRect(x: 509, y: 0, width: 3, height: 256))
        }
    }()

    private func buildBall(skin: String) {
        let sphere = SCNSphere(radius: CGFloat(Match.ball))
        sphere.segmentCount = 40
        let paint = SCNMaterial()
        switch sport {
        case .foot, .match: paint.diffuse.contents = UIImage(named: "ball-" + skin) ?? UIImage(named: "ball-classic") ?? UIColor.white
        case .basket: paint.diffuse.contents = Stage.basketballImage
        }
        paint.diffuse.mipFilter = .linear
        paint.lightingModel = .blinn
        paint.specular.contents = UIColor(white: 0.3, alpha: 1)
        paint.shininess = 0.35
        sphere.firstMaterial = paint
        ballSkin.geometry = sphere
        // Les flammes : des flocons de lumière orange qui montent et restent en traînée derrière le ballon.
        flames.birthRate = 0
        flames.particleLifeSpan = 0.5
        flames.particleLifeSpanVariation = 0.2
        flames.particleSize = 0.8
        flames.particleSizeVariation = 0.35
        flames.particleImage = Stage.glowImage
        flames.particleColor = UIColor(red: 1, green: 0.5, blue: 0.08, alpha: 1)
        flames.particleColorVariation = SCNVector4(0.03, 0.2, 0, 0)
        flames.blendMode = .additive
        flames.isLightingEnabled = false
        flames.writesToDepthBuffer = false
        flames.emitterShape = SCNSphere(radius: CGFloat(Match.ball) * 0.9)
        flames.emittingDirection = SCNVector3(0, 1, 0)
        flames.spreadingAngle = 55
        flames.particleVelocity = 1.6
        flames.particleVelocityVariation = 1.0
        flames.acceleration = SCNVector3(0, 3.5, 0)
        flames.isLocal = false
        let fade = CAKeyframeAnimation()
        fade.values = [1.0, 0.75, 0.0]
        fade.keyTimes = [0, 0.5, 1]
        fade.duration = 1
        flames.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade)]
        ball.addParticleSystem(flames)
        ballBack.addChildNode(ballSkin)
        ballPull.addChildNode(ballBack)
        ball.addChildNode(ballPull)
        scene.rootNode.addChildNode(ball)
        scene.rootNode.addChildNode(ballShade)
    }

    /// La tenue du ballon, achetée au vestiaire : posée sur lui, elle ne roule pas avec lui. La casquette et les
    /// lunettes regardent vers la caméra.
    private func buildOutfit(_ code: String) {
        let r = Float(Match.ball)
        let holder = SCNNode()
        func shiny(_ color: UInt32) -> SCNMaterial {
            let m = solid(UIColor(hex: color))
            m.lightingModel = .blinn
            m.specular.contents = UIColor(white: 0.5, alpha: 1)
            return m
        }
        func add(_ shape: SCNGeometry, _ paint: SCNMaterial, x: Float = 0, y: Float, z: Float = 0) -> SCNNode {
            shape.firstMaterial = paint
            let node = SCNNode(geometry: shape)
            node.position = SCNVector3(x, y, z)
            node.castsShadow = false
            holder.addChildNode(node)
            return node
        }
        switch code {
        case "cap":
            let red = solid(UIColor(hex: 0xD13B4F))
            let dome = add(SCNSphere(radius: CGFloat(r * 0.66)), red, y: r * 0.62)
            dome.scale = SCNVector3(1, 0.62, 1)
            _ = add(SCNCylinder(radius: CGFloat(r * 0.5), height: 0.04), red, y: r * 0.66, z: r * 0.62)
        case "shades":
            let dark = shiny(0x101216)
            for side: Float in [-1, 1] {
                let lens = add(SCNCylinder(radius: CGFloat(r * 0.3), height: 0.05), dark, x: side * r * 0.36, y: r * 0.24, z: r * 0.9)
                lens.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            }
            _ = add(SCNBox(width: CGFloat(r * 0.3), height: 0.05, length: 0.05, chamferRadius: 0), dark, y: r * 0.28, z: r * 0.93)
        case "hat":
            let black = shiny(0x15161A)
            _ = add(SCNCylinder(radius: CGFloat(r * 0.78), height: 0.04), black, y: r * 0.74)
            _ = add(SCNCylinder(radius: CGFloat(r * 0.46), height: CGFloat(r * 0.95)), black, y: r * 0.74 + r * 0.475)
            _ = add(SCNCylinder(radius: CGFloat(r * 0.475), height: CGFloat(r * 0.16)), solid(UIColor(hex: 0xD13B4F)), y: r * 0.74 + r * 0.1)
        case "crown":
            let gold = shiny(0xF2C230)
            _ = add(SCNTube(innerRadius: CGFloat(r * 0.44), outerRadius: CGFloat(r * 0.52), height: CGFloat(r * 0.3)), gold, y: r * 0.9)
            for k in 0..<6 {
                let turn = Float(k) * Float.pi / 3
                _ = add(SCNCone(topRadius: 0, bottomRadius: CGFloat(r * 0.12), height: CGFloat(r * 0.34)), gold,
                        x: sin(turn) * r * 0.48, y: r * 1.2, z: cos(turn) * r * 0.48)
            }
        default:
            return
        }
        ball.addChildNode(holder)
    }

    private func buildAim() {
        // La cible : un anneau et un point, toujours visibles, même derrière le gardien ou le filet.
        targetPaint.lightingModel = .constant
        targetPaint.readsFromDepthBuffer = false
        targetPaint.writesToDepthBuffer = false
        let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.44, pipeRadius: 0.05))
        ring.geometry?.firstMaterial = targetPaint
        ring.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        target.addChildNode(ring)
        let dot = SCNNode(geometry: SCNSphere(radius: 0.09))
        dot.geometry?.firstMaterial = targetPaint
        target.addChildNode(dot)
        target.renderingOrder = 20
        target.castsShadow = false
        target.isHidden = true
        scene.rootNode.addChildNode(target)

        // La trajectoire : une suite de perles, du ballon jusqu'à la ligne de but.
        let pearl = SCNMaterial()
        pearl.diffuse.contents = UIColor(hex: 0xFFE9A8)
        pearl.lightingModel = .constant
        for _ in 0..<18 {
            let bead = SCNNode(geometry: SCNSphere(radius: 0.085))
            bead.geometry?.firstMaterial = pearl
            bead.castsShadow = false
            bead.isHidden = true
            scene.rootNode.addChildNode(bead)
            path.append(bead)
        }
    }

    /// Montre où ira la frappe qu'on arme : la cible passe au vert quand c'est cadré, au rouge quand c'est dehors.
    private func showAim(_ match: Match) {
        guard match.state == .aim, let pull = play?.pull else {
            target.isHidden = true
            for bead in path { bead.isHidden = true }
            return
        }
        let flight = match.strike(pull.angle, pull.power)
        var over = max(0.3, (Match.length - match.y) / flight.vy)
        if match.sport == .basket {
            // Au basket, la cible montre où le ballon redescendra à la hauteur de l'anneau : verte quand c'est dedans.
            over = flight.height / max(0.1, hypot(flight.vx, flight.vy))
            let landX = match.x + flight.vx * over, landY = match.y + flight.vy * over
            let inside = hypot(landX, landY - Match.hoopY) < Match.ring * 0.85
            targetPaint.diffuse.contents = inside ? UIColor(hex: 0x5BFF9A) : UIColor(hex: 0xFF5B4D)
            target.position = SCNVector3(Float(landX), Float(Match.hoopHigh), Float(-landY))
            target.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        } else {
            let crossX = match.x + flight.vx * over
            let framed = abs(crossX) < Match.goal - 0.35 && flight.height < Match.bar - 0.15
            targetPaint.diffuse.contents = framed ? UIColor(hex: 0x5BFF9A) : UIColor(hex: 0xFF5B4D)
            target.position = SCNVector3(Float(crossX), Float(flight.height + Match.ball), Float(-Match.length))
        }
        target.isHidden = false
        // Les perles suivent le vol du ballon : il monte, retombe, et roule s'il touche l'herbe avant la ligne.
        for (k, bead) in path.enumerated() {
            let t = over * Double(k + 1) / Double(path.count)
            let up = max(0, match.h + flight.vh * t - 0.5 * match.weight * t * t)
            bead.position = SCNVector3(Float(match.x + flight.vx * t), Float(up + Match.ball), Float(-(match.y + flight.vy * t)))
            bead.isHidden = false
        }
    }

    // MARK: À chaque image

    /// Appelé par SceneKit juste avant de dessiner : la partie avance, puis la scène la recopie.
    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        guard let play else { return }
        let dt = min(0.1, lastTime.map { time - $0 } ?? 0)
        lastTime = time
        let (match, events) = play.advance(at: time)
        for event in events {
            switch event {
            case .goal:
                burst()
                if sport == .basket { swish() }
            // Une frappe de feu part, ou renverse quelqu'un : l'image tremble.
            case .blaze: shake = 1
            case .knock: shake = max(shake, 0.7)
            // Au basket, le ballon claqué trop fort traverse les gradins : tout tremble.
            case .out where sport == .basket: shake = 1
            // La frappe de feu est au fond des filets : elle y explose.
            case .trick(.fire, _): blast(match)
            // Le ballon retombe : il s'écrase sur la pelouse.
            case .land: bounceSpeed -= 5.5
            // Il décolle : il s'allonge vers le haut.
            case .jump: bounceSpeed += 4.5
            // Un coup de doigt, une frappe : il s'étire dans le sens où il part.
            case .swipe, .shot, .thrown: tug(match, by: 4.2)
            // Un pied, un tacle, un poteau, les gants du gardien : il s'écrase contre l'obstacle.
            case .kick, .tackle, .post, .caught, .crowd, .strike: tug(match, by: -5)
            // Une passe d'un coéquipier : il repart, étiré vers l'avant.
            case .pass: tug(match, by: 4.2)
            default: break
            }
        }
        sync(match, dt: dt)
    }

    /// Étire (ou écrase, si `by` est négatif) le ballon dans le sens où il part.
    private func tug(_ match: Match, by push: Float) {
        guard hypot(match.vx, match.vy) > 0.5 else { return }
        pullTurn = Float(atan2(match.vx, -match.vy))
        pullSpeed += push
    }

    /// Recopie l'état de la partie dans la scène.
    func sync(_ match: Match, dt: Double) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0

        // Une nouvelle équipe entre en jeu : elle change de maillot.
        let team = match.round % Team.all.count
        if team != shownTeam {
            shownTeam = team
            kit.wear(match.team)
        }

        // Un nouveau niveau, de nouveaux défis : la scène change d'habillage.
        if match.twist != shownTwist {
            shownTwist = match.twist
            dress(match)
        }
        blow(match.state == .over ? 0 : match.wind)

        // Le ballon roule vraiment : il tourne autour de l'axe couché en travers de sa route.
        let speed = hypot(match.vx, match.vy)
        if speed > 0.01, dt > 0, !match.held {
            let axis = simd_normalize(simd_float3(Float(-match.vy), 0, Float(-match.vx)))
            spin = simd_normalize(simd_quatf(angle: Float(speed * dt / Match.ball), axis: axis) * spin)
        }
        ballSkin.simdOrientation = spin
        // Le feu : un brasier pendant la frappe de feu, quelques braises tant que la jauge est pleine.
        let fire: CGFloat = match.blaze ? 700 : (match.gauge >= 1 && match.state != .over ? 55 : 0)
        if flames.birthRate != fire { flames.birthRate = fire }
        // Les deux ressorts de sa forme : ils reviennent à zéro en tremblant deux ou trois fois.
        var left = Float(dt)
        while left > 0 {
            let step = min(left, 1 / 120)
            left -= step
            pullSpeed += (-300 * pull - 10 * pullSpeed) * step
            pull = max(-0.34, min(0.42, pull + pullSpeed * step))
            bounceSpeed += (-300 * bounce - 10 * bounceSpeed) * step
            bounce = max(-0.4, min(0.4, bounce + bounceSpeed * step))
        }
        // Étiré dans un sens, il s'affine dans les deux autres : son volume ne change pas à l'œil.
        let tall = (1 + bounce) * (1 - pull * 0.45)
        ballPull.eulerAngles = SCNVector3(0, pullTurn, 0)
        ballPull.scale = SCNVector3((1 - pull * 0.45) * (1 - bounce * 0.45), tall, (1 + pull) * (1 - bounce * 0.45))
        ballBack.eulerAngles = SCNVector3(0, -pullTurn, 0)
        // Écrasé, il reste posé sur la pelouse.
        ball.position = SCNVector3(Float(match.x), Float(match.h) + Float(Match.ball) * tall, Float(-match.y))
        // L'ombre du ballon s'écarte de lui quand il monte : c'est elle qui dit à quelle hauteur il est.
        let size = Float(max(0.6, 1 - match.h * 0.18))
        let lift = match.h + 0.25
        ballShade.position = SCNVector3(Float(match.x + Stage.castX * lift), 0.035, Float(-(match.y + Stage.castY * lift)))
        ballShade.scale = SCNVector3(size, size, size)
        ballShade.opacity = CGFloat(max(0.45, 1 - match.h * 0.3))

        let players = match.players
        // Pendant le ralenti de fin de partie, les tacles ont déjà laissé leurs traces : on n'en rajoute pas.
        let tracing = dt > 0 && play?.highlight == nil
        for (i, figure) in figures.enumerated() {
            let s = match.st[i]
            var pose = Figure.Pose.upright
            if i == Match.keeperAt {
                if s.mode == 1 { pose = .dive(side: s.fx, left: 1) }
                else if s.mode == 2 { pose = .dive(side: s.fx, left: s.timer) }
                else if s.mode == 3 { pose = .hold }
            } else {
                figure.root.isHidden = i >= players
                figure.shadow.isHidden = i >= players
                if s.mode == 1 { pose = .slide } else if s.mode == 2 { pose = .down(left: s.timer) }
            }
            figure.show(x: s.x, y: s.y, fx: s.fx, fy: s.fy, pose: pose, dt: dt)
            // Un joueur qui glisse laboure la pelouse : il laisse une trace tous les demi-mètres.
            if i != Match.keeperAt, s.mode == 1, i < players, tracing {
                let last = lastMark[i]
                if last == nil || hypot(s.x - (last?.x ?? 0), s.y - (last?.y ?? 0)) > 0.42 {
                    lastMark[i] = (s.x, s.y)
                    scuff(x: s.x, y: s.y, fx: s.fx, fy: s.fy)
                }
            } else if s.mode != 1 {
                lastMark[i] = nil
            }
            // Quand on arme une frappe, la caméra est juste derrière le ballon : un joueur resté entre elle et lui
            // boucherait la vue du but. Il s'efface presque entièrement.
            figure.root.opacity = match.state == .aim && !overhead && s.y < match.y - 0.3 ? 0.1 : 1
        }
        // Les nôtres (en match) : les coéquipiers, puis le gardien, qui plonge du côté où il regarde.
        for (j, figure) in mates.enumerated() {
            guard match.mates.indices.contains(j) else {
                figure.root.isHidden = true
                figure.shadow.isHidden = true
                continue
            }
            figure.root.isHidden = false
            figure.shadow.isHidden = false
            let s = match.mates[j]
            var pose = Figure.Pose.upright
            if j == Match.guardAt {
                if s.mode == 1 { pose = .dive(side: -s.fx, left: 1) }
                else if s.mode == 2 { pose = .dive(side: -s.fx, left: s.timer) }
                else if s.mode == 3 { pose = .hold }
            }
            figure.show(x: s.x, y: s.y, fx: s.fx, fy: s.fy, pose: pose, dt: dt)
            figure.root.opacity = match.state == .aim && !overhead && s.y < match.y - 0.3 ? 0.1 : 1
        }

        showAim(match)
        aim(match, dt: dt)
        SCNTransaction.commit()
    }

    /// La trace d'un tacle : une tache de terre allongée dans le sens de la glissade, posée sur l'herbe pour toute la partie.
    private static let markImage: UIImage = {
        let size = CGSize(width: 48, height: 96)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            let earth = UIColor(hex: 0x3A2C18)
            let colors = [earth.withAlphaComponent(0.95).cgColor, earth.withAlphaComponent(0.6).cgColor, earth.withAlphaComponent(0).cgColor] as CFArray
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1]) else { return }
            // Un dégradé rond, étiré en hauteur : la tache est deux fois plus longue que large.
            ctx.cgContext.scaleBy(x: 1, y: 2)
            ctx.cgContext.drawRadialGradient(gradient, startCenter: CGPoint(x: 24, y: 24), startRadius: 0,
                                             endCenter: CGPoint(x: 24, y: 24), endRadius: 24, options: [])
        }
    }()

    private func scuff(x: Double, y: Double, fx: Double, fy: Double) {
        let plane = SCNPlane(width: 0.72, height: 1.3)
        let paint = SCNMaterial()
        paint.diffuse.contents = Stage.markImage
        paint.lightingModel = .constant
        paint.writesToDepthBuffer = false
        paint.transparency = 0.78
        plane.firstMaterial = paint
        let lying = SCNNode(geometry: plane)
        lying.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        let node = SCNNode()
        node.addChildNode(lying)
        node.position = SCNVector3(Float(x), 0.02, Float(-y))
        node.eulerAngles = SCNVector3(0, Float(atan2(-fx, fy)), 0)
        node.renderingOrder = -6
        node.castsShadow = false
        scene.rootNode.addChildNode(node)
        marks.append(node)
        // Les plus anciennes s'effacent quand le terrain en est couvert.
        if marks.count > Stage.markLimit {
            marks.removeFirst().removeFromParentNode()
        }
    }

    /// Les confettis d'un but.
    /// La frappe de feu s'écrase dans le but : une boule de feu, des braises qui retombent, un éclair, les filets qui
    /// gonflent sous le choc et l'image qui tremble fort.
    private func blast(_ match: Match) {
        shake = 1.5
        let spot = SCNVector3(Float(match.x), Float(max(0.4, match.h) + Match.ball), Float(-(Match.length + 0.9)))
        let fade = CAKeyframeAnimation()
        fade.values = [1.0, 0.8, 0.0]
        fade.keyTimes = [0, 0.4, 1]
        fade.duration = 1
        // La boule de feu
        let ball = SCNParticleSystem()
        ball.birthRate = 2600
        ball.emissionDuration = 0.12
        ball.loops = false
        ball.particleLifeSpan = 0.7
        ball.particleLifeSpanVariation = 0.3
        ball.particleVelocity = 8
        ball.particleVelocityVariation = 6
        ball.spreadingAngle = 180
        ball.acceleration = SCNVector3(0, 2.5, 0)
        ball.particleSize = 1.1
        ball.particleSizeVariation = 0.6
        ball.particleImage = Stage.glowImage
        ball.particleColor = UIColor(red: 1, green: 0.48, blue: 0.08, alpha: 1)
        ball.particleColorVariation = SCNVector4(0.03, 0.25, 0, 0)
        ball.blendMode = .additive
        ball.isLightingEnabled = false
        ball.writesToDepthBuffer = false
        ball.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade)]
        // Les braises
        let embers = SCNParticleSystem()
        embers.birthRate = 900
        embers.emissionDuration = 0.15
        embers.loops = false
        embers.particleLifeSpan = 1.3
        embers.particleLifeSpanVariation = 0.5
        embers.particleVelocity = 13
        embers.particleVelocityVariation = 7
        embers.spreadingAngle = 180
        embers.acceleration = SCNVector3(0, -12, 0)
        embers.particleSize = 0.14
        embers.particleSizeVariation = 0.08
        embers.particleImage = Stage.glowImage
        embers.particleColor = UIColor(red: 1, green: 0.8, blue: 0.3, alpha: 1)
        embers.blendMode = .additive
        embers.isLightingEnabled = false
        embers.writesToDepthBuffer = false
        embers.propertyControllers = [.opacity: SCNParticlePropertyController(animation: fade)]
        let node = SCNNode()
        node.position = spot
        node.addParticleSystem(ball)
        node.addParticleSystem(embers)
        // L'éclair : une lumière orange qui s'éteint en une demi-seconde.
        let glow = SCNLight()
        glow.type = .omni
        glow.color = UIColor(red: 1, green: 0.55, blue: 0.15, alpha: 1)
        glow.intensity = 4000
        glow.attenuationStartDistance = 2
        glow.attenuationEndDistance = 28
        node.light = glow
        node.runAction(.customAction(duration: 0.5) { lit, elapsed in
            lit.light?.intensity = 4000 * max(0, 1 - elapsed / 0.5)
        })
        confetti.addChildNode(node)
        node.runAction(.sequence([.wait(duration: 2.5), .removeFromParentNode()]))
        // Les filets gonflent vers l'arrière, puis reviennent en tremblant.
        goalNode.removeAction(forKey: "punch")
        goalNode.runAction(.customAction(duration: 0.9) { goal, elapsed in
            let t = Float(elapsed)
            let bulge = exp(-4.5 * t) * cos(22 * t)
            goal.scale = SCNVector3(1 + 0.03 * bulge, 1 + 0.05 * bulge, 1 + 0.45 * exp(-4.5 * t) * abs(cos(11 * t)))
            if elapsed >= 0.89 { goal.scale = SCNVector3(1, 1, 1) }
        }, forKey: "punch")
    }

    /// Un panier marqué : un anneau de lumière orange s'élargit autour du cercle et s'efface.
    private func swish() {
        let ring = SCNNode(geometry: SCNTorus(ringRadius: 0.8, pipeRadius: 0.07))
        let glow = SCNMaterial()
        glow.diffuse.contents = UIColor(red: 1, green: 0.62, blue: 0.15, alpha: 1)
        glow.lightingModel = .constant
        glow.blendMode = .add
        glow.writesToDepthBuffer = false
        ring.geometry?.firstMaterial = glow
        ring.position = SCNVector3(0, Float(Match.hoopHigh), Float(-Match.hoopY))
        ring.renderingOrder = 30
        confetti.addChildNode(ring)
        ring.runAction(.sequence([.group([.scale(to: 3.4, duration: 0.45), .fadeOut(duration: 0.45)]), .removeFromParentNode()]))
    }

    private func burst() {
        let system = SCNParticleSystem()
        system.birthRate = 420
        system.emissionDuration = 0.3
        system.loops = false
        system.particleLifeSpan = 1.9
        system.particleLifeSpanVariation = 0.5
        system.particleVelocity = 9
        system.particleVelocityVariation = 4
        system.spreadingAngle = 40
        system.emittingDirection = SCNVector3(0, 1, 0.15)
        system.acceleration = SCNVector3(0, -9, 0)
        system.particleSize = 0.075
        system.particleSizeVariation = 0.03
        system.particleColor = UIColor(hex: 0xFFE9A8)
        system.particleColorVariation = SCNVector4(0.06, 0.35, 0.1, 0)
        system.particleAngularVelocity = 300
        system.particleAngularVelocityVariation = 300
        system.blendMode = .alpha
        let node = SCNNode()
        node.position = SCNVector3(0, 0.5, Float(-(Match.length + 0.8)))
        node.addParticleSystem(system)
        confetti.addChildNode(node)
        node.runAction(.sequence([.wait(duration: 4), .removeFromParentNode()]))
    }
}

// MARK: - La vue du jeu

/// La vue 3D : elle prévient quand sa taille change (rotation de l'iPad, iPhone Duo qu'on plie), pour régler l'angle de vue.
final class PitchView: SCNView {
    var onLayout: ((CGSize) -> Void)?

    override func layoutSubviews() {
        super.layoutSubviews()
        onLayout?(bounds.size)
    }
}

/// La scène 3D dans SwiftUI. C'est SceneKit qui donne le rythme : l'interface ne fait que lui confier la partie à montrer.
struct PitchScene: UIViewRepresentable {
    let play: Play
    /// Le stade (on en change à chaque partie) et le ballon choisi.
    let theme: Int
    let skin: String
    var sport = Sport.foot
    /// Le but et la tenue choisis au vestiaire, et la caméra (vue de dessus ou de derrière).
    var goal = "classic"
    var outfit = "none"
    var overhead = false

    func makeCoordinator() -> Stage { Stage(theme: theme, skin: skin, sport: sport, goal: goal, outfit: outfit, overhead: overhead) }

    func makeUIView(context: Context) -> PitchView {
        let stage = context.coordinator
        let view = PitchView(frame: .zero)
        view.scene = stage.scene
        view.pointOfView = stage.cameraNode
        view.backgroundColor = UIColor(hex: stage.theme.sky)
        // Deux points par point d'écran suffisent : plus de deux fois moins de pixels à dessiner sur les grands iPhone.
        view.contentScaleFactor = min(UIScreen.main.scale, 2)
        view.antialiasingMode = .multisampling2X
        view.preferredFramesPerSecond = 60
        view.isUserInteractionEnabled = false
        view.onLayout = { [weak stage] size in stage?.frame(size: size) }
        stage.play = play
        view.delegate = stage
        view.isPlaying = true
        return view
    }

    func updateUIView(_ view: PitchView, context: Context) {
        context.coordinator.play = play
        context.coordinator.frame(size: view.bounds.size)
    }
}
