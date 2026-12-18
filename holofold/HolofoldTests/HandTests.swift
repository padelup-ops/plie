import XCTest
import Vision
import simd
@testable import Holofold

/// Les gestes de la main devant l'écran : balayage pour changer d'hologramme, pincer pour l'attraper (le tourner,
/// le grossir), ronds de l'index pour le tourner.
final class HandTests: XCTestCase {
    /// Une main ouverte (pouce et index écartés) en `p`.
    private func open(_ p: SIMD2<Float>) -> HandFrame {
        HandFrame(palm: p, grip: p + SIMD2(0, 0.05), pinch: 1.2, tip: p + SIMD2(0, 0.08))
    }

    /// Une main qui pince en `p`.
    private func pinched(_ p: SIMD2<Float>) -> HandFrame {
        HandFrame(palm: p, grip: p + SIMD2(0, 0.05), pinch: 0.1, tip: p + SIMD2(0, 0.05))
    }

    /// La main parcourt `from` → `to` en `duration` secondes, vue trente fois par seconde à partir de `start`.
    private func move(_ r: inout HandGestureReader, from: SIMD2<Float>, to: SIMD2<Float>, duration: Double, start: Double = 0,
                      hand: (SIMD2<Float>) -> HandFrame) -> [HandGesture] {
        let steps = max(1, Int((duration * 30).rounded()))
        var out: [HandGesture] = []
        for i in 0...steps {
            let k = Float(i) / Float(steps)
            out += r.feed(hand(from + (to - from) * k), at: start + duration * Double(i) / Double(steps))
        }
        return out
    }

    private func swipes(_ g: [HandGesture]) -> [HandGesture] {
        g.filter { if case .swipe = $0 { return true } else { return false } }
    }

    private func turned(_ g: [HandGesture]) -> Float {
        g.reduce(Float(0)) { sum, x in if case .turn(let a) = x { return sum + a } else { return sum } }
    }

    private func zoomed(_ g: [HandGesture]) -> Float {
        g.reduce(Float(1)) { f, x in if case .zoom(let z) = x { return f * z } else { return f } }
    }

    // MARK: Le balayage

    func testAClearFastSweepOfTheOpenHandIsOneSwipe() {
        var r = HandGestureReader()
        let out = move(&r, from: SIMD2(0.25, 0), to: SIMD2(-0.25, 0), duration: 0.3, hand: open)
        XCTAssertEqual(swipes(out), [.swipe(-1)])
        XCTAssertEqual(turned(out), 0, "une main ouverte qui passe ne fait pas tourner l'objet")
        var back = HandGestureReader()
        XCTAssertEqual(swipes(move(&back, from: SIMD2(-0.25, 0), to: SIMD2(0.25, 0), duration: 0.3, hand: open)), [.swipe(1)])
    }

    func testAShortOrSlowMoveIsNotASwipe() {
        var r = HandGestureReader()
        // Trop court : le genre de mouvement qu'on fait pour tourner l'objet.
        XCTAssertEqual(swipes(move(&r, from: SIMD2(0.1, 0), to: SIMD2(-0.1, 0), duration: 0.12, hand: open)), [])
        // Assez long, mais lent.
        var slow = HandGestureReader()
        XCTAssertEqual(swipes(move(&slow, from: SIMD2(0.25, 0), to: SIMD2(-0.25, 0), duration: 1.2, hand: open)), [])
    }

    func testASlantedMoveIsNotASwipe() {
        var r = HandGestureReader()
        XCTAssertEqual(swipes(move(&r, from: SIMD2(0.2, 0.2), to: SIMD2(-0.2, -0.2), duration: 0.3, hand: open)), [])
    }

    func testTheHandComingBackAfterASwipeIsNotASecondSwipe() {
        var r = HandGestureReader()
        var out = move(&r, from: SIMD2(0.25, 0), to: SIMD2(-0.25, 0), duration: 0.3, hand: open)
        out += move(&r, from: SIMD2(-0.25, 0), to: SIMD2(0.25, 0), duration: 0.3, start: 0.35, hand: open)
        XCTAssertEqual(swipes(out), [.swipe(-1)])
        XCTAssertEqual(swipes(move(&r, from: SIMD2(0.25, 0), to: SIMD2(-0.25, 0), duration: 0.3, start: 3, hand: open)), [.swipe(-1)])
    }

    func testAFrameOrTwoLostInABlurredSwipeDoesNotBreakIt() {
        var r = HandGestureReader()
        var out = r.feed(open(SIMD2(0.25, 0)), at: 0)
        out += r.feed(open(SIMD2(0.15, 0)), at: 0.033)
        out += r.feed(nil, at: 0.066)
        out += r.feed(nil, at: 0.1)
        out += r.feed(open(SIMD2(-0.1, 0)), at: 0.133)
        XCTAssertEqual(out, [.swipe(-1)])
    }

    func testAHandThatWaitedThenSweepsIsASwipe() {
        var r = HandGestureReader()
        var out: [HandGesture] = []
        for i in 0..<10 { out += r.feed(open(SIMD2(0.25, 0)), at: Double(i) / 30) }
        out += move(&r, from: SIMD2(0.25, 0), to: SIMD2(-0.25, 0), duration: 0.3, start: 10.0 / 30, hand: open)
        XCTAssertEqual(swipes(out), [.swipe(-1)])
    }

    // MARK: Pincer

    func testPinchingHoldsTheObjectAndMovingSidewaysTurnsItWithoutEverSwiping() {
        var r = HandGestureReader()
        var out = r.feed(pinched(SIMD2(0.2, 0)), at: 0)
        XCTAssertEqual(out, [.grab(true)])
        XCTAssertTrue(r.holding)
        // Main pincée, un mouvement rapide de côté : il tourne, il ne change jamais d'objet.
        out = move(&r, from: SIMD2(0.2, 0), to: SIMD2(-0.2, 0), duration: 0.3, start: 0.033, hand: pinched)
        XCTAssertEqual(swipes(out), [])
        XCTAssertLessThan(turned(out), -0.4 * .pi * 2 * 0.8, "la main va vers la gauche : l'objet tourne vers la gauche")
        // Les doigts s'ouvrent : l'objet est lâché.
        out = r.feed(open(SIMD2(-0.2, 0)), at: 0.4)
        XCTAssertEqual(out, [.grab(false)])
        XCTAssertFalse(r.holding)
        // Et la main qui s'en va aussitôt ne balaie pas.
        XCTAssertEqual(swipes(move(&r, from: SIMD2(-0.2, 0), to: SIMD2(0.25, 0), duration: 0.25, start: 0.43, hand: open)), [])
    }

    func testPinchedHandGoingUpMakesTheObjectBiggerAndDownSmaller() {
        var r = HandGestureReader()
        var out = r.feed(pinched(SIMD2(0, 0)), at: 0)
        out += move(&r, from: SIMD2(0, 0), to: SIMD2(0, 0.2), duration: 0.5, start: 0.033, hand: pinched)
        XCTAssertGreaterThan(zoomed(out), 1.4)
        XCTAssertEqual(turned(out), 0, accuracy: 1e-4)
        var down = HandGestureReader()
        var less = down.feed(pinched(SIMD2(0, 0)), at: 0)
        less += move(&down, from: SIMD2(0, 0), to: SIMD2(0, -0.2), duration: 0.5, start: 0.033, hand: pinched)
        XCTAssertLessThan(zoomed(less), 0.7)
    }

    func testAPinchedHandTurningWhileDriftingUpOrDownDoesNotZoom() {
        var r = HandGestureReader()
        var out = r.feed(pinched(SIMD2(0.2, 0)), at: 0)
        // De côté, en montant un peu sans le vouloir : il tourne, la taille ne bouge pas.
        out += move(&r, from: SIMD2(0.2, 0), to: SIMD2(-0.2, 0.06), duration: 0.4, start: 0.033, hand: pinched)
        XCTAssertEqual(zoomed(out), 1)
        XCTAssertLessThan(turned(out), -2)
        // Et en hauteur avec un peu de côté : il grossit, sans tourner.
        var up = HandGestureReader()
        var grow = up.feed(pinched(.zero), at: 0)
        grow += move(&up, from: .zero, to: SIMD2(0.04, 0.2), duration: 0.5, start: 0.033, hand: pinched)
        XCTAssertGreaterThan(zoomed(grow), 1.4)
        XCTAssertEqual(turned(grow), 0)
    }

    func testAfterAPauseThePinchedHandCanGoTheOtherWay() {
        var r = HandGestureReader()
        var out = r.feed(pinched(SIMD2(0.1, 0)), at: 0)
        out += move(&r, from: SIMD2(0.1, 0), to: SIMD2(-0.1, 0), duration: 0.3, start: 0.033, hand: pinched)
        XCTAssertLessThan(turned(out), -1)
        // La main s'arrête, toujours pincée, puis monte : cette fois elle grossit l'objet.
        for i in 0..<16 { out += r.feed(pinched(SIMD2(-0.1, 0)), at: 0.37 + Double(i) / 30) }
        let then = move(&r, from: SIMD2(-0.1, 0), to: SIMD2(-0.1, 0.2), duration: 0.5, start: 0.9, hand: pinched)
        XCTAssertGreaterThan(zoomed(then), 1.4)
        XCTAssertEqual(turned(then), 0)
        XCTAssertTrue(r.holding)
    }

    func testThePinchDoesNotFlickerBetweenItsTwoThresholds() {
        var r = HandGestureReader()
        var out = r.feed(HandFrame(palm: .zero, grip: .zero, pinch: 0.2, tip: nil), at: 0)
        // Entre les deux seuils, la prise tient.
        out += r.feed(HandFrame(palm: .zero, grip: .zero, pinch: 0.42, tip: nil), at: 0.033)
        out += r.feed(HandFrame(palm: .zero, grip: .zero, pinch: 0.28, tip: nil), at: 0.066)
        XCTAssertEqual(out, [.grab(true)])
        XCTAssertTrue(r.holding)
    }

    func testAHoldIsReleasedWhenTheHandIsLostForLong() {
        var r = HandGestureReader()
        _ = r.feed(pinched(.zero), at: 0)
        XCTAssertEqual(r.feed(nil, at: 0.1), [])
        XCTAssertEqual(r.feed(nil, at: 0.5), [.grab(false)])
        XCTAssertFalse(r.holding)
    }

    // MARK: Les ronds de l'index

    func testCirclesWithTheIndexTurnTheObjectOnceEachAndNeverSwipe() {
        var r = HandGestureReader()
        var out: [HandGesture] = []
        // Deux ronds dans le sens des aiguilles d'une montre, en deux secondes, de 6 cm de rayon.
        for i in 0...60 {
            let a = -Float(i) / 30 * 2 * .pi
            let tip = SIMD2<Float>(0.06 * cos(a), 0.06 * sin(a))
            out += r.feed(HandFrame(palm: tip * 0.5 + SIMD2(0, -0.08), grip: tip, pinch: 1.0, tip: tip), at: Double(i) / 30)
        }
        XCTAssertEqual(swipes(out), [])
        // Le début du premier rond sert à le reconnaître : il reste entre un tour un quart et deux tours.
        XCTAssertGreaterThan(turned(out), 1.25 * 2 * .pi, "dans le sens des aiguilles d'une montre : l'objet tourne à droite")
        XCTAssertLessThan(turned(out), 2 * 2 * .pi)
    }

    func testAStraightMoveOfTheIndexIsNotACircle() {
        var r = HandGestureReader()
        let out = move(&r, from: SIMD2(0.05, 0), to: SIMD2(-0.05, 0), duration: 1, hand: open)
        XCTAssertEqual(turned(out), 0)
    }

    func testAStillOrTremblingHandDoesNothing() {
        var r = HandGestureReader()
        var out: [HandGesture] = []
        for i in 0..<60 {
            out += r.feed(open(SIMD2(0.1 + (i % 2 == 0 ? 0.002 : -0.002), 0.001 * Float(i % 3))), at: Double(i) / 30)
        }
        XCTAssertEqual(out, [])
    }

    // MARK: La main dans l'image

    func testTheHandIsLookedForInTheImageTurnedLikeTheFace() {
        XCTAssertEqual(HandWatcher.orientation(quarter: 0), .up)
        XCTAssertEqual(HandWatcher.orientation(quarter: 1), .left)
        XCTAssertEqual(HandWatcher.orientation(quarter: 2), .down)
        XCTAssertEqual(HandWatcher.orientation(quarter: 3), .right)
        XCTAssertEqual(HandWatcher.orientation(quarter: -1), .right)
        let watcher = HandWatcher()
        watcher.quarter = 5
        XCTAssertEqual(watcher.quarter, 1)
        var converter = CoordinateConverter()
        XCTAssertLessThan(converter.screen(upright: SIMD2<Float>(0.3, 0)).x, 0)
        converter.mapping = AxisMapping(signX: -1)
        XCTAssertGreaterThan(converter.screen(upright: SIMD2<Float>(0.3, 0)).x, 0)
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

    func testAPinchIsMeasuredAgainstTheSizeOfTheHand() {
        let size = SIMD2<Float>(640, 480)
        XCTAssertEqual(HandWatcher.place(SIMD2(1, 1), imageSize: size), SIMD2(0.5, 0.375))
        var joints: [VNHumanHandPoseObservation.JointName: SIMD2<Float>] = [
            .wrist: SIMD2(0, -0.1), .middleMCP: SIMD2(0, 0), .indexMCP: SIMD2(-0.02, 0), .littleMCP: SIMD2(0.03, -0.01),
            .thumbTip: SIMD2(-0.05, 0.05), .indexTip: SIMD2(0.05, 0.05),
        ]
        let open = HandWatcher.sighting(joints, at: 0)
        XCTAssertNotNil(open.palm)
        XCTAssertEqual(open.pinch ?? 0, 1, accuracy: 1e-4)
        XCTAssertEqual(open.grip ?? .zero, SIMD2(0, 0.05))
        joints[.indexTip] = SIMD2(-0.045, 0.05)
        XCTAssertLessThan(HandWatcher.sighting(joints, at: 0).pinch ?? 1, 0.1)
        XCTAssertNil(HandWatcher.sighting([.wrist: .zero, .thumbTip: .zero], at: 0).palm, "trop peu d'articulations")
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
    /// de l'image remise droite va vers la gauche du spectateur.
    func testTheTrackerTurnsCameraImageMovesIntoViewerSwipes() {
        let tracker = HeadTrackingEngine()
        let seen = expectation(description: "geste")
        var gestures: [HandGesture] = []
        var presences: [HandPresence] = []
        tracker.onHandNear = { presences.append($0) }
        tracker.onHand = { g in
            gestures.append(g)
            if case .swipe = g { seen.fulfill() }
        }
        for i in 0...9 {
            let x = -0.25 + 0.05 * Float(i)
            tracker.handSeen(HandSighting(palm: SIMD2<Float>(x, 0), pinch: 1.2, timestamp: Double(i) / 30))
        }
        wait(for: [seen], timeout: 2)
        XCTAssertEqual(gestures, [.swipe(-1)])
        XCTAssertEqual(presences.first, .near)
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
