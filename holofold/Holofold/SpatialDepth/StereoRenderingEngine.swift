import Foundation
import simd

// MARK: - Les vues d'une image

/// Tout ce qu'il faut pour dessiner une image : les écrans, la caméra de la vue unique, et les deux caméras
/// gauche et droite. Les deux vues restent séparées jusqu'à la sortie (`StereoOutput`) : c'est elle, et elle seule,
/// qui décide s'il faut les poser côte à côte, les mêler en rouge et cyan, ou les remettre telles quelles à une optique.
struct SpatialFrame {
    var wallScreen: ScreenRect
    var floorScreen: ScreenRect?
    /// La vue unique du mode Perspective dynamique.
    var mono: EyeCamera
    /// LeftEyeCamera et RightEyeCamera.
    var left: EyeCamera
    var right: EyeCamera
    /// Les yeux du spectateur tels qu'ils sont suivis, dans le monde.
    var tracked: EyeGeometry
    /// Les yeux occupés par les deux caméras, après les réglages de profondeur.
    var stereo: EyeGeometry
    /// Le rapport entre l'écart des caméras et l'écart des yeux.
    var baselineScale: Float
    /// La distance du milieu des yeux au plan de disparité nulle, en mètres.
    var eyeDistance: Float
    /// La disparité du point le plus en avant et du point le plus au fond, en degrés (négatif : devant l'écran).
    var parallax: ClosedRange<Float>
    var isTracked: Bool
    var source: EyeSource?
    var lead: Float
    /// Le point autour duquel on regarde l'objet, et l'étendue de la scène par rapport au plan de référence.
    var pivot: SIMD3<Float>
    var depths: ClosedRange<Float>
}

enum StereoRenderingEngine {
    /// Les caméras de l'image en cours.
    /// - `stereo` : faux en mode Perspective dynamique, où les deux caméras ne servent pas : on ne les calcule pas.
    /// - `depths` : l'étendue de la scène par rapport au plan de référence (voir `SceneManager.depths`).
    static func frame(layout: Layout, lift: Float, perspective: PerspectiveResult, controls: DepthControls,
                      stereo: Bool, depths: ClosedRange<Float>, pivot: SIMD3<Float>) -> SpatialFrame {
        let screens = Rig.screens(layout, lift: lift)
        let near = controls.nearPlane, far = controls.farPlane
        let mono = StereoCameraController.camera(.center, eye: perspective.mono, screens: screens, near: near, far: far)
        // Derrière une vitre seule, la disparité est nulle sur l'écran. Dans le coin il y a deux écrans : on
        // raisonne par rapport à l'objet, que les deux yeux regardent.
        let center = perspective.eyes.center
        let distance = layout.corner ? simd_length(center - pivot) : max(FrustumCalculator.minimumDistance, screens.wall.distance(to: center))

        guard stereo else {
            return SpatialFrame(wallScreen: screens.wall, floorScreen: screens.floor, mono: mono, left: mono, right: mono,
                                tracked: perspective.eyes, stereo: EyeGeometry(center: center, half: SIMD3<Float>(0, 0, 0)),
                                baselineScale: 0, eyeDistance: distance, parallax: 0...0,
                                isTracked: perspective.tracked, source: perspective.source, lead: perspective.lead,
                            pivot: pivot, depths: depths)
        }
        let placed = StereoCameraController.eyes(tracked: perspective.eyes, controls: controls, eyeDistance: distance, depths: depths)
        let left = StereoCameraController.camera(.left, eye: placed.eyes.left, screens: screens, near: near, far: far)
        let right = StereoCameraController.camera(.right, eye: placed.eyes.right, screens: screens, near: near, far: far)
        let baseline = placed.eyes.interocularDistance
        let front = DepthControlManager.parallax(depth: max(depths.lowerBound, -distance * 0.8), eyeDistance: distance, baseline: baseline)
        let back = DepthControlManager.parallax(depth: depths.upperBound, eyeDistance: distance, baseline: baseline)
        let low = DepthControlManager.degrees(parallax: front, eyeDistance: distance)
        let high = DepthControlManager.degrees(parallax: back, eyeDistance: distance)
        return SpatialFrame(wallScreen: screens.wall, floorScreen: screens.floor, mono: mono, left: left, right: right,
                            tracked: perspective.eyes, stereo: placed.eyes, baselineScale: placed.scale,
                            eyeDistance: distance, parallax: min(low, high)...max(low, high),
                            isTracked: perspective.tracked, source: perspective.source, lead: perspective.lead,
                            pivot: pivot, depths: depths)
    }
}
