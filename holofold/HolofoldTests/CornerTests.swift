import XCTest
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

    // MARK: Le demi-cercle et le semis

    func testTheDialSitsOnTheFlatHalf() {
        let layout = corner()
        let plan = layout.cornerShow(spread: 0.62, zoom: 1, advance: 0)
        // La bande est large comme un doigt. C'est un vrai demi-cercle, tout entier sur la moitié à plat : ses
        // bouts arrondis restent à distance de la charnière et des côtés, son creux à distance du bord avant.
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

        // Le semis : un nombre entier de colonnes, quinze sur cet écran.
        XCTAssertEqual(layout.width / plan.pitch, 15, accuracy: 1e-3)
        let small = Layout(width: 0.03, wallHeight: 0.05, floorDepth: 0.05, lift: .pi / 2)
        XCTAssertEqual(small.width / small.cornerShow(spread: 0.5, zoom: 1, advance: 0).pitch, 6, accuracy: 1e-3)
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
        // Le mur, le sol, l'ombre sur le sol et le demi-cercle, rien d'autre ; pas de reflet.
        let parts = room.node.childNodes.first?.childNodes ?? []
        XCTAssertEqual(parts.count, 4)
        XCTAssertEqual(room.mirrorStand.parent?.isHidden, true)
        guard parts.count == 4 else { return }
        // Le mur et le sol débordent largement de l'écran : on en découvre les côtés en bougeant la tête.
        for part in parts.prefix(2) {
            let box = part.boundingBox
            XCTAssertGreaterThan(box.max.x - box.min.x, key.layout.width + 0.3)
        }
        // Le demi-cercle ne recule pas : il reste sur la moitié à plat, sous le doigt.
        XCTAssertEqual(room.node.simdPosition.y + parts[3].simdPosition.y, 0.0003, accuracy: 1e-6)
        XCTAssertEqual(room.node.simdPosition.z + parts[3].simdPosition.z, 0, accuracy: 1e-6)
        // Les deux moitiés portent la même matière, sans éclairage : exactement le même noir et les mêmes points.
        let wall = parts[0].geometry?.firstMaterial, sheet = parts[1].geometry?.firstMaterial
        XCTAssertNotNil(wall)
        XCTAssertTrue(wall === sheet)
        XCTAssertEqual(wall?.lightingModel, .constant)
        XCTAssertEqual(wall?.writesToDepthBuffer, false)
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

    // MARK: Les objets

    func testTheGalleryListsTheStarsTheHologramAndTheRest() {
        XCTAssertEqual(Gallery.all.first?.id, Gallery.first)
        XCTAssertEqual(Tuning().exhibit, Gallery.first)
        XCTAssertEqual(Set(Gallery.all.map(\.id)).count, Gallery.all.count, "aucun objet en double")
        for id in ["earth", "holo", "moon", "planet", "jupiter", "mars", "trex", "diplodocus"] {
            XCTAssertTrue(Gallery.all.contains { $0.id == id }, id)
        }
        for item in Gallery.all {
            let object = Gallery.build(item.id)
            XCTAssertFalse(object.node.childNodes.isEmpty, item.id)
            XCTAssertFalse(object.still, item.id)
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

        // Devant la mire de réglage, qui ne tourne pas, le demi-cercle n'est pas montré ; il revient avec un objet.
        let ring = { engine.scenes.room.node.childNodes.first?.childNodes.last }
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
        // Ce qui se touche est sur la moitié relevée ; la scène garde les deux moitiés.
        let plan = SpatialLayoutEngine.plan(surface: surface, state: folded)
        XCTAssertEqual(plan.gate, .none)
        XCTAssertEqual(plan.controls, CGRect(x: 0, y: 0, width: 669, height: 455.5))
        XCTAssertEqual(plan.stage, CGRect(x: 0, y: 0, width: 669, height: 951))
        // Trop ouvert pour que l'objet tienne dans le coin : la scène n'est pas montrée, une consigne la remplace.
        let wide = state(160)
        XCTAssertFalse(wide.holographic)
        let asked = SpatialLayoutEngine.plan(surface: surface, state: wide)
        XCTAssertEqual(asked.gate, .fold)
        XCTAssertEqual(asked.notice, CGRect(x: 0, y: 0, width: 669, height: 455.5))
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
