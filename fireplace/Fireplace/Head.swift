import AVFoundation
import Vision
import UIKit

// MARK: - Le regard
//
// Une option, éteinte tant qu'on ne l'a pas demandée : le relief suit la tête. La caméra de devant dit où est le
// visage ; l'œil du dessin se met au même endroit, et le foyer se creuse comme une vraie niche quand on se penche
// d'un côté ou de l'autre, sans toucher au téléphone. L'image est regardée sur l'appareil, une douzaine de fois par
// seconde, pour y trouver un visage et rien d'autre : elle n'est ni gardée ni envoyée.
//
// Tant qu'aucun visage n'est en vue (la caméra regarde ailleurs, il fait trop sombre), c'est le gyroscope qui place
// l'œil, comme sans l'option (Motion, dans Hearth.swift).

/// Regarde par la caméra de devant où est le visage, et dit où mettre l'œil du dessin.
final class Head: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Où est l'œil : vers la droite et vers le haut, de -1 à 1 (comme Motion). Appelé sur le fil principal.
    var onEye: ((Double, Double) -> Void)?
    /// Plus de visage depuis une seconde. Appelé sur le fil principal.
    var onLost: (() -> Void)?

    /// A-t-on le droit de regarder ?
    static var allowed: Bool { AVCaptureDevice.authorizationStatus(for: .video) == .authorized }

    /// Demande la caméra (le système ne pose la question qu'une fois) et répond sur le fil principal.
    static func ask(_ done: @escaping (Bool) -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            done(true)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                DispatchQueue.main.async { done(granted) }
            }
        default:
            done(false)
        }
    }

    private let session = AVCaptureSession()
    private let output = AVCaptureVideoDataOutput()
    /// La caméra, ses images et leur lecture vivent sur ce fil : tout ce qui suit, sauf `wanted` et le sens de l'image.
    private let queue = DispatchQueue(label: "com.padelup.fireplace.head")
    private let request = VNDetectFaceRectanglesRequest()

    private var wanted = false
    /// Dit de combien tourner l'image de la caméra pour qu'elle soit à l'endroit sur l'écran qu'on regarde.
    private var level: AVCaptureDevice.RotationCoordinator?
    private var levelWatch: NSKeyValueObservation?

    private var built = false
    private var angle: CGFloat = 0
    private var lastLook = 0.0
    private var lastSeen = 0.0
    private var following = false
    /// La place du visage au repos : elle suit lentement, pour que la pose qu'on garde redevienne la vue de face.
    private var restX = 0.5
    private var restY = 0.5
    private var eyeX = 0.0
    private var eyeY = 0.0

    /// Ouvre ou referme la caméra. `layer` est l'image du feu : c'est par rapport à elle qu'on met la caméra à l'endroit.
    func watch(_ on: Bool, over layer: CALayer?) {
        guard on != wanted else { return }
        guard on else {
            wanted = false
            levelWatch?.invalidate()
            levelWatch = nil
            level = nil
            queue.async { [weak self] in
                guard let self else { return }
                if self.session.isRunning { self.session.stopRunning() }
                self.following = false
            }
            return
        }
        guard Head.allowed,
              let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else { return }
        wanted = true
        let level = AVCaptureDevice.RotationCoordinator(device: camera, previewLayer: layer)
        self.level = level
        levelWatch = level.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] level, _ in
            let angle = level.videoRotationAngleForHorizonLevelPreview
            self?.queue.async { self?.turnImage(to: angle) }
        }
        queue.async { [weak self] in
            guard let self else { return }
            if !self.built { self.build(camera) }
            guard self.built else { return }
            self.following = false
            self.lastLook = 0
            if !self.session.isRunning { self.session.startRunning() }
        }
    }

    private func build(_ camera: AVCaptureDevice) {
        guard let input = try? AVCaptureDeviceInput(device: camera) else { return }
        session.beginConfiguration()
        // Une petite image suffit pour trouver un visage.
        if session.canSetSessionPreset(.vga640x480) { session.sessionPreset = .vga640x480 }
        guard session.canAddInput(input), session.canAddOutput(output) else {
            session.commitConfiguration()
            return
        }
        session.addInput(input)
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        session.addOutput(output)
        // L'image telle que la caméra la voit, pas en miroir : qui se penche vers la droite de l'écran y part à gauche.
        if let connection = output.connection(with: .video), connection.isVideoMirroringSupported {
            connection.automaticallyAdjustsVideoMirroring = false
            connection.isVideoMirrored = false
        }
        session.commitConfiguration()
        built = true
        turnImage(to: angle)
    }

    /// Met l'image de la caméra à l'endroit par rapport à l'écran (le Duo se pose dans les deux sens).
    private func turnImage(to angle: CGFloat) {
        self.angle = angle
        guard built, let connection = output.connection(with: .video),
              connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
        // Une douzaine de regards par seconde : assez pour suivre une tête, et la batterie le sent à peine.
        guard now.isFinite, now - lastLook >= 0.075 || now < lastLook,
              let image = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let dt = lastLook > 0 ? min(max(now - lastLook, 0), 0.5) : 0.08
        lastLook = now
        try? VNImageRequestHandler(cvPixelBuffer: image, orientation: .up, options: [:]).perform([request])
        // Le plus grand visage : celui qui est devant le feu.
        guard let face = (request.results ?? []).max(by: { $0.boundingBox.width < $1.boundingBox.width }) else {
            if following, now - lastSeen > 1.0 {
                following = false
                DispatchQueue.main.async { [weak self] in self?.onLost?() }
            }
            return
        }
        // Sa place dans l'image, de 0 à 1 : de gauche à droite, et de bas en haut.
        let x = Double(face.boundingBox.midX)
        let y = Double(face.boundingBox.midY)
        if !following {
            following = true
            restX = x
            restY = y
            eyeX = 0
            eyeY = 0
        }
        lastSeen = now
        let drift = 1 - exp(-dt / 20)
        restX += (x - restX) * drift
        restY += (y - restY) * drift
        // La moitié de l'image, c'est à peu près une demi-heure d'angle de chaque côté : un tiers suffit pour voir
        // toute une joue du foyer. Dans l'image, le visage part à gauche quand on se penche vers la droite de l'écran.
        let wantedX = max(-1, min(1, (restX - x) * 3.2))
        let wantedY = max(-1, min(1, (y - restY) * 3.2))
        // Un visage se repère à quelques points près : on lisse, pour que le foyer ne tremble pas.
        let ease = 1 - exp(-dt / 0.14)
        eyeX += (wantedX - eyeX) * ease
        eyeY += (wantedY - eyeY) * ease
        let sentX = eyeX
        let sentY = eyeY
        DispatchQueue.main.async { [weak self] in self?.onEye?(sentX, sentY) }
    }
}
