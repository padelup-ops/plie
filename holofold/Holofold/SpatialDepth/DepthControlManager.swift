import Foundation
import simd

// MARK: - Les réglages de profondeur
//
// Cinq choses différentes, qu'on ne mélange pas :
// - la profondeur géométrique de la scène : où sont réellement les objets, en mètres (`depthIntensity` l'étire ou
//   l'écrase le long de l'axe de l'écran) ;
// - la disparité : l'écart, sur l'écran, entre les deux images d'un même point. Elle découle des deux caméras, de
//   leur écart (`interocularScale`) et de la profondeur du point ; elle n'est jamais ajoutée à la main ;
// - la profondeur apparente par rapport à l'écran : devant, sur, ou derrière la vitre (`convergenceShift` avance
//   ou recule l'objet) ;
// - la convergence : le plan où la disparité est nulle. Avec deux projections hors axe à travers le même écran,
//   c'est le plan de l'écran lui-même, par construction : sa distance est celle des yeux à l'écran ;
// - l'écart optique : la distance physique entre les deux images dans une visionneuse (réglage du mode côte à côte).

struct DepthControls: Equatable {
    /// La profondeur de la scène le long de l'axe de l'écran : 1, grandeur nature ; moins, un bas-relief.
    var depthIntensity: Float = 1
    /// L'écart des deux caméras par rapport à l'écart mesuré des yeux : 1, le relief naturel ; 0, plus de relief.
    var interocularScale: Float = 1
    /// De combien l'objet est avancé vers le spectateur, en mètres (négatif : reculé derrière la vitre).
    var convergenceShift: Float = 0
    /// La distance des yeux à l'écran quand on ne la mesure pas, en mètres.
    var virtualCameraDistance: Float = 0.4
    var nearPlane: Float = 0.02
    var farPlane: Float = 6
    /// La disparité la plus grande tolérée, en degrés d'angle visuel. Au-delà, l'écart des caméras est réduit.
    var maxParallax: Float = 2
    var trackingSmoothing: Float = 0.5
    var perspectiveSensitivity: Float = 1

    enum Range {
        static let depthIntensity: ClosedRange<Float> = 0.25...1.5
        static let interocularScale: ClosedRange<Float> = 0...1.5
        static let convergenceShift: ClosedRange<Float> = -0.08...0.06
        static let virtualCameraDistance: ClosedRange<Float> = 0.25...0.8
        static let nearPlane: ClosedRange<Float> = 0.005...0.05
        static let farPlane: ClosedRange<Float> = 1...20
        static let maxParallax: ClosedRange<Float> = 0.5...4
        static let trackingSmoothing: ClosedRange<Float> = 0...1
        static let perspectiveSensitivity: ClosedRange<Float> = 0.5...1.5
    }

    /// Les mêmes réglages, chacun ramené dans sa plage sûre.
    var clamped: DepthControls {
        func fit(_ v: Float, _ r: ClosedRange<Float>, _ fallback: Float) -> Float {
            v.isFinite ? max(r.lowerBound, min(r.upperBound, v)) : fallback
        }
        return DepthControls(
            depthIntensity: fit(depthIntensity, Range.depthIntensity, 1),
            interocularScale: fit(interocularScale, Range.interocularScale, 1),
            convergenceShift: fit(convergenceShift, Range.convergenceShift, 0),
            virtualCameraDistance: fit(virtualCameraDistance, Range.virtualCameraDistance, 0.4),
            nearPlane: fit(nearPlane, Range.nearPlane, 0.02),
            farPlane: fit(farPlane, Range.farPlane, 6),
            maxParallax: fit(maxParallax, Range.maxParallax, 2),
            trackingSmoothing: fit(trackingSmoothing, Range.trackingSmoothing, 0.5),
            perspectiveSensitivity: fit(perspectiveSensitivity, Range.perspectiveSensitivity, 1))
    }
}

enum DepthControlManager {
    /// L'écart, sur l'écran, entre les images gauche et droite d'un point, en mètres.
    /// - `depth` : la profondeur du point derrière l'écran (négative s'il est devant).
    /// - `eyeDistance` : la distance des yeux à l'écran.
    /// - `baseline` : l'écart entre les deux caméras.
    ///
    /// Par triangles semblables : p = b · z / (d + z). Positif derrière l'écran (les yeux divergent un peu),
    /// nul sur l'écran, négatif devant (les yeux louchent).
    static func parallax(depth z: Float, eyeDistance d: Float, baseline b: Float) -> Float {
        let reach = d + z
        guard reach > 0.0001 else { return -Float.greatestFiniteMagnitude }
        return b * z / reach
    }

    /// La même disparité, en degrés d'angle visuel pour un spectateur à `eyeDistance` de l'écran.
    static func degrees(parallax p: Float, eyeDistance d: Float) -> Float {
        guard d > 0.0001 else { return 0 }
        return atan(p / d) * 180 / .pi
    }

    /// Le plan de disparité nulle est l'écran : sa distance est celle des yeux à l'écran.
    static func convergenceDistance(eyeDistance: Float) -> Float { eyeDistance }

    /// Par combien multiplier l'écart mesuré des yeux pour placer les deux caméras : le réglage du spectateur,
    /// réduit s'il le faut pour que ni le point le plus proche ni le plus lointain de la scène ne dépasse la
    /// disparité tolérée.
    /// - `depths` : du point le plus en avant (négatif) au plus au fond (positif), par rapport à l'écran.
    static func baselineScale(_ controls: DepthControls, baseline: Float, eyeDistance: Float, depths: ClosedRange<Float>) -> Float {
        let wanted = controls.interocularScale
        guard wanted > 0, baseline > 0.0001, eyeDistance > 0.0001 else { return max(0, wanted) }
        let limit = tan(controls.maxParallax * .pi / 180) * eyeDistance
        // Devant l'écran, on ne compte pas ce qui est plus près de l'œil que les quatre cinquièmes du chemin.
        let front = max(depths.lowerBound, -eyeDistance * 0.8)
        let worst = max(abs(parallax(depth: front, eyeDistance: eyeDistance, baseline: baseline)),
                        abs(parallax(depth: depths.upperBound, eyeDistance: eyeDistance, baseline: baseline)))
        guard worst > 0.000001 else { return wanted }
        return min(wanted, limit / worst)
    }
}

extension DepthControls {
    /// Les réglages du spectateur, ramenés dans leurs plages sûres.
    init(tuning: Tuning) {
        self = DepthControls(depthIntensity: tuning.depthIntensity, interocularScale: tuning.interocular,
                             convergenceShift: tuning.convergence, virtualCameraDistance: tuning.viewDistance,
                             nearPlane: 0.02, farPlane: 6, maxParallax: tuning.maxParallax,
                             trackingSmoothing: tuning.smoothing, perspectiveSensitivity: tuning.sensitivity).clamped
    }
}
