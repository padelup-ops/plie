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
    /// iPhone Duo à moitié plié : la moitié couchée sur le bureau, deuxième pan de la vitre. `nil` : un seul écran.
    var deck: ScreenQuad?

    /// La taille de référence des objets, quand ce n'est pas le petit côté de la pièce : sur l'iPhone Duo plié, la
    /// scène déborde de l'écran, et c'est le petit côté d'une moitié d'écran qui compte.
    var unit: Float?

    /// La pièce est-elle vue par les deux moitiés de l'iPhone Duo ?
    var folded: Bool { deck != nil }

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
        /// iPhone Duo à moitié plié : la longueur de la moitié couchée sur le bureau, en mètres. 0 : un seul écran.
        var deck: Float = 0
        /// La place des yeux au repos, réglée par « Calibrer » : au-dessus du centre de l'écran le long de la vitre,
        /// et la distance à l'écran, en mètres. `nil` : la place habituelle (`restEye`).
        var rest: Vec2?
    }

    let scene = SCNScene()
    let cameraNode = SCNNode()
    /// La caméra de la moitié couchée de l'iPhone Duo : le même œil, une autre vitre.
    let deckCameraNode = SCNNode()
    /// La vue qui montre la moitié couchée. Elle appelle `renderer(_:updateAtTime:)` elle aussi.
    weak var deckView: AnyObject?

    /// La distance des yeux au repos (personne devant l'écran), le long de la normale de l'écran.
    static let restDistance: Float = 0.50
    /// La mesure de la caméra a toujours un peu de retard : on avance la tête d'autant, d'après sa vitesse.
    static let latency: TimeInterval = 0.035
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
    private var lastEyeTime: TimeInterval = 0
    /// Vers où la vitre regardait il y a un instant : sans visage, c'est l'inclinaison de l'appareil qui déplace la vue.
    private var restNormal: Vec3?
    private var fogStart: Float = 0
    /// Deux vues dessinent la même pièce : une seule à la fois dans `renderer(_:updateAtTime:)`.
    private let frameLock = NSLock()

    override init() {
        super.init()
        for node in [cameraNode, deckCameraNode] {
            let camera = SCNCamera()
            camera.zNear = 0.02
            camera.zFar = 12
            node.camera = camera
            scene.rootNode.addChildNode(node)
        }
        scene.background.contents = UIColor.black
        // Un voile sombre sur le fond de la pièce : ce qui est loin est un peu éteint, la profondeur se lit mieux.
        scene.fogColor = UIColor(white: 0.015, alpha: 1)
        scene.fogDensityExponent = 1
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

    /// Le halo des tubes lumineux (décor néon) : ce qui dépasse le blanc bave un peu autour, comme dans un vrai
    /// objectif. Coupé ailleurs : les autres pièces gardent leurs couleurs exactes et le rendu reste léger.
    func setBloom(_ on: Bool) {
        perform { [cameraNode, deckCameraNode] in
            for node in [cameraNode, deckCameraNode] {
                guard let camera = node.camera, camera.wantsHDR != on else { continue }
                camera.wantsHDR = on
                camera.wantsExposureAdaptation = false
                camera.exposureOffset = 0
                camera.bloomThreshold = 0.8
                camera.bloomIntensity = on ? 0.9 : 0
                camera.bloomBlurRadius = 12
            }
        }
    }

    // Les ombres de contact (occlusion ambiante) : la pièce ne fait que quelques centimètres, les distances sont donc
    // en millimètres, bien en dessous des valeurs habituelles du moteur.
    /// La force de l'assombrissement.
    private static let reliefIntensity: CGFloat = 0.9
    /// Jusqu'où on cherche ce qui fait de l'ombre autour d'un point, en mètres.
    private static let reliefRadius: CGFloat = 0.012
    /// Le décalage qui évite qu'une surface plate s'assombrisse elle-même.
    private static let reliefBias: CGFloat = 0.0015
    /// Au-delà de cet écart de profondeur, deux points ne se font plus d'ombre.
    private static let reliefDepthThreshold: CGFloat = 0.02
    /// En dessous de cet écart d'orientation, deux surfaces comptent pour une seule.
    private static let reliefNormalThreshold: CGFloat = 0.3

    /// Les ombres de contact : là où un objet touche le sol et dans les angles des murs, la lumière manque un peu.
    /// C'est ce qui pose les objets au lieu de les laisser flotter. Sur les deux caméras.
    func setRelief(_ on: Bool) {
        perform { [cameraNode, deckCameraNode] in
            for node in [cameraNode, deckCameraNode] {
                guard let camera = node.camera else { continue }
                if on {
                    camera.screenSpaceAmbientOcclusionIntensity = WindowRig.reliefIntensity
                    camera.screenSpaceAmbientOcclusionRadius = WindowRig.reliefRadius
                    camera.screenSpaceAmbientOcclusionBias = WindowRig.reliefBias
                    camera.screenSpaceAmbientOcclusionDepthThreshold = WindowRig.reliefDepthThreshold
                    camera.screenSpaceAmbientOcclusionNormalThreshold = WindowRig.reliefNormalThreshold
                } else {
                    camera.screenSpaceAmbientOcclusionIntensity = 0
                }
            }
        }
    }

    #if DEBUG
    /// `-reliefTune 0.6,6,8` : force, rayon et écart de profondeur (en millimètres) imposés, pour comparer des réglages
    /// sur les captures.
    func tuneRelief(intensity: CGFloat, radius: CGFloat, depth: CGFloat) {
        perform { [cameraNode, deckCameraNode] in
            for node in [cameraNode, deckCameraNode] {
                guard let camera = node.camera else { continue }
                camera.screenSpaceAmbientOcclusionIntensity = intensity
                camera.screenSpaceAmbientOcclusionRadius = radius
                camera.screenSpaceAmbientOcclusionBias = min(WindowRig.reliefBias, radius / 6)
                camera.screenSpaceAmbientOcclusionDepthThreshold = depth
            }
        }
    }
    #endif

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

    /// La même, une fois calibrée (`Inputs.rest`).
    static func restEye(for window: ScreenQuad, rest: Vec2?) -> Vec3 {
        guard let rest else { return restEye(for: window) }
        return window.center + window.up * rest.x + window.normal * rest.y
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
        frameLock.lock()
        defer { frameLock.unlock() }
        // La vue de la moitié couchée ne fait que remettre l'œil à jour : c'est la vue principale qui tient la pièce.
        let primary = (renderer as AnyObject) !== deckView
        let now = CACurrentMediaTime()

        lock.lock()
        let changed = primary && dirty
        if changed {
            dirty = false
            current = inputs
        }
        let sample = self.sample
        let lostAt = self.lostAt
        let forced = self.forced
        let peek = self.peek
        var pending: [() -> Void] = []
        var newContent: RoomContent?
        if primary {
            pending = commands
            commands.removeAll()
            newContent = pendingContent
            pendingContent = nil
        }
        lock.unlock()

        var dt: Float = 0
        if primary {
            dt = lastTime == 0 ? 0 : Float(min(max(now - lastTime, 0), 0.05))
            let first = lastTime == 0
            lastTime = now
            for command in pending { command() }
            if let newContent {
                content?.node.removeFromParentNode()
                content = newContent
                scene.rootNode.addChildNode(newContent.node)
            }
            if changed || first || newContent != nil {
                let window = current.pose.quad(width: current.size.x, height: current.size.y)
                if current.deck > 0.01 {
                    // Les deux moitiés du Duo forment une scène. Le sol est la moitié couchée elle-même : ce qui y
                    // est posé se dresse au-dessus de l'écran, dans le coin des deux moitiés, comme un objet réel.
                    // Le mur du fond se tient juste derrière la moitié relevée (une pièce profonde se lit comme un
                    // puits : on ne voit que du sol). La scène déborde de l'écran : en regardant de face on ne voit
                    // ni ses murs de côté ni son plafond, et il reste de la pièce à découvrir en se penchant.
                    let behind = current.deck * 0.78 * current.depthFactor
                    let box = RoomBox(window: window, deck: current.deck, behind: behind, apron: current.size.x * 0.04,
                                      rise: current.size.y * 0.6)
                    layout = RoomLayout(window: window, box: box, elevation: current.pose.elevation,
                                        deck: window.deck(depth: current.deck), unit: min(current.size.x, current.size.y))
                } else {
                    // Une pièce à peine plus profonde que le petit côté de l'écran : ce qu'elle contient reste près de
                    // la vitre, grand et lisible, et c'est près de la vitre que l'effet est le plus net.
                    let depth = min(max(current.size.x, current.size.y), min(current.size.x, current.size.y) * 1.3) * current.depthFactor
                    layout = RoomLayout(window: window, box: RoomBox(window: window, elevation: current.pose.elevation, depth: depth),
                                        elevation: current.pose.elevation)
                }
                // Le capteur d'inclinaison tremble toujours un peu : le décor n'est reconstruit que si la pièce a bougé
                // d'au moins un demi-millimètre. La projection, elle, suit l'écran exactement.
                if newContent != nil || !WindowRig.settled(contentLayout, layout) {
                    contentLayout = layout
                    content?.layout(layout)
                }
            }
        }

        let window = layout.window
        let step = lastEyeTime == 0 ? 0 : Float(min(max(now - lastEyeTime, 0), 0.05))
        let firstEye = lastEyeTime == 0
        lastEyeTime = now
        // Sans visage, le repos suit la vitre avec un temps de retard : incliner l'appareil déplace la vue, comme si
        // la tête était restée où elle était, puis tout revient en face.
        var facing = window.normal
        if sample == nil, forced == nil, let last = restNormal {
            let eased = last + (window.normal - last) * (1 - exp(-step * 1.2))
            if simd_length(eased) > 1e-4 { facing = simd_normalize(eased) }
        }
        restNormal = facing
        var rest = WindowRig.restEye(for: window, rest: current.rest)
        rest += (facing - window.normal) * simd_dot(rest - window.center, window.normal)
        var target = rest
        // Sans mesure, la vue revient en face tout doucement ; avec, elle colle à la tête.
        var pace: Float = 1.6
        if let forced {
            target = forced
            pace = 30
        } else if let sample {
            // La tête a continué de bouger depuis la mesure, qui avait déjà du retard : on la devance de 30 à 50 ms.
            let ahead = min(0.05, max(0.03, now - sample.time + WindowRig.latency))
            var lead = sample.velocity * Float(ahead)
            let far = simd_length(lead)
            if far > 0.02 { lead *= 0.02 / far }
            let measured = current.adjustment.applied(to: sample.eye + lead)
            let seen = current.mount.roomEye(measured: measured, pose: current.pose, quad: window)
            target = current.adjustment.amplified(seen, around: rest, screenNormal: window.normal)
            pace = 30
        } else if let lostAt, now - lostAt < 1.5 {
            // Le visage vient de sortir du champ : la vue reste un instant où elle était, puis revient en face.
            target = eye
        }
        target += window.right * peek.x + Vec3(0, peek.y, 0)
        eye = firstEye ? target : eye + (target - eye) * (1 - exp(-step * pace))
        // Jamais dans la vitre ni derrière.
        let distance = simd_dot(eye - window.center, window.normal)
        if distance < WindowRig.closest { eye += window.normal * (WindowRig.closest - distance) }
        // Ni au ras de la moitié couchée.
        if layout.folded, eye.y < 0.08 { eye.y = 0.08 }

        if let view = OffAxis.view(eye: eye, screen: window, near: 0.02, far: 12) {
            cameraNode.simdTransform = view.cameraTransform
            cameraNode.camera?.projectionTransform = SCNMatrix4(view.projection)
        }
        if let deck = layout.deck, let view = OffAxis.view(eye: eye, screen: deck, near: 0.02, far: 12) {
            deckCameraNode.simdTransform = view.cameraTransform
            deckCameraNode.camera?.projectionTransform = SCNMatrix4(view.projection)
        }
        guard primary else { return }
        // Le voile commence à la vitre et n'éteint le mur du fond que d'un cinquième.
        let glass = simd_length(eye - window.center)
        if abs(glass - fogStart) > 0.004 {
            fogStart = glass
            scene.fogStartDistance = CGFloat(glass)
            scene.fogEndDistance = CGFloat(glass + max(0.05, layout.box.depth) * (layout.folded ? 4 : 5))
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
        return moved < limit && old.folded == new.folded && abs((old.unit ?? 0) - (new.unit ?? 0)) < limit
    }

    /// Où sont les yeux et la vitre en ce moment, dans la pièce. Lisible depuis le fil principal.
    func viewpoint() -> (eye: Vec3, window: ScreenQuad) {
        lock.lock()
        defer { lock.unlock() }
        return (sharedEye, sharedWindow)
    }
}
