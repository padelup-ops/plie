import SceneKit
import SwiftUI

/// La vue 3D : la fenêtre sur la pièce.
final class StageView: SCNView {
    /// La vue a changé de taille ou d'orientation.
    var onResize: ((CGSize, UIInterfaceOrientation, UIScreen) -> Void)?

    init(rig: WindowRig) {
        super.init(frame: .zero, options: nil)
        scene = rig.scene
        pointOfView = rig.cameraNode
        delegate = rig
        isPlaying = true
        rendersContinuously = true
        antialiasingMode = .multisampling4X
        // 120 images par seconde sur les écrans ProMotion (avec CADisableMinimumFrameDurationOnPhone), 60 ailleurs.
        preferredFramesPerSecond = 120
        backgroundColor = .black
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) n'est pas utilisé") }

    override func layoutSubviews() {
        super.layoutSubviews()
        report()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        report()
    }

    private func report() {
        guard bounds.width > 20, bounds.height > 20, let scene = window?.windowScene else { return }
        onResize?(bounds.size, scene.interfaceOrientation, scene.screen)
    }
}

struct Stage: UIViewRepresentable {
    let model: AppModel

    func makeUIView(context: Context) -> StageView {
        let view = StageView(rig: model.rig)
        view.onResize = { [weak model] size, orientation, screen in
            model?.stageResized(size, orientation: orientation, screen: screen)
        }
        return view
    }

    func updateUIView(_ view: StageView, context: Context) {}
}
