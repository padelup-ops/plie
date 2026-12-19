import SceneKit
import UIKit
import simd

// MARK: - Le moteur de relief
//
// SpatialDepthEngine relie les modules entre eux. À chaque image :
//   1. il lit la dernière position des yeux (`EyeSampleSource` : le suivi du visage, ou une source simulée) ;
//   2. `DynamicPerspectiveEngine` la ramène dans le monde de la scène, la lisse et la borne ;
//   3. `SceneManager` met la scène à jour (elle ne dépend pas du spectateur) ;
//   4. `StereoRenderingEngine` en tire les caméras : la vue unique, et les deux vues gauche et droite ;
//   5. chaque caméra SceneKit reçoit sa place et sa projection hors axe.
// Le dessin lui-même est fait par SceneKit : directement à l'écran pour la vue unique, ou dans deux images
// séparées que `SpatialDepthRenderer` remet ensuite à la sortie choisie.

final class SpatialDepthEngine: NSObject, SCNSceneRendererDelegate {
    let scenes: SceneManager
    let monitor = PerformanceMonitor()
    var scene: SCNScene { scenes.scene }

    /// La vue unique : le mur (ou l'écran entier) et, sur l'iPhone Duo plié, le sol.
    let wallCamera: SCNNode
    let floorCamera: SCNNode
    /// LeftEyeCamera et RightEyeCamera, chacune en deux exemplaires pour les deux moitiés d'un écran plié.
    let leftWallCamera: SCNNode
    let leftFloorCamera: SCNNode
    let rightWallCamera: SCNNode
    let rightFloorCamera: SCNNode

    /// D'où viennent les positions des yeux. Le moteur ne connaît que ce protocole, jamais la caméra.
    weak var eyeSource: EyeSampleSource?

    private let lock = NSLock()

    // Tout ce qui suit est lu et écrit sous le verrou : l'interface écrit, les fils de dessin lisent.
    private var layout = Layout()
    private var tuning = Tuning()
    private var controls = DepthControls()
    private var look = StageLook()
    private var settings = PerspectiveSettings()
    private var mount = SIMD2<Float>(0, 0)
    private var lensOnWall: Bool?
    private var relay: CameraRelay?
    private var calmUntil: TimeInterval = 0
    private var pad = false
    private var stereo = false
    private var viewpoint: Viewpoint?
    private var pending: (Exhibit, Exhibit)?
    private var push: Float = 0
    private var nudge: Float = 0

    // L'état des fils de dessin.
    private var perspective = DynamicPerspectiveEngine()
    private var lift: Float = .pi / 2
    private var stamp: TimeInterval = 0
    private var start: TimeInterval = 0
    private var frame: SpatialFrame?

    override init() {
        let manager = SceneManager()
        scenes = manager
        wallCamera = manager.makeCamera(named: "MonoCamera.wall")
        floorCamera = manager.makeCamera(named: "MonoCamera.floor")
        leftWallCamera = manager.makeCamera(named: "LeftEyeCamera.wall")
        leftFloorCamera = manager.makeCamera(named: "LeftEyeCamera.floor")
        rightWallCamera = manager.makeCamera(named: "RightEyeCamera.wall")
        rightFloorCamera = manager.makeCamera(named: "RightEyeCamera.floor")
        super.init()
    }

    // MARK: Ce que l'interface règle

    /// Les écrans. `mount` : la position nominale de l'objectif par rapport au centre de l'écran.
    /// `relay` : sur un appareil à moitié plié, l'objectif est sur l'autre moitié que celle qui montre la scène.
    /// `cameraOnWall` : dans le coin, l'objectif est-il sur la moitié relevée ? `nil` : le réglage du spectateur.
    func set(layout new: Layout, mount newMount: SIMD2<Float>, pad isPad: Bool, relay newRelay: CameraRelay? = nil,
             cameraOnWall: Bool? = nil) {
        lock.lock()
        layout = new
        mount = newMount
        pad = isPad
        relay = newRelay
        lensOnWall = cameraOnWall
        refresh()
        lock.unlock()
    }

    /// Pendant `seconds` secondes, la vue rejoint sa place en douceur au lieu d'y sauter : à appeler quand les
    /// écrans changent (appareil ouvert, plié, fermé), pour qu'il n'y ait pas de saut de perspective.
    func soften(for seconds: TimeInterval) {
        lock.lock()
        calmUntil = CACurrentMediaTime() + seconds
        lock.unlock()
    }

    func set(tuning new: Tuning) {
        lock.lock()
        tuning = new
        refresh()
        lock.unlock()
    }

    /// Vrai : les deux caméras gauche et droite sont calculées à chaque image.
    func set(stereo new: Bool) {
        lock.lock()
        stereo = new
        lock.unlock()
        monitor.reset()
    }

    func set(viewpoint new: Viewpoint?) {
        lock.lock()
        viewpoint = new
        lock.unlock()
    }

    /// Change l'objet exposé. Les deux exemplaires (le vrai et son reflet) sont déjà construits.
    func show(_ object: Exhibit, reflection twin: Exhibit) {
        lock.lock()
        pending = (object, twin)
        lock.unlock()
    }

    /// Pour les captures d'écran : l'objet exposé est montré tel qu'il est `clock` secondes après son arrivée, et
    /// ne bouge plus. `nil` : le temps passe normalement.
    func set(clock: Float?) {
        lock.lock()
        scenes.clock = clock
        lock.unlock()
    }

    /// Pour les captures d'écran : l'objet exposé est tourné de `heading` radians et n'en bouge plus.
    func set(heading: Float?) {
        lock.lock()
        scenes.heading = heading
        lock.unlock()
    }

    /// Appelle l'objet sur le plateau (il est révélé de bas en haut, dans des faisceaux de lumière), ou le
    /// renvoie : il ne reste alors que l'anneau, qui attend.
    func summon(_ on: Bool) {
        lock.lock()
        scenes.summoned = on
        lock.unlock()
    }

    /// Pour les captures d'écran : l'apparition est figée à ce point de sa course, de 0 à 1. `nil` : elle suit son
    /// cours.
    func set(rise: Float?) {
        lock.lock()
        scenes.frozenRise = rise
        lock.unlock()
    }

    /// Un coup de doigt fait tourner l'objet sur lui-même.
    func turn(by angle: Float) {
        lock.lock()
        push += angle
        lock.unlock()
    }

    /// L'objet tourne de cet angle, en radians, tout de suite et sans élan : le doigt le tient.
    func rotate(by angle: Float) {
        guard angle.isFinite else { return }
        lock.lock()
        nudge += angle
        lock.unlock()
    }

    /// Le point autour duquel on regarde l'objet, dans le monde.
    var pivot: SIMD3<Float> {
        lock.lock()
        defer { lock.unlock() }
        return scenes.pivot
    }

    /// La dernière image calculée, pour le diagnostic.
    func lastFrame() -> SpatialFrame? {
        lock.lock()
        defer { lock.unlock() }
        return frame
    }

    /// Sous le verrou : les réglages traduits pour chaque module.
    private func refresh() {
        controls = DepthControls(tuning: tuning)
        look = StageLook(zoom: tuning.cornerZoom, autoSpin: tuning.autoSpin)
        settings = PerspectiveSettings(enabled: tuning.dynamic, sensitivity: controls.perspectiveSensitivity,
                                       tiltTrim: tuning.tiltTrim, cameraOnWall: lensOnWall ?? tuning.cameraOnWall,
                                       dominant: tuning.eye, anchored: tuning.anchored,
                                       interocular: max(0.05, min(0.075, tuning.ipd)),
                                       viewDistance: controls.virtualCameraDistance * (pad ? 1.25 : 1), mount: mount)
        settings.relay = relay
    }

    // MARK: À chaque image

    func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        guard let node = renderer.pointOfView else { return }
        if node === wallCamera || node === floorCamera {
            // En rendu en deux images, c'est `prepare` qui mène : une vue unique qui dessinerait encore ne doit
            // pas faire avancer la scène entre l'image de l'œil gauche et celle de l'œil droit.
            lock.lock()
            let paired = stereo
            lock.unlock()
            if paired { return }
        }
        let now = solve(time)
        guard let view = view(for: node, in: now) else { return }
        place(node, view)
        if node === wallCamera { monitor.frame(at: CACurrentMediaTime()) }
    }

    /// Pour le rendu en deux images : calcule l'image qui commence à `time` et place toutes les caméras.
    func prepare(at time: TimeInterval) -> SpatialFrame {
        let now = solve(time)
        place(leftWallCamera, now.left.wall)
        place(rightWallCamera, now.right.wall)
        if let view = now.left.floor { place(leftFloorCamera, view) }
        if let view = now.right.floor { place(rightFloorCamera, view) }
        return now
    }

    private func place(_ node: SCNNode, _ view: EyeView) {
        node.simdTransform = view.transform
        node.camera?.projectionTransform = SCNMatrix4(view.projection)
    }

    private func view(for node: SCNNode, in now: SpatialFrame) -> EyeView? {
        if node === wallCamera { return now.mono.wall }
        if node === floorCamera { return now.mono.floor }
        if node === leftWallCamera { return now.left.wall }
        if node === rightWallCamera { return now.right.wall }
        if node === leftFloorCamera { return now.left.floor }
        if node === rightFloorCamera { return now.right.floor }
        return nil
    }

    /// Les caméras pour l'image qui commence à `time`. Plusieurs vues demandent la même image à quelques millièmes
    /// de seconde d'écart (les deux moitiés de l'écran, les deux yeux) : le calcul n'est fait qu'une fois, elles
    /// reçoivent toutes les mêmes yeux et la même scène.
    private func solve(_ time: TimeInterval) -> SpatialFrame {
        lock.lock()
        defer { lock.unlock() }
        if let frame, abs(time - stamp) < 0.004 { return frame }
        let dt = Float(min(0.1, max(0.001, time - stamp)))
        stamp = time
        if start == 0 { start = time }
        let t = Float(time - start)

        // 1. La charnière. Son angle arrive par à-coups : on le suit en douceur, sinon l'objet tressaute.
        if layout.corner {
            lift += (layout.lift - lift) * (1 - exp(-dt * 14))
        } else {
            lift = .pi / 2
        }

        // 2. La scène (la pièce est refaite au demi-degré près).
        var shown = layout
        shown.lift = (lift * 360 / Float.pi).rounded() * Float.pi / 360
        scenes.update(layout: shown, roomDepth: tuning.roomDepth, frame: tuning.frame, controls: controls, look: look,
                      pending: pending, push: push, nudge: nudge, dt: dt, t: t)
        pending = nil
        push = 0
        nudge = 0

        // 3. Les yeux : la dernière mesure, quelle que soit la source, ramenée dans le monde de la scène.
        let pivot = scenes.pivot
        let clock = CACurrentMediaTime()
        let seen = perspective.step(layout: layout, lift: lift, pivot: pivot, settings: settings, viewpoint: viewpoint,
                                    sample: eyeSource?.currentSample(), now: clock, dt: dt, calm: clock < calmUntil)

        // 4. Les caméras.
        let result = StereoRenderingEngine.frame(layout: layout, lift: lift, perspective: seen, controls: controls,
                                                 stereo: stereo, depths: scenes.depths(layout: layout, roomDepth: tuning.roomDepth),
                                                 pivot: pivot)
        scenes.fog(eye: seen.eyes.center, roomDepth: tuning.roomDepth)
        // Le robot regarde le spectateur : il lui faut l'œil suivi, dans le monde de la scène.
        ViewerEye.shared.set(seen.tracked && seen.source != .tilt ? seen.eyes.center : nil)
        // Les monuments dorés changent avec le point de vue (sans effet tant qu'ils ne sont pas exposés).
        if seen.tracked, let view = Monuments.viewMorph(eye: seen.eyes.center, pivot: pivot) {
            Monuments.morph.look(view)
        }
        frame = result
        return result
    }
}
