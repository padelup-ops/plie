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

/// Ce que la caméra voit à l'instant, sans différé, pour la personne qui tient le téléphone (console du coach).
/// Les images viennent tout droit de `CameraEngine`, déjà remises droites.
struct LiveView: UIViewRepresentable {
    let camera: CameraEngine
    let mirrored: Bool

    final class Coordinator {
        let camera: CameraEngine
        init(camera: CameraEngine) { self.camera = camera }
    }

    func makeCoordinator() -> Coordinator { Coordinator(camera: camera) }

    func makeUIView(context: Context) -> LiveLayerView {
        let view = LiveLayerView()
        view.apply(mirrored: mirrored)
        camera.addLive(view.videoLayer)
        return view
    }

    func updateUIView(_ view: LiveLayerView, context: Context) {
        view.apply(mirrored: mirrored)
    }

    static func dismantleUIView(_ view: LiveLayerView, coordinator: Coordinator) {
        coordinator.camera.removeLive(view.videoLayer)
    }
}

final class LiveLayerView: UIView {
    let videoLayer = AVSampleBufferDisplayLayer()

    override init(frame: CGRect) {
        super.init(frame: frame)
        setUp()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        setUp()
    }

    private func setUp() {
        backgroundColor = .black
        clipsToBounds = true
        isUserInteractionEnabled = false
        videoLayer.videoGravity = .resizeAspectFill
        videoLayer.backgroundColor = UIColor.black.cgColor
        layer.addSublayer(videoLayer)
    }

    func apply(mirrored: Bool) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.setAffineTransform(mirrored ? CGAffineTransform(scaleX: -1, y: 1) : .identity)
        CATransaction.commit()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        videoLayer.bounds = CGRect(origin: .zero, size: bounds.size)
        videoLayer.position = CGPoint(x: bounds.midX, y: bounds.midY)
        CATransaction.commit()
    }
}
