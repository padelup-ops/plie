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

    func testALostHandBreaksTheMove() {
        var d = HandSwipeDetector()
        var out = move(&d, from: 0.2, to: 0.05, duration: 0.1)
        out += d.feed(x: nil, at: 0.12)
        out += move(&d, from: -0.05, to: -0.2, duration: 0.1, start: 0.15)
        XCTAssertEqual(out, [], "deux bouts de geste séparés par une main perdue ne font pas un balayage")
    }

    func testTheHandCenterIsTakenOnTheLongSideAndNeedsEnoughJoints() {
        let size = SIMD2<Float>(640, 480)
        XCTAssertNil(HandWatcher.center(of: Array(repeating: SIMD2<Float>(0.5, 0.5), count: 5), imageSize: size))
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
