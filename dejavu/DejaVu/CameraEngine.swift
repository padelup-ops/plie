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
    private let ciContext = CIContext(options: [.cacheIntermediates: false])
    /// Les panneaux « direct » : ils reçoivent chaque image telle qu'elle sort de la caméra, sans passer par le différé.
    private let liveLock = NSLock()
    private var liveLayers: [AVSampleBufferDisplayLayer] = []
    private var liveNeedsFlush = false
    private var liveSize: CGSize = .zero
    private var observers: [NSObjectProtocol] = []
    private let colorSpace = CGColorSpaceCreateDeviceRGB()
    private var configured: Lens?
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservation: NSKeyValueObservation?

    init(store: FrameStore) {
        self.store = store
        super.init()
        // La caméra peut s'arrêter toute seule (erreur du système, autre app qui la prend) : on la relance.
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: AVCaptureSession.runtimeErrorNotification, object: session, queue: nil) { [weak self] _ in
            self?.ensureRunning()
        })
        observers.append(center.addObserver(forName: AVCaptureSession.interruptionEndedNotification, object: session, queue: nil) { [weak self] _ in
            self?.ensureRunning()
        })
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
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

    /// Relance la caméra si elle a été réglée puis s'est arrêtée (retour dans l'app, erreur passagère).
    func ensureRunning() {
        queue.async {
            if self.configured != nil && !self.session.isRunning { self.session.startRunning() }
        }
    }

    // MARK: Le direct

    /// Abonne un panneau « direct » (fil principal).
    func addLive(_ layer: AVSampleBufferDisplayLayer) {
        liveLock.lock()
        liveLayers.removeAll { $0 === layer }
        liveLayers.append(layer)
        liveLock.unlock()
    }

    func removeLive(_ layer: AVSampleBufferDisplayLayer) {
        liveLock.lock()
        liveLayers.removeAll { $0 === layer }
        liveLock.unlock()
    }

    /// Sur le fil de la caméra : l'image part telle quelle vers les panneaux « direct », à afficher tout de suite.
    private func showLive(_ sampleBuffer: CMSampleBuffer, size: CGSize) {
        liveLock.lock()
        let layers = liveLayers
        var flush = liveNeedsFlush
        liveNeedsFlush = false
        liveLock.unlock()
        guard !layers.isEmpty else { return }
        // L'image change de forme quand on tourne le téléphone ou qu'on change d'objectif : on repart d'une couche vide.
        if size != liveSize {
            liveSize = size
            flush = true
        }
        if let attachments = CMSampleBufferGetSampleAttachmentsArray(sampleBuffer, createIfNecessary: true),
           CFArrayGetCount(attachments) > 0 {
            let first = unsafeBitCast(CFArrayGetValueAtIndex(attachments, 0), to: CFMutableDictionary.self)
            CFDictionarySetValue(first,
                                 Unmanaged.passUnretained(kCMSampleAttachmentKey_DisplayImmediately).toOpaque(),
                                 Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
        }
        for layer in layers {
            let renderer = layer.sampleBufferRenderer
            if flush || renderer.status == .failed || renderer.requiresFlushToResumeDecoding { renderer.flush() }
            renderer.enqueue(sampleBuffer)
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
        let ok = wire(input)
        session.commitConfiguration()
        guard ok else {
            configured = nil
            return false
        }
        configured = lens
        holdFrameRate(camera)
        liveLock.lock()
        liveNeedsFlush = true
        liveLock.unlock()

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

    /// Entre `beginConfiguration` et `commitConfiguration` : branche l'objectif et la sortie des images.
    private func wire(_ input: AVCaptureDeviceInput) -> Bool {
        for old in session.inputs { session.removeInput(old) }
        if session.canSetSessionPreset(.hd1280x720) {
            session.sessionPreset = .hd1280x720
        } else {
            session.sessionPreset = .high
        }
        guard session.canAddInput(input) else { return false }
        session.addInput(input)
        if !session.outputs.contains(output) {
            // Le format natif de la caméra : pas de conversion à chaque image.
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: queue)
            guard session.canAddOutput(output) else { return false }
            session.addOutput(output)
        }
        return true
    }

    /// 30 images par seconde, 24 au pire : dans une pièce sombre, l'iPhone ralentit sinon beaucoup la caméra
    /// pour éclaircir l'image, et le reflet saccade.
    private func holdFrameRate(_ camera: AVCaptureDevice) {
        let supported = camera.activeFormat.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= 24 && $0.maxFrameRate >= 30 }
        guard supported, (try? camera.lockForConfiguration()) != nil else { return }
        camera.activeVideoMinFrameDuration = CMTime(value: 1, timescale: 30)
        camera.activeVideoMaxFrameDuration = CMTime(value: 1, timescale: 24)
        camera.unlockForConfiguration()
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
        // L'instant de l'image est pris à l'arrivée, avant la compression dont la durée varie.
        let time = CACurrentMediaTime()
        // Le direct d'abord : il ne doit jamais attendre la compression.
        showLive(sampleBuffer, size: CGSize(width: CVPixelBufferGetWidth(pixelBuffer), height: CVPixelBufferGetHeight(pixelBuffer)))
        let image = CIImage(cvPixelBuffer: pixelBuffer)
        let quality = CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String)
        let options: [CIImageRepresentationOption: Any] = [quality: 0.6]
        guard let data = ciContext.jpegRepresentation(of: image, colorSpace: colorSpace, options: options) else { return }
        store.append(StoredFrame(time: time, jpeg: data))
    }
}
