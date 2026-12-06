import AVFoundation
import SwiftUI
import UIKit

// MARK: - L'image du passé

/// Montre l'image choisie par `Replay`. `mirrored` la retourne comme un miroir, `fill` remplit le cadre
/// (sinon l'image entière est visible, avec des bandes noires).
struct ReplayView: UIViewRepresentable {
    let replay: Replay
    let mirrored: Bool
    let fill: Bool

    final class Coordinator {
        let replay: Replay
        init(replay: Replay) { self.replay = replay }
    }

    func makeCoordinator() -> Coordinator { Coordinator(replay: replay) }

    func makeUIView(context: Context) -> ReplayLayerView {
        let view = ReplayLayerView()
        view.apply(mirrored: mirrored, fill: fill)
        replay.attach(view.imageLayer)
        return view
    }

    func updateUIView(_ view: ReplayLayerView, context: Context) {
        view.apply(mirrored: mirrored, fill: fill)
    }

    static func dismantleUIView(_ view: ReplayLayerView, coordinator: Coordinator) {
        coordinator.replay.detach(view.imageLayer)
    }
}

final class ReplayLayerView: UIView {
    let imageLayer = CALayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .black
        clipsToBounds = true
        isUserInteractionEnabled = false
        imageLayer.backgroundColor = UIColor.black.cgColor
        imageLayer.masksToBounds = true
        layer.addSublayer(imageLayer)
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        layer.addSublayer(imageLayer)
    }

    func apply(mirrored: Bool, fill: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.contentsGravity = fill ? .resizeAspectFill : .resizeAspect
        imageLayer.setAffineTransform(mirrored ? CGAffineTransform(scaleX: -1, y: 1) : .identity)
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        imageLayer.bounds = CGRect(origin: .zero, size: bounds.size)
        imageLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }
}

// MARK: - Le direct

/// L'aperçu de la caméra, sans différé, pour la personne qui tient le téléphone (console du coach).
/// `token` change quand la caméra vient d'être réglée, pour recaler la rotation de l'image.
struct LivePreview: UIViewRepresentable {
    let session: AVCaptureSession
    let token: Int

    func makeUIView(context: Context) -> PreviewLayerView {
        let view = PreviewLayerView()
        view.backgroundColor = .black
        view.isUserInteractionEnabled = false
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ view: PreviewLayerView, context: Context) {
        view.attachRotationIfNeeded()
    }
}

final class PreviewLayerView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    var previewLayer: AVCaptureVideoPreviewLayer {
        // La classe de la couche est fixée juste au-dessus.
        // swiftlint:disable:next force_cast
        layer as! AVCaptureVideoPreviewLayer
    }

    private var coordinator: AVCaptureDevice.RotationCoordinator?
    private var observation: NSKeyValueObservation?
    private weak var observedDevice: AVCaptureDevice?

    override func layoutSubviews() {
        super.layoutSubviews()
        attachRotationIfNeeded()
    }

    /// Suit la rotation de l'objectif en service ; à rappeler quand l'objectif change.
    func attachRotationIfNeeded() {
        guard let device = previewLayer.session?.inputs
                .compactMap({ $0 as? AVCaptureDeviceInput })
                .first(where: { $0.device.hasMediaType(.video) })?
                .device,
              device !== observedDevice else { return }
        observedDevice = device
        let newCoordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
        coordinator = newCoordinator
        observation = newCoordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak self] coordinator, _ in
            let angle = coordinator.videoRotationAngleForHorizonLevelPreview
            DispatchQueue.main.async {
                guard let connection = self?.previewLayer.connection,
                      connection.isVideoRotationAngleSupported(angle) else { return }
                connection.videoRotationAngle = angle
            }
        }
    }
}
