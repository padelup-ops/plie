import XCTest
import SceneKit
import Metal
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
        // Et cette partie rejouée montre des drones : leurs anneaux sont sortis de leur rangement (à leur vraie taille).
        var rings = 0
        a.node.enumerateHierarchy { node, _ in
            var visible = !node.isHidden
            var up = node.parent
            while visible, let p = up { visible = !p.isHidden; up = p.parent }
            if visible, node.geometry is SCNTorus, simd_length(node.simdWorldTransform.columns.0) > 0.5 { rings += 1 }
        }
        XCTAssertGreaterThan(rings, 0, "des drones à l'écran sur la capture")
    }

    /// La partie rejouée, dessinée pour de vrai (hors écran, par SceneKit et Metal) : les drones roses et les tirs
    /// sont à l'image, en plus de ce que montre le vaisseau seul au début de la partie.
    func testTheReplayedGameDrawsDronesAndBolts() throws {
        guard let device = MTLCreateSystemDefaultDevice() else { throw XCTSkip("pas de Metal ici") }
        /// Les pixels roses (le cœur des drones, les feux des ailes) et tous les pixels vifs (vaisseau, drones, tirs).
        func picture(_ age: Float) -> (pink: Int, bright: Int) {
            let game = Gallery.build(SpaceRun.id)
            _ = Reveal.install(on: game.node)
            let scene = SCNScene()
            scene.background.contents = UIColor.black
            scene.rootNode.addChildNode(game.node)
            let eye = SCNNode()
            eye.camera = SCNCamera()
            eye.camera?.fieldOfView = 60
            eye.camera?.zNear = 0.01
            eye.simdPosition = SIMD3<Float>(0, 0.9, 1.5)
            eye.simdLook(at: SIMD3<Float>(0, 0.35, -0.4))
            scene.rootNode.addChildNode(eye)
            game.animate?(age)
            game.animate?(age)
            let renderer = SCNRenderer(device: device, options: nil)
            renderer.scene = scene
            renderer.pointOfView = eye
            let image = renderer.snapshot(atTime: 0, with: CGSize(width: 240, height: 320), antialiasingMode: .none)
            guard let cg = image.cgImage else { return (0, 0) }
            let w = cg.width, h = cg.height
            var bytes = [UInt8](repeating: 0, count: w * h * 4)
            let drawn = bytes.withUnsafeMutableBytes { raw -> Bool in
                guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(),
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
                return true
            }
            guard drawn else { return (0, 0) }
            var pink = 0, bright = 0
            for i in stride(from: 0, to: bytes.count, by: 4) {
                let r = Int(bytes[i]), g = Int(bytes[i + 1]), b = Int(bytes[i + 2])
                if r > 180, b > 120, r - g > 60 { pink += 1 }
                if max(r, g, b) > 200 { bright += 1 }
            }
            return (pink, bright)
        }
        // Au tout début (temps réel, pas de rejeu) : ni drone ni tir, seulement le vaisseau et ses feux.
        let start = picture(0.01)
        XCTAssertGreaterThan(start.bright, 0, "le vaisseau est dessiné")
        for age: Float in [6, 9, 14, 20] {
            let battle = picture(age)
            XCTAssertGreaterThan(battle.pink, start.pink + 40,
                                 "à \(age) s, des drones à l'image (rose : \(battle.pink) contre \(start.pink))")
            XCTAssertGreaterThan(battle.bright, start.bright + 150,
                                 "à \(age) s, des drones et des tirs à l'image (vif : \(battle.bright) contre \(start.bright))")
        }
    }
}
