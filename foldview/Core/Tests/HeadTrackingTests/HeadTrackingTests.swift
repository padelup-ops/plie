import XCTest
import Projection
import simd
@testable import HeadTracking

final class OneEuroFilterTests: XCTestCase {
    func testAStillHeadStaysStill() {
        var filter = OneEuroFilter(minCutoff: 1.2, beta: 22)
        for _ in 0..<50 { XCTAssertEqual(filter.step(0.3, dt: 1 / 60), 0.3, accuracy: 1e-6) }
        XCTAssertEqual(filter.speed, 0, accuracy: 1e-6)
    }

    func testJitterIsReduced() {
        var filter = OneEuroFilter(minCutoff: 1.2, beta: 22)
        var raw: Float = 0, smooth: Float = 0
        var last: Float = 0
        for i in 0..<400 {
            // Une tête immobile, mesurée avec un demi-millimètre de bruit.
            let noise: Float = (i % 2 == 0 ? 1 : -1) * 0.0005
            let out = filter.step(0.1 + noise, dt: 1 / 60)
            if i > 60 {
                raw += abs(noise * 2)
                smooth += abs(out - last)
            }
            last = out
        }
        XCTAssertLessThan(smooth, raw * 0.25)
    }

    func testAMovingHeadIsFollowedWithoutLag() {
        var filter = OneEuroFilter(minCutoff: 1.2, beta: 22)
        _ = filter.step(0, dt: 1 / 60)
        // La tête part à 30 cm par seconde.
        var out: Float = 0
        for i in 1...30 { out = filter.step(Float(i) * 0.3 / 60, dt: 1 / 60) }
        XCTAssertEqual(out, 0.15, accuracy: 0.012)
        XCTAssertEqual(filter.speed, 0.3, accuracy: 0.08)
    }

    func testResetForgetsThePast() {
        var filter = EyeFilter.camera
        _ = filter.step(Vec3(0.2, 0.1, 0.5), dt: 1 / 30)
        filter.reset()
        let out = filter.step(Vec3(-0.2, 0, 0.7), dt: 1 / 30)
        XCTAssertEqual(out.x, -0.2, accuracy: 1e-6)
        XCTAssertEqual(out.z, 0.7, accuracy: 1e-6)
    }
}

final class EyeEstimatorTests: XCTestCase {
    let size = Vec2(640, 480)
    /// Une caméra avant ordinaire : 60° de champ horizontal.
    var focal: Float { EyeEstimator.focalPixels(imageWidth: 640, horizontalFieldOfView: 60) }

    /// Les deux yeux d'un visage placé à cet endroit (repère de la caméra, mètres), projetés dans l'image.
    func eyes(at p: Vec3, spacing: Float = EyeEstimator.averageEyeSpacing) -> (Vec2, Vec2) {
        func pixel(_ q: Vec3) -> Vec2 { Vec2(q.x, q.y) / q.z * focal + size / 2 }
        return (pixel(p - Vec3(spacing / 2, 0, 0)), pixel(p + Vec3(spacing / 2, 0, 0)))
    }

    func testAverageFaceAtTheReferenceDistance() throws {
        let (l, r) = eyes(at: Vec3(0, 0, 0.55))
        let eye = try XCTUnwrap(EyeEstimator().estimate(leftEye: l, rightEye: r, imageSize: size, focalPixels: focal))
        XCTAssertEqual(eye.z, 0.55, accuracy: 1e-3)
        XCTAssertEqual(eye.x, 0, accuracy: 1e-4)
        XCTAssertEqual(eye.y, 0, accuracy: 1e-4)
    }

    func testHalfTheSizeMeansTwiceAsFar() throws {
        let (l, r) = eyes(at: Vec3(0, 0, 1.10))
        let eye = try XCTUnwrap(EyeEstimator().estimate(leftEye: l, rightEye: r, imageSize: size, focalPixels: focal))
        XCTAssertEqual(eye.z, 1.10, accuracy: 2e-3)
    }

    func testPositionOffTheAxis() throws {
        let (l, r) = eyes(at: Vec3(0.12, -0.08, 0.6))
        let eye = try XCTUnwrap(EyeEstimator().estimate(leftEye: l, rightEye: r, imageSize: size, focalPixels: focal))
        XCTAssertEqual(eye.x, 0.12, accuracy: 2e-3)
        XCTAssertEqual(eye.y, -0.08, accuracy: 2e-3)
        XCTAssertEqual(eye.z, 0.6, accuracy: 2e-3)
    }

    func testCalibrationAtFiftyFiveCentimetres() throws {
        // Des yeux plus écartés que la moyenne : sans étalonnage, on croit la personne plus près qu'elle n'est.
        let wide: Float = 0.069
        var estimator = EyeEstimator()
        let (l, r) = eyes(at: Vec3(0, 0, 0.55), spacing: wide)
        let before = try XCTUnwrap(estimator.estimate(leftEye: l, rightEye: r, imageSize: size, focalPixels: focal))
        XCTAssertLessThan(before.z, 0.52)
        estimator.calibrate(leftEye: l, rightEye: r, focalPixels: focal)
        let after = try XCTUnwrap(estimator.estimate(leftEye: l, rightEye: r, imageSize: size, focalPixels: focal))
        XCTAssertEqual(after.z, 0.55, accuracy: 1e-3)
        // Et la mesure reste juste quand elle recule.
        let (l2, r2) = eyes(at: Vec3(0.05, 0, 0.80), spacing: wide)
        let far = try XCTUnwrap(estimator.estimate(leftEye: l2, rightEye: r2, imageSize: size, focalPixels: focal))
        XCTAssertEqual(far.z, 0.80, accuracy: 2e-3)
        XCTAssertEqual(far.x, 0.05, accuracy: 2e-3)
    }

    func testAFaceTooSmallIsIgnored() {
        XCTAssertNil(EyeEstimator().estimate(leftEye: Vec2(320, 240), rightEye: Vec2(323, 240), imageSize: size, focalPixels: focal))
    }
}

final class FaceUprightTests: XCTestCase {
    func testPortraitMirrorsLeftAndRight() {
        var upright = FaceUpright()
        // Le visage est à droite dans l'image de la caméra : pour le spectateur, il est à gauche de l'écran.
        let p = upright.upright(Vec2(0.1, 0.05), faceUp: Vec2(0, 1))
        XCTAssertEqual(p.x, -0.1, accuracy: 1e-6)
        XCTAssertEqual(p.y, 0.05, accuracy: 1e-6)
        XCTAssertEqual(upright.quarter, 0)
    }

    func testLandscapeTurnsAQuarter() {
        var upright = FaceUpright()
        // Appareil couché : le haut du visage pointe vers la droite de l'image.
        let p = upright.upright(Vec2(0.1, 0), faceUp: Vec2(1, 0))
        XCTAssertEqual(upright.quarter, 1)
        // Ce qui est vers le haut du visage dans l'image est vers le haut pour le spectateur.
        XCTAssertEqual(p.y, 0.1, accuracy: 1e-6)
        XCTAssertEqual(p.x, 0, accuracy: 1e-6)
    }

    func testATiltedHeadDoesNotFlipTheView() {
        var upright = FaceUpright()
        _ = upright.upright(Vec2(0, 0), faceUp: Vec2(0, 1))
        // Tête penchée de 50° : on reste en portrait.
        _ = upright.upright(Vec2(0, 0), faceUp: Vec2(sin(50 * Float.pi / 180), cos(50 * Float.pi / 180)))
        XCTAssertEqual(upright.quarter, 0)
        // Tête couchée à 80° : là, c'est bien l'appareil qui a tourné.
        _ = upright.upright(Vec2(0, 0), faceUp: Vec2(sin(80 * Float.pi / 180), cos(80 * Float.pi / 180)))
        XCTAssertEqual(upright.quarter, 1)
    }

    func testSeenFromBelowNeverMakesAHalfTurn() {
        var upright = FaceUpright()
        upright.seenFromBelow = true
        _ = upright.upright(Vec2(0, 0), faceUp: Vec2(0, 1))
        _ = upright.upright(Vec2(0, 0), faceUp: Vec2(0, -1))
        XCTAssertEqual(upright.quarter, 0)
        upright.seenFromBelow = false
        _ = upright.upright(Vec2(0, 0), faceUp: Vec2(0, -1))
        XCTAssertEqual(upright.quarter, 2)
    }
}

final class CameraMountTests: XCTestCase {
    func assertEqual(_ a: Vec3, _ b: Vec3, accuracy: Float = 1e-5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.x, b.x, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(a.y, b.y, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(a.z, b.z, accuracy: accuracy, file: file, line: line)
    }

    func testCameraAtTheTopOfAnUprightScreen() {
        let pose = ScreenPose.upright
        let quad = pose.quad(width: 0.07, height: 0.15)
        let mount = CameraMount.onEdge(.top, width: 0.07, height: 0.15, inset: 0)
        // Les yeux sont pile dans l'axe de la caméra, à 50 cm : ils sont donc à la hauteur du haut de l'écran.
        assertEqual(mount.roomEye(measured: Vec3(0, 0, 0.5), pose: pose, quad: quad), Vec3(0, 0.15, 0.5))
        // 10 cm à droite et 5 cm sous la caméra.
        assertEqual(mount.roomEye(measured: Vec3(0.10, -0.05, 0.5), pose: pose, quad: quad), Vec3(0.10, 0.10, 0.5))
    }

    func testCameraOnAScreenLeaningBack() {
        let e: Float = 60 * .pi / 180
        let pose = ScreenPose(elevation: e)
        let quad = pose.quad(width: 0.14, height: 0.10)
        let mount = CameraMount.window(offset: .zero)
        // Dans l'axe de l'écran, à 50 cm : l'œil est au-dessus du centre de l'écran, le long de sa normale.
        let eye = mount.roomEye(measured: Vec3(0, 0, 0.5), pose: pose, quad: quad)
        assertEqual(eye, quad.center + quad.normal * 0.5)
        XCTAssertEqual(eye.y, 0.05 * sin(e) + 0.5 * cos(e), accuracy: 1e-5)
    }

    func testCameraOnTheDeckLooksAtTheCeiling() {
        let pose = ScreenPose(elevation: 70 * .pi / 180)
        let quad = pose.quad(width: 0.14, height: 0.10)
        let mount = CameraMount.deck(lateral: 0, fromHinge: 0.08)
        // Le visage est 40 cm au-dessus de la caméra, 45 cm en avant (donc à l'opposé de la pliure) et 5 cm à droite.
        let eye = mount.roomEye(measured: Vec3(0.05, -0.45, 0.40), pose: pose, quad: quad)
        assertEqual(eye, Vec3(0.05, 0.40, 0.53))
    }

    func testAdjustments() {
        let adjust = EyeAdjustment(distanceScale: 1.2, center: Vec2(0.01, -0.02), strength: 1)
        assertEqual(adjust.applied(to: Vec3(0.1, 0.05, 0.5)), Vec3(0.13, 0.04, 0.6))
        // Force à zéro : l'œil reste à sa place de repos, sauf en distance.
        let still = EyeAdjustment(strength: 0)
        assertEqual(still.amplified(Vec3(0.2, 0.3, 0.7), around: Vec3(0, 0.1, 0.5), screenNormal: Vec3(0, 0, 1)), Vec3(0, 0.1, 0.7))
        // Force doublée : l'écart sur les côtés double.
        let strong = EyeAdjustment(strength: 2)
        assertEqual(strong.amplified(Vec3(0.2, 0.3, 0.7), around: Vec3(0, 0.1, 0.5), screenNormal: Vec3(0, 0, 1)), Vec3(0.4, 0.5, 0.7))
    }
}

final class TrackedEyeTests: XCTestCase {
    /// Dans le repère du spectateur, x va vers sa droite : son œil droit est celui dont le x est le plus grand,
    /// quel que soit l'ordre dans lequel la caméra donne les deux yeux.
    func testPicksTheRightPointOfView() {
        let a = Vec3(-0.03, 0.02, 0.5), b = Vec3(0.033, 0.02, 0.52)
        XCTAssertEqual(TrackedEye.both.pick(a, b).x, 0.0015, accuracy: 1e-6)
        XCTAssertEqual(TrackedEye.left.pick(a, b), a)
        XCTAssertEqual(TrackedEye.left.pick(b, a), a)
        XCTAssertEqual(TrackedEye.right.pick(a, b), b)
        XCTAssertEqual(TrackedEye.right.pick(b, a), b)
    }

    func testSmoothingOnlyChangesTheFilterAtRest() {
        let base = EyeFilter.camera
        XCTAssertEqual(base.tuned(smoothing: 0.5).minCutoff, base.minCutoff, accuracy: 1e-6)
        XCTAssertEqual(base.tuned(smoothing: 1).minCutoff, base.minCutoff / 2, accuracy: 1e-6)
        XCTAssertEqual(base.tuned(smoothing: 0).minCutoff, base.minCutoff * 2, accuracy: 1e-6)
        XCTAssertEqual(base.tuned(smoothing: 1).beta, base.beta)
    }
}
