import AVFoundation
import CoreImage
import ImageIO
import QuartzCore

// MARK: - La caméra

/// Filme en continu et range chaque image, compressée, dans le `FrameStore`.
/// Rien n'est écrit sur le disque ni envoyé : les images vivent quelques secondes en mémoire.
final class CameraEngine: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    enum Lens: String, CaseIterable {
        case front, back, ultraWide
    }

    let session = AVCaptureSession()
    let store: FrameStore

    /// L'objectif demandé en dernier (changé depuis le fil principal).
    private(set) var lens: Lens = .front
    /// Vrai quand l'app n'est pas au premier plan : les images sont jetées au lieu d'être gardées.
    var isPaused = false

    private let queue = DispatchQueue(label: "app.dejavu.camera")
    private let output = AVCaptureVideoDataOutput()
    private let ciContext = CIContext(options: nil)
    private let colorSpace = CGColorSpaceCreateDeviceRGB()
    private var configured: Lens?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?

    init(store: FrameStore) {
        self.store = store
        super.init()
    }

    // MARK: Démarrer, changer d'objectif, arrêter

    /// Demande l'autorisation, règle l'objectif voulu et lance la caméra. `completion` sur le fil principal.
    func start(lens: Lens, completion: @escaping (Bool) -> Void) {
        self.lens = lens
        AVCaptureDevice.requestAccess(for: .video) { allowed in
            guard allowed else {
                DispatchQueue.main.async { completion(false) }
                return
            }
            self.queue.async {
                let ok = self.configure(lens: lens)
                if ok && !self.session.isRunning { self.session.startRunning() }
                DispatchQueue.main.async { completion(ok) }
            }
        }
    }

    /// Change d'objectif sans arrêter la caméra : l'écran extérieur du Duo reste allumé.
    func switchTo(_ lens: Lens, completion: ((Bool) -> Void)? = nil) {
        self.lens = lens
        queue.async {
            let ok = self.configure(lens: lens)
            if ok && !self.session.isRunning { self.session.startRunning() }
            DispatchQueue.main.async { completion?(ok) }
        }
    }

    func stop() {
        queue.async {
            if self.session.isRunning { self.session.stopRunning() }
        }
    }

    // MARK: Réglage

    private func device(for lens: Lens) -> AVCaptureDevice? {
        switch lens {
        case .front:
            return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        case .back:
            return AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        case .ultraWide:
            return AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
        }
    }

    /// Sur le fil de la caméra.
    private func configure(lens: Lens) -> Bool {
        if configured == lens, !session.inputs.isEmpty { return true }
        guard let camera = device(for: lens) ?? AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: camera) else { return false }

        session.beginConfiguration()
        defer { session.commitConfiguration() }
        for old in session.inputs { session.removeInput(old) }
        if session.canSetSessionPreset(.hd1280x720) {
            session.sessionPreset = .hd1280x720
        } else {
            session.sessionPreset = .high
        }
        guard session.canAddInput(input) else {
            configured = nil
            return false
        }
        session.addInput(input)
        if !session.outputs.contains(output) {
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            guard session.canAddOutput(output) else {
                configured = nil
                return false
            }
            session.addOutput(output)
        }
        configured = lens

        // L'image est remise droite dès la capture, quel que soit le sens où l'on tient (ou pose) le téléphone.
        // Elle n'est jamais retournée en miroir ici : le miroir se fait à l'affichage, pas dans les clips gardés.
        let coordinator = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: nil)
        rotationCoordinator = coordinator
        rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.new]) { [weak self] coordinator, _ in
            let angle = coordinator.videoRotationAngleForHorizonLevelCapture
            self?.queue.async { self?.applyRotation(angle) }
        }
        applyRotation(coordinator.videoRotationAngleForHorizonLevelCapture)
        return true
    }

    /// Sur le fil de la caméra.
    private func applyRotation(_ angle: CGFloat) {
        guard let connection = output.connection(with: .video) else { return }
        if connection.isVideoRotationAngleSupported(angle) { connection.videoRotationAngle = angle }
        if connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
    }

    // MARK: Les images

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard !isPaused, let pixelBuffer = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let image = CIImage(cvPixelBuffer: pixelBuffer)
        let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        let options: [CIImageRepresentationOption: Any] = [quality: 0.6]
        guard let data = ciContext.jpegRepresentation(of: image, colorSpace: colorSpace, options: options) else { return }
        store.append(StoredFrame(time: CACurrentMediaTime(), jpeg: data))
    }
}
