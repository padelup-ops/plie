import SceneKit
import XCTest
import simd
@testable import Holofold

/// Le cube casse-tête : les tours, la face montrée par le pavé, le mélange, la remise en ordre et la scène.
final class TwistTests: XCTestCase {
    private let right = TwistMove(axis: 0, layer: 1, way: -1)
    private let top = TwistMove(axis: 1, layer: 1, way: -1)
    private let front = SIMD3<Int>(0, 0, 1)
    private let up = SIMD3<Int>(0, 1, 0)

    private var everyMove: [TwistMove] {
        var out: [TwistMove] = []
        for axis in 0..<3 {
            for layer in [-1, 0, 1, nil] as [Int?] {
                for way in [1, -1] { out.append(TwistMove(axis: axis, layer: layer, way: way)) }
            }
        }
        return out
    }

    // MARK: L'état

    func testANewCubeIsInOrder() {
        let cube = TwistState()
        XCTAssertEqual(cube.cubies.count, 26, "vingt-six pièces : il n'y en a pas au centre")
        XCTAssertEqual(Set(cube.cubies.map(\.at)).count, 26)
        XCTAssertTrue(cube.isSolved)
        // Chaque face montre neuf fois sa couleur, et les six couleurs sont différentes.
        var seen = Set<Int>()
        for axis in 0..<3 {
            for sign in [1, -1] {
                var toward = SIMD3<Int>(0, 0, 0)
                toward[axis] = sign
                let other = axis == 1 ? SIMD3<Int>(0, 0, 1) : SIMD3<Int>(0, 1, 0)
                let face = cube.face(front: toward, up: other)
                XCTAssertEqual(face, Array(repeating: TwistState.face(axis: axis, sign: sign), count: 9))
                seen.insert(face[0])
            }
        }
        XCTAssertEqual(seen, Set(0..<6))
        XCTAssertEqual(Twist.colours.count, 6)
        XCTAssertEqual(Set(Twist.colours).count, 6)
    }

    func testAQuarterTurnMovesVectorsTheRightWay() {
        // Sens direct : X amène Y sur Z, Y amène Z sur X, Z amène X sur Y.
        XCTAssertEqual(TwistState.turn(SIMD3<Int>(0, 1, 0), axis: 0, way: 1), SIMD3<Int>(0, 0, 1))
        XCTAssertEqual(TwistState.turn(SIMD3<Int>(0, 0, 1), axis: 1, way: 1), SIMD3<Int>(1, 0, 0))
        XCTAssertEqual(TwistState.turn(SIMD3<Int>(1, 0, 0), axis: 2, way: 1), SIMD3<Int>(0, 1, 0))
        for axis in 0..<3 {
            let v = SIMD3<Int>(1, -1, 0)
            XCTAssertEqual(TwistState.turn(TwistState.turn(v, axis: axis, way: 1), axis: axis, way: -1), v)
            var axisVector = SIMD3<Int>(0, 0, 0)
            axisVector[axis] = 1
            XCTAssertEqual(TwistState.turn(axisVector, axis: axis, way: 1), axisVector, "l'axe ne bouge pas")
        }
        // Le même tour, fait avec des nombres à virgule : la scène et l'état sont d'accord.
        for axis in 0..<3 {
            var axisVector = SIMD3<Float>(0, 0, 0)
            axisVector[axis] = 1
            let turned = simd_act(simd_quatf(angle: .pi / 2, axis: axisVector), SIMD3<Float>(1, 2, 3))
            let exact = TwistState.turn(SIMD3<Int>(1, 2, 3), axis: axis, way: 1)
            XCTAssertEqual(turned.x, Float(exact.x), accuracy: 1e-4)
            XCTAssertEqual(turned.y, Float(exact.y), accuracy: 1e-4)
            XCTAssertEqual(turned.z, Float(exact.z), accuracy: 1e-4)
        }
    }

    func testATurnAndItsInverseCancel() {
        for move in everyMove {
            var cube = TwistState()
            cube.apply(move)
            XCTAssertEqual(Set(cube.cubies.map(\.at)).count, 26, "\(move)")
            XCTAssertEqual(cube.isSolved, move.layer == nil, "seul le cube tourné tout entier reste en ordre : \(move)")
            cube.apply(move.inverse)
            XCTAssertEqual(cube, TwistState(), "\(move)")
            for _ in 0..<4 { cube.apply(move) }
            XCTAssertEqual(cube, TwistState(), "quatre quarts de tour : \(move)")
        }
        // Un tour qui ne veut rien dire ne change rien.
        var cube = TwistState()
        cube.apply(TwistMove(axis: 7, layer: 1, way: 1))
        cube.apply(TwistMove(axis: 0, layer: 1, way: 0))
        cube.apply(TwistMove(axis: 0, layer: 5, way: 1))
        XCTAssertEqual(cube, TwistState())
    }

    func testAKnownSequenceComesBackAfterSixRounds() {
        // Deux faces voisines tournées tour à tour (l'une, l'autre, l'une à l'envers, l'autre à l'envers) : la
        // suite remet le cube en ordre au bout de six fois, pas avant.
        var cube = TwistState()
        for round in 1...6 {
            for move in [right, top, right.inverse, top.inverse] { cube.apply(move) }
            XCTAssertEqual(cube.isSolved, round == 6, "tour \(round)")
        }
        XCTAssertEqual(cube, TwistState())
    }

    func testTheFaceShownFollowsTheCube() {
        var cube = TwistState()
        // Le cube entier tourné vers la droite : la face de gauche vient devant.
        cube.apply(TwistMove(axis: 1, layer: nil, way: 1))
        XCTAssertEqual(cube.face(front: front, up: up), Array(repeating: TwistState.face(axis: 0, sign: -1), count: 9))
        // Basculé vers le haut : la face du dessous vient devant.
        cube = TwistState()
        cube.apply(TwistMove(axis: 0, layer: nil, way: -1))
        XCTAssertEqual(cube.face(front: front, up: up), Array(repeating: TwistState.face(axis: 1, sign: -1), count: 9))

        // La ligne du haut poussée vers la droite : elle seule change, et prend la couleur de la face de gauche.
        cube = TwistState()
        cube.apply(TwistMove(axis: 1, layer: 1, way: 1))
        let left = TwistState.face(axis: 0, sign: -1), ahead = TwistState.face(axis: 2, sign: 1)
        XCTAssertEqual(cube.face(front: front, up: up), [left, left, left, ahead, ahead, ahead, ahead, ahead, ahead])
        // La colonne de droite poussée vers le haut : elle prend la couleur de la face du dessous.
        cube = TwistState()
        cube.apply(TwistMove(axis: 0, layer: 1, way: -1))
        let under = TwistState.face(axis: 1, sign: -1)
        XCTAssertEqual(cube.face(front: front, up: up), [ahead, ahead, under, ahead, ahead, under, ahead, ahead, under])
    }

    // MARK: Le pavé

    func testASwipeTurnsTheRowOrColumnUnderTheFinger() {
        let side = TwistPad.side
        // En haut à gauche, vers la droite : la ligne du haut part à droite.
        XCTAssertEqual(TwistPad.swipe(start: CGPoint(x: 5, y: 5), move: CGSize(width: 40, height: 3), side: side),
                       TwistMove(axis: 1, layer: 1, way: 1))
        // En bas, vers la gauche.
        XCTAssertEqual(TwistPad.swipe(start: CGPoint(x: side - 5, y: side - 5), move: CGSize(width: -40, height: 6), side: side),
                       TwistMove(axis: 1, layer: -1, way: -1))
        // À droite, vers le haut : la colonne de droite monte.
        XCTAssertEqual(TwistPad.swipe(start: CGPoint(x: side - 5, y: side / 2), move: CGSize(width: 2, height: -40), side: side),
                       TwistMove(axis: 0, layer: 1, way: -1))
        // Au milieu, vers le bas.
        XCTAssertEqual(TwistPad.swipe(start: CGPoint(x: side / 2, y: 5), move: CGSize(width: 0, height: 40), side: side),
                       TwistMove(axis: 0, layer: 0, way: 1))
        // Un doigt qui a à peine bougé, ou des valeurs absurdes : rien.
        XCTAssertNil(TwistPad.swipe(start: CGPoint(x: 5, y: 5), move: CGSize(width: 6, height: 4), side: side))
        XCTAssertNil(TwistPad.swipe(start: CGPoint(x: 5, y: 5), move: CGSize(width: 40, height: 0), side: 0))
        XCTAssertNil(TwistPad.swipe(start: CGPoint(x: CGFloat.nan, y: 5), move: CGSize(width: 40, height: 0), side: side))
        // Un départ hors du pavé est ramené sur son bord.
        XCTAssertEqual(TwistPad.swipe(start: CGPoint(x: -20, y: side + 30), move: CGSize(width: 30, height: 0), side: side)?.layer, -1)

        // Ce que le geste annonce est ce que le cube fait : la ligne poussée à droite montre ensuite la face de gauche.
        var cube = TwistState()
        if let move = TwistPad.swipe(start: CGPoint(x: 5, y: 5), move: CGSize(width: 40, height: 0), side: side) { cube.apply(move) }
        XCTAssertEqual(cube.face(front: front, up: up)[0], TwistState.face(axis: 0, sign: -1))
    }

    func testTheStatusLineSaysWhereTheCubeIs() {
        var status = TwistTable.Status(solved: true, busy: false, turns: 0, apart: false, canUndo: false, face: [])
        let inOrder = TwistPad.line(status)
        status.turns = 14
        let won = TwistPad.line(status)
        status.solved = false
        let playing = TwistPad.line(status)
        status.busy = true
        let busy = TwistPad.line(status)
        XCTAssertEqual(Set([inOrder, won, playing, busy]).count, 4)
        XCTAssertTrue(won.contains("14"))
        XCTAssertTrue(playing.contains("14"))
    }

    // MARK: Retenir, mélanger

    func testTurnsAreRememberedWithoutDetours() {
        var history: [TwistMove] = []
        Twist.record(right, into: &history)
        Twist.record(top, into: &history)
        XCTAssertEqual(history, [right, top])
        Twist.record(top.inverse, into: &history)
        XCTAssertEqual(history, [right], "un tour et son contraire ne laissent rien")
        for _ in 0..<3 { Twist.record(right, into: &history) }
        XCTAssertTrue(history.isEmpty, "quatre fois le même tour ne laissent rien")

        // Ce qui est retenu, défait à l'envers, remet toujours le cube en ordre.
        var dice = Dice(seed: 99)
        var cube = TwistState()
        let moves = everyMove
        for _ in 0..<300 {
            let move = moves[Int(dice.next() % UInt64(moves.count))]
            cube.apply(move)
            Twist.record(move, into: &history)
        }
        XCTAssertLessThanOrEqual(history.count, 300)
        for move in history.reversed() { cube.apply(move.inverse) }
        XCTAssertEqual(cube, TwistState())
    }

    func testAScrambleNeverTurnsTheSameFaceTwiceInARow() {
        var dice = Dice(seed: 7)
        let moves = Twist.scramble(count: 40, dice: &dice)
        XCTAssertEqual(moves.count, 40)
        for (a, b) in zip(moves, moves.dropFirst()) {
            XCTAssertFalse(a.axis == b.axis && a.layer == b.layer)
        }
        XCTAssertTrue(moves.allSatisfy { (0...2).contains($0.axis) && ($0.layer == 1 || $0.layer == -1) && abs($0.way) == 1 })
        var cube = TwistState()
        for move in moves { cube.apply(move) }
        XCTAssertFalse(cube.isSolved)
        // La même graine donne le même mélange.
        var again = Dice(seed: 7)
        XCTAssertEqual(Twist.scramble(count: 40, dice: &again), moves)
        var empty = Dice(seed: 7)
        XCTAssertTrue(Twist.scramble(count: 0, dice: &empty).isEmpty)
    }

    // MARK: La table

    func testAHandTurnTakesItsTimeThenCounts() {
        let table = TwistTable(seed: 3)
        XCTAssertEqual(table.status(now: 10), TwistTable.Status(solved: true, busy: false, turns: 0, apart: false, canUndo: false,
                                                                face: Array(repeating: TwistState.face(axis: 2, sign: 1), count: 9)))
        XCTAssertTrue(table.turn(top, now: 10))
        // À mi-course : le cube n'a pas encore changé, la tranche est en route.
        let midway = table.frame(now: 10 + TwistTable.slow / 2)
        XCTAssertEqual(midway.state, TwistState())
        XCTAssertEqual(midway.moving, top)
        XCTAssertEqual(midway.progress, 0.5, accuracy: 0.02)
        XCTAssertFalse(table.status(now: 10 + TwistTable.slow / 2).solved)
        // Après : le tour est fait, et il peut être défait.
        let after = table.frame(now: 10 + TwistTable.slow + 0.01)
        var expected = TwistState()
        expected.apply(top)
        XCTAssertEqual(after.state, expected)
        XCTAssertNil(after.moving)
        let status = table.status(now: 11)
        XCTAssertEqual(status.turns, 1)
        XCTAssertFalse(status.solved)
        XCTAssertTrue(status.canUndo)
        XCTAssertFalse(status.busy)

        // Le tour contraire : en ordre, en deux tours, plus rien à défaire.
        XCTAssertTrue(table.turn(top.inverse, now: 11))
        let done = table.status(now: 12)
        XCTAssertTrue(done.solved)
        XCTAssertEqual(done.turns, 2)
        XCTAssertFalse(done.canUndo)
        // On recommence à tourner : le compte repart.
        XCTAssertTrue(table.turn(right, now: 13))
        XCTAssertEqual(table.status(now: 14).turns, 1)

        // Tourner le cube entier ne compte pas, et un tour absurde est refusé.
        XCTAssertTrue(table.turn(TwistMove(axis: 1, layer: nil, way: 1), now: 14))
        XCTAssertEqual(table.status(now: 15).turns, 1)
        XCTAssertFalse(table.turn(TwistMove(axis: 4, layer: 0, way: 1), now: 15))
        XCTAssertFalse(table.turn(TwistMove(axis: 0, layer: 3, way: 1), now: 15))
        XCTAssertFalse(table.turn(TwistMove(axis: 0, layer: 0, way: 0), now: 15))
    }

    func testOnlyAFewTurnsCanWait() {
        let table = TwistTable(seed: 3)
        var taken = 0
        for _ in 0..<10 where table.turn(top, now: 5) { taken += 1 }
        XCTAssertEqual(taken, 4, "un qui tourne, trois qui attendent")
        // Ils se jouent l'un après l'autre : quatre quarts de tour, le cube est comme au départ.
        XCTAssertEqual(table.frame(now: 5 + TwistTable.slow * 4 + 0.05).state, TwistState())
        XCTAssertTrue(table.status(now: 7).solved)
    }

    func testScrambleThenPutBackInOrder() {
        let table = TwistTable(seed: 11)
        XCTAssertFalse(table.solve(now: 1), "rien à défaire sur un cube en ordre")
        XCTAssertTrue(table.scramble(now: 1))
        // Pendant le mélange : occupé, on ne peut ni tourner ni mélanger de nouveau.
        let during = table.status(now: 1 + TwistTable.fast * 3.5)
        XCTAssertTrue(during.busy)
        XCTAssertFalse(during.solved)
        XCTAssertFalse(table.turn(top, now: 1 + TwistTable.fast * 3.5))
        XCTAssertFalse(table.scramble(now: 1 + TwistTable.fast * 3.5))
        XCTAssertFalse(table.solve(now: 1 + TwistTable.fast * 3.5))

        let end = 1 + TwistTable.fast * Double(TwistTable.mix) + 0.1
        let mixed = table.status(now: end)
        XCTAssertFalse(mixed.busy)
        XCTAssertFalse(mixed.solved)
        XCTAssertTrue(mixed.canUndo)
        XCTAssertEqual(mixed.turns, 0)
        XCTAssertNotEqual(Set(mixed.face).count, 1, "la face de devant n'a plus une seule couleur")

        // Quelques tours à la main, puis la remise en ordre défait tout.
        XCTAssertTrue(table.turn(right, now: end))
        XCTAssertTrue(table.turn(TwistMove(axis: 1, layer: nil, way: -1), now: end + 1))
        XCTAssertEqual(table.status(now: end + 2).turns, 1)
        XCTAssertTrue(table.solve(now: end + 2))
        XCTAssertTrue(table.status(now: end + 2.1).busy)
        let back = table.status(now: end + 2 + TwistTable.fast * Double(TwistTable.mix + 4))
        XCTAssertTrue(back.solved)
        XCTAssertFalse(back.busy)
        XCTAssertFalse(back.canUndo)
        XCTAssertEqual(back.turns, 0)
        XCTAssertEqual(table.frame(now: end + 60).state, TwistState(), "le cube est revenu exactement comme au départ")
    }

    func testAStalledSceneCatchesUp() {
        // La scène n'a pas été dessinée pendant une minute : quand elle revient, le mélange est fini.
        let table = TwistTable(seed: 5)
        XCTAssertTrue(table.scramble(now: 0))
        let late = table.frame(now: 60)
        XCTAssertNil(late.moving)
        XCTAssertFalse(late.state.isSolved)
        XCTAssertFalse(table.status(now: 60).busy)
    }

    func testTakingApartSpreadsThePieces() {
        let table = TwistTable(seed: 3)
        XCTAssertEqual(table.frame(now: 5).apart, 0)
        table.takeApart(true, now: 5)
        XCTAssertTrue(table.status(now: 5).apart)
        let midway = table.frame(now: 5.2).apart
        XCTAssertGreaterThan(midway, 0)
        XCTAssertLessThan(midway, 1)
        XCTAssertEqual(table.frame(now: 6).apart, 1)
        table.takeApart(false, now: 6)
        XCTAssertEqual(table.frame(now: 7).apart, 0)
        // Montrer de nouveau la scène rassemble un cube laissé démonté.
        table.takeApart(true, now: 8)
        table.rest()
        XCTAssertFalse(table.status(now: 8.1).apart)
        XCTAssertEqual(table.frame(now: 8.1).apart, 0)
    }

    func testAPinnedTurnStaysWhereItIs() {
        let table = TwistTable(seed: 3)
        table.pin(turn: 0.5)
        for now in [1.0, 50.0] {
            let frame = table.frame(now: now)
            XCTAssertEqual(frame.progress, 0.5)
            XCTAssertEqual(frame.moving?.layer, 1)
            XCTAssertEqual(frame.state, TwistState())
        }
        XCTAssertFalse(table.turn(top, now: 2))
        XCTAssertFalse(table.scramble(now: 2))
    }

    // MARK: La scène

    func testPiecesSitWhereTheStateSaysTheyAre() {
        let cube = TwistState()
        guard let corner = cube.cubies.first(where: { $0.at == SIMD3<Int>(1, 1, 1) }),
              let low = cube.cubies.first(where: { $0.at == SIMD3<Int>(1, -1, 1) }) else { return XCTFail("pièces introuvables") }
        // Au repos : à sa place, droite.
        let rest = Twist.transform(of: corner, moving: nil, progress: 0, apart: 0)
        XCTAssertEqual(rest.columns.3.x, Twist.pitch, accuracy: 1e-5)
        XCTAssertEqual(rest.columns.3.y, Twist.pitch, accuracy: 1e-5)
        XCTAssertEqual(rest.columns.0.x, 1, accuracy: 1e-5)
        // Démonté : plus loin du centre.
        let apart = Twist.transform(of: corner, moving: nil, progress: 0, apart: 1)
        XCTAssertEqual(apart.columns.3.x, Twist.pitch * (1 + Twist.spread), accuracy: 1e-5)
        XCTAssertLessThanOrEqual(apart.columns.3.y + Twist.size / 2, 0.5, "le cube démonté tient dans la hauteur de l'objet")

        // Une tranche qui a fini de tourner est exactement là où l'état la met après le tour.
        for move in everyMove {
            var after = cube
            after.apply(move)
            for (before, now) in zip(cube.cubies, after.cubies) {
                let swung = Twist.transform(of: before, moving: move, progress: 1, apart: 0)
                let settled = Twist.transform(of: now, moving: nil, progress: 0, apart: 0)
                for column in 0..<4 {
                    XCTAssertEqual(simd_distance(swung[column], settled[column]), 0, accuracy: 1e-4, "\(move)")
                }
            }
        }
        // Une tranche qui tourne n'emmène que ses pièces.
        let top = TwistMove(axis: 1, layer: 1, way: -1)
        XCTAssertNotEqual(Twist.transform(of: corner, moving: top, progress: 0.5, apart: 0), rest)
        XCTAssertEqual(Twist.transform(of: low, moving: top, progress: 0.5, apart: 0), Twist.transform(of: low, moving: nil, progress: 0, apart: 0))
        // À mi-course, la pièce est restée à la même distance de l'axe.
        let half = Twist.transform(of: corner, moving: top, progress: 0.5, apart: 0)
        XCTAssertEqual(simd_length(SIMD2<Float>(half.columns.3.x, half.columns.3.z)), Twist.pitch * Float(2).squareRoot(), accuracy: 1e-4)
        XCTAssertEqual(half.columns.3.y, Twist.pitch, accuracy: 1e-5)
    }

    func testTheSceneHasTwentySixPiecesAndFiftyFourTiles() {
        let e = Twist.exhibit()
        XCTAssertTrue(e.still, "le cube ne tourne pas tout seul : la face de devant reste devant")
        var pieces = 0, tiles = 0
        e.node.enumerateHierarchy { node, _ in
            if node.name == "cubie" { pieces += 1 }
            if node.name == "tile" { tiles += 1 }
        }
        XCTAssertEqual(pieces, 26)
        XCTAssertEqual(tiles, 54, "neuf pastilles par face")
        e.animate?(0)
        // Les pastilles de la face de devant sont bien devant, dans le repère du cube.
        guard let cube = e.node.childNode(withName: "twist", recursively: true) else { return XCTFail("cube introuvable") }
        var ahead = 0
        cube.enumerateHierarchy { node, _ in
            guard node.name == "tile" else { return }
            let place = cube.simdConvertPosition(SIMD3<Float>(0, 0, 0), from: node)
            if place.z > Twist.pitch + Twist.size / 2 { ahead += 1 }
        }
        XCTAssertEqual(ahead, 9)
        // Le cube est une des cartes à collectionner et un objet offert.
        XCTAssertTrue(Gallery.isFree(Twist.id))
        XCTAssertTrue(Gallery.all.contains { $0.id == Twist.id })
    }
}
