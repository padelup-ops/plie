import XCTest
import simd
@testable import Holofold

/// Le rendu en deux images : deux caméras indépendantes, une disparité qui découle de la géométrie, et des
/// réglages de profondeur qui restent dans des bornes sûres.
final class StereoTests: XCTestCase {
    private let layout = Layout(width: 0.07, wallHeight: 0.15, floorDepth: 0, lift: .pi / 2)
    private let screen = Rig.window(width: 0.07, height: 0.15)
    private let middle = SIMD3<Float>(0, 0.075, 0)

    /// Des réglages qui laissent l'écart naturel des yeux pour la scène d'essai (pas de réduction automatique).
    private var natural: DepthControls {
        var c = DepthControls()
        c.maxParallax = 4
        return c
    }

    private func seen(_ eyes: EyeGeometry) -> PerspectiveResult {
        PerspectiveResult(eyes: eyes, mono: eyes.center, tracked: true, source: .measured, lead: 0)
    }

    private func frame(center: SIMD3<Float>, interocular: Float = 0.063, controls: DepthControls? = nil,
                       stereo: Bool = true, depths: ClosedRange<Float> = -0.02...0.2) -> SpatialFrame {
        let eyes = EyeGeometry(center: center, half: SIMD3<Float>(interocular / 2, 0, 0))
        return StereoRenderingEngine.frame(layout: layout, lift: .pi / 2, perspective: seen(eyes), controls: controls ?? natural,
                                           stereo: stereo, depths: depths, pivot: SIMD3<Float>(0, 0.05, -0.03))
    }

    // 13. Bien en face, les deux champs de vision sont le miroir l'un de l'autre.
    func testLeftAndRightAreSymmetric() {
        let f = frame(center: middle + SIMD3<Float>(0, 0, 0.4))
        XCTAssertEqual(f.baselineScale, 1, accuracy: 1e-5)
        XCTAssertEqual(f.stereo.interocularDistance, 0.063, accuracy: 1e-6)
        XCTAssertEqual(f.left.position.x, -0.0315, accuracy: 1e-6)
        XCTAssertEqual(f.right.position.x, 0.0315, accuracy: 1e-6)
        let l = f.left.wall.frustum, r = f.right.wall.frustum
        XCTAssertEqual(l.left, -r.right, accuracy: 1e-7)
        XCTAssertEqual(l.right, -r.left, accuracy: 1e-7)
        XCTAssertEqual(l.bottom, r.bottom, accuracy: 1e-7)
        XCTAssertEqual(l.top, r.top, accuracy: 1e-7)
        XCTAssertEqual(f.eyeDistance, 0.4, accuracy: 1e-6)
    }

    /// Chaque œil a sa caméra : sa place, sa matrice de vue, sa projection. Ce n'est pas une image décalée.
    func testEachEyeHasItsOwnCamera() {
        let f = frame(center: middle + SIMD3<Float>(0, 0, 0.4))
        XCTAssertEqual(f.left.side, .left)
        XCTAssertEqual(f.right.side, .right)
        XCTAssertEqual(f.mono.side, .center)
        XCTAssertLessThan(f.left.position.x, f.right.position.x)
        XCTAssertNotEqual(f.left.wall.view.columns.3.x, f.right.wall.view.columns.3.x)
        // Le terme hors axe de la projection vaut (r + l) / (r − l) : l'écart des caméras divisé par la largeur
        // de l'écran, de signe opposé pour les deux yeux, nul pour la vue du milieu.
        XCTAssertEqual(f.left.wall.projection.columns.2.x, 0.0315 * 2 / 0.07, accuracy: 1e-4)
        XCTAssertEqual(f.right.wall.projection.columns.2.x, -0.0315 * 2 / 0.07, accuracy: 1e-4)
        XCTAssertEqual(f.mono.wall.projection.columns.2.x, 0, accuracy: 1e-5)
        // Les deux projections ont la même ouverture : seul leur axe diffère.
        XCTAssertEqual(f.left.wall.projection.columns.0.x, f.right.wall.projection.columns.0.x, accuracy: 1e-5)
    }

    // 14. Déplacer un œil ne change rien à la caméra de l'autre.
    func testEyesAreIndependent() {
        let left = middle + SIMD3<Float>(-0.03, 0, 0.4)
        let a = StereoRenderingEngine.frame(layout: layout, lift: .pi / 2,
                                            perspective: seen(EyeGeometry(left: left, right: middle + SIMD3<Float>(0.03, 0, 0.4))),
                                            controls: natural, stereo: true, depths: -0.02...0.2, pivot: middle)
        let b = StereoRenderingEngine.frame(layout: layout, lift: .pi / 2,
                                            perspective: seen(EyeGeometry(left: left, right: middle + SIMD3<Float>(0.034, 0.01, 0.42))),
                                            controls: natural, stereo: true, depths: -0.02...0.2, pivot: middle)
        XCTAssertEqual(simd_distance(a.left.position, b.left.position), 0, accuracy: 1e-6)
        XCTAssertEqual(a.left.wall.frustum.left, b.left.wall.frustum.left, accuracy: 1e-6)
        XCTAssertEqual(a.left.wall.frustum.top, b.left.wall.frustum.top, accuracy: 1e-6)
        XCTAssertGreaterThan(simd_distance(a.right.position, b.right.position), 0.005)
        XCTAssertNotEqual(a.right.wall.frustum.top, b.right.wall.frustum.top)
    }

    /// Un point du plan de l'écran se dessine au même endroit pour les deux yeux : disparité nulle.
    func testZeroParallaxOnTheScreenPlane() {
        let f = frame(center: middle + SIMD3<Float>(0.02, 0.03, 0.35))
        for point in [SIMD3<Float>(0, 0.075, 0), SIMD3<Float>(-0.03, 0.01, 0), SIMD3<Float>(0.02, 0.14, 0)] {
            let l = ProjectionMatrixBuilder.project(point, on: screen, eye: f.left.position)
            let r = ProjectionMatrixBuilder.project(point, on: screen, eye: f.right.position)
            XCTAssertEqual(l.x, r.x, accuracy: 1e-4)
            XCTAssertEqual(l.y, r.y, accuracy: 1e-4)
        }
    }

    // 15. La disparité vaut b·z/(d+z), pour plusieurs écarts des yeux, plusieurs distances, plusieurs profondeurs.
    func testDisparityFollowsSimilarTriangles() {
        for b in [Float(0.055), 0.063, 0.070] {
            for d in [Float(0.3), 0.4, 0.6] {
                let left = middle + SIMD3<Float>(-b / 2, 0, d), right = middle + SIMD3<Float>(b / 2, 0, d)
                for z in [Float(-0.1), -0.03, 0.05, 0.2] {
                    // z : la profondeur derrière l'écran. Dans le monde, derrière l'écran, c'est vers les z négatifs.
                    let point = middle + SIMD3<Float>(0.01, 0.02, -z)
                    let l = ProjectionMatrixBuilder.project(point, on: screen, eye: left)
                    let r = ProjectionMatrixBuilder.project(point, on: screen, eye: right)
                    let measured = (r.x - l.x) * 0.07
                    let expected = DepthControlManager.parallax(depth: z, eyeDistance: d, baseline: b)
                    XCTAssertEqual(measured, expected, accuracy: 2e-5, "b \(b) d \(d) z \(z)")
                    // Derrière l'écran la disparité est positive, devant elle est négative (les yeux louchent).
                    XCTAssertEqual(measured > 0, z > 0)
                    // Des yeux à la même hauteur ne donnent aucun écart vertical.
                    XCTAssertEqual(l.y, r.y, accuracy: 1e-5)
                }
            }
        }
    }

    func testParallaxHelpers() {
        XCTAssertEqual(DepthControlManager.parallax(depth: 0, eyeDistance: 0.4, baseline: 0.063), 0)
        XCTAssertEqual(DepthControlManager.parallax(depth: 0.4, eyeDistance: 0.4, baseline: 0.06), 0.03, accuracy: 1e-6)
        XCTAssertEqual(DepthControlManager.degrees(parallax: 0.4, eyeDistance: 0.4), 45, accuracy: 1e-3)
        // Un point plus près que l'œil n'a pas de disparité utilisable : la valeur rendue est très négative, jamais infinie.
        let behindEye = DepthControlManager.parallax(depth: -0.5, eyeDistance: 0.4, baseline: 0.063)
        XCTAssertTrue(behindEye.isFinite)
        XCTAssertLessThan(behindEye, 0)
        // Le plan de disparité nulle est l'écran.
        XCTAssertEqual(DepthControlManager.convergenceDistance(eyeDistance: 0.37), 0.37)
    }

    /// Si la scène donnerait une disparité plus grande que la limite, les caméras sont rapprochées.
    func testBaselineIsReducedToRespectTheLimit() {
        var c = DepthControls()
        c.maxParallax = 0.5
        let f = frame(center: middle + SIMD3<Float>(0, 0, 0.4), controls: c, depths: -0.1...0.5)
        XCTAssertLessThan(f.baselineScale, 0.2)
        XCTAssertGreaterThan(f.baselineScale, 0)
        XCTAssertLessThanOrEqual(f.parallax.upperBound, 0.5 + 1e-3)
        XCTAssertGreaterThanOrEqual(f.parallax.lowerBound, -0.5 - 1e-3)
        // Le point le plus défavorable est exactement à la limite.
        XCTAssertEqual(max(abs(f.parallax.lowerBound), abs(f.parallax.upperBound)), 0.5, accuracy: 1e-2)
        // Le milieu des yeux n'a pas bougé.
        XCTAssertEqual(simd_distance(f.stereo.center, f.tracked.center), 0, accuracy: 1e-6)
        XCTAssertEqual(f.tracked.interocularDistance, 0.063, accuracy: 1e-6)
    }

    func testSeparationSetting() {
        var half = natural
        half.interocularScale = 0.5
        let a = frame(center: middle + SIMD3<Float>(0, 0, 0.4), controls: half)
        XCTAssertEqual(a.stereo.interocularDistance, 0.0315, accuracy: 1e-6)
        XCTAssertEqual(a.baselineScale, 0.5, accuracy: 1e-6)

        // À zéro, les deux caméras se confondent : plus aucun relief, et aucune valeur absurde.
        var none = natural
        none.interocularScale = 0
        let b = frame(center: middle + SIMD3<Float>(0, 0, 0.4), controls: none)
        XCTAssertEqual(simd_distance(b.left.position, b.right.position), 0, accuracy: 1e-7)
        XCTAssertEqual(b.parallax.lowerBound, 0, accuracy: 1e-6)
        XCTAssertEqual(b.parallax.upperBound, 0, accuracy: 1e-6)
        XCTAssertTrue(b.left.wall.frustum.isValid)
    }

    /// En Perspective dynamique il n'y a qu'une vue : les caméras gauche et droite ne sont pas calculées.
    func testMonoFrameHasNoStereo() {
        let f = frame(center: middle + SIMD3<Float>(0.01, 0, 0.4), stereo: false)
        XCTAssertEqual(f.baselineScale, 0)
        XCTAssertEqual(f.stereo.interocularDistance, 0)
        XCTAssertEqual(simd_distance(f.left.position, f.mono.position), 0)
        XCTAssertEqual(simd_distance(f.right.position, f.mono.position), 0)
        XCTAssertEqual(f.parallax, 0...0)
        // Les yeux suivis, eux, sont toujours là : le diagnostic les montre.
        XCTAssertEqual(f.tracked.interocularDistance, 0.063, accuracy: 1e-6)
    }

    /// iPhone Duo plié : chaque œil a une vue par moitié d'écran.
    func testCornerFrameHasTwoScreensPerEye() {
        let corner = Layout(width: 0.111, wallHeight: 0.079, floorDepth: 0.079, lift: 85 * .pi / 180)
        let eyes = EyeGeometry(center: SIMD3<Float>(0, 0.3, 0.3), half: SIMD3<Float>(0.0315, 0, 0))
        let pivot = SIMD3<Float>(0, 0.02, 0.03)
        let f = StereoRenderingEngine.frame(layout: corner, lift: corner.lift, perspective: seen(eyes), controls: natural,
                                            stereo: true, depths: -0.03...0.08, pivot: pivot)
        XCTAssertNotNil(f.floorScreen)
        XCTAssertNotNil(f.left.floor)
        XCTAssertNotNil(f.right.floor)
        XCTAssertNotNil(f.mono.floor)
        // Dans le coin, la référence est l'objet que les deux yeux regardent.
        XCTAssertEqual(f.eyeDistance, simd_length(eyes.center - pivot), accuracy: 1e-6)
        // L'image ne casse pas au pli, ni pour l'œil gauche ni pour le droit.
        guard let floor = f.floorScreen else { return }
        for eye in [f.left.position, f.right.position] {
            let onWall = ProjectionMatrixBuilder.project(SIMD3<Float>(0.02, 0, 0), on: f.wallScreen, eye: eye)
            let onFloor = ProjectionMatrixBuilder.project(SIMD3<Float>(0.02, 0, 0), on: floor, eye: eye)
            XCTAssertEqual(onWall.x, onFloor.x, accuracy: 1e-4)
        }
    }

    // Les réglages de profondeur restent dans leurs plages sûres, quoi qu'on leur donne.
    func testDepthControlsAreClamped() {
        var c = DepthControls()
        c.depthIntensity = 9
        c.interocularScale = -1
        c.convergenceShift = 1
        c.virtualCameraDistance = .nan
        c.maxParallax = 90
        c.nearPlane = 0
        c.farPlane = .infinity
        c.trackingSmoothing = 2
        c.perspectiveSensitivity = 0
        let safe = c.clamped
        XCTAssertEqual(safe.depthIntensity, DepthControls.Range.depthIntensity.upperBound)
        XCTAssertEqual(safe.interocularScale, 0)
        XCTAssertEqual(safe.convergenceShift, DepthControls.Range.convergenceShift.upperBound)
        XCTAssertEqual(safe.virtualCameraDistance, 0.4)
        XCTAssertEqual(safe.maxParallax, DepthControls.Range.maxParallax.upperBound)
        XCTAssertEqual(safe.nearPlane, DepthControls.Range.nearPlane.lowerBound)
        XCTAssertEqual(safe.farPlane, 6)
        XCTAssertEqual(safe.trackingSmoothing, 1)
        XCTAssertEqual(safe.perspectiveSensitivity, DepthControls.Range.perspectiveSensitivity.lowerBound)
        XCTAssertGreaterThan(safe.farPlane, safe.nearPlane)
        XCTAssertEqual(DepthControls().clamped, DepthControls())

        var tuning = Tuning()
        tuning.interocular = 3
        tuning.depthIntensity = 0
        tuning.convergence = -1
        let fromTuning = DepthControls(tuning: tuning)
        XCTAssertEqual(fromTuning.interocularScale, 1.5)
        XCTAssertEqual(fromTuning.depthIntensity, 0.25)
        XCTAssertEqual(fromTuning.convergenceShift, -0.08)
    }

    // Le mode réellement utilisé, selon l'appareil et la façon dont il est tenu.
    func testModeResolution() {
        XCTAssertFalse(RenderMode.dynamic.isStereo)
        XCTAssertTrue(RenderMode.sideBySide.isStereo && RenderMode.anaglyph.isStereo && RenderMode.lenticular.isStereo)
        XCTAssertEqual(RenderMode.allCases.count, 4)

        XCTAssertEqual(RenderingModeManager.resolve(requested: .dynamic, folded: false, metal: false),
                       RenderingModeManager.Verdict(mode: .dynamic, reason: nil))
        XCTAssertEqual(RenderingModeManager.resolve(requested: .anaglyph, folded: false, metal: true),
                       RenderingModeManager.Verdict(mode: .anaglyph, reason: nil))
        XCTAssertEqual(RenderingModeManager.resolve(requested: .anaglyph, folded: true, metal: true).mode, .anaglyph)
        XCTAssertEqual(RenderingModeManager.resolve(requested: .lenticular, folded: false, metal: true).mode, .lenticular)

        // Sans Metal, ou côte à côte sur un écran plié : retour à la vue unique, et on dit pourquoi.
        let noMetal = RenderingModeManager.resolve(requested: .anaglyph, folded: false, metal: false)
        XCTAssertEqual(noMetal.mode, .dynamic)
        XCTAssertNotNil(noMetal.reason)
        let folded = RenderingModeManager.resolve(requested: .sideBySide, folded: true, metal: true)
        XCTAssertEqual(folded.mode, .dynamic)
        XCTAssertNotNil(folded.reason)

        XCTAssertTrue(RenderingModeManager.halvesWindow(StereoOptions(mode: .sideBySide, sbsFormat: 0)))
        XCTAssertFalse(RenderingModeManager.halvesWindow(StereoOptions(mode: .sideBySide, sbsFormat: 1)))
        XCTAssertFalse(RenderingModeManager.halvesWindow(StereoOptions(mode: .anaglyph)))
    }

    func testStereoOptionsFromTuning() {
        var tuning = Tuning()
        tuning.lensLPI = 100
        tuning.sbsSeparation = 0.5
        tuning.swapEyes = true
        tuning.anaglyph = 1
        tuning.lensGap = 0
        let o = StereoOptions(tuning: tuning, mode: .lenticular)
        XCTAssertEqual(o.mode, .lenticular)
        XCTAssertEqual(o.lensPitch, 0.000254, accuracy: 1e-8)
        XCTAssertEqual(o.sbsSeparation, 0.03)
        XCTAssertEqual(o.lensGap, 0.0001)
        XCTAssertTrue(o.swapEyes)
        XCTAssertEqual(o.anaglyph, 1)
    }
}
