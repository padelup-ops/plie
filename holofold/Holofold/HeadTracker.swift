import ARKit
import AVFoundation
import CoreMotion
import UIKit
import Vision
import simd

/// Où est l'œil du spectateur par rapport à la caméra avant ?
///
/// Trois façons de le savoir, de la plus précise à la plus simple :
/// 1. le suivi du visage d'ARKit (capteur de profondeur) : la position des yeux en vrais mètres ;
/// 2. la caméra avant ordinaire : on repère le visage dans l'image, sa place donne la direction et sa taille la distance.
///    C'est elle qui sert quand ARKit ne voit rien, par exemple avec la caméra intérieure de l'iPhone Duo ouvert ;
/// 3. sans caméra du tout (refus), l'inclinaison de l'appareil.
///
/// Dans tous les cas on rend la position de l'œil en mètres, vue par la caméra : x vers la droite, y vers le haut,
/// z = distance. Le haut, c'est le visage qui le donne (voir `upright`) : on ne se fie pas à l'orientation annoncée
/// par l'écran, qui trompe sur l'écran intérieur de l'iPhone Duo. La position mesurée au premier regard sert de point
/// neutre « bien en face » : c'est le zéro, refait d'un toucher (`recenter`).
///
/// Les images de la caméra sont analysées sur l'appareil, puis oubliées : rien n'est enregistré ni envoyé.

/// Le filtre « 1 € » : il lisse beaucoup quand la tête est immobile (plus de tremblement) et presque plus quand
/// elle bouge (pas de retard). C'est le filtre habituel pour ce genre de suivi.
private struct OneEuro {
    var calm: Float
    var lively: Float
    /// À quelle fréquence (en hertz) on suit la vitesse qui sert à anticiper.
    var quick: Float
    private var value: Float?
    private(set) var speed: Float = 0
    /// La vitesse de la valeur lissée, suivie de près : c'est elle qui sert à placer l'œil un peu en avance.
    /// (`speed`, plus lente, ne sert qu'à régler le filtre.)
    private(set) var pace: Float = 0

    init(calm: Float, lively: Float, quick: Float = 3) {
        self.calm = calm
        self.lively = lively
        self.quick = quick
    }

    mutating func reset() {
        value = nil
        speed = 0
        pace = 0
    }

    private static func blend(_ cutoff: Float, _ dt: Float) -> Float {
        1 / (1 + 1 / (2 * Float.pi * cutoff * dt))
    }

    mutating func step(_ x: Float, dt: Float) -> Float {
        guard let last = value, dt > 0 else {
            value = x
            return x
        }
        speed += ((x - last) / dt - speed) * OneEuro.blend(1, dt)
        let out = last + (x - last) * OneEuro.blend(calm + lively * abs(speed), dt)
        pace += ((out - last) / dt - pace) * OneEuro.blend(quick, dt)
        value = out
        return out
    }
}

final class HeadTracker: NSObject, ARSessionDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum Mode { case none, face, camera, tilt }

    /// Une mesure de l'œil, déjà lissée et un rien en avance sur le temps.
    struct Sample {
        /// Dans le repère de la caméra, en mètres : vers la droite, vers le haut, distance.
        var camera: SIMD3<Float>
        /// L'écart au point neutre « bien en face », vers la droite et vers le haut.
        var offset: SIMD2<Float>
        /// Faux quand on n'a que l'inclinaison de l'appareil : la distance n'est pas connue.
        var hasDistance: Bool
    }

    /// Appelé sur le fil principal. `nil` : le visage n'est plus vu depuis un moment, on revient à la place par défaut.
    var onEye: ((Sample?) -> Void)?
    var onMode: ((Mode) -> Void)?
    /// Le visage est-il vu ? Appelé sur le fil principal quand ça change.
    var onSeen: ((Bool) -> Void)?
    /// L'œil suivi : 0 le milieu des deux, 1 le gauche, 2 le droit. L'illusion est la plus forte avec un seul œil.
    var dominant = 0
    /// De 0 (vif) à 1 (très calme).
    var smoothing: Float = 0.5 {
        didSet { if oldValue != smoothing { retune() } }
    }
    /// Personne devant l'écran depuis longtemps : on ne regarde plus qu'une image de temps en temps.
    var idle = false
    var orientation: UIInterfaceOrientation = .portrait {
        didSet {
            guard oldValue != orientation else { return }
            recenter()
        }
    }

    /// Comment lire la mesure pour cet écran : quel axe mesuré va vers la droite, et dans quel sens.
    /// Sur un appareil ordinaire, il n'y a rien à tourner. Sur l'écran intérieur de l'iPhone Duo, l'orientation
    /// annoncée ne dit pas comment la caméra est posée : si la vue part du mauvais côté, on l'inverse dans les réglages.
    struct Mapping: Equatable {
        var swapped = false
        var signX: Float = 1
        var signY: Float = 1

        func apply(_ v: SIMD2<Float>) -> SIMD2<Float> {
            swapped ? SIMD2<Float>(v.y * signX, v.x * signY) : SIMD2<Float>(v.x * signX, v.y * signY)
        }
    }

    var mapping = Mapping() {
        didSet { if oldValue != mapping { recenter() } }
    }
    /// Vrai : on n'essaie pas ARKit, on prend tout de suite la caméra ordinaire.
    var prefersCamera = false
    /// Cet appareil sait-il suivre un visage en 3D ?
    static var hasDepthTracking: Bool { ARFaceTrackingConfiguration.isSupported }

    private(set) var mode: Mode = .none
    private let session = ARSession()
    private let motion = CMMotionManager()
    private var running = false

    private var neutral: SIMD2<Float>?
    private var samples: [SIMD2<Float>] = []
    private var lastSeen: TimeInterval = 0
    private var seen = false
    private var filterX = OneEuro(calm: 2.5, lively: 40)
    private var filterY = OneEuro(calm: 2.5, lively: 40)
    private var filterZ = OneEuro(calm: 0.8, lively: 6)
    private var lastStamp: TimeInterval = 0
    private var base: (calm: Float, lively: Float, quick: Float) = (2.5, 40, 3.5)
    private var skipped = 0
    /// Vrai quand la vue a été remise en face faute de visage.
    private var parked = true
    private var level: SIMD2<Float>?
    private var watchdog: Timer?

    // La caméra ordinaire
    private let capture = AVCaptureSession()
    private let captureQueue = DispatchQueue(label: "holofold.head.camera")
    private let output = AVCaptureVideoDataOutput()
    private let faceRequest = VNDetectFaceLandmarksRequest()
    /// Vers où pointe le haut du visage dans l'image de la caméra : 0 vers le haut, 1 vers la droite, 2 vers le bas,
    /// 3 vers la gauche. C'est ce qui dit comment l'appareil est tenu.
    private var quarter = 0

    /// iPhone Duo à moitié plié, posé comme un petit ordinateur portable : la caméra est sur la moitié couchée sur la
    /// table et voit le visage par en dessous.
    var fromBelow = false {
        didSet { if oldValue != fromBelow { recenter() } }
    }
    private var configured = false
    /// La focale, en « grands côtés d'image » : 0,5 / tan(champ / 2).
    private var focal: Float = 0.87

    func start() {
        guard !running else { return }
        running = true
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            startCameraTracking()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, self.running, self.mode == .none else { return }
                    if granted { self.startCameraTracking() } else { self.startTilt() }
                }
            }
        default:
            startTilt()
        }
    }

    func stop() {
        guard running else { return }
        running = false
        watchdog?.invalidate()
        watchdog = nil
        if mode == .face { session.pause() }
        captureQueue.async { if self.capture.isRunning { self.capture.stopRunning() } }
        if motion.isDeviceMotionActive { motion.stopDeviceMotionUpdates() }
        set(.none)
        report(false)
        onEye?(nil)
    }

    /// La position actuelle de la tête redevient « bien en face ».
    func recenter() {
        neutral = nil
        samples.removeAll()
        level = nil
        filterX.reset()
        filterY.reset()
        filterZ.reset()
    }

    /// La caméra ordinaire tremble plus que le capteur 3D : on règle le filtre en conséquence.
    private func tune(calm: Float, lively: Float, quick: Float) {
        base = (calm, lively, quick)
        retune()
    }

    /// Le réglage « lissage » : au milieu, les valeurs mises au point sur de vrais appareils ; aux bouts, deux fois
    /// plus vif ou deux fois plus calme.
    private func retune() {
        let k = pow(4, 0.5 - max(0, min(1, smoothing)))
        filterX = OneEuro(calm: base.calm * k, lively: base.lively * k, quick: base.quick)
        filterY = OneEuro(calm: base.calm * k, lively: base.lively * k, quick: base.quick)
        filterZ = OneEuro(calm: base.calm * k * 0.3, lively: base.lively * k * 0.15)
    }

    private func set(_ m: Mode) {
        guard m != mode else { return }
        mode = m
        onMode?(m)
    }

    private func report(_ nowSeen: Bool) {
        guard nowSeen != seen else { return }
        seen = nowSeen
        onSeen?(nowSeen)
    }

    /// Une mesure de l'œil, d'où qu'elle vienne, prise à l'instant `stamp` (l'horloge de l'appareil).
    /// `nil` : pas de visage dans cette image.
    private func feed(_ raw: SIMD3<Float>?, at stamp: TimeInterval) {
        let now = CACurrentMediaTime()
        guard let raw else {
            // Le visage sort du champ de la caméra, typiquement quand on se penche loin sur le côté.
            // La vue ne revient pas au centre : elle reste où elle était, comme si la tête s'était arrêtée là.
            // Ce n'est qu'au bout de quelques secondes sans personne qu'elle se remet doucement à sa place.
            let gone = now - lastSeen
            if seen, gone > 0.6 {
                report(false)
                filterX.reset()
                filterY.reset()
                filterZ.reset()
            }
            if !parked, gone > 6 {
                parked = true
                onEye?(nil)
            }
            return
        }
        parked = false
        let dt = Float(min(0.1, max(0.004, stamp - lastStamp)))
        lastStamp = stamp
        lastSeen = now
        let turned = mapping.apply(SIMD2<Float>(raw.x, raw.y))
        var head = SIMD3<Float>(filterX.step(turned.x, dt: dt), filterY.step(turned.y, dt: dt), filterZ.step(raw.z, dt: dt))
        // L'avance : l'image de la caméra a déjà quelques centièmes de seconde quand elle arrive ici, et l'écran en
        // mettra encore un à s'allumer. On place l'œil là où il sera à ce moment-là (position + vitesse × retard).
        // C'est ce qui fait qu'un objet a l'air posé là, au lieu de flotter derrière les mouvements de la tête.
        let late = now - stamp
        let lead = Float(late > 0 && late < 0.2 ? min(0.05, max(0.02, late + 0.012)) : 0.03)
        head.x += max(-0.02, min(0.02, HeadTracker.eased(filterX.pace) * lead))
        head.y += max(-0.02, min(0.02, HeadTracker.eased(filterY.pace) * lead))
        report(true)
        guard let zero = neutral else {
            samples.append(SIMD2<Float>(head.x, head.y))
            if samples.count >= 10 {
                neutral = samples.reduce(SIMD2<Float>(0, 0), +) / Float(samples.count)
                samples.removeAll()
            }
            onEye?(Sample(camera: head, offset: SIMD2<Float>(0, 0), hasDistance: true))
            return
        }
        onEye?(Sample(camera: head, offset: SIMD2<Float>(head.x - zero.x, head.y - zero.y), hasDistance: true))
    }

    /// Tête immobile, la vitesse mesurée n'est que du bruit : en dessous d'un centimètre par seconde on n'anticipe
    /// rien, et l'avance arrive progressivement jusqu'à quatre centimètres par seconde.
    private static func eased(_ v: Float) -> Float {
        let k = max(0, min(1, (abs(v) - 0.01) / 0.03))
        return v * k * k * (3 - 2 * k)
    }

    /// Remet d'aplomb une position mesurée dans l'image de la caméra, et la donne dans le repère de l'écran.
    ///
    /// Le spectateur tient l'écran droit devant son visage : la direction « menton vers front » est donc le haut de l'écran.
    /// On tourne la mesure d'autant de quarts de tour qu'il faut, sans rien demander à l'orientation de l'interface.
    /// Reste le sens gauche-droite : la caméra regarde le spectateur, ce qui est à sa droite à elle est à gauche de l'écran.
    private func upright(_ p: SIMD2<Float>, faceUp: SIMD2<Float>) -> SIMD2<Float> {
        let length = simd_length(faceUp)
        if length > 0.0001 {
            let u = faceUp / length
            let now = abs(u.y) >= abs(u.x) ? (u.y > 0 ? 0 : 2) : (u.x > 0 ? 1 : 3)
            // On ne change de quart de tour que si c'est net : une tête penchée ne doit pas faire basculer la vue.
            let along: Float
            switch quarter {
            case 0: along = u.y
            case 1: along = u.x
            case 2: along = -u.y
            default: along = -u.x
            }
            // Vue d'en dessous (écran à moitié plié), une tête qui se redresse ne doit pas faire croire à un demi-tour.
            let flip = fromBelow && now == (quarter + 2) % 4
            if now != quarter, along < 0.45, !flip { quarter = now }
        }
        let turned: SIMD2<Float>
        switch quarter {
        case 0: turned = p
        case 1: turned = SIMD2<Float>(-p.y, p.x)
        case 2: turned = SIMD2<Float>(-p.x, -p.y)
        default: turned = SIMD2<Float>(p.y, -p.x)
        }
        return SIMD2<Float>(-turned.x, turned.y)
    }

    private func startCameraTracking() {
        if ARFaceTrackingConfiguration.isSupported, !prefersCamera { startFace() } else { startCamera() }
    }

    // MARK: 1. Le visage en 3D (ARKit)

    private func startFace() {
        let config = ARFaceTrackingConfiguration()
        config.isLightEstimationEnabled = false
        session.delegate = self
        tune(calm: 2.5, lively: 40, quick: 3.5)
        recenter()
        session.run(config, options: [.resetTracking, .removeExistingAnchors])
        set(.face)
        // Si ARKit n'a toujours vu personne au bout de quelques secondes, on passe à la caméra ordinaire.
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 3.5, repeats: false) { [weak self] _ in
            guard let self, self.running, self.mode == .face, !self.seen else { return }
            self.session.pause()
            self.startCamera()
        }
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard running, mode == .face else { return }
        guard let face = frame.anchors.lazy.compactMap({ $0 as? ARFaceAnchor }).first(where: { $0.isTracked }) else {
            feed(nil, at: frame.timestamp)
            return
        }
        // Le visage dans le repère de la caméra elle-même, sans se fier à l'orientation annoncée par l'écran
        // (l'écran intérieur de l'iPhone Duo en annonce une qui ne correspond pas à sa caméra).
        let local = simd_inverse(frame.camera.transform) * face.transform
        // L'œil suivi (ou le milieu des deux), et la direction « menton vers front ».
        let left = face.leftEyeTransform.columns.3, right = face.rightEyeTransform.columns.3
        let mid = dominant == 1 ? left : (dominant == 2 ? right : (left + right) * 0.5)
        let eyes = local * SIMD4<Float>(mid.x, mid.y, mid.z, 1)
        let up = SIMD2<Float>(local.columns.1.x, local.columns.1.y)
        let distance = abs(eyes.z)
        guard distance > 0.1, distance < 1.5 else { return }
        let seen = upright(SIMD2<Float>(eyes.x, eyes.y), faceUp: up)
        feed(SIMD3<Float>(seen.x, seen.y, distance), at: frame.timestamp)
    }

    func session(_ session: ARSession, didFailWithError error: Error) {
        guard running, mode == .face else { return }
        session.pause()
        startCamera()
    }

    // MARK: 2. Le visage dans l'image (caméra avant ordinaire)

    private func startCamera() {
        watchdog?.invalidate()
        watchdog = nil
        tune(calm: 1.2, lively: 22, quick: 2)
        recenter()
        set(.camera)
        captureQueue.async {
            if !self.configured { self.configured = self.configureCapture() }
            guard self.configured else {
                DispatchQueue.main.async { if self.running, self.mode == .camera { self.startTilt() } }
                return
            }
            self.keepRaw()
            if !self.capture.isRunning { self.capture.startRunning() }
        }
    }

    /// Sur la file de la caméra.
    private func configureCapture() -> Bool {
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: camera) else { return false }
        capture.beginConfiguration()
        defer { capture.commitConfiguration() }
        if capture.canSetSessionPreset(.vga640x480) { capture.sessionPreset = .vga640x480 }
        guard capture.canAddInput(input) else { return false }
        capture.addInput(input)
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: captureQueue)
        guard capture.canAddOutput(output) else { return false }
        capture.addOutput(output)
        let field = camera.activeFormat.videoFieldOfView
        if field > 20, field < 150 { focal = 0.5 / tan(field * .pi / 360) }
        return true
    }

    /// L'image est prise telle que le capteur la voit : ni tournée, ni retournée. C'est le visage qui dira où est le haut.
    /// Sur la file de la caméra.
    private func keepRaw() {
        guard let connection = output.connection(with: .video), connection.isVideoMirroringSupported else { return }
        connection.automaticallyAdjustsVideoMirroring = false
        connection.isVideoMirrored = false
    }

    private static func middle(_ points: [CGPoint]) -> SIMD2<Float>? {
        guard !points.isEmpty else { return nil }
        var sum = SIMD2<Float>(0, 0)
        for p in points { sum += SIMD2<Float>(Float(p.x), Float(p.y)) }
        return sum / Float(points.count)
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        if idle {
            // En veille : une image sur quinze suffit pour voir quelqu'un revenir.
            skipped += 1
            if skipped < 15 { return }
        }
        skipped = 0
        let stamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        let choice = dominant
        try? VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .up, options: [:]).perform([faceRequest])
        let size = CGSize(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
        let focalPixels = focal * Float(max(size.width, size.height))
        var found: (at: SIMD3<Float>, up: SIMD2<Float>)?
        // Le plus grand visage de l'image : celui du spectateur. On y repère les deux yeux et la bouche.
        if let face = (faceRequest.results ?? []).max(by: { $0.boundingBox.width < $1.boundingBox.width }),
           let marks = face.landmarks,
           let left = HeadTracker.middle(marks.leftEye?.pointsInImage(imageSize: size) ?? []),
           let right = HeadTracker.middle(marks.rightEye?.pointsInImage(imageSize: size) ?? []),
           let mouth = HeadTracker.middle(marks.outerLips?.pointsInImage(imageSize: size) ?? []) {
            let eyes = choice == 1 ? left : (choice == 2 ? right : (left + right) / 2)
            let apart = simd_distance(left, right)
            if apart > 6 {
                // Les yeux sont écartés de 6,3 cm en moyenne : leur écart dans l'image donne la distance.
                let distance = max(0.15, min(1.4, focalPixels * 0.063 / apart))
                let centre = SIMD2<Float>(Float(size.width), Float(size.height)) / 2
                let at = (eyes - centre) / focalPixels * distance
                found = (SIMD3<Float>(at.x, at.y, distance), (left + right) / 2 - mouth)
            }
        }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.running, self.mode == .camera else { return }
            guard let found else {
                self.feed(nil, at: stamp)
                return
            }
            let seen = self.upright(SIMD2<Float>(found.at.x, found.at.y), faceUp: found.up)
            self.feed(SIMD3<Float>(seen.x, seen.y, found.at.z), at: stamp)
        }
    }

    // MARK: 3. L'inclinaison (sans caméra)

    private func startTilt() {
        guard motion.isDeviceMotionAvailable else {
            set(.none)
            onEye?(nil)
            return
        }
        level = nil
        motion.deviceMotionUpdateInterval = 1.0 / 60
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, self.running, let g = data?.gravity else { return }
            // La gravité dans le repère de l'appareil, ramenée au repère de l'interface.
            let x = Float(g.x), y = Float(g.y)
            let now: SIMD2<Float>
            switch self.orientation {
            case .landscapeRight: now = SIMD2<Float>(-y, x)
            case .landscapeLeft: now = SIMD2<Float>(y, -x)
            case .portraitUpsideDown: now = SIMD2<Float>(-x, -y)
            default: now = SIMD2<Float>(x, y)
            }
            // La référence suit lentement la posture : on penche pour jeter un œil, puis la vue se recentre.
            var zero = self.level ?? now
            zero += (now - zero) * 0.006
            self.level = zero
            let lean = now - zero
            // Pencher le bord droit vers le bas revient à regarder l'écran depuis la gauche.
            let shift = SIMD2<Float>(-lean.x * 0.42, -lean.y * 0.42)
            self.onEye?(Sample(camera: SIMD3<Float>(shift.x, shift.y, 0), offset: shift, hasDistance: false))
        }
        set(.tilt)
    }
}
