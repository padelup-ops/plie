import XCTest
import simd
@testable import Projection

final class ScreenPoseTests: XCTestCase {
    func assertEqual(_ a: Vec3, _ b: Vec3, accuracy: Float = 1e-5, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(a.x, b.x, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(a.y, b.y, accuracy: accuracy, file: file, line: line)
        XCTAssertEqual(a.z, b.z, accuracy: accuracy, file: file, line: line)
    }

    func testUprightScreen() {
        let pose = ScreenPose(gravity: Vec3(0, -9.81, 0))
        XCTAssertEqual(pose.elevation, .pi / 2, accuracy: 1e-5)
        XCTAssertEqual(pose.roll, 0, accuracy: 1e-5)
        assertEqual(pose.rotation * Vec3(0, 1, 0), Vec3(0, 1, 0))
        assertEqual(pose.rotation * Vec3(0, 0, 1), Vec3(0, 0, 1))
    }

    func testScreenLyingFlatFacesTheCeiling() {
        let pose = ScreenPose(gravity: Vec3(0, 0, -1))
        XCTAssertEqual(pose.elevation, 0, accuracy: 1e-5)
        // La normale de l'écran est la verticale ; le bas de l'écran regarde le spectateur.
        assertEqual(pose.rotation * Vec3(0, 0, 1), Vec3(0, 1, 0))
        assertEqual(pose.rotation * Vec3(0, -1, 0), Vec3(0, 0, 1))
        assertEqual(pose.rotation * Vec3(1, 0, 0), Vec3(1, 0, 0))
    }

    func testLeaningBackKeepsTheFloorLevel() {
        for degrees in stride(from: Float(20), through: 90, by: 5) {
            let e = degrees * .pi / 180
            let pose = ScreenPose(gravity: Vec3(0, -sin(e), -cos(e)))
            XCTAssertEqual(pose.elevation, e, accuracy: 1e-4)
            XCTAssertEqual(pose, ScreenPose(elevation: e))
            // Le haut de l'écran part en arrière, la normale regarde vers le haut.
            assertEqual(pose.rotation * Vec3(0, 1, 0), Vec3(0, sin(e), -cos(e)), accuracy: 1e-4)
            assertEqual(pose.rotation * Vec3(0, 0, 1), Vec3(0, cos(e), sin(e)), accuracy: 1e-4)
            let quad = pose.quad(width: 0.14, height: 0.10)
            // Le bord bas est sur le bureau, à l'origine ; le bord haut est à h·sin(e).
            assertEqual(quad.bottomCenter, Vec3(0, 0, 0), accuracy: 1e-5)
            XCTAssertEqual(quad.topLeft.y, 0.10 * sin(e), accuracy: 1e-5)
            XCTAssertEqual(quad.width, 0.14, accuracy: 1e-5)
            XCTAssertEqual(quad.height, 0.10, accuracy: 1e-5)
        }
    }

    func testRotationIsAProperRotationForAnyGravity() {
        var dice = OffAxisTests.Dice()
        for _ in 0..<300 {
            let g = Vec3(dice.next(-1...1), dice.next(-1...0.2), dice.next(-1...0.3))
            guard simd_length(g) > 0.2 else { continue }
            let r = ScreenPose(gravity: g).rotation
            XCTAssertEqual(simd_determinant(r), 1, accuracy: 1e-4)
            let identity = r * r.transpose
            for i in 0..<3 {
                for j in 0..<3 { XCTAssertEqual(identity[i][j], i == j ? 1 : 0, accuracy: 1e-4) }
            }
            // La gravité, ramenée dans la pièce, pointe toujours droit vers le sol.
            assertEqual(r * simd_normalize(g), Vec3(0, -1, 0), accuracy: 1e-4)
        }
    }

    func testRollKeepsTheLowestCornerOnTheDesk() {
        let pose = ScreenPose(elevation: 70 * .pi / 180, roll: 8 * .pi / 180)
        XCTAssertEqual(pose.roll, 8 * .pi / 180, accuracy: 1e-4)
        let quad = pose.quad(width: 0.14, height: 0.10)
        XCTAssertEqual(quad.corners.map(\.y).min() ?? 1, 0, accuracy: 1e-6)
        // Le côté droit est le plus bas.
        XCTAssertLessThan(quad.bottomRight.y, quad.bottomLeft.y)
        XCTAssertEqual(quad.bottomCenter.x, 0, accuracy: 1e-6)
        XCTAssertEqual(quad.bottomCenter.z, 0, accuracy: 1e-6)
    }

    func testInterfaceRotation() {
        // Appareil couché, haut à gauche : la droite de l'appareil pointe vers le haut de l'interface.
        assertEqual(InterfaceRotation.landscapeRight.toInterface(Vec3(1, 0, 0)), Vec3(0, 1, 0))
        assertEqual(InterfaceRotation.landscapeLeft.toInterface(Vec3(1, 0, 0)), Vec3(0, -1, 0))
        assertEqual(InterfaceRotation.upsideDown.toInterface(Vec3(1, 2, 3)), Vec3(-1, -2, 3))
        assertEqual(InterfaceRotation.portrait.toInterface(Vec3(1, 2, 3)), Vec3(1, 2, 3))
    }

    func testSettlingFindsTheQuarterTurnFromGravity() {
        // Écran relevé à 72°, le haut de l'appareil (là où est la caméra) à gauche : la gravité tire le long de −x.
        let e: Float = 72 * .pi / 180
        let sideways = Vec3(-sin(e), 0, -cos(e))
        XCTAssertEqual(InterfaceRotation.settling(sideways), .landscapeRight)
        let pose = ScreenPose(gravity: InterfaceRotation.landscapeRight.toInterface(sideways))
        XCTAssertEqual(pose.elevation, e, accuracy: 1e-4)
        XCTAssertEqual(pose.roll, 0, accuracy: 1e-4)
        // Les trois autres sens.
        XCTAssertEqual(InterfaceRotation.settling(Vec3(0, -sin(e), -cos(e))), .portrait)
        XCTAssertEqual(InterfaceRotation.settling(Vec3(sin(e), 0, -cos(e))), .landscapeLeft)
        XCTAssertEqual(InterfaceRotation.settling(Vec3(0, sin(e), -cos(e))), .upsideDown)
        // À plat, on ne sait pas : on garde ce qu'on avait.
        XCTAssertNil(InterfaceRotation.settling(Vec3(0.05, 0.02, -1)))
        XCTAssertEqual(InterfaceRotation.settling(Vec3(0.05, 0.02, -1), keeping: .landscapeLeft), .landscapeLeft)
        // Penché presque en diagonale : pas de bascule tant que ce n'est pas net.
        let diagonal = Vec3(-0.62, -0.58, -0.3)
        XCTAssertEqual(InterfaceRotation.settling(diagonal, keeping: .portrait), .portrait)
        XCTAssertEqual(InterfaceRotation.settling(Vec3(-0.85, -0.2, -0.3), keeping: .portrait), .landscapeRight)
    }

    func testTiltCalibration() throws {
        // Le capteur a un petit biais : à plat, il ne lit pas exactement (0, 0, -1).
        let biased = simd_normalize(Vec3(0.03, -0.02, -1))
        let calibration = try XCTUnwrap(TiltCalibration(flatGravity: biased * 9.81))
        assertEqual(calibration.corrected(biased), Vec3(0, 0, -1), accuracy: 1e-5)
        // Après calibration, l'appareil à plat est lu comme parfaitement à plat.
        XCTAssertEqual(ScreenPose(gravity: calibration.corrected(biased)).elevation, 0, accuracy: 1e-3)
        // Appareil debout : ce n'est pas « à plat », on refuse.
        XCTAssertNil(TiltCalibration(flatGravity: Vec3(0, -1, 0)))
        XCTAssertNil(TiltCalibration(flatGravity: Vec3(0, 0, 0)))
    }

    func testRoomContainsTheWindow() {
        var dice = OffAxisTests.Dice()
        for _ in 0..<200 {
            let pose = ScreenPose(elevation: dice.next(0...1.57), roll: dice.next(-0.2...0.2))
            let quad = pose.quad(width: 0.14, height: 0.10)
            let room = RoomBox(window: quad, elevation: pose.elevation, depth: 0.15)
            for corner in quad.corners { XCTAssertTrue(room.contains(corner)) }
        }
    }

    func testRoomFloorIsTheDeskWhenTheScreenIsRaised() {
        let pose = ScreenPose(elevation: 70 * .pi / 180)
        let quad = pose.quad(width: 0.14, height: 0.10)
        let room = RoomBox(window: quad, elevation: pose.elevation, depth: 0.15)
        XCTAssertEqual(room.floorY, 0, accuracy: 1e-6)
        XCTAssertEqual(room.ceilingY, 0.10 * sin(70 * Float.pi / 180), accuracy: 1e-5)
        XCTAssertEqual(room.backZ, -0.10 * cos(70 * Float.pi / 180) - 0.15, accuracy: 1e-5)
        XCTAssertEqual(room.width, 0.14, accuracy: 1e-5)
    }

    func testRoomBecomesAWellWhenTheScreenLiesFlat() {
        let pose = ScreenPose(elevation: 0)
        let quad = pose.quad(width: 0.14, height: 0.10)
        let room = RoomBox(window: quad, elevation: pose.elevation, depth: 0.15)
        XCTAssertEqual(room.floorY, -0.15, accuracy: 1e-5)
        XCTAssertEqual(room.ceilingY, 0, accuracy: 1e-5)
        XCTAssertEqual(room.depth, 0.10, accuracy: 1e-5)
    }

    func testPhysicalSizeOfKnownScreens() {
        // iPhone 15 Pro : 393 × 852 points en @3x, 460 ppp. Diagonale annoncée : 6,1 pouces, soit 155 mm.
        let w = ScreenMetrics.millimeters(points: 393, model: "iPhone16,1", nativeScale: 3)
        let h = ScreenMetrics.millimeters(points: 852, model: "iPhone16,1", nativeScale: 3)
        XCTAssertEqual(w, 65.1, accuracy: 0.2)
        XCTAssertEqual(h, 141.1, accuracy: 0.3)
        XCTAssertEqual((w * w + h * h).squareRoot(), 155, accuracy: 1.5)
        // iPhone 13 mini : 375 × 812 points, 2,88 pixels par point, 476 ppp, 5,4 pouces (137 mm).
        let mw = ScreenMetrics.millimeters(points: 375, model: "iPhone14,4", nativeScale: 2.88)
        let mh = ScreenMetrics.millimeters(points: 812, model: "iPhone14,4", nativeScale: 2.88)
        XCTAssertEqual((mw * mw + mh * mh).squareRoot(), 137, accuracy: 1.5)
        // Un modèle inconnu (l'iPhone Duo, par exemple) prend la finesse des iPhone récents.
        XCTAssertEqual(ScreenMetrics.pixelsPerInch(model: "iPhone99,1"), 460)
        XCTAssertEqual(ScreenMetrics.pixelsPerInch(model: "iPad99,1"), 264)
    }
}
