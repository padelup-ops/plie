import SceneKit
import SwiftUI

/// La vue 3D : la fenêtre sur la pièce. Sur l'iPhone Duo à moitié plié il y en a deux, une par moitié de l'écran :
/// la même pièce, le même œil, mais chacune a sa propre vitre, donc sa propre projection (voir `WindowRig`).
final class StageView: SCNView {
    /// La vue a changé de taille ou d'orientation.
    var onResize: ((CGSize, UIInterfaceOrientation, UIScreen) -> Void)?

    /// `deck` : la vue de la moitié couchée sur le bureau.
    init(rig: WindowRig, deck: Bool = false) {
        super.init(frame: .zero, options: nil)
        scene = rig.scene
        pointOfView = deck ? rig.deckCameraNode : rig.cameraNode
        delegate = rig
        if deck { rig.deckView = self }
        isPlaying = true
        rendersContinuously = true
        antialiasingMode = .multisampling4X
        // 120 images par seconde sur les écrans ProMotion (avec CADisableMinimumFrameDurationOnPhone), 60 ailleurs.
        preferredFramesPerSecond = 120
        backgroundColor = .black
        isUserInteractionEnabled = false
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) n'est pas utilisé") }

    /// Le rythme du dessin : 0 met la vue en pause (elle garde sa dernière image).
    var pace = 120 {
        didSet {
            guard pace != oldValue else { return }
            isPlaying = pace > 0
            rendersContinuously = pace > 0
            if pace > 0 { preferredFramesPerSecond = pace }
        }
    }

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
    /// La moitié couchée de l'iPhone Duo à moitié plié.
    var deck = false
    /// Le nombre d'images par seconde (voir `AppModel.frameRate`).
    var pace = 120

    func makeUIView(context: Context) -> StageView {
        let view = StageView(rig: model.rig, deck: deck)
        if !deck {
            view.onResize = { [weak model] size, orientation, screen in
                model?.stageResized(size, orientation: orientation, screen: screen)
            }
        }
        view.pace = pace
        return view
    }

    func updateUIView(_ view: StageView, context: Context) {
        view.pace = pace
    }
}
