import XCTest
import SceneKit
import simd
@testable import Holofold

/// La bataille spatiale : la règle du jeu se vérifie sans écran, pas de temps par pas de temps.
final class SpaceRunTests: XCTestCase {
    /// Fait avancer le jeu de `seconds` secondes, par images de 1/60 s, et rend tout ce qui s'est passé.
    private func play(_ run: inout SpaceRun, _ seconds: Float) -> [SpaceRun.Event] {
        var all: [SpaceRun.Event] = []
        var t: Float = 0
        while t < seconds {
            all += run.step(dt: 1 / 60)
            t += 1 / 60
        }
        return all
    }

    func testTheFingerSteersTheShipWithinItsLane() {
        // Le doigt à gauche près du pli : le vaisseau va à gauche, en haut. À droite près du bord avant : à droite, en bas.
        let highLeft = SpaceRun.aim(u: -0.5, v: 0)
        XCTAssertEqual(highLeft.x, SpaceRun.xRange.lowerBound, accuracy: 1e-5)
        XCTAssertEqual(highLeft.y, SpaceRun.yRange.upperBound, accuracy: 1e-5)
        let lowRight = SpaceRun.aim(u: 0.5, v: 1)
        XCTAssertEqual(lowRight.x, SpaceRun.xRange.upperBound, accuracy: 1e-5)
        XCTAssertEqual(lowRight.y, SpaceRun.yRange.lowerBound, accuracy: 1e-5)
        let middle = SpaceRun.aim(u: 0, v: 0.475)
        XCTAssertEqual(middle.x, 0, accuracy: 1e-5)
        XCTAssertTrue(SpaceRun.yRange.contains(middle.y))
        // Un point absurde ne fait jamais sortir le vaisseau de sa voie.
        let wild = SpaceRun.aim(u: .nan, v: .infinity)
        XCTAssertTrue(SpaceRun.xRange.contains(wild.x) && SpaceRun.yRange.contains(wild.y))

        var run = SpaceRun(seed: 3)
        run.target = SIMD2<Float>(5, -5)
        _ = play(&run, 1)
        XCTAssertEqual(run.ship.x, SpaceRun.xRange.upperBound, accuracy: 0.01)
        XCTAssertEqual(run.ship.y, SpaceRun.yRange.lowerBound, accuracy: 0.01)
        XCTAssertEqual(run.ship.z, SpaceRun.shipZ)
    }

    func testAShotDestroysTheDroneInFrontOfTheShipAndScores() {
        var run = SpaceRun(seed: 5)
        run.nextFoe = 100   // aucun autre drone
        run.foes[0] = SpaceRun.Foe(pos: SIMD3<Float>(run.ship.x, run.ship.y, -0.6), speed: 0, phase: 0, live: true)
        let events = play(&run, 1)
        XCTAssertTrue(events.contains(.shot))
        XCTAssertTrue(events.contains(.kill))
        XCTAssertFalse(run.foes[0].live)
        XCTAssertEqual(run.score, SpaceRun.points)
        XCTAssertEqual(run.best, SpaceRun.points)
        XCTAssertTrue(run.bursts.contains { $0.live }, "une explosion à la place du drone")
        XCTAssertEqual(run.lives, SpaceRun.lifeCount)
    }

    func testADroneOffToTheSideIsMissed() {
        var run = SpaceRun(seed: 5)
        run.nextFoe = 100
        run.foes[0] = SpaceRun.Foe(pos: SIMD3<Float>(run.ship.x + 0.3, run.ship.y, -0.6), speed: 0, phase: 0, live: true)
        // Il louvoie : on fige son mouvement de côté en le laissant immobile en z, et on vérifie sur une courte durée.
        let events = play(&run, 0.5)
        XCTAssertFalse(events.contains(.kill))
        XCTAssertEqual(run.score, 0)
    }

    func testACollisionCostsALifeThenTheShieldProtects() {
        var run = SpaceRun(seed: 9)
        run.nextFoe = 100
        run.nextShot = 100   // pas de tir : le drone doit atteindre le vaisseau
        run.foes[0] = SpaceRun.Foe(pos: run.ship, speed: 0, phase: 0, live: true)
        run.foes[1] = SpaceRun.Foe(pos: run.ship, speed: 0, phase: 0, live: true)
        let first = run.step(dt: 1 / 60)
        XCTAssertEqual(first, [.hurt])
        XCTAssertEqual(run.lives, SpaceRun.lifeCount - 1)
        XCTAssertGreaterThan(run.shielded, 0)
        // Le second drone touche aussi le vaisseau, mais le bouclier tient.
        _ = run.step(dt: 1 / 60)
        XCTAssertEqual(run.lives, SpaceRun.lifeCount - 1)
    }

    func testTheLastLifeEndsTheGameThenANewOneStartsAndTheBestScoreStays() {
        var run = SpaceRun(seed: 11, best: 40)
        run.score = 70
        run.lives = 1
        run.nextFoe = 100
        run.nextShot = 100
        run.foes[0] = SpaceRun.Foe(pos: run.ship, speed: 0, phase: 0, live: true)
        let events = run.step(dt: 1 / 60)
        XCTAssertTrue(events.contains(.hurt))
        XCTAssertTrue(events.contains(.over))
        XCTAssertNotNil(run.overFor)
        XCTAssertEqual(run.best, 70)
        // Pendant la pause, rien n'arrive.
        let frozen = run.ship
        XCTAssertFalse(play(&run, 1).contains(.shot))
        XCTAssertEqual(run.ship, frozen)
        // Puis une nouvelle partie commence toute seule.
        XCTAssertTrue(play(&run, SpaceRun.restartDelay).contains(.restart))
        XCTAssertNil(run.overFor)
        XCTAssertEqual(run.score, 0)
        XCTAssertEqual(run.lives, SpaceRun.lifeCount)
        XCTAssertEqual(run.best, 70)
        XCTAssertFalse(run.foes.contains { $0.live })
    }

    func testDronesKeepComingFasterAndEverythingStaysInTheScene() {
        var run = SpaceRun(seed: 21)
        let early = (run.spawnEvery, run.foeSpeed)
        var seen = 0
        for _ in 0..<(60 * 40) {
            _ = run.step(dt: 1 / 60)
            seen = max(seen, run.foes.filter(\.live).count)
            for foe in run.foes where foe.live {
                XCTAssertTrue(foe.pos.x.isFinite && foe.pos.y.isFinite && foe.pos.z.isFinite)
                XCTAssertTrue(SpaceRun.xRange.contains(foe.pos.x))
                XCTAssertLessThanOrEqual(foe.pos.z, SpaceRun.goneZ + 0.05)
            }
            XCTAssertTrue(SpaceRun.xRange.contains(run.ship.x) && SpaceRun.yRange.contains(run.ship.y))
        }
        XCTAssertGreaterThan(seen, 1, "plusieurs drones à la fois")
        if run.overFor == nil, run.clock > 10 {
            XCTAssertLessThan(run.spawnEvery, early.0)
            XCTAssertGreaterThan(run.foeSpeed, early.1)
        }
        XCTAssertGreaterThanOrEqual(run.spawnEvery, 0.45)
        XCTAssertLessThanOrEqual(run.foeSpeed, 0.92 + 1e-5)
    }

    func testABadTimeStepChangesNothing() {
        var run = SpaceRun(seed: 2)
        let before = run.ship
        XCTAssertEqual(run.step(dt: .nan), [])
        XCTAssertEqual(run.step(dt: -1), [])
        XCTAssertEqual(run.step(dt: 0), [])
        XCTAssertEqual(run.ship, before)
        XCTAssertEqual(run.clock, 0)
    }

    /// Le jeu est dans la galerie, offert, et sa scène se construit et s'anime sans écran.
    func testTheGameIsInTheGalleryAndItsSceneRuns() {
        XCTAssertTrue(Gallery.all.contains { $0.id == SpaceRun.id })
        XCTAssertTrue(Gallery.isFree(SpaceRun.id))
        let game = Gallery.build(SpaceRun.id)
        XCTAssertTrue(game.still, "le champ de bataille ne tourne pas sur lui-même")
        XCTAssertFalse(game.node.childNodes.isEmpty)
        var age: Float = 0
        while age < 5 {
            game.animate?(age)
            age += 1 / 30
        }
        // Une capture d'écran au temps figé rejoue toujours la même partie.
        let a = Gallery.build(SpaceRun.id), b = Gallery.build(SpaceRun.id)
        a.animate?(6)
        b.animate?(6)
        func shown(_ e: Exhibit) -> [SIMD3<Float>] {
            var out: [SIMD3<Float>] = []
            e.node.enumerateHierarchy { node, _ in
                if !node.isHidden, node.geometry != nil { out.append(node.simdWorldPosition) }
            }
            return out
        }
        XCTAssertEqual(shown(a), shown(b))
        // Et cette partie rejouée montre des drones : leurs anneaux sont visibles.
        var rings = 0
        a.node.enumerateHierarchy { node, _ in
            var visible = !node.isHidden
            var up = node.parent
            while visible, let p = up { visible = !p.isHidden; up = p.parent }
            if visible, node.geometry is SCNTorus { rings += 1 }
        }
        XCTAssertGreaterThan(rings, 0, "des drones à l'écran sur la capture")
    }
}
