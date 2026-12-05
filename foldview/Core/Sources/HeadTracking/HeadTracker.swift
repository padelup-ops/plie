#if os(iOS)
import ARKit
import AVFoundation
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

    public private(set) var source: Source = .none
    public private(set) var isRunning = false
    public static var hasDepthCamera: Bool { ARFaceTrackingConfiguration.isSupported }

    private let session = ARSession()
    private var watchdog: Timer?
    private var filter = EyeFilter.depthSensor
    private var upright = FaceUpright()
    private var lastFeed: TimeInterval = 0
    private var lastSeen: TimeInterval = 0
    private var faceVisible = false

    private let capture = AVCaptureSession()
    private let captureQueue = DispatchQueue(label: "foldview.head.camera")
    private let output = AVCaptureVideoDataOutput()
    private let faceRequest = VNDetectFaceLandmarksRequest()
    private var configured = false
    /// La focale, en fraction du grand côté de l'image.
    private var focal: Float = 0.87
    /// Les derniers yeux vus par la caméra ordinaire (pixels) et la focale : pour « Je suis à 55 cm ».
    private var lastEyes: (left: Vec2, right: Vec2, focalPixels: Float)?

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
        captureQueue.async { [capture] in if capture.isRunning { capture.stopRunning() } }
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
        if ARFaceTrackingConfiguration.isSupported, !prefersCamera { startDepth() } else { startCamera() }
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
        filter = .depthSensor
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
        var found: (at: Vec2, up: Vec2, distance: Float)?
        if let face = anchor {
            // Le visage dans le repère de la caméra elle-même.
            let local = simd_inverse(frame.camera.transform) * face.transform
            // Le milieu des deux yeux, et la direction « menton vers front ».
            let mid = (face.leftEyeTransform.columns.3 + face.rightEyeTransform.columns.3) * 0.5
            let eyes = local * SIMD4<Float>(mid.x, mid.y, mid.z, 1)
            let distance = abs(eyes.z)
            if distance > 0.1, distance < 1.6 {
                found = (Vec2(eyes.x, eyes.y), Vec2(local.columns.1.x, local.columns.1.y), distance)
            }
        }
        let result = found
        let deliver = { [weak self] in
            guard let self, self.isRunning, self.source == .depth else { return }
            guard let result else {
                self.feed(nil)
                return
            }
            let seen = self.upright.upright(result.at, faceUp: result.up)
            self.feed(Vec3(seen.x, seen.y, result.distance))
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
        filter = .camera
        set(.camera)
        captureQueue.async { [weak self] in
            guard let self else { return }
            if !self.configured { self.configured = self.configureCapture() }
            guard self.configured else {
                DispatchQueue.main.async { if self.isRunning, self.source == .camera { self.fail(.unavailable) } }
                return
            }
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
        // L'image est prise telle que le capteur la voit : ni tournée, ni retournée. C'est le visage qui dira où est le haut.
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
        let field = camera.activeFormat.videoFieldOfView
        if field > 20, field < 150 { focal = 0.5 / tan(field * .pi / 360) }
        return true
    }

    private static func middle(_ points: [CGPoint]) -> Vec2? {
        guard !points.isEmpty else { return nil }
        var sum = Vec2(0, 0)
        for p in points { sum += Vec2(Float(p.x), Float(p.y)) }
        return sum / Float(points.count)
    }

    public func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        // L'image n'existe que le temps de cette fonction : on y cherche un visage, puis elle est rendue au système.
        try? VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .up, options: [:]).perform([faceRequest])
        let size = CGSize(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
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
            let seen = self.upright.upright(Vec2(at.x, at.y), faceUp: found.up)
            self.feed(Vec3(seen.x, seen.y, at.z))
        }
    }
}
#endif
