import HeadTracking
import Projection
import QuartzCore
import SceneKit
import simd

/// Ce que le décor doit savoir pour se construire : la vitre et la boîte de la pièce, en mètres, dans le repère de la pièce.
struct RoomLayout: Equatable {
    var window: ScreenQuad
    var box: RoomBox
    /// L'angle entre l'écran et le bureau, en radians.
    var elevation: Float

    /// Là où commence le plafond : à l'aplomb du bord haut de l'écran. Un décor ne doit rien construire de fixe devant
    /// la vitre (entre elle et le spectateur) : vu d'en haut, cela cacherait la pièce.
    var ceilingFrontZ: Float { min(window.topLeft.z, window.topRight.z) }
}

/// Ce qu'on voit par la fenêtre. Tout se passe sur le fil du rendu.
protocol RoomContent: AnyObject {
    var node: SCNNode { get }
    /// La pièce a changé de forme (inclinaison, taille de la fenêtre, profondeur) : tout replacer.
    func layout(_ layout: RoomLayout)
    /// À chaque image. `eye` : la position des yeux dans la pièce.
    func update(time: TimeInterval, dt: Float, eye: Vec3)
}

/// La fenêtre : à chaque image, elle place la caméra du moteur 3D là où sont les yeux et lui donne la pyramide de vue
/// qui passe par les bords de l'écran. C'est ici que le suivi de la tête, l'inclinaison et la projection se rejoignent.
final class WindowRig: NSObject, SCNSceneRendererDelegate {
    /// Ce qui décrit l'écran et la personne devant. Réglé depuis le fil principal.
    struct Inputs: Equatable {
        /// La taille de la fenêtre, en mètres.
        var size = Vec2(0.07, 0.15)
        var pose = ScreenPose(elevation: 70 * .pi / 180)
        var mount = CameraMount.window(offset: .zero)
        var adjustment = EyeAdjustment()
        /// La profondeur de la pièce, en multiple du grand côté de la fenêtre.
        var depthFactor: Float = 0.8
        /// Sans visage en vue, la vue se promène doucement au lieu de rester figée.
        var sway = false
    }

    let scene = SCNScene()
    let cameraNode = SCNNode()

    /// La distance des yeux au repos (personne devant l'écran), le long de la normale de l'écran.
    static let restDistance: Float = 0.55
    /// On ne laisse jamais l'œil plus près que ça du plan de l'écran.
    static let closest: Float = 0.15

    private let lock = NSLock()
    private var inputs = Inputs()
    private var dirty = true
    private var sample: HeadTracker.Sample?
    private var lostAt: TimeInterval?
    private var forced: Vec3?
    private var peek = Vec2(0, 0)
    private var commands: [() -> Void] = []
    private var pendingContent: RoomContent?

    // Le fil du rendu seulement
    private var content: RoomContent?
    private(set) var layout = RoomLayout(window: ScreenQuad(width: 0.07, height: 0.15),
                                         box: RoomBox(minX: 0, maxX: 0, floorY: 0, ceilingY: 0, backZ: 0, frontZ: 0), elevation: .pi / 2)
    private var current = Inputs()
    private var eye = Vec3(0, 0.1, 0.55)
    /// La forme de la pièce telle que le contenu l'a reçue (voir `settled`).
    private var contentLayout: RoomLayout?
    private var sharedEye = Vec3(0, 0.1, 0.55)
    private var sharedWindow = ScreenQuad(width: 0.07, height: 0.15)
    private var lastTime: TimeInterval = 0

    override init() {
        super.init()
        let camera = SCNCamera()
        camera.zNear = 0.02
        camera.zFar = 12
        cameraNode.camera = camera
        scene.rootNode.addChildNode(cameraNode)
        scene.background.contents = UIColor.black
    }

    // MARK: Depuis le fil principal

    func set(_ new: Inputs) {
        lock.lock()
        if new != inputs {
            inputs = new
            dirty = true
        }
        lock.unlock()
    }

    /// Une mesure du suivi de la tête. `nil` : le visage n'est plus vu.
    func feed(_ new: HeadTracker.Sample?) {
        lock.lock()
        if new == nil, sample != nil { lostAt = CACurrentMediaTime() }
        if new != nil { lostAt = nil }
        sample = new
        lock.unlock()
    }

    /// Impose la position des yeux dans la pièce (démonstrations, captures). `nil` : retour au suivi.
    func force(eye: Vec3?) {
        lock.lock()
        forced = eye
        lock.unlock()
    }

    /// Décale le point de vue, en mètres : sert à « jeter un œil » en glissant le doigt quand le suivi est coupé.
    func setPeek(_ offset: Vec2) {
        lock.lock()
        peek = offset
        lock.unlock()
    }

    /// Change ce qu'on voit par la fenêtre.
    func show(_ new: RoomContent) {
        lock.lock()
        pendingContent = new
        lock.unlock()
    }

    /// Une modification de la scène, exécutée sur le fil du rendu avant la prochaine image.
    func perform(_ command: @escaping () -> Void) {
        lock.lock()
        commands.append(command)
        lock.unlock()
    }

    /// Où sont les yeux quand personne n'est suivi : devant le milieu de l'écran, un peu au-dessus de son axe,
    /// comme quelqu'un d'assis qui regarde un objet posé sur son bureau.
    static func restEye(for window: ScreenQuad) -> Vec3 {
        window.center + window.normal * restDistance + Vec3(0, 0.10, 0)
    }

    /// Où la dernière mesure place les yeux dans la pièce, sans le réglage du centre. Sert au bouton « Recentrer ».
    func measuredEye() -> (eye: Vec3, window: ScreenQuad)? {
        lock.lock()
        defer { lock.unlock() }
        guard let sample else { return nil }
        let window = inputs.pose.quad(width: inputs.size.x, height: inputs.size.y)
        var plain = inputs.adjustment
        plain.center = .zero
        return (inputs.mount.roomEye(measured: plain.applied(to: sample.eye), pose: inputs.pose, quad: window), window)
    }

    // MARK: Sur le fil du rendu

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        let now = CACurrentMediaTime()
        let dt = lastTime == 0 ? 0 : Float(min(max(now - lastTime, 0), 0.05))
        let first = lastTime == 0
        lastTime = now

        lock.lock()
        let changed = dirty
        dirty = false
        if changed { current = inputs }
        let sample = self.sample
        let lostAt = self.lostAt
        let forced = self.forced
        let peek = self.peek
        let pending = commands
        commands.removeAll()
        let newContent = pendingContent
        pendingContent = nil
        lock.unlock()

        for command in pending { command() }
        if let newContent {
            content?.node.removeFromParentNode()
            content = newContent
            scene.rootNode.addChildNode(newContent.node)
        }
        if changed || first || newContent != nil {
            let window = current.pose.quad(width: current.size.x, height: current.size.y)
            let depth = max(current.size.x, current.size.y) * current.depthFactor
            layout = RoomLayout(window: window, box: RoomBox(window: window, elevation: current.pose.elevation, depth: depth),
                                elevation: current.pose.elevation)
            // Le capteur d'inclinaison tremble toujours un peu : le décor n'est reconstruit que si la pièce a bougé
            // d'au moins un demi-millimètre. La projection, elle, suit l'écran exactement.
            if newContent != nil || !WindowRig.settled(contentLayout, layout) {
                contentLayout = layout
                content?.layout(layout)
            }
        }

        let window = layout.window
        let rest = WindowRig.restEye(for: window)
        var target = rest
        // Sans mesure, la vue revient en face tout doucement ; avec, elle colle à la tête.
        var pace: Float = 1.6
        if let forced {
            target = forced
            pace = 30
        } else if let sample {
            // La tête a continué de bouger depuis la dernière mesure : on la suit, d'un centimètre au plus.
            var lead = sample.velocity * Float(min(0.05, max(0, now - sample.time)))
            let far = simd_length(lead)
            if far > 0.01 { lead *= 0.01 / far }
            let measured = current.adjustment.applied(to: sample.eye + lead)
            let seen = current.mount.roomEye(measured: measured, pose: current.pose, quad: window)
            target = current.adjustment.amplified(seen, around: rest, screenNormal: window.normal)
            pace = 26
        } else if let lostAt, now - lostAt < 6 {
            // Le visage vient de sortir du champ : la vue reste où elle était, comme si la tête s'était arrêtée là.
            target = eye
        } else if current.sway {
            // Personne devant : la vue va et vient lentement, comme une tête qui se balance.
            let t = Float(now.truncatingRemainder(dividingBy: 3600))
            target = rest + window.right * (0.075 * sin(t * 2 * .pi / 13)) + Vec3(0, 0.022 * sin(t * 2 * .pi / 8.5 + 1), 0)
        }
        target += window.right * peek.x + Vec3(0, peek.y, 0)
        eye = first ? target : eye + (target - eye) * (1 - exp(-dt * pace))
        // Jamais dans la vitre ni derrière.
        let distance = simd_dot(eye - window.center, window.normal)
        if distance < WindowRig.closest { eye += window.normal * (WindowRig.closest - distance) }

        if let view = OffAxis.view(eye: eye, screen: window, near: 0.02, far: 12) {
            cameraNode.simdTransform = view.cameraTransform
            cameraNode.camera?.projectionTransform = SCNMatrix4(view.projection)
        }
        content?.update(time: now, dt: dt, eye: eye)
        lock.lock()
        sharedEye = eye
        sharedWindow = window
        lock.unlock()
    }

    /// Les deux formes sont-elles assez proches pour ne pas reconstruire le décor ?
    static func settled(_ old: RoomLayout?, _ new: RoomLayout) -> Bool {
        guard let old else { return false }
        let a = old.box, b = new.box, limit: Float = 0.0005
        let moved = max(abs(a.minX - b.minX), abs(a.maxX - b.maxX), abs(a.floorY - b.floorY), abs(a.ceilingY - b.ceilingY),
                        abs(a.backZ - b.backZ), abs(a.frontZ - b.frontZ), abs(old.ceilingFrontZ - new.ceilingFrontZ))
        return moved < limit
    }

    /// Où sont les yeux et la vitre en ce moment, dans la pièce. Lisible depuis le fil principal.
    func viewpoint() -> (eye: Vec3, window: ScreenQuad) {
        lock.lock()
        defer { lock.unlock() }
        return (sharedEye, sharedWindow)
    }
}
