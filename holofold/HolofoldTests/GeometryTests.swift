import XCTest
import UIKit
import simd
@testable import Holofold

/// La géométrie de l'illusion : le champ de vision d'un œil à travers un écran, et les matrices qui en découlent.
final class GeometryTests: XCTestCase {
    private let screen = Rig.window(width: 0.07, height: 0.15)
    private let middle = SIMD3<Float>(0, 0.075, 0)

    private func frustum(_ eye: SIMD3<Float>) -> Frustum {
        FrustumCalculator.offAxis(screen: screen, eye: eye, near: 0.02, far: 6)
    }

    private func finite(_ m: simd_float4x4) -> Bool {
        for c in [m.columns.0, m.columns.1, m.columns.2, m.columns.3] {
            for i in 0..<4 where !c[i].isFinite { return false }
        }
        return true
    }

    // 1. L'œil bien en face.
    func testCenteredEyeGivesSymmetricFrustum() {
        let f = frustum(middle + SIMD3<Float>(0, 0, 0.4))
        XCTAssertEqual(f.left, -f.right, accuracy: 1e-7)
        XCTAssertEqual(f.bottom, -f.top, accuracy: 1e-7)
        XCTAssertEqual(f.right, 0.035 * 0.02 / 0.4, accuracy: 1e-7)
        XCTAssertEqual(f.top, 0.075 * 0.02 / 0.4, accuracy: 1e-7)
        XCTAssertEqual(f.distance, 0.4, accuracy: 1e-6)
        XCTAssertTrue(f.isValid)
    }

    // 2 et 3. L'œil à gauche, puis à droite : le champ de vision penche de l'autre côté.
    func testEyeMovedSideways() {
        let k: Float = 0.02 / 0.4
        let left = frustum(middle + SIMD3<Float>(-0.05, 0, 0.4))
        XCTAssertEqual(left.left, (-0.035 + 0.05) * k, accuracy: 1e-7)
        XCTAssertEqual(left.right, (0.035 + 0.05) * k, accuracy: 1e-7)
        XCTAssertGreaterThan(left.left + left.right, 0)
        let right = frustum(middle + SIMD3<Float>(0.05, 0, 0.4))
        XCTAssertEqual(right.left, -left.right, accuracy: 1e-7)
        XCTAssertEqual(right.right, -left.left, accuracy: 1e-7)
        // La largeur du champ ne change pas : l'écran a toujours la même taille.
        XCTAssertEqual(left.right - left.left, right.right - right.left, accuracy: 1e-7)
    }

    // 4 et 5. L'œil plus haut, puis plus bas.
    func testEyeMovedVertically() {
        let k: Float = 0.02 / 0.4
        let up = frustum(middle + SIMD3<Float>(0, 0.04, 0.4))
        XCTAssertEqual(up.bottom, (-0.075 - 0.04) * k, accuracy: 1e-7)
        XCTAssertEqual(up.top, (0.075 - 0.04) * k, accuracy: 1e-7)
        let down = frustum(middle + SIMD3<Float>(0, -0.04, 0.4))
        XCTAssertEqual(down.bottom, -up.top, accuracy: 1e-7)
        XCTAssertEqual(down.top, -up.bottom, accuracy: 1e-7)
    }

    // 6 et 7. Plus près, le champ s'élargit ; plus loin, il se resserre, exactement en proportion.
    func testEyeCloserAndFarther() {
        let near = frustum(middle + SIMD3<Float>(0, 0, 0.2))
        let usual = frustum(middle + SIMD3<Float>(0, 0, 0.4))
        let far = frustum(middle + SIMD3<Float>(0, 0, 0.8))
        XCTAssertEqual(near.right, usual.right * 2, accuracy: 1e-7)
        XCTAssertEqual(far.right, usual.right / 2, accuracy: 1e-7)
        XCTAssertEqual(near.top, usual.top * 2, accuracy: 1e-7)
    }

    // 9 et 10. D'autres tailles d'écran, d'autres orientations : les quatre coins tombent sur les quatre coins de l'image.
    func testCornersMapToCornersForAnyScreen() {
        let screens = [
            Rig.window(width: 0.07, height: 0.15), Rig.window(width: 0.15, height: 0.07),
            Rig.window(width: 0.2, height: 0.28), Rig.window(width: 0.111, height: 0.079),
        ]
        for s in screens {
            for eye in [SIMD3<Float>(0.03, 0.2, 0.35), SIMD3<Float>(-0.12, 0.01, 0.6), SIMD3<Float>(0, s.height / 2, 0.25)] {
                let checks: [(SIMD3<Float>, SIMD2<Float>)] = [(s.pa, SIMD2(0, 0)), (s.pb, SIMD2(1, 0)), (s.pc, SIMD2(0, 1)), (s.pd, SIMD2(1, 1))]
                for (corner, wanted) in checks {
                    let uv = ProjectionMatrixBuilder.project(corner, on: s, eye: eye)
                    XCTAssertEqual(uv.x, wanted.x, accuracy: 1e-4)
                    XCTAssertEqual(uv.y, wanted.y, accuracy: 1e-4)
                }
            }
        }
    }

    /// La stabilité dans l'espace : un point du plan de l'écran se dessine toujours au même endroit, où que soit l'œil.
    func testPointOnScreenPlaneNeverMoves() {
        let point = SIMD3<Float>(0.012, 0.11, 0)
        let wanted = SIMD2<Float>((0.012 + 0.035) / 0.07, 0.11 / 0.15)
        for eye in [SIMD3<Float>(0, 0.075, 0.4), SIMD3<Float>(-0.1, 0.2, 0.3), SIMD3<Float>(0.15, -0.05, 0.7), SIMD3<Float>(0.02, 0.09, 0.15)] {
            let uv = ProjectionMatrixBuilder.project(point, on: screen, eye: eye)
            XCTAssertEqual(uv.x, wanted.x, accuracy: 1e-4)
            XCTAssertEqual(uv.y, wanted.y, accuracy: 1e-4)
        }
    }

    /// Un objet derrière l'écran suit la tête ; un objet devant part à l'opposé. C'est ce qui le fait paraître fixe.
    func testParallaxDirection() {
        let behind = SIMD3<Float>(0, 0.075, -0.1), front = SIMD3<Float>(0, 0.075, 0.05)
        let a = middle + SIMD3<Float>(-0.05, 0, 0.4), b = middle + SIMD3<Float>(0.05, 0, 0.4)
        XCTAssertGreaterThan(ProjectionMatrixBuilder.project(behind, on: screen, eye: b).x, ProjectionMatrixBuilder.project(behind, on: screen, eye: a).x)
        XCTAssertLessThan(ProjectionMatrixBuilder.project(front, on: screen, eye: b).x, ProjectionMatrixBuilder.project(front, on: screen, eye: a).x)
        // La valeur exacte, par triangles semblables : x = e·z/(d+z) pour un point de l'axe à la profondeur z.
        let x = ProjectionMatrixBuilder.project(behind, on: screen, eye: b).x
        XCTAssertEqual((x - 0.5) * 0.07, 0.05 * 0.1 / 0.5, accuracy: 1e-5)
    }

    func testMatricesStayFiniteEverywhere() {
        for x in stride(from: Float(-0.5), through: 0.5, by: 0.25) {
            for y in stride(from: Float(-0.5), through: 0.5, by: 0.25) {
                for z in [Float(-0.2), 0, 0.001, 0.03, 0.4, 3] {
                    let v = ProjectionMatrixBuilder.eyeView(screen: screen, eye: SIMD3<Float>(x, y, z))
                    XCTAssertTrue(finite(v.projection) && finite(v.view) && finite(v.transform))
                    XCTAssertTrue(v.frustum.isValid, "\(x) \(y) \(z)")
                    // Jamais retournée : les deux premiers termes de la diagonale restent positifs.
                    XCTAssertGreaterThan(v.projection.columns.0.x, 0)
                    XCTAssertGreaterThan(v.projection.columns.1.y, 0)
                }
            }
        }
    }

    // 11 et 12. Les positions impossibles et les champs de vision écrasés sont refusés par la version stricte.
    func testInvalidInputsAreRejected() {
        XCTAssertThrowsError(try FrustumCalculator.checked(screen: screen, eye: SIMD3<Float>(0, 0.075, -0.1), near: 0.02, far: 6)) {
            XCTAssertEqual($0 as? FrustumError, .eyeTooClose)
        }
        XCTAssertThrowsError(try FrustumCalculator.checked(screen: screen, eye: SIMD3<Float>(0, 0.075, 0.01), near: 0.02, far: 6)) {
            XCTAssertEqual($0 as? FrustumError, .eyeTooClose)
        }
        XCTAssertThrowsError(try FrustumCalculator.checked(screen: screen, eye: SIMD3<Float>(.nan, 0, 0.4), near: 0.02, far: 6)) {
            XCTAssertEqual($0 as? FrustumError, .notFinite)
        }
        let flat = ScreenRect(pa: SIMD3<Float>(0, 0, 0), pb: SIMD3<Float>(0.07, 0, 0), pc: SIMD3<Float>(0, 0, 0))
        XCTAssertFalse(flat.isValid)
        XCTAssertThrowsError(try FrustumCalculator.checked(screen: flat, eye: SIMD3<Float>(0, 0, 0.4), near: 0.02, far: 6)) {
            XCTAssertEqual($0 as? FrustumError, .degenerateScreen)
        }
        XCTAssertThrowsError(try FrustumCalculator.checked(screen: screen, eye: SIMD3<Float>(0, 0.075, 0.4), near: 0.5, far: 0.1)) {
            XCTAssertEqual($0 as? FrustumError, .badPlanes)
        }
        XCTAssertNoThrow(try FrustumCalculator.checked(screen: screen, eye: SIMD3<Float>(0, 0.075, 0.4), near: 0.02, far: 6))
    }

    func testScreenBasisAndNormal() {
        XCTAssertTrue(screen.isValid)
        XCTAssertEqual(simd_distance(screen.right, SIMD3<Float>(1, 0, 0)), 0, accuracy: 1e-6)
        XCTAssertEqual(simd_distance(screen.up, SIMD3<Float>(0, 1, 0)), 0, accuracy: 1e-6)
        // La normale pointe vers le spectateur.
        XCTAssertEqual(simd_distance(screen.normal, SIMD3<Float>(0, 0, 1)), 0, accuracy: 1e-6)
        XCTAssertEqual(simd_distance(screen.pd, SIMD3<Float>(0.035, 0.15, 0)), 0, accuracy: 1e-6)
        XCTAssertEqual(screen.width, 0.07, accuracy: 1e-6)
        XCTAssertEqual(screen.height, 0.15, accuracy: 1e-6)
        let p = SIMD3<Float>(0.01, 0.1, 0.3)
        let back = screen.world(screen.local(p))
        XCTAssertEqual(simd_distance(p, back), 0, accuracy: 1e-6)
        XCTAssertEqual(screen.local(p).z, screen.distance(to: p), accuracy: 1e-6)
    }

    func testViewMatrixIsTheInverseOfTheCameraTransform() {
        let rig = Rig.corner(width: 0.111, floorDepth: 0.079, wallHeight: 0.079, lift: 85 * .pi / 180)
        for s in [screen, rig.wall, rig.floor] {
            let v = ProjectionMatrixBuilder.eyeView(screen: s, eye: SIMD3<Float>(0.03, 0.25, 0.3))
            let identity = v.view * v.transform
            for i in 0..<4 {
                for j in 0..<4 {
                    XCTAssertEqual(identity[i][j], i == j ? 1 : 0, accuracy: 1e-5)
                }
            }
        }
    }

    /// Metal n'a pas la même convention de profondeur qu'OpenGL : de 0 à 1 au lieu de −1 à 1. Le reste est identique.
    func testMetalAndOpenGLDepthConventions() {
        let f = frustum(middle + SIMD3<Float>(0.02, 0.01, 0.4))
        let gl = ProjectionMatrixBuilder.openGL(f), metal = ProjectionMatrixBuilder.metal(f)
        func depth(_ m: simd_float4x4, _ z: Float) -> Float {
            let c = m * SIMD4<Float>(0, 0, -z, 1)
            return c.z / c.w
        }
        XCTAssertEqual(depth(gl, f.near), -1, accuracy: 1e-4)
        XCTAssertEqual(depth(gl, f.far), 1, accuracy: 1e-4)
        XCTAssertEqual(depth(metal, f.near), 0, accuracy: 1e-4)
        XCTAssertEqual(depth(metal, f.far), 1, accuracy: 1e-4)
        let p = SIMD4<Float>(0.01, -0.02, -0.5, 1)
        let a = gl * p, b = metal * p
        XCTAssertEqual(a.x / a.w, b.x / b.w, accuracy: 1e-6)
        XCTAssertEqual(a.y / a.w, b.y / b.w, accuracy: 1e-6)
    }

    /// Les structures envoyées à la carte graphique ont la taille que les programmes Metal attendent.
    func testUniformLayouts() {
        XCTAssertEqual(MemoryLayout<CameraUniforms>.stride, 208)
        XCTAssertEqual(MemoryLayout<StereoUniforms>.stride, 48)
        XCTAssertEqual(MemoryLayout<StereoUniforms>.offset(of: \.lens), 16)
        XCTAssertEqual(MemoryLayout<StereoUniforms>.offset(of: \.view), 32)
        let v = ProjectionMatrixBuilder.eyeView(screen: screen, eye: middle + SIMD3<Float>(0, 0, 0.4))
        let u = v.uniforms
        XCTAssertEqual(u.cameraPosition, v.eye)
        let clip = u.viewProjectionMatrix * SIMD4<Float>(0.035, 0.15, 0, 1)
        XCTAssertEqual(clip.x / clip.w, 1, accuracy: 1e-4)
        XCTAssertEqual(clip.y / clip.w, 1, accuracy: 1e-4)
    }

    /// Sur l'iPhone Duo plié, un point de la pliure se dessine au bas du mur et en haut du sol, à la même abscisse :
    /// l'image ne casse pas au pli.
    func testFoldSeamIsContinuous() {
        for degrees in [Float(60), 85, 90, 110] {
            let rig = Rig.corner(width: 0.111, floorDepth: 0.079, wallHeight: 0.079, lift: degrees * .pi / 180)
            let eye = SIMD3<Float>(0.04, 0.3, 0.28)
            for x in [Float(-0.05), 0, 0.03] {
                let onHinge = SIMD3<Float>(x, 0, 0)
                let wall = ProjectionMatrixBuilder.project(onHinge, on: rig.wall, eye: eye)
                let floor = ProjectionMatrixBuilder.project(onHinge, on: rig.floor, eye: eye)
                XCTAssertEqual(wall.x, floor.x, accuracy: 1e-4)
                XCTAssertEqual(wall.y, 0, accuracy: 1e-4)
                XCTAssertEqual(floor.y, 1, accuracy: 1e-4)
            }
        }
    }

    // La calibration de l'écran : points, points d'image et mètres ne se confondent pas.
    func testScreenCalibration() {
        // 2868 points d'image à 460 par pouce : 15,84 cm. 956 points d'interface tiennent dedans.
        let perMeter = ScreenCalibrationEngine.pointsPerMeter(nativeLong: 2868, pointsLong: 956, pixelsPerInch: 460)
        XCTAssertEqual(956 / perMeter, 2868 / 460 * 0.0254, accuracy: 1e-5)
        XCTAssertEqual(ScreenCalibrationEngine.density(machine: "iPhone14,4", scale: 3, pad: false),
                       ScreenCalibrationEngine.Density(pixelsPerInch: 476, verified: true))
        XCTAssertFalse(ScreenCalibrationEngine.density(machine: "inconnu", scale: 3, pad: false).verified)
        XCTAssertEqual(ScreenCalibrationEngine.density(machine: "inconnu", scale: 2, pad: true).pixelsPerInch, 264)

        var g = ScreenGeometry()
        g.points = SIMD2<Float>(669, 951)
        g.size = SIMD2<Float>(0.111, 0.158)
        g.hinge = 95
        XCTAssertTrue(ScreenCalibrationEngine.isFolded(g))
        let folded = ScreenCalibrationEngine.layout(g, hingeTrim: 0)
        XCTAssertTrue(folded.corner)
        XCTAssertEqual(folded.lift, 85 * .pi / 180, accuracy: 1e-5)
        XCTAssertEqual(folded.wallHeight + folded.floorDepth, 0.158, accuracy: 1e-6)
        // Tenu en largeur, le même appareil à moitié plié n'est pas un petit ordinateur : pas de coin.
        g.points = SIMD2<Float>(951, 669)
        XCTAssertFalse(ScreenCalibrationEngine.isFolded(g))
        g.hinge = 180
        g.points = SIMD2<Float>(669, 951)
        XCTAssertFalse(ScreenCalibrationEngine.layout(g, hingeTrim: 0).corner)
        XCTAssertEqual(ScreenCalibrationEngine.layout(g, hingeTrim: 0, halved: true).width, 0.0555, accuracy: 1e-6)

        // L'objectif suit le petit côté du haut de l'appareil quand on le tourne.
        let size = SIMD2<Float>(0.07, 0.15)
        XCTAssertGreaterThan(ScreenCalibrationEngine.nominalMount(size: size, orientation: .portrait).y, 0.06)
        XCTAssertLessThan(ScreenCalibrationEngine.nominalMount(size: size, orientation: .portraitUpsideDown).y, -0.06)
        XCTAssertLessThan(ScreenCalibrationEngine.nominalMount(size: SIMD2<Float>(0.15, 0.07), orientation: .landscapeRight).x, -0.06)
        XCTAssertGreaterThan(ScreenCalibrationEngine.nominalMount(size: SIMD2<Float>(0.15, 0.07), orientation: .landscapeLeft).x, 0.06)
    }
}
