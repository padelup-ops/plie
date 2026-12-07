import Projection
import SceneKit
import UIKit
import simd

// MARK: - Les mesures du personnage (repère « unité » : 1 = le petit côté de la pièce)

private enum Sizes {
    /// La hauteur des hanches : debout, puis assis par terre ; ce que le tabouret ajoute quand il est sorti.
    static let standY: Float = 0.042
    static let groundY: Float = 0.013
    static let seatLift: Float = 0.025
    /// Le cou au-dessus des hanches, le centre de la tête au-dessus du cou.
    static let neckY: Float = 0.098
    static let headY: Float = 0.046
    static let shoulderX: Float = 0.041
    static let shoulderY: Float = 0.074
    static let upperArm: Float = 0.03
    static let foreArm: Float = 0.03
    static let leg: Float = 0.031
    /// Le bureau est devant lui, entre le spectateur et lui.
    static let deskZ: Float = 0.083
    static let pupilZ: Float = 0.0062
    /// Jusqu'où la tête tourne.
    static let yawLimit: Float = 50 * .pi / 180
    static let pitchLimit: Float = 30 * .pi / 180
}

private func turnX(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: Vec3(1, 0, 0)) }
private func turnY(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: Vec3(0, 1, 0)) }
private func turnZ(_ angle: Float) -> simd_quatf { simd_quatf(angle: angle, axis: Vec3(0, 0, 1)) }
private func bound(_ value: Float, _ limit: Float) -> Float { max(-limit, min(limit, value)) }
/// La part du chemin à faire pendant `dt` pour rejoindre une cible en douceur (lissage exponentiel).
private func ease(_ dt: Float, _ rate: Float) -> Float { 1 - exp(-dt * rate) }

/// Une pose : les angles de toutes les articulations, en radians, rangés par membre.
private struct Pose {
    /// x : hauteur des hanches ; y : buste penché en avant ; z : buste penché de côté ; w : buste tourné.
    var body = SIMD4<Float>(Sizes.standY, 0, 0, 0)
    /// x : la tête tourne (positif : vers +x) ; y : elle se lève ; z : elle penche de côté ; w : oreilles tombantes.
    var head = SIMD4<Float>(0, 0, 0, 0)
    /// Un bras. x : levé sur le côté ; y : porté en avant ; z : coude plié ; w : ramené vers l'intérieur.
    var armA = Pose.armRest
    var armB = Pose.armRest
    /// x, y : chaque jambe portée en avant ; z : jambes écartées ; w : hanches décalées de côté.
    var legs = SIMD4<Float>(0, 0, 0.14, 0)
    /// Ce qui se dose de 0 à 1. x : le bureau et le tabouret sortis ; y : le sommeil ; z : la frappe ; w : le salut.
    var mix = SIMD4<Float>(0, 0, 0, 0)

    static let armRest = SIMD4<Float>(0.32, 0.05, 0.25, 0)

    /// Un pas vers `goal`. La tête répond plus vite que les bras, les bras plus vite que le corps : c'est ce décalage
    /// qui donne de la souplesse.
    mutating func approach(_ goal: Pose, _ dt: Float) {
        let slow: Float = ease(dt, 7)
        let quick: Float = ease(dt, 12)
        let limb: Float = ease(dt, 9)
        let dose: Float = ease(dt, 4.5)
        body += (goal.body - body) * slow
        head += (goal.head - head) * quick
        armA += (goal.armA - armA) * limb
        armB += (goal.armB - armB) * limb
        legs += (goal.legs - legs) * limb
        mix += (goal.mix - mix) * dose
    }
}

private struct Arm {
    let shoulder: SCNNode
    let elbow: SCNNode
}

private struct Eye {
    let root: SCNNode
    let pupil: SCNNode
    let lid: SCNNode
}

/// Pliou, le compagnon de la pièce : un petit être de feutrine abricot, rond comme une goutte, avec une grosse tête,
/// deux grands yeux, deux oreilles en feuille et une écharpe verte. Il regarde le spectateur, le salue quand son
/// visage apparaît, s'endort quand il n'y a plus personne, travaille à son bureau pendant les séances de
/// concentration et s'étire pendant les pauses.
///
/// Tout est fait de formes simples et toute l'animation est calculée dans `update` : chaque état donne une pose cible
/// (`Pose`), que les articulations rejoignent en douceur. Il n'y a donc jamais de saut d'un état à l'autre.
/// Son côté A est du côté +x (à droite pour le spectateur) : c'est de ce bras-là qu'il salue.
final class Companion: Placeable {
    enum Activity { case free, working, resting }
    /// Ce que l'assistant lui fait faire : rien, écouter, chercher sa réponse, parler.
    enum Talk { case none, listening, thinking, speaking }

    let node = SCNNode()
    let slot: Slot = .character
    var placement: Placement?

    /// Ce que le mode concentration lui demande : rien, travailler, faire la pause.
    var activity: Activity = .free
    /// Au bout de combien de temps sans visage il s'endort.
    var sleepDelay: TimeInterval = 120
    /// Le mode nuit : il dort quoi qu'il arrive.
    var nightMode = false
    /// On lui parle (l'assistant) : il se réveille, lâche ce qu'il faisait, écoute, cherche, répond.
    var talk: Talk = .none
    #if DEBUG
    /// Pour les captures : « wave », « sleep », « work » ou « stretch ».
    var forcedState: String?
    #endif

    // Le squelette
    private let hips = SCNNode()
    private let torso = SCNNode()
    private let shape = SCNNode()
    private let head = SCNNode()
    private let scarfEnd = SCNNode()
    private let armA: Arm
    private let armB: Arm
    private let legA: SCNNode
    private let legB: SCNNode
    private let eyeA: Eye
    private let eyeB: Eye
    private let earA: SCNNode
    private let earB: SCNNode
    private let mouth: SCNNode
    private let stool: SCNNode
    private let desk: SCNNode
    private let zs: [SCNNode]

    // L'état
    private enum Mode { case awake, sleep, waking, work, stretch }
    private var mode: Mode = .awake
    /// Depuis combien de temps il est dans cet état, en secondes.
    private var modeTime: Float = 0
    private var clock: Double = 0
    private var unseen: TimeInterval = 0
    private var faceSeen = false
    private var lastActivity: Activity = .free
    private var waveLeft: Float = 0
    private var waveAge: Float = 0
    private var lastWave: Double = -1000
    private var nextBlink: Double = 1.5
    private var blinkUntil: Double = 0
    private var nextGlance: Double = 4
    private var glanceUntil: Double = 0
    private var nextWander: Double = 0
    private var wander = SIMD2<Float>(0, 0.3)
    private var nextTwitch: Double = 3
    private var twitchAge: Float = 9
    private var seed: UInt64 = 0x2545F4914F6CDD1D

    // La pose : la cible est suivie en deux temps (`mid`, puis `pose`) pour arrondir les départs comme les arrivées.
    private var mid = Pose()
    private var pose = Pose()
    private var look = SIMD2<Float>(0, 0.3)
    private var lid: Float = 0
    /// Ce qui se dose de 0 à 1 pour l'assistant. x : l'écoute ; y : la réflexion ; z : la parole.
    private var talkMix = SIMD3<Float>(0, 0, 0)
    private var breath: Float = 0
    private var started = false

    private static let stretchLength: Float = 6.4

    // MARK: Construire

    init() {
        let fur = Paint.image(Companion.felt)
        let paw = Paint.matte(UIColor(hex: 0xC97F4B))
        let blush = Paint.matte(UIColor(hex: 0xF0907A))
        let dark = Paint.matte(UIColor(hex: 0x3A2620))
        let wool = Paint.image(Companion.knit)
        armA = Companion.makeArm(side: 1, fur: fur, paw: paw)
        armB = Companion.makeArm(side: -1, fur: fur, paw: paw)
        legA = Companion.makeLeg(side: 1, fur: fur, paw: paw)
        legB = Companion.makeLeg(side: -1, fur: fur, paw: paw)
        eyeA = Companion.makeEye(side: 1, dark: dark)
        eyeB = Companion.makeEye(side: -1, dark: dark)
        earA = Companion.makeEar(side: 1, fur: fur, inside: blush)
        earB = Companion.makeEar(side: -1, fur: fur, inside: blush)
        stool = Companion.makeStool()
        desk = Companion.makeDesk()
        zs = Companion.makeZs()
        // La bouche : un trait sombre sous le nez, qu'on ne voit que quand il parle.
        mouth = Companion.blob(0.0062, at: Vec3(0, 0.0215, 0.0535), scale: Vec3(1.25, 0.16, 0.35), material: dark)
        mouth.castsShadow = false
        mouth.isHidden = true

        // Le buste : une goutte (deux boules), un ventre clair, l'écharpe au cou.
        shape.addChildNode(Companion.blob(0.05, at: Vec3(0, 0.038, 0), scale: Vec3(1, 1, 0.9), material: fur, segments: 36))
        shape.addChildNode(Companion.blob(0.036, at: Vec3(0, 0.072, 0), material: fur, segments: 32))
        shape.addChildNode(Companion.blob(0.036, at: Vec3(0, 0.036, 0.018), scale: Vec3(1, 1.1, 0.85),
                                          material: Paint.matte(UIColor(hex: 0xF8E6C8)), segments: 32))
        torso.addChildNode(shape)
        let ring = SCNTorus(ringRadius: 0.031, pipeRadius: 0.0115)
        ring.ringSegmentCount = 32
        ring.pipeSegmentCount = 12
        ring.materials = [wool]
        let scarf = SCNNode(geometry: ring)
        scarf.simdPosition = Vec3(0, 0.094, 0.002)
        scarf.simdScale = Vec3(1, 0.85, 1)
        scarf.simdOrientation = turnX(0.12)
        torso.addChildNode(scarf)
        scarfEnd.simdPosition = Vec3(0.024, 0.092, 0.034)
        scarfEnd.addChildNode(Companion.limb(radius: 0.0085, length: 0.034, material: wool))
        torso.addChildNode(scarfEnd)

        // La tête : les yeux, les joues, le nez, les oreilles.
        head.simdPosition = Vec3(0, Sizes.neckY, 0)
        head.addChildNode(Companion.blob(0.055, at: Vec3(0, Sizes.headY, 0.004), scale: Vec3(1.06, 0.95, 1), material: fur, segments: 40))
        for side in [-1, 1] as [Float] {
            let cheek = Companion.blob(0.008, at: Vec3(side * 0.036, 0.03, 0.0425), scale: Vec3(1.2, 0.8, 0.3), material: blush)
            cheek.simdOrientation = turnY(side * 0.7)
            cheek.castsShadow = false
            head.addChildNode(cheek)
        }
        head.addChildNode(Companion.blob(0.0042, at: Vec3(0, 0.036, 0.0578), scale: Vec3(1.3, 0.9, 0.8), material: dark))
        head.addChildNode(mouth)
        head.addChildNode(eyeA.root)
        head.addChildNode(eyeB.root)
        head.addChildNode(earA)
        head.addChildNode(earB)
        torso.addChildNode(head)
        torso.addChildNode(armA.shoulder)
        torso.addChildNode(armB.shoulder)

        hips.simdPosition = Vec3(0, Sizes.standY, 0)
        hips.addChildNode(legA)
        hips.addChildNode(legB)
        hips.addChildNode(torso)
        node.addChildNode(stool)
        node.addChildNode(desk)
        node.addChildNode(hips)
        for z in zs { node.addChildNode(z) }
    }

    /// Une boule, qu'on peut aplatir ou allonger.
    private static func blob(_ radius: Float, at center: Vec3, scale: Vec3 = Vec3(1, 1, 1), material: SCNMaterial,
                             segments: Int = 24) -> SCNNode {
        let ball = Build.sphere(radius: radius, at: center, material: material)
        (ball.geometry as? SCNSphere)?.segmentCount = segments
        ball.simdScale = scale
        return ball
    }

    /// Un membre : un boudin qui pend sous l'origine de son nœud, long de `length` entre ses deux bouts ronds.
    private static func limb(radius: Float, length: Float, material: SCNMaterial) -> SCNNode {
        let capsule = SCNCapsule(capRadius: CGFloat(radius), height: CGFloat(length + radius * 2))
        capsule.radialSegmentCount = 20
        capsule.capSegmentCount = 8
        capsule.materials = [material]
        let part = SCNNode(geometry: capsule)
        part.simdPosition = Vec3(0, -length / 2, 0)
        return part
    }

    private static func makeArm(side: Float, fur: SCNMaterial, paw: SCNMaterial) -> Arm {
        let shoulder = SCNNode()
        shoulder.simdPosition = Vec3(side * Sizes.shoulderX, Sizes.shoulderY, 0)
        shoulder.addChildNode(limb(radius: 0.0095, length: Sizes.upperArm, material: fur))
        let elbow = SCNNode()
        elbow.simdPosition = Vec3(0, -Sizes.upperArm, 0)
        elbow.addChildNode(limb(radius: 0.009, length: Sizes.foreArm, material: fur))
        elbow.addChildNode(blob(0.0115, at: Vec3(0, -Sizes.foreArm - 0.004, 0), material: paw))
        shoulder.addChildNode(elbow)
        return Arm(shoulder: shoulder, elbow: elbow)
    }

    private static func makeLeg(side: Float, fur: SCNMaterial, paw: SCNMaterial) -> SCNNode {
        let hip = SCNNode()
        hip.simdPosition = Vec3(side * 0.021, 0, 0.006)
        hip.addChildNode(limb(radius: 0.0105, length: Sizes.leg, material: fur))
        hip.addChildNode(blob(0.013, at: Vec3(0, -Sizes.leg - 0.003, 0.007), scale: Vec3(1, 0.62, 1.45), material: paw))
        return hip
    }

    /// Un œil : le blanc, la pupille (qui glisse dessus) et la paupière, qui descend depuis le haut de l'œil.
    private static func makeEye(side: Float, dark: SCNMaterial) -> Eye {
        let root = SCNNode()
        root.simdPosition = Vec3(side * 0.0225, 0.05, 0.0505)
        root.simdOrientation = turnY(side * 0.38)
        root.addChildNode(blob(0.0185, at: Vec3(0, 0, 0), scale: Vec3(1, 1.1, 0.5), material: Paint.gloss(UIColor(hex: 0xFFFBF2), shine: 0.25)))
        let pupil = SCNNode()
        pupil.simdPosition = Vec3(0, 0, Sizes.pupilZ)
        pupil.addChildNode(blob(0.0088, at: Vec3(0, 0, 0), scale: Vec3(1, 1.05, 0.5), material: Paint.gloss(UIColor(hex: 0x2B1D17), shine: 0.6)))
        let glint = blob(0.0026, at: Vec3(-0.003, 0.0034, 0.003), material: Paint.matte(UIColor.white), segments: 12)
        glint.castsShadow = false
        pupil.addChildNode(glint)
        root.addChildNode(pupil)
        // La paupière : son nœud est en haut de l'œil ; l'écraser en hauteur (échelle y de 0 à 1) la fait monter et
        // descendre. Un trait sombre en bas dessine l'œil fermé.
        let lid = SCNNode()
        lid.simdPosition = Vec3(0, 0.021, 0.0005)
        lid.addChildNode(blob(0.0195, at: Vec3(0, -0.021, 0), scale: Vec3(1.08, 1.1, 0.64), material: Paint.matte(UIColor(hex: 0xD98E55))))
        lid.addChildNode(blob(0.011, at: Vec3(0, -0.034, 0.0096), scale: Vec3(1, 0.13, 0.25), material: dark, segments: 16))
        lid.isHidden = true
        root.addChildNode(lid)
        return Eye(root: root, pupil: pupil, lid: lid)
    }

    private static func makeEar(side: Float, fur: SCNMaterial, inside: SCNMaterial) -> SCNNode {
        let ear = SCNNode()
        ear.simdPosition = Vec3(side * 0.031, 0.083, 0)
        ear.addChildNode(blob(0.017, at: Vec3(0, 0.017, 0), scale: Vec3(0.8, 1.3, 0.38), material: fur))
        ear.addChildNode(blob(0.011, at: Vec3(0, 0.016, 0.0045), scale: Vec3(0.75, 1.25, 0.3), material: inside, segments: 16))
        return ear
    }

    private static func makeStool() -> SCNNode {
        let raw = SCNNode()
        let wood = Paint.matte(UIColor(hex: 0x8A5A36))
        raw.addChildNode(Build.cylinder(radius: 0.024, height: 0.005, at: Vec3(0, 0.0025, 0), material: wood))
        raw.addChildNode(Build.cylinder(radius: 0.006, height: 0.043, at: Vec3(0, 0.0215, 0), material: wood))
        raw.addChildNode(Build.cylinder(radius: 0.03, height: 0.012, at: Vec3(0, 0.049, 0), material: Paint.matte(UIColor(hex: 0xC8553D))))
        let flat = raw.flat()
        flat.isHidden = true
        return flat
    }

    /// Le petit bureau : un plateau, quatre pieds, un clavier, une tasse, une feuille et un crayon.
    private static func makeDesk() -> SCNNode {
        let raw = SCNNode()
        let leg = Paint.matte(UIColor(hex: 0x8A5A36))
        raw.addChildNode(Build.box(Vec3(0.17, 0.008, 0.07), at: Vec3(0, 0.088, 0), material: Paint.matte(UIColor(hex: 0xC99A66)), chamfer: 0.002))
        for x in [-0.076, 0.076] as [Float] {
            for z in [-0.027, 0.027] as [Float] {
                raw.addChildNode(Build.cylinder(radius: 0.0045, height: 0.084, at: Vec3(x, 0.042, z), material: leg))
            }
        }
        // Le clavier, du côté du personnage ; ses touches sont une image, la barre d'espace vers lui.
        raw.addChildNode(Build.box(Vec3(0.064, 0.005, 0.024), at: Vec3(0, 0.0945, -0.019), material: Paint.matte(UIColor(hex: 0x4A4038)), chamfer: 0.0015))
        let y: Float = 0.0976
        let corners: [Vec3] = [Vec3(0.03, y, -0.029), Vec3(-0.03, y, -0.029), Vec3(-0.03, y, -0.009), Vec3(0.03, y, -0.009)]
        raw.addChildNode(Build.panel(corners, material: Paint.image(Companion.keys)))
        // La tasse et son anse
        let china = Paint.matte(UIColor(hex: 0xF4E9D8))
        raw.addChildNode(Build.cylinder(radius: 0.009, height: 0.017, at: Vec3(0.06, 0.1005, 0.006), material: china))
        raw.addChildNode(Build.cylinder(radius: 0.0072, height: 0.0006, at: Vec3(0.06, 0.1092, 0.006), material: Paint.matte(UIColor(hex: 0x6B4226))))
        let handle = SCNTorus(ringRadius: 0.005, pipeRadius: 0.0014)
        handle.ringSegmentCount = 16
        handle.pipeSegmentCount = 8
        handle.materials = [china]
        let grip = SCNNode(geometry: handle)
        grip.simdPosition = Vec3(0.069, 0.1005, 0.006)
        grip.simdOrientation = turnX(.pi / 2)
        raw.addChildNode(grip)
        // Une feuille et un crayon
        let sheet = Build.box(Vec3(0.04, 0.0012, 0.05), at: Vec3(-0.058, 0.0927, 0), material: Paint.matte(UIColor(hex: 0xFBF6EA)))
        sheet.simdOrientation = turnY(0.2)
        raw.addChildNode(sheet)
        let pencil = Build.cylinder(radius: 0.0018, height: 0.036, at: Vec3(-0.05, 0.0952, 0.002), material: Paint.matte(UIColor(hex: 0xE8B63A)))
        pencil.simdOrientation = turnY(0.5) * turnX(.pi / 2)
        raw.addChildNode(pencil)
        let flat = raw.flat()
        flat.simdPosition = Vec3(0, 0, Sizes.deskZ)
        flat.isHidden = true
        return flat
    }

    /// Les trois « z » du sommeil : de petits plans penchés vers le spectateur.
    private static func makeZs() -> [SCNNode] {
        let paint = Paint.image(Companion.zed)
        paint.isDoubleSided = true
        paint.writesToDepthBuffer = false
        var out: [SCNNode] = []
        for _ in 0..<3 {
            let plane = SCNPlane(width: 0.04, height: 0.04)
            plane.materials = [paint]
            let z = SCNNode(geometry: plane)
            z.simdOrientation = turnX(-0.35)
            z.castsShadow = false
            z.renderingOrder = 10
            z.isHidden = true
            out.append(z)
        }
        return out
    }

    // MARK: Placeable

    func layout(_ anchors: RoomAnchors) {
        settle(anchors)
    }

    // MARK: Les états

    private func enter(_ new: Mode) {
        guard new != mode else { return }
        mode = new
        modeTime = 0
    }

    private func startWave() {
        waveLeft = 2.2
        waveAge = 0
        lastWave = clock
    }

    /// Un nombre au hasard entre 0 et 1.
    private func chance() -> Float {
        seed = seed &* 6364136223846793005 &+ 1442695040888963407
        return Float((seed >> 33) % 10_000) / 10_000
    }

    /// Une oscillation entre −1 et 1, calée sur l'horloge du personnage.
    private func osc(_ speed: Double, _ phase: Double = 0) -> Float {
        Float(sin(clock * speed + phase))
    }

    #if DEBUG
    /// Pour les captures : l'état imposé. Répond faux si le nom n'est pas connu.
    private func obey(_ state: String) -> Bool {
        switch state {
        case "sleep":
            enter(.sleep)
        case "work":
            enter(.work)
        case "stretch":
            // On reste au moment où les bras sont en l'air.
            enter(.stretch)
            modeTime = min(modeTime, 2.2)
        case "wave":
            enter(.awake)
            if waveLeft <= 0 { startWave() } else if waveLeft < 0.4 { waveLeft = 1 }
        default:
            return false
        }
        return true
    }
    #endif

    /// La machine à états : que fait-il maintenant ?
    private func decide(_ frame: RoomFrame, _ dt: Float) {
        if frame.faceVisible { unseen = 0 } else { unseen += TimeInterval(dt) }
        let appeared: Bool = frame.faceVisible && !faceSeen
        faceSeen = frame.faceVisible
        let changed: Bool = activity != lastActivity
        lastActivity = activity
        modeTime += dt
        if waveLeft > 0 {
            waveLeft -= dt
            waveAge += dt
        }
        #if DEBUG
        if let forced = forcedState, obey(forced) { return }
        #endif
        if talk != .none {
            // On lui parle : il se réveille (en vitesse) et lâche son bureau ; il y retournera après.
            if mode == .sleep {
                enter(.waking)
            } else if mode != .waking || modeTime > 0.9 {
                enter(.awake)
            }
            return
        }
        if nightMode {
            enter(.sleep)
            return
        }
        let working: Bool = activity == .working
        let pause: Bool = changed && activity == .resting
        let mayWave: Bool = appeared && clock - lastWave >= 20
        switch mode {
        case .awake:
            if working {
                enter(.work)
            } else if pause {
                enter(.stretch)
            } else if unseen >= sleepDelay {
                enter(.sleep)
            } else if mayWave {
                startWave()
            }
        case .sleep:
            if working {
                enter(.work)
            } else if pause {
                enter(.stretch)
            } else if frame.faceVisible {
                enter(.waking)
            }
        case .waking:
            // Il s'étire un instant, puis il salue.
            if working {
                enter(.work)
            } else if modeTime > 1.6 {
                enter(.awake)
                startWave()
            }
        case .work:
            if !working {
                enter(activity == .resting ? .stretch : .awake)
            } else if mayWave {
                startWave()
                glanceUntil = clock + 2.6
            }
        case .stretch:
            if working {
                enter(.work)
            } else if modeTime > Companion.stretchLength {
                enter(.awake)
            }
        }
    }

    /// Où est le spectateur, vu de la tête du personnage : l'angle sur le côté (positif vers +x) et l'angle vers le haut.
    private func direction(to eye: Vec3) -> SIMD2<Float> {
        let local: Vec3 = node.simdConvertPosition(eye, from: nil)
        let height: Float = pose.body.x + Sizes.seatLift * pose.mix.x + Sizes.neckY + Sizes.headY
        let d: Vec3 = local - Vec3(0, height, 0)
        let flat: Float = max(0.0001, sqrt(d.x * d.x + d.z * d.z))
        return SIMD2<Float>(atan2(d.x, d.z), atan2(d.y, flat))
    }

    /// Le sursaut joyeux du salut : un saut, puis un rebond plus petit.
    private func hop() -> Float {
        guard waveLeft > 0, waveAge < 0.62 else { return 0 }
        if waveAge < 0.36 {
            let s: Float = waveAge / 0.36
            return 0.03 * 4 * s * (1 - s)
        }
        let s: Float = (waveAge - 0.36) / 0.26
        return 0.012 * 4 * s * (1 - s)
    }

    // MARK: Vivre

    func update(_ frame: RoomFrame) {
        let dt: Float = frame.dt
        clock += Double(dt)
        decide(frame, dt)

        // 1. Ce que l'état demande : une pose cible, un point à regarder, des paupières plus ou moins fermées.
        let viewer: SIMD2<Float> = direction(to: frame.eye)
        var goal = Pose()
        var lookGoal: SIMD2<Float> = viewer
        var lidGoal: Float = 0
        switch mode {
        case .awake:
            if !frame.faceVisible {
                // Personne en vue : il regarde autour de lui, un coup d'œil toutes les quelques secondes.
                if clock >= nextWander {
                    nextWander = clock + 2.2 + Double(chance()) * 3.2
                    wander = SIMD2<Float>((chance() - 0.5) * 1.5, chance() * 0.5 - 0.05)
                }
                lookGoal = wander
            }
            // Il se balance d'un pied sur l'autre.
            let sway: Float = osc(0.9)
            goal.body.z = 0.04 * sway
            goal.legs.w = 0.004 * sway
            goal.head.z = -0.035 * osc(0.9, 0.7)
            goal.armA.x += 0.04 * sway
            goal.armB.x -= 0.04 * sway
        case .sleep:
            // Assis par terre, les jambes devant lui, les mains sur les genoux, la tête qui tombe.
            goal.body = SIMD4<Float>(Sizes.groundY, 0.2, 0.05, 0)
            goal.legs = SIMD4<Float>(1.45, 1.45, 0.24, 0)
            goal.armA = SIMD4<Float>(0.2, 0.35, 0.35, 0.3)
            goal.armB = SIMD4<Float>(0.2, 0.35, 0.35, 0.3)
            goal.head.z = 0.22
            goal.head.w = 0.75
            goal.mix.y = 1
            lookGoal = SIMD2<Float>(0.12, -0.8)
            lidGoal = 1
        case .waking:
            // Il se lève en s'étirant, les yeux encore à moitié fermés.
            goal.body.x = Sizes.standY + 0.003
            goal.body.y = -0.1
            goal.armA = SIMD4<Float>(2.55, 0, 0.25, 0)
            goal.armB = SIMD4<Float>(2.45, 0, 0.35, 0)
            goal.head.w = -0.2
            lookGoal = SIMD2<Float>(0, 0.5)
            lidGoal = modeTime < 1.0 ? 0.8 : 0.2
        case .work:
            // Assis au bureau, les pieds qui se balancent, les mains sur le clavier.
            let kick: Float = 0.14 * osc(2.3)
            goal.body.y = 0.1
            goal.legs = SIMD4<Float>(1.3 + kick, 1.3 - kick, 0.05, 0)
            goal.armA = SIMD4<Float>(0.1, 0.7, 0.47, 0.35)
            goal.armB = SIMD4<Float>(0.1, 0.7, 0.47, 0.35)
            goal.mix.x = 1
            if clock >= nextGlance {
                glanceUntil = clock + 1.4 + Double(chance()) * 1.2
                nextGlance = glanceUntil + 5 + Double(chance()) * 6
            }
            if clock < glanceUntil {
                // De temps en temps il lève les yeux vers le spectateur, les mains en suspens.
                goal.armA.z = 0.62
                goal.armB.z = 0.62
            } else {
                lookGoal = SIMD2<Float>(0.22 * osc(0.8), -0.75)
                lidGoal = 0.22
                goal.mix.z = 1
            }
        case .stretch:
            let s: Float = modeTime
            if s > 0.5 && s <= 2.6 {
                // Les deux bras en l'air, le dos cambré, les yeux plissés.
                goal.body.x = Sizes.standY + 0.003
                goal.body.y = -0.12
                goal.armA = SIMD4<Float>(2.6, 0, 0.15, 0)
                goal.armB = SIMD4<Float>(2.6, 0, 0.15, 0)
                goal.head.w = -0.25
                lookGoal = SIMD2<Float>(0, 0.6)
                lidGoal = 0.8
            } else if s > 2.6 && s <= 5.6 {
                // Penché d'un côté, puis de l'autre : un bras passe par-dessus la tête, l'autre main sur la hanche.
                let side: Float = s <= 4.1 ? 1 : -1
                let over = SIMD4<Float>(2.75, 0, 0.35, 0)
                let onHip = SIMD4<Float>(0.75, 0.1, 1.3, 0.5)
                goal.body.z = 0.36 * side
                goal.legs.w = 0.006 * side
                goal.armA = side > 0 ? over : onHip
                goal.armB = side > 0 ? onHip : over
                goal.head.z = 0.14 * side
                lookGoal = SIMD2<Float>(-0.3 * side, 0.2)
                lidGoal = 0.35
            }
        }
        if waveLeft > 0, mode == .awake || mode == .work {
            // Le salut : le bras A en l'air, la tête penchée vers lui, les oreilles dressées, les yeux sur le spectateur.
            goal.armA = SIMD4<Float>(2.3, 0.1, 0.2, 0)
            if mode == .awake { goal.armB.x = 0.6 }
            goal.head.z = -0.12
            goal.head.w = -0.25
            goal.mix.z = 0
            goal.mix.w = 1
            lookGoal = viewer
            lidGoal = 0
        }

        // L'assistant : il écoute, il cherche sa réponse, il parle.
        let talking = SIMD3<Float>(talk == .listening ? 1 : 0, talk == .thinking ? 1 : 0, talk == .speaking ? 1 : 0)
        talkMix += (talking - talkMix) * ease(dt, 6)
        if mode == .awake, talk != .none, waveLeft <= 0 {
            lookGoal = viewer
            lidGoal = 0
            switch talk {
            case .listening:
                // Penché vers celui qui parle, la tête de côté, les oreilles dressées, les mains jointes : il ne bouge plus.
                goal.body = SIMD4<Float>(Sizes.standY, 0.13, 0, 0)
                goal.legs.w = 0
                goal.head.z = 0.16
                goal.head.w = -0.3
                goal.armA = SIMD4<Float>(0.25, 0.3, 0.9, 0.4)
                goal.armB = SIMD4<Float>(0.25, 0.3, 0.9, 0.4)
            case .thinking:
                // Les yeux au plafond, une main au menton.
                lookGoal = SIMD2<Float>(viewer.x + 0.55, 0.5)
                goal.body.z = -0.05
                goal.head.z = -0.14
                goal.armA = SIMD4<Float>(0.2, 1.05, 2.1, 0.55)
                goal.armB = SIMD4<Float>(0.3, 0.25, 1.2, 0.7)
            case .speaking:
                // Il parle avec les mains.
                let beat: Float = osc(3.3)
                goal.body.y = 0.04 + 0.03 * osc(2.1)
                goal.head.z = 0.07 * osc(1.6)
                goal.head.w = -0.12
                goal.armA = SIMD4<Float>(0.45 + 0.18 * beat, 0.55 + 0.2 * osc(2.7, 1), 1.0 + 0.3 * beat, 0.1)
                goal.armB = SIMD4<Float>(0.4 - 0.15 * beat, 0.45 + 0.2 * osc(2.3, 2), 0.9 - 0.25 * beat, 0.15)
            case .none:
                break
            }
        }

        // 2. Le regard. La tête tourne jusqu'à ses limites ; les pupilles font le reste, et partent les premières.
        if !started { look = lookGoal }
        look += (lookGoal - look) * ease(dt, 7)
        goal.head.x = bound(look.x, Sizes.yawLimit)
        goal.head.y = bound(look.y, Sizes.pitchLimit)
        if mode == .awake { goal.body.w = look.x * 0.25 }

        // 3. Les articulations rejoignent leur cible en douceur.
        if started {
            mid.approach(goal, dt)
            pose.approach(mid, dt)
        } else {
            started = true
            mid = goal
            pose = goal
        }

        // Les paupières : un clignement de temps en temps, parfois deux coup sur coup.
        if clock >= nextBlink {
            blinkUntil = clock + 0.13
            let wait: Double = chance() < 0.2 ? 0.34 : 2.4 + Double(chance()) * 3.6
            nextBlink = clock + wait
        }
        let blinking: Bool = clock < blinkUntil
        let lidTarget: Float = blinking ? 1 : lidGoal
        lid += (lidTarget - lid) * ease(dt, blinking ? 45 : 14)

        // 4. Poser le squelette. La respiration, le saut, la frappe et le salut s'ajoutent par-dessus la pose.
        let furniture: Float = pose.mix.x
        let asleep: Float = pose.mix.y
        let typing: Float = pose.mix.z
        let waving: Float = pose.mix.w
        breath += dt * (2.0 - 1.1 * asleep)
        if breath > 2 * Float.pi { breath -= 2 * Float.pi }
        let inhale: Float = sin(breath)
        let lift: Float = hop() * max(0, 1 - 3 * furniture - 3 * asleep)
        let swell: Float = inhale * (0.022 + 0.02 * asleep) + lift * 1.2

        hips.simdPosition = Vec3(pose.legs.w, pose.body.x + Sizes.seatLift * furniture + lift, 0)
        torso.simdOrientation = turnY(pose.body.w) * turnZ(pose.body.z) * turnX(pose.body.y)
        shape.simdScale = Vec3(1 - swell * 0.4, 1 + swell, 1 + swell * 0.6)
        scarfEnd.simdOrientation = turnZ(0.3 + 0.05 * osc(1.7)) * turnX(-0.25 - lift * 6)

        // La tête : son angle est donné dans la pièce, on en retire donc ce que le buste fait déjà.
        let yaw: Float = bound(pose.head.x - pose.body.w, Sizes.yawLimit)
        let nod: Float = 0.035 * asleep * inhale
        let pitch: Float = bound(pose.head.y + pose.body.y + nod, Sizes.pitchLimit)
        head.simdPosition = Vec3(0, Sizes.neckY + swell * 0.06, 0)
        head.simdOrientation = turnY(yaw) * turnX(-pitch) * turnZ(pose.head.z)

        // Les bras : la main qui salue s'agite, les doigts tapent par rafales en se promenant sur le clavier.
        var a: SIMD4<Float> = pose.armA
        var b: SIMD4<Float> = pose.armB
        let burst: Float = typing * (0.55 + 0.45 * osc(1.1))
        a.x += waving * 0.12 * osc(13, 1.2)
        a.z += burst * 0.13 * (0.5 + 0.5 * osc(19))
        b.z += burst * 0.13 * (0.5 + 0.5 * osc(16.3, 2.4))
        a.w += typing * 0.12 * osc(2.7)
        b.w += typing * 0.12 * osc(2.1, 1)
        let flap: Float = waving * (0.15 + 0.5 * osc(13))
        place(armA, side: 1, a, wag: flap)
        place(armB, side: -1, b, wag: 0)

        // Les jambes : elles se replient un peu pendant le saut.
        legA.simdOrientation = turnY(pose.legs.z) * turnX(-(pose.legs.x + lift * 8))
        legB.simdOrientation = turnY(-pose.legs.z) * turnX(-(pose.legs.y + lift * 8))

        // Les yeux : les pupilles couvrent l'écart entre ce qu'il regarde et ce que la tête a déjà fait.
        let px: Float = bound((look.x - pose.head.x) * 0.016, 0.0065)
        let py: Float = bound((look.y - pose.head.y) * 0.016, 0.006)
        let pupil = Vec3(px, py, Sizes.pupilZ)
        eyeA.pupil.simdPosition = pupil
        eyeB.pupil.simdPosition = pupil
        let shut = Vec3(1, max(0.02, lid), 1)
        let lifted: Bool = lid < 0.03
        eyeA.lid.simdScale = shut
        eyeB.lid.simdScale = shut
        eyeA.lid.isHidden = lifted
        eyeB.lid.isHidden = lifted

        // La bouche : elle s'ouvre et se referme au rythme des syllabes, et disparaît dès qu'il se tait.
        let speech: Float = talkMix.z
        let open: Float = speech * (0.3 + 0.7 * abs(osc(12.5) * osc(4.1, 1)))
        mouth.isHidden = speech < 0.03
        mouth.simdScale = Vec3(1.25 - 0.25 * open, 0.16 + 0.95 * open, 0.35)

        // Les oreilles : tombantes quand il dort, dressées quand il salue, et un frémissement de temps en temps.
        if clock >= nextTwitch {
            twitchAge = 0
            nextTwitch = clock + 3 + Double(chance()) * 6
        }
        twitchAge += dt
        let twitch: Float = twitchAge < 0.5 ? sin(twitchAge * 38) * (0.5 - twitchAge) * 0.5 : 0
        let droop: Float = 0.4 + 0.8 * pose.head.w
        earA.simdOrientation = turnZ(-droop + twitch)
        earB.simdOrientation = turnZ(droop + twitch * 0.4)

        // Le bureau et le tabouret sortent du sol en grandissant.
        let away: Bool = furniture < 0.02
        let grown = Vec3(repeating: max(0.02, furniture))
        stool.isHidden = away
        desk.isHidden = away
        stool.simdScale = grown
        desk.simdScale = grown

        // Les « z » montent l'un après l'autre au-dessus de la tête en grossissant, puis s'effacent.
        let dreaming: Bool = asleep > 0.05
        for i in 0..<zs.count {
            let z: SCNNode = zs[i]
            z.isHidden = !dreaming
            if !dreaming { continue }
            let turn: Double = clock / 3.6 + Double(i) / 3
            let p: Float = Float(turn - floor(turn))
            let drift: Float = 0.008 * sin(p * 9 + Float(i))
            z.simdPosition = Vec3(0.03 + 0.05 * p + drift, 0.19 + 0.12 * p, 0.03)
            z.simdScale = Vec3(repeating: 0.5 + 0.8 * p)
            let fade: Float = asleep * sin(p * Float.pi)
            z.opacity = CGFloat(fade)
        }
    }

    /// Pose un bras. L'épaule : d'abord porté en avant, puis ramené vers l'intérieur, puis levé sur le côté.
    /// Le coude plie vers l'avant ; `wag` l'agite de côté (le salut).
    private func place(_ arm: Arm, side: Float, _ angles: SIMD4<Float>, wag: Float) {
        arm.shoulder.simdOrientation = turnZ(side * angles.x) * turnY(-side * angles.w) * turnX(-angles.y)
        arm.elbow.simdOrientation = turnZ(side * wag) * turnX(-angles.z)
    }

    // MARK: Les images (dessinées une fois)

    private static let felt: UIImage = Companion.drawFelt()
    private static let knit: UIImage = Companion.drawKnit()
    private static let keys: UIImage = Companion.drawKeys()
    private static let zed: UIImage = Companion.drawZed()

    /// La feutrine abricot : la couleur, et de petites fibres claires et sombres.
    private static func drawFelt() -> UIImage {
        Paint.draw(width: 256, height: 256) { c, size in
            c.setFillColor(UIColor(hex: 0xE9A56A).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            var seed: UInt64 = 11
            func random() -> CGFloat {
                seed = seed &* 6364136223846793005 &+ 1442695040888963407
                return CGFloat((seed >> 33) % 10_000) / 10_000
            }
            c.setLineWidth(1)
            for _ in 0..<1600 {
                let x: CGFloat = random() * size.width
                let y: CGFloat = random() * size.height
                let light: Bool = random() > 0.5
                c.setStrokeColor(UIColor(white: light ? 1 : 0.25, alpha: 0.06).cgColor)
                c.move(to: CGPoint(x: x, y: y))
                c.addLine(to: CGPoint(x: x + (random() - 0.5) * 9, y: y + (random() - 0.5) * 9))
                c.strokePath()
            }
        }
    }

    /// La laine de l'écharpe : verte, à fines rayures crème.
    private static func drawKnit() -> UIImage {
        Paint.draw(width: 64, height: 32) { c, size in
            c.setFillColor(UIColor(hex: 0x3E8E7E).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            c.setFillColor(UIColor(hex: 0xF3E3C3).cgColor)
            for i in 0..<8 {
                c.fill(CGRect(x: CGFloat(i) * 8, y: 0, width: 3, height: size.height))
            }
        }
    }

    /// Les touches du clavier : trois rangées et une barre d'espace.
    private static func drawKeys() -> UIImage {
        Paint.draw(width: 160, height: 64) { c, size in
            c.setFillColor(UIColor(hex: 0x4A4038).cgColor)
            c.fill(CGRect(origin: .zero, size: size))
            c.setFillColor(UIColor(hex: 0xF1E6D2).cgColor)
            for row in 0..<3 {
                for column in 0..<10 {
                    c.fill(CGRect(x: 6 + CGFloat(column) * 15, y: 5 + CGFloat(row) * 14, width: 12, height: 11))
                }
            }
            c.fill(CGRect(x: 36, y: 48, width: 88, height: 11))
        }
    }

    /// Un « z » crème cerné de sombre, sur fond transparent.
    private static func drawZed() -> UIImage {
        Paint.draw(width: 64, height: 64, opaque: false) { c, _ in
            let path: [CGPoint] = [CGPoint(x: 18, y: 18), CGPoint(x: 46, y: 18), CGPoint(x: 18, y: 46), CGPoint(x: 46, y: 46)]
            let strokes: [(CGFloat, UIColor)] = [(13, UIColor(hex: 0x4A3A5A)), (7, UIColor(hex: 0xFFF6E0))]
            c.setLineCap(.round)
            c.setLineJoin(.round)
            for (width, color) in strokes {
                c.setStrokeColor(color.cgColor)
                c.setLineWidth(width)
                c.addLines(between: path)
                c.strokePath()
            }
        }
    }
}
