import XCTest
import simd
@testable import Projection

final class OffAxisTests: XCTestCase {
    /// Un écran de 14 × 10 cm, bien droit.
    let screen = ScreenQuad(width: 0.14, height: 0.10)

    /// Un générateur déterministe : les tests donnent le même résultat à chaque fois.
    struct Dice {
        var state: UInt64 = 0x2545F4914F6CDD1D
        mutating func next(_ range: ClosedRange<Float>) -> Float {
            state ^= state << 13
            state ^= state >> 7
            state ^= state << 17
            return range.lowerBound + Float(state % 1_000_000) / 1_000_000 * (range.upperBound - range.lowerBound)
        }
    }

    func testEyeFacingTheCentreGivesASymmetricFrustum() throws {
        let view = try XCTUnwrap(OffAxis.view(eye: Vec3(0, 0.05, 0.5), screen: screen, near: 0.05, far: 10))
        XCTAssertEqual(view.frustum.left, -view.frustum.right, accuracy: 1e-6)
        XCTAssertEqual(view.frustum.bottom, -view.frustum.top, accuracy: 1e-6)
        // À 50 cm d'un écran de 14 cm de large, le plan proche à 5 cm fait 1,4 cm de large.
        XCTAssertEqual(view.frustum.right - view.frustum.left, 0.014, accuracy: 1e-6)
        XCTAssertEqual(view.frustum.top - view.frustum.bottom, 0.010, accuracy: 1e-6)
    }

    func testEyeOffCentreGivesAnAsymmetricFrustum() throws {
        let view = try XCTUnwrap(OffAxis.view(eye: Vec3(0.10, 0.05, 0.5), screen: screen, near: 0.05, far: 10))
        // L'œil est à droite : le bord gauche de l'écran est plus loin de l'axe que le bord droit.
        XCTAssertEqual(view.frustum.left, -0.017, accuracy: 1e-6)
        XCTAssertEqual(view.frustum.right, -0.003, accuracy: 1e-6)
    }

    func testIntersectionFormula() throws {
        // S = E + t (P − E), t = n·(H − E) / n·(P − E)
        let eye = Vec3(0, 0, 1)
        let hit = try XCTUnwrap(OffAxis.intersection(eye: eye, toward: Vec3(1, 0, -1), screen: screen))
        XCTAssertEqual(hit.x, 0.5, accuracy: 1e-6)
        XCTAssertEqual(hit.y, 0, accuracy: 1e-6)
        XCTAssertEqual(hit.z, 0, accuracy: 1e-6)
        // Un rayon parallèle à l'écran ne le traverse jamais.
        XCTAssertNil(OffAxis.intersection(eye: eye, toward: Vec3(1, 0, 1), screen: screen))
        // Un point derrière l'œil non plus.
        XCTAssertNil(OffAxis.intersection(eye: eye, toward: Vec3(0, 0, 2), screen: screen))
    }

    func testScreenCornersStayOnTheEdgesOfThePicture() throws {
        var dice = Dice()
        for _ in 0..<200 {
            let pose = ScreenPose(elevation: dice.next(0.5...1.57), roll: dice.next(-0.2...0.2))
            let quad = pose.quad(width: dice.next(0.06...0.2), height: dice.next(0.06...0.2))
            let eye = quad.center + quad.normal * dice.next(0.2...1) + quad.right * dice.next(-0.4...0.4) + quad.up * dice.next(-0.3...0.3)
            let view = try XCTUnwrap(OffAxis.view(eye: eye, screen: quad, near: 0.02, far: 10))
            let expected: [(Vec3, Float, Float)] = [(quad.bottomLeft, -1, -1), (quad.bottomRight, 1, -1), (quad.topLeft, -1, 1), (quad.topRight, 1, 1)]
            for (corner, x, y) in expected {
                let p = try XCTUnwrap(view.normalized(corner))
                XCTAssertEqual(p.x, x, accuracy: 2e-4)
                XCTAssertEqual(p.y, y, accuracy: 2e-4)
            }
        }
    }

    func testMatrixAgreesWithTheRayThroughTheScreen() throws {
        var dice = Dice()
        for _ in 0..<500 {
            let pose = ScreenPose(elevation: dice.next(0.6...1.57), roll: dice.next(-0.15...0.15))
            let quad = pose.quad(width: 0.14, height: 0.10)
            let eye = quad.center + quad.normal * dice.next(0.25...0.9) + quad.right * dice.next(-0.3...0.3) + quad.up * dice.next(-0.2...0.3)
            // Un point de la pièce : derrière l'écran, ou un peu devant (les objets qui sortent du cadre).
            let point = quad.point(u: dice.next(-0.5...1.5), v: dice.next(-0.5...1.5)) + quad.normal * dice.next(-0.4...0.1)
            let view = try XCTUnwrap(OffAxis.view(eye: eye, screen: quad, near: 0.02, far: 10))
            let image = try XCTUnwrap(view.normalized(point))
            let uv = try XCTUnwrap(OffAxis.screenUV(eye: eye, toward: point, screen: quad))
            XCTAssertEqual(image.x, uv.x * 2 - 1, accuracy: 1e-3)
            XCTAssertEqual(image.y, uv.y * 2 - 1, accuracy: 1e-3)
        }
    }

    func testPointsInTheScreenPlaneDoNotMoveWithTheHead() throws {
        let point = screen.point(u: 0.3, v: 0.8)
        for x in stride(from: Float(-0.3), through: 0.3, by: 0.1) {
            let uv = try XCTUnwrap(OffAxis.screenUV(eye: Vec3(x, 0.2, 0.6), toward: point, screen: screen))
            XCTAssertEqual(uv.x, 0.3, accuracy: 1e-5)
            XCTAssertEqual(uv.y, 0.8, accuracy: 1e-5)
        }
    }

    func testMovingRightRevealsTheLeftWall() throws {
        // Le fond du mur gauche : dans le plan du bord gauche de l'écran, 15 cm derrière.
        let deep = Vec3(-0.07, 0.05, -0.15)
        let centred = try XCTUnwrap(OffAxis.screenUV(eye: Vec3(0, 0.05, 0.55), toward: deep, screen: screen))
        let right = try XCTUnwrap(OffAxis.screenUV(eye: Vec3(0.15, 0.05, 0.55), toward: deep, screen: screen))
        let left = try XCTUnwrap(OffAxis.screenUV(eye: Vec3(-0.15, 0.05, 0.55), toward: deep, screen: screen))
        // Le mur gauche occupe l'image du bord gauche (u = 0) jusqu'à ce point : plus on va à droite, plus on en voit.
        XCTAssertGreaterThan(right.x, centred.x)
        XCTAssertGreaterThan(centred.x, left.x)
        // Assez loin à gauche, le mur gauche disparaît derrière le bord de l'écran.
        let farLeft = try XCTUnwrap(OffAxis.screenUV(eye: Vec3(-0.40, 0.05, 0.55), toward: deep, screen: screen))
        XCTAssertLessThan(farLeft.x, 0)
    }

    func testObjectsInFrontOfTheScreenMoveAgainstTheHead() throws {
        // Un objet 5 cm devant la vitre.
        let front = Vec3(0, 0.05, 0.05)
        let centred = try XCTUnwrap(OffAxis.screenUV(eye: Vec3(0, 0.05, 0.55), toward: front, screen: screen))
        let right = try XCTUnwrap(OffAxis.screenUV(eye: Vec3(0.15, 0.05, 0.55), toward: front, screen: screen))
        XCTAssertLessThan(right.x, centred.x)
    }

    func testDepthRunsFromNearToFar() throws {
        let eye = Vec3(0.03, 0.08, 0.5)
        let view = try XCTUnwrap(OffAxis.view(eye: eye, screen: screen, near: 0.05, far: 4))
        let near = try XCTUnwrap(view.normalized(eye + Vec3(0, 0, -0.05)))
        let far = try XCTUnwrap(view.normalized(eye + Vec3(0, 0, -4)))
        XCTAssertEqual(near.z, -1, accuracy: 1e-4)
        XCTAssertEqual(far.z, 1, accuracy: 1e-4)
        // Derrière l'œil : pas d'image.
        XCTAssertNil(view.normalized(eye + Vec3(0, 0, 0.1)))
    }

    func testCameraTransformIsTheInverseOfTheView() throws {
        let quad = ScreenPose(elevation: 1.2, roll: 0.1).quad(width: 0.14, height: 0.10)
        let view = try XCTUnwrap(OffAxis.view(eye: Vec3(0.1, 0.3, 0.5), screen: quad, near: 0.02, far: 10))
        let product = view.view * view.cameraTransform
        for column in 0..<4 {
            for row in 0..<4 {
                XCTAssertEqual(product[column][row], column == row ? 1 : 0, accuracy: 1e-5)
            }
        }
    }

    /// iPhone Duo à moitié plié : la moitié relevée et la moitié couchée sont deux vitres qui se touchent à la pliure.
    /// Vu du même œil, un point de la pliure tombe au bord bas de l'une et au bord haut de l'autre, au même endroit
    /// en largeur : l'image passe d'une moitié à l'autre sans se casser.
    func testTheTwoHalvesOfAFoldedScreenMeetAtTheHinge() throws {
        let raised = ScreenPose(elevation: 70 * .pi / 180).quad(width: 0.12, height: 0.085)
        let deck = raised.deck(depth: 0.085)
        XCTAssertEqual(simd_distance(deck.normal, Vec3(0, 1, 0)), 0, accuracy: 1e-5)
        XCTAssertEqual(simd_distance(deck.topLeft, raised.bottomLeft), 0, accuracy: 1e-6)
        XCTAssertEqual(simd_distance(deck.topRight, raised.bottomRight), 0, accuracy: 1e-6)
        var dice = Dice()
        for _ in 0..<20 {
            let eye = Vec3(dice.next(-0.2...0.2), dice.next(0.15...0.4), dice.next(0.25...0.6))
            let above = try XCTUnwrap(OffAxis.view(eye: eye, screen: raised, near: 0.02, far: 10))
            let below = try XCTUnwrap(OffAxis.view(eye: eye, screen: deck, near: 0.02, far: 10))
            let hinge = Vec3(dice.next(-0.06...0.06), 0, 0)
            let a = try XCTUnwrap(above.normalized(hinge)), b = try XCTUnwrap(below.normalized(hinge))
            XCTAssertEqual(a.y, -1, accuracy: 1e-3)
            XCTAssertEqual(b.y, 1, accuracy: 1e-3)
            XCTAssertEqual(a.x, b.x, accuracy: 1e-3)
            // Un objet debout dans le coin, devant les deux moitiés : son pied se voit par la moitié couchée, là où
            // le rayon de l'œil touche le bureau.
            let foot = Vec3(hinge.x, 0.01, 0.03)
            let onDesk = try XCTUnwrap(OffAxis.screenUV(eye: eye, toward: foot, screen: deck))
            let drawn = try XCTUnwrap(below.normalized(foot))
            XCTAssertEqual(drawn.x, onDesk.x * 2 - 1, accuracy: 1e-3)
            XCTAssertEqual(drawn.y, onDesk.y * 2 - 1, accuracy: 1e-3)
        }
    }

    /// La scène du Duo plié : son sol est la moitié couchée, son mur du fond est juste derrière la moitié relevée,
    /// et elle déborde de l'écran sur les côtés et au-dessus.
    func testTheFoldedStageSitsOnTheDeckAndBehindTheRaisedHalf() {
        let raised = ScreenPose(elevation: 70 * .pi / 180).quad(width: 0.12, height: 0.085)
        let box = RoomBox(window: raised, deck: 0.085, behind: 0.05, apron: 0.02, rise: 0.04)
        XCTAssertEqual(box.floorY, 0, accuracy: 1e-6)
        XCTAssertEqual(box.frontZ, 0.085, accuracy: 1e-6)
        XCTAssertEqual(box.ceilingY, raised.topLeft.y + 0.04, accuracy: 1e-6)
        XCTAssertEqual(box.backZ, -0.05, accuracy: 1e-6)
        XCTAssertEqual(box.width, 0.16, accuracy: 1e-6)
        for corner in raised.corners + raised.deck(depth: 0.085).corners { XCTAssertTrue(box.contains(corner)) }
        // Écran presque à plat en arrière : le mur du fond recule pour rester derrière le haut de l'écran.
        let low = ScreenPose(elevation: 35 * .pi / 180).quad(width: 0.12, height: 0.085)
        let deep = RoomBox(window: low, deck: 0.085, behind: 0.05, apron: 0.02, rise: 0.04)
        XCTAssertLessThan(deep.backZ, low.topLeft.z)
    }

    func testEyeTooCloseOrBehindTheScreenIsRefused() {
        XCTAssertNil(OffAxis.view(eye: Vec3(0, 0.05, 0.001), screen: screen, near: 0.02, far: 10))
        XCTAssertNil(OffAxis.view(eye: Vec3(0, 0.05, -0.3), screen: screen, near: 0.02, far: 10))
    }
}
