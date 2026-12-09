import XCTest
import SceneKit
import UIKit
import simd
@testable import Holofold

/// Une source d'yeux écrite à la main : le rendu n'a besoin de rien d'autre pour tourner.
private final class FixedEyes: EyeSampleSource {
    var sample: TrackingSample?
    func currentSample() -> TrackingSample? { sample }
}

/// Le moteur entier, du suivi jusqu'aux caméras, sans caméra réelle : tests d'intégration.
final class EngineTests: XCTestCase {
    private let window = Layout(width: 0.07, wallHeight: 0.15, floorDepth: 0, lift: .pi / 2)
    private let eyes = FixedEyes()
    private let tracker = HeadTrackingEngine()

    private func makeEngine(stereo: Bool, layout: Layout? = nil, tuning custom: Tuning? = nil) -> SpatialDepthEngine {
        let engine = SpatialDepthEngine()
        var tuning = custom ?? Tuning()
        tuning.maxParallax = 4
        engine.set(layout: layout ?? window, mount: SIMD2<Float>(0, 0.069), pad: false)
        engine.set(tuning: tuning)
        engine.set(stereo: stereo)
        engine.show(Gallery.build(DepthScene.id), reflection: Gallery.build(DepthScene.id).asReflection())
        return engine
    }

    private func sample(_ center: SIMD3<Float>) -> TrackingSample {
        TrackingSample(eyes: EyeGeometry(center: center, half: SIMD3<Float>(0.0315, 0, 0)), velocity: SIMD3<Float>(0, 0, 0),
                       offset: SIMD2<Float>(center.x, center.y), hasDistance: true, source: .measured, confidence: 1,
                       timestamp: CACurrentMediaTime(), angles: nil, faces: 1, lowLight: false, rawInterocular: 0.063)
    }

    private func position(_ node: SCNNode) -> SIMD3<Float> {
        let c = node.simdTransform.columns.3
        return SIMD3<Float>(c.x, c.y, c.z)
    }

    /// Le rendu tourne avec des yeux simulés, et place les deux caméras là où sont les deux yeux.
    func testRenderingRunsOnSimulatedEyes() {
        let engine = makeEngine(stereo: true)
        engine.eyeSource = eyes
        eyes.sample = sample(SIMD3<Float>(-0.04, 0.01, 0.35))
        let frame = engine.prepare(at: 1000)

        XCTAssertTrue(frame.isTracked)
        XCTAssertEqual(frame.source, .measured)
        XCTAssertEqual(simd_distance(frame.tracked.center, SIMD3<Float>(-0.04, 0.085, 0.35)), 0, accuracy: 1e-4)
        XCTAssertLessThan(frame.left.position.x, frame.right.position.x)
        XCTAssertGreaterThan(frame.baselineScale, 0)
        XCTAssertEqual(frame.stereo.interocularDistance, 0.063 * frame.baselineScale, accuracy: 1e-5)

        // Les caméras SceneKit ont reçu la place et la projection hors axe de chaque œil.
        XCTAssertEqual(simd_distance(position(engine.leftWallCamera), frame.left.position), 0, accuracy: 1e-6)
        XCTAssertEqual(simd_distance(position(engine.rightWallCamera), frame.right.position), 0, accuracy: 1e-6)
        let left = engine.leftWallCamera.camera?.projectionTransform ?? SCNMatrix4Identity
        let right = engine.rightWallCamera.camera?.projectionTransform ?? SCNMatrix4Identity
        XCTAssertTrue(SCNMatrix4EqualToMatrix4(left, SCNMatrix4(frame.left.wall.projection)))
        XCTAssertTrue(SCNMatrix4EqualToMatrix4(right, SCNMatrix4(frame.right.wall.projection)))
        XCTAssertFalse(SCNMatrix4EqualToMatrix4(left, right))
        XCTAssertEqual(engine.leftWallCamera.name, "LeftEyeCamera.wall")
        XCTAssertEqual(engine.rightWallCamera.name, "RightEyeCamera.wall")

        // La même image demandée deux fois (les deux yeux, les deux moitiés d'écran) : un seul calcul.
        let again = engine.prepare(at: 1000.001)
        XCTAssertEqual(simd_distance(again.left.position, frame.left.position), 0)
        XCTAssertNotNil(engine.lastFrame())
    }

    /// Sans personne à suivre, la vue est au point de vue par défaut ; quand le visage part, elle y revient doucement.
    func testViewWithoutAndAfterTracking() {
        let engine = makeEngine(stereo: false)
        engine.eyeSource = eyes
        let idle = engine.prepare(at: 500)
        XCTAssertFalse(idle.isTracked)
        XCTAssertNil(idle.source)
        XCTAssertEqual(simd_distance(idle.mono.position, SIMD3<Float>(0, 0.075, 0.4)), 0, accuracy: 1e-4)
        // Vue unique : pas de deuxième caméra.
        XCTAssertEqual(idle.baselineScale, 0)
        XCTAssertEqual(simd_distance(idle.left.position, idle.mono.position), 0)

        eyes.sample = sample(SIMD3<Float>(0.04, 0, 0.4))
        var frame = idle
        var t: TimeInterval = 500
        for _ in 0..<90 {
            t += 1.0 / 60
            eyes.sample?.timestamp = CACurrentMediaTime()
            frame = engine.prepare(at: t)
        }
        XCTAssertTrue(frame.isTracked)
        XCTAssertEqual(frame.mono.position.x, 0.04, accuracy: 1e-3)

        eyes.sample = nil
        t += 1.0 / 60
        frame = engine.prepare(at: t)
        XCTAssertFalse(frame.isTracked)
        XCTAssertGreaterThan(frame.mono.position.x, 0.035)
        for _ in 0..<600 {
            t += 1.0 / 60
            frame = engine.prepare(at: t)
        }
        XCTAssertEqual(frame.mono.position.x, 0, accuracy: 1e-3)
    }

    /// Du suivi au rendu : le moteur de suivi reçoit un visage simulé, le moteur de rendu ne voit que le protocole.
    func testTrackingDrivesRenderingThroughTheProtocol() {
        let engine = makeEngine(stereo: true)
        engine.eyeSource = tracker
        // Une première image sans visage : la scène est construite, la vue est au point de vue par défaut.
        XCTAssertFalse(engine.prepare(at: 1999).isTracked)
        let base = CACurrentMediaTime() - 0.5
        for i in 0..<30 {
            let t = TimeInterval(i) / 60
            guard let face = SimulatedFaceProvider.observation(.sway, at: t, stamp: base + t) else { return XCTFail("pas de visage") }
            tracker.ingest(.face(face), now: base + t)
        }
        XCTAssertEqual(tracker.snapshot().state, .tracking)
        let frame = engine.prepare(at: 2000)
        XCTAssertTrue(frame.isTracked)
        // La source est dite telle qu'elle est : simulée, pas mesurée.
        XCTAssertEqual(frame.source, .simulated)
        XCTAssertEqual(frame.tracked.interocularDistance, 0.063, accuracy: 0.002)
        // Le visage simulé est parti vers la droite : la vue aussi.
        XCTAssertGreaterThan(frame.tracked.center.x, 0.01)
        XCTAssertLessThan(frame.left.position.x, frame.right.position.x)
        // L'anticipation reste dans ses bornes.
        XCTAssertGreaterThanOrEqual(frame.lead, 0)
        XCTAssertLessThanOrEqual(frame.lead, 0.06)
    }

    /// iPhone Duo plié : quatre caméras, deux par œil, toutes placées.
    func testCornerLayoutPlacesFourCameras() {
        let corner = Layout(width: 0.111, wallHeight: 0.079, floorDepth: 0.079, lift: 85 * .pi / 180)
        let engine = makeEngine(stereo: true, layout: corner)
        engine.eyeSource = eyes
        let frame = engine.prepare(at: 300)
        XCTAssertNotNil(frame.floorScreen)
        XCTAssertNotNil(frame.left.floor)
        XCTAssertNotNil(frame.right.floor)
        XCTAssertEqual(simd_distance(position(engine.leftFloorCamera), frame.left.position), 0, accuracy: 1e-6)
        XCTAssertEqual(simd_distance(position(engine.rightFloorCamera), frame.right.position), 0, accuracy: 1e-6)
        XCTAssertEqual(simd_distance(position(engine.leftWallCamera), frame.left.position), 0, accuracy: 1e-6)
        // L'œil est devant les deux moitiés.
        XCTAssertGreaterThan(frame.wallScreen.distance(to: frame.tracked.center), 0.04)
        XCTAssertGreaterThan(frame.tracked.center.y, 0.04)
    }

    /// L'intensité de la profondeur déforme réellement la scène ; elle ne grossit ni ne décale l'image.
    func testDepthIntensityIsGeometric() {
        var flat = Tuning()
        flat.depthIntensity = 0.5
        let engine = makeEngine(stereo: true, tuning: flat)
        let frame = engine.prepare(at: 100)
        let scale = engine.scenes.room.node.simdScale
        XCTAssertEqual(scale.x, 1, accuracy: 1e-6)
        XCTAssertEqual(scale.y, 1, accuracy: 1e-6)
        XCTAssertEqual(scale.z, 0.5, accuracy: 1e-6)
        XCTAssertEqual(frame.depths.upperBound, flat.roomDepth * 0.5, accuracy: 1e-5)

        let full = makeEngine(stereo: true)
        let natural = full.prepare(at: 100)
        XCTAssertEqual(natural.depths.upperBound, Tuning().roomDepth, accuracy: 1e-5)
        XCTAssertLessThan(natural.depths.lowerBound, 0)
    }

    /// La convergence déplace l'objet par rapport au plan de l'écran, en mètres.
    func testConvergenceMovesTheObject() {
        var forward = Tuning()
        forward.convergence = 0.03
        let a = makeEngine(stereo: true)
        let b = makeEngine(stereo: true, tuning: forward)
        _ = a.prepare(at: 100)
        _ = b.prepare(at: 100)
        XCTAssertEqual(b.scenes.room.stand.simdPosition.z - a.scenes.room.stand.simdPosition.z, 0.03, accuracy: 1e-5)
        XCTAssertEqual(b.scenes.pivot.z - a.scenes.pivot.z, 0.03, accuracy: 1e-4)
    }

    // MARK: Les mesures de performance

    func testPerformanceMonitorCountsFrames() {
        let monitor = PerformanceMonitor()
        monitor.set(target: 60)
        var t: TimeInterval = 50
        for _ in 0...120 {
            monitor.frame(at: t)
            t += 1.0 / 60
        }
        let steady = monitor.snapshot()
        XCTAssertEqual(steady.fps, 60, accuracy: 0.5)
        XCTAssertEqual(steady.frameTime, 16.67, accuracy: 0.1)
        XCTAssertEqual(steady.frames, 121)
        XCTAssertEqual(steady.dropped, 0)
        XCTAssertEqual(steady.target, 60)
        // Ce qui n'a pas été mesuré est absent, pas inventé.
        XCTAssertNil(steady.gpuTime)
        XCTAssertNil(steady.encodeTime)

        // Une image en retard de 50 ms est comptée, et le pire temps la montre.
        monitor.frame(at: t + 0.05, encode: 0.002)
        monitor.gpu(0.004)
        let late = monitor.snapshot()
        XCTAssertEqual(late.dropped, 1)
        XCTAssertEqual(late.worst, 66.7, accuracy: 1)
        XCTAssertEqual(late.gpuTime ?? 0, 4, accuracy: 0.01)
        XCTAssertEqual(late.encodeTime ?? 0, 2, accuracy: 0.01)
        XCTAssertGreaterThan(late.memory, 0)

        monitor.reset()
        let cleared = monitor.snapshot()
        XCTAssertEqual(cleared.frames, 0)
        XCTAssertEqual(cleared.fps, 0)
        XCTAssertNil(cleared.gpuTime)
    }

    // MARK: L'appareil

    func testFrameRatePolicy() {
        XCTAssertEqual(DeviceCapabilityManager.frameRate(maximum: 120, thermal: .nominal, lowPower: false, asleep: false), 120)
        XCTAssertEqual(DeviceCapabilityManager.frameRate(maximum: 60, thermal: .nominal, lowPower: false, asleep: false), 60)
        XCTAssertEqual(DeviceCapabilityManager.frameRate(maximum: 120, thermal: .fair, lowPower: true, asleep: false), 60)
        XCTAssertEqual(DeviceCapabilityManager.frameRate(maximum: 120, thermal: .serious, lowPower: false, asleep: false), 60)
        XCTAssertEqual(DeviceCapabilityManager.frameRate(maximum: 120, thermal: .critical, lowPower: false, asleep: false), 30)
        XCTAssertEqual(DeviceCapabilityManager.frameRate(maximum: 120, thermal: .nominal, lowPower: false, asleep: true), 1)
        XCTAssertEqual(DeviceCapabilityManager.renderScale(thermal: .nominal), 1)
        XCTAssertEqual(DeviceCapabilityManager.renderScale(thermal: .serious), 0.75)
        XCTAssertEqual(DeviceCapabilityManager.renderScale(thermal: .critical), 0.6)
    }

    /// Rien n'est supposé d'après le modèle, et aucun écran n'est déclaré capable de relief sans lunettes.
    func testCapabilityReport() {
        let found = DeviceCapabilityManager.probe(screen: UIScreen.main)
        XCTAssertFalse(found.machine.isEmpty)
        XCTAssertFalse(found.glassesFreeStereo)
        XCTAssertGreaterThan(found.nativePixels.x, 0)
        XCTAssertGreaterThan(found.pixelsPerInch, 0)
        let lines = DeviceCapabilityManager.report(found)
        XCTAssertEqual(lines.count, 9)
        XCTAssertEqual(Set(lines.map { $0.id }).count, lines.count)
        XCTAssertEqual(lines.first { $0.id == 7 }?.available, false)
        XCTAssertNotNil(lines.first { $0.id == 7 }?.note)
        XCTAssertEqual(lines.first { $0.id == 1 }?.available, found.faceTracking)

        // La taille physique de l'écran : plausible, et jamais tirée de la seule résolution.
        let g = ScreenCalibrationEngine.geometry(bounds: UIScreen.main.bounds.size, safeArea: .zero, screen: UIScreen.main,
                                                 orientation: .portrait, trim: 1, hinge: nil)
        XCTAssertTrue((0.03...0.4).contains(g.size.x))
        XCTAssertTrue((0.05...0.5).contains(g.size.y))
        XCTAssertEqual(g.pixels.x, g.points.x * g.scale, accuracy: 0.5)
        XCTAssertEqual(g.size.x * g.pointsPerMeter, g.points.x, accuracy: 0.5)
        XCTAssertGreaterThan(g.cameraMount.y, 0)
        let trimmed = ScreenCalibrationEngine.geometry(bounds: UIScreen.main.bounds.size, safeArea: .zero, screen: UIScreen.main,
                                                       orientation: .portrait, trim: 1.1, hinge: nil)
        XCTAssertEqual(trimmed.size.x, g.size.x * 1.1, accuracy: 1e-4)
    }

    // MARK: Ce qui existait déjà est conservé

    /// Les réglages enregistrés par une version plus ancienne se relisent : rien n'est perdu, le reste prend sa valeur par défaut.
    func testOldSettingsStillLoad() throws {
        let old = Data(#"{"sensitivity":1.2,"exhibit":"rocket","welcomed":true,"eye":2,"hingeTrim":-3}"#.utf8)
        let tuning = try JSONDecoder().decode(Tuning.self, from: old)
        XCTAssertEqual(tuning.sensitivity, 1.2)
        XCTAssertEqual(tuning.exhibit, "rocket")
        XCTAssertTrue(tuning.welcomed)
        XCTAssertEqual(tuning.eye, 2)
        XCTAssertEqual(tuning.hingeTrim, -3)
        XCTAssertEqual(tuning.mode, 0)
        XCTAssertTrue(tuning.tracking)
        XCTAssertTrue(tuning.dynamic)
        XCTAssertEqual(tuning.ipd, 0.063)

        var changed = Tuning()
        changed.mode = 2
        changed.depthIntensity = 0.7
        changed.simulation = "orbit"
        let again = try JSONDecoder().decode(Tuning.self, from: JSONEncoder().encode(changed))
        XCTAssertEqual(again, changed)
    }

    func testGalleryKeepsEveryExhibitAndTheTestSceneStaysOutOfTheList() {
        for id in ["planet", "gyro", "lighthouse", "crystal", "rocket", "bonsai"] {
            XCTAssertTrue(Gallery.all.contains { $0.id == id }, id)
        }
        // La scène de test sert aux vérifications du moteur ; elle n'est plus proposée au spectateur.
        XCTAssertFalse(Gallery.all.contains { $0.id == DepthScene.id })
        let scene = Gallery.build(DepthScene.id)
        XCTAssertTrue(scene.still)
        XCTAssertEqual(scene.reach, DepthScene.screen + 0.86, accuracy: 1e-6)
        XCTAssertFalse(scene.node.childNodes.isEmpty)
    }
}
