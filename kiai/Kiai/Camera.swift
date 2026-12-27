import AVFoundation
import QuartzCore
import UIKit

// La caméra. Chaque image arrive déjà droite pour l'écran (la rotation suit l'orientation de l'interface) et non
// retournée : c'est le dessin qui fait le miroir pour la caméra de face, comme un vrai miroir.
// Rien n'est enregistré ni envoyé : les images ne servent qu'à l'affichage et au suivi, sur l'appareil.

final class Camera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum Failure { case denied, missing, busy }

    let session = AVCaptureSession()
    /// Le calque où l'image est montrée : c'est par rapport à lui qu'on la garde droite.
    weak var previewLayer: CALayer?
    /// Appelé pour chaque image, sur la file de la caméra.
    var onFrame: ((CVPixelBuffer, Double) -> Void)?
    /// Le système suspend la caméra (vrai) ou la rend (faux). Appelé sur le fil principal.
    var onInterruption: ((Bool) -> Void)?

    private let queue = DispatchQueue(label: "com.padelup.kiai.camera")
    private let output = AVCaptureVideoDataOutput()
    private let lock = NSLock()
    private var newest: CVPixelBuffer?
    private var newestCount = 0
    private var coordinator: AVCaptureDevice.RotationCoordinator?
    private var watch: NSKeyValueObservation?
    private var observers: [NSObjectProtocol] = []
    private(set) var position: AVCaptureDevice.Position = .front
    private(set) var running = false

    /// La dernière image reçue, et son numéro (il change à chaque nouvelle image).
    func latest() -> (buffer: CVPixelBuffer, count: Int)? {
        lock.lock(); defer { lock.unlock() }
        guard let b = newest else { return nil }
        return (b, newestCount)
    }

    /// Une image donnée à la place de la caméra (essais sans caméra). Le suivi n'est pas prévenu.
    func inject(_ buffer: CVPixelBuffer, position: AVCaptureDevice.Position) {
        lock.lock()
        newest = buffer
        newestCount += 1
        lock.unlock()
        self.position = position
    }

    /// Y a-t-il une caméra de face et une caméra de dos ?
    static var hasBothSides: Bool {
        let found = AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera], mediaType: .video, position: .unspecified).devices
        return found.contains { $0.position == .front } && found.contains { $0.position == .back }
    }

    /// Demande l'autorisation, puis lance la caméra voulue. `done` sur le fil principal : nil si tout va bien.
    func start(_ position: AVCaptureDevice.Position, done: @escaping (Failure?) -> Void) {
        observe()
        let layer = previewLayer
        AVCaptureDevice.requestAccess(for: .video) { allowed in
            guard allowed else { DispatchQueue.main.async { done(.denied) }; return }
            self.queue.async {
                let failure = self.configure(position, layer: layer)
                if failure == nil, !self.session.isRunning { self.session.startRunning() }
                self.running = failure == nil && self.session.isRunning
                let result: Failure? = failure ?? (self.session.isRunning ? nil : .busy)
                DispatchQueue.main.async { done(result) }
            }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
            self.running = false
            self.lock.lock(); self.newest = nil; self.lock.unlock()
        }
    }

    private func configure(_ position: AVCaptureDevice.Position, layer: CALayer?) -> Failure? {
        if self.position == position, !session.inputs.isEmpty { return nil }
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: position)
                ?? AVCaptureDevice.default(for: .video) else { return .missing }
        guard let input = try? AVCaptureDeviceInput(device: camera) else { return .busy }
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        // Sur iPad, la caméra continue quand Kiai partage l'écran avec une autre appli.
        if session.isMultitaskingCameraAccessSupported { session.isMultitaskingCameraAccessEnabled = true }
        // La caméra ne touche pas aux réglages du son : sans micro, elle n'en a pas besoin, et le son de l'appli continue.
        session.automaticallyConfiguresApplicationAudioSession = false
        if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
        for old in session.inputs { session.removeInput(old) }
        guard session.canAddInput(input) else { return .busy }
        session.addInput(input)
        self.position = camera.position
        // La dernière image de l'ancienne caméra s'efface : montrée avec le miroir de la nouvelle, elle se retournerait.
        lock.lock(); newest = nil; lock.unlock()
        if !session.outputs.contains(output) {
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                                    kCVPixelBufferMetalCompatibilityKey as String: true]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            guard session.canAddOutput(output) else { return .busy }
            session.addOutput(output)
        }
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
        // L'image suit l'orientation de l'écran : on réapplique l'angle chaque fois qu'il change.
        let coordinator = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: layer)
        self.coordinator = coordinator
        apply(coordinator.videoRotationAngleForHorizonLevelPreview)
        watch = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { [weak self] c, _ in
            let angle = c.videoRotationAngleForHorizonLevelPreview
            self?.queue.async { self?.apply(angle) }
        }
        return nil
    }

    /// Ce qui arrête la caméra sans nous prévenir : une autre appli, un appel, les services de capture qui redémarrent.
    private func observe() {
        guard observers.isEmpty else { return }
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVCaptureSession.wasInterruptedNotification, object: session, queue: .main) { [weak self] _ in
            self?.onInterruption?(true)
        })
        observers.append(center.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: .main) { [weak self] _ in
            self?.onInterruption?(false)
        })
        observers.append(center.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: .main) { [weak self] _ in
            // La session s'est arrêtée sur une erreur : on la relance si elle devait tourner.
            guard let self = self else { return }
            self.queue.async {
                if self.running, !self.session.isRunning { self.session.startRunning() }
            }
        })
    }

    private func apply(_ angle: CGFloat) {
        guard let connection = output.connection(with: .video), connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let buffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let time = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
        lock.lock()
        newest = buffer
        newestCount += 1
        lock.unlock()
        onFrame?(buffer, time)
    }
}
