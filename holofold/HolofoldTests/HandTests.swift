import XCTest
import simd
@testable import Holofold

/// Les gestes de la main devant l'écran : balayage pour changer d'hologramme, mouvement lent pour le tourner.
final class HandTests: XCTestCase {
    /// La main parcourt `from` → `to` en `duration` secondes, vue vingt fois par seconde à partir de `start`.
    private func move(_ d: inout HandSwipeDetector, from: Float, to: Float, duration: Double, start: Double = 0) -> [HandGesture] {
        let steps = max(1, Int((duration * 20).rounded()))
        var out: [HandGesture] = []
        for i in 0...steps {
            let k = Float(i) / Float(steps)
            out += d.feed(x: from + (to - from) * k, at: start + duration * Double(i) / Double(steps))
        }
        return out
    }

    func testAQuickWaveToTheLeftIsOneSwipeAndDoesNotTurn() {
        var d = HandSwipeDetector()
        let out = move(&d, from: 0.2, to: -0.2, duration: 0.25)
        XCTAssertEqual(out, [.swipe(-1)])
    }

    func testAQuickWaveToTheRightIsOneSwipe() {
        var d = HandSwipeDetector()
        XCTAssertEqual(move(&d, from: -0.2, to: 0.2, duration: 0.25), [.swipe(1)])
    }

    func testTheHandComingBackAfterASwipeIsNotASecondSwipe() {
        var d = HandSwipeDetector()
        var out = move(&d, from: 0.2, to: -0.2, duration: 0.25)
        // Le retour de la main, aussitôt après : pendant la pause, rien n'est compté.
        out += move(&d, from: -0.2, to: 0.2, duration: 0.25, start: 0.3)
        XCTAssertEqual(out, [.swipe(-1)])
        // Bien plus tard, un nouveau balayage compte.
        XCTAssertEqual(move(&d, from: 0.2, to: -0.2, duration: 0.25, start: 2), [.swipe(-1)])
    }

    func testASlowMoveTurnsTheObjectWithTheHandAndNeverSwipes() {
        var d = HandSwipeDetector()
        let out = move(&d, from: 0, to: 0.2, duration: 1)
        XCTAssertFalse(out.contains { if case .swipe = $0 { return true } else { return false } })
        let total = out.reduce(Float(0)) { sum, g in
            if case .turn(let a) = g { return sum + a }
            return sum
        }
        XCTAssertEqual(total, 0.2 * d.turnGain, accuracy: 0.12)
        XCTAssertGreaterThan(total, 0, "la main va vers la droite : l'objet tourne vers la droite, comme avec le doigt")
    }

    func testAStillOrTremblingHandDoesNothing() {
        var d = HandSwipeDetector()
        var out: [HandGesture] = []
        for i in 0..<40 {
            out += d.feed(x: 0.1 + (i % 2 == 0 ? 0.001 : -0.001), at: Double(i) / 20)
        }
        XCTAssertEqual(out, [])
    }

    func testAFrameOrTwoLostInABlurredSwipeDoesNotBreakIt() {
        var d = HandSwipeDetector()
        var out = d.feed(x: 0.2, at: 0)
        out += d.feed(x: 0.12, at: 0.033)
        // La main, floue, n'est pas vue pendant deux images.
        out += d.feed(x: nil, at: 0.066)
        out += d.feed(x: nil, at: 0.1)
        out += d.feed(x: -0.08, at: 0.133)
        XCTAssertEqual(out, [.swipe(-1)])
    }

    func testALongLossBreaksTheMove() {
        var d = HandSwipeDetector()
        var out = move(&d, from: 0.2, to: 0.1, duration: 0.1)
        out += d.feed(x: nil, at: 0.15)
        out += d.feed(x: nil, at: 0.5)
        out += move(&d, from: 0.05, to: -0.03, duration: 0.1, start: 0.55)
        XCTAssertEqual(out, [], "deux bouts de geste séparés par une main longtemps perdue ne font pas un balayage")
    }

    func testAHandThatWaitedThenSweepsIsASwipe() {
        var d = HandSwipeDetector()
        var out: [HandGesture] = []
        for i in 0..<8 { out += d.feed(x: 0.15, at: Double(i) / 30) }
        out += move(&d, from: 0.15, to: -0.15, duration: 0.2, start: 8.0 / 30)
        XCTAssertEqual(out, [.swipe(-1)])
    }

    func testAHandThatGoesBackAndForthDoesNotSwipe() {
        var d = HandSwipeDetector()
        var out = move(&d, from: 0, to: 0.12, duration: 0.1)
        out += move(&d, from: 0.12, to: 0, duration: 0.1, start: 0.13)
        out += move(&d, from: 0, to: 0.12, duration: 0.1, start: 0.26)
        XCTAssertFalse(out.contains { if case .swipe = $0 { return true } else { return false } })
    }

    /// Le téléphone plié en L est couché : la main est cherchée dans l'image remise droite, tournée comme le
    /// visage. `.left` : le haut affiché est la droite du capteur (le visage y pointe : quart 1).
    func testTheHandIsLookedForInTheImageTurnedLikeTheFace() {
        XCTAssertEqual(HandWatcher.orientation(quarter: 0), .up)
        XCTAssertEqual(HandWatcher.orientation(quarter: 1), .left)
        XCTAssertEqual(HandWatcher.orientation(quarter: 2), .down)
        XCTAssertEqual(HandWatcher.orientation(quarter: 3), .right)
        XCTAssertEqual(HandWatcher.orientation(quarter: -1), .right)
        let watcher = HandWatcher()
        watcher.quarter = 5
        XCTAssertEqual(watcher.quarter, 1)
        // Dans l'image remise droite, la droite de l'image est la gauche du spectateur (il regarde la caméra),
        // comme pour les yeux.
        var converter = CoordinateConverter()
        XCTAssertLessThan(converter.screen(upright: SIMD2<Float>(0.3, 0)).x, 0)
        converter.mapping = AxisMapping(signX: -1)
        XCTAssertGreaterThan(converter.screen(upright: SIMD2<Float>(0.3, 0)).x, 0)
        // Et pour tous les quarts : remettre droit puis retourner donne la même chose que `turned`.
        for q in 0..<4 {
            var c = CoordinateConverter()
            let ups: [SIMD2<Float>] = [SIMD2(0, 1), SIMD2(1, 0), SIMD2(0, -1), SIMD2(-1, 0)]
            for _ in 0..<3 { c.settle(faceUp: ups[q]) }
            XCTAssertEqual(c.quarter, q)
            let sensor = SIMD2<Float>(0.2, 0.1)
            let upright: SIMD2<Float>
            switch q {
            case 1: upright = SIMD2(-sensor.y, sensor.x)
            case 2: upright = SIMD2(-sensor.x, -sensor.y)
            case 3: upright = SIMD2(sensor.y, -sensor.x)
            default: upright = sensor
            }
            XCTAssertEqual(c.screen(upright: upright), c.turned(sensor))
        }
    }

    func testTheHandCenterIsTakenOnTheLongSideAndNeedsEnoughJoints() {
        let size = SIMD2<Float>(640, 480)
        XCTAssertNil(HandWatcher.center(of: Array(repeating: SIMD2<Float>(0.5, 0.5), count: 4), imageSize: size))
        let c = HandWatcher.center(of: Array(repeating: SIMD2<Float>(1, 1), count: 8), imageSize: size)
        XCTAssertEqual(c?.x ?? 0, 0.5, accuracy: 1e-5)
        XCTAssertEqual(c?.y ?? 0, 0.375, accuracy: 1e-5)
    }

    func testTheGalleryLoopsThroughWhatTheViewerMayShow() {
        let ids = Gallery.all.map(\.id)
        let open: (String) -> Bool = { Gallery.isFree($0) }
        let free = ids.filter(open)
        XCTAssertGreaterThan(free.count, 1)
        XCTAssertEqual(Gallery.step(from: free[0], by: 1, allows: open), free[1])
        XCTAssertEqual(Gallery.step(from: free[0], by: -1, allows: open), free.last)
        XCTAssertEqual(Gallery.step(from: free.last!, by: 1, allows: open), free[0])
        XCTAssertEqual(Gallery.step(from: "inconnu", by: 1, allows: open), free[0])
        XCTAssertEqual(Gallery.step(from: ids[1], by: 1, allows: { _ in true }), ids[2])
        XCTAssertEqual(Gallery.step(from: "earth", by: 1, allows: { _ in false }), "earth")
    }

    /// Le moteur de suivi ramène la main au repère de l'écran comme il le fait des yeux : ce qui va vers la droite
    /// de l'image de la caméra va vers la gauche du spectateur.
    func testTheTrackerTurnsCameraImageMovesIntoViewerSwipes() {
        let tracker = HeadTrackingEngine()
        let seen = expectation(description: "geste")
        var gestures: [HandGesture] = []
        tracker.onHand = { g in
            gestures.append(g)
            if case .swipe = g { seen.fulfill() }
        }
        for i in 0...5 {
            let x = -0.2 + 0.08 * Float(i)
            tracker.handSeen(HandSighting(center: SIMD2<Float>(x, 0), timestamp: Double(i) * 0.05))
        }
        wait(for: [seen], timeout: 2)
        XCTAssertEqual(gestures, [.swipe(-1)])
    }

    func testHandGesturesAreOnByDefaultAndKeptInOldSettings() throws {
        XCTAssertTrue(Tuning().hands)
        let old = try JSONDecoder().decode(Tuning.self, from: Data(#"{"autoSpin": false}"#.utf8))
        XCTAssertTrue(old.hands)
        XCTAssertFalse(old.autoSpin)
        var off = Tuning()
        off.hands = false
        let back = try JSONDecoder().decode(Tuning.self, from: JSONEncoder().encode(off))
        XCTAssertFalse(back.hands)
    }
}

/// Le tutoriel des gestes.
final class TutorialTests: XCTestCase {
    func testTheTutorialShowsEveryGestureOnceWithText() {
        let steps = TutorialView.steps
        XCTAssertEqual(steps.map(\.motion), TutorialView.Motion.allCases)
        for step in steps {
            XCTAssertFalse(step.title.isEmpty)
            XCTAssertFalse(step.text.isEmpty)
        }
    }

    func testTheTutorialIsShownOnceEvenToViewersWelcomedBeforeIt() throws {
        XCTAssertFalse(Tuning().tutored)
        let old = try JSONDecoder().decode(Tuning.self, from: Data(#"{"welcomed": true}"#.utf8))
        XCTAssertTrue(old.welcomed)
        XCTAssertFalse(old.tutored, "une version plus ancienne n'a pas montré le tutoriel : il s'ouvrira une fois")
        var seen = Tuning()
        seen.tutored = true
        XCTAssertTrue(try JSONDecoder().decode(Tuning.self, from: JSONEncoder().encode(seen)).tutored)
    }
}
