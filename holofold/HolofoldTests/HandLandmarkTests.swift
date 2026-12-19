import CoreImage
import CoreML
import QuartzCore
import XCTest
import simd
@testable import Holofold

/// Le suivi de la main avec les modèles de MediaPipe (HandLandmarks.swift). Les valeurs attendues viennent de
/// tools/handmodel/refpipe.py : le même suivi rejoué en Python avec les modèles d'origine, sur deux images de
/// test de MediaPipe (HolofoldTests/Fixtures).
final class HandLandmarkTests: XCTestCase {
    private struct Reference {
        var name: String
        var size: SIMD2<Float>
        /// La paume après fusion des doublons, dans le carré bordé de noir (de 0 à 1).
        var palm: PalmDetection
        var rect: HandRect
        /// Les deux lignes de la matrice de découpe de `rect` pour 224 points.
        var matrix: [Float]
        /// Le carré de l'image suivante, tiré des points.
        var next: HandRect
        var presence: Float
        /// L'écart du pouce et de l'index dans l'espace, rapporté à la taille de la main.
        var pinch: Float
        var points: [SIMD3<Float>]
        /// Les points lus dans le carré `next`.
        var second: [SIMD3<Float>]
        /// Les points attendus par MediaPipe (x et y), qui garde à la première image un angle de travers.
        var official: [SIMD2<Float>]
        var world: [SIMD3<Float>]
    }

    private static let references: [Reference] = [
        Reference(name: "thumb_up", size: SIMD2(382, 406),
                  palm: PalmDetection(score: 0.9591, box: SIMD4(0.37142, 0.39294, 0.67463, 0.6962),
                                      keys: [SIMD2(0.6319, 0.65234), SIMD2(0.44887, 0.45845), SIMD2(0.4187, 0.53075), SIMD2(0.40092, 0.60631), SIMD2(0.39121, 0.68201), SIMD2(0.6306, 0.52251), SIMD2(0.57966, 0.40688)]),
                  rect: HandRect(center: SIMD2(146.872, 190.599), side: 320.113, rotation: -1.053),
                  matrix: [0.708, 1.2414, -71.4548, -1.2414, 0.708, 250.3453],
                  next: HandRect(center: SIMD2(180.685, 219.165), side: 319.629, rotation: -1.199),
                  presence: 0.9905, pinch: 0.685,
                  points: [SIMD3(248.39, 266.08, -0.0), SIMD3(246.04, 217.83, -38.34), SIMD3(222.39, 172.34, -53.92), SIMD3(194.19, 138.67, -63.1), SIMD3(185.19, 105.82, -64.97), SIMD3(151.47, 194.01, -30.64), SIMD3(130.99, 199.6, -58.1), SIMD3(169.51, 206.8, -66.34), SIMD3(179.66, 204.51, -67.39), SIMD3(146.78, 227.93, -19.73), SIMD3(131.48, 231.42, -45.08), SIMD3(178.39, 235.05, -43.99), SIMD3(173.53, 225.86, -37.99), SIMD3(145.06, 257.36, -14.63), SIMD3(134.27, 261.5, -40.52), SIMD3(173.14, 260.57, -31.33), SIMD3(167.25, 249.82, -19.79), SIMD3(144.59, 284.42, -12.82), SIMD3(139.0, 288.68, -25.12), SIMD3(166.49, 283.73, -17.31), SIMD3(168.95, 277.67, -8.25)],
                  second: [SIMD3(251.45, 269.73, -0.0), SIMD3(249.23, 219.14, -33.24), SIMD3(223.82, 174.15, -47.86), SIMD3(196.31, 141.34, -58.08), SIMD3(187.73, 109.37, -61.2), SIMD3(156.55, 196.95, -22.52), SIMD3(130.34, 199.45, -51.55), SIMD3(169.04, 207.68, -61.17), SIMD3(179.98, 205.69, -62.41), SIMD3(152.11, 227.79, -14.1), SIMD3(132.77, 231.6, -42.01), SIMD3(179.0, 236.52, -40.65), SIMD3(175.34, 228.44, -32.4), SIMD3(148.76, 256.0, -11.69), SIMD3(133.93, 260.93, -38.92), SIMD3(172.75, 261.57, -27.44), SIMD3(168.67, 251.26, -12.4), SIMD3(145.91, 282.68, -12.36), SIMD3(137.73, 287.38, -24.5), SIMD3(164.79, 284.22, -14.93), SIMD3(168.31, 277.77, -3.29)],
                  official: [SIMD2(244.0, 272.56), SIMD2(242.53, 217.9), SIMD2(219.52, 167.61), SIMD2(190.88, 132.16), SIMD2(180.93, 101.92), SIMD2(155.66, 191.35), SIMD2(128.81, 189.77), SIMD2(168.78, 206.9), SIMD2(183.58, 210.62), SIMD2(149.81, 223.11), SIMD2(130.06, 225.78), SIMD2(176.3, 236.74), SIMD2(179.76, 229.04), SIMD2(149.89, 251.17), SIMD2(131.04, 254.97), SIMD2(171.92, 261.06), SIMD2(177.25, 252.59), SIMD2(149.86, 276.84), SIMD2(136.7, 283.63), SIMD2(163.11, 283.76), SIMD2(169.69, 279.17)],
                  world: [SIMD3(0.0726, 0.032, 0.0555), SIMD3(0.068, -0.0027, 0.0205), SIMD3(0.056, -0.0346, 0.0018), SIMD3(0.0393, -0.0672, -0.0137), SIMD3(0.0259, -0.0882, -0.0204), SIMD3(0.004, -0.0275, -0.0104), SIMD3(-0.0001, -0.0253, -0.0373), SIMD3(0.0132, -0.0219, -0.0372), SIMD3(0.0256, -0.0195, -0.0194), SIMD3(-0.0038, -0.0036, 0.0013), SIMD3(-0.0076, -0.006, -0.0366), SIMD3(0.0199, -0.0008, -0.0372), SIMD3(0.0162, -0.0031, -0.0014), SIMD3(-0.0071, 0.0188, 0.0071), SIMD3(-0.0036, 0.0173, -0.0262), SIMD3(0.0184, 0.0167, -0.0269), SIMD3(0.0178, 0.0126, 0.0008), SIMD3(0.004, 0.0441, 0.0133), SIMD3(-0.0031, 0.0376, -0.0082), SIMD3(0.0134, 0.0334, -0.0191), SIMD3(0.0192, 0.036, -0.0069)]),
        Reference(name: "pointing_up", size: SIMD2(358, 376),
                  palm: PalmDetection(score: 0.9756, box: SIMD4(0.28083, 0.45468, 0.58533, 0.75918),
                                      keys: [SIMD2(0.48749, 0.75939), SIMD2(0.46762, 0.45187), SIMD2(0.3973, 0.48633), SIMD2(0.34099, 0.5387), SIMD2(0.2968, 0.59873), SIMD2(0.5489, 0.67365), SIMD2(0.5694, 0.5537)]),
                  rect: HandRect(center: SIMD2(135.887, 173.848), side: 297.681, rotation: -0.319),
                  matrix: [1.2619, 0.4168, -52.1224, -0.4168, 1.2619, 79.1929],
                  next: HandRect(center: SIMD2(147.698, 192.811), side: 299.918, rotation: -0.275),
                  presence: 0.9967, pinch: 0.8035,
                  points: [SIMD3(170.26, 279.93, 0.0), SIMD3(192.87, 250.49, -17.58), SIMD3(206.4, 211.34, -28.73), SIMD3(186.83, 191.04, -39.32), SIMD3(158.06, 186.94, -49.15), SIMD3(167.44, 166.35, -16.05), SIMD3(171.01, 123.9, -33.92), SIMD3(171.63, 97.71, -42.88), SIMD3(169.78, 74.21, -48.64), SIMD3(140.31, 178.67, -18.11), SIMD3(150.06, 157.97, -44.34), SIMD3(164.03, 196.24, -48.92), SIMD3(160.09, 209.16, -45.87), SIMD3(119.67, 194.61, -22.29), SIMD3(129.25, 182.99, -50.86), SIMD3(146.38, 215.48, -44.52), SIMD3(141.92, 223.32, -33.36), SIMD3(100.7, 215.75, -27.56), SIMD3(110.74, 202.37, -45.03), SIMD3(127.04, 222.57, -36.72), SIMD3(123.3, 230.11, -26.26)],
                  second: [SIMD3(171.03, 279.75, 0.0), SIMD3(194.26, 249.59, -18.26), SIMD3(207.8, 210.61, -28.86), SIMD3(187.38, 190.64, -38.71), SIMD3(159.49, 185.12, -47.92), SIMD3(169.23, 166.68, -14.4), SIMD3(172.51, 124.93, -31.11), SIMD3(173.27, 97.46, -39.94), SIMD3(171.01, 73.89, -45.73), SIMD3(141.1, 178.08, -15.62), SIMD3(150.01, 157.73, -42.31), SIMD3(163.41, 195.37, -48.11), SIMD3(159.81, 210.42, -45.29), SIMD3(119.83, 194.1, -18.95), SIMD3(131.08, 184.03, -48.43), SIMD3(146.38, 217.08, -44.21), SIMD3(140.29, 225.65, -33.68), SIMD3(100.16, 215.36, -23.17), SIMD3(111.5, 202.76, -41.19), SIMD3(127.66, 223.56, -33.91), SIMD3(123.89, 231.29, -23.81)],
                  official: [SIMD2(171.57, 279.22), SIMD2(193.45, 248.83), SIMD2(206.73, 210.87), SIMD2(188.48, 188.93), SIMD2(158.56, 186.08), SIMD2(169.29, 165.16), SIMD2(171.95, 123.66), SIMD2(173.4, 97.3), SIMD2(169.65, 73.67), SIMD2(140.08, 177.52), SIMD2(149.64, 158.74), SIMD2(163.82, 196.74), SIMD2(161.46, 208.83), SIMD2(118.62, 194.68), SIMD2(127.8, 183.07), SIMD2(145.9, 215.71), SIMD2(143.24, 222.99), SIMD2(99.65, 215.66), SIMD2(110.57, 202.83), SIMD2(126.98, 222.52), SIMD2(124.82, 229.58)],
                  world: [SIMD3(0.0201, 0.0917, 0.0375), SIMD3(0.0419, 0.0599, 0.0203), SIMD3(0.0484, 0.0329, 0.0022), SIMD3(0.0411, 0.0111, -0.0253), SIMD3(0.0131, 0.0053, -0.0415), SIMD3(0.0244, -0.0138, 0.0069), SIMD3(0.0258, -0.0405, -0.0038), SIMD3(0.0248, -0.0604, -0.0125), SIMD3(0.0232, -0.0776, -0.0348), SIMD3(0.0004, -0.0056, 0.0058), SIMD3(0.0073, -0.018, -0.0306), SIMD3(0.0193, 0.0096, -0.0374), SIMD3(0.0134, 0.0212, -0.0115), SIMD3(-0.0182, 0.0063, -0.0039), SIMD3(-0.0086, 0.0052, -0.0367), SIMD3(0.0072, 0.0274, -0.034), SIMD3(0.0035, 0.0373, -0.0086), SIMD3(-0.0293, 0.032, -0.0103), SIMD3(-0.0235, 0.0218, -0.0319), SIMD3(-0.0095, 0.0327, -0.0346), SIMD3(-0.0128, 0.043, -0.0174)])
    ]

    // MARK: La géométrie, sans les modèles

    func testAnchorsFollowTheGridOfThePalmModel() {
        let anchors = HandGeometry.anchors
        XCTAssertEqual(anchors.count, 2016)
        // Pas de 8 : 24 cases de côté, deux ancres par case.
        XCTAssertEqual(anchors[0].x, 0.0208333, accuracy: 1e-6)
        XCTAssertEqual(anchors[0].y, 0.0208333, accuracy: 1e-6)
        XCTAssertEqual(anchors[1], anchors[0])
        XCTAssertEqual(anchors[2].x, 0.0625, accuracy: 1e-6)
        XCTAssertEqual(anchors[2].y, 0.0208333, accuracy: 1e-6)
        XCTAssertEqual(anchors[1151].x, 0.9791667, accuracy: 1e-6)
        XCTAssertEqual(anchors[1151].y, 0.9791667, accuracy: 1e-6)
        // Pas de 16 : 12 cases de côté, six ancres par case (trois couches de même pas).
        XCTAssertEqual(anchors[1152].x, 0.0416667, accuracy: 1e-6)
        XCTAssertEqual(anchors[1157], anchors[1152])
        XCTAssertNotEqual(anchors[1158], anchors[1152])
        XCTAssertEqual(anchors[2015].x, 0.9583333, accuracy: 1e-6)
        XCTAssertEqual(anchors[2015].y, 0.9583333, accuracy: 1e-6)
    }

    func testAnglesStayBetweenMinusPiAndPi() {
        XCTAssertEqual(HandGeometry.normalize(0), 0, accuracy: 1e-6)
        XCTAssertEqual(HandGeometry.normalize(.pi * 1.5), -.pi / 2, accuracy: 1e-5)
        XCTAssertEqual(HandGeometry.normalize(-.pi * 1.5), .pi / 2, accuracy: 1e-5)
        XCTAssertEqual(HandGeometry.normalize(2 * .pi + 0.3), 0.3, accuracy: 1e-5)
    }

    func testDecodingReadsBoxesFromTheirAnchor() {
        var boxes = [Float](repeating: 0, count: 2016 * 18)
        var scores = [Float](repeating: -100, count: 2016)
        // Une seule proposition, à l'ancre 1152 (0,0417 ; 0,0417) : centre décalé de 19,2 et 9,6 points d'entrée.
        scores[1152] = 3
        let at = 1152 * 18
        boxes[at] = 19.2
        boxes[at + 1] = 9.6
        boxes[at + 2] = 38.4
        boxes[at + 3] = 19.2
        boxes[at + 4] = 192
        boxes[at + 5] = -96
        boxes[at + 16] = 48
        boxes[at + 17] = 96
        // Un score brut énorme ne déborde pas, un score sous le seuil est écarté.
        scores[7] = 1e9
        scores[8] = -0.1
        let found = HandGeometry.decode(boxes: boxes, scores: scores)
        XCTAssertEqual(found.count, 2)
        guard found.count == 2 else { return }
        XCTAssertEqual(found[0].score, 1, accuracy: 1e-6)
        let palm = found[1]
        XCTAssertEqual(palm.score, 0.952574, accuracy: 1e-5)
        XCTAssertEqual(palm.box.x, 0.0416667 + 0.1 - 0.1, accuracy: 1e-5)
        XCTAssertEqual(palm.box.y, 0.0416667 + 0.05 - 0.05, accuracy: 1e-5)
        XCTAssertEqual(palm.box.z, 0.0416667 + 0.1 + 0.1, accuracy: 1e-5)
        XCTAssertEqual(palm.box.w, 0.0416667 + 0.05 + 0.05, accuracy: 1e-5)
        XCTAssertEqual(palm.keys.count, 7)
        XCTAssertEqual(palm.keys[0].x, 1.0416667, accuracy: 1e-5)
        XCTAssertEqual(palm.keys[0].y, -0.4583333, accuracy: 1e-5)
        XCTAssertEqual(palm.keys[6].x, 0.2916667, accuracy: 1e-5)
        XCTAssertEqual(palm.keys[6].y, 0.5416667, accuracy: 1e-5)
        XCTAssertTrue(HandGeometry.decode(boxes: [], scores: []).isEmpty, "des sorties vides ne font rien planter")
    }

    func testOverlappingPalmsAreBlendedByScore() {
        let keys = [SIMD2<Float>](repeating: SIMD2(0.2, 0.2), count: 7)
        let moved = [SIMD2<Float>](repeating: SIMD2(0.4, 0.2), count: 7)
        let a = PalmDetection(score: 0.9, box: SIMD4(0.1, 0.1, 0.3, 0.3), keys: keys)
        let b = PalmDetection(score: 0.6, box: SIMD4(0.12, 0.1, 0.32, 0.3), keys: moved)
        let far = PalmDetection(score: 0.7, box: SIMD4(0.6, 0.6, 0.8, 0.8), keys: keys)
        let empty = PalmDetection(score: 0.55, box: SIMD4(0.5, 0.5, 0.5, 0.5), keys: keys)
        let merged = HandGeometry.merge([b, far, empty, a])
        XCTAssertEqual(merged.count, 3)
        guard merged.count == 3 else { return }
        XCTAssertEqual(merged[0].score, 0.9, "le groupe garde le score de la meilleure")
        XCTAssertEqual(merged[0].box.x, (0.1 * 0.9 + 0.12 * 0.6) / 1.5, accuracy: 1e-6)
        XCTAssertEqual(merged[0].box.z, (0.3 * 0.9 + 0.32 * 0.6) / 1.5, accuracy: 1e-6)
        XCTAssertEqual(merged[0].keys[2].x, (0.2 * 0.9 + 0.4 * 0.6) / 1.5, accuracy: 1e-6)
        XCTAssertEqual(merged[1].score, far.score)
        XCTAssertEqual(merged[1].box.x, far.box.x, accuracy: 1e-6)
        XCTAssertEqual(merged[1].box.w, far.box.w, accuracy: 1e-6)
        XCTAssertEqual(merged[2], empty, "un cadre vide est gardé tel quel")
        XCTAssertEqual(HandGeometry.overlap(a.box, far.box), 0)
        XCTAssertEqual(HandGeometry.overlap(a.box, a.box), 1, accuracy: 1e-5)
    }

    func testHandSquareComesFromThePalm() {
        for reference in HandLandmarkTests.references {
            let rect = HandGeometry.rect(of: reference.palm, imageSize: reference.size)
            // La paume de référence est arrondie à cinq décimales d'un carré de 400 points : un centième de point.
            XCTAssertEqual(rect.center.x, reference.rect.center.x, accuracy: 0.05, reference.name)
            XCTAssertEqual(rect.center.y, reference.rect.center.y, accuracy: 0.05, reference.name)
            XCTAssertEqual(rect.side, reference.rect.side, accuracy: 0.05, reference.name)
            XCTAssertEqual(rect.rotation, reference.rect.rotation, accuracy: 0.001, reference.name)
        }
    }

    func testWholeImageIsLetterboxed() {
        let rect = HandGeometry.whole(SIMD2(382, 406))
        XCTAssertEqual(rect, HandRect(center: SIMD2(191, 203), side: 406, rotation: 0))
        let m = HandGeometry.matrix(rect, size: 192)
        XCTAssertEqual(m.x.x, 406.0 / 192, accuracy: 1e-5)
        XCTAssertEqual(m.x.y, 0, accuracy: 1e-6)
        XCTAssertEqual(m.x.z, -12, accuracy: 1e-4, "la bordure noire : douze points de chaque côté")
        XCTAssertEqual(m.y.z, 0, accuracy: 1e-4)
    }

    func testCropMatrixMatchesTheReference() {
        for reference in HandLandmarkTests.references {
            let m = HandGeometry.matrix(reference.rect, size: HandGeometry.pointsInput)
            let got = [m.x.x, m.x.y, m.x.z, m.y.x, m.y.y, m.y.z]
            for (value, wanted) in zip(got, reference.matrix) {
                // Le carré de référence est arrondi au millième : jusqu'à 0,25 point sur les décalages.
                XCTAssertEqual(value, wanted, accuracy: abs(wanted) > 10 ? 0.25 : 0.002, reference.name)
            }
        }
    }

    /// La découpe donnée à Core Image (origine en bas à gauche) est bien l'inverse de la matrice de découpe.
    func testCoreImageTransformIsTheInverseOfTheCropMatrix() throws {
        for reference in HandLandmarkTests.references {
            let size = HandGeometry.pointsInput
            let m = HandGeometry.matrix(reference.rect, size: size)
            let transform = try XCTUnwrap(HandGeometry.transform(reference.rect, size: size, imageHeight: reference.size.y))
            for crop in [SIMD2<Float>(0, 0), SIMD2(224, 0), SIMD2(0, 224), SIMD2(112, 112), SIMD2(31.5, 200.25)] {
                let x = m.x.x * crop.x + m.x.y * crop.y + m.x.z
                let top = m.y.x * crop.x + m.y.y * crop.y + m.y.z
                let back = CGPoint(x: CGFloat(x), y: CGFloat(reference.size.y - top)).applying(transform)
                XCTAssertEqual(Float(back.x), crop.x, accuracy: 0.01, reference.name)
                XCTAssertEqual(Float(back.y), Float(size) - crop.y, accuracy: 0.01, reference.name)
            }
        }
        XCTAssertNil(HandGeometry.transform(HandRect(center: .zero, side: 0, rotation: 0), size: 224, imageHeight: 100), "un carré vide ne se découpe pas")
    }

    func testNextSquareComesFromThePoints() throws {
        for reference in HandLandmarkTests.references {
            let next = try XCTUnwrap(HandGeometry.next(reference.points))
            XCTAssertEqual(next.center.x, reference.next.center.x, accuracy: 0.1, reference.name)
            XCTAssertEqual(next.center.y, reference.next.center.y, accuracy: 0.1, reference.name)
            XCTAssertEqual(next.side, reference.next.side, accuracy: 0.1, reference.name)
            XCTAssertEqual(next.rotation, reference.next.rotation, accuracy: 0.001, reference.name)
        }
        XCTAssertNil(HandGeometry.next([]), "sans les 21 points, pas de carré")
        XCTAssertNil(HandGeometry.next([SIMD3<Float>](repeating: SIMD3(5, 5, 0), count: 21)), "des points confondus ne font pas une main")
    }

    func testRawPointsAreMappedBackToTheImage() throws {
        let rect = HandRect(center: SIMD2(100, 60), side: 80, rotation: .pi / 2)
        var raw = [Float](repeating: 0, count: 63)
        var world = [Float](repeating: 0, count: 63)
        // Le point 0 au centre de la découpe, 22,4 de profondeur ; le point 1 au milieu de son bord haut.
        raw[0] = 112
        raw[1] = 112
        raw[2] = 22.4
        raw[3] = 112
        raw[4] = 0
        world[0] = 0.01
        world[1] = 0
        world[2] = 0.02
        let placed = try XCTUnwrap(HandGeometry.place(points: raw, world: world, rect: rect))
        XCTAssertEqual(placed.points.count, 21)
        XCTAssertEqual(placed.points[0].x, 100, accuracy: 1e-3)
        XCTAssertEqual(placed.points[0].y, 60, accuracy: 1e-3)
        XCTAssertEqual(placed.points[0].z, 20, accuracy: 1e-3, "22,4 / 224 / 0,4 = un quart du côté")
        // Tourné d'un quart de tour dans le sens des aiguilles : le haut de la découpe est à droite dans l'image.
        XCTAssertEqual(placed.points[1].x, 140, accuracy: 1e-3)
        XCTAssertEqual(placed.points[1].y, 60, accuracy: 1e-3)
        XCTAssertEqual(placed.world[0].x, 0, accuracy: 1e-6)
        XCTAssertEqual(placed.world[0].y, 0.01, accuracy: 1e-6)
        XCTAssertEqual(placed.world[0].z, 0.02, accuracy: 1e-6)
        XCTAssertNil(HandGeometry.place(points: [1, 2], world: world, rect: rect))
    }

    // MARK: Ce que les gestes en retiennent

    func testSightingFromLandmarks() {
        for reference in HandLandmarkTests.references {
            let hand = HandLandmarks(points: reference.points, world: reference.world, presence: 1, handedness: 1,
                                     imageSize: reference.size, searched: true)
            let seen = HandWatcher.sighting(hand, at: 4)
            XCTAssertEqual(seen.timestamp, 4)
            // Les points « monde » de référence sont arrondis au dixième de millimètre.
            XCTAssertEqual(seen.pinch ?? -1, reference.pinch, accuracy: 0.01, reference.name)
            let tip = reference.points[8]
            let wanted = HandWatcher.place(SIMD2(tip.x / reference.size.x, 1 - tip.y / reference.size.y), imageSize: reference.size)
            XCTAssertEqual(seen.tip?.x ?? 9, wanted.x, accuracy: 1e-5, reference.name)
            XCTAssertEqual(seen.tip?.y ?? 9, wanted.y, accuracy: 1e-5, reference.name)
            let palm = seen.palm ?? SIMD2(9, 9)
            XCTAssertLessThan(abs(palm.x), 0.5)
            XCTAssertLessThan(abs(palm.y), 0.5)
        }
        // L'index pointé vers le haut : son bout est au-dessus du centre de la main (y vers le haut, comme Vision).
        let up = HandLandmarkTests.references[1]
        let seen = HandWatcher.sighting(HandLandmarks(points: up.points, world: up.world, presence: 1, handedness: 1,
                                                      imageSize: up.size, searched: true), at: 0)
        XCTAssertGreaterThan((seen.tip?.y ?? -9) - (seen.palm?.y ?? 9), 0.2)
        let broken = HandLandmarks(points: [], world: [], presence: 1, handedness: 1, imageSize: up.size, searched: true)
        XCTAssertNil(HandWatcher.sighting(broken, at: 0).palm)
    }

    func testMeterAveragesTimeAndCountsAnalyses() {
        var meter = HandMeter()
        XCTAssertNil(meter.measure)
        meter.note(engine: 1, spent: 0.010, seen: false, now: 100)
        XCTAssertEqual(meter.measure, HandMeasure(engine: 1, milliseconds: 10, rate: 0, seen: false, count: 1))
        // Vingt analyses en une seconde, de 20 ms chacune.
        for i in 1...20 { meter.note(engine: 1, spent: 0.020, seen: true, now: 100 + Double(i) / 20) }
        let measure = meter.measure
        XCTAssertEqual(measure?.count, 21)
        XCTAssertEqual(measure?.rate ?? 0, 20, accuracy: 0.01)
        XCTAssertEqual(measure?.seen, true)
        XCTAssertEqual(measure?.milliseconds ?? 0, 20 - 10 * pow(0.9, 20), accuracy: 1e-6)
        // Après un arrêt, le rythme ne compte pas le trou.
        meter.note(engine: 1, spent: 0.020, seen: true, now: 160)
        XCTAssertEqual(meter.measure?.rate ?? 0, 20, accuracy: 0.01)
        // Un autre détecteur : la mesure repart de zéro.
        meter.note(engine: 0, spent: 0.005, seen: false, now: 161)
        XCTAssertEqual(meter.measure, HandMeasure(engine: 0, milliseconds: 5, rate: 0, seen: false, count: 1))
    }

    func testEngineChoiceIsKeptAndSaved() throws {
        let watcher = HandWatcher()
        XCTAssertEqual(watcher.engine, 0, "Vision par défaut")
        XCTAssertNil(watcher.measure)
        watcher.engine = 1
        XCTAssertEqual(watcher.engine, 1)
        var tuning = Tuning()
        XCTAssertEqual(tuning.handEngine, 0)
        tuning.handEngine = 1
        let back = try JSONDecoder().decode(Tuning.self, from: JSONEncoder().encode(tuning))
        XCTAssertEqual(back.handEngine, 1)
    }

    // MARK: Les modèles, sur les images de test de MediaPipe

    private func image(_ name: String) throws -> CIImage {
        let bundle = Bundle(for: HandLandmarkTests.self)
        let url = try XCTUnwrap(bundle.url(forResource: name, withExtension: "jpg")
                                ?? bundle.url(forResource: name, withExtension: "jpg", subdirectory: "Fixtures"), "image de test absente")
        return try XCTUnwrap(CIImage(contentsOf: url, options: [.colorSpace: NSNull()]))
    }

    /// Le plus grand et le moyen des écarts entre deux séries de points, en part du grand côté de l'image.
    private func gap(_ points: [SIMD3<Float>], _ wanted: [SIMD2<Float>], size: SIMD2<Float>) -> (worst: Float, mean: Float) {
        var worst: Float = 0
        var sum: Float = 0
        for (p, w) in zip(points, wanted) {
            let d = simd_distance(SIMD2(p.x, p.y), w) / max(size.x, size.y)
            worst = max(worst, d)
            sum += d
        }
        return (worst, sum / Float(max(1, wanted.count)))
    }

    func testModelsAreInTheApp() {
        XCTAssertNotNil(Bundle.main.url(forResource: "HandPalm", withExtension: "mlmodelc"))
        XCTAssertNotNil(Bundle.main.url(forResource: "HandPoints", withExtension: "mlmodelc"))
        XCTAssertNotNil(Bundle.main.url(forResource: "LICENSE-MediaPipe", withExtension: "txt"), "la licence des modèles accompagne l'app")
        XCTAssertNotNil(Bundle.main.url(forResource: "NOTICE-HandModels", withExtension: "txt"))
    }

    /// Core ML, sur le processeur seul, retrouve les points de la référence Python sur les deux images.
    func testLandmarksMatchTheReferenceOnTestImages() throws {
        let landmarker = try XCTUnwrap(HandLandmarker(units: .cpuOnly), "les modèles ne se chargent pas")
        for reference in HandLandmarkTests.references {
            landmarker.reset()
            let picture = try image(reference.name)
            XCTAssertEqual(Float(picture.extent.width), reference.size.x)
            XCTAssertEqual(Float(picture.extent.height), reference.size.y)
            let begin = CACurrentMediaTime()
            let first = try XCTUnwrap(landmarker.track(picture), "\(reference.name) : aucune main trouvée")
            let firstTime = CACurrentMediaTime() - begin
            XCTAssertTrue(first.searched, "la première image passe par la recherche de la paume")
            XCTAssertEqual(first.points.count, 21)
            XCTAssertEqual(first.imageSize, reference.size)
            XCTAssertEqual(first.presence, reference.presence, accuracy: 0.05, reference.name)
            let own = gap(first.points, reference.points.map { SIMD2($0.x, $0.y) }, size: reference.size)
            let official = gap(first.points, reference.official, size: reference.size)
            XCTAssertLessThan(own.worst, 0.025, "\(reference.name) : écart maximal avec la référence \(own.worst)")
            XCTAssertLessThan(own.mean, 0.012, "\(reference.name) : écart moyen avec la référence \(own.mean)")
            XCTAssertLessThan(official.worst, 0.06, "\(reference.name) : écart maximal avec MediaPipe \(official.worst)")
            // La profondeur estimée garde le signe et l'ordre de grandeur de la référence au bout de l'index.
            XCTAssertEqual(first.points[8].z, reference.points[8].z, accuracy: 15, reference.name)
            let pinch = simd_distance(first.world[4], first.world[8]) / simd_distance(first.world[0], first.world[9])
            XCTAssertEqual(pinch, reference.pinch, accuracy: 0.12, "\(reference.name) : écart du pouce et de l'index \(pinch)")

            // L'image suivante : le carré vient des points, la paume n'est plus recherchée.
            let again = CACurrentMediaTime()
            let second = try XCTUnwrap(landmarker.track(picture), "\(reference.name) : main perdue à la seconde image")
            let secondTime = CACurrentMediaTime() - again
            XCTAssertFalse(second.searched, "la seconde image suit la main sans rechercher la paume")
            let tracked = gap(second.points, reference.second.map { SIMD2($0.x, $0.y) }, size: reference.size)
            XCTAssertLessThan(tracked.worst, 0.03, "\(reference.name) : écart maximal à la seconde image \(tracked.worst)")
            XCTAssertLessThan(tracked.mean, 0.015, "\(reference.name) : écart moyen à la seconde image \(tracked.mean)")
            print(String(format: "MESURE MAIN %@ : écart avec la référence max %.4f moyen %.4f ; avec MediaPipe max %.4f moyen %.4f ; "
                         + "seconde image max %.4f moyen %.4f ; présence %.4f ; pincement %.4f ; "
                         + "durées sur ce simulateur (processeur seul) : recherche %.1f ms, suivi %.1f ms",
                         reference.name, own.worst, own.mean, official.worst, official.mean, tracked.worst, tracked.mean,
                         first.presence, pinch, firstTime * 1000, secondTime * 1000))
        }
    }

    func testNoHandInAPlainImage() throws {
        let landmarker = try XCTUnwrap(HandLandmarker(units: .cpuOnly), "les modèles ne se chargent pas")
        let plain = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: CGRect(x: 0, y: 0, width: 320, height: 240))
        XCTAssertNil(landmarker.track(plain))
        XCTAssertNil(landmarker.track(CIImage(color: CIColor(red: 0, green: 0, blue: 0)).cropped(to: CGRect(x: 40, y: 10, width: 240, height: 320))))
        XCTAssertNil(landmarker.track(CIImage(color: CIColor(red: 0, green: 0, blue: 0))), "une image sans bords n'est pas analysée")
    }

    /// Une main perdue : la seconde image, vide, ne garde pas le carré de la première.
    func testLostHandGoesBackToSearching() throws {
        let landmarker = try XCTUnwrap(HandLandmarker(units: .cpuOnly), "les modèles ne se chargent pas")
        let reference = HandLandmarkTests.references[0]
        let picture = try image(reference.name)
        XCTAssertNotNil(landmarker.track(picture))
        let plain = CIImage(color: CIColor(red: 0.5, green: 0.5, blue: 0.5)).cropped(to: picture.extent)
        XCTAssertNil(landmarker.track(plain))
        let back = try XCTUnwrap(landmarker.track(picture))
        XCTAssertTrue(back.searched, "après une image sans main, la paume est recherchée de nouveau")
    }
}
