import QuartzCore
import SceneKit
import XCTest
import simd
@testable import Holofold

/// Les quatre ajouts inspirés du projet libre Ghostlight : le miroir holographique, le robot, les courbes en relief,
/// le cube de test et le réglage guidé de la vue. Tout est essayé sans caméra : des contours de visage dessinés à la
/// main, un œil posé à la main, un spectateur simulé qui répond aux questions.
final class GhostlightTests: XCTestCase {
    override func tearDown() {
        ViewerEye.shared.set(nil)
        Mirror.face.set(nil)
        super.tearDown()
    }

    // MARK: Le robot

    func testTheRobotLooksTowardAPoint() {
        let ahead = Robot.gaze(toward: SIMD3<Float>(0, 0, 1))
        XCTAssertEqual(ahead.turn, 0, accuracy: 1e-5)
        XCTAssertEqual(ahead.nod, 0, accuracy: 1e-5)
        XCTAssertEqual(Robot.gaze(toward: SIMD3<Float>(0.5, 0, 1)).turn, atan(0.5), accuracy: 1e-4)
        XCTAssertEqual(Robot.gaze(toward: SIMD3<Float>(-0.5, 0, 1)).turn, -atan(0.5), accuracy: 1e-4)
        XCTAssertEqual(Robot.gaze(toward: SIMD3<Float>(0, 0.2, 1)).nod, atan(0.2), accuracy: 1e-4)
        // Il ne se dévisse pas la tête.
        XCTAssertEqual(Robot.gaze(toward: SIMD3<Float>(5, 0, 1)).turn, Robot.turnLimit, accuracy: 1e-5)
        XCTAssertEqual(Robot.gaze(toward: SIMD3<Float>(-5, 0, 1)).turn, -Robot.turnLimit, accuracy: 1e-5)
        XCTAssertEqual(Robot.gaze(toward: SIMD3<Float>(0, 3, 1)).nod, Robot.nodLimit, accuracy: 1e-5)
        XCTAssertEqual(Robot.gaze(toward: SIMD3<Float>(0, -3, 1)).nod, -Robot.nodLimit, accuracy: 1e-5)
        // Un point illisible ou confondu avec la tête la laisse droite.
        for point in [SIMD3<Float>(.nan, 0, 1), SIMD3<Float>(0, .infinity, 1), SIMD3<Float>(0, 0, 0)] {
            let none = Robot.gaze(toward: point)
            XCTAssertEqual(none.turn, 0)
            XCTAssertEqual(none.nod, 0)
        }
    }

    func testTheRobotBlinksAndWandersWithinBounds() {
        XCTAssertEqual(Robot.lids(1), 1)
        XCTAssertEqual(Robot.lids(0.07), 0.08, accuracy: 0.01)
        XCTAssertEqual(Robot.lids(3.77), 0.08, accuracy: 0.02)
        for i in 0..<400 {
            let t = Float(i) * 0.05
            XCTAssertGreaterThanOrEqual(Robot.lids(t), 0.08)
            XCTAssertLessThanOrEqual(Robot.lids(t), 1)
            let rest = Robot.idle(t)
            XCTAssertLessThanOrEqual(abs(rest.turn), 0.7001)
            XCTAssertLessThanOrEqual(abs(rest.nod), 0.1001)
        }
    }

    func testTheRobotTurnsItsHeadTowardTheViewer() {
        let robot = Robot.exhibit()
        guard let head = robot.node.childNode(withName: "head", recursively: true) else { return XCTFail("pas de tête") }
        // Le spectateur est devant, à droite et plus haut : la tête tourne vers la droite et se lève.
        ViewerEye.shared.set(SIMD3<Float>(1, 1.2, 1.5))
        for i in 0...60 { robot.animate?(Float(i) * 0.05) }
        XCTAssertGreaterThan(head.eulerAngles.y, 0.3)
        XCTAssertLessThan(head.eulerAngles.x, -0.05, "le nez se lève")
        // Puis à gauche.
        ViewerEye.shared.set(SIMD3<Float>(-1, 1.2, 1.5))
        for i in 61...120 { robot.animate?(Float(i) * 0.05) }
        XCTAssertLessThan(head.eulerAngles.y, -0.3)
        // Plus personne : la tête reprend sa promenade, dans ses bornes.
        ViewerEye.shared.set(nil)
        for i in 121...240 { robot.animate?(Float(i) * 0.05) }
        XCTAssertLessThanOrEqual(abs(head.eulerAngles.y), 0.75)
        XCTAssertLessThanOrEqual(abs(head.eulerAngles.x), 0.15)
        XCTAssertNil(ViewerEye.shared.current)
    }

    // MARK: Les courbes en relief

    func testTheChartDataAreInventedAndAlwaysTheSame() {
        XCTAssertEqual(Chart.names.count, 3)
        for item in Chart.names {
            let values = Chart.series(seed: item.seed)
            XCTAssertEqual(values, Chart.series(seed: item.seed), "le même tirage à chaque lancement")
            XCTAssertEqual(values.count, Chart.count)
            XCTAssertEqual(values.first, 100)
            XCTAssertTrue(values.allSatisfy { $0.isFinite && $0 >= 20 })
        }
        XCTAssertNotEqual(Chart.series(seed: 11), Chart.series(seed: 23))
        XCTAssertEqual(Chart.series(seed: 1, count: 0).count, 2, "jamais moins de deux valeurs")
        // Les trois courbes montrées : recalculées à part, en simple précision.
        XCTAssertEqual(Chart.change(Chart.series(seed: 11)), -24.28, accuracy: 0.05)
        XCTAssertEqual(Chart.change(Chart.series(seed: 23)), 20.52, accuracy: 0.05)
        XCTAssertEqual(Chart.change(Chart.series(seed: 5)), -11.94, accuracy: 0.05)
    }

    func testTheChartScalesAndDrawsItsCurves() {
        XCTAssertEqual(Chart.change([100, 110]), 10, accuracy: 1e-4)
        XCTAssertEqual(Chart.change([]), 0)
        XCTAssertEqual(Chart.change([0, 5]), 0)
        XCTAssertEqual(Chart.heights([1, 3, 2]), [0, 1, 0.5])
        XCTAssertEqual(Chart.heights([4, 4, 4]), [0.5, 0.5, 0.5])
        XCTAssertEqual(Chart.heights([]), [])

        // Le tracé, la tenue, l'effacement, puis on recommence.
        XCTAssertEqual(Chart.phase(0).drawn, 0)
        XCTAssertEqual(Chart.phase(1.5).drawn, 0.5, accuracy: 1e-4)
        XCTAssertEqual(Chart.phase(1.5).light, 1)
        XCTAssertEqual(Chart.phase(6).drawn, 1)
        XCTAssertEqual(Chart.phase(6).light, 1)
        XCTAssertEqual(Chart.phase(12.5).drawn, 1)
        XCTAssertEqual(Chart.phase(12.5).light, 0.5, accuracy: 1e-4)
        XCTAssertEqual(Chart.phase(13 + 1.5).drawn, 0.5, accuracy: 1e-3)
        XCTAssertEqual(Chart.phase(-4).drawn, 0)
        XCTAssertEqual(Chart.phase(.nan).drawn, 0)
        XCTAssertEqual(Chart.phase(.nan).light, 1)

        // Dans la scène : rien de tracé au départ, tout au bout de trois secondes.
        let chart = Chart.exhibit()
        func hidden() -> Int {
            var count = 0
            chart.node.enumerateHierarchy { node, _ in if node.isHidden { count += 1 } }
            return count
        }
        chart.animate?(0)
        XCTAssertEqual(hidden(), 3 * (Chart.count - 1))
        chart.animate?(1.5)
        XCTAssertGreaterThan(hidden(), 0)
        XCTAssertLessThan(hidden(), 3 * (Chart.count - 1))
        chart.animate?(6)
        XCTAssertEqual(hidden(), 0)
        XCTAssertTrue(chart.silent)
        XCTAssertFalse(Gallery.isFree(Chart.id))
        XCTAssertFalse(Gallery.isFree(Robot.id))
    }

    // MARK: Lire un visage

    /// Un œil ou une bouche : deux coins et quatre points, deux au-dessus et deux en dessous, à `half` du milieu.
    private func lens(at centre: SIMD2<Float>, width: Float, half: Float) -> [SIMD2<Float>] {
        [SIMD2<Float>(-width / 2, 0), SIMD2<Float>(-width / 6, half), SIMD2<Float>(width / 6, half),
         SIMD2<Float>(width / 2, 0), SIMD2<Float>(width / 6, -half), SIMD2<Float>(-width / 6, -half)].map { $0 + centre }
    }

    private func turned(_ points: [SIMD2<Float>], by angle: Float, scale: Float = 1) -> [SIMD2<Float>] {
        points.map { p in
            SIMD2<Float>(p.x * cos(angle) - p.y * sin(angle), p.x * sin(angle) + p.y * cos(angle)) * scale + SIMD2<Float>(40, 25)
        }
    }

    /// Un visage dessiné à la main, en pixels, l'axe des y vers le haut comme dans les contours de Vision : les
    /// yeux à 60 pixels l'un de l'autre, la bouche 60 pixels plus bas.
    private struct Drawn {
        var leftEye: [SIMD2<Float>], rightEye: [SIMD2<Float>], inner: [SIMD2<Float>], outer: [SIMD2<Float>]
        var leftBrow: [SIMD2<Float>], rightBrow: [SIMD2<Float>]
    }

    private func drawn(leftEyeHalf: Float = 4.5, rightEyeHalf: Float = 4.5, mouthOpen: Float = 0.5, smiling: Bool = false, brow: Float = 15) -> Drawn {
        let half: Float = smiling ? 33 : 24
        let corner: Float = smiling ? 146 : 140
        let outer = [SIMD2<Float>(130 - half, corner), SIMD2<Float>(122, 146), SIMD2<Float>(130, 145), SIMD2<Float>(138, 146),
                     SIMD2<Float>(130 + half, corner), SIMD2<Float>(138, 134), SIMD2<Float>(130, 133), SIMD2<Float>(122, 134)]
        let inner = [SIMD2<Float>(112, 140), SIMD2<Float>(120, 140 + mouthOpen), SIMD2<Float>(130, 140 + mouthOpen), SIMD2<Float>(140, 140 + mouthOpen),
                     SIMD2<Float>(148, 140), SIMD2<Float>(140, 140 - mouthOpen), SIMD2<Float>(130, 140 - mouthOpen), SIMD2<Float>(120, 140 - mouthOpen)]
        func line(_ x: Float) -> [SIMD2<Float>] {
            [SIMD2<Float>(x - 12, 200 + brow), SIMD2<Float>(x, 200 + brow), SIMD2<Float>(x + 12, 200 + brow)]
        }
        return Drawn(leftEye: lens(at: SIMD2<Float>(100, 200), width: 30, half: leftEyeHalf),
                     rightEye: lens(at: SIMD2<Float>(160, 200), width: 30, half: rightEyeHalf),
                     inner: inner, outer: outer, leftBrow: line(100), rightBrow: line(160))
    }

    private func read(_ face: Drawn, turnedBy angle: Float = 0, scale: Float = 1) -> FaceExpression? {
        FaceReading.expression(leftEye: turned(face.leftEye, by: angle, scale: scale), rightEye: turned(face.rightEye, by: angle, scale: scale),
                               innerLips: turned(face.inner, by: angle, scale: scale), outerLips: turned(face.outer, by: angle, scale: scale),
                               leftBrow: turned(face.leftBrow, by: angle, scale: scale), rightBrow: turned(face.rightBrow, by: angle, scale: scale))
    }

    func testAnOutlineOpennessIsItsHeightOverItsWidth() {
        let eye = lens(at: SIMD2<Float>(50, 80), width: 30, half: 4.5)
        XCTAssertEqual(FaceReading.openness(eye, span: 0.15...0.85) ?? -1, 0.3, accuracy: 1e-3)
        // Ni la taille du visage dans l'image ni son inclinaison ne comptent.
        XCTAssertEqual(FaceReading.openness(turned(eye, by: 0.6, scale: 2.5), span: 0.15...0.85) ?? -1, 0.3, accuracy: 1e-3)
        XCTAssertEqual(FaceReading.openness(turned(eye, by: -2.2, scale: 0.4), span: 0.15...0.85) ?? -1, 0.3, accuracy: 2e-3)
        let ends = FaceReading.corners(eye)
        XCTAssertEqual(simd_distance(ends?.a ?? .zero, ends?.b ?? .zero), 30, accuracy: 1e-3)
        // Trop peu de points, ou tous au même endroit : rien.
        XCTAssertNil(FaceReading.openness([SIMD2<Float>(0, 0), SIMD2<Float>(1, 0)], span: 0...1))
        XCTAssertNil(FaceReading.openness([SIMD2<Float>](repeating: SIMD2<Float>(3, 3), count: 6), span: 0...1))
        XCTAssertNil(FaceReading.corners([SIMD2<Float>(1, 1)]))

        XCTAssertEqual(FaceReading.blink(openness: 0.30), 0)
        XCTAssertEqual(FaceReading.blink(openness: 0.18), 0.5, accuracy: 1e-4)
        XCTAssertEqual(FaceReading.blink(openness: 0.05), 1)
        XCTAssertEqual(FaceReading.blink(openness: .nan), 0)
        XCTAssertEqual(FaceReading.jaw(openness: 0.10), 0)
        XCTAssertEqual(FaceReading.jaw(openness: 0.203), 0, "un frémissement n'ouvre pas la bouche")
        XCTAssertEqual(FaceReading.jaw(openness: 0.36), 0.5, accuracy: 1e-4)
        XCTAssertEqual(FaceReading.jaw(openness: 0.9), 1)
    }

    func testAFaceAtRestExpressesNothing() {
        guard let calm = read(drawn()) else { return XCTFail("visage illisible") }
        XCTAssertEqual(calm.jaw, 0)
        XCTAssertEqual(calm.smile, 0)
        XCTAssertEqual(calm.blinkLeft, 0)
        XCTAssertEqual(calm.blinkRight, 0)
        XCTAssertEqual(calm.brow, 0)
        XCTAssertFalse(calm.measured, "d'après des contours, c'est une estimation")
    }

    func testAFaceIsReadFromItsOutlines() {
        // La bouche ouverte : 18 pixels entre les lèvres pour 48 de large.
        guard let open = read(drawn(mouthOpen: 9)) else { return XCTFail("visage illisible") }
        XCTAssertEqual(open.jaw, (18.0 / 48 - 0.2) / 0.32, accuracy: 0.02)
        XCTAssertEqual(open.smile, 0)

        // Le sourire : les coins relevés, la bouche plus large.
        guard let glad = read(drawn(smiling: true)) else { return XCTFail("visage illisible") }
        XCTAssertEqual(glad.smile, 0.57, accuracy: 0.05)
        XCTAssertEqual(glad.jaw, 0)

        // Un œil fermé : celui qui est nommé, pas l'autre.
        guard let wink = read(drawn(leftEyeHalf: 1.2)) else { return XCTFail("visage illisible") }
        XCTAssertEqual(wink.blinkLeft, 1)
        XCTAssertEqual(wink.blinkRight, 0)
        XCTAssertEqual(wink.swapped.blinkLeft, 0)
        XCTAssertEqual(wink.swapped.blinkRight, 1)
        XCTAssertEqual(wink.swapped.swapped, wink)

        // Les sourcils : levés à 24 pixels des yeux (0,40 de leur écart), froncés à 9 (0,15).
        XCTAssertEqual(read(drawn(brow: 24))?.brow ?? 0, (0.40 - 0.29) / 0.14, accuracy: 0.01)
        XCTAssertEqual(read(drawn(brow: 9))?.brow ?? 0, -(0.21 - 0.15) / 0.09, accuracy: 0.01)
        XCTAssertEqual(read(drawn(brow: 60))?.brow ?? 0, 1)
    }

    func testTheReadingDoesNotDependOnHowTheImageIsTurned() {
        let face = drawn(leftEyeHalf: 2.7, mouthOpen: 9, smiling: true, brow: 21)
        guard let straight = read(face) else { return XCTFail("visage illisible") }
        XCTAssertGreaterThan(straight.jaw, 0.1)
        XCTAssertGreaterThan(straight.smile, 0.3)
        XCTAssertEqual(straight.blinkLeft, 0.5, accuracy: 0.01)
        // L'image du capteur arrive couchée ou à l'envers selon la façon dont le téléphone est tenu.
        for angle in [Float.pi / 2, .pi, -Float.pi / 2, 0.4] {
            guard let other = read(face, turnedBy: angle, scale: 1.7) else { return XCTFail("visage illisible") }
            XCTAssertEqual(other.jaw, straight.jaw, accuracy: 0.01)
            XCTAssertEqual(other.smile, straight.smile, accuracy: 0.01)
            XCTAssertEqual(other.blinkLeft, straight.blinkLeft, accuracy: 0.01)
            XCTAssertEqual(other.blinkRight, straight.blinkRight, accuracy: 0.01)
            XCTAssertEqual(other.brow, straight.brow, accuracy: 0.01)
        }
    }

    func testAFaceWithoutEyesOrMouthIsNotRead() {
        let face = drawn()
        XCTAssertNil(FaceReading.expression(leftEye: [], rightEye: face.rightEye, innerLips: face.inner, outerLips: face.outer))
        XCTAssertNil(FaceReading.expression(leftEye: face.leftEye, rightEye: face.rightEye, innerLips: face.inner, outerLips: []))
        // Deux yeux au même endroit : ce n'est pas un visage.
        XCTAssertNil(FaceReading.expression(leftEye: face.leftEye, rightEye: face.leftEye, innerLips: face.inner, outerLips: face.outer))
        // Sans sourcils ni lèvres du dedans, le reste est lu quand même.
        let partial = FaceReading.expression(leftEye: face.leftEye, rightEye: face.rightEye, innerLips: [], outerLips: face.outer)
        XCTAssertEqual(partial?.jaw, 0)
        XCTAssertEqual(partial?.brow, 0)
    }

    // MARK: Le miroir

    func testTheMirrorForgetsAnOldFace() {
        let mirror = FaceMirror()
        XCTAssertNil(mirror.current(now: 10))
        mirror.set(FaceLook(expression: FaceExpression(jaw: 0.5), turn: 0.2, stamp: 10))
        XCTAssertEqual(mirror.current(now: 10.2)?.expression.jaw, 0.5)
        XCTAssertEqual(mirror.current(now: 10.2)?.turn, 0.2)
        XCTAssertNil(mirror.current(now: 10.5), "une mesure vieille d'une demi-seconde n'est plus montrée")
        XCTAssertNotNil(mirror.current(now: 10.5, fresh: 1))
        mirror.set(nil)
        XCTAssertNil(mirror.current(now: 10))
    }

    func testTheBustFollowsTheChangeOfPoseNotTheCameraAngle() {
        // La caméra voit le spectateur de biais : sa tenue habituelle n'est pas zéro. Le buste, lui, reste droit.
        var pose = Mirror.Pose()
        let usual = FaceLook(turn: 0.3, nod: -0.2, tilt: 0.1)
        var shown = SIMD3<Float>(0, 0, 0)
        for _ in 0..<40 { shown = pose.step(usual, dt: 0.05) }
        XCTAssertEqual(shown.x, 0, accuracy: 0.01)
        XCTAssertEqual(shown.y, 0, accuracy: 0.01)
        XCTAssertEqual(shown.z, 0.1, accuracy: 0.01, "la tête penchée se lit sur la ligne des yeux : reprise telle quelle")
        XCTAssertEqual(pose.rest?.x ?? 0, 0.3, accuracy: 1e-4)

        // Il tourne la tête de 0,4 radian : le buste suit, presque d'autant.
        for _ in 0..<20 { shown = pose.step(FaceLook(turn: 0.7, nod: -0.2, tilt: 0.1), dt: 0.05) }
        XCTAssertGreaterThan(shown.x, 0.3)
        XCTAssertLessThan(shown.x, 0.4)
        XCTAssertEqual(shown.y, 0, accuracy: 0.01)

        // Une mesure folle ne dévisse pas le buste.
        for _ in 0..<20 { shown = pose.step(FaceLook(turn: 3, nod: -3, tilt: 2), dt: 0.05) }
        XCTAssertLessThanOrEqual(shown.x, Mirror.limits.x + 1e-4)
        XCTAssertGreaterThan(shown.x, 0.6)
        XCTAssertGreaterThanOrEqual(shown.y, -Mirror.limits.y - 1e-4)
        XCTAssertLessThanOrEqual(shown.z, Mirror.limits.z + 1e-4)

        // Plus de visage : il revient droit. Une mesure illisible compte pour une absence.
        for _ in 0..<20 { shown = pose.step(nil, dt: 0.05) }
        XCTAssertEqual(simd_length(shown), 0, accuracy: 0.01)
        shown = pose.step(FaceLook(turn: .nan, nod: 0, tilt: 0), dt: 0.05)
        XCTAssertTrue(shown.x.isFinite && shown.y.isFinite && shown.z.isFinite)
        XCTAssertEqual(pose.step(nil, dt: .nan), shown, "sans durée, rien ne bouge")
    }

    func testTheLipsOpenAndSmile() {
        let closedTop = Mirror.lip(upper: true, jaw: 0, smile: 0), closedBottom = Mirror.lip(upper: false, jaw: 0, smile: 0)
        XCTAssertEqual(closedTop.count, 9)
        XCTAssertEqual(closedBottom.count, 9)
        XCTAssertGreaterThan(closedTop[4].y, closedBottom[4].y)
        XCTAssertEqual(closedTop[0].x, -closedTop[8].x, accuracy: 1e-6)
        XCTAssertEqual(closedTop[0].y, closedBottom[0].y, accuracy: 1e-6, "les deux lèvres se rejoignent aux coins")
        // La bouche ouverte écarte les lèvres ; le sourire élargit la bouche et relève ses coins.
        let openBottom = Mirror.lip(upper: false, jaw: 1, smile: 0)
        XCTAssertLessThan(openBottom[4].y, closedBottom[4].y - 0.05)
        let glad = Mirror.lip(upper: true, jaw: 0, smile: 1)
        XCTAssertGreaterThan(glad[8].x, closedTop[8].x)
        XCTAssertGreaterThan(glad[0].y, closedTop[0].y + 0.02)
        XCTAssertEqual(glad[4].y, closedTop[4].y, accuracy: 1e-6)
        XCTAssertEqual(Mirror.lip(upper: false, jaw: 7, smile: -3), Mirror.lip(upper: false, jaw: 1, smile: 0))
    }

    func testTheBustOpensItsMouthWithTheViewer() {
        let bust = Mirror.exhibit()
        XCTAssertTrue(bust.still)
        XCTAssertTrue(bust.silent)
        XCTAssertTrue(Gallery.isFree(Mirror.id))
        guard let jaw = bust.node.childNode(withName: "jaw", recursively: true),
              let head = bust.node.childNode(withName: "head", recursively: true) else { return XCTFail("pas de mâchoire") }
        // Personne : la bouche reste fermée.
        Mirror.face.set(nil)
        for i in 0...20 { bust.animate?(Float(i) * 0.05) }
        XCTAssertEqual(jaw.eulerAngles.x, 0, accuracy: 1e-4)
        // Le spectateur ouvre grand la bouche.
        for i in 21...60 {
            Mirror.face.set(FaceLook(expression: FaceExpression(jaw: 1), stamp: CACurrentMediaTime()))
            bust.animate?(Float(i) * 0.05)
        }
        XCTAssertEqual(jaw.eulerAngles.x, 0.34, accuracy: 0.01)
        // Puis il tourne la tête : le buste tourne du même côté de l'écran.
        for i in 61...80 {
            Mirror.face.set(FaceLook(turn: 0.4, stamp: CACurrentMediaTime()))
            bust.animate?(Float(i) * 0.05)
        }
        XCTAssertGreaterThan(head.eulerAngles.y, 0.25)
        XCTAssertEqual(jaw.eulerAngles.x, 0, accuracy: 0.01)
    }

    // MARK: Du suivi au miroir

    func testTheEyesKeepTheirBlinkWhenTheSourceNamesThemTheOtherWayRound() {
        let straight = AlignedFace.ordered(SIMD3<Float>(-0.03, 0, 0.4), SIMD3<Float>(0.03, 0, 0.4), forward: nil)
        XCTAssertFalse(straight.swapped)
        let crossed = AlignedFace.ordered(SIMD3<Float>(0.03, 0, 0.4), SIMD3<Float>(-0.03, 0, 0.4), forward: nil)
        XCTAssertTrue(crossed.swapped)
        XCTAssertEqual(crossed.left.x, -0.03)

        // Une mesure déjà dans le repère de l'écran, l'œil nommé « gauche » fermé.
        func face(leftAt x: Float, rightUp: Float = 0, at stamp: TimeInterval) -> FaceObservation {
            FaceObservation(leftEye: SIMD3<Float>(x, 0, 0.4), rightEye: SIMD3<Float>(-x, rightUp, 0.4), faceUp: SIMD2<Float>(0, 1),
                            forward: SIMD3<Float>(0, 0, 1), timestamp: stamp, confidence: 1, measuredDepth: true, faces: 1, lowLight: false,
                            upright: true, expression: FaceExpression(jaw: 0.6, smile: 0.2, blinkLeft: 1, blinkRight: 0, brow: 0.3, measured: true))
        }
        let engine = HeadTrackingEngine()
        engine.ingest(.face(face(leftAt: -0.032, at: 50)), now: 50)
        guard let kept = Mirror.face.current(now: 50) else { return XCTFail("le miroir n'a rien reçu") }
        XCTAssertEqual(kept.expression.jaw, 0.6)
        XCTAssertEqual(kept.expression.smile, 0.2)
        XCTAssertEqual(kept.expression.brow, 0.3)
        XCTAssertTrue(kept.expression.measured)
        XCTAssertEqual(kept.expression.blinkLeft, 1, "l'œil à gauche de l'écran est celui qui est fermé")
        XCTAssertEqual(kept.expression.blinkRight, 0)
        XCTAssertEqual(kept.tilt, 0, accuracy: 1e-3)
        XCTAssertEqual(kept.stamp, 50)

        // La même, l'œil nommé « gauche » à droite de l'écran : le clignement change de côté avec lui.
        let other = HeadTrackingEngine()
        other.ingest(.face(face(leftAt: 0.032, at: 60)), now: 60)
        guard let crossedLook = Mirror.face.current(now: 60) else { return XCTFail("le miroir n'a rien reçu") }
        XCTAssertEqual(crossedLook.expression.blinkLeft, 0)
        XCTAssertEqual(crossedLook.expression.blinkRight, 1)

        // La tête penchée : l'œil à droite de l'écran plus haut que l'autre.
        let leaning = HeadTrackingEngine()
        leaning.ingest(.face(face(leftAt: -0.032, rightUp: 0.02, at: 70)), now: 70)
        XCTAssertGreaterThan(Mirror.face.current(now: 70)?.tilt ?? 0, 0.1)

        // Une source qui ne lit pas les expressions ne touche pas au miroir.
        Mirror.face.set(nil)
        var blank = face(leftAt: -0.032, at: 80)
        blank.expression = nil
        HeadTrackingEngine().ingest(.face(blank), now: 80)
        XCTAssertNil(Mirror.face.current(now: 80))
    }

    // MARK: Le cube de test

    func testTheRulerKeepsItsFiveCentimetres() {
        XCTAssertEqual(TestCube.ruler, 0.05)
        XCTAssertEqual(TestCube.rulerLength(size: 0.1), 0.5, accuracy: 1e-6)
        XCTAssertEqual(TestCube.rulerLength(size: 0.2), 0.25, accuracy: 1e-6)
        XCTAssertEqual(TestCube.rulerLength(size: 0), 0)
        XCTAssertEqual(TestCube.rulerLength(size: -1), 0)
        XCTAssertEqual(TestCube.rulerLength(size: .nan), 0)

        let cube = TestCube.exhibit()
        XCTAssertTrue(cube.still)
        XCTAssertTrue(Gallery.isFree(TestCube.id))
        guard let ruler = cube.node.childNode(withName: "ruler", recursively: true) else { return XCTFail("pas de règle") }
        // L'objet mesure 8 cm de haut : la règle en fait les cinq huitièmes. À 12,5 cm : les deux cinquièmes.
        cube.gain = 0.08 * 0.08
        cube.animate?(0)
        XCTAssertEqual(ruler.scale.x, 0.625, accuracy: 1e-4)
        XCTAssertEqual(ruler.scale.x * 0.08, TestCube.ruler, accuracy: 1e-6)
        cube.gain = 0.125 * 0.125
        cube.animate?(1)
        XCTAssertEqual(ruler.scale.x, 0.4, accuracy: 1e-4)
        XCTAssertFalse(ruler.isHidden)
        cube.gain = 0
        cube.animate?(2)
        XCTAssertTrue(ruler.isHidden, "sans taille connue, pas de règle : mieux vaut rien qu'une fausse mesure")
    }

    // MARK: Le réglage guidé

    func testThePairSearchClosesInOnWhatTheViewerPrefers() {
        // Un spectateur qui sait ce qu'il préfère et répond sans se tromper.
        for step in [ExamStep.fold, .depth, .steady] {
            guard let fresh = step.search else { return XCTFail("pas de recherche") }
            let width = fresh.range.upperBound - fresh.range.lowerBound
            XCTAssertFalse(fresh.done)
            XCTAssertGreaterThan(fresh.spread, fresh.notice)
            for share in [0.05, 0.2, 0.4, 0.7, 0.9] as [Float] {
                let liked = fresh.range.lowerBound + width * share
                var search = fresh
                var asked = 0
                while !search.done {
                    let pair = search.pair
                    XCTAssertGreaterThanOrEqual(pair.first, fresh.range.lowerBound - 1e-4)
                    XCTAssertLessThanOrEqual(pair.second, fresh.range.upperBound + 1e-4)
                    XCTAssertGreaterThanOrEqual(pair.second - pair.first, fresh.notice * 1.2 - 1e-3, "une différence qui se voit")
                    search.prefer(first: abs(pair.first - liked) < abs(pair.second - liked))
                    asked += 1
                    XCTAssertLessThanOrEqual(asked, fresh.rounds)
                }
                XCTAssertEqual(search.asked, asked)
                XCTAssertEqual(search.best, liked, accuracy: width * 0.1, "\(step) \(share)")
                XCTAssertLessThan(search.spread, fresh.spread)
                // Une fois finie, la recherche ne bouge plus.
                let ended = search
                search.prefer(first: true)
                search.same()
                XCTAssertEqual(search, ended)
            }
        }
    }

    func testNoDifferenceEndsTheSearchBetweenTheTwo() {
        var search = PairSearch(range: -12...18, notice: 1.5, rounds: 4)
        let pair = search.pair
        XCTAssertEqual(pair.first, -5.4, accuracy: 0.2)
        XCTAssertEqual(pair.second, 11.4, accuracy: 0.2)
        search.same()
        XCTAssertTrue(search.done)
        XCTAssertTrue(search.settled)
        XCTAssertEqual(search.asked, 1)
        XCTAssertEqual(search.best, (pair.first + pair.second) / 2, accuracy: 0.3)

        // Une plage plus étroite que ce qui se remarque : les deux propositions restent dedans.
        let narrow = PairSearch(range: 0...0.05, notice: 0.1, rounds: 3)
        XCTAssertGreaterThanOrEqual(narrow.pair.first, -1e-5)
        XCTAssertLessThanOrEqual(narrow.pair.second, 0.05 + 1e-5)
        XCTAssertTrue(narrow.done, "rien à chercher")
        XCTAssertEqual(PairSearch(range: 0...1, notice: 0.1, rounds: 0).rounds, 1)
    }

    func testTheExamWalksThroughTheFourSettingsAndCanBeUndone() {
        var before = Tuning()
        before.hingeTrim = -4
        before.sensitivity = 1.3
        before.smoothing = 0.4
        var tuning = before
        var exam = ViewExam(before: before)
        XCTAssertEqual(exam.step, .direction)
        XCTAssertEqual(exam.progress, 0)
        XCTAssertEqual(exam.pair?.first, 0, "d'abord le sens d'avant l'examen")
        XCTAssertEqual(exam.pair?.second, 1)

        // Regarder la seconde proposition l'applique tout de suite ; dire qu'elle est mieux la garde.
        exam.look(1)
        exam.apply(to: &tuning)
        XCTAssertTrue(tuning.flipX)
        exam.look(0)
        exam.apply(to: &tuning)
        XCTAssertFalse(tuning.flipX)
        exam.answer(1, tuning: &tuning)
        XCTAssertTrue(tuning.flipX)
        XCTAssertEqual(exam.step, .fold)
        XCTAssertEqual(exam.lens, 0)
        XCTAssertEqual(exam.progress, 0.25)

        // L'angle du pli : « pareil » s'arrête entre les deux propositions, au milieu de la plage.
        exam.apply(to: &tuning)
        XCTAssertEqual(tuning.hingeTrim, exam.pair?.first ?? 99, accuracy: 1e-4)
        exam.answer(nil, tuning: &tuning)
        XCTAssertEqual(tuning.hingeTrim, 3, accuracy: 0.5)
        XCTAssertEqual(exam.step, .depth)

        // Le relief : passé, il reste comme avant.
        exam.look(1)
        exam.apply(to: &tuning)
        XCTAssertNotEqual(tuning.sensitivity, 1.3)
        exam.skip(tuning: &tuning)
        XCTAssertEqual(tuning.sensitivity, 1.3)
        XCTAssertEqual(exam.step, .steady)
        XCTAssertEqual(exam.progress, 0.75)

        // La stabilité : quatre réponses au plus.
        var answers = 0
        while exam.step == .steady {
            exam.answer(0, tuning: &tuning)
            exam.apply(to: &tuning)
            answers += 1
            XCTAssertLessThanOrEqual(answers, 4)
        }
        XCTAssertNil(exam.step)
        XCTAssertNil(exam.pair)
        XCTAssertEqual(exam.progress, 1)
        XCTAssertLessThan(tuning.smoothing, 0.5, "il a toujours préféré la plus basse")
        XCTAssertGreaterThanOrEqual(tuning.smoothing, 0.15)
        // Fini : répondre ou passer ne change plus rien.
        let ended = tuning
        exam.answer(1, tuning: &tuning)
        exam.skip(tuning: &tuning)
        exam.apply(to: &tuning)
        XCTAssertEqual(tuning, ended)

        // Reprendre les anciens réglages : les quatre, et seulement eux.
        tuning.roomDepth = 0.3
        exam.restore(&tuning)
        XCTAssertFalse(tuning.flipX)
        XCTAssertEqual(tuning.hingeTrim, -4)
        XCTAssertEqual(tuning.sensitivity, 1.3)
        XCTAssertEqual(tuning.smoothing, 0.4)
        XCTAssertEqual(tuning.roomDepth, 0.3)
    }

    func testTheExamNeverWritesASettingOutOfBounds() {
        var tuning = Tuning()
        ExamStep.fold.write(50, to: &tuning)
        XCTAssertEqual(tuning.hingeTrim, 20)
        ExamStep.depth.write(-3, to: &tuning)
        XCTAssertEqual(tuning.sensitivity, 0.5)
        ExamStep.steady.write(9, to: &tuning)
        XCTAssertEqual(tuning.smoothing, 1)
        ExamStep.direction.write(1, to: &tuning)
        XCTAssertTrue(tuning.flipX)
        XCTAssertEqual(ExamStep.direction.read(tuning), 1)
        XCTAssertNil(ExamStep.direction.search)
        for step in ExamStep.allCases {
            XCTAssertFalse(step.title.isEmpty)
            XCTAssertFalse(step.question.isEmpty)
        }
        // Quand le sens était déjà inversé, la première proposition est encore celle d'avant.
        var flipped = Tuning()
        flipped.flipX = true
        XCTAssertEqual(ViewExam(before: flipped).pair?.first, 1)
        XCTAssertEqual(ViewExam(before: flipped).pair?.second, 0)
    }

    // MARK: La galerie

    func testTheNewScenesAreInTheGallery() {
        for id in [Mirror.id, Robot.id, Chart.id, TestCube.id] {
            XCTAssertTrue(Gallery.all.contains { $0.id == id }, id)
            XCTAssertFalse(Gallery.build(id).node.childNodes.isEmpty, id)
        }
        // Le miroir et le cube de test sont offerts ; le robot et les courbes viennent avec Fold Holo Pro.
        XCTAssertTrue(Gallery.isFree(Mirror.id))
        XCTAssertTrue(Gallery.isFree(TestCube.id))
        XCTAssertFalse(Gallery.isFree(Robot.id))
        XCTAssertFalse(Gallery.isFree(Chart.id))
        XCTAssertEqual(Gallery.all.first?.id, Gallery.first)
    }
}
