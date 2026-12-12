import XCTest
import simd
@testable import Holofold

/// Le suivi : des mesures d'une source jusqu'à la position lissée des deux yeux, sans caméra. Les mesures sont
/// écrites à la main ou viennent de la source simulée.
final class TrackingTests: XCTestCase {
    /// Un visage dans le repère du capteur (x vers la droite de l'image, y vers le haut de l'image, z = distance).
    private func face(center: SIMD3<Float>, interocular: Float = 0.064, at stamp: TimeInterval, measured: Bool = true,
                      up: SIMD2<Float> = SIMD2<Float>(0, 1), confidence: Float = 1, lowLight: Bool = false) -> FaceObservation {
        let across = SIMD3<Float>(up.y, -up.x, 0) * (interocular / 2)
        return FaceObservation(leftEye: center + across, rightEye: center - across, faceUp: up, forward: SIMD3<Float>(0, 0, 1),
                               timestamp: stamp, confidence: confidence, measuredDepth: measured, faces: 1, lowLight: lowLight,
                               upright: false)
    }

    // MARK: Les repères

    /// L'œil gauche du spectateur est celui qui est à gauche de l'écran, quel que soit le nom que la source lui donne.
    func testEyesAreOrderedByGeometryNotByName() {
        var first = EyePositionEstimator()
        let seen = face(center: SIMD3<Float>(0, 0, 0.4), at: 1)
        guard let a = first.estimate(seen) else { return XCTFail("mesure refusée") }
        XCTAssertLessThan(a.eyes.left.x, a.eyes.right.x)
        XCTAssertEqual(a.eyes.left.x, -0.032, accuracy: 1e-5)
        XCTAssertEqual(a.eyes.right.x, 0.032, accuracy: 1e-5)

        var swapped = seen
        swapped.leftEye = seen.rightEye
        swapped.rightEye = seen.leftEye
        var second = EyePositionEstimator()
        guard let b = second.estimate(swapped) else { return XCTFail("mesure refusée") }
        XCTAssertEqual(simd_distance(a.eyes.left, b.eyes.left), 0, accuracy: 1e-6)
        XCTAssertEqual(simd_distance(a.eyes.right, b.eyes.right), 0, accuracy: 1e-6)
        XCTAssertEqual(a.eyes.interocularDistance, simd_distance(a.eyes.left, a.eyes.right), accuracy: 1e-7)
        XCTAssertEqual(simd_distance(a.eyes.center, (a.eyes.left + a.eyes.right) * 0.5), 0, accuracy: 1e-7)
    }

    /// La caméra regarde le spectateur : ce qui est à droite dans son image est à gauche de l'écran.
    /// Les coordonnées du capteur ne sont donc jamais prises telles quelles pour des coordonnées d'écran.
    func testSensorFrameIsMirroredIntoTheScreenFrame() {
        var estimator = EyePositionEstimator()
        guard let s = estimator.estimate(face(center: SIMD3<Float>(0.05, 0.02, 0.4), at: 1)) else { return XCTFail("mesure refusée") }
        XCTAssertEqual(s.eyes.center.x, -0.05, accuracy: 1e-6)
        XCTAssertEqual(s.eyes.center.y, 0.02, accuracy: 1e-6)
        XCTAssertEqual(s.eyes.center.z, 0.4, accuracy: 1e-6)
    }

    /// Appareil tenu droit, couché d'un côté, tête en bas, couché de l'autre : ce qui va vers le front dans
    /// l'image va toujours vers le haut de l'écran.
    func testQuarterTurns() {
        let ups = [SIMD2<Float>(0, 1), SIMD2<Float>(1, 0), SIMD2<Float>(0, -1), SIMD2<Float>(-1, 0)]
        for (quarter, up) in ups.enumerated() {
            var converter = CoordinateConverter()
            converter.settle(faceUp: up)
            XCTAssertEqual(converter.quarter, quarter)
            let p = converter.turned(up * 0.05)
            XCTAssertEqual(p.x, 0, accuracy: 1e-6)
            XCTAssertEqual(p.y, 0.05, accuracy: 1e-6)

            // Et les deux yeux restent à l'horizontale de l'écran, le gauche à gauche.
            var estimator = EyePositionEstimator()
            guard let s = estimator.estimate(face(center: SIMD3<Float>(0, 0, 0.4), at: 1, up: up)) else { return XCTFail("mesure refusée") }
            XCTAssertEqual(s.eyes.left.y, s.eyes.right.y, accuracy: 1e-6)
            XCTAssertEqual(s.eyes.right.x - s.eyes.left.x, 0.064, accuracy: 1e-5)
        }
    }

    /// Une tête penchée ne fait pas basculer la vue : il faut un signal net pour changer de quart de tour.
    func testQuarterTurnNeedsAClearSignal() {
        func leaning(_ degrees: Float) -> SIMD2<Float> {
            SIMD2<Float>(sin(degrees * .pi / 180), cos(degrees * .pi / 180))
        }
        var converter = CoordinateConverter()
        converter.settle(faceUp: leaning(40))
        XCTAssertEqual(converter.quarter, 0)
        converter.settle(faceUp: leaning(60))
        XCTAssertEqual(converter.quarter, 0)
        converter.settle(faceUp: leaning(70))
        XCTAssertEqual(converter.quarter, 1)
        // Un vecteur nul ne dit rien : rien ne change.
        converter.settle(faceUp: SIMD2<Float>(0, 0))
        XCTAssertEqual(converter.quarter, 1)

        // Vu d'en dessous (iPhone Duo plié), un demi-tour apparent n'en est pas un.
        var below = CoordinateConverter()
        below.fromBelow = true
        below.settle(faceUp: SIMD2<Float>(0, -1))
        XCTAssertEqual(below.quarter, 0)
        var above = CoordinateConverter()
        above.settle(faceUp: SIMD2<Float>(0, -1))
        XCTAssertEqual(above.quarter, 2)
    }

    func testAxisMapping() {
        XCTAssertEqual(AxisMapping().apply(SIMD2<Float>(0.1, 0.2)), SIMD2<Float>(0.1, 0.2))
        XCTAssertEqual(AxisMapping(swapped: true, signX: -1, signY: 1).apply(SIMD2<Float>(0.1, 0.2)), SIMD2<Float>(-0.2, 0.1))
        XCTAssertEqual(AxisMapping(swapped: false, signX: 1, signY: -1).apply(SIMD2<Float>(0.1, 0.2)), SIMD2<Float>(0.1, -0.2))
    }

    /// La caméra dans le monde de la scène : son origine n'est pas le centre de l'écran.
    func testCameraPose() {
        let layout = Layout(width: 0.07, wallHeight: 0.15, floorDepth: 0, lift: .pi / 2)
        let pose = CameraPose.window(layout: layout, mount: SIMD2<Float>(0, 0.069))
        let p = pose.point(SIMD3<Float>(0.01, -0.069, 0.4))
        XCTAssertEqual(simd_distance(p, SIMD3<Float>(0.01, 0.075, 0.4)), 0, accuracy: 1e-6)

        // Sur la moitié à plat d'un iPhone Duo plié, la profondeur mesurée devient une hauteur.
        let corner = Layout(width: 0.111, wallHeight: 0.079, floorDepth: 0.079, lift: .pi / 2)
        let flat = CameraPose.corner(layout: corner, lift: .pi / 2, onWall: false)
        let above = flat.point(SIMD3<Float>(0, 0, 0.3))
        XCTAssertEqual(above.y, 0.3, accuracy: 1e-6)
        XCTAssertEqual(above.z, 0.0395, accuracy: 1e-6)
        // Sur la moitié relevée bien droite, elle reste une distance vers le spectateur.
        let raised = CameraPose.corner(layout: corner, lift: .pi / 2, onWall: true)
        let front = raised.point(SIMD3<Float>(0, 0, 0.3))
        XCTAssertEqual(front.z, 0.3, accuracy: 1e-5)
        XCTAssertEqual(front.y, 0.0395, accuracy: 1e-5)
    }

    // MARK: Mesuré, estimé, simulé

    /// Une valeur estimée n'est jamais présentée comme une mesure.
    func testSourceLabels() {
        var measured = EyePositionEstimator()
        let a = measured.estimate(face(center: SIMD3<Float>(0, 0, 0.4), at: 1))
        XCTAssertEqual(a?.source, .measured)
        XCTAssertEqual(a?.eyes.interocularDistance ?? 0, 0.064, accuracy: 1e-5)
        XCTAssertEqual(a?.rawInterocular ?? 0, 0.064, accuracy: 1e-5)
        XCTAssertEqual(a?.hasDistance, true)

        // Un écart des yeux invraisemblable : on prend l'écart réglé, et la source cesse d'être « mesurée ».
        var doubtful = EyePositionEstimator()
        doubtful.calibratedInterocular = 0.066
        let b = doubtful.estimate(face(center: SIMD3<Float>(0, 0, 0.4), interocular: 0.2, at: 1))
        XCTAssertEqual(b?.source, .estimated)
        XCTAssertEqual(b?.eyes.interocularDistance ?? 0, 0.066, accuracy: 1e-5)
        XCTAssertEqual(b?.rawInterocular ?? 0, 0.2, accuracy: 1e-5)

        // La caméra ordinaire déduit la distance d'un écart supposé.
        var image = EyePositionEstimator()
        XCTAssertEqual(image.estimate(face(center: SIMD3<Float>(0, 0, 0.4), at: 1, measured: false))?.source, .estimated)

        var simulated = EyePositionEstimator()
        let script = SimulatedFaceProvider.observation(.still, at: 0, stamp: 1)
        XCTAssertEqual(script.flatMap { simulated.estimate($0) }?.source, .simulated)

        let tilt = EyePositionEstimator().tilted(SIMD2<Float>(0.02, -0.01), at: 1)
        XCTAssertEqual(tilt.source, .tilt)
        XCTAssertFalse(tilt.hasDistance)
        XCTAssertEqual(tilt.offset, SIMD2<Float>(0.02, -0.01))
    }

    func testImplausibleMeasuresAreRejected() {
        var estimator = EyePositionEstimator()
        XCTAssertNil(estimator.estimate(face(center: SIMD3<Float>(0, 0, 0.05), at: 1)))
        XCTAssertNil(estimator.estimate(face(center: SIMD3<Float>(0, 0, 2), at: 2)))
        XCTAssertNil(estimator.estimate(face(center: SIMD3<Float>(.nan, 0, 0.4), at: 3)))
        XCTAssertNotNil(estimator.estimate(face(center: SIMD3<Float>(0, 0, 0.4), at: 4)))
    }

    /// Un bond de 25 cm d'une image à la suivante est écarté : la vue reste où elle était. S'il se confirme sur
    /// trois images de suite, la tête est vraiment là et la mesure repart de cette position, sans glisser.
    func testIsolatedJumpsAreRejectedAndConfirmedOnesAccepted() {
        var estimator = EyePositionEstimator()
        var t: TimeInterval = 1
        func next() -> TimeInterval {
            t += 1.0 / 30
            return t
        }
        let here = SIMD3<Float>(0, 0, 0.4)
        let there = SIMD3<Float>(0.25, 0, 0.4)
        for _ in 0..<12 { XCTAssertNotNil(estimator.estimate(face(center: here, at: next()))) }

        XCTAssertNil(estimator.estimate(face(center: there, at: next())), "bond isolé accepté")
        let back = estimator.estimate(face(center: here, at: next()))
        XCTAssertEqual(back?.offset.x ?? 1, 0, accuracy: 0.005)

        XCTAssertNil(estimator.estimate(face(center: there, at: next())))
        XCTAssertNil(estimator.estimate(face(center: there, at: next())))
        guard let moved = estimator.estimate(face(center: there, at: next())) else { return XCTFail("bond confirmé refusé") }
        XCTAssertEqual(abs(moved.offset.x), 0.25, accuracy: 0.01)

        // Après une absence, la tête peut réapparaître n'importe où : rien à confirmer.
        t += 1
        XCTAssertNotNil(estimator.estimate(face(center: here, at: next())))
    }

    /// Le point neutre : les dix premières mesures disent où est « bien en face ». « Recentrer » le refait.
    func testNeutralPointAndRecentre() {
        var estimator = EyePositionEstimator()
        var t: TimeInterval = 1
        func next() -> TimeInterval {
            t += 1.0 / 60
            return t
        }
        XCTAssertFalse(estimator.neutralReady)
        for _ in 0..<10 {
            let s = estimator.estimate(face(center: SIMD3<Float>(-0.01, 0.02, 0.4), at: next()))
            XCTAssertEqual(s?.offset, SIMD2<Float>(0, 0))
        }
        XCTAssertTrue(estimator.neutralReady)

        // La tête part de 3 cm vers la droite de l'écran (donc vers la gauche de l'image de la caméra).
        var last: TrackingSample?
        for _ in 0..<90 { last = estimator.estimate(face(center: SIMD3<Float>(-0.04, 0.02, 0.4), at: next())) }
        XCTAssertEqual(last?.offset.x ?? 0, 0.03, accuracy: 1e-3)
        XCTAssertEqual(last?.offset.y ?? 1, 0, accuracy: 1e-3)

        estimator.recenter()
        XCTAssertFalse(estimator.neutralReady)
        for _ in 0..<10 { _ = estimator.estimate(face(center: SIMD3<Float>(-0.04, 0.02, 0.4), at: next())) }
        XCTAssertTrue(estimator.neutralReady)
        let again = estimator.estimate(face(center: SIMD3<Float>(-0.04, 0.02, 0.4), at: next()))
        XCTAssertEqual(again?.offset.x ?? 1, 0, accuracy: 1e-3)
    }

    // MARK: Le lissage

    /// Tête immobile, le tremblement de la mesure est écrasé ; tête en mouvement, le retard reste petit.
    func testFilterRemovesJitterWithoutLag() {
        let half = SIMD3<Float>(0.0315, 0, 0)
        var still = HeadPoseFilter()
        var worst: Float = 0
        for i in 0..<180 {
            let noise: Float = i % 2 == 0 ? 0.0005 : -0.0005
            let out = still.step(center: SIMD3<Float>(noise, 0, 0.4), half: half, dt: 1.0 / 60)
            if i >= 60 { worst = max(worst, abs(out.center.x)) }
        }
        // Un demi-millimètre de tremblement à l'entrée, moins de deux dixièmes à la sortie.
        XCTAssertLessThan(worst, 0.0002)

        var moving = HeadPoseFilter()
        var out = moving.step(center: SIMD3<Float>(0, 0, 0.4), half: half, dt: 1.0 / 60)
        var x: Float = 0
        for i in 1...120 {
            x = 0.2 * Float(i) / 60
            out = moving.step(center: SIMD3<Float>(x, 0, 0.4), half: half, dt: 1.0 / 60)
        }
        // À 20 cm par seconde, moins de 6 mm de retard, et la vitesse est bien mesurée.
        XCTAssertLessThan(x - out.center.x, 0.006)
        XCTAssertGreaterThanOrEqual(x - out.center.x, 0)
        XCTAssertEqual(out.velocity.x, 0.2, accuracy: 0.03)
        // Le demi-écart des yeux n'a pas bougé.
        XCTAssertEqual(simd_distance(out.half, half), 0, accuracy: 1e-6)
    }

    func testSmoothingSetting() {
        func jitter(_ smoothing: Float) -> Float {
            var filter = HeadPoseFilter()
            filter.smoothing = smoothing
            var worst: Float = 0
            for i in 0..<180 {
                let noise: Float = i % 2 == 0 ? 0.0005 : -0.0005
                let out = filter.step(center: SIMD3<Float>(noise, 0, 0.4), half: SIMD3<Float>(0.0315, 0, 0), dt: 1.0 / 60)
                if i >= 90 { worst = max(worst, abs(out.center.x)) }
            }
            return worst
        }
        XCTAssertLessThan(jitter(1), jitter(0.5))
        XCTAssertLessThan(jitter(0.5), jitter(0))
    }

    /// Tête immobile, on n'anticipe rien : sous un centimètre par seconde, la vitesse est du bruit.
    func testPredictionDeadZone() {
        XCTAssertEqual(HeadPoseFilter.eased(0.005), 0)
        XCTAssertEqual(HeadPoseFilter.eased(-0.01), 0)
        XCTAssertEqual(HeadPoseFilter.eased(0.025), 0.0125, accuracy: 1e-6)
        XCTAssertEqual(HeadPoseFilter.eased(0.04), 0.04, accuracy: 1e-6)
        XCTAssertEqual(HeadPoseFilter.eased(-0.3), -0.3, accuracy: 1e-6)
    }

    // MARK: Les états du suivi

    func testStateMachineLosesAndRecoversTheFace() {
        let engine = HeadTrackingEngine()
        XCTAssertEqual(engine.snapshot().state, .unavailable)
        XCTAssertNil(engine.currentSample())

        var t: TimeInterval = 100
        var last = t
        for _ in 0..<60 {
            engine.ingest(.face(face(center: SIMD3<Float>(0, 0, 0.4), at: t)), now: t)
            last = t
            t += 1.0 / 60
        }
        XCTAssertEqual(engine.snapshot().state, .tracking)
        XCTAssertEqual(engine.currentSample()?.source, .measured)
        XCTAssertEqual(engine.snapshot().rate, 60, accuracy: 3)
        XCTAssertEqual(engine.snapshot().latency, 0, accuracy: 1e-4)
        XCTAssertTrue(engine.snapshot().neutralReady)

        // Trois dixièmes de seconde sans visage : un clignement, rien ne change.
        engine.ingest(.noFace(last + 0.3), now: last + 0.3)
        XCTAssertEqual(engine.snapshot().state, .tracking)
        // Sept dixièmes : perdu. La vue reste où elle était.
        engine.ingest(.noFace(last + 0.7), now: last + 0.7)
        XCTAssertEqual(engine.snapshot().state, .lost)
        XCTAssertNotNil(engine.currentSample())
        // Plus de six secondes : la vue est remise en face.
        engine.ingest(.noFace(last + 6.5), now: last + 6.5)
        XCTAssertEqual(engine.snapshot().state, .lost)
        XCTAssertNil(engine.currentSample())

        // Le visage revient : reprise pendant quatre dixièmes de seconde, puis suivi normal.
        let back = last + 7
        engine.ingest(.face(face(center: SIMD3<Float>(0.02, 0, 0.4), at: back)), now: back)
        XCTAssertEqual(engine.snapshot().state, .recovering)
        XCTAssertNotNil(engine.currentSample())
        engine.ingest(.face(face(center: SIMD3<Float>(0.02, 0, 0.4), at: back + 0.2)), now: back + 0.2)
        XCTAssertEqual(engine.snapshot().state, .recovering)
        engine.ingest(.face(face(center: SIMD3<Float>(0.02, 0, 0.4), at: back + 0.5)), now: back + 0.5)
        XCTAssertEqual(engine.snapshot().state, .tracking)
    }

    func testLimitedTracking() {
        let unsure = HeadTrackingEngine()
        unsure.ingest(.face(face(center: SIMD3<Float>(0, 0, 0.4), at: 10, confidence: 0.3)), now: 10)
        XCTAssertEqual(unsure.snapshot().state, .limited)

        let dark = HeadTrackingEngine()
        dark.ingest(.face(face(center: SIMD3<Float>(0, 0, 0.4), at: 10, lowLight: true)), now: 10)
        XCTAssertEqual(dark.snapshot().state, .limited)
        XCTAssertEqual(dark.currentSample()?.lowLight, true)

        // Sans caméra : l'inclinaison de l'appareil, qui ne donne pas de distance.
        let tilted = HeadTrackingEngine()
        tilted.ingest(.tilt(SIMD2<Float>(0.03, 0), 10), now: 10)
        XCTAssertEqual(tilted.snapshot().state, .limited)
        XCTAssertEqual(tilted.currentSample()?.source, .tilt)
        XCTAssertEqual(tilted.currentSample()?.hasDistance, false)
    }

    func testInterruptionAndSilence() {
        let engine = HeadTrackingEngine()
        var t: TimeInterval = 50
        for _ in 0..<12 {
            engine.ingest(.face(face(center: SIMD3<Float>(0, 0, 0.4), at: t)), now: t)
            t += 1.0 / 60
        }
        XCTAssertEqual(engine.snapshot().state, .tracking)

        // Un appel prend la caméra : perdu tout de suite, puis reprise au retour.
        engine.ingest(.interrupted, now: t)
        XCTAssertEqual(engine.snapshot().state, .lost)
        XCTAssertTrue(engine.snapshot().interrupted)
        engine.ingest(.resumed, now: t + 3)
        XCTAssertEqual(engine.snapshot().state, .recovering)
        XCTAssertFalse(engine.snapshot().interrupted)

        // Une source qui se tait sans prévenir : le battement de cœur s'en aperçoit au bout d'une seconde.
        let silent = HeadTrackingEngine()
        silent.ingest(.face(face(center: SIMD3<Float>(0, 0, 0.4), at: 20)), now: 20)
        silent.heartbeat(now: 20.5)
        XCTAssertEqual(silent.snapshot().state, .tracking)
        silent.heartbeat(now: 21.5)
        XCTAssertEqual(silent.snapshot().state, .lost)
    }

    // MARK: Les visages simulés

    /// Tous les scénarios donnent des yeux plausibles, dans l'ordre, avec l'écart demandé.
    func testSimulatedScripts() {
        for script in SimulatedFaceProvider.Script.allCases {
            var estimator = EyePositionEstimator()
            var seen = 0
            for i in 0..<480 {
                let t = TimeInterval(i) / 60
                guard let face = SimulatedFaceProvider.observation(script, at: t, stamp: 10 + t) else {
                    XCTAssertEqual(script, .dropout)
                    estimator.drop()
                    continue
                }
                guard let s = estimator.estimate(face) else { return XCTFail("\(script) : mesure refusée à \(t) s") }
                seen += 1
                XCTAssertEqual(s.source, .simulated)
                XCTAssertLessThan(s.eyes.left.x, s.eyes.right.x)
                XCTAssertEqual(s.eyes.interocularDistance, 0.063, accuracy: 0.003)
                XCTAssertTrue((0.2...0.7).contains(s.eyes.center.z))
            }
            XCTAssertGreaterThan(seen, 200)
        }
        XCTAssertNil(SimulatedFaceProvider.observation(.dropout, at: 4.5, stamp: 4.5))
        XCTAssertNotNil(SimulatedFaceProvider.observation(.dropout, at: 1, stamp: 1))
        let wide = SimulatedFaceProvider.observation(.still, at: 0, stamp: 0, interocular: 0.07)
        XCTAssertEqual(wide.map { simd_distance($0.leftEye, $0.rightEye) } ?? 0, 0.07, accuracy: 1e-6)
    }
}
