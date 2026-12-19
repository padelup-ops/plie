import SceneKit
import UIKit
import simd

// MARK: - Ce que les scènes savent du spectateur

/// L'œil suivi, dans le monde de la scène (mètres), tel que le moteur vient de le placer pour l'image en cours.
/// Rien tant qu'aucun visage n'est suivi. Écrit par le moteur à chaque image, lu par les objets qui regardent le
/// spectateur (le robot).
final class ViewerEye {
    static let shared = ViewerEye()
    private let lock = NSLock()
    private var eye: SIMD3<Float>?

    func set(_ new: SIMD3<Float>?) {
        lock.lock()
        eye = new
        lock.unlock()
    }

    var current: SIMD3<Float>? {
        lock.lock()
        defer { lock.unlock() }
        return eye
    }
}

// MARK: - Le robot

/// Un petit robot de bureau, dessiné pour Fold Holo : une tête carrée à visière, un corps trapu, deux bras à
/// pince, et un anneau qui le fait flotter au-dessus du socle. Il tourne la tête vers le spectateur tant que son
/// visage est suivi ; sinon il regarde autour de lui.
///
/// L'idée d'une scène « robot » vient du projet libre Ghostlight (Nyllon LLC, licence MIT) ; le dessin et le code
/// sont ceux de Fold Holo.
enum Robot {
    static let id = "robot"
    /// Jusqu'où la tête tourne et se lève pour suivre le spectateur, en radians.
    static let turnLimit: Float = 1.0
    static let nodLimit: Float = 0.45

    /// Vers où tourner la tête pour regarder un point donné dans le repère du corps (x à droite, y en haut, z vers
    /// l'avant) : l'angle de côté, puis l'angle vers le haut, tous deux bornés. Un point confondu avec la tête, ou
    /// illisible, laisse la tête droite.
    static func gaze(toward point: SIMD3<Float>) -> (turn: Float, nod: Float) {
        guard point.x.isFinite, point.y.isFinite, point.z.isFinite else { return (0, 0) }
        let flat = simd_length(SIMD2<Float>(point.x, point.z))
        guard flat > 0.0001 || abs(point.y) > 0.0001 else { return (0, 0) }
        let turn = flat > 0.0001 ? atan2(point.x, point.z) : 0
        let nod = atan2(point.y, max(flat, 0.0001))
        return (max(-turnLimit, min(turnLimit, turn)), max(-nodLimit, min(nodLimit, nod)))
    }

    /// Le regard au repos, quand personne n'est suivi : un lent va-et-vient.
    static func idle(_ t: Float) -> (turn: Float, nod: Float) {
        (0.55 * sin(t * 0.6) + 0.15 * sin(t * 1.7), 0.1 * sin(t * 0.9))
    }

    /// Les paupières : de 1 (ouvertes) à presque 0, un court clignement toutes les 3,7 secondes.
    static func lids(_ t: Float) -> Float {
        let phase = t.truncatingRemainder(dividingBy: 3.7)
        guard phase < 0.14 else { return 1 }
        return max(0.08, abs(phase - 0.07) / 0.07)
    }

    static func exhibit() -> Exhibit {
        let e = Exhibit()
        e.accent = UIColor(hex: 0xFF9A4D)
        let shell = Mat.solid(0xE6EAF0, rough: 0.32)
        let dark = Mat.solid(0x20242A, rough: 0.45, metal: 1)
        let glass = Mat.solid(0x07090C, rough: 0.08)
        let warm = Mat.glow(e.accent, power: 2.4)
        let cool = Mat.glow(UIColor(hex: 0x6FE3FF), power: 2.2)

        // Tout le robot flotte et se balance : il tient dans ce nœud.
        let body = SCNNode()
        e.node.addChildNode(body)

        // L'anneau qui le porte, et sa lueur.
        let ring = SCNTorus(ringRadius: 0.13, pipeRadius: 0.022)
        ring.ringSegmentCount = 64
        part(ring, dark, at: SIMD3<Float>(0, 0.1, 0), in: body)
        let halo = SCNTorus(ringRadius: 0.13, pipeRadius: 0.008)
        halo.ringSegmentCount = 64
        let thrust = part(halo, warm, at: SIMD3<Float>(0, 0.082, 0), in: body)
        thrust.castsShadow = false
        part(SCNCone(topRadius: 0.085, bottomRadius: 0.05, height: 0.1), dark, at: SIMD3<Float>(0, 0.16, 0), in: body)

        // Le corps : une caisse aux coins ronds, un plastron sombre avec trois voyants et un cadran.
        part(SCNBox(width: 0.3, height: 0.26, length: 0.22, chamferRadius: 0.05), shell, at: SIMD3<Float>(0, 0.33, 0), in: body)
        part(SCNBox(width: 0.2, height: 0.12, length: 0.01, chamferRadius: 0.004), glass, at: SIMD3<Float>(0, 0.34, 0.111), in: body)
        var lamps: [SCNNode] = []
        for i in 0..<3 {
            let lamp = part(SCNCylinder(radius: 0.012, height: 0.006), i == 1 ? warm : cool,
                            at: SIMD3<Float>(-0.06 + 0.035 * Float(i), 0.365, 0.118), in: body)
            lamp.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            lamp.castsShadow = false
            lamps.append(lamp)
        }
        let dial = SCNNode()
        dial.simdPosition = SIMD3<Float>(0.055, 0.335, 0.118)
        body.addChildNode(dial)
        part(SCNCylinder(radius: 0.03, height: 0.006), dark, in: dial).eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        let needle = SCNNode()
        dial.addChildNode(needle)
        part(SCNBox(width: 0.004, height: 0.024, length: 0.004, chamferRadius: 0), warm, at: SIMD3<Float>(0, 0.012, 0.005), in: needle)
            .castsShadow = false

        // Le cou et la tête. La tête pivote sur le cou : c'est elle qui suit le spectateur.
        part(SCNCylinder(radius: 0.045, height: 0.06), dark, at: SIMD3<Float>(0, 0.49, 0), in: body)
        let neck = SCNNode()
        neck.simdPosition = SIMD3<Float>(0, 0.52, 0)
        body.addChildNode(neck)
        let head = SCNNode()
        head.name = "head"
        neck.addChildNode(head)
        part(SCNBox(width: 0.36, height: 0.24, length: 0.25, chamferRadius: 0.06), shell, at: SIMD3<Float>(0, 0.13, 0), in: head)
        part(SCNBox(width: 0.29, height: 0.13, length: 0.012, chamferRadius: 0.03), glass, at: SIMD3<Float>(0, 0.135, 0.124), in: head)
        for side in [-1, 1] as [Float] {
            // Deux pastilles sur les côtés, et deux ailettes sur le dessus.
            part(SCNCylinder(radius: 0.045, height: 0.02), dark, at: SIMD3<Float>(side * 0.185, 0.13, 0), in: head)
                .eulerAngles = SCNVector3(0, 0, Float.pi / 2)
            part(SCNBox(width: 0.012, height: 0.05, length: 0.09, chamferRadius: 0.005), dark, at: SIMD3<Float>(side * 0.09, 0.27, -0.01), in: head)
        }
        // Les yeux : deux pavés de lumière derrière la visière. Ils glissent du côté où il regarde.
        let eyes = SCNNode()
        eyes.simdPosition = SIMD3<Float>(0, 0.14, 0.132)
        head.addChildNode(eyes)
        var pupils: [SCNNode] = []
        for side in [-1, 1] as [Float] {
            let pupil = part(SCNBox(width: 0.05, height: 0.06, length: 0.004, chamferRadius: 0.018), cool, at: SIMD3<Float>(side * 0.07, 0, 0), in: eyes)
            pupil.castsShadow = false
            pupils.append(pupil)
        }

        // Les bras : une épaule, un bras, un avant-bras, une pince à deux doigts.
        func arm(_ side: Float) -> (shoulder: SCNNode, elbow: SCNNode, fingers: [SCNNode]) {
            let shoulder = SCNNode()
            shoulder.simdPosition = SIMD3<Float>(side * 0.175, 0.39, 0)
            body.addChildNode(shoulder)
            part(SCNSphere(radius: 0.035), dark, in: shoulder)
            part(SCNCapsule(capRadius: 0.024, height: 0.13), shell, at: SIMD3<Float>(side * 0.02, -0.07, 0), in: shoulder)
            let elbow = SCNNode()
            elbow.simdPosition = SIMD3<Float>(side * 0.02, -0.135, 0)
            shoulder.addChildNode(elbow)
            part(SCNSphere(radius: 0.027), dark, in: elbow)
            part(SCNCapsule(capRadius: 0.02, height: 0.11), shell, at: SIMD3<Float>(0, -0.06, 0), in: elbow)
            var fingers: [SCNNode] = []
            for half in [-1, 1] as [Float] {
                let finger = SCNNode()
                finger.simdPosition = SIMD3<Float>(0, -0.115, 0)
                elbow.addChildNode(finger)
                part(SCNBox(width: 0.01, height: 0.04, length: 0.022, chamferRadius: 0.003), dark, at: SIMD3<Float>(half * 0.012, -0.02, 0), in: finger)
                finger.name = half < 0 ? "in" : "out"
                fingers.append(finger)
            }
            return (shoulder, elbow, fingers)
        }
        let left = arm(-1), right = arm(1)

        // Sa propre lumière : une lampe douce devant lui, pour que la visière brille.
        let lamp = SCNLight()
        lamp.type = .omni
        lamp.color = UIColor(hex: 0xFFE9D6)
        let lampNode = SCNNode()
        lampNode.light = lamp
        lampNode.simdPosition = SIMD3<Float>(0.25, 0.85, 0.55)
        e.node.addChildNode(lampNode)

        var turn: Float = 0
        var nod: Float = 0
        var last: Float = -1
        e.animate = { [unowned e] t in
            e.power(lamp, 320)
            let dt = last < 0 || t < last ? 0 : min(0.1, t - last)
            last = t

            // Il flotte, et l'anneau bat.
            body.simdPosition = SIMD3<Float>(0, 0.025 * sin(t * 1.7), 0)
            body.eulerAngles = SCNVector3(0.03 * sin(t * 1.1), 0, 0.025 * sin(t * 0.8))
            thrust.opacity = CGFloat(0.75 + 0.25 * sin(t * 9))
            needle.eulerAngles = SCNVector3(0, 0, 1.1 * sin(t * 0.8))
            for (i, light) in lamps.enumerated() {
                light.opacity = sin(t * 2.2 + Float(i) * 2.1) > -0.2 ? 1 : 0.25
            }

            // La tête : vers l'œil du spectateur s'il est suivi, sinon elle se promène. Le point est ramené dans le
            // repère du cou, quel que soit le tour donné à l'objet.
            var wanted = Robot.idle(t)
            if let eye = ViewerEye.shared.current {
                let local = neck.simdConvertPosition(eye, from: nil)
                wanted = Robot.gaze(toward: local - SIMD3<Float>(0, 0.13, 0))
            }
            let ease = 1 - exp(-dt * 6)
            turn += (wanted.turn - turn) * ease
            nod += (wanted.nod - nod) * ease
            head.eulerAngles = SCNVector3(-nod, turn, 0)
            // Les yeux partent un peu plus loin que la tête, et clignent.
            eyes.simdPosition = SIMD3<Float>(0.03 * (wanted.turn - turn), 0.14 + 0.02 * (wanted.nod - nod), 0.132)
            let open = Robot.lids(t)
            for pupil in pupils { pupil.scale = SCNVector3(1, open, 1) }

            // Les bras se balancent ; le droit salue de temps en temps, la pince s'ouvre et se ferme.
            let wave = max(0, sin(t * 0.45 - 1))
            left.shoulder.eulerAngles = SCNVector3(0.12 * sin(t * 1.3), 0, -0.12)
            left.elbow.eulerAngles = SCNVector3(-0.25 + 0.1 * sin(t * 1.3 + 1), 0, 0)
            right.shoulder.eulerAngles = SCNVector3(-0.12 * sin(t * 1.3), 0, 0.12 + 2.2 * wave)
            right.elbow.eulerAngles = SCNVector3(-0.25, 0, wave * (0.5 + 0.4 * sin(t * 7)))
            let grip = 0.25 + 0.25 * sin(t * 2.3)
            for finger in left.fingers + right.fingers {
                finger.eulerAngles = SCNVector3(0, 0, finger.name == "in" ? -grip : grip)
            }
        }
        return e
    }
}
