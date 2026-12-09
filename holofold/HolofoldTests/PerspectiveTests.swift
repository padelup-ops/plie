import XCTest
import simd
@testable import Holofold

/// La perspective dynamique : de la mesure des yeux (repère de l'écran) à leur place dans le monde de la scène.
final class PerspectiveTests: XCTestCase {
    private let layout = Layout(width: 0.07, wallHeight: 0.15, floorDepth: 0, lift: .pi / 2)
    private let middle = SIMD3<Float>(0, 0.075, 0)
    private let pivot = SIMD3<Float>(0, 0.06, -0.02)

    private func sample(center: SIMD3<Float>, offset: SIMD2<Float>? = nil, velocity: SIMD3<Float> = SIMD3<Float>(0, 0, 0),
                        source: EyeSource = .measured, at stamp: TimeInterval = 10, hasDistance: Bool = true) -> TrackingSample {
        TrackingSample(eyes: EyeGeometry(center: center, half: SIMD3<Float>(0.0315, 0, 0)), velocity: velocity,
                       offset: offset ?? SIMD2<Float>(center.x, center.y), hasDistance: hasDistance, source: source,
                       confidence: 1, timestamp: stamp, angles: nil, faces: 1, lowLight: false, rawInterocular: 0.063)
    }

    /// Une image, avec un moteur tout neuf : la vue est tout de suite à sa place.
    private func first(_ s: TrackingSample?, settings: PerspectiveSettings = PerspectiveSettings(), viewpoint: Viewpoint? = nil,
                       now: TimeInterval = 10, layout custom: Layout? = nil, lift: Float = .pi / 2) -> PerspectiveResult {
        var engine = DynamicPerspectiveEngine()
        return engine.step(layout: custom ?? layout, lift: lift, pivot: pivot, settings: settings, viewpoint: viewpoint,
                           sample: s, now: now, dt: 1.0 / 60)
    }

    private func assertNear(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ accuracy: Float = 1e-5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(simd_distance(a, b), 0, accuracy: accuracy, "\(a) ≠ \(b)", file: file, line: line)
    }

    /// Sans visage, la vue est au point de vue par défaut : bien en face, à la distance réglée, deux yeux à l'horizontale.
    func testDefaultViewpointWithoutTracking() {
        let r = first(nil)
        assertNear(r.eyes.center, SIMD3<Float>(0, 0.075, 0.4))
        assertNear(r.mono, r.eyes.center)
        XCTAssertFalse(r.tracked)
        XCTAssertNil(r.source)
        XCTAssertEqual(r.lead, 0)
        XCTAssertEqual(r.eyes.interocularDistance, 0.063, accuracy: 1e-6)
        XCTAssertLessThan(r.eyes.left.x, r.eyes.right.x)
        XCTAssertEqual(r.eyes.left.y, r.eyes.right.y, accuracy: 1e-6)

        var far = PerspectiveSettings()
        far.viewDistance = 0.6
        far.interocular = 0.07
        let other = first(nil, settings: far)
        XCTAssertEqual(other.eyes.center.z, 0.6, accuracy: 1e-6)
        XCTAssertEqual(other.eyes.interocularDistance, 0.07, accuracy: 1e-6)
    }

    /// La tête va à gauche, monte, s'approche : le point de vue fait de même, d'autant.
    func testViewFollowsTheHead() {
        let r = first(sample(center: SIMD3<Float>(-0.05, 0.02, 0.33)))
        assertNear(r.eyes.center, SIMD3<Float>(-0.05, 0.095, 0.33))
        XCTAssertTrue(r.tracked)
        XCTAssertEqual(r.source, .measured)
        // Les deux yeux sont ceux qui ont été mesurés.
        assertNear(r.eyes.half, SIMD3<Float>(0.0315, 0, 0))

        // La sensibilité ne joue que sur les déplacements de côté et de hauteur, pas sur la distance.
        var soft = PerspectiveSettings()
        soft.sensitivity = 0.5
        assertNear(first(sample(center: SIMD3<Float>(-0.05, 0.02, 0.33)), settings: soft).eyes.center, SIMD3<Float>(-0.025, 0.085, 0.33))
    }

    /// D'une mesure à la suivante, la vue rejoint sa cible sans saut, et y arrive.
    func testViewConvergesSmoothly() {
        var engine = DynamicPerspectiveEngine()
        let settings = PerspectiveSettings()
        _ = engine.step(layout: layout, lift: .pi / 2, pivot: pivot, settings: settings, viewpoint: nil,
                        sample: sample(center: SIMD3<Float>(-0.04, 0, 0.4)), now: 10, dt: 1.0 / 60)
        let moved = sample(center: SIMD3<Float>(0.04, 0, 0.4))
        let one = engine.step(layout: layout, lift: .pi / 2, pivot: pivot, settings: settings, viewpoint: nil, sample: moved, now: 10, dt: 1.0 / 60)
        XCTAssertGreaterThan(one.eyes.center.x, -0.04)
        XCTAssertLessThan(one.eyes.center.x, 0.04)
        var last = one
        for _ in 0..<60 {
            last = engine.step(layout: layout, lift: .pi / 2, pivot: pivot, settings: settings, viewpoint: nil, sample: moved, now: 10, dt: 1.0 / 60)
        }
        XCTAssertEqual(last.eyes.center.x, 0.04, accuracy: 1e-4)

        // Le visage disparaît : la vue ne saute pas, elle revient lentement en face.
        let gone = engine.step(layout: layout, lift: .pi / 2, pivot: pivot, settings: settings, viewpoint: nil, sample: nil, now: 10, dt: 1.0 / 60)
        XCTAssertFalse(gone.tracked)
        XCTAssertGreaterThan(gone.eyes.center.x, 0.035)
        var rest = gone
        for _ in 0..<600 {
            rest = engine.step(layout: layout, lift: .pi / 2, pivot: pivot, settings: settings, viewpoint: nil, sample: nil, now: 10, dt: 1.0 / 60)
        }
        XCTAssertEqual(rest.eyes.center.x, 0, accuracy: 1e-3)
    }

    /// Perspective dynamique coupée : la tête est suivie, mais la vue ne la suit plus.
    func testDisabledPerspectiveIgnoresTheHead() {
        var off = PerspectiveSettings()
        off.enabled = false
        let r = first(sample(center: SIMD3<Float>(-0.05, 0.02, 0.33)), settings: off)
        assertNear(r.eyes.center, SIMD3<Float>(0, 0.075, 0.4))
        XCTAssertFalse(r.tracked)
        XCTAssertNil(r.source)
    }

    /// Le point de vue fixé à la main (tournage) passe avant le visage.
    func testFixedViewpoint() {
        let view = Viewpoint(turn: 0.3, rise: 0.1, distance: 0.5)
        let direction = DynamicPerspectiveEngine.direction(turn: 0.3, rise: 0.1)
        XCTAssertEqual(simd_length(direction), 1, accuracy: 1e-6)
        XCTAssertGreaterThan(direction.x, 0)
        XCTAssertGreaterThan(direction.y, 0)
        let r = first(sample(center: SIMD3<Float>(-0.05, 0.02, 0.33)), viewpoint: view)
        assertNear(r.eyes.center, middle + direction * 0.5)
        XCTAssertFalse(r.tracked)
        assertNear(DynamicPerspectiveEngine.direction(turn: 0, rise: 0), SIMD3<Float>(0, 0, 1))
    }

    /// L'œil qui porte la vue unique : le milieu, le gauche ou le droit.
    func testDominantEye() {
        let s = sample(center: SIMD3<Float>(0.01, 0, 0.4))
        var settings = PerspectiveSettings()
        assertNear(first(s, settings: settings).mono, SIMD3<Float>(0.01, 0.075, 0.4))
        settings.dominant = 1
        let left = first(s, settings: settings)
        assertNear(left.mono, left.eyes.left)
        settings.dominant = 2
        let right = first(s, settings: settings)
        assertNear(right.mono, right.eyes.right)
        XCTAssertLessThan(left.mono.x, right.mono.x)
        // Sans visage mesuré, pas d'œil à choisir : le milieu.
        let none = first(nil, settings: settings)
        assertNear(none.mono, none.eyes.center)
    }

    /// Position absolue : la mesure est centrée sur l'objectif, qui n'est pas au centre de l'écran.
    func testAnchoredCalibrationUsesTheLensPosition() {
        var settings = PerspectiveSettings()
        settings.anchored = true
        settings.mount = SIMD2<Float>(0, 0.069)
        // Des yeux 6,9 cm sous l'objectif sont en face du centre de l'écran, quel que soit le point neutre.
        let s = sample(center: SIMD3<Float>(0.01, -0.069, 0.4), offset: SIMD2<Float>(0.2, 0.2))
        assertNear(first(s, settings: settings).eyes.center, SIMD3<Float>(0.01, 0.075, 0.4))
        // Par défaut, c'est l'écart au point neutre qui compte.
        settings.anchored = false
        assertNear(first(s, settings: settings).eyes.center, SIMD3<Float>(0.2, 0.275, 0.4))
    }

    /// Garde-fous : l'œil ne traverse jamais la vitre et ne part pas à l'infini.
    func testDistanceIsClamped() {
        XCTAssertEqual(first(sample(center: SIMD3<Float>(0, 0, 0.05))).eyes.center.z, 0.15, accuracy: 1e-6)
        XCTAssertEqual(first(sample(center: SIMD3<Float>(0, 0, 3))).eyes.center.z, 1.2, accuracy: 1e-6)
    }

    /// L'anticipation : position + vitesse × retard, bornée, et jamais sur une mesure trop vieille.
    func testPrediction() {
        let moving = sample(center: SIMD3<Float>(0.01, 0, 0.4), velocity: SIMD3<Float>(0.5, 0, 0))
        let ahead = first(moving, now: 10.02)
        XCTAssertEqual(ahead.lead, 0.032, accuracy: 1e-5)
        XCTAssertEqual(ahead.eyes.center.x, 0.01 + 0.5 * 0.032, accuracy: 1e-5)

        // Jamais plus de deux centimètres d'avance.
        let fast = first(sample(center: SIMD3<Float>(0.01, 0, 0.4), velocity: SIMD3<Float>(2, -2, 0)), now: 10.02)
        XCTAssertEqual(fast.eyes.center.x, 0.03, accuracy: 1e-5)
        XCTAssertEqual(fast.eyes.center.y, 0.055, accuracy: 1e-5)

        // Tête presque immobile : la vitesse mesurée n'est que du bruit, on n'anticipe pas.
        let slow = first(sample(center: SIMD3<Float>(0.01, 0, 0.4), velocity: SIMD3<Float>(0.005, 0, 0)), now: 10.02)
        XCTAssertEqual(slow.eyes.center.x, 0.01, accuracy: 1e-6)

        // Une mesure vieille d'une demi-seconde n'est pas prolongée.
        let stale = first(moving, now: 10.5)
        XCTAssertEqual(stale.lead, 0)
        XCTAssertEqual(stale.eyes.center.x, 0.01, accuracy: 1e-6)

        for age in stride(from: 0.001, to: 0.25, by: 0.007) {
            let lead = DynamicPerspectiveEngine.lead(age: age)
            XCTAssertGreaterThanOrEqual(lead, 0.02)
            XCTAssertLessThanOrEqual(lead, 0.06)
        }
        XCTAssertEqual(DynamicPerspectiveEngine.lead(age: 0.3), 0)
        XCTAssertEqual(DynamicPerspectiveEngine.lead(age: -1), 0.03)
    }

    /// Sans caméra : l'inclinaison déplace le regard de côté, à la distance réglée, sans rien anticiper.
    func testTiltFallback() {
        let s = sample(center: SIMD3<Float>(0.03, -0.01, 0), offset: SIMD2<Float>(0.03, -0.01), velocity: SIMD3<Float>(1, 0, 0),
                       source: .tilt, hasDistance: false)
        let r = first(s, now: 10.02)
        assertNear(r.eyes.center, SIMD3<Float>(0.03, 0.065, 0.4))
        XCTAssertTrue(r.tracked)
        XCTAssertEqual(r.source, .tilt)
        XCTAssertEqual(r.lead, 0)
        XCTAssertEqual(r.eyes.left.y, r.eyes.right.y, accuracy: 1e-6)
    }

    /// iPhone Duo plié, relevé sur un appareil réel (charnière à 114°, objectif sur la moitié relevée) : un
    /// spectateur assis devant, les yeux un peu au-dessus de l'axe de l'objectif, regarde l'objet de devant et
    /// d'en haut, pas à la verticale.
    func testCornerSeenFromTheRaisedHalfIsInFrontAndAbove() {
        let corner = Layout(width: 0.111, wallHeight: 0.079, floorDepth: 0.079, lift: 66 * .pi / 180)
        var settings = PerspectiveSettings()
        settings.cameraOnWall = true
        let r = first(sample(center: SIMD3<Float>(0, 0.10, 0.35), offset: SIMD2<Float>(0, 0)), settings: settings,
                      layout: corner, lift: corner.lift)
        let arm = r.eyes.center - pivot
        let rise = asin(arm.y / simd_length(arm))
        XCTAssertGreaterThan(rise, 0.4)
        XCTAssertLessThan(rise, 1.1)
        XCTAssertGreaterThan(arm.z, 0.15)
        XCTAssertEqual(arm.x, 0, accuracy: 1e-5)

        // La même mesure lue comme si l'objectif était posé à plat place l'œil à la verticale de l'objet : c'est
        // l'erreur que le relevé a montrée.
        settings.cameraOnWall = false
        let wrong = first(sample(center: SIMD3<Float>(0, 0.10, 0.35), offset: SIMD2<Float>(0, 0)), settings: settings,
                          layout: corner, lift: corner.lift)
        let above = wrong.eyes.center - pivot
        XCTAssertGreaterThan(asin(above.y / simd_length(above)), 1.2)
    }

    /// iPhone Duo plié : la vue rejoint la tête en douceur, sans rien anticiper. Un saut de la mesure ne fait pas
    /// sauter l'image.
    func testCornerFollowsTheHeadSmoothly() {
        let corner = Layout(width: 0.111, wallHeight: 0.079, floorDepth: 0.079, lift: .pi / 2)
        var settings = PerspectiveSettings()
        settings.cameraOnWall = true
        var engine = DynamicPerspectiveEngine()
        func step(_ s: TrackingSample) -> PerspectiveResult {
            engine.step(layout: corner, lift: corner.lift, pivot: pivot, settings: settings, viewpoint: nil, sample: s,
                        now: 10.02, dt: 1.0 / 60)
        }
        let start = step(sample(center: SIMD3<Float>(0, 0.10, 0.35), offset: SIMD2<Float>(0, 0)))
        XCTAssertEqual(start.lead, 0)
        // La tête part de six centimètres vers la droite, d'un coup, et vite.
        let moved = sample(center: SIMD3<Float>(0.06, 0.10, 0.35), offset: SIMD2<Float>(0.06, 0), velocity: SIMD3<Float>(1, 0, 0))
        let one = step(moved)
        XCTAssertEqual(one.lead, 0)
        let first = one.eyes.center.x - start.eyes.center.x
        XCTAssertGreaterThan(first, 0.005)
        XCTAssertLessThan(first, 0.02)
        // Une seconde plus tard, la vue y est.
        var last = one
        for _ in 0..<60 { last = step(moved) }
        XCTAssertEqual(last.eyes.center.x - start.eyes.center.x, 0.06, accuracy: 0.002)
        XCTAssertEqual(last.eyes.center.y, start.eyes.center.y, accuracy: 1e-4)
    }

    /// iPhone Duo plié : un œil mesuré à l'aplomb de l'objet ne part pas d'un bord à l'autre pour un centimètre
    /// d'écart de côté.
    func testEyeAboveTheObjectDoesNotSwingSideways() {
        let corner = Layout(width: 0.111, wallHeight: 0.079, floorDepth: 0.079, lift: 66 * .pi / 180)
        for side in [-1, 1] as [Float] {
            let seen = sample(center: SIMD3<Float>(0.01 * side, 0.06, 0.35))
            let r = first(seen, layout: corner, lift: corner.lift)
            let arm = r.eyes.center - pivot
            XCTAssertLessThan(abs(arm.x), arm.z)
            XCTAssertEqual(arm.x * side, abs(arm.x), accuracy: 1e-6)
        }
    }

    /// iPhone Duo plié : l'œil reste devant les deux moitiés de l'écran, quoi que dise la mesure.
    func testCornerKeepsTheEyeInFrontOfBothScreens() {
        let corner = Layout(width: 0.111, wallHeight: 0.079, floorDepth: 0.079, lift: 85 * .pi / 180)
        let rig = Rig.corner(width: corner.width, floorDepth: corner.floorDepth, wallHeight: corner.wallHeight, lift: corner.lift)

        // Sans visage : au-dessus et en avant de l'objet.
        let usual = first(nil, layout: corner, lift: corner.lift)
        assertNear(usual.eyes.center, pivot + DynamicPerspectiveEngine.direction(turn: 0, rise: 0.87) * 0.42)

        let centers = [SIMD3<Float>(0, 0, 0.3), SIMD3<Float>(0.3, -0.5, 0.2), SIMD3<Float>(-0.4, 0.6, 1.4), SIMD3<Float>(0, -0.3, 0.12)]
        for onWall in [false, true] {
            var settings = PerspectiveSettings()
            settings.cameraOnWall = onWall
            for center in centers {
                let r = first(sample(center: center), settings: settings, layout: corner, lift: corner.lift)
                XCTAssertGreaterThanOrEqual(r.eyes.center.y, 0.05 - 1e-5)
                XCTAssertGreaterThanOrEqual(rig.wall.distance(to: r.eyes.center), 0.05 - 1e-5)
                XCTAssertGreaterThanOrEqual(rig.floor.distance(to: r.eyes.center), 0.05 - 1e-5)
                XCTAssertTrue(r.eyes.center.x.isFinite && r.eyes.center.z.isFinite)
                // Et les deux champs de vision restent utilisables.
                XCTAssertNoThrow(try FrustumCalculator.checked(screen: rig.wall, eye: r.eyes.center, near: 0.02, far: 6))
                XCTAssertNoThrow(try FrustumCalculator.checked(screen: rig.floor, eye: r.eyes.center, near: 0.02, far: 6))
            }
        }
    }
}
