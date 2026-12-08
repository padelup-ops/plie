import Foundation
import simd

// MARK: - Les deux caméras

/// Une caméra virtuelle par œil. Chacune a sa place, sa matrice de vue, sa projection et son champ de vision
/// propres, calculés à partir de la position réelle de cet œil devant l'écran. Ce n'est pas une caméra dupliquée
/// puis décalée d'une valeur arbitraire : les deux regardent à travers le même rectangle physique, depuis deux
/// endroits différents.
struct EyeCamera {
    enum Side: String {
        case center, left, right
    }

    var side: Side
    /// L'œil, dans le monde.
    var position: SIMD3<Float>
    /// La vue de l'écran entier, ou de la moitié relevée de l'iPhone Duo plié.
    var wall: EyeView
    /// La vue de la moitié posée à plat, s'il y en a une.
    var floor: EyeView?
}

enum StereoCameraController {
    /// Les yeux que les caméras vont occuper : ceux du spectateur, rapprochés ou écartés selon les réglages de
    /// profondeur, sans jamais dépasser la disparité tolérée. Le milieu ne bouge pas.
    static func eyes(tracked: EyeGeometry, controls: DepthControls, eyeDistance: Float,
                     depths: ClosedRange<Float>) -> (eyes: EyeGeometry, scale: Float) {
        let scale = DepthControlManager.baselineScale(controls, baseline: tracked.interocularDistance,
                                                      eyeDistance: eyeDistance, depths: depths)
        return (EyeGeometry(center: tracked.center, half: tracked.half * scale), scale)
    }

    /// La caméra d'un œil : une projection hors axe par écran.
    static func camera(_ side: EyeCamera.Side, eye: SIMD3<Float>, screens: (wall: ScreenRect, floor: ScreenRect?),
                       near: Float, far: Float) -> EyeCamera {
        EyeCamera(side: side, position: eye,
                  wall: ProjectionMatrixBuilder.eyeView(screen: screens.wall, eye: eye, near: near, far: far),
                  floor: screens.floor.map { ProjectionMatrixBuilder.eyeView(screen: $0, eye: eye, near: near, far: far) })
    }
}
