#if os(iOS)
import ARKit
import AVFoundation
import ImageIO
import Projection
import UIKit
import Vision
import simd

/// Où sont les yeux de la personne qui regarde l'écran ?
///
/// Deux façons de le savoir :
/// 1. le suivi du visage d'ARKit (caméra TrueDepth) : la position des yeux en vrais mètres ;
/// 2. la caméra avant ordinaire avec Vision : on repère les yeux dans l'image, leur place donne la direction et leur
///    écart la distance (voir `EyeEstimator`). C'est le repli quand il n'y a pas de TrueDepth ou qu'ARKit ne voit rien,
///    par exemple avec la caméra intérieure de l'iPhone Duo ouvert.
///
/// Tout se passe sur l'appareil : les images sont analysées à la volée, jamais enregistrées, jamais envoyées.
/// La seule chose qui sort d'ici est un point : le milieu des deux yeux, en mètres, dans le repère de la caméra
/// remis d'aplomb (x vers la droite du spectateur, y vers le haut du visage, z la distance).
public final class HeadTracker: NSObject, ARSessionDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    public enum Source: Sendable { case none, depth, camera }
    public enum Failure: Sendable { case denied, unavailable }

    /// Une mesure filtrée.
    public struct Sample: Sendable {
        public let eye: Vec3
        /// La vitesse de la tête, en mètres par seconde : sert à prévoir sa place à l'image suivante.
        public let velocity: Vec3
        public let time: TimeInterval
    }

    /// Appelé sur le fil principal à chaque mesure. `nil` : le visage n'est plus vu.
    public var onSample: ((Sample?) -> Void)?
    public var onSource: ((Source) -> Void)?
    public var onFailure: ((Failure) -> Void)?

    /// Vrai : on n'essaie pas ARKit, on prend tout de suite la caméra ordinaire.
    public var prefersCamera = false
    /// Voir `FaceUpright.seenFromBelow`.
    public var seenFromBelow = false {
        didSet { upright.seenFromBelow = seenFromBelow }
    }
    /// L'étalon de distance de la caméra ordinaire.
    public var estimator = EyeEstimator()
    /// L'œil suivi (voir `TrackedEye`).
    public var trackedEye = TrackedEye.both
    /// Le lissage, de 0 (vif) à 1 (très calme).
    public var smoothing: Float = 0.5 {
        didSet { if smoothing != oldValue { filter = base.tuned(smoothing: smoothing) } }
    }
    /// En veille : personne n'est en vue depuis un moment. Le capteur de profondeur est éteint et la caméra ordinaire
    /// ne regarde plus qu'une image de temps en temps, juste assez pour voir revenir quelqu'un.
    public var idle = false {
        didSet {
            guard idle != oldValue else { return }
            noteLock.lock()
            dozing = idle
            noteLock.unlock()
            if isRunning { applyIdle() }
        }
    }

    public private(set) var source: Source = .none
    public private(set) var isRunning = false
    public static var hasDepthCamera: Bool { ARFaceTrackingConfiguration.isSupported }

    private let session = ARSession()
    private var watchdog: Timer?
    private var filter = EyeFilter.depthSensor
    /// Le filtre de la source en cours, avant le réglage de l'utilisateur.
    private var base = EyeFilter.depthSensor
    /// La veille a éteint le capteur de profondeur : on y reviendra.
    private var depthAsleep = false
    private var dozing = false
    private var skipped = 0
    private var upright = FaceUpright()
    private var lastFeed: TimeInterval = 0
    private var lastSeen: TimeInterval = 0
    private var faceVisible = false

    private let capture = AVCaptureSession()
    private let captureQueue = DispatchQueue(label: "foldview.head.camera")
    private let sessionQueue = DispatchQueue(label: "foldview.head.session")
    private let output = AVCaptureVideoDataOutput()
    private let faceRequest = VNDetectFaceLandmarksRequest()
    private var configured = false
    /// La focale, en fraction du grand côté de l'image.
    private var focal: Float = 0.87
    /// Les derniers yeux vus par la caméra ordinaire (pixels) et la focale : pour « Je suis à 55 cm ».
    private var lastEyes: (left: Vec2, right: Vec2, focalPixels: Float)?

    // La file de la caméra (les images) et celle de la session (les branchements)
    /// Les caméras qui regardent du côté de l'écran. Un appareil pliable en a plusieurs : on ne sait pas d'avance
    /// laquelle est devant l'utilisateur, on les essaie donc tour à tour tant qu'aucun visage n'est vu.
    private var cameras: [AVCaptureDevice] = []
    private var cameraIndex = 0
    private var input: AVCaptureDeviceInput?
    /// Dans quel sens on présente l'image à Vision. Un visage couché ou à l'envers lui échappe : sans visage, on
    /// essaie les trois autres sens.
    private static let scans: [CGImagePropertyOrientation] = [.up, .right, .down, .left]
    private var scan = 0
    /// Un visage a déjà été vu dans ce sens : on y reste plus longtemps avant d'en essayer un autre.
    private var scanWorked = false
    /// Les images de suite sans visage, dans ce sens et avec cette caméra.
    private var missesInScan = 0
    private var missesOnCamera = 0
    /// Le nombre de caméras essayées de suite sans succès.
    private var fruitless = 0
    private var switching = false
    /// Ce que le suivi est en train de faire, pour la page de diagnostic. Écrit sur la file de la caméra.
    private let noteLock = NSLock()
    private var note = ""

    /// Une ligne qui dit d'où vient la mesure (caméra, sens de l'image, visage). Pour le diagnostic.
    public var diagnostics: String {
        noteLock.lock()
        defer { noteLock.unlock() }
        switch source {
        case .none: return "aucune source"
        case .depth: return "ARKit, quart \(upright.quarter)"
        case .camera: return note + ", quart \(upright.quarter)"
        }
    }

    public override init() {
        super.init()
    }

    // MARK: Marche, arrêt

    public func start() {
        guard !isRunning else { return }
        isRunning = true
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            begin()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                DispatchQueue.main.async {
                    guard let self, self.isRunning, self.source == .none else { return }
                    if granted { self.begin() } else { self.fail(.denied) }
                }
            }
        default:
            fail(.denied)
        }
    }

    public func stop() {
        guard isRunning else { return }
        isRunning = false
        watchdog?.invalidate()
        watchdog = nil
        if source == .depth { session.pause() }
        sessionQueue.async { [capture] in if capture.isRunning { capture.stopRunning() } }
        depthAsleep = false
        set(.none)
        faceVisible = false
        onSample?(nil)
    }

    /// L'utilisateur est à 55 cm de l'écran : la caméra ordinaire s'étalonne sur lui. Sans effet avec le TrueDepth,
    /// qui mesure déjà en vrais mètres. Rend faux si aucun visage n'est vu.
    @discardableResult
    public func calibrateReferenceDistance() -> Bool {
        guard source == .camera, faceVisible, let eyes = lastEyes else { return false }
        estimator.calibrate(leftEye: eyes.left, rightEye: eyes.right, focalPixels: eyes.focalPixels)
        return true
    }

    private func begin() {
        if ARFaceTrackingConfiguration.isSupported, !prefersCamera, !idle { startDepth() } else { startCamera() }
    }

    /// Entre en veille ou en sort (voir `idle`).
    private func applyIdle() {
        if idle {
            guard source == .depth else { return }
            session.pause()
            depthAsleep = true
            forget()
            startCamera()
        } else if depthAsleep {
            depthAsleep = false
            guard source == .camera, ARFaceTrackingConfiguration.isSupported, !prefersCamera else { return }
            sessionQueue.async { [capture] in if capture.isRunning { capture.stopRunning() } }
            forget()
            startDepth()
        }
    }

    /// On change de source : la dernière mesure ne vaut plus rien.
    private func forget() {
        filter.reset()
        guard faceVisible else { return }
        faceVisible = false
        onSample?(nil)
    }

    private func fail(_ failure: Failure) {
        isRunning = false
        set(.none)
        onFailure?(failure)
        onSample?(nil)
    }

    private func set(_ new: Source) {
        guard new != source else { return }
        source = new
        onSource?(new)
    }

    /// Une mesure dans le repère de la caméra remis d'aplomb, d'où qu'elle vienne. `nil` : pas de visage dans cette image.
    private func feed(_ raw: Vec3?) {
        let now = CACurrentMediaTime()
        guard let raw else {
            // Le visage sort du champ, typiquement quand on se penche loin sur le côté : on attend un peu avant de
            // le déclarer perdu, pour que la vue ne saute pas à la moindre image ratée.
            if faceVisible, now - lastSeen > 0.6 {
                faceVisible = false
                filter.reset()
                onSample?(nil)
            }
            return
        }
        let dt = Float(min(0.1, max(0.004, now - lastFeed)))
        lastFeed = now
        lastSeen = now
        faceVisible = true
        let eye = filter.step(raw, dt: dt)
        onSample?(Sample(eye: eye, velocity: filter.velocity, time: now))
    }

    // MARK: 1. Le visage en 3D (ARKit, caméra TrueDepth)

    private func startDepth() {
        let config = ARFaceTrackingConfiguration()
        config.isLightEstimationEnabled = false
        session.delegate = self
        base = .depthSensor
        filter = base.tuned(smoothing: smoothing)
        session.run(config, options: [.resetTracking, .removeExistingAnchors])
        set(.depth)
        // Si ARKit n'a toujours vu personne au bout de quelques secondes, on passe à la caméra ordinaire.
        watchdog?.invalidate()
        watchdog = Timer.scheduledTimer(withTimeInterval: 3.5, repeats: false) { [weak self] _ in
            guard let self, self.isRunning, self.source == .depth, !self.faceVisible else { return }
            self.session.pause()
            self.startCamera()
        }
    }

    public func session(_ session: ARSession, didUpdate frame: ARFrame) {
        // Les images de la caméra ne sont ni lues ni gardées : seule la position du visage nous intéresse.
        let anchor = frame.anchors.lazy.compactMap { $0 as? ARFaceAnchor }.first { $0.isTracked }
        var found: (a: Vec3, b: Vec3, up: Vec2)?
        if let face = anchor {
            // Le visage dans le repère de la caméra elle-même.
            let local = simd_inverse(frame.camera.transform) * face.transform
            // Les deux yeux, et la direction « menton vers front ».
            let a = local * face.leftEyeTransform.columns.3, b = local * face.rightEyeTransform.columns.3
            let distance = (abs(a.z) + abs(b.z)) / 2
            if distance > 0.1, distance < 1.6 {
                found = (Vec3(a.x, a.y, abs(a.z)), Vec3(b.x, b.y, abs(b.z)), Vec2(local.columns.1.x, local.columns.1.y))
            }
        }
        let result = found
        let deliver = { [weak self] in
            guard let self, self.isRunning, self.source == .depth else { return }
            guard let result else {
                self.feed(nil)
                return
            }
            let a = self.upright.upright(Vec2(result.a.x, result.a.y), faceUp: result.up)
            let b = self.upright.upright(Vec2(result.b.x, result.b.y), faceUp: result.up)
            self.feed(self.trackedEye.pick(Vec3(a.x, a.y, result.a.z), Vec3(b.x, b.y, result.b.z)))
        }
        // ARKit appelle déjà sur le fil principal : pas de détour, chaque milliseconde de retard se voit.
        if Thread.isMainThread { deliver() } else { DispatchQueue.main.async(execute: deliver) }
    }

    public func session(_ session: ARSession, didFailWithError error: Error) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isRunning, self.source == .depth else { return }
            self.session.pause()
            self.startCamera()
        }
    }

    // MARK: 2. Le visage dans l'image (caméra avant ordinaire, Vision)

    private func startCamera() {
        watchdog?.invalidate()
        watchdog = nil
        base = .camera
        filter = base.tuned(smoothing: smoothing)
        set(.camera)
        sessionQueue.async { [weak self] in
            guard let self else { return }
            if !self.configured { self.configured = self.configureCapture() }
            guard self.configured else {
                DispatchQueue.main.async { if self.isRunning, self.source == .camera { self.fail(.unavailable) } }
                return
            }
            if !self.capture.isRunning { self.capture.startRunning() }
        }
    }

    /// Sur la file de la session.
    private func configureCapture() -> Bool {
        // La caméra que le système propose d'abord, puis les autres caméras du côté de l'écran.
        var found: [AVCaptureDevice] = []
        if let first = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) { found.append(first) }
        let others = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .builtInUltraWideCamera],
                                                      mediaType: .video, position: .front).devices
        for device in others where !found.contains(where: { $0.uniqueID == device.uniqueID }) { found.append(device) }
        guard !found.isEmpty else { return false }
        cameras = found
        capture.beginConfiguration()
        defer { capture.commitConfiguration() }
        if capture.canSetSessionPreset(.vga640x480) { capture.sessionPreset = .vga640x480 }
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: captureQueue)
        guard capture.canAddOutput(output) else { return false }
        capture.addOutput(output)
        for index in cameras.indices {
            if let field = attach(index) {
                cameraIndex = index
                focal = field
                return true
            }
        }
        return false
    }

    /// Branche une des caméras à la place de celle en cours et rend sa focale (en fraction du grand côté de l'image),
    /// ou `nil` si elle ne se branche pas. Sur la file de la session, pendant une configuration.
    private func attach(_ index: Int) -> Float? {
        let camera = cameras[index]
        guard let new = try? AVCaptureDeviceInput(device: camera) else { return nil }
        let old = input
        if let old { capture.removeInput(old) }
        guard capture.canAddInput(new) else {
            if let old, capture.canAddInput(old) { capture.addInput(old) }
            return nil
        }
        capture.addInput(new)
        input = new
        // L'image est prise telle que le capteur la voit : ni tournée, ni retournée. C'est le visage qui dira où est le haut.
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
        let field = camera.activeFormat.videoFieldOfView
        return field > 20 && field < 150 ? 0.5 / tan(field * .pi / 360) : 0.87
    }

    /// Aucun visage depuis un moment avec cette caméra : on passe à la suivante, s'il y en a une. D'abord toutes les
    /// cinq secondes ; une fois le tour fait sans succès (personne devant l'appareil), toutes les trente secondes.
    /// Sur la file de la caméra.
    private func tryNextCamera() {
        guard cameras.count > 1, !switching else { return }
        let patience = fruitless < cameras.count ? 150 : 900
        guard missesOnCamera >= patience else { return }
        switching = true
        fruitless += 1
        let next = (cameraIndex + 1) % cameras.count
        sessionQueue.async { [weak self] in
            guard let self else { return }
            self.capture.beginConfiguration()
            let field = self.attach(next)
            self.capture.commitConfiguration()
            self.captureQueue.async {
                if let field {
                    self.cameraIndex = next
                    self.focal = field
                }
                self.missesOnCamera = 0
                self.missesInScan = 0
                self.switching = false
            }
        }
    }

    private static func middle(_ points: [CGPoint]) -> Vec2? {
        guard !points.isEmpty else { return nil }
        var sum = Vec2(0, 0)
        for p in points { sum += Vec2(Float(p.x), Float(p.y)) }
        return sum / Float(points.count)
    }

    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        // En veille, une image sur dix suffit pour voir revenir quelqu'un : les autres ne sont pas regardées.
        noteLock.lock()
        let asleep = dozing
        noteLock.unlock()
        if asleep {
            skipped += 1
            if skipped < 10 { return }
        }
        skipped = 0
        // L'image n'existe que le temps de cette fonction : on y cherche un visage, puis elle est rendue au système.
        let orientation = HeadTracker.scans[scan]
        try? VNImageRequestHandler(cvPixelBuffer: pixels, orientation: orientation, options: [:]).perform([faceRequest])
        // Les points sont rendus dans l'image telle qu'on l'a présentée : couchée, ses deux côtés s'échangent. Ce n'est
        // qu'un quart de tour de plus, que le visage lui-même remet d'aplomb ensuite (`FaceUpright`).
        let lying = orientation == .left || orientation == .right
        let wide = CVPixelBufferGetWidth(pixels), tall = CVPixelBufferGetHeight(pixels)
        let size = lying ? CGSize(width: tall, height: wide) : CGSize(width: wide, height: tall)
        let focalPixels = focal * Float(max(size.width, size.height))
        var found: (left: Vec2, right: Vec2, up: Vec2)?
        // Le plus grand visage de l'image : celui de la personne assise devant. On y repère les deux yeux et la bouche.
        if let face = (faceRequest.results ?? []).max(by: { $0.boundingBox.width < $1.boundingBox.width }),
           let marks = face.landmarks,
           let left = HeadTracker.middle(marks.leftEye?.pointsInImage(imageSize: size) ?? []),
           let right = HeadTracker.middle(marks.rightEye?.pointsInImage(imageSize: size) ?? []),
           let mouth = HeadTracker.middle(marks.outerLips?.pointsInImage(imageSize: size) ?? []) {
            found = (left, right, (left + right) / 2 - mouth)
        }
        if found != nil {
            missesInScan = 0
            missesOnCamera = 0
            fruitless = 0
            scanWorked = true
        } else {
            missesInScan += 1
            missesOnCamera += 1
            // Quelques images sans visage : on présente l'image dans le sens suivant. On attend plus longtemps si ce
            // sens-ci a déjà marché : un visage qui se détourne un instant ne doit pas tout faire recommencer.
            if missesInScan >= (scanWorked ? 24 : 4) {
                missesInScan = 0
                scanWorked = false
                scan = (scan + 1) % HeadTracker.scans.count
            }
            tryNextCamera()
        }
        let seenNote = "caméra \(cameraIndex + 1)/\(cameras.count), sens \(scan), " + (found != nil ? "visage" : "rien")
        noteLock.lock()
        note = seenNote
        noteLock.unlock()
        let imageSize = Vec2(Float(size.width), Float(size.height))
        let result = found
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isRunning, self.source == .camera else { return }
            guard let found = result,
                  let at = self.estimator.estimate(leftEye: found.left, rightEye: found.right, imageSize: imageSize,
                                                   focalPixels: focalPixels) else {
                self.feed(nil)
                return
            }
            self.lastEyes = (found.left, found.right, focalPixels)
            // Chaque œil à sa place : à la même distance, de part et d'autre du milieu.
            let half = (found.right - found.left) / 2 / focalPixels * at.z
            let a = self.upright.upright(Vec2(at.x, at.y) - half, faceUp: found.up)
            let b = self.upright.upright(Vec2(at.x, at.y) + half, faceUp: found.up)
            self.feed(self.trackedEye.pick(Vec3(a.x, a.y, at.z), Vec3(b.x, b.y, at.z)))
        }
    }
}
#endif
