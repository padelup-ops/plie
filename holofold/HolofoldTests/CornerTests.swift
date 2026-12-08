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
        // Il est posé vers le milieu de la moitié à plat, avancé de la moitié de ce qui dépasserait derrière.
        let middle = layout.floorDepth / 2
        XCTAssertEqual(usual.standDepth, middle + (Exhibit.footprint * usual.size - middle) / 2, accuracy: 1e-6)

        // Un animal plus long : la même taille ici (c'est la hauteur qui borne), placé un peu plus en avant.
        let long = layout.cornerShow(spread: 0.62, zoom: 1, advance: 0)
        XCTAssertEqual(long.size, usual.size, accuracy: 1e-6)
        XCTAssertGreaterThan(long.standDepth, usual.standDepth)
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
        key.dots = true
        room.build(key)
        XCTAssertTrue(room.dotted)
        let plan = key.layout.cornerShow(spread: Exhibit.footprint, zoom: 1, advance: 0)
        XCTAssertEqual(room.size, plan.size, accuracy: 1e-6)
        XCTAssertEqual(room.stand.simdPosition.z, plan.standDepth, accuracy: 1e-6)
        XCTAssertEqual(room.stand.simdPosition.y, 0, accuracy: 1e-7)
        XCTAssertEqual(room.stand.scale.x, plan.size, accuracy: 1e-6)
        // Les deux moitiés, les points de la moitié à plat et le demi-cercle, rien d'autre ; pas de reflet.
        XCTAssertEqual(room.node.childNodes.first?.childNodes.count, 4)
        XCTAssertEqual(room.node.childNodes.first?.childNodes[1].categoryBitMask, Room.groundCategory)
        XCTAssertEqual(room.mirrorStand.parent?.isHidden, true)

        // Grossi et plus large : la pièce suit.
        key.zoom = 1.4
        key.spread = 0.62
        room.build(key)
        let big = key.layout.cornerShow(spread: 0.62, zoom: 1.4, advance: 0)
        XCTAssertEqual(room.size, big.size, accuracy: 1e-6)
        XCTAssertEqual(room.stand.simdPosition.z, big.standDepth, accuracy: 1e-6)

        // Le même écran avec la pièce en retrait : la taille d'avant, et le reflet revient.
        key.dots = false
        room.build(key)
        XCTAssertFalse(room.dotted)
        XCTAssertEqual(room.size, key.layout.resolvedObjectSize(frame: 0.003), accuracy: 1e-6)
        XCTAssertEqual(room.mirrorStand.parent?.isHidden, false)

        // Derrière une vitre seule, il n'y a pas de coin : le réglage ne change rien.
        var window = Room.Key(layout: Layout(width: 0.07, wallHeight: 0.15, floorDepth: 0, lift: .pi / 2), depth: 0.22, frame: 0.003)
        room.build(window)
        let before = (room.size, room.stand.simdPosition)
        window.dots = true
        room.build(window)
        XCTAssertFalse(room.dotted)
        XCTAssertEqual(room.size, before.0)
        XCTAssertEqual(room.stand.simdPosition, before.1)
        XCTAssertFalse(Room.Key(layout: Layout(), depth: 0.22, frame: 0).dots)
    }

    func testTheEngineShowsTheDottedCornerByDefault() {
        let kept = FoldGeometryEngine.objectSize(panels: duo)
        let layout = corner(lift: 85, objectSize: kept)
        let engine = SpatialDepthEngine()
        engine.set(tuning: Tuning())
        engine.set(layout: layout, mount: SIMD2<Float>(0, 0.05), pad: false)
        engine.show(Gallery.build("planet"), reflection: Gallery.build("planet").asReflection())
        let frame = engine.prepare(at: 100)
        XCTAssertTrue(engine.scenes.room.dotted)
        XCTAssertEqual(engine.scenes.size, layout.cornerShow(spread: Exhibit.footprint, zoom: 1, advance: 0).size, accuracy: 1e-6)
        // Rien derrière la moitié relevée : le fond de la scène est à la charnière.
        XCTAssertEqual(frame.depths.upperBound, engine.scenes.room.stand.simdPosition.z + 0.005, accuracy: 1e-6)
        XCTAssertLessThan(frame.depths.lowerBound, 0)
        XCTAssertTrue(frame.mono.wall.projection.columns.0.x.isFinite)
        XCTAssertNotNil(frame.mono.floor)
        // La lampe que la planète porte n'éclaire pas la moitié à plat : elle reste sombre.
        var lamps = 0
        engine.scenes.room.stand.enumerateHierarchy { node, _ in
            guard let light = node.light else { return }
            lamps += 1
            XCTAssertEqual(light.categoryBitMask & Room.groundCategory, 0)
            XCTAssertNotEqual(light.categoryBitMask & 1, 0, "elle éclaire toujours le reste")
        }
        XCTAssertGreaterThan(lamps, 0)

        // Le grossissement choisi par le spectateur.
        var big = Tuning()
        big.cornerZoom = 1.5
        engine.set(tuning: big)
        _ = engine.prepare(at: 100.1)
        XCTAssertEqual(engine.scenes.size, layout.cornerShow(spread: Exhibit.footprint, zoom: 1.5, advance: 0).size, accuracy: 1e-6)

        // La pièce en retrait reste disponible, avec la taille gardée d'un écran à l'autre.
        var old = Tuning()
        old.cornerDecor = 1
        engine.set(tuning: old)
        let again = engine.prepare(at: 100.2)
        XCTAssertFalse(engine.scenes.room.dotted)
        XCTAssertEqual(engine.scenes.size, kept, accuracy: 1e-6)
        XCTAssertEqual(again.depths.upperBound, old.roomDepth * 0.4 + layout.floorDepth * 0.5, accuracy: 1e-5)
    }

    // MARK: La rotation

    func testTheFingerHoldsTheRotation() {
        var held = Tuning()
        held.autoSpin = false
        let engine = SpatialDepthEngine()
        engine.set(tuning: held)
        engine.set(layout: corner(lift: 85), mount: SIMD2<Float>(0, 0.05), pad: false)
        engine.show(Gallery.build("planet"), reflection: Gallery.build("planet").asReflection())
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
        let usual = SpatialLayoutEngine.plan(surface: surface, state: folded, wantsPanel: false, side: 0)
        XCTAssertEqual(usual.controls.minY, 495.5, accuracy: 0.01)
        // Avec le demi-cercle, ce qui se touche passe sur la moitié relevée ; la scène garde les deux moitiés.
        let dial = SpatialLayoutEngine.plan(surface: surface, state: folded, wantsPanel: false, side: 0, dial: true)
        XCTAssertEqual(dial.controls, CGRect(x: 0, y: 0, width: 669, height: 455.5))
        XCTAssertEqual(dial.stage, usual.stage)
        XCTAssertEqual(dial.kind, .overlay)
        // Le panneau du studio montré : rien ne change (la scène n'est plus dans le coin).
        XCTAssertEqual(SpatialLayoutEngine.plan(surface: surface, state: folded, wantsPanel: true, side: 0, dial: true),
                       SpatialLayoutEngine.plan(surface: surface, state: folded, wantsPanel: true, side: 0))
        // Trop ouvert pour que l'objet tienne dans le coin : les commandes restent sur la moitié posée.
        let wide = state(160)
        XCTAssertFalse(wide.holographic)
        XCTAssertEqual(SpatialLayoutEngine.plan(surface: surface, state: wide, wantsPanel: false, side: 0, dial: true).controls.minY,
                       495.5, accuracy: 0.01)
    }

    func testCornerSettingsHaveDefaultsAndAreKept() throws {
        let old = Data(#"{"exhibit":"rocket","welcomed":true}"#.utf8)
        let before = try JSONDecoder().decode(Tuning.self, from: old)
        XCTAssertEqual(before.cornerDecor, 0)
        XCTAssertEqual(before.cornerZoom, 1)
        XCTAssertTrue(before.autoSpin)
        var mine = Tuning()
        mine.cornerDecor = 1
        mine.cornerZoom = 1.4
        mine.autoSpin = false
        let again = try JSONDecoder().decode(Tuning.self, from: JSONEncoder().encode(mine))
        XCTAssertEqual(again, mine)
    }
}
