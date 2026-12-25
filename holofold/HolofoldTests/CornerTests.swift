import XCTest
import Combine
import SceneKit
import UIKit
import simd
@testable import Holofold

/// Le coin à points de l'iPhone Duo plié en équerre : la taille et la place de l'objet, le demi-cercle qui sert à
/// le tourner, le décor, la mise en page et les réglages. Tout se vérifie sans appareil.
final class CornerTests: XCTestCase {
    private let duo = FoldableCatalog.panels(machine: "iPhone19,4")
    private var inner: SIMD2<Float> { duo.first { $0.role == .inner }!.meters }

    /// L'écran intérieur plié en deux moitiés égales, la moitié relevée redressée de `degrees`.
    private func corner(lift degrees: Float = 90, objectSize: Float = 0) -> Layout {
        Layout(width: inner.x, wallHeight: inner.y / 2, floorDepth: inner.y / 2, lift: degrees * .pi / 180, objectSize: objectSize)
    }

    /// La couleur d'un point d'une image, repéré de 0 à 1 depuis son coin en haut à gauche : rouge, vert, bleu.
    private func pixel(_ image: UIImage, _ u: CGFloat, _ v: CGFloat) -> [UInt8] {
        guard let source = image.cgImage,
              let context = CGContext(data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return [] }
        let w = CGFloat(source.width), h = CGFloat(source.height)
        let x = min(w - 1, (u * w).rounded(.down)), y = min(h - 1, (v * h).rounded(.down))
        // Le repère de Core Graphics part d'en bas : le point voulu est amené sur l'unique point du contexte.
        context.interpolationQuality = .none
        context.draw(source, in: CGRect(x: -x, y: y - (h - 1), width: w, height: h))
        guard let bytes = context.data?.bindMemory(to: UInt8.self, capacity: 4) else { return [] }
        return [bytes[0], bytes[1], bytes[2]]
    }

    // MARK: La taille et la place de l'objet

    func testTheObjectFillsTheCorner() {
        let layout = corner()
        let usual = layout.cornerShow(spread: Exhibit.footprint, zoom: 1, advance: 0)
        // Aussi haut que la moitié relevée : nettement plus grand que la taille gardée d'un écran à l'autre.
        XCTAssertEqual(usual.size, layout.wallHeight, accuracy: 1e-6)
        XCTAssertEqual(usual.size, 0.0788, accuracy: 0.0002)
        XCTAssertGreaterThan(usual.size, FoldGeometryEngine.objectSize(panels: duo) * 1.4)
        // Sa place : vu du point de vue par défaut, le point que l'on regarde sur l'objet tombe sur le pli.
        // L'objet est à cheval sur les deux moitiés.
        XCTAssertEqual(usual.standDepth, usual.size * Layout.cornerPivot / tan(Layout.cornerRise), accuracy: 1e-6)
        XCTAssertEqual(usual.standDepth, 0.0299, accuracy: 0.0003)
        let pivot = SIMD3<Float>(0, usual.size * Layout.cornerPivot, usual.standDepth)
        let toEye = SIMD3<Float>(0, sin(Layout.cornerRise), cos(Layout.cornerRise))
        let onTable = pivot - toEye * (pivot.y / toEye.y)
        XCTAssertEqual(onTable.z, 0, accuracy: 1e-6, "la droite qui va de l'œil au milieu de l'objet passe par la charnière")
        XCTAssertGreaterThan(usual.standDepth, 0.3 * usual.size - 1e-6, "ses appuis restent devant le mur")
        // L'objet est fixé sur le pli : le décor recule d'autant que le milieu de l'objet est haut et loin du mur.
        XCTAssertEqual(usual.anchor.x, 0)
        XCTAssertEqual(usual.anchor.y, usual.size * Layout.cornerPivot, accuracy: 1e-6)
        XCTAssertEqual(usual.anchor.z, usual.standDepth, accuracy: 1e-6)
        // Vue du point de vue par défaut, l'arête du décor ainsi reculé se dessine sur le pli.
        XCTAssertEqual(usual.anchor.y / usual.anchor.z, tan(Layout.cornerRise), accuracy: 1e-4)

        // Un animal bas (un dinosaure) : son milieu est plus près du sol, il est donc posé plus près de la
        // charnière, et c'est encore son milieu qui tombe sur le pli. Ses pattes restent sur la moitié à plat.
        let low = layout.cornerShow(spread: 0.62, zoom: 1, advance: 0, middle: 0.245, stance: Dinosaur.stance)
        XCTAssertEqual(low.standDepth, low.size * 0.245 / tan(Layout.cornerRise), accuracy: 1e-6)
        XCTAssertLessThan(low.standDepth, usual.standDepth)
        let waist = SIMD3<Float>(0, low.size * 0.245, low.standDepth)
        XCTAssertEqual((waist - toEye * (waist.y / toEye.y)).z, 0, accuracy: 1e-6)
        XCTAssertGreaterThan(low.standDepth, Dinosaur.stance * low.size)
        // Plus bas encore : il ne recule pas au-delà de ses appuis.
        let flat = layout.cornerShow(spread: 0.62, zoom: 1, advance: 0, middle: 0.05, stance: Dinosaur.stance)
        XCTAssertEqual(flat.standDepth, Dinosaur.stance * flat.size, accuracy: 1e-6)
        // Des valeurs absurdes ne déplacent pas l'objet.
        XCTAssertEqual(layout.cornerShow(spread: 0.62, zoom: 1, advance: 0, middle: .nan, stance: .nan).standDepth,
                       usual.standDepth, accuracy: 1e-6)

        // Un animal plus long : la même taille ici (c'est la hauteur qui borne), à la même place.
        let long = layout.cornerShow(spread: 0.62, zoom: 1, advance: 0)
        XCTAssertEqual(long.size, usual.size, accuracy: 1e-6)
        XCTAssertEqual(long.standDepth, usual.standDepth, accuracy: 1e-6)
        XCTAssertLessThan(long.standDepth + 0.3 * long.size, layout.floorDepth, "ses pieds restent sur l'écran")

        // Sur un écran étroit, c'est la largeur qui borne : l'objet tourne sans sortir par les côtés.
        let narrow = Layout(width: 0.07, wallHeight: 0.08, floorDepth: 0.08, lift: .pi / 2)
        XCTAssertEqual(narrow.cornerShow(spread: 0.62, zoom: 1, advance: 0).size, 0.07 * 0.9 / 1.24, accuracy: 1e-6)
        // Sur un sol peu profond, c'est la profondeur.
        let shallow = Layout(width: 0.2, wallHeight: 0.2, floorDepth: 0.04, lift: .pi / 2)
        XCTAssertEqual(shallow.cornerShow(spread: 0.5, zoom: 1, advance: 0).size, 0.04 * 1.35, accuracy: 1e-6)
    }

    func testZoomAndAdvanceStayInBounds() {
        let layout = corner()
        let base = layout.cornerShow(spread: 0.62, zoom: 1, advance: 0)
        XCTAssertEqual(layout.cornerShow(spread: 0.62, zoom: 1.5, advance: 0).size, base.size * 1.5, accuracy: 1e-6)
        XCTAssertEqual(layout.cornerShow(spread: 0.62, zoom: 9, advance: 0).size, base.size * Layout.cornerZoom.upperBound, accuracy: 1e-6)
        XCTAssertEqual(layout.cornerShow(spread: 0.62, zoom: 0.01, advance: 0).size, base.size * Layout.cornerZoom.lowerBound, accuracy: 1e-6)
        XCTAssertEqual(layout.cornerShow(spread: 0.62, zoom: .nan, advance: 0).size, base.size, accuracy: 1e-6)

        // Avancé ou reculé, ses pieds restent sur la moitié à plat.
        let forward = layout.cornerShow(spread: 0.62, zoom: 1, advance: 1)
        XCTAssertEqual(forward.standDepth, layout.floorDepth - 0.3 * forward.size, accuracy: 1e-6)
        let back = layout.cornerShow(spread: 0.62, zoom: 1, advance: -1)
        XCTAssertEqual(back.standDepth, 0.3 * back.size, accuracy: 1e-6)
        XCTAssertEqual(layout.cornerShow(spread: 0.62, zoom: 1, advance: .nan).standDepth, base.standDepth, accuracy: 1e-6)
        // Avancer l'objet ne déplace pas son décor.
        XCTAssertEqual(forward.anchor, base.anchor)
        XCTAssertEqual(back.anchor, base.anchor)
        // Grossi au point de ne plus tenir : il reste au milieu.
        let huge = layout.cornerShow(spread: 0.62, zoom: 1.8, advance: 0.02)
        XCTAssertEqual(huge.standDepth, layout.floorDepth / 2, accuracy: 1e-6)
    }

    // MARK: Le demi-cercle, l'anneau et le semis

    func testTheDialSitsOnTheFlatHalf() {
        let layout = corner()
        let plan = layout.cornerShow(spread: 0.62, zoom: 1, advance: 0)
        // Le demi-cercle n'est plus dessiné, mais sa géométrie reste juste. La bande est large comme un doigt.
        // C'est un vrai demi-cercle, tout entier sur la moitié à plat : ses bouts arrondis restent à distance de
        // la charnière et des côtés, son creux à distance du bord avant.
        XCTAssertEqual(plan.dialBand, 0.011, accuracy: 1e-6)
        XCTAssertEqual(plan.dialDepth + plan.dialRadius + plan.dialBand / 2, layout.floorDepth - 0.006, accuracy: 1e-6)
        XCTAssertEqual(plan.dialRadius + plan.dialBand / 2, layout.width / 2 - 0.003, accuracy: 1e-6)
        XCTAssertGreaterThanOrEqual(plan.dialDepth - plan.dialBand / 2, 0.004 - 1e-6)
        XCTAssertEqual(plan.dialDepth, 0.0204, accuracy: 0.0002)
        // Il passe devant les pieds de l'objet.
        XCTAssertGreaterThan(plan.dialDepth + plan.dialRadius - plan.dialBand / 2, plan.standDepth)

        XCTAssertTrue(plan.onDial(x: 0, z: plan.dialDepth + plan.dialRadius, slack: 0))
        XCTAssertTrue(plan.onDial(x: plan.dialRadius * sin(0.6), z: plan.dialDepth + plan.dialRadius * cos(0.6), slack: 0))
        XCTAssertTrue(plan.onDial(x: plan.dialRadius, z: plan.dialDepth, slack: 0), "le bout droit")
        XCTAssertTrue(plan.onDial(x: -plan.dialRadius, z: plan.dialDepth - plan.dialBand / 4, slack: 0), "l'arrondi du bout gauche")
        XCTAssertFalse(plan.onDial(x: 0, z: plan.dialDepth, slack: 0.002), "le centre est libre")
        XCTAssertFalse(plan.onDial(x: 0, z: plan.standDepth, slack: 0.002))
        XCTAssertFalse(plan.onDial(x: 0, z: plan.dialDepth - plan.dialRadius, slack: 0), "côté charnière, le cercle n'est pas fermé")
        XCTAssertFalse(plan.onDial(x: plan.dialRadius, z: -0.001, slack: 0.02), "derrière la charnière, il n'y a pas de demi-cercle")

        // La direction vue du centre du demi-cercle : zéro vers le spectateur, un quart de tour à chaque bout.
        XCTAssertEqual(plan.bearing(x: 0, z: layout.floorDepth), 0, accuracy: 1e-6)
        XCTAssertEqual(plan.bearing(x: plan.dialRadius, z: plan.dialDepth), .pi / 2, accuracy: 1e-6)
        XCTAssertEqual(plan.bearing(x: -plan.dialRadius, z: plan.dialDepth), -.pi / 2, accuracy: 1e-6)

        // Un écran plus haut que large (un iPhone dont le pli est simulé) : le demi-cercle garde ses marges.
        let tall = Layout(width: 0.07, wallHeight: 0.08, floorDepth: 0.08, lift: .pi / 2).cornerShow(spread: 0.52, zoom: 1, advance: 0)
        XCTAssertEqual(tall.dialRadius + tall.dialBand / 2, 0.035 - 0.003, accuracy: 1e-6)
        XCTAssertEqual(tall.dialDepth + tall.dialRadius + tall.dialBand / 2, 0.08 - 0.006, accuracy: 1e-6)
        // Un sol très peu profond : il rapetisse plutôt que de sortir de l'écran.
        let shallow = Layout(width: 0.2, wallHeight: 0.2, floorDepth: 0.04, lift: .pi / 2).cornerShow(spread: 0.5, zoom: 1, advance: 0)
        XCTAssertLessThanOrEqual(shallow.dialDepth + shallow.dialRadius + shallow.dialBand / 2, 0.04 - 0.006 + 1e-6)
        XCTAssertGreaterThanOrEqual(shallow.dialDepth - shallow.dialBand / 2, 0.004 - 1e-6)

        // Le semis : fin, un nombre entier de colonnes, vingt-cinq sur cet écran (un point tous les 4,4 mm).
        XCTAssertEqual(layout.width / plan.pitch, 25, accuracy: 1e-3)
        XCTAssertEqual(plan.pitch, Layout.cornerPitch, accuracy: 0.0001)
        let small = Layout(width: 0.03, wallHeight: 0.05, floorDepth: 0.05, lift: .pi / 2)
        XCTAssertEqual(small.width / small.cornerShow(spread: 0.5, zoom: 1, advance: 0).pitch, 7, accuracy: 1e-3)
        let tiny = Layout(width: 0.02, wallHeight: 0.05, floorDepth: 0.05, lift: .pi / 2)
        XCTAssertEqual(tiny.width / tiny.cornerShow(spread: 0.5, zoom: 1, advance: 0).pitch, 6, accuracy: 1e-3)

        // L'anneau de lumière sous l'objet : un cinquième de la largeur de l'écran, et jamais jusqu'au mur.
        XCTAssertEqual(plan.haloRadius, layout.width * 0.2, accuracy: 1e-6)
        XCTAssertLessThan(plan.haloRadius, plan.standDepth)
        for zoom in [0.5, 1, 1.8] as [Float] {
            for spread in [0.3, 0.5, 0.62, 0.9] as [Float] {
                let other = layout.cornerShow(spread: spread, zoom: zoom, advance: 0)
                XCTAssertGreaterThan(other.haloRadius, 0)
                XCTAssertLessThan(other.haloRadius, other.standDepth, "zoom \(zoom), envergure \(spread)")
            }
        }
        let near = Layout(width: 0.2, wallHeight: 0.2, floorDepth: 0.04, lift: .pi / 2).cornerShow(spread: 0.5, zoom: 0.5, advance: 0)
        XCTAssertLessThan(near.haloRadius, near.standDepth)
        XCTAssertLessThan(near.haloRadius, 0.2 * 0.2)
    }

    func testTheFingerTurnsTheObjectByTheAngleItSweeps() {
        let layout = corner()
        let plan = layout.cornerShow(spread: 0.62, zoom: 1, advance: 0)
        // La vue : 669 × 951 points, le pli au milieu.
        let dial = CornerDial(show: plan, width: 669, foldY: 475.5, floorHeight: 475.5,
                              meters: SIMD2<Float>(layout.width, layout.floorDepth))
        func spot(_ x: Float, _ z: Float) -> CGPoint {
            CGPoint(x: CGFloat(x / layout.width + 0.5) * 669, y: 475.5 + CGFloat(z / layout.floorDepth) * 475.5)
        }
        let front = spot(0, plan.dialDepth + plan.dialRadius)
        let right = spot(plan.dialRadius * sin(0.5), plan.dialDepth + plan.dialRadius * cos(0.5))
        XCTAssertTrue(dial.grabs(front))
        XCTAssertTrue(dial.grabs(right))
        XCTAssertFalse(dial.grabs(spot(0, plan.standDepth)), "au pied de l'objet, le doigt ne prend pas le demi-cercle")
        XCTAssertFalse(dial.grabs(CGPoint(x: 334, y: 200)), "ni sur la moitié relevée")

        let at = dial.floorPoint(right)
        XCTAssertEqual(at?.x ?? 0, plan.dialRadius * sin(0.5), accuracy: 1e-5)
        XCTAssertEqual(at?.y ?? 0, plan.dialDepth + plan.dialRadius * cos(0.5), accuracy: 1e-5)
        XCTAssertNil(dial.floorPoint(CGPoint(x: 334, y: 200)))

        // L'objet tourne de l'angle que le doigt parcourt le long du demi-cercle : un demi-tour d'un bout à l'autre.
        let turned = dial.turn(from: front, to: right)
        XCTAssertEqual(turned, 0.5, accuracy: 1e-4)
        let ends = dial.turn(from: spot(-plan.dialRadius, plan.dialDepth), to: front)
            + dial.turn(from: front, to: spot(plan.dialRadius, plan.dialDepth))
        XCTAssertEqual(ends, .pi, accuracy: 1e-4)
        XCTAssertEqual(dial.turn(from: right, to: front), -turned, accuracy: 1e-5)
        XCTAssertEqual(dial.turn(from: front, to: front), 0)
        XCTAssertEqual(dial.turn(from: front, to: CGPoint(x: 100, y: 100)), 0, "sorti de la moitié à plat, le doigt ne tourne plus rien")
    }

    func testAFingerSlidingOnTheFlatHalfTurnsTheObject() {
        let layout = corner()
        let plan = layout.cornerShow(spread: 0.62, zoom: 1, advance: 0)
        let dial = CornerDial(show: plan, width: 669, foldY: 475.5, floorHeight: 475.5,
                              meters: SIMD2<Float>(layout.width, layout.floorDepth))
        // Toute la moitié à plat tient l'objet ; la moitié relevée, non.
        XCTAssertTrue(dial.onFloor(CGPoint(x: 20, y: 480)))
        XCTAssertTrue(dial.onFloor(CGPoint(x: 334, y: 700)))
        XCTAssertTrue(dial.onFloor(CGPoint(x: 660, y: 940)))
        XCTAssertFalse(dial.onFloor(CGPoint(x: 334, y: 200)))
        XCTAssertFalse(dial.onFloor(CGPoint(x: 334, y: 470)))

        // Un demi-tour pour toute la largeur, vers la droite quand le doigt va à droite ; la hauteur ne compte pas.
        let a = CGPoint(x: 100, y: 600), b = CGPoint(x: 434.5, y: 760)
        XCTAssertEqual(dial.sweep(from: a, to: b), .pi / 2, accuracy: 1e-5)
        XCTAssertEqual(dial.sweep(from: b, to: a), -.pi / 2, accuracy: 1e-5)
        XCTAssertEqual(dial.sweep(from: CGPoint(x: 0, y: 500), to: CGPoint(x: 669, y: 500)), .pi, accuracy: 1e-5)
        XCTAssertEqual(dial.sweep(from: a, to: a), 0)
        XCTAssertEqual(dial.sweep(from: a, to: CGPoint(x: 300, y: 600)) + dial.sweep(from: CGPoint(x: 300, y: 600), to: b),
                       dial.sweep(from: a, to: b), accuracy: 1e-5, "par petits pas ou d'un trait, le même angle")
        // Sorti de la moitié à plat, le doigt ne tourne plus rien.
        XCTAssertEqual(dial.sweep(from: a, to: CGPoint(x: 400, y: 300)), 0)
        XCTAssertEqual(dial.sweep(from: CGPoint(x: 400, y: 300), to: b), 0)
        // Une vue sans largeur ne fait rien tourner.
        let flat = CornerDial(show: plan, width: 0, foldY: 475.5, floorHeight: 475.5, meters: SIMD2<Float>(layout.width, layout.floorDepth))
        XCTAssertEqual(flat.sweep(from: a, to: b), 0)
    }

    // MARK: Le décor

    func testTheDottedCornerIsBuilt() {
        let room = Room()
        var key = Room.Key(layout: corner(lift: 85), depth: 0.22, frame: 0.003)
        room.build(key)
        XCTAssertTrue(room.dotted)
        let plan = key.layout.cornerShow(spread: Exhibit.footprint, zoom: 1, advance: 0)
        XCTAssertEqual(room.size, plan.size, accuracy: 1e-6)
        XCTAssertEqual(room.stand.simdPosition.z, plan.standDepth, accuracy: 1e-6)
        XCTAssertEqual(room.stand.simdPosition.y, 0, accuracy: 1e-7)
        XCTAssertEqual(room.stand.scale.x, plan.size, accuracy: 1e-6)
        XCTAssertEqual(room.pivot.y, plan.size * Layout.cornerPivot, accuracy: 1e-6)
        // Le décor recule derrière l'écran : le milieu de l'objet tombe au milieu de la charnière, l'origine du monde.
        XCTAssertEqual(simd_length(room.node.simdPosition + plan.anchor), 0, accuracy: 1e-7)
        XCTAssertEqual(simd_length(room.node.simdPosition + room.pivot), 0, accuracy: 1e-6)
        // Le mur, le sol, l'ombre sur le sol, l'anneau de lumière et ses faisceaux, rien d'autre ; pas de reflet.
        let parts = room.node.childNodes.first?.childNodes ?? []
        XCTAssertEqual(parts.count, 5)
        XCTAssertEqual(room.mirrorStand.parent?.isHidden, true)
        guard parts.count == 5 else { return }
        // Le mur et le sol débordent largement de l'écran : on en découvre les côtés en bougeant la tête.
        for part in parts.prefix(2) {
            let box = part.boundingBox
            XCTAssertGreaterThan(box.max.x - box.min.x, key.layout.width + 0.3)
        }
        // L'anneau de lumière est posé sur le sol du décor, sous l'objet, et il a le rayon prévu ; il s'ajoute au
        // sol sans rien cacher.
        XCTAssertEqual(parts[3].simdPosition.x, 0, accuracy: 1e-7)
        XCTAssertEqual(parts[3].simdPosition.y, 0.0002, accuracy: 1e-6)
        XCTAssertEqual(parts[3].simdPosition.z, plan.standDepth, accuracy: 1e-6)
        let disc = parts[3].boundingBox
        XCTAssertEqual(disc.max.x - disc.min.x, 2 * plan.haloRadius, accuracy: 1e-6)
        XCTAssertEqual(disc.max.z - disc.min.z, 2 * plan.haloRadius, accuracy: 1e-6)
        XCTAssertEqual(parts[3].geometry?.firstMaterial?.blendMode, .add)
        XCTAssertEqual(parts[3].geometry?.firstMaterial?.writesToDepthBuffer, false)
        // Un mur noir et un sol du même noir : une seule matière, sans éclairage, sans image de fond, et le
        // même semis de points.
        let wall = parts[0].geometry?.firstMaterial, sheet = parts[1].geometry?.firstMaterial
        XCTAssertNotNil(wall)
        XCTAssertTrue(wall === sheet)
        for skin in [wall, sheet] {
            XCTAssertEqual(skin?.lightingModel, .constant)
            XCTAssertEqual(skin?.writesToDepthBuffer, false)
            XCTAssertEqual(skin?.emission.wrapS, .repeat)
            XCTAssertEqual(skin?.emission.wrapT, .repeat)
            XCTAssertTrue(skin?.emission.contents as? UIImage === Tex.dots)
            XCTAssertEqual(skin?.diffuse.contents as? UIColor, UIColor.black)
        }
        // Le carreau du semis : cinq points sur cinq sur du noir. De petits points gris clair, et au milieu un
        // grand point blanc, plus large qu'eux.
        XCTAssertEqual(Tex.dotsAcross, 5)
        XCTAssertEqual(Tex.dots.size.width, Tex.dots.size.height)
        let cell = 1 / CGFloat(Tex.dotsAcross)
        XCTAssertEqual(pixel(Tex.dots, 0.002, 0.002), [0, 0, 0])
        for row in 0..<Tex.dotsAcross {
            for column in 0..<Tex.dotsAcross {
                let u = (CGFloat(column) + 0.5) * cell, v = (CGFloat(row) + 0.5) * cell
                let big = row == 2 && column == 2
                let grey = big ? Tex.bigDot.grey : Tex.smallDot.grey
                let centre = pixel(Tex.dots, u, v)
                XCTAssertEqual(centre.count, 3)
                for (index, shift) in [16, 8, 0].enumerated() where centre.count == 3 {
                    XCTAssertEqual(Int(centre[index]), Int((grey >> UInt32(shift)) & 0xFF), accuracy: 1, "point \(row), \(column)")
                }
                // À mi-chemin de deux points : du noir. Un peu plus loin que le rayon d'un petit point : de la
                // lumière seulement si le point est le grand.
                XCTAssertEqual(pixel(Tex.dots, u + cell / 2 - 0.002, v), [0, 0, 0])
                let edge = pixel(Tex.dots, u + cell * 0.09, v).first ?? 0
                if big { XCTAssertGreaterThan(edge, 200) } else { XCTAssertEqual(edge, 0) }
            }
        }
        XCTAssertLessThan(Tex.smallDot.radius, Tex.bigDot.radius)
        XCTAssertLessThan(Tex.smallDot.grey & 0xFF, Tex.bigDot.grey & 0xFF)
        // Les côtés du sol et du mur sont à un nombre entier de carreaux et demi de l'axe de l'écran : un grand
        // point tombe sur l'axe, le semis est le même à gauche et à droite. Les rangées sont comptées depuis
        // l'arête des deux côtés : la première est à un demi-écart d'elle, la première rangée de grands points
        // à deux écarts et demi.
        let tile = Float(Tex.dotsAcross) * plan.pitch
        for part in parts.prefix(2) {
            let box = part.boundingBox
            XCTAssertEqual(box.max.x, -box.min.x, accuracy: 1e-6)
            let across = box.max.x / tile
            XCTAssertEqual(across - across.rounded(.down), 0.5, accuracy: 1e-3)
            XCTAssertGreaterThanOrEqual(box.max.x, key.layout.width / 2 + Room.overflow * plan.pitch - 1e-6)
            guard let coords = part.geometry?.sources(for: .texcoord).first else { XCTFail("pas de coordonnées de texture"); continue }
            XCTAssertEqual(coords.vectorCount, 4)
            let read = coords.data.withUnsafeBytes { raw -> [Float] in
                (0..<coords.vectorCount).flatMap { index -> [Float] in
                    let at = coords.dataOffset + index * coords.dataStride
                    if coords.bytesPerComponent == 8 {
                        return [Float(raw.loadUnaligned(fromByteOffset: at, as: Double.self)),
                                Float(raw.loadUnaligned(fromByteOffset: at + 8, as: Double.self))]
                    }
                    return [raw.loadUnaligned(fromByteOffset: at, as: Float.self),
                            raw.loadUnaligned(fromByteOffset: at + 4, as: Float.self)]
                }
            }
            XCTAssertEqual(read.count, 8)
            guard read.count == 8 else { continue }
            // Le long de l'arête : de 0 à la largeur comptée en carreaux ; en s'éloignant d'elle : depuis 0.
            XCTAssertEqual(read[0], 0, accuracy: 1e-4)
            XCTAssertEqual(read[1], 0, accuracy: 1e-4)
            XCTAssertEqual(read[2], 2 * box.max.x / tile, accuracy: 1e-3)
            XCTAssertEqual(read[3], 0, accuracy: 1e-4)
            XCTAssertGreaterThan(read[5], 0)
        }
        // L'anneau : du noir au bord (il n'ajoute rien), de la lumière sur son grand cercle.
        XCTAssertEqual(pixel(Tex.halo, 0.01, 0.01), [0, 0, 0])
        XCTAssertGreaterThan(pixel(Tex.halo, 0.5 + 0.93 / 2, 0.5).first ?? 0, 150)
        // Les faisceaux : un rideau de lumière debout sur l'anneau, un peu plus haut que l'objet, qui s'évase
        // sans sortir de l'anneau. Tant que l'objet n'est pas appelé de nouveau, ils ne sont pas montrés.
        XCTAssertEqual(parts[4].simdPosition.z, plan.standDepth, accuracy: 1e-6)
        XCTAssertEqual(parts[4].simdPosition.y, 0.0003, accuracy: 1e-6)
        // La boîte est lue sur la forme : celle d'un nœud caché est vide.
        let rays = parts[4].geometry?.boundingBox ?? (min: SCNVector3Zero, max: SCNVector3Zero)
        XCTAssertEqual(rays.min.y, 0, accuracy: 1e-6)
        XCTAssertEqual(rays.max.y, plan.size * 1.3, accuracy: 1e-5)
        XCTAssertGreaterThan(rays.max.x, plan.haloRadius * 0.9)
        XCTAssertLessThan(rays.max.x, plan.haloRadius)
        XCTAssertEqual(parts[4].geometry?.firstMaterial?.blendMode, .add)
        XCTAssertEqual(parts[4].geometry?.firstMaterial?.readsFromDepthBuffer, false)
        XCTAssertTrue(parts[4].isHidden)
        XCTAssertLessThan(parts[4].renderingOrder, 0, "dessinés avant l'objet, qui passe devant eux")
        XCTAssertGreaterThan(parts[4].renderingOrder, parts[3].renderingOrder)
        // Leur image : de la lumière au pied (le haut de l'image), plus rien au sommet.
        var foot: UInt8 = 0, summit: UInt8 = 0
        for step in 0..<64 {
            foot = max(foot, pixel(Tex.beams, (CGFloat(step) + 0.5) / 64, 0.01).first ?? 0)
            summit = max(summit, pixel(Tex.beams, (CGFloat(step) + 0.5) / 64, 0.995).first ?? 255)
        }
        XCTAssertGreaterThan(foot, 80)
        XCTAssertLessThan(summit, 8)
        // Par-dessus la moitié à plat, une surface qui ne montre que l'ombre de l'objet.
        XCTAssertEqual(parts[2].geometry?.firstMaterial?.lightingModel, .shadowOnly)
        for part in parts { XCTAssertFalse(part.castsShadow) }

        // Grossi et plus large : le décor suit.
        key.zoom = 1.4
        key.spread = 0.62
        room.build(key)
        let big = key.layout.cornerShow(spread: 0.62, zoom: 1.4, advance: 0)
        XCTAssertEqual(room.size, big.size, accuracy: 1e-6)
        XCTAssertEqual(room.stand.simdPosition.z, big.standDepth, accuracy: 1e-6)

        // Derrière une vitre seule, il n'y a pas de coin.
        room.build(Room.Key(layout: Layout(width: 0.07, wallHeight: 0.15, floorDepth: 0, lift: .pi / 2), depth: 0.22, frame: 0.003))
        XCTAssertFalse(room.dotted)
        XCTAssertEqual(room.mirrorStand.parent?.isHidden, false)
    }

    func testTheEngineShowsTheDottedCorner() {
        let kept = FoldGeometryEngine.objectSize(panels: duo)
        let layout = corner(lift: 85, objectSize: kept)
        let engine = SpatialDepthEngine()
        engine.set(tuning: Tuning())
        engine.set(layout: layout, mount: SIMD2<Float>(0, 0.05), pad: false)
        let object = Gallery.build("planet")
        engine.show(object, reflection: Exhibit().asReflection())
        let frame = engine.prepare(at: 100)
        XCTAssertTrue(engine.scenes.room.dotted)
        let size = layout.cornerShow(spread: Exhibit.footprint, zoom: 1, advance: 0).size
        XCTAssertEqual(engine.scenes.size, size, accuracy: 1e-6)
        // L'objet est à cheval sur le pli : la scène s'étend autant vers le fond que vers l'avant.
        XCTAssertEqual(frame.depths.upperBound, size * object.reach, accuracy: 1e-6)
        XCTAssertEqual(frame.depths.lowerBound, -size * object.reach, accuracy: 1e-6)
        XCTAssertTrue(frame.mono.wall.projection.columns.0.x.isFinite)
        XCTAssertNotNil(frame.mono.floor)

        // Le grossissement choisi par le spectateur.
        var big = Tuning()
        big.cornerZoom = 1.5
        engine.set(tuning: big)
        _ = engine.prepare(at: 100.1)
        XCTAssertEqual(engine.scenes.size, layout.cornerShow(spread: Exhibit.footprint, zoom: 1.5, advance: 0).size, accuracy: 1e-6)
    }

    /// L'objet est fixé sur le pli : d'où que le spectateur regarde, son milieu se dessine au même endroit des deux
    /// moitiés de l'écran (le milieu du pli). C'est le décor, derrière la vitre, qui défile.
    func testTheObjectStaysPinnedOnTheFold() {
        let layout = corner()
        let engine = SpatialDepthEngine()
        engine.set(tuning: Tuning())
        engine.set(layout: layout, mount: SIMD2<Float>(0, 0.05), pad: false)
        engine.show(Gallery.build("planet"), reflection: Exhibit().asReflection())
        let plan = layout.cornerShow(spread: Exhibit.footprint, zoom: 1, advance: 0)
        /// Où un point du monde se dessine dans une vue : de −1 à 1 en largeur et en hauteur.
        func drawn(_ point: SIMD3<Float>, _ view: EyeView) -> SIMD2<Float> {
            let clip = view.projection * view.view * SIMD4<Float>(point.x, point.y, point.z, 1)
            return SIMD2<Float>(clip.x / clip.w, clip.y / clip.w)
        }
        var feet: [SIMD2<Float>] = []
        for (step, turn) in ([0, 0.7, -0.7] as [Float]).enumerated() {
            engine.set(viewpoint: Viewpoint(turn: turn, rise: 0.6 + 0.15 * Float(step), distance: 0.4))
            let frame = engine.prepare(at: 100 + Double(step) * 2)
            let middle = engine.scenes.pivot
            XCTAssertEqual(simd_length(middle), 0, accuracy: 1e-6)
            guard let floor = frame.mono.floor else { return XCTFail("pas de moitié à plat") }
            // Le milieu de l'objet : au milieu du bord bas de la moitié relevée, au milieu du bord haut de l'autre.
            let high = drawn(middle, frame.mono.wall), low = drawn(middle, floor)
            XCTAssertEqual(high.x, 0, accuracy: 1e-4)
            XCTAssertEqual(high.y, -1, accuracy: 1e-4)
            XCTAssertEqual(low.x, 0, accuracy: 1e-4)
            XCTAssertEqual(low.y, 1, accuracy: 1e-4)
            // Ses pieds sont sur le sol du décor, sous la moitié à plat.
            feet.append(drawn(SIMD3<Float>(0, -plan.anchor.y, 0), floor))
        }
        guard feet.count == 3 else { return }
        // Le spectateur passe à droite : ce qui est derrière la vitre part à droite. Puis à gauche.
        XCTAssertGreaterThan(feet[1].x, feet[0].x + 0.05)
        XCTAssertLessThan(feet[2].x, feet[0].x - 0.05)
    }

    /// Un objet qui vient d'être exposé se matérialise comme un hologramme, puis il est tout à fait là.
    func testTheDotsRippleWhenAnObjectArrives() {
        // La vague part du milieu du pli, s'éloigne et s'éteint ; passé son temps, il n'y en a plus.
        let start = SceneManager.ripple(age: 0)
        XCTAssertEqual(start.radius, 0)
        XCTAssertEqual(start.gain, SceneManager.rippleGain)
        var last = start
        for step in 1...9 {
            let now = SceneManager.ripple(age: Float(step) / 10 * SceneManager.rippleTime)
            XCTAssertGreaterThan(now.radius, last.radius)
            XCTAssertLessThan(now.gain, last.gain)
            XCTAssertGreaterThan(now.gain, 0)
            last = now
        }
        // Elle parcourt plus de 20 cm avant de s'éteindre : plus que la moitié relevée de l'écran, telle que la
        // décrit le simulateur.
        XCTAssertGreaterThan(SceneManager.rippleSpeed * SceneManager.rippleTime, 0.2)
        for age in [SceneManager.rippleTime, 30, -1, Float.nan, Float.infinity] {
            let none = SceneManager.ripple(age: age)
            XCTAssertEqual(none.gain, 0, "\(age)")
            XCTAssertEqual(none.radius, 0, "\(age)")
        }
        // Le décor la porte sur la matière du semis, la même pour le mur et pour le sol.
        let room = Room()
        room.build(Room.Key(layout: corner(lift: 90), depth: 0.22, frame: 0.003))
        let parts = room.node.childNodes.first?.childNodes ?? []
        guard parts.count >= 2, let skin = parts[0].geometry?.firstMaterial else { return XCTFail("pas de décor") }
        XCTAssertTrue(parts[1].geometry?.firstMaterial === skin)
        XCTAssertEqual(skin.shaderModifiers?[.surface], Room.wave)
        XCTAssertTrue(Room.wave.contains("float \(Room.waveKey);"))
        XCTAssertTrue(Room.wave.contains("float \(Room.gainKey);"))
        // Le programme redessine les points du carreau : cinq de côté, le plus gros au milieu, aux mêmes tailles.
        XCTAssertTrue(Room.wave.contains("emissionTexcoord * 5.0"))
        XCTAssertTrue(Room.wave.contains("dotTile.x == 2.0 && dotTile.y == 2.0"))
        XCTAssertTrue(Room.wave.contains("mix(0.07, 0.105, dotBig)"))
        XCTAssertEqual((skin.value(forKey: Room.gainKey) as? NSNumber)?.floatValue, 0)
        room.ripple(radius: 0.05, gain: 0.4)
        XCTAssertEqual(room.rippleLevels.radius, 0.05)
        XCTAssertEqual(room.rippleLevels.gain, 0.4)
        XCTAssertEqual((skin.value(forKey: Room.waveKey) as? NSNumber)?.floatValue, 0.05)
        XCTAssertEqual((skin.value(forKey: Room.gainKey) as? NSNumber)?.floatValue, 0.4)
        room.ripple(radius: -1, gain: -1)
        XCTAssertEqual(room.rippleLevels.radius, 0)
        XCTAssertEqual(room.rippleLevels.gain, 0)
        XCTAssertEqual((skin.value(forKey: Room.gainKey) as? NSNumber)?.floatValue, 0)
    }

    func testAnObjectMaterialisesWhenItIsShown() {
        XCTAssertEqual(SceneManager.presence(age: 0), 0.04, accuracy: 1e-6)
        XCTAssertEqual(SceneManager.presence(age: 0.7), 1)
        XCTAssertEqual(SceneManager.presence(age: 30), 1)
        XCTAssertEqual(SceneManager.presence(age: -1), 1)
        XCTAssertEqual(SceneManager.presence(age: .nan), 1)
        for step in 0..<70 {
            let seen = SceneManager.presence(age: Float(step) / 100)
            XCTAssertGreaterThanOrEqual(seen, 0.04)
            XCTAssertLessThanOrEqual(seen, 1)
        }
        XCTAssertGreaterThan(SceneManager.presence(age: 0.65), 0.9)

        let engine = SpatialDepthEngine()
        engine.set(tuning: Tuning())
        engine.set(layout: corner(lift: 85), mount: SIMD2<Float>(0, 0.05), pad: false)
        let object = Gallery.build("rocket")
        engine.show(object, reflection: Exhibit().asReflection())
        _ = engine.prepare(at: 50)
        XCTAssertLessThan(object.node.opacity, 0.2)
        _ = engine.prepare(at: 51)
        XCTAssertEqual(object.node.opacity, 1)
    }

    // MARK: Toucher pour faire apparaître

    func testTheObjectIsSummonedFromTheRing() {
        // La course de l'apparition : elle part d'où elle en était, monte en `riseTime`, redescend en `fallTime`.
        XCTAssertEqual(SceneManager.rise(from: 0, since: 0, up: true), 0)
        XCTAssertEqual(SceneManager.rise(from: 0, since: SceneManager.riseTime / 2, up: true), 0.5, accuracy: 1e-5)
        XCTAssertEqual(SceneManager.rise(from: 0, since: 60, up: true), 1)
        XCTAssertEqual(SceneManager.rise(from: 1, since: SceneManager.fallTime / 2, up: false), 0.5, accuracy: 1e-5)
        XCTAssertEqual(SceneManager.rise(from: 1, since: 60, up: false), 0)
        XCTAssertEqual(SceneManager.rise(from: 0.4, since: 0, up: false), 0.4, accuracy: 1e-6)
        XCTAssertEqual(SceneManager.rise(from: .nan, since: 0, up: true), 0)
        XCTAssertEqual(SceneManager.rise(from: 0.3, since: .nan, up: true), 1)
        XCTAssertEqual(SceneManager.rise(from: 0.3, since: -1, up: false), 0)
        // Les faisceaux montent d'abord ; l'objet n'est révélé qu'ensuite, de bas en haut, sans jamais reculer.
        XCTAssertEqual(SceneManager.beams(rise: 0), 0)
        XCTAssertEqual(SceneManager.beams(rise: 0.2), 1)
        XCTAssertEqual(SceneManager.beams(rise: 1), 1)
        XCTAssertEqual(SceneManager.reveal(rise: 0), 0)
        XCTAssertEqual(SceneManager.reveal(rise: 0.16), 0)
        XCTAssertGreaterThan(SceneManager.beams(rise: 0.16), 0.8)
        XCTAssertEqual(SceneManager.reveal(rise: 1), 1)
        var before: Float = 0
        for step in 0...100 {
            let now = SceneManager.reveal(rise: Float(step) / 100)
            XCTAssertGreaterThanOrEqual(now, before)
            XCTAssertLessThanOrEqual(now, 1)
            before = now
        }

        // Tant que l'objet n'est pas appelé, il n'est pas dessiné : seul l'anneau attend, sans faisceaux.
        let engine = SpatialDepthEngine()
        engine.set(tuning: Tuning())
        engine.set(layout: corner(), mount: SIMD2<Float>(0, 0.05), pad: false)
        engine.summon(false)
        let object = Gallery.build("rocket")
        engine.show(object, reflection: Exhibit().asReflection())
        _ = engine.prepare(at: 20)
        _ = engine.prepare(at: 21)
        let room = engine.scenes.room
        let parts = room.node.childNodes.first?.childNodes ?? []
        XCTAssertEqual(parts.count, 5)
        guard parts.count == 5 else { return }
        XCTAssertTrue(object.node.isHidden)
        XCTAssertEqual(engine.scenes.rise, 0)
        XCTAssertFalse(parts[3].isHidden, "l'anneau attend")
        XCTAssertTrue(parts[4].isHidden, "pas de faisceaux")
        XCTAssertLessThan(room.lightLevels.glow, 0.9)
        // Toutes ses matières portent la coupe qui le révélera.
        var skins: [SCNMaterial] = []
        object.node.enumerateHierarchy { child, _ in skins += child.geometry?.materials ?? [] }
        XCTAssertFalse(skins.isEmpty)
        for skin in skins { XCTAssertEqual(skin.shaderModifiers?[.surface], Reveal.surface) }
        XCTAssertEqual(Reveal.install(on: object.node).count, Set(skins.map { ObjectIdentifier($0) }).count, "une fois chacune")

        // Appelé : les faisceaux montent, puis l'objet est révélé jusqu'à une hauteur qui monte.
        engine.summon(true)
        _ = engine.prepare(at: 21.05)
        _ = engine.prepare(at: 21.05 + Double(SceneManager.riseTime) / 2)
        XCTAssertEqual(engine.scenes.rise, 0.5, accuracy: 0.01)
        XCTAssertFalse(object.node.isHidden)
        XCTAssertFalse(parts[4].isHidden)
        let floor = room.node.simdPosition.y
        XCTAssertGreaterThan(engine.scenes.cut, floor)
        XCTAssertLessThan(engine.scenes.cut, floor + room.size * 2.5)
        XCTAssertGreaterThan(room.lightLevels.shine, 0.3)
        // Une fois là : plus rien n'est coupé, l'anneau brille, les faisceaux s'adoucissent sans s'éteindre.
        _ = engine.prepare(at: 30)
        XCTAssertEqual(engine.scenes.rise, 1)
        XCTAssertEqual(engine.scenes.cut, Reveal.whole)
        XCTAssertGreaterThan(room.lightLevels.glow, 1)
        XCTAssertGreaterThan(room.lightLevels.shine, 0.2)
        XCTAssertLessThan(room.lightLevels.shine, 0.5)

        // Renvoyé : il repart de haut en bas, puis n'est plus dessiné.
        engine.summon(false)
        _ = engine.prepare(at: 30.05)
        _ = engine.prepare(at: 30.05 + Double(SceneManager.fallTime) / 2)
        XCTAssertEqual(engine.scenes.rise, 0.5, accuracy: 0.01)
        XCTAssertFalse(object.node.isHidden)
        _ = engine.prepare(at: 32)
        XCTAssertEqual(engine.scenes.rise, 0)
        XCTAssertTrue(object.node.isHidden)
        XCTAssertTrue(parts[4].isHidden)

        // Rappelé, puis remplacé par un autre objet : celui-ci arrive de la même façon, depuis rien.
        engine.summon(true)
        _ = engine.prepare(at: 40)
        _ = engine.prepare(at: 45)
        XCTAssertEqual(engine.scenes.rise, 1)
        let other = Gallery.build("planet")
        engine.show(other, reflection: Exhibit().asReflection())
        _ = engine.prepare(at: 45.1)
        XCTAssertEqual(engine.scenes.rise, 0)
        XCTAssertTrue(other.node.isHidden)
        _ = engine.prepare(at: 47)
        XCTAssertEqual(engine.scenes.rise, 1)
        XCTAssertFalse(other.node.isHidden)

        // Pour les captures : l'apparition figée à mi-course.
        engine.set(rise: 0.5)
        _ = engine.prepare(at: 48)
        XCTAssertEqual(engine.scenes.rise, 0.5)
        engine.set(rise: nil)
        _ = engine.prepare(at: 49)
        XCTAssertEqual(engine.scenes.rise, 1)
    }

    func testTappingTheRingSendsTheObjectAway() {
        let layout = corner()
        let plan = layout.cornerShow(spread: 0.62, zoom: 1, advance: 0)
        // Vu du point de vue par défaut, l'anneau se dessine tout entier sur la moitié à plat, au milieu, un peu
        // plus petit qu'il n'est : il est sous la vitre.
        let eye = plan.restEye
        XCTAssertEqual(eye.x, 0)
        XCTAssertEqual(simd_length(eye - SIMD3<Float>(0, 0, plan.standDepth - plan.anchor.z)), Layout.cornerDistance, accuracy: 1e-5)
        guard let seen = plan.haloSeen(from: eye) else { return XCTFail("l'anneau n'est pas vu") }
        XCTAssertEqual(seen.centre.x, 0, accuracy: 1e-6)
        XCTAssertGreaterThan(seen.centre.y - seen.radius, 0)
        XCTAssertLessThan(seen.centre.y + seen.radius, layout.floorDepth)
        XCTAssertLessThan(seen.radius, plan.haloRadius)
        XCTAssertGreaterThan(seen.radius, plan.haloRadius * 0.8)
        // L'œil part à droite : l'anneau, derrière la vitre, glisse du même côté.
        XCTAssertGreaterThan(plan.haloSeen(from: eye + SIMD3<Float>(0.1, 0, 0))?.centre.x ?? 0, 0.005)
        XCTAssertNil(plan.haloSeen(from: SIMD3<Float>(0, -0.1, 0.3)))
        XCTAssertNil(plan.haloSeen(from: SIMD3<Float>(.nan, 0.3, 0.3)))

        // Sous le doigt : l'anneau et sa marge, pas le reste de la moitié à plat, ni la moitié relevée.
        let dial = CornerDial(show: plan, width: 669, foldY: 475.5, floorHeight: 475.5,
                              meters: SIMD2<Float>(layout.width, layout.floorDepth))
        func spot(_ x: Float, _ z: Float) -> CGPoint {
            CGPoint(x: CGFloat(x / layout.width + 0.5) * 669, y: 475.5 + CGFloat(z / layout.floorDepth) * 475.5)
        }
        XCTAssertTrue(dial.onHalo(spot(0, seen.centre.y)))
        XCTAssertTrue(dial.onHalo(spot(seen.radius, seen.centre.y)))
        XCTAssertTrue(dial.onHalo(spot(0, seen.centre.y + seen.radius)))
        XCTAssertFalse(dial.onHalo(spot(0, layout.floorDepth - 0.004)), "en bas, la barre de commandes n'est pas l'anneau")
        XCTAssertFalse(dial.onHalo(spot(layout.width / 2 - 0.004, seen.centre.y)))
        XCTAssertFalse(dial.onHalo(CGPoint(x: 334, y: 200)))
        // Avec un œil suivi, l'anneau est là où cet œil le voit.
        let aside = eye + SIMD3<Float>(0.25, 0, 0)
        guard let moved = plan.haloSeen(from: aside) else { return XCTFail("l'anneau n'est pas vu") }
        let edge = spot(moved.centre.x + moved.radius, moved.centre.y)
        XCTAssertTrue(dial.onHalo(edge, eye: aside))
        XCTAssertFalse(dial.onHalo(edge))
        // Un œil impossible : on retombe sur le point de vue par défaut.
        XCTAssertTrue(dial.onHalo(spot(0, seen.centre.y), eye: SIMD3<Float>(0, -1, 0)))
    }

    // MARK: La bonne position

    func testTheCoachTellsHowToPlaceTheScreenAndTheViewer() {
        let pivot = SIMD3<Float>(0, 0, 0)
        func eye(_ distance: Float, _ rise: Float) -> SIMD3<Float> { SIMD3<Float>(0, distance * sin(rise), distance * cos(rise)) }
        // La place pour laquelle la scène est composée : écran à angle droit, vu de face et d'un peu haut.
        let usual = eye(Layout.cornerDistance, Layout.cornerRise)
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: usual, pivot: pivot), .ideal)
        XCTAssertTrue(PoseCoach.hinge.contains(PoseCoach.rightAngle))
        XCTAssertTrue(PoseCoach.distance.contains(Layout.cornerDistance))
        XCTAssertTrue(PoseCoach.rise.contains(Layout.cornerRise))
        // Sans rien savoir, rien à dire ; avec la charnière seule ou l'œil seul, on juge sur ce qu'on a.
        XCTAssertNil(PoseCoach.advice(degrees: nil, eye: nil, pivot: pivot))
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: nil, pivot: pivot), .ideal)
        XCTAssertEqual(PoseCoach.advice(degrees: nil, eye: usual, pivot: pivot), .ideal)
        XCTAssertEqual(PoseCoach.advice(degrees: nil, eye: eye(0.9, 0.87), pivot: pivot), .comeCloser)

        // L'ouverture de l'écran passe d'abord.
        XCTAssertEqual(PoseCoach.advice(degrees: 120, eye: usual, pivot: pivot), .closeMore)
        XCTAssertEqual(PoseCoach.advice(degrees: 70, eye: usual, pivot: pivot), .openMore)
        XCTAssertEqual(PoseCoach.advice(degrees: 120, eye: eye(0.9, 0.87), pivot: pivot), .closeMore)
        XCTAssertEqual(PoseCoach.advice(degrees: 82, eye: nil, pivot: pivot), .ideal)
        XCTAssertEqual(PoseCoach.advice(degrees: 100, eye: nil, pivot: pivot), .ideal)
        XCTAssertEqual(PoseCoach.advice(degrees: 81, eye: nil, pivot: pivot), .openMore)
        XCTAssertEqual(PoseCoach.advice(degrees: 101, eye: nil, pivot: pivot), .closeMore)
        // Puis la distance, puis la hauteur du regard.
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: eye(0.8, 0.87), pivot: pivot), .comeCloser)
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: eye(0.2, 0.87), pivot: pivot), .moveBack)
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: eye(0.42, 0.3), pivot: pivot), .lookHigher)
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: eye(0.42, 1.4), pivot: pivot), .lookLower)
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: eye(0.8, 0.3), pivot: pivot), .comeCloser)
        // Tout se mesure depuis le milieu de l'objet, où qu'il soit.
        let ahead = SIMD3<Float>(0, 0, 0.05)
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: usual + ahead, pivot: ahead), .ideal)
        // Un œil sans valeur ne compte pas.
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: SIMD3<Float>(.nan, 0.3, 0.3), pivot: pivot), .ideal)
        XCTAssertNil(PoseCoach.advice(degrees: nil, eye: SIMD3<Float>(.nan, 0.3, 0.3), pivot: pivot))

        // Au bord d'une plage, le conseil ne clignote pas : une position jugée bonne le reste un peu au-delà.
        XCTAssertEqual(PoseCoach.advice(degrees: 102, eye: usual, pivot: pivot, last: .ideal), .ideal)
        XCTAssertEqual(PoseCoach.advice(degrees: 102, eye: usual, pivot: pivot, last: .closeMore), .closeMore)
        XCTAssertEqual(PoseCoach.advice(degrees: 102, eye: usual, pivot: pivot), .closeMore)
        XCTAssertEqual(PoseCoach.advice(degrees: 104, eye: usual, pivot: pivot, last: .ideal), .closeMore)
        XCTAssertEqual(PoseCoach.advice(degrees: 80, eye: usual, pivot: pivot, last: .ideal), .ideal)
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: eye(0.65, 0.87), pivot: pivot, last: .ideal), .ideal)
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: eye(0.65, 0.87), pivot: pivot, last: .comeCloser), .comeCloser)
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: eye(0.42, 0.45), pivot: pivot, last: .ideal), .ideal)
        XCTAssertEqual(PoseCoach.advice(degrees: 90, eye: eye(0.42, 0.45), pivot: pivot, last: .lookHigher), .lookHigher)

        // Chaque conseil a ses mots.
        let all: [PoseAdvice] = [.openMore, .closeMore, .comeCloser, .moveBack, .lookHigher, .lookLower, .ideal]
        XCTAssertEqual(Set(all.map { $0.text }).count, all.count)
        for advice in all { XCTAssertFalse(advice.text.isEmpty) }

        // Le conseil du moment ne prévient que lorsqu'il change.
        let readout = PoseReadout()
        var told = 0
        let watch = readout.objectWillChange.sink { told += 1 }
        readout.set(.ideal)
        readout.set(.ideal)
        readout.set(.closeMore)
        readout.set(nil)
        XCTAssertEqual(told, 3)
        XCTAssertNil(readout.advice)
        watch.cancel()

        // Le petit cadran : la moitié relevée est debout à 90°, couchée vers l'arrière à 180°, rabattue à 0°.
        let hinge = CGPoint(x: 10, y: 12)
        let up = HingeGauge.tip(degrees: 90, pivot: hinge, length: 10)
        XCTAssertEqual(up.x, 10, accuracy: 1e-6)
        XCTAssertEqual(up.y, 2, accuracy: 1e-6)
        XCTAssertEqual(HingeGauge.tip(degrees: 180, pivot: hinge, length: 10).x, 0, accuracy: 1e-6)
        XCTAssertEqual(HingeGauge.tip(degrees: 0, pivot: hinge, length: 10).x, 20, accuracy: 1e-6)
        XCTAssertLessThan(HingeGauge.tip(degrees: 120, pivot: hinge, length: 10).x, 10)
        XCTAssertEqual(HingeGauge.tip(degrees: 400, pivot: hinge, length: 10).x, 0, accuracy: 1e-6)
        // Quelle que soit l'ouverture, le bout reste à la longueur de la moitié, au-dessus de la table.
        for degrees in [40, 90, 118, 150] {
            let tip = HingeGauge.tip(degrees: degrees, pivot: hinge, length: 10)
            XCTAssertEqual(hypot(tip.x - hinge.x, tip.y - hinge.y), 10, accuracy: 1e-6)
            XCTAssertLessThanOrEqual(tip.y, hinge.y)
        }
    }

    // MARK: Le tunnel lumineux

    /// Le tunnel est creusé derrière la moitié relevée : son ouverture est exactement le bord de cette moitié, il
    /// s'enfonce derrière elle, et la dalle couvre la moitié à plat. Il apparaît de bas en haut, comme un objet.
    func testTheLightTunnelOpensExactlyOnTheRaisedHalf() {
        let room = Room()
        let layout = corner(lift: 85)
        room.build(Room.Key(layout: layout, depth: 0.22, frame: 0.003))
        XCTAssertNil(room.scenery, "pas de tunnel pour un objet ordinaire")
        room.build(Room.Key(layout: layout, depth: 0.22, frame: 0.003, tunnel: true))
        guard let tunnel = room.scenery else { return XCTFail("tunnel absent") }
        // Construit dans le repère du monde : la pièce recule, le tunnel revient exactement à sa place.
        XCTAssertEqual(simd_length(tunnel.simdWorldPosition), 0, accuracy: 1e-6)

        let s = sin(layout.lift), c = cos(layout.lift)
        let box = tunnel.boundingBox
        XCTAssertEqual(box.min.x, -layout.width / 2, accuracy: 1e-5)
        XCTAssertEqual(box.max.x, layout.width / 2, accuracy: 1e-5)
        // Il s'enfonce derrière la moitié relevée, vers le bas : le spectateur la regarde de haut. Son fond est au
        // milieu de l'ouverture pour l'œil au repos.
        let plan = layout.cornerShow(spread: Exhibit.footprint, zoom: 1, advance: 0)
        let axis = Tunnel.axis(height: layout.wallHeight, lift: layout.lift, eye: plan.restEye)
        XCTAssertLessThan(simd_dot(axis, SIMD3<Float>(0, c, s)), -0.5, "derrière l'écran")
        XCTAssertLessThan(axis.y, 0)
        let centre = SIMD3<Float>(0, layout.wallHeight / 2 * s, -layout.wallHeight / 2 * c)
        XCTAssertGreaterThan(simd_dot(simd_normalize(centre - plan.restEye), axis), 0.999)
        // Le plus haut : le bord haut de la moitié relevée ; le plus en avant : le bord avant de la dalle ; le plus
        // au fond : le fond du tunnel, loin derrière l'écran.
        XCTAssertEqual(box.max.y, layout.wallHeight * s, accuracy: 1e-4)
        XCTAssertEqual(box.max.z, layout.floorDepth, accuracy: 1e-5)
        XCTAssertLessThan(box.min.z, -0.15)

        // L'apparition : rien tant que l'objet n'est pas appelé, tout une fois révélé.
        room.revealScenery(0)
        XCTAssertTrue(tunnel.isHidden)
        room.revealScenery(0.5)
        XCTAssertFalse(tunnel.isHidden)
        room.revealScenery(1)
        XCTAssertFalse(tunnel.isHidden)

        // Les cadres s'éteignent vers le fond : l'ouverture est claire, le fond presque noir.
        let front = Tunnel.tint(0), back = Tunnel.tint(1)
        XCTAssertGreaterThan(front.x + front.y + front.z, 3 * (back.x + back.y + back.z))
        XCTAssertTrue(Gallery.isFree(Tunnel.id))
        XCTAssertTrue(Gallery.build(Tunnel.id).tunnel)
        XCTAssertFalse(Gallery.build("earth").tunnel)
    }

    // MARK: Les monuments dorés

    /// La tour Eiffel et la statue de la Liberté sont faites des mêmes paillettes : chacune tient dans la place
    /// d'un objet, a sa silhouette, et le curseur passe de l'une à l'autre en éparpillant le nuage.
    func testTheGoldenLandmarksShareTheirGlitterAndScatterBetweenThem() {
        let c = Monuments.cloud()
        XCTAssertEqual(c.eiffel.count, Monuments.count)
        XCTAssertEqual(c.liberty.count, Monuments.count)
        XCTAssertEqual(c.scatter.count, Monuments.count)
        for shape in [c.eiffel, c.liberty] {
            for p in shape {
                XCTAssertGreaterThan(p.y, -0.01)
                XCTAssertLessThan(p.y, 1.01)
                XCTAssertLessThan(simd_length(SIMD2<Float>(p.x, p.z)), 0.42)
            }
        }
        // La tour : large au pied (125 m pour 330 m), une aiguille au sommet.
        let foot = c.eiffel.filter { $0.y < 0.03 }.map { max(abs($0.x), abs($0.z)) }.max() ?? 0
        XCTAssertEqual(foot, 0.19, accuracy: 0.02)
        let spire = c.eiffel.filter { $0.y > 0.92 }
        XCTAssertFalse(spire.isEmpty)
        XCTAssertLessThan(spire.map { simd_length(SIMD2<Float>($0.x, $0.z)) }.max() ?? 1, 0.01)
        XCTAssertGreaterThan(c.eiffel.map(\.y).max() ?? 0, 0.98)
        // La statue : la torche est le plus haut, au bout du bras droit levé, du côté gauche de l'écran.
        guard let torch = c.liberty.max(by: { $0.y < $1.y }) else { return XCTFail("statue vide") }
        XCTAssertEqual(torch.y, 0.985, accuracy: 0.02)
        XCTAssertLessThan(torch.x, -0.08)
        let crown = c.liberty.filter { $0.y > 0.74 && $0.y < 0.84 && $0.x > 0.03 }
        XCTAssertFalse(crown.isEmpty, "les rayons de la couronne débordent à droite de la tête")

        // Le curseur à un bout : le monument tel quel ; à mi-chemin, presque tout est dans le nuage éparpillé.
        var still: Float = 0, away: Float = 0
        for i in 0..<c.eiffel.count {
            still = max(still, simd_length(Monuments.place(c, i, morph: 0, age: 3) - c.eiffel[i]))
            still = max(still, simd_length(Monuments.place(c, i, morph: 1, age: 3) - c.liberty[i]))
            let p = Monuments.place(c, i, morph: 0.5, age: 3)
            away += min(simd_length(p - c.eiffel[i]), simd_length(p - c.liberty[i]))
            XCTAssertTrue(p.y > 0 && p.y < 1.05)
        }
        XCTAssertLessThan(still, 1e-5)
        XCTAssertGreaterThan(away / Float(c.eiffel.count), 0.12)
        // Les paillettes scintillent, sans jamais s'éteindre.
        for i in stride(from: 0, to: c.eiffel.count, by: 97) {
            let glow = Monuments.sparkle(c, i, age: 1.7)
            XCTAssertGreaterThanOrEqual(glow, 0.7)
            XCTAssertLessThanOrEqual(glow, 1)
        }

        // Le curseur montré rejoint le curseur voulu à vitesse constante, une fois par image (le vrai et son reflet
        // sont appelés avec le même âge), et sans saut quand l'objet est de nouveau exposé.
        let morph = MonumentMorph()
        morph.aim(1)
        XCTAssertEqual(morph.advance(to: 0), 0)
        XCTAssertEqual(morph.advance(to: 0.05), Monuments.speed * 0.05, accuracy: 1e-5)
        XCTAssertEqual(morph.advance(to: 0.05), Monuments.speed * 0.05, accuracy: 1e-5)
        for k in 2...60 { morph.advance(to: 0.05 * Float(k)) }
        XCTAssertEqual(morph.current, 1)
        morph.aim(0)
        morph.advance(to: 0.2)
        XCTAssertEqual(morph.current, 1, "un âge qui recule ne fait rien sauter")
        morph.advance(to: 0.3)
        XCTAssertEqual(morph.current, 1 - Monuments.speed * 0.1, accuracy: 1e-5)

        // Le point de vue choisit le monument : de la gauche, la statue ; de la droite, la tour ; de face, le nuage.
        let pivot = SIMD3<Float>(0.01, 0.02, -0.03)
        func seen(_ degrees: Float) -> Float? {
            let a = degrees * .pi / 180
            return Monuments.viewMorph(eye: pivot + 0.4 * SIMD3<Float>(sin(a), 0.5, cos(a)), pivot: pivot)
        }
        XCTAssertEqual(seen(0) ?? -1, 0.5, accuracy: 1e-4)
        XCTAssertEqual(seen(-10) ?? -1, 1, accuracy: 1e-4)
        XCTAssertEqual(seen(-30) ?? -1, 1, accuracy: 1e-4)
        XCTAssertEqual(seen(10) ?? -1, 0, accuracy: 1e-4)
        XCTAssertEqual(seen(25) ?? -1, 0, accuracy: 1e-4)
        XCTAssertGreaterThan(seen(-4) ?? 0, 0.5)
        XCTAssertLessThan(seen(4) ?? 1, 0.5)
        XCTAssertGreaterThan(seen(-5) ?? 0, seen(-2) ?? 1, "plus on va à gauche, plus c'est la statue")
        XCTAssertNil(Monuments.viewMorph(eye: pivot + SIMD3<Float>(0.2, 0.3, -0.1), pivot: pivot), "un œil derrière l'objet ne choisit rien")

        // Tant que le point de vue choisit, il suit, plus vite ; le doigt sur le curseur reprend la main.
        let looked = MonumentMorph()
        XCTAssertTrue(looked.follows)
        looked.look(1)
        looked.advance(to: 0)
        XCTAssertEqual(looked.advance(to: 0.1), Monuments.lookSpeed * 0.1, accuracy: 1e-5)
        looked.aim(0.2)
        XCTAssertFalse(looked.follows)
        looked.look(1)
        XCTAssertEqual(looked.target, 0.2, accuracy: 1e-6, "le curseur touché, le point de vue ne choisit plus")
        looked.follow(true)
        looked.look(0.9)
        XCTAssertEqual(looked.target, 0.9, accuracy: 1e-6)

        XCTAssertTrue(Gallery.isFree(Monuments.id))
        let shown = Gallery.build(Monuments.id)
        XCTAssertTrue(shown.bare, "l'anneau s'efface une fois les monuments appelés")
        XCTAssertFalse(Gallery.build("earth").bare)
        XCTAssertNotNil(shown.node.childNode(withName: "monuments", recursively: true)?.geometry)
        XCTAssertEqual(shown.node.childNode(withName: "monuments", recursively: true)?.geometry?.sources(for: .vertex).first?.vectorCount,
                       2 * Monuments.count, "les paillettes et leur reflet")
    }

    // MARK: Les objets

    func testTheGalleryListsTheStarsTheHologramAndTheRest() {
        XCTAssertEqual(Gallery.all.first?.id, Gallery.first)
        XCTAssertEqual(Tuning().exhibit, Gallery.first)
        XCTAssertEqual(Set(Gallery.all.map(\.id)).count, Gallery.all.count, "aucun objet en double")
        for id in ["earth", "holo", "moon", "planet", "jupiter", "mars", "trex", "diplodocus"] {
            XCTAssertTrue(Gallery.all.contains { $0.id == id }, id)
        }
        // Le sapin des fêtes est dans la liste et il est offert, comme la Terre. La surprise qui le projette ne se
        // joue que du 1er décembre au 6 janvier.
        XCTAssertTrue(Gallery.all.contains { $0.id == Gallery.festive })
        XCTAssertTrue(Gallery.isFree(Gallery.festive))
        XCTAssertTrue(Gallery.isFree(Gallery.first))
        XCTAssertFalse(Gallery.isFree("moon"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .current
        func noon(_ year: Int, _ month: Int, _ day: Int) -> Date {
            calendar.date(from: DateComponents(year: year, month: month, day: day, hour: 12)) ?? Date(timeIntervalSince1970: 0)
        }
        XCTAssertTrue(Festive.inSeason(noon(2026, 12, 1), calendar: calendar))
        XCTAssertTrue(Festive.inSeason(noon(2026, 12, 25), calendar: calendar))
        XCTAssertTrue(Festive.inSeason(noon(2027, 1, 6), calendar: calendar))
        XCTAssertFalse(Festive.inSeason(noon(2027, 1, 7), calendar: calendar))
        XCTAssertFalse(Festive.inSeason(noon(2026, 11, 30), calendar: calendar))
        XCTAssertFalse(Festive.inSeason(noon(2026, 7, 14), calendar: calendar))
        for item in Gallery.all {
            let object = Gallery.build(item.id)
            XCTAssertFalse(object.node.childNodes.isEmpty, item.id)
            // Le jeu ne tourne pas sur lui-même (tout le champ de bataille tournerait avec lui), ni le miroir, qui
            // fait face au spectateur, ni le cube de test, qui est un instrument, ni le cube casse-tête, dont la face
            // de devant doit rester devant.
            XCTAssertEqual(object.still, [SpaceRun.id, Mirror.id, TestCube.id, Twist.id].contains(item.id), item.id)
            XCTAssertFalse(item.name.isEmpty, item.id)
            // Son mouvement ne dépend que du temps, et ne fait rien sortir de la scène.
            object.animate?(0)
            object.animate?(12.5)
            XCTAssertGreaterThanOrEqual(object.reach, 0.5, item.id)
        }
    }

    /// Les cartes des astres (domaine public : NASA, USGS) sont dans l'app, au format attendu par une sphère.
    func testThePlanetMapsAreInTheApp() {
        for name in ["astre-terre", "astre-lune", "astre-mars", "astre-jupiter"] {
            let map = Tex.map(name)
            XCTAssertNotNil(map, name)
            guard let map else { continue }
            XCTAssertEqual(map.size.width / map.size.height, 2, accuracy: 0.01, name)
            XCTAssertGreaterThanOrEqual(map.size.width, 1024, name)
            XCTAssertTrue(Tex.map(name) === map, "lue une seule fois")
        }
        XCTAssertNil(Tex.map("astre-absent"))
        // Les astres flottent à la hauteur du pli.
        XCTAssertEqual(Gallery.afloat, 0.5)
        XCTAssertEqual(Gallery.afloat, Layout.cornerPivot, accuracy: 0.06)
    }

    /// L'hologramme est fait de lumière : il s'ajoute au fond, ne cache rien et ne porte pas d'ombre.
    func testTheHologramIsMadeOfLight() {
        let holo = Gallery.build("holo")
        var ghosts = 0
        holo.node.enumerateHierarchy { node, _ in
            guard let skin = node.geometry?.firstMaterial, skin.blendMode == .add else { return }
            ghosts += 1
            XCTAssertFalse(node.castsShadow)
            XCTAssertFalse(skin.writesToDepthBuffer)
            XCTAssertEqual(node.renderingOrder, 5)
        }
        XCTAssertGreaterThan(ghosts, 12)
        // Ses lignes défilent avec le temps.
        var lined: SCNMaterial?
        holo.node.enumerateHierarchy { node, _ in
            if lined == nil, let skin = node.geometry?.firstMaterial, skin.emission.contents is UIImage { lined = skin }
        }
        XCTAssertNotNil(lined)
        holo.animate?(0)
        let before = lined?.emission.contentsTransform.m42 ?? 0
        holo.animate?(0.5)
        XCTAssertNotEqual(lined?.emission.contentsTransform.m42 ?? 0, before)
        // Le faisceau : un entonnoir ouvert, plus large en haut qu'en bas.
        let funnel = Shape.funnel(bottom: 0.1, top: 0.3, height: 0.5, segments: 8)
        XCTAssertEqual(funnel.sources(for: .vertex).first?.vectorCount, 18)
        XCTAssertEqual(funnel.elements.first?.primitiveCount, 16)
    }

    // MARK: La rotation

    func testTheFingerHoldsTheRotation() {
        var held = Tuning()
        held.autoSpin = false
        let engine = SpatialDepthEngine()
        engine.set(tuning: held)
        engine.set(layout: corner(lift: 85), mount: SIMD2<Float>(0, 0.05), pad: false)
        engine.show(Gallery.build("planet"), reflection: Exhibit().asReflection())
        _ = engine.prepare(at: 10)
        _ = engine.prepare(at: 10.1)
        let stand = engine.scenes.room.stand
        XCTAssertEqual(stand.eulerAngles.y, 0, accuracy: 1e-6, "sans rotation automatique, l'objet ne tourne pas seul")

        // Le doigt le tourne d'un angle exact, et il y reste.
        engine.rotate(by: 0.4)
        _ = engine.prepare(at: 10.2)
        XCTAssertEqual(stand.eulerAngles.y, 0.4, accuracy: 1e-5)
        _ = engine.prepare(at: 10.3)
        XCTAssertEqual(stand.eulerAngles.y, 0.4, accuracy: 1e-5)
        engine.rotate(by: -0.1)
        engine.rotate(by: .nan)
        _ = engine.prepare(at: 10.4)
        XCTAssertEqual(stand.eulerAngles.y, 0.3, accuracy: 1e-5)
        XCTAssertEqual(engine.scenes.room.mirrorStand.eulerAngles.y, 0.3, accuracy: 1e-5)

        // La rotation automatique reprend d'où il est.
        engine.set(tuning: Tuning())
        _ = engine.prepare(at: 10.5)
        XCTAssertEqual(stand.eulerAngles.y, 0.3 + 0.14 * 0.1, accuracy: 1e-4)

        // Pour les captures : un cap imposé, qui ne bouge plus.
        engine.set(heading: 1.2)
        _ = engine.prepare(at: 10.6)
        XCTAssertEqual(stand.eulerAngles.y, 1.2, accuracy: 1e-5)
        engine.rotate(by: 0.2)
        _ = engine.prepare(at: 10.7)
        XCTAssertEqual(stand.eulerAngles.y, 1.2, accuracy: 1e-5)

        // L'anneau de lumière tourne avec l'objet.
        let ring = { () -> SCNNode? in
            let parts = engine.scenes.room.node.childNodes.first?.childNodes ?? []
            return parts.count > 3 ? parts[3] : nil
        }
        XCTAssertEqual(ring()?.simdEulerAngles.y ?? 0, 1.2, accuracy: 1e-5)
        // Devant la mire de réglage, qui ne tourne pas, il n'est pas montré ; il revient avec un objet.
        XCTAssertEqual(ring()?.isHidden, false)
        engine.show(Gallery.build(Gallery.grid), reflection: Gallery.build(Gallery.grid).asReflection())
        _ = engine.prepare(at: 10.8)
        XCTAssertEqual(ring()?.isHidden, true)
        engine.show(Gallery.build("rocket"), reflection: Gallery.build("rocket").asReflection())
        _ = engine.prepare(at: 10.9)
        XCTAssertEqual(ring()?.isHidden, false)
    }

    // MARK: La mise en page et les réglages

    func testControlsLeaveTheFlatHalfToTheDial() {
        var surface = FoldSurface()
        surface.size = CGSize(width: 669, height: 951)
        surface.division = ReservedZone(frame: CGRect(x: 0, y: 455.5, width: 669, height: 40))
        func state(_ degrees: Double) -> FoldState {
            FoldGeometryEngine.state(hinge: FoldableDeviceManager.reading(degrees: degrees), surface: surface, panels: duo)
        }
        let folded = state(95)
        XCTAssertTrue(folded.holographic)
        // La barre de commandes est sur la moitié à plat, le réglage du pli sur la moitié relevée, rien sur le
        // pli ; la scène garde les deux moitiés.
        let plan = SpatialLayoutEngine.plan(surface: surface, state: folded)
        XCTAssertEqual(plan.gate, .none)
        XCTAssertEqual(plan.controls, CGRect(x: 0, y: 0, width: 669, height: 455.5))
        XCTAssertEqual(plan.deck, CGRect(x: 0, y: 495.5, width: 669, height: 455.5))
        XCTAssertEqual(plan.stage, CGRect(x: 0, y: 0, width: 669, height: 951))
        if let band = plan.band { XCTAssertFalse(plan.deck.intersects(band)) }
        // Les marges du système sont respectées : la barre ne passe pas sous l'indicateur du bas.
        var edged = surface
        edged.safeArea = UIEdgeInsets(top: 24, left: 0, bottom: 21, right: 0)
        let inset = SpatialLayoutEngine.plan(surface: edged, state: FoldGeometryEngine.state(
            hinge: FoldableDeviceManager.reading(degrees: 95), surface: edged, panels: duo))
        XCTAssertEqual(inset.deck, CGRect(x: 0, y: 495.5, width: 669, height: 434.5))
        // Trop ouvert pour que l'objet tienne dans le coin : la scène n'est pas montrée, une consigne la remplace.
        let wide = state(160)
        XCTAssertFalse(wide.holographic)
        let asked = SpatialLayoutEngine.plan(surface: surface, state: wide)
        XCTAssertEqual(asked.gate, .fold)
        XCTAssertEqual(asked.notice, CGRect(x: 0, y: 0, width: 669, height: 455.5))
        XCTAssertEqual(asked.deck, asked.notice)
    }

    func testCornerSettingsHaveDefaultsAndAreKept() throws {
        let old = Data(#"{"exhibit":"rocket","welcomed":true}"#.utf8)
        let before = try JSONDecoder().decode(Tuning.self, from: old)
        XCTAssertEqual(before.cornerZoom, 1)
        XCTAssertTrue(before.autoSpin)
        var mine = Tuning()
        mine.cornerZoom = 1.4
        mine.autoSpin = false
        let again = try JSONDecoder().decode(Tuning.self, from: JSONEncoder().encode(mine))
        XCTAssertEqual(again, mine)
    }
}
