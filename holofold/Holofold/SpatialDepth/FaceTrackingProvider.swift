import ARKit
import AVFoundation
import CoreMotion
import UIKit
import Vision
import simd

// MARK: - Les sources de mesure du visage
//
// Une source regarde le visage et dit où sont les deux yeux, dans le repère de SON capteur. Elle ne sait rien de
// l'écran ni de la scène : c'est `CoordinateConverter` qui fait le lien. Quatre sources, de la plus précise à la
// plus simple :
// 1. le suivi du visage d'ARKit (capteur de profondeur) : les deux yeux en vrais mètres ;
// 2. la caméra avant ordinaire, analysée par Vision : la place des yeux dans l'image donne la direction, leur
//    écart donne la distance. C'est elle qui sert quand ARKit ne sait pas (caméra intérieure de l'iPhone Duo) ;
// 3. sans caméra du tout (refus), l'inclinaison de l'appareil ;
// 4. une source simulée, pour les essais et les démonstrations sans visage.
//
// Les images de la caméra sont analysées sur l'appareil, puis oubliées : rien n'est enregistré ni envoyé.

enum TrackingSource: String {
    case depth, image, tilt, simulated
}

/// Un visage vu par une source. Le repère est celui du capteur : x vers la droite de l'image, y vers le haut de
/// l'image, z = la distance à l'objectif (toujours positive), en mètres.
struct FaceObservation {
    /// Les deux yeux tels que la source les nomme. On ne se fie pas à ces noms : ils sont remis dans l'ordre
    /// « gauche et droite du spectateur » une fois ramenés au repère de l'écran.
    var leftEye: SIMD3<Float>
    var rightEye: SIMD3<Float>
    /// La direction « menton vers front » dans l'image.
    var faceUp: SIMD2<Float>
    /// La direction vers laquelle le visage est tourné (droit vers l'objectif : 0, 0, 1), si la source la connaît.
    var forward: SIMD3<Float>?
    /// L'instant de la prise de vue, sur l'horloge de l'appareil.
    var timestamp: TimeInterval
    /// De 0 à 1.
    var confidence: Float = 1
    /// Vrai : les distances sont mesurées (capteur de profondeur). Faux : elles sont déduites d'un écart des yeux supposé.
    var measuredDepth: Bool
    /// Combien de visages la source a vus dans cette image.
    var faces = 1
    var lowLight = false
    /// Vrai : la mesure est déjà dans le repère de l'écran (source simulée), il n'y a rien à tourner.
    var upright = false
    /// Ce que le visage exprime, si la source sait le lire (voir Mirror.swift). `blinkLeft` va avec `leftEye`.
    var expression: FaceExpression?
}

enum ProviderEvent {
    case face(FaceObservation)
    /// Une image sans visage, prise à cet instant.
    case noFace(TimeInterval)
    /// Sans caméra : de combien l'appareil est penché, déjà traduit en déplacement du regard (mètres).
    case tilt(SIMD2<Float>, TimeInterval)
    /// La caméra a été prise par autre chose (appel, autre app au premier plan…).
    case interrupted
    case resumed
    /// La source ne peut pas fonctionner : il faut en essayer une autre.
    case failed
}

protocol FaceTrackingProvider: AnyObject {
    var source: TrackingSource { get }
    /// Appelé sur le fil de la source, jamais sur le fil principal.
    var sink: ((ProviderEvent) -> Void)? { get set }
    /// Personne devant l'écran depuis longtemps : la source peut ne regarder qu'une image de temps en temps.
    var idle: Bool { get set }
    func start()
    func stop()
}

// MARK: - 1. Le visage en 3D (ARKit)

final class ARKitFaceProvider: NSObject, FaceTrackingProvider, ARSessionDelegate {
    /// Cet appareil sait-il suivre un visage en 3D ? Tous les iPhone ne le savent pas.
    static var isSupported: Bool { ARFaceTrackingConfiguration.isSupported }

    let source = TrackingSource.depth
    var sink: ((ProviderEvent) -> Void)?
    var idle = false
    /// Le type de la caméra à utiliser, quand ARKit en propose plusieurs (appareil à deux caméras avant).
    var preferredType: String?
    /// Qui cherche une main dans les mêmes images (gestes sans toucher l'écran).
    weak var hands: HandWatcher?

    private let session = ARSession()
    private let queue = DispatchQueue(label: "holofold.tracking.arkit", qos: .userInteractive)
    private var running = false

    func start() {
        guard !running else { return }
        running = true
        session.delegate = self
        session.delegateQueue = queue
        session.run(configuration(), options: [.resetTracking, .removeExistingAnchors])
    }

    func stop() {
        guard running else { return }
        running = false
        session.pause()
    }

    private func configuration() -> ARFaceTrackingConfiguration {
        let config = ARFaceTrackingConfiguration()
        // La lumière ambiante sert seulement à signaler une pièce trop sombre pour un bon suivi.
        config.isLightEstimationEnabled = true
        config.maximumNumberOfTrackedFaces = 1
        // Parmi les formats qu'ARKit annonce lui-même, celui de la caméra qui regarde le spectateur.
        if let preferredType,
           let format = ARFaceTrackingConfiguration.supportedVideoFormats.first(where: { $0.captureDeviceType.rawValue == preferredType }) {
            config.videoFormat = format
        }
        return config
    }

    func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard running else { return }
        if !idle { hands?.offer(frame.capturedImage, at: frame.timestamp) }
        var face: ARFaceAnchor?
        var count = 0
        for anchor in frame.anchors {
            guard let found = anchor as? ARFaceAnchor, found.isTracked else { continue }
            count += 1
            if face == nil { face = found }
        }
        guard let face else {
            sink?(.noFace(frame.timestamp))
            return
        }
        // Les yeux sont donnés dans le repère du visage. On les amène dans le monde d'ARKit…
        let leftWorld = face.transform * face.leftEyeTransform
        let rightWorld = face.transform * face.rightEyeTransform
        // … puis dans le repère de la caméra elle-même. Le monde d'ARKit n'est pas celui de l'écran : on ne s'en
        // sert que comme intermédiaire, et on ne se fie pas à l'orientation annoncée par l'interface.
        let toCamera = simd_inverse(frame.camera.transform)
        let left = toCamera * leftWorld.columns.3
        let right = toCamera * rightWorld.columns.3
        let local = toCamera * face.transform
        let forward = local.columns.2

        var confidence: Float = 1
        switch frame.camera.trackingState {
        case .normal: break
        case .limited: confidence = 0.4
        case .notAvailable: confidence = 0.2
        }
        let dim = (frame.lightEstimate?.ambientIntensity ?? 1000) < 120
        // Les coefficients d'expression d'ARKit, pour le miroir holographique.
        func shape(_ key: ARFaceAnchor.BlendShapeLocation) -> Float { face.blendShapes[key]?.floatValue ?? 0 }
        let expression = FaceExpression(
            jaw: shape(.jawOpen),
            smile: (shape(.mouthSmileLeft) + shape(.mouthSmileRight)) / 2,
            blinkLeft: shape(.eyeBlinkLeft),
            blinkRight: shape(.eyeBlinkRight),
            brow: max(-1, min(1, shape(.browInnerUp) - (shape(.browDownLeft) + shape(.browDownRight)) / 2)),
            measured: true)
        sink?(.face(FaceObservation(
            leftEye: SIMD3<Float>(left.x, left.y, abs(left.z)),
            rightEye: SIMD3<Float>(right.x, right.y, abs(right.z)),
            faceUp: SIMD2<Float>(local.columns.1.x, local.columns.1.y),
            forward: SIMD3<Float>(forward.x, forward.y, forward.z),
            timestamp: frame.timestamp,
            confidence: confidence,
            measuredDepth: true,
            faces: count,
            lowLight: dim,
            expression: expression)))
    }

    func session(_ session: ARSession, didFailWithError error: Error) {
        guard running else { return }
        sink?(.failed)
    }

    func sessionWasInterrupted(_ session: ARSession) {
        sink?(.interrupted)
    }

    func sessionInterruptionEnded(_ session: ARSession) {
        guard running else { return }
        session.run(configuration(), options: [.resetTracking, .removeExistingAnchors])
        sink?(.resumed)
    }
}

// MARK: - 2. Le visage dans l'image (caméra avant ordinaire, Vision)

final class VisionFaceProvider: NSObject, FaceTrackingProvider, AVCaptureVideoDataOutputSampleBufferDelegate {
    let source = TrackingSource.image
    var sink: ((ProviderEvent) -> Void)?
    var idle = false
    /// L'écart entre les yeux que l'on suppose pour en déduire la distance, en mètres.
    var interocular: Float = 0.063
    /// L'identifiant de la caméra à utiliser ; `nil` : la caméra avant par défaut.
    var cameraID: String?
    /// Qui cherche une main dans les mêmes images (gestes sans toucher l'écran).
    weak var hands: HandWatcher?

    private let capture = AVCaptureSession()
    private let queue = DispatchQueue(label: "holofold.tracking.camera", qos: .userInitiated)
    private let output = AVCaptureVideoDataOutput()
    private let request = VNDetectFaceLandmarksRequest()
    private var configured = false
    private var running = false
    private var skipped = 0
    /// La focale, en « grands côtés d'image » : 0,5 / tan(champ / 2). Elle ne sert que si la caméra ne donne pas
    /// la focale réelle de chaque image.
    private var focal: Float = 0.87
    private var lensDevice: AVCaptureDevice?
    private var fieldRead = false
    /// Où était le visage suivi dans l'image précédente (de 0 à 1) : s'il y a plusieurs visages, on garde le même.
    private var lastPlace: CGPoint?
    private var observers: [NSObjectProtocol] = []

    func start() {
        guard !running else { return }
        running = true
        watch()
        queue.async {
            if !self.configured { self.configured = self.configure() }
            guard self.configured else {
                self.sink?(.failed)
                return
            }
            self.keepRaw()
            if !self.capture.isRunning { self.capture.startRunning() }
            // Après le lancement : la session applique son préréglage au démarrage, ce qui remettrait la cadence
            // par défaut.
            if let lensDevice = self.lensDevice { VisionFaceProvider.pinFrameRate(lensDevice) }
        }
    }

    func stop() {
        guard running else { return }
        running = false
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.removeAll()
        queue.async {
            self.lastPlace = nil
            if self.capture.isRunning { self.capture.stopRunning() }
        }
    }

    /// La caméra peut être prise par autre chose, ou s'arrêter sur une erreur : on le signale et on la relance.
    private func watch() {
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: Notification.Name("AVCaptureSessionWasInterruptedNotification"), object: capture, queue: nil) { [weak self] _ in
            self?.sink?(.interrupted)
        })
        observers.append(center.addObserver(forName: Notification.Name("AVCaptureSessionInterruptionEndedNotification"), object: capture, queue: nil) { [weak self] _ in
            self?.sink?(.resumed)
        })
        observers.append(center.addObserver(forName: Notification.Name("AVCaptureSessionRuntimeErrorNotification"), object: capture, queue: nil) { [weak self] _ in
            guard let self, self.running else { return }
            self.queue.async {
                if self.running, !self.capture.isRunning { self.capture.startRunning() }
            }
        })
    }

    /// Sur la file de la caméra.
    private func configure() -> Bool {
        VisionFaceProvider.holdCenterStage()
        // La caméra désignée pour l'écran en service, sinon la caméra avant par défaut.
        let wanted = cameraID.flatMap { AVCaptureDevice(uniqueID: $0) }
        guard let camera = wanted ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let input = try? AVCaptureDeviceInput(device: camera) else { return false }
        capture.beginConfiguration()
        defer { capture.commitConfiguration() }
        if capture.canSetSessionPreset(.vga640x480) { capture.sessionPreset = .vga640x480 }
        guard capture.canAddInput(input) else { return false }
        capture.addInput(input)
        // Une image en retard est jetée : la file ne grossit jamais, on travaille toujours sur la plus récente.
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard capture.canAddOutput(output) else { return false }
        capture.addOutput(output)
        // La focale réelle de chaque image, quand la caméra sait la donner : c'est d'elle que dépend la distance
        // estimée des yeux. Sinon on se rabat sur le champ annoncé, lu une fois la caméra lancée.
        if let connection = output.connection(with: .video), connection.isCameraIntrinsicMatrixDeliverySupported {
            connection.isCameraIntrinsicMatrixDeliveryEnabled = true
        }
        lensDevice = camera
        fieldRead = false
        return true
    }

    /// Center Stage recadre l'image pour garder le visage au milieu : la tête paraît alors immobile quand elle
    /// bouge, et c'est le décor qui se déplace. Le suivi a besoin de l'image brute, Center Stage est donc coupé
    /// pour cette app (le réglage ne vaut que pour elle).
    static func holdCenterStage() {
        AVCaptureDevice.centerStageControlMode = .app
        AVCaptureDevice.isCenterStageEnabled = false
    }

    /// Dans la pénombre, la caméra allonge sa pose et tombe à 15 images par seconde : la vue suit alors la tête
    /// avec un retard visible. On lui demande de rester entre 30 et 60 images par seconde, si le format en
    /// service le permet ; sinon on ne touche à rien. Une image un peu plus sombre gêne moins la détection du
    /// visage qu'une image trop rare.
    static func pinFrameRate(_ device: AVCaptureDevice) {
        guard let range = device.activeFormat.videoSupportedFrameRateRanges
            .filter({ $0.minFrameRate <= 30 && $0.maxFrameRate >= 30 })
            .max(by: { $0.maxFrameRate < $1.maxFrameRate }) else { return }
        let fastest = Int32(min(range.maxFrameRate, 60).rounded(.down))
        guard fastest >= 30, (try? device.lockForConfiguration()) != nil else { return }
        device.activeVideoMinFrameDuration = CMTime(value: 1, timescale: fastest)
        device.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 30)
        device.unlockForConfiguration()
    }

    /// La focale d'après le champ annoncé pour le format en service. Une caméra très grand-angle redresse son
    /// image : c'est alors le champ de l'image redressée qui compte. Sur la file de la caméra.
    private func readField() {
        guard let lensDevice else { return }
        var field = lensDevice.activeFormat.videoFieldOfView
        if lensDevice.isGeometricDistortionCorrectionSupported, lensDevice.isGeometricDistortionCorrectionEnabled {
            let corrected = lensDevice.activeFormat.geometricDistortionCorrectedVideoFieldOfView
            if corrected > 20 { field = corrected }
        }
        if field > 20, field < 150 { focal = 0.5 / tan(field * .pi / 360) }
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

    /// Le visage à suivre parmi ceux de l'image : celui qu'on suivait déjà, sauf si un autre est nettement plus
    /// grand (donc plus près). Sans cela, quelqu'un qui passe derrière le spectateur ferait sauter la vue.
    private func choose(_ faces: [VNFaceObservation]) -> VNFaceObservation? {
        guard let biggest = faces.max(by: { $0.boundingBox.width < $1.boundingBox.width }) else { return nil }
        guard let last = lastPlace, faces.count > 1 else { return biggest }
        func gap(_ f: VNFaceObservation) -> CGFloat {
            hypot(f.boundingBox.midX - last.x, f.boundingBox.midY - last.y)
        }
        guard let same = faces.min(by: { gap($0) < gap($1) }) else { return biggest }
        return biggest.boundingBox.width > same.boundingBox.width * 1.6 ? biggest : same
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard running, let pixels = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        if idle {
            // En veille : une image sur quinze suffit pour voir quelqu'un revenir.
            skipped += 1
            if skipped < 15 { return }
        }
        skipped = 0
        let stamp = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        if !idle { hands?.offer(pixels, at: stamp) }
        try? VNImageRequestHandler(cvPixelBuffer: pixels, orientation: .up, options: [:]).perform([request])
        let size = CGSize(width: CVPixelBufferGetWidth(pixels), height: CVPixelBufferGetHeight(pixels))
        if !fieldRead {
            // Le format en service n'est connu pour de bon qu'une fois la caméra lancée.
            fieldRead = true
            readField()
        }
        var focalPixels = focal * Float(max(size.width, size.height))
        // La matrice de la caméra jointe à l'image : sa première case est la focale, en points de cette image.
        if let data = CMGetAttachment(sampleBuffer, key: kCMSampleBufferAttachmentKey_CameraIntrinsicMatrix, attachmentModeOut: nil) as? Data,
           data.count >= MemoryLayout<matrix_float3x3>.size {
            let measured = data.withUnsafeBytes { $0.loadUnaligned(as: matrix_float3x3.self) }.columns.0.x
            if measured.isFinite, measured > focalPixels * 0.25, measured < focalPixels * 4 { focalPixels = measured }
        }
        let faces = request.results ?? []
        // Sur le visage choisi, on repère les deux yeux et la bouche.
        guard let face = choose(faces),
              let marks = face.landmarks,
              let left = VisionFaceProvider.middle(marks.leftEye?.pointsInImage(imageSize: size) ?? []),
              let right = VisionFaceProvider.middle(marks.rightEye?.pointsInImage(imageSize: size) ?? []),
              let mouth = VisionFaceProvider.middle(marks.outerLips?.pointsInImage(imageSize: size) ?? []) else {
            lastPlace = nil
            sink?(.noFace(stamp))
            return
        }
        let apart = simd_distance(left, right)
        guard apart > 6 else {
            sink?(.noFace(stamp))
            return
        }
        lastPlace = CGPoint(x: face.boundingBox.midX, y: face.boundingBox.midY)
        // L'écart des yeux dans l'image donne la distance : c'est une estimation, pas une mesure.
        let distance = max(0.15, min(1.4, focalPixels * interocular / apart))
        let center = SIMD2<Float>(Float(size.width), Float(size.height)) / 2
        func place(_ p: SIMD2<Float>) -> SIMD3<Float> {
            let at = (p - center) / focalPixels * distance
            return SIMD3<Float>(at.x, at.y, distance)
        }
        var forward: SIMD3<Float>?
        if let yaw = face.yaw?.floatValue {
            let pitch = face.pitch?.floatValue ?? 0
            forward = SIMD3<Float>(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
        }
        // L'expression, estimée d'après les contours : pour le miroir holographique.
        func outline(_ region: VNFaceLandmarkRegion2D?) -> [SIMD2<Float>] {
            (region?.pointsInImage(imageSize: size) ?? []).map { SIMD2<Float>(Float($0.x), Float($0.y)) }
        }
        let expression = FaceReading.expression(leftEye: outline(marks.leftEye), rightEye: outline(marks.rightEye),
                                                innerLips: outline(marks.innerLips), outerLips: outline(marks.outerLips),
                                                leftBrow: outline(marks.leftEyebrow), rightBrow: outline(marks.rightEyebrow))
        sink?(.face(FaceObservation(
            leftEye: place(left),
            rightEye: place(right),
            faceUp: (left + right) / 2 - mouth,
            forward: forward,
            timestamp: stamp,
            confidence: face.confidence,
            measuredDepth: false,
            faces: faces.count,
            lowLight: false,
            expression: expression)))
    }
}

// MARK: - 3. L'inclinaison (sans caméra)

final class TiltProvider: FaceTrackingProvider {
    let source = TrackingSource.tilt
    var sink: ((ProviderEvent) -> Void)?
    var idle = false
    var orientation: UIInterfaceOrientation = .portrait

    private let motion = CMMotionManager()
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.maxConcurrentOperationCount = 1
        return q
    }()
    private var level: SIMD2<Float>?

    func start() {
        guard motion.isDeviceMotionAvailable else {
            sink?(.failed)
            return
        }
        guard !motion.isDeviceMotionActive else { return }
        level = nil
        motion.deviceMotionUpdateInterval = 1.0 / 60
        motion.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
            guard let self, let data else { return }
            // La gravité dans le repère de l'appareil, ramenée au repère de l'interface.
            let x = Float(data.gravity.x), y = Float(data.gravity.y)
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
            self.sink?(.tilt(SIMD2<Float>(-lean.x * 0.42, -lean.y * 0.42), data.timestamp))
        }
    }

    func stop() {
        if motion.isDeviceMotionActive { motion.stopDeviceMotionUpdates() }
    }
}

// MARK: - 4. Un visage simulé

/// Un visage qui n'existe pas : il suit un petit scénario écrit d'avance. Le moteur de rendu se règle et se
/// vérifie ainsi sans caméra ni spectateur, et toujours de la même façon.
final class SimulatedFaceProvider: FaceTrackingProvider {
    enum Script: String, CaseIterable {
        /// Immobile, bien en face.
        case still
        /// De gauche à droite.
        case sway
        /// De haut en bas.
        case nod
        /// Plus près, plus loin.
        case approach
        /// La tête penche d'une épaule vers l'autre.
        case roll
        /// Un peu de tout.
        case orbit
        /// Le visage disparaît deux secondes toutes les six secondes.
        case dropout
    }

    let source = TrackingSource.simulated
    var sink: ((ProviderEvent) -> Void)?
    var idle = false
    var interocular: Float = 0.063

    private let script: Script
    private let queue = DispatchQueue(label: "holofold.tracking.simulated", qos: .userInteractive)
    private var timer: DispatchSourceTimer?
    private var began: TimeInterval = 0

    init(script: Script) {
        self.script = script
    }

    func start() {
        guard timer == nil else { return }
        began = CACurrentMediaTime()
        let ticker = DispatchSource.makeTimerSource(queue: queue)
        ticker.schedule(deadline: .now(), repeating: 1.0 / 60)
        ticker.setEventHandler { [weak self] in
            guard let self else { return }
            let now = CACurrentMediaTime()
            if let face = SimulatedFaceProvider.observation(self.script, at: now - self.began, stamp: now, interocular: self.interocular) {
                self.sink?(.face(face))
            } else {
                self.sink?(.noFace(now))
            }
        }
        ticker.resume()
        timer = ticker
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    /// Le visage du scénario `script` au bout de `t` secondes, déjà dans le repère de l'écran : x vers la droite,
    /// y vers le haut, z = distance. `nil` : à cet instant, le scénario cache le visage.
    static func observation(_ script: Script, at t: TimeInterval, stamp: TimeInterval, interocular: Float = 0.063) -> FaceObservation? {
        let w = Float(t)
        var center = SIMD3<Float>(0, 0, 0.40)
        var roll: Float = 0
        switch script {
        case .still:
            break
        case .sway:
            center.x = 0.07 * sin(w * 1.3)
        case .nod:
            center.y = 0.05 * sin(w * 1.3)
        case .approach:
            center.z = 0.42 + 0.14 * sin(w * 0.9)
        case .roll:
            roll = 0.35 * sin(w * 1.1)
        case .orbit:
            center = SIMD3<Float>(0.07 * sin(w * 1.1), 0.04 * sin(w * 0.7), 0.40 + 0.06 * sin(w * 0.55))
        case .dropout:
            center.x = 0.06 * sin(w * 1.3)
            if w.truncatingRemainder(dividingBy: 6) > 4 { return nil }
        }
        let half = SIMD3<Float>(cos(roll), sin(roll), 0) * (interocular / 2)
        return FaceObservation(leftEye: center - half, rightEye: center + half,
                               faceUp: SIMD2<Float>(-sin(roll), cos(roll)), forward: SIMD3<Float>(0, 0, 1),
                               timestamp: stamp, confidence: 1, measuredDepth: true, faces: 1, lowLight: false, upright: true)
    }
}
