import XCTest
import AVFoundation
import SceneKit
import UIKit
import simd
@testable import Holofold

/// L'appareil pliable : où passe le pli, quel écran est en service, où vont la scène et les commandes, ce qui est
/// refait quand l'appareil s'ouvre, se plie ou se ferme. Tout se vérifie sans appareil : les valeurs que le système
/// donnerait (charnière, fenêtre, zones réservées, caméras) sont écrites à la main.
final class FoldTests: XCTestCase {
    private let duo = FoldableCatalog.panels(machine: "iPhone19,4")
    private let innerPortrait = CGSize(width: 669, height: 951)
    private let innerLandscape = CGSize(width: 951, height: 669)
    private let outerPortrait = CGSize(width: 466, height: 678)
    /// La zone de séparation telle que le système la donnerait : une bande de 40 points au milieu.
    private let bandPortrait = CGRect(x: 0, y: 455.5, width: 669, height: 40)
    private let bandLandscape = CGRect(x: 455.5, y: 0, width: 40, height: 669)

    private func hinge(_ degrees: Double) -> HingeReading { FoldableDeviceManager.reading(degrees: degrees) }

    private func surface(_ size: CGSize, division: CGRect? = nil, active: Bool = true, margins: UIEdgeInsets = .zero,
                         safe: UIEdgeInsets = .zero, occlusions: [CGRect] = []) -> FoldSurface {
        var s = FoldSurface()
        s.size = size
        s.safeArea = safe
        s.division = division.map { ReservedZone(frame: $0, margins: margins, active: active) }
        s.occlusions = occlusions.map { ReservedZone(frame: $0) }
        return s
    }

    private func state(_ degrees: Double?, _ s: FoldSurface) -> FoldState {
        FoldGeometryEngine.state(hinge: degrees.map { hinge($0) } ?? .none, surface: s, panels: duo)
    }

    private var laptop: FoldSurface { surface(innerPortrait, division: bandPortrait) }
    private var book: FoldSurface { surface(innerLandscape, division: bandLandscape) }

    // MARK: Le pli

    /// Le pli est lu dans la zone de séparation du système : sa place, son sens, et la bande à laisser libre.
    func testFoldLineComesFromTheDivisionRegion() {
        let margins = UIEdgeInsets(top: 12, left: 0, bottom: 12, right: 0)
        let across = FoldGeometryEngine.foldLine(surface: surface(innerPortrait, division: bandPortrait, margins: margins), hinge: hinge(95))
        XCTAssertEqual(across?.axis, .horizontal)
        XCTAssertEqual(across?.position ?? 0, 475.5, accuracy: 0.001)
        XCTAssertEqual(across?.band, 455.5...495.5)
        XCTAssertEqual(across?.measured, true)
        XCTAssertEqual(across?.active, true)

        let along = FoldGeometryEngine.foldLine(surface: book, hinge: hinge(95))
        XCTAssertEqual(along?.axis, .vertical)
        XCTAssertEqual(along?.position ?? 0, 475.5, accuracy: 0.001)
        XCTAssertEqual(along?.band, 455.5...495.5)

        // Appareil à plat : la zone existe encore, mais elle ne sépare plus rien.
        let flat = FoldGeometryEngine.foldLine(surface: surface(innerPortrait, division: bandPortrait, active: false), hinge: hinge(180))
        XCTAssertEqual(flat?.active, false)
        XCTAssertEqual(flat?.measured, true)
    }

    /// Sans zone de séparation, le pli est supposé au milieu, et c'est dit : jamais présenté comme une mesure.
    func testFoldLineIsFlaggedWhenAssumed() {
        let tall = FoldGeometryEngine.foldLine(surface: surface(innerPortrait), hinge: hinge(95))
        XCTAssertEqual(tall?.axis, .horizontal)
        XCTAssertEqual(tall?.position ?? 0, 475.5, accuracy: 0.001)
        XCTAssertEqual(tall?.measured, false)
        XCTAssertEqual(tall?.active, true)
        let wide = FoldGeometryEngine.foldLine(surface: surface(innerLandscape), hinge: hinge(95))
        XCTAssertEqual(wide?.axis, .vertical)
        XCTAssertEqual(wide?.measured, false)
        XCTAssertEqual(FoldGeometryEngine.foldLine(surface: surface(innerPortrait), hinge: hinge(180))?.active, false)
        // Pas de charnière, ou appareil fermé : pas de pli à l'écran.
        XCTAssertNil(FoldGeometryEngine.foldLine(surface: surface(innerPortrait), hinge: .none))
        XCTAssertNil(FoldGeometryEngine.foldLine(surface: surface(outerPortrait), hinge: hinge(0)))
    }

    /// Dans une fenêtre qui n'occupe pas toute la dalle, rien ne dit où passe le pli : il n'est pas supposé.
    func testFoldIsNotAssumedInAPartialWindow() {
        let part = CGSize(width: 500, height: 700)
        let partial = state(95, surface(part))
        XCTAssertEqual(partial.role, .inner)
        XCTAssertNil(partial.fold)
        XCTAssertEqual(partial.posture, .open)
        XCTAssertFalse(partial.holographic)
        // La zone de séparation du système, elle, vaut dans n'importe quelle fenêtre.
        let told = state(95, surface(part, division: CGRect(x: 0, y: 300, width: 500, height: 40)))
        XCTAssertEqual(told.fold?.measured, true)
        XCTAssertEqual(told.posture, .laptop)
        // Fenêtre de la taille de la dalle intérieure : le pli est supposé au milieu, et c'est dit.
        let whole = state(95, surface(innerPortrait))
        XCTAssertEqual(whole.fold?.measured, false)
        XCTAssertEqual(whole.posture, .laptop)
        // Appareil dont les dalles ne sont pas connues (ou charnière imposée pour un essai) : même supposition.
        let unknown = FoldGeometryEngine.state(hinge: hinge(95), surface: surface(part), panels: [])
        XCTAssertEqual(unknown.fold?.measured, false)
    }

    /// Un écran qui s'allume à peine peut annoncer une cadence très basse pendant un instant : elle n'est pas retenue.
    func testScreenRateBelowThirtyIsNotTrusted() {
        XCTAssertEqual(DeviceCapabilityManager.screenRate(told: 1), 60)
        XCTAssertEqual(DeviceCapabilityManager.screenRate(told: 0), 60)
        XCTAssertEqual(DeviceCapabilityManager.screenRate(told: 30), 30)
        XCTAssertEqual(DeviceCapabilityManager.screenRate(told: 60), 60)
        XCTAssertEqual(DeviceCapabilityManager.screenRate(told: 120), 120)
        // Elle ne devient jamais la cadence demandée, quel que soit l'état de l'appareil.
        let rate = DeviceCapabilityManager.frameRate(maximum: DeviceCapabilityManager.screenRate(told: 1), thermal: .nominal,
                                                     lowPower: false, asleep: false)
        XCTAssertEqual(rate, 60)
    }

    // MARK: L'écran et la posture

    func testDisplayRoleComesFromTheWindowAndTheHinge() {
        XCTAssertEqual(FoldGeometryEngine.role(hinge: .none, size: innerPortrait, panels: duo), .single)
        XCTAssertEqual(FoldGeometryEngine.role(hinge: hinge(180), size: innerPortrait, panels: duo), .inner)
        XCTAssertEqual(FoldGeometryEngine.role(hinge: hinge(95), size: innerLandscape, panels: duo), .inner)
        XCTAssertEqual(FoldGeometryEngine.role(hinge: hinge(0), size: outerPortrait, panels: duo), .outer)
        // La taille de la fenêtre l'emporte : une fenêtre de la taille de l'écran extérieur est sur l'écran extérieur.
        XCTAssertEqual(FoldGeometryEngine.role(hinge: hinge(180), size: outerPortrait, panels: duo), .outer)
        // Taille inconnue : un appareil fermé ne montre que son écran extérieur.
        let odd = CGSize(width: 500, height: 700)
        XCTAssertEqual(FoldGeometryEngine.role(hinge: hinge(0), size: odd, panels: duo), .outer)
        XCTAssertEqual(FoldGeometryEngine.role(hinge: hinge(120), size: odd, panels: duo), .inner)
        XCTAssertEqual(FoldGeometryEngine.role(hinge: hinge(120), size: odd, panels: []), .inner)
    }

    func testPostures() {
        let none = state(nil, surface(innerPortrait))
        XCTAssertEqual(none.role, .single)
        XCTAssertEqual(none.posture, .single)
        XCTAssertNil(none.fold)

        let closed = state(0, surface(outerPortrait))
        XCTAssertEqual(closed.role, .outer)
        XCTAssertEqual(closed.posture, .closed)
        XCTAssertNil(closed.fold)
        XCTAssertFalse(closed.holographic)

        let open = state(180, surface(innerPortrait, division: bandPortrait, active: false))
        XCTAssertEqual(open.role, .inner)
        XCTAssertEqual(open.posture, .open)
        XCTAssertNotNil(open.fold)
        XCTAssertFalse(open.holographic)

        let standing = state(95, laptop)
        XCTAssertEqual(standing.posture, .laptop)
        XCTAssertTrue(standing.holographic)

        // Trop fermé ou trop ouvert pour tenir debout : toujours plié, mais plus de coin.
        XCTAssertEqual(state(30, laptop).posture, .laptop)
        XCTAssertFalse(state(30, laptop).holographic)
        XCTAssertFalse(state(160, laptop).holographic)

        let pages = state(95, book)
        XCTAssertEqual(pages.posture, .book)
        XCTAssertFalse(pages.holographic)
    }

    func testOccludedSideFollowsTheReservedRegion() {
        let top = surface(innerPortrait, division: bandPortrait, occlusions: [CGRect(x: 300, y: 10, width: 60, height: 20)])
        XCTAssertEqual(state(95, top).occludedSide, -1)
        let bottom = surface(innerPortrait, division: bandPortrait, occlusions: [CGRect(x: 300, y: 900, width: 60, height: 20)])
        XCTAssertEqual(state(95, bottom).occludedSide, 1)
        XCTAssertEqual(state(95, laptop).occludedSide, 0)
        let right = surface(innerLandscape, division: bandLandscape, occlusions: [CGRect(x: 900, y: 300, width: 20, height: 60)])
        XCTAssertEqual(state(95, right).occludedSide, 1)
    }

    // MARK: Le gestionnaire

    /// L'état ne change que par paliers : un degré de plus ou de moins ne redessine pas l'interface.
    func testManagerReportsOnlyDiscreteChanges() {
        let manager = FoldableDeviceManager(machine: "iPhone19,4")
        var states = 0, angles = 0
        manager.onState = { _ in states += 1 }
        manager.onAngle = { angles += 1 }
        XCTAssertEqual(manager.panels.count, 2)
        XCTAssertNil(manager.angle)

        manager.update(surface: laptop)
        XCTAssertEqual(states, 0)  // pas encore de charnière : rien ne change
        manager.update(hinge: hinge(95))
        XCTAssertEqual(states, 1)
        XCTAssertEqual(manager.state.posture, .laptop)
        XCTAssertTrue(manager.state.holographic)
        XCTAssertEqual(manager.angle ?? 0, 95, accuracy: 0.001)

        manager.update(hinge: hinge(96))
        manager.update(hinge: hinge(99))
        manager.update(hinge: hinge(99))  // la même valeur : rien du tout
        XCTAssertEqual(states, 1)
        XCTAssertEqual(angles, 2)

        manager.update(hinge: hinge(180))
        XCTAssertEqual(states, 2)
        XCTAssertEqual(manager.state.posture, .open)

        manager.update(surface: surface(outerPortrait))
        manager.update(hinge: hinge(0))
        XCTAssertEqual(manager.state.role, .outer)
        XCTAssertEqual(manager.state.posture, .closed)
    }

    /// Autour de l'angle limite, l'objet ne clignote pas entre le coin et la fenêtre.
    func testHolographicStateDoesNotFlicker() {
        let manager = FoldableDeviceManager(machine: "iPhone19,4")
        manager.update(surface: laptop)
        manager.update(hinge: hinge(95))
        XCTAssertTrue(manager.state.holographic)
        manager.update(hinge: hinge(152))
        XCTAssertTrue(manager.state.holographic, "encore dans la marge de cinq degrés")
        manager.update(hinge: hinge(156))
        XCTAssertFalse(manager.state.holographic)
        manager.update(hinge: hinge(152))
        XCTAssertFalse(manager.state.holographic, "il faut repasser sous la limite pour y revenir")
        manager.update(hinge: hinge(149))
        XCTAssertTrue(manager.state.holographic)
        manager.update(hinge: hinge(37))
        XCTAssertTrue(manager.state.holographic)
        manager.update(hinge: hinge(33))
        XCTAssertFalse(manager.state.holographic)
    }

    /// Une charnière imposée (captures, essais) remplace celle du système, puis lui rend la main.
    func testForcedHingeOverridesTheMeasuredOne() {
        let manager = FoldableDeviceManager(machine: "iPhone19,4")
        manager.update(surface: laptop)
        manager.update(hinge: hinge(180))
        manager.force(degrees: 95)
        XCTAssertEqual(manager.state.posture, .laptop)
        manager.update(hinge: hinge(170))
        XCTAssertEqual(manager.angle ?? 0, 95, accuracy: 0.001)
        manager.force(degrees: nil)
        XCTAssertEqual(manager.angle ?? 0, 170, accuracy: 0.001)
    }

    // MARK: La scène et le pli

    func testStageAcrossTheFoldOrBesideIt() {
        let size = innerPortrait
        let standing = state(95, laptop)
        let full = FoldGeometryEngine.stage(frame: CGRect(origin: .zero, size: size), in: size, state: standing)
        XCTAssertEqual(full.split ?? 0, 0.5, accuracy: 0.0001)
        XCTAssertNil(full.edge)

        // La scène sur la moitié relevée seulement : le pli longe son bord du bas.
        let wall = FoldGeometryEngine.stage(frame: CGRect(x: 0, y: 0, width: 669, height: 475.5), in: size, state: standing)
        XCTAssertNil(wall.split)
        XCTAssertEqual(wall.edge, .bottom)
        XCTAssertEqual(wall.adjacent, 475.5, accuracy: 0.001)

        // Plié mais pas debout : la scène reste une fenêtre plate, on ne dessine pas de coin.
        let lying = FoldGeometryEngine.stage(frame: CGRect(origin: .zero, size: size), in: size, state: state(160, laptop))
        XCTAssertEqual(lying, StageFold())

        let pages = state(95, book)
        let left = FoldGeometryEngine.stage(frame: CGRect(x: 0, y: 0, width: 475.5, height: 669), in: innerLandscape, state: pages)
        XCTAssertEqual(left.edge, .right)
        XCTAssertEqual(left.adjacent, 475.5, accuracy: 0.001)
        let right = FoldGeometryEngine.stage(frame: CGRect(x: 475.5, y: 0, width: 475.5, height: 669), in: innerLandscape, state: pages)
        XCTAssertEqual(right.edge, .left)
        XCTAssertEqual(right.adjacent, 475.5, accuracy: 0.001)

        // À plat, ou sur l'écran extérieur : le pli ne fait rien à la scène.
        let open = state(180, surface(innerPortrait, division: bandPortrait, active: false))
        XCTAssertEqual(FoldGeometryEngine.stage(frame: CGRect(origin: .zero, size: size), in: size, state: open), StageFold())
        let closed = state(0, surface(outerPortrait))
        XCTAssertEqual(FoldGeometryEngine.stage(frame: CGRect(origin: .zero, size: outerPortrait), in: outerPortrait, state: closed), StageFold())
    }

    func testProjectionLayoutFollowsTheFold() {
        var g = ScreenGeometry()
        g.size = SIMD2<Float>(0.1108, 0.1575)
        let corner = FoldGeometryEngine.layout(g, stage: StageFold(split: 0.5, edge: nil, adjacent: 0), hinge: 95, hingeTrim: 0,
                                               halved: false, objectSize: 0.05)
        XCTAssertTrue(corner.corner)
        XCTAssertEqual(corner.width, 0.1108, accuracy: 1e-6)
        XCTAssertEqual(corner.wallHeight, 0.07875, accuracy: 1e-6)
        XCTAssertEqual(corner.floorDepth, 0.07875, accuracy: 1e-6)
        XCTAssertEqual(corner.lift, 85 * .pi / 180, accuracy: 1e-5)
        XCTAssertEqual(corner.objectSize, 0.05)
        // La correction du spectateur s'ajoute à l'angle ; au-delà de 150°, l'angle est borné.
        let trimmed = FoldGeometryEngine.layout(g, stage: StageFold(split: 0.5, edge: nil, adjacent: 0), hinge: 95, hingeTrim: 5,
                                                halved: false, objectSize: 0)
        XCTAssertEqual(trimmed.lift, 80 * .pi / 180, accuracy: 1e-5)
        XCTAssertEqual(FoldGeometryEngine.opening(hinge: 170, trim: 0), 150)
        XCTAssertEqual(FoldGeometryEngine.opening(hinge: 20, trim: 0), 50)

        // Le pli n'est pas au milieu : le mur et le sol n'ont pas la même taille.
        let uneven = FoldGeometryEngine.layout(g, stage: StageFold(split: 0.4, edge: nil, adjacent: 0), hinge: 90, hingeTrim: 0,
                                               halved: false, objectSize: 0)
        XCTAssertEqual(uneven.wallHeight, 0.063, accuracy: 1e-6)
        XCTAssertEqual(uneven.floorDepth, 0.0945, accuracy: 1e-6)

        let window = FoldGeometryEngine.layout(g, stage: StageFold(), hinge: 180, hingeTrim: 0, halved: false, objectSize: 0)
        XCTAssertFalse(window.corner)
        XCTAssertEqual(window.width, 0.1108, accuracy: 1e-6)
        XCTAssertEqual(window.wallHeight, 0.1575, accuracy: 1e-6)
        let halved = FoldGeometryEngine.layout(g, stage: StageFold(), hinge: nil, hingeTrim: 0, halved: true, objectSize: 0)
        XCTAssertEqual(halved.width, 0.0554, accuracy: 1e-6)
    }

    // MARK: Le découpage du rendu

    func testViewportsMeetExactlyOnTheFold() {
        let whole = FoldAwareRenderer.viewports(size: innerPortrait, split: nil)
        XCTAssertEqual(whole.upper, CGRect(origin: .zero, size: innerPortrait))
        XCTAssertNil(whole.lower)

        let points = FoldAwareRenderer.viewports(size: innerPortrait, split: 0.5)
        XCTAssertEqual(points.upper, CGRect(x: 0, y: 0, width: 669, height: 476))
        XCTAssertEqual(points.lower, CGRect(x: 0, y: 476, width: 669, height: 475))

        // En points d'image : la même fraction, une limite entière, ni trou ni recouvrement.
        let pixels = FoldAwareRenderer.viewports(size: CGSize(width: 2007, height: 2853), split: 0.5)
        XCTAssertEqual(pixels.upper.height, 1427)
        XCTAssertEqual(pixels.upper.maxY, pixels.lower?.minY)
        XCTAssertEqual(pixels.upper.height + (pixels.lower?.height ?? 0), 2853)

        let uneven = FoldAwareRenderer.viewports(size: CGSize(width: 100, height: 1000), split: 0.4)
        XCTAssertEqual(uneven.upper.height, 400)
        XCTAssertEqual(uneven.lower?.height, 600)

        // Des fractions hors bornes ne donnent jamais une zone vide.
        XCTAssertEqual(FoldAwareRenderer.viewports(size: CGSize(width: 10, height: 100), split: 0).upper.height, 1)
        XCTAssertEqual(FoldAwareRenderer.viewports(size: CGSize(width: 10, height: 100), split: 2).lower?.height, 1)
        XCTAssertNil(FoldAwareRenderer.viewports(size: CGSize(width: 10, height: 1), split: 0.5).lower)
        // SceneKit ne laisse que trois rendus en attente par moteur : on reste en dessous.
        XCTAssertLessThan(FoldAwareRenderer.rendersPerBuffer, 3)
    }

    // MARK: La mise en page

    private func plan(_ s: FoldSurface, _ degrees: Double?, panel: Bool, side: Int = 0) -> SpatialPlan {
        SpatialLayoutEngine.plan(surface: s, state: state(degrees, s), wantsPanel: panel, side: side)
    }

    /// Fermé, ou sans charnière : la scène en plein écran, les commandes par-dessus, dans les marges du système.
    func testCompactPlanOnTheOuterDisplay() {
        let safe = UIEdgeInsets(top: 50, left: 0, bottom: 30, right: 0)
        for (s, degrees) in [(surface(outerPortrait, safe: safe), Double?(0)), (surface(outerPortrait, safe: safe), nil)] {
            let p = plan(s, degrees, panel: true)
            XCTAssertEqual(p.kind, .overlay)
            XCTAssertEqual(p.stage, CGRect(origin: .zero, size: outerPortrait))
            XCTAssertNil(p.panel)
            XCTAssertFalse(p.panelAvailable)
            XCTAssertEqual(p.controls, CGRect(x: 0, y: 50, width: 466, height: 598))
            XCTAssertNil(p.band)
        }
    }

    func testOpenPlanPutsThePanelBesideTheStage() {
        let flatWide = surface(innerLandscape, division: bandLandscape, active: false, safe: UIEdgeInsets(top: 0, left: 0, bottom: 21, right: 0))
        let wide = plan(flatWide, 180, panel: true)
        XCTAssertEqual(wide.kind, .side)
        XCTAssertFalse(wide.panelBelow)
        XCTAssertEqual(wide.stage.width, 951 - 342.36, accuracy: 0.01)
        XCTAssertEqual(wide.stage.height, 669)
        XCTAssertEqual(wide.panel?.minX ?? 0, wide.stage.maxX, accuracy: 0.001)
        XCTAssertEqual(wide.panel?.width ?? 0, 342.36, accuracy: 0.01)
        XCTAssertEqual(wide.panel?.maxY ?? 0, 648, accuracy: 0.001, "le panneau reste hors de la marge du bas")
        XCTAssertTrue(wide.panelAvailable)

        // Panneau caché : la scène reprend tout l'écran, et le panneau reste proposé.
        let hidden = plan(flatWide, 180, panel: false)
        XCTAssertEqual(hidden.kind, .overlay)
        XCTAssertEqual(hidden.stage, CGRect(origin: .zero, size: innerLandscape))
        XCTAssertNil(hidden.panel)
        XCTAssertTrue(hidden.panelAvailable)

        let tall = plan(surface(innerPortrait, division: bandPortrait, active: false), 180, panel: true)
        XCTAssertEqual(tall.kind, .side)
        XCTAssertTrue(tall.panelBelow)
        XCTAssertEqual(tall.stage.height, 951 - 342.36, accuracy: 0.01)
        XCTAssertEqual(tall.panel?.minY ?? 0, tall.stage.maxY, accuracy: 0.001)
        XCTAssertEqual(SpatialLayoutEngine.panelExtent(along: 600), 280)
        XCTAssertEqual(SpatialLayoutEngine.panelExtent(along: 2000), 380)
    }

    func testHalfFoldedPlanSeparatesStageAndControls() {
        // Pli horizontal, panneau montré : la scène en haut, les commandes en bas, rien dans la bande.
        let split = plan(laptop, 95, panel: true)
        XCTAssertEqual(split.kind, .side)
        XCTAssertEqual(split.stage, CGRect(x: 0, y: 0, width: 669, height: 475.5))
        XCTAssertEqual(split.panel, CGRect(x: 0, y: 495.5, width: 669, height: 455.5))
        XCTAssertEqual(split.band, bandPortrait)
        XCTAssertEqual(split.controls, CGRect(x: 0, y: 0, width: 669, height: 455.5))
        XCTAssertTrue(split.panelBelow)

        // Panneau caché : l'objet dans le coin, à cheval sur le pli ; ce qui se touche reste sous la bande.
        let corner = plan(laptop, 95, panel: false)
        XCTAssertEqual(corner.kind, .overlay)
        XCTAssertEqual(corner.stage, CGRect(origin: .zero, size: innerPortrait))
        XCTAssertEqual(corner.controls, CGRect(x: 0, y: 495.5, width: 669, height: 455.5))
        XCTAssertTrue(corner.panelAvailable)

        // Pli vertical : la scène d'un côté, les commandes de l'autre.
        let pages = plan(book, 95, panel: true)
        XCTAssertEqual(pages.kind, .side)
        XCTAssertEqual(pages.stage, CGRect(x: 0, y: 0, width: 475.5, height: 669))
        XCTAssertEqual(pages.panel, CGRect(x: 495.5, y: 0, width: 455.5, height: 669))
        XCTAssertEqual(pages.controls, CGRect(x: 0, y: 0, width: 455.5, height: 669))
        let flipped = plan(book, 95, panel: true, side: 2)
        XCTAssertEqual(flipped.stage, CGRect(x: 475.5, y: 0, width: 475.5, height: 669))
        XCTAssertEqual(flipped.panel, CGRect(x: 0, y: 0, width: 455.5, height: 669))
        // Le système signale un élément masquant à droite (souvent l'objectif) : la scène va de ce côté.
        let lens = surface(innerLandscape, division: bandLandscape, occlusions: [CGRect(x: 900, y: 300, width: 20, height: 60)])
        XCTAssertEqual(plan(lens, 95, panel: true).stage.minX, 475.5)
        XCTAssertEqual(plan(lens, 95, panel: true, side: 1).stage.minX, 0)
        let free = plan(book, 95, panel: false)
        XCTAssertEqual(free.kind, .overlay)
        XCTAssertEqual(free.controls, CGRect(x: 495.5, y: 0, width: 455.5, height: 669))
    }

    /// Dans toutes les configurations : rien de ce qui se touche n'est sur le pli, et rien ne sort de la fenêtre.
    func testNothingInteractiveEverSitsOnTheFold() {
        let safe = UIEdgeInsets(top: 24, left: 8, bottom: 21, right: 8)
        let cases: [(FoldSurface, Double?)] = [
            (surface(outerPortrait, safe: safe), 0),
            (surface(innerPortrait, division: bandPortrait, active: false, safe: safe), 180),
            (surface(innerLandscape, division: bandLandscape, active: false, safe: safe), 180),
            (surface(innerPortrait, division: bandPortrait, safe: safe), 95),
            (surface(innerPortrait, division: bandPortrait, safe: safe), 160),
            (surface(innerLandscape, division: bandLandscape, safe: safe), 95),
            (surface(innerPortrait, safe: safe), 95),
            (surface(innerLandscape, safe: safe), 95),
            // Un pli très excentré : il ne reste presque rien d'un côté.
            (surface(innerPortrait, division: CGRect(x: 0, y: 850, width: 669, height: 40), safe: safe), 95),
            (surface(innerLandscape, division: CGRect(x: 60, y: 0, width: 40, height: 669), safe: safe), 95),
            (surface(innerPortrait, safe: safe), nil),
        ]
        for (index, (s, degrees)) in cases.enumerated() {
            let window = CGRect(origin: .zero, size: s.size)
            for wants in [true, false] {
                for side in 0...2 {
                    let p = plan(s, degrees, panel: wants, side: side)
                    let label = "cas \(index), panneau \(wants), côté \(side)"
                    XCTAssertTrue(window.contains(p.stage), label)
                    XCTAssertTrue(window.insetBy(dx: -0.01, dy: -0.01).contains(p.controls), label)
                    XCTAssertGreaterThan(p.controls.width, 100, label)
                    XCTAssertGreaterThan(p.controls.height, 100, label)
                    if let panel = p.panel {
                        XCTAssertEqual(p.kind, .side, label)
                        XCTAssertTrue(window.insetBy(dx: -0.01, dy: -0.01).contains(panel), label)
                        XCTAssertGreaterThanOrEqual(min(panel.width, panel.height), SpatialLayoutEngine.smallestPanel, label)
                        let shared = panel.intersection(p.stage)
                        XCTAssertTrue(shared.isNull || shared.width < 0.01 || shared.height < 0.01, label)
                    } else {
                        XCTAssertEqual(p.kind, .overlay, label)
                    }
                    guard let band = p.band, state(degrees, s).fold?.active == true else { continue }
                    // La bande est une zone d'épaisseur non nulle quand le système la donne.
                    let core = band.insetBy(dx: band.width > band.height ? 0 : 0.01, dy: band.width > band.height ? 0.01 : 0)
                    if core.width > 0, core.height > 0 {
                        XCTAssertFalse(p.controls.intersects(core), label)
                        if let panel = p.panel { XCTAssertFalse(panel.intersects(core), label) }
                    }
                }
            }
        }
    }

    // MARK: De quel côté du pli est l'objectif

    /// Le système d'abord, puis ce qui a été relevé sur un appareil réel, puis le réglage du spectateur.
    func testLensSideComesFromTheSystemThenTheDeviceThenTheSetting() {
        let corner = StageFold(split: 0.5, edge: nil, adjacent: 0)
        func lens(_ state: FoldState, _ stage: StageFold, observed: Int, automatic: Bool = true,
                  onWall: Bool = false, across: Bool = false) -> LensPlacement {
            FoldGeometryEngine.lens(state: state, stage: stage, observed: observed, automatic: automatic,
                                    manualOnWall: onWall, manualAcross: across)
        }
        // 1. Le système signale le boîtier dans la moitié du haut : l'objectif est sur la moitié relevée, quoi
        // que dise le relevé.
        let housing = CGRect(x: 20, y: 230, width: 40, height: 62)
        let top = state(95, surface(innerPortrait, division: bandPortrait, occlusions: [housing]))
        XCTAssertEqual(lens(top, corner, observed: 1), LensPlacement(side: -1, onWall: true, across: false, basis: .system))
        // 2. Il ne signale rien : la place relevée sur ce modèle.
        let plain = state(95, laptop)
        XCTAssertEqual(lens(plain, corner, observed: -1), LensPlacement(side: -1, onWall: true, across: false, basis: .device))
        XCTAssertEqual(lens(plain, corner, observed: 1, onWall: true), LensPlacement(side: 1, onWall: false, across: false, basis: .device))
        // 3. Rien de connu, ou le spectateur a repris la main : son réglage.
        XCTAssertEqual(lens(plain, corner, observed: 0, onWall: true), LensPlacement(side: 0, onWall: true, across: false, basis: .manual))
        XCTAssertEqual(lens(top, corner, observed: -1, automatic: false, across: true),
                       LensPlacement(side: 0, onWall: false, across: true, basis: .manual))

        // Plié comme un livre : l'objectif est « sur l'autre moitié » quand il n'est pas du côté de la scène.
        let pages = state(95, book)
        let sceneLeft = StageFold(split: nil, edge: .right, adjacent: 475.5)
        let sceneRight = StageFold(split: nil, edge: .left, adjacent: 475.5)
        XCTAssertTrue(lens(pages, sceneLeft, observed: 1).across)
        XCTAssertFalse(lens(pages, sceneLeft, observed: -1).across)
        XCTAssertTrue(lens(pages, sceneRight, observed: -1).across)
        XCTAssertFalse(lens(pages, sceneRight, observed: 1).across)

        // Et le relais suit : scène sur la moitié relevée, panneau sur l'autre, l'objectif relevé en haut ne passe
        // plus par la moitié du bas.
        let wall = StageFold(split: nil, edge: .bottom, adjacent: 475.5)
        let placed = lens(plain, wall, observed: -1)
        XCTAssertNil(FoldGeometryEngine.relay(stage: wall, hinge: 114, hingeTrim: 0, pointsPerMeter: 6000,
                                              cameraOnWall: placed.onWall, cameraAcross: placed.across))
    }

    /// La place relevée sur un iPhone Duo réel : en portrait, dans la moitié du haut ; elle tourne avec l'interface.
    func testObservedLensOfTheDuoIsOnTheTopHalfInPortrait() {
        let lens = FoldableCatalog.innerLens(machine: "iPhone19,4")
        XCTAssertNotNil(lens)
        XCTAssertNil(FoldableCatalog.innerLens(machine: "iPhone16,1"))
        let across = state(95, laptop).fold
        XCTAssertEqual(FoldGeometryEngine.observedSide(lens: lens, fold: across, size: innerPortrait, orientation: .portrait), -1)
        XCTAssertEqual(FoldGeometryEngine.observedSide(lens: lens, fold: across, size: innerPortrait, orientation: .portraitUpsideDown), 1)
        // Tourné d'un quart de tour, le haut de l'appareil passe à droite ou à gauche, et l'objectif avec lui.
        let along = state(95, book).fold
        XCTAssertEqual(FoldGeometryEngine.observedSide(lens: lens, fold: along, size: innerLandscape, orientation: .landscapeLeft), 1)
        XCTAssertEqual(FoldGeometryEngine.observedSide(lens: lens, fold: along, size: innerLandscape, orientation: .landscapeRight), -1)
        // Sans relevé ou sans pli, on ne sait pas.
        XCTAssertEqual(FoldGeometryEngine.observedSide(lens: nil, fold: across, size: innerPortrait, orientation: .portrait), 0)
        XCTAssertEqual(FoldGeometryEngine.observedSide(lens: lens, fold: nil, size: innerPortrait, orientation: .portrait), 0)
        // Un coin de la fenêtre tourne comme elle.
        let origin = CGPoint(x: 0, y: 0)
        XCTAssertEqual(FoldGeometryEngine.turned(origin, to: .portrait), origin)
        XCTAssertEqual(FoldGeometryEngine.turned(origin, to: .landscapeLeft), CGPoint(x: 1, y: 0))
        XCTAssertEqual(FoldGeometryEngine.turned(origin, to: .landscapeRight), CGPoint(x: 0, y: 1))
        XCTAssertEqual(FoldGeometryEngine.turned(origin, to: .portraitUpsideDown), CGPoint(x: 1, y: 1))
    }

    /// La place relevée de l'objectif, ramenée au centre de la vue qui montre la scène : à gauche du milieu, un peu
    /// au-dessus du centre de l'écran ouvert, presque au milieu de la moitié du haut.
    func testObservedLensGivesTheMountRelativeToTheStage() {
        guard let lens = FoldableCatalog.innerLens(machine: "iPhone19,4") else { return XCTFail("pas de relevé") }
        let window = CGSize(width: 669, height: 951)
        // 669 points pour 110,8 mm de large.
        let perMeter = Float(669 / 0.1108)
        let whole = FoldGeometryEngine.observedMount(lens: lens, window: window, frame: CGRect(origin: .zero, size: window),
                                                     orientation: .portrait, pointsPerMeter: perMeter)
        XCTAssertEqual(whole?.x ?? 0, -0.0483, accuracy: 0.001)
        XCTAssertEqual(whole?.y ?? 0, 0.0354, accuracy: 0.001)
        let half = FoldGeometryEngine.observedMount(lens: lens, window: window, frame: CGRect(x: 0, y: 0, width: 669, height: 475.5),
                                                    orientation: .portrait, pointsPerMeter: perMeter)
        XCTAssertEqual(half?.x ?? 0, -0.0483, accuracy: 0.001)
        XCTAssertEqual(half?.y ?? 0, -0.0039, accuracy: 0.001)
        // Tête en bas, l'objectif passe de l'autre côté du centre.
        let turned = FoldGeometryEngine.observedMount(lens: lens, window: window, frame: CGRect(origin: .zero, size: window),
                                                      orientation: .portraitUpsideDown, pointsPerMeter: perMeter)
        XCTAssertEqual(turned?.x ?? 0, 0.0483, accuracy: 0.001)
        XCTAssertEqual(turned?.y ?? 0, -0.0354, accuracy: 0.001)
        XCTAssertNil(FoldGeometryEngine.observedMount(lens: lens, window: .zero, frame: .zero, orientation: .portrait, pointsPerMeter: perMeter))
    }

    /// La place automatique de la caméra est un réglage propre à chaque écran, vrai tant qu'on n'y touche pas.
    func testAutomaticCameraPositionIsOnByDefaultAndKeptPerDisplay() {
        XCTAssertTrue(Tuning().cameraAuto)
        XCTAssertTrue(DisplayCalibration().cameraAuto)
        var tuning = Tuning()
        tuning.cameraAuto = false
        let kept = MultiDisplayCalibrationEngine.working(tuning)
        XCTAssertFalse(kept.cameraAuto)
        var other = Tuning()
        MultiDisplayCalibrationEngine.load(kept, into: &other)
        XCTAssertFalse(other.cameraAuto)
    }

    // MARK: La caméra sur l'autre moitié

    func testRelayOnlyWhenTheCameraIsOnTheOtherHalf() {
        let wall = StageFold(split: nil, edge: .bottom, adjacent: 475.5)
        let relay = FoldGeometryEngine.relay(stage: wall, hinge: 95, hingeTrim: 0, pointsPerMeter: 6000, cameraOnWall: false, cameraAcross: false)
        XCTAssertEqual(relay?.edge, .bottom)
        XCTAssertEqual(relay?.fold ?? 0, 85 * .pi / 180, accuracy: 1e-5)
        XCTAssertEqual(relay?.depth ?? 0, 475.5 / 6000, accuracy: 1e-6)
        XCTAssertNil(FoldGeometryEngine.relay(stage: wall, hinge: 95, hingeTrim: 0, pointsPerMeter: 6000, cameraOnWall: true, cameraAcross: false))

        let page = StageFold(split: nil, edge: .right, adjacent: 475.5)
        XCTAssertNil(FoldGeometryEngine.relay(stage: page, hinge: 95, hingeTrim: 0, pointsPerMeter: 6000, cameraOnWall: false, cameraAcross: false))
        XCTAssertEqual(FoldGeometryEngine.relay(stage: page, hinge: 95, hingeTrim: 0, pointsPerMeter: 6000, cameraOnWall: false, cameraAcross: true)?.edge, .right)

        // Pas de pli le long de la scène, ou pas d'angle connu : pas de relais.
        XCTAssertNil(FoldGeometryEngine.relay(stage: StageFold(), hinge: 95, hingeTrim: 0, pointsPerMeter: 6000, cameraOnWall: false, cameraAcross: true))
        XCTAssertNil(FoldGeometryEngine.relay(stage: wall, hinge: nil, hingeTrim: 0, pointsPerMeter: 6000, cameraOnWall: false, cameraAcross: false))
    }

    /// Le repère de l'objectif reste un vrai repère (trois axes perpendiculaires, dans le bon sens) à tous les angles.
    func testRelayPoseIsAProperFrame() {
        let stage = SIMD2<Float>(0.11, 0.08)
        for edge in [StageFold.Edge.bottom, .left, .right] {
            for degrees in stride(from: Float(0), through: 150, by: 15) {
                let pose = FoldGeometryEngine.pose(CameraRelay(edge: edge, fold: degrees * .pi / 180, depth: 0.08), stage: stage)
                XCTAssertEqual(simd_length(pose.right), 1, accuracy: 1e-5)
                XCTAssertEqual(simd_length(pose.up), 1, accuracy: 1e-5)
                XCTAssertEqual(simd_dot(pose.right, pose.up), 0, accuracy: 1e-5)
                XCTAssertEqual(simd_distance(simd_cross(pose.right, pose.up), pose.out), 0, accuracy: 1e-5, "\(edge) à \(degrees)°")
            }
        }
        // À plat, l'objectif est dans le plan de la scène, au milieu de l'autre moitié.
        let flat = FoldGeometryEngine.pose(CameraRelay(edge: .bottom, fold: 0, depth: 0.08), stage: stage)
        XCTAssertEqual(simd_distance(flat.origin, SIMD3<Float>(0, -0.08, 0)), 0, accuracy: 1e-6)
        XCTAssertEqual(simd_distance(flat.out, SIMD3<Float>(0, 0, 1)), 0, accuracy: 1e-6)
        XCTAssertEqual(simd_distance(flat.up, SIMD3<Float>(0, 1, 0)), 0, accuracy: 1e-6)
        // À angle droit, la moitié posée à plat regarde vers le haut, et le haut de son image pointe vers le pli.
        let table = FoldGeometryEngine.pose(CameraRelay(edge: .bottom, fold: .pi / 2, depth: 0.08), stage: stage)
        XCTAssertEqual(simd_distance(table.origin, SIMD3<Float>(0, -0.04, 0.04)), 0, accuracy: 1e-6)
        XCTAssertEqual(simd_distance(table.out, SIMD3<Float>(0, 1, 0)), 0, accuracy: 1e-6)
        XCTAssertEqual(simd_distance(table.up, SIMD3<Float>(0, 0, -1)), 0, accuracy: 1e-6)
        let beside = FoldGeometryEngine.pose(CameraRelay(edge: .right, fold: 0, depth: 0.08), stage: stage)
        XCTAssertEqual(simd_distance(beside.origin, SIMD3<Float>(0.055 + 0.04, 0, 0)), 0, accuracy: 1e-6)
    }

    /// Une mesure faite par l'objectif de l'autre moitié est ramenée dans le repère de la moitié qui montre la scène.
    func testMeasurementFromTheOtherHalfTurnsAroundTheFold() {
        let half = Layout(width: 0.11, wallHeight: 0.08, floorDepth: 0, lift: .pi / 2)
        func eye(_ relay: CameraRelay, _ center: SIMD3<Float>) -> SIMD3<Float> {
            var settings = PerspectiveSettings()
            settings.relay = relay
            var engine = DynamicPerspectiveEngine()
            let sample = TrackingSample(eyes: EyeGeometry(center: center, half: SIMD3<Float>(0.0315, 0, 0)), velocity: SIMD3<Float>(0, 0, 0),
                                        offset: SIMD2<Float>(center.x, center.y), hasDistance: true, source: .measured, confidence: 1,
                                        timestamp: 10, angles: nil, faces: 1, lowLight: false, rawInterocular: 0.063)
            return engine.step(layout: half, lift: .pi / 2, pivot: SIMD3<Float>(0, 0.03, -0.02), settings: settings, viewpoint: nil,
                               sample: sample, now: 10, dt: 1.0 / 60).eyes.center
        }
        let middle = SIMD3<Float>(0, 0.04, 0)
        // À plat : l'objectif est 8 cm sous le centre de la scène ; un visage 5 cm au-dessus de lui est donc 3 cm
        // sous le centre de la scène.
        let flat = eye(CameraRelay(edge: .bottom, fold: 0, depth: 0.08), SIMD3<Float>(0.01, 0.05, 0.4))
        XCTAssertEqual(simd_distance(flat, middle + SIMD3<Float>(0.01, -0.03, 0.4)), 0, accuracy: 1e-4)
        // À angle droit : ce que l'objectif mesure « en profondeur » est une hauteur au-dessus de la table, et ce
        // qu'il mesure « vers le bas de son image » éloigne du mur.
        let table = eye(CameraRelay(edge: .bottom, fold: .pi / 2, depth: 0.08), SIMD3<Float>(0.01, -0.2, 0.3))
        XCTAssertEqual(simd_distance(table, middle + SIMD3<Float>(0.01, -0.04 + 0.3, 0.04 + 0.2)), 0, accuracy: 1e-4)
        // Pli vertical, à plat : l'objectif est au milieu de la page de droite.
        let page = Layout(width: 0.08, wallHeight: 0.11, floorDepth: 0, lift: .pi / 2)
        var settings = PerspectiveSettings()
        settings.relay = CameraRelay(edge: .right, fold: 0, depth: 0.08)
        var engine = DynamicPerspectiveEngine()
        let sample = TrackingSample(eyes: EyeGeometry(center: SIMD3<Float>(0.02, 0.01, 0.4), half: SIMD3<Float>(0.0315, 0, 0)),
                                    velocity: SIMD3<Float>(0, 0, 0), offset: SIMD2<Float>(0.02, 0.01), hasDistance: true, source: .measured,
                                    confidence: 1, timestamp: 10, angles: nil, faces: 1, lowLight: false, rawInterocular: 0.063)
        let seen = engine.step(layout: page, lift: .pi / 2, pivot: SIMD3<Float>(0, 0.03, -0.02), settings: settings, viewpoint: nil,
                               sample: sample, now: 10, dt: 1.0 / 60).eyes.center
        XCTAssertEqual(simd_distance(seen, SIMD3<Float>(0, 0.055, 0) + SIMD3<Float>(0.08 + 0.02, 0.01, 0.4)), 0, accuracy: 1e-4)
    }

    // MARK: La taille de l'objet

    /// Un changement de surface d'affichage ne change pas la taille réelle de l'objet.
    func testObjectKeepsItsRealSizeOnEveryDuoConfiguration() {
        let size = FoldGeometryEngine.objectSize(panels: duo)
        XCTAssertEqual(size, 0.05126, accuracy: 0.0001)
        let outer = duo.first { $0.role == .outer }!.meters, inner = duo.first { $0.role == .inner }!.meters
        let perMeter: Float = 460 / 3 / 0.0254
        let side = Float(SpatialLayoutEngine.panelExtent(along: 951)) / perMeter
        let layouts: [(String, Layout)] = [
            ("extérieur, en hauteur", Layout(width: outer.x, wallHeight: outer.y, floorDepth: 0, lift: .pi / 2)),
            ("extérieur, en largeur", Layout(width: outer.y, wallHeight: outer.x, floorDepth: 0, lift: .pi / 2)),
            ("intérieur à plat, en hauteur", Layout(width: inner.x, wallHeight: inner.y, floorDepth: 0, lift: .pi / 2)),
            ("intérieur à plat, en largeur", Layout(width: inner.y, wallHeight: inner.x, floorDepth: 0, lift: .pi / 2)),
            ("intérieur à plat, panneau à côté", Layout(width: inner.y - side, wallHeight: inner.x, floorDepth: 0, lift: .pi / 2)),
            ("intérieur à plat, panneau dessous", Layout(width: inner.x, wallHeight: inner.y - side, floorDepth: 0, lift: .pi / 2)),
            ("plié, dans le coin", Layout(width: inner.x, wallHeight: inner.y / 2, floorDepth: inner.y / 2, lift: 85 * .pi / 180)),
            ("plié, moitié relevée", Layout(width: inner.x, wallHeight: inner.y / 2, floorDepth: 0, lift: .pi / 2)),
            ("plié comme un livre", Layout(width: inner.y / 2, wallHeight: inner.x, floorDepth: 0, lift: .pi / 2)),
        ]
        for (name, base) in layouts {
            var layout = base
            layout.objectSize = size
            XCTAssertEqual(layout.resolvedObjectSize(frame: 0.003), size, accuracy: 1e-6, name)
        }
        // Sans appareil pliable connu, rien n'est imposé : chaque fenêtre choisit, comme avant.
        XCTAssertEqual(FoldGeometryEngine.objectSize(panels: []), 0)
        let plain = Layout(width: 0.07, wallHeight: 0.15, floorDepth: 0, lift: .pi / 2)
        XCTAssertEqual(plain.resolvedObjectSize(frame: 0.003), plain.fittedObjectSize(frame: 0.003))
        XCTAssertEqual(plain.fittedObjectSize(frame: 0.003), min((0.07 - 0.006) * 0.72, (0.15 - 0.006) * 0.5, 0.09), accuracy: 1e-7)
        // Une taille imposée trop grande pour la fenêtre est ramenée à ce qui tient.
        var tight = plain
        tight.objectSize = 0.2
        XCTAssertEqual(tight.resolvedObjectSize(frame: 0.003), plain.largestObjectSize(frame: 0.003))
    }

    /// Ouvrir, plier, fermer : l'objet reste le même, à la même taille, et continue de tourner. Seul le coin à
    /// points le montre plus grand : là, il remplit le coin.
    func testSceneSurvivesEveryLayoutChange() {
        let size = FoldGeometryEngine.objectSize(panels: duo)
        let outer = duo.first { $0.role == .outer }!.meters, inner = duo.first { $0.role == .inner }!.meters
        func layout(_ w: Float, _ h: Float, floor: Float = 0, lift: Float = .pi / 2) -> Layout {
            Layout(width: w, wallHeight: h, floorDepth: floor, lift: lift, objectSize: size)
        }
        let engine = SpatialDepthEngine()
        engine.set(tuning: Tuning())
        engine.set(layout: layout(outer.x, outer.y), mount: SIMD2<Float>(0, 0.05), pad: false)
        let object = Gallery.build("planet")
        engine.show(object, reflection: Gallery.build("planet").asReflection())
        engine.turn(by: 0.5)
        _ = engine.prepare(at: 100)
        _ = engine.prepare(at: 100.1)
        let stand = engine.scenes.room.stand
        XCTAssertTrue(object.node.parent === stand)
        XCTAssertEqual(engine.scenes.size, size, accuracy: 1e-6)
        var spin = stand.eulerAngles.y
        XCTAssertGreaterThan(spin, 0)

        let steps: [(Layout, CameraRelay?)] = [
            (layout(inner.x, inner.y), nil),
            (layout(inner.x, inner.y / 2, floor: inner.y / 2, lift: 85 * .pi / 180), nil),
            (layout(inner.x, inner.y / 2), CameraRelay(edge: .bottom, fold: 85 * .pi / 180, depth: inner.y / 2)),
            (layout(inner.y / 2, inner.x), nil),
            (layout(outer.x, outer.y), nil),
        ]
        for (index, step) in steps.enumerated() {
            engine.set(layout: step.0, mount: SIMD2<Float>(0, 0.05), pad: false, relay: step.1)
            engine.soften(for: 0.6)
            let frame = engine.prepare(at: 101 + Double(index) * 0.1)
            XCTAssertTrue(object.node.parent === stand, "l'objet n'est pas reconstruit (étape \(index))")
            let expected = step.0.corner ? step.0.cornerShow(spread: Exhibit.footprint, zoom: 1, advance: 0).size : size
            XCTAssertEqual(engine.scenes.size, expected, accuracy: 1e-6, "étape \(index)")
            XCTAssertGreaterThan(stand.eulerAngles.y, spin, "la rotation continue, elle ne repart pas de zéro (étape \(index))")
            spin = stand.eulerAngles.y
            XCTAssertTrue(frame.mono.wall.projection.columns.0.x.isFinite)
        }
    }

    // MARK: La calibration, écran par écran

    func testEachDisplayKeepsItsOwnCalibration() {
        var tuning = Tuning()
        tuning.exhibit = "rocket"
        tuning.depthIntensity = 1.4
        tuning.mode = 2
        tuning.scale = 1.05
        tuning.hingeTrim = 3
        XCTAssertEqual(MultiDisplayCalibrationEngine.switched(tuning, to: .single), tuning)

        // Premier passage sur l'écran intérieur : il part des valeurs par défaut, pas de celles d'un autre écran.
        var inner = MultiDisplayCalibrationEngine.switched(tuning, to: .inner)
        XCTAssertEqual(inner.calibrationRole, DisplayRole.inner.rawValue)
        XCTAssertEqual(inner.scale, 1)
        XCTAssertEqual(inner.hingeTrim, 0)
        XCTAssertEqual(inner.displays[DisplayRole.single.rawValue]?.scale, 1.05)
        // Tout ce qui n'est pas propre à l'écran est conservé.
        XCTAssertEqual(inner.exhibit, "rocket")
        XCTAssertEqual(inner.depthIntensity, 1.4)
        XCTAssertEqual(inner.mode, 2)

        inner.scale = 0.97
        inner.flipX = true
        inner.cameraOnWall = true
        inner.viewDistance = 0.5
        var outer = MultiDisplayCalibrationEngine.switched(inner, to: .outer)
        XCTAssertEqual(outer.scale, 1, "l'écran extérieur ne reprend jamais les corrections de l'écran intérieur")
        XCTAssertFalse(outer.flipX)
        XCTAssertFalse(outer.cameraOnWall)
        XCTAssertEqual(outer.viewDistance, 0.4)
        outer.scale = 1.1

        let back = MultiDisplayCalibrationEngine.switched(outer, to: .inner)
        XCTAssertEqual(back.scale, 0.97)
        XCTAssertTrue(back.flipX)
        XCTAssertTrue(back.cameraOnWall)
        XCTAssertEqual(back.viewDistance, 0.5)
        XCTAssertEqual(MultiDisplayCalibrationEngine.switched(back, to: .outer).scale, 1.1)
        XCTAssertEqual(MultiDisplayCalibrationEngine.calibration(back, for: .outer).scale, 1.1)
        XCTAssertEqual(MultiDisplayCalibrationEngine.calibration(back, for: .inner).scale, 0.97)
        XCTAssertEqual(MultiDisplayCalibrationEngine.calibration(back, for: .single).scale, 1.05)
        XCTAssertEqual(back.exhibit, "rocket")
    }

    func testCalibrationsSurviveSavingAndOlderSettings() throws {
        var tuning = MultiDisplayCalibrationEngine.switched(Tuning(), to: .inner)
        tuning.scale = 0.97
        tuning.cameraAcross = true
        tuning = MultiDisplayCalibrationEngine.switched(tuning, to: .outer)
        tuning.scale = 1.1
        tuning.studioPanel = false
        tuning.bookSide = 2
        let saved = try JSONEncoder().encode(tuning)
        XCTAssertEqual(try JSONDecoder().decode(Tuning.self, from: saved), tuning)

        // Des réglages enregistrés avant l'iPhone Duo : rien n'est perdu, les nouveaux champs prennent leur défaut.
        let old = Data(#"{"scale":1.02,"exhibit":"rocket","hingeTrim":-4}"#.utf8)
        let read = try JSONDecoder().decode(Tuning.self, from: old)
        XCTAssertEqual(read.scale, 1.02)
        XCTAssertEqual(read.hingeTrim, -4)
        XCTAssertEqual(read.exhibit, "rocket")
        XCTAssertEqual(read.calibrationRole, DisplayRole.single.rawValue)
        XCTAssertTrue(read.displays.isEmpty)
        XCTAssertTrue(read.studioPanel)
        // Une calibration d'écran incomplète est lue quand même.
        let partial = try JSONDecoder().decode(DisplayCalibration.self, from: Data(#"{"scale":0.9}"#.utf8))
        XCTAssertEqual(partial.scale, 0.9)
        XCTAssertEqual(partial.viewDistance, 0.4)
    }

    /// La taille réelle vient de la dalle de l'écran en service, jamais de celle de l'autre écran ni des seuls points.
    func testPhysicalSizeComesFromThePanelInService() {
        var reading = DisplayReading()
        reading.nativeScale = 3
        let inner = MultiDisplayCalibrationEngine.measure(bounds: innerPortrait, safeArea: .zero, reading: reading, orientation: .portrait,
                                                          machine: "iPhone19,4", role: .inner, trim: 1, hinge: 180)
        XCTAssertEqual(inner.panel?.role, .inner)
        XCTAssertEqual(inner.source, .simulatorProfile)
        XCTAssertFalse(inner.geometry.densityVerified, "une valeur du simulateur n'est pas présentée comme vérifiée")
        XCTAssertEqual(inner.geometry.size.x, 2007 / 460 * 0.0254, accuracy: 1e-5)
        XCTAssertEqual(inner.geometry.size.y, 2853 / 460 * 0.0254, accuracy: 1e-5)
        XCTAssertEqual(inner.geometry.hinge, 180)

        let outer = MultiDisplayCalibrationEngine.measure(bounds: outerPortrait, safeArea: .zero, reading: reading, orientation: .portrait,
                                                          machine: "iPhone19,4", role: .outer, trim: 1, hinge: 0)
        XCTAssertEqual(outer.panel?.role, .outer)
        XCTAssertEqual(outer.geometry.size.x, 1398 / 460 * 0.0254, accuracy: 1e-5)
        XCTAssertEqual(outer.geometry.size.y, 2034 / 460 * 0.0254, accuracy: 1e-5)

        // Une partie de l'écran seulement (la scène à côté du panneau) : sa taille réelle suit ses points.
        let part = MultiDisplayCalibrationEngine.measure(bounds: CGSize(width: 334.5, height: 951), safeArea: .zero, reading: reading,
                                                         orientation: .portrait, machine: "iPhone19,4", role: .inner, trim: 1, hinge: 180)
        XCTAssertEqual(part.geometry.size.x, inner.geometry.size.x / 2, accuracy: 1e-5)
        // Un zoom d'affichage change les points, pas les millimètres.
        var zoomed = reading
        zoomed.nativeScale = 3.6
        let zoom = MultiDisplayCalibrationEngine.measure(bounds: CGSize(width: 669 / 1.2, height: 951 / 1.2), safeArea: .zero, reading: zoomed,
                                                         orientation: .portrait, machine: "iPhone19,4", role: .inner, trim: 1, hinge: 180)
        XCTAssertEqual(zoom.geometry.size.x, inner.geometry.size.x, accuracy: 1e-5)
        // La correction « taille réelle » du spectateur s'applique à cet écran.
        let trimmed = MultiDisplayCalibrationEngine.measure(bounds: innerPortrait, safeArea: .zero, reading: reading, orientation: .portrait,
                                                            machine: "iPhone19,4", role: .inner, trim: 1.05, hinge: 180)
        XCTAssertEqual(trimmed.geometry.size.x, inner.geometry.size.x * 1.05, accuracy: 1e-5)
        // Un appareil sans dalle connue ne reçoit pas celles du Duo.
        XCTAssertNil(FoldableCatalog.panel(machine: "iPhone17,1", role: .inner))
        XCTAssertTrue(FoldableCatalog.panels(machine: "iPad16,3").isEmpty)
    }

    func testProfileMatchesTheDisplayInService() {
        var reading = DisplayReading()
        reading.nativeScale = 3
        func profile(_ s: FoldSurface, _ degrees: Double?, frame: CGRect) -> any FoldableDisplayProfile {
            let st = state(degrees, s)
            let stage = FoldGeometryEngine.stage(frame: frame, in: s.size, state: st)
            let measure = MultiDisplayCalibrationEngine.measure(bounds: frame.size, safeArea: .zero, reading: reading, orientation: .portrait,
                                                                machine: "iPhone19,4", role: st.role, trim: 1, hinge: degrees)
            let layout = FoldGeometryEngine.layout(measure.geometry, stage: stage, hinge: degrees, hingeTrim: 0, halved: false, objectSize: 0.05)
            return MultiDisplayCalibrationEngine.profile(state: st, stage: stage, measure: measure, usable: frame, layout: layout,
                                                         calibration: DisplayCalibration(), hinge: degrees)
        }
        let closed = profile(surface(outerPortrait), 0, frame: CGRect(origin: .zero, size: outerPortrait))
        XCTAssertTrue(closed is OuterDisplayProfile)
        XCTAssertEqual(closed.role, .outer)
        XCTAssertEqual(closed.panel?.role, .outer)
        XCTAssertEqual(closed.rest.rise, 0)

        let open = profile(surface(innerPortrait, division: bandPortrait, active: false), 180, frame: CGRect(origin: .zero, size: innerPortrait))
        XCTAssertTrue(open is InnerDisplayProfile)
        XCTAssertEqual(open.posture, .open)
        XCTAssertFalse(open.projection.corner)

        let corner = profile(laptop, 95, frame: CGRect(origin: .zero, size: innerPortrait))
        let folded = corner as? FoldedDisplayProfile
        XCTAssertNotNil(folded)
        XCTAssertEqual(folded?.spansFold, true)
        XCTAssertEqual(folded?.hinge ?? 0, 95, accuracy: 0.001)
        XCTAssertTrue(corner.projection.corner)
        XCTAssertEqual(corner.rest.rise, 0.87, accuracy: 0.001)

        let wall = profile(laptop, 95, frame: CGRect(x: 0, y: 0, width: 669, height: 475.5)) as? FoldedDisplayProfile
        XCTAssertEqual(wall?.spansFold, false)
        XCTAssertEqual(wall?.usable.height, 475.5)

        let plain = profile(surface(CGSize(width: 440, height: 956)), nil, frame: CGRect(x: 0, y: 0, width: 440, height: 956))
        XCTAssertTrue(plain is SingleDisplayProfile)
        XCTAssertFalse(plain.summary.isEmpty)
    }

    // MARK: Les transitions

    func testTransitionPlanRedoesOnlyWhatChanged() {
        let closed = state(0, surface(outerPortrait))
        let open = state(180, surface(innerPortrait, division: bandPortrait, active: false))
        let standing = state(95, laptop)
        let lying = state(160, laptop)

        XCTAssertTrue(FoldTransitionCoordinator.plan(from: open, to: open).isEmpty)

        let unfold = FoldTransitionCoordinator.plan(from: closed, to: open)
        XCTAssertTrue(unfold.displayChanged)
        XCTAssertTrue(unfold.geometryChanged)
        XCTAssertTrue(unfold.restartTracking, "autre écran : la caméra en face a pu changer")
        XCTAssertFalse(unfold.recenter)

        let fold = FoldTransitionCoordinator.plan(from: open, to: standing)
        XCTAssertFalse(fold.displayChanged)
        XCTAssertTrue(fold.geometryChanged)
        XCTAssertFalse(fold.restartTracking, "même écran : le suivi n'est pas coupé")
        XCTAssertTrue(fold.recenter)

        let lower = FoldTransitionCoordinator.plan(from: standing, to: lying)
        XCTAssertTrue(lower.geometryChanged)
        XCTAssertFalse(lower.restartTracking)
        XCTAssertFalse(lower.recenter)
    }

    func testTransitionStepsRunInOrderAndOnlyWhenNeeded() {
        let coordinator = FoldTransitionCoordinator()
        var log: [String] = []
        coordinator.adoptCalibration = { log.append("calibration " + $0.rawValue) }
        coordinator.soften = { _ in log.append("douceur") }
        coordinator.relayout = { log.append("géométrie") }
        coordinator.recenter = { log.append("recentrage") }
        coordinator.restartTracking = { log.append("suivi") }

        let closed = state(0, surface(outerPortrait))
        let open = state(180, surface(innerPortrait, division: bandPortrait, active: false))
        let standing = state(95, laptop)

        XCTAssertNil(coordinator.move(to: FoldState(), now: 0))
        XCTAssertNotNil(coordinator.move(to: closed, now: 1))
        XCTAssertEqual(log, ["calibration outer", "douceur", "géométrie", "suivi"])
        log = []
        coordinator.move(to: open, now: 2)
        XCTAssertEqual(log, ["calibration inner", "douceur", "géométrie", "suivi"])
        log = []
        coordinator.move(to: standing, now: 3)
        XCTAssertEqual(log, ["douceur", "géométrie", "recentrage"])
        log = []
        XCTAssertNil(coordinator.move(to: standing, now: 4), "le même état : rien n'est refait")
        XCTAssertTrue(log.isEmpty)
        // Vingt allers-retours : autant de transitions, jamais plus, et l'état final est le bon.
        for i in 0..<20 {
            coordinator.move(to: i % 2 == 0 ? open : standing, now: 5 + Double(i))
        }
        XCTAssertEqual(coordinator.count, 23)
        XCTAssertEqual(coordinator.current, standing)
        XCTAssertEqual(log.filter { $0 == "suivi" }.count, 0, "plier et déplier sur le même écran ne coupe jamais le suivi")
        XCTAssertEqual(log.filter { $0 == "géométrie" }.count, 20)
    }

    /// Si la caméra n'est pas revenue après un changement d'écran, le suivi est relancé : deux essais, pas plus.
    func testTrackingIsRecoveredAfterADisplayChange() {
        let coordinator = FoldTransitionCoordinator()
        var restarts = 0
        coordinator.restartTracking = { restarts += 1 }
        coordinator.move(to: state(0, surface(outerPortrait)), now: 100)
        XCTAssertEqual(restarts, 1)
        coordinator.recover(now: 101, wanted: true, cameraLess: true)
        XCTAssertEqual(restarts, 1, "trop tôt")
        coordinator.recover(now: 103, wanted: true, cameraLess: true)
        XCTAssertEqual(restarts, 2)
        coordinator.recover(now: 104, wanted: true, cameraLess: true)
        XCTAssertEqual(restarts, 2)
        coordinator.recover(now: 109, wanted: true, cameraLess: true)
        XCTAssertEqual(restarts, 3)
        coordinator.recover(now: 200, wanted: true, cameraLess: true)
        XCTAssertEqual(restarts, 3, "pas de troisième essai")

        // La caméra est revenue d'elle-même, ou le spectateur a coupé le suivi : on n'insiste pas.
        coordinator.move(to: state(180, surface(innerPortrait)), now: 300)
        XCTAssertEqual(restarts, 4)
        coordinator.recover(now: 303, wanted: true, cameraLess: false)
        coordinator.recover(now: 310, wanted: true, cameraLess: true)
        XCTAssertEqual(restarts, 4)
        coordinator.move(to: state(0, surface(outerPortrait)), now: 400)
        coordinator.recover(now: 403, wanted: false, cameraLess: true)
        coordinator.recover(now: 410, wanted: true, cameraLess: true)
        XCTAssertEqual(restarts, 5)
    }

    // MARK: Les caméras

    func testCameraChoiceNeverAssumesWhatTheSystemDoesNotSay() {
        let depth = AVCaptureDevice.DeviceType.builtInTrueDepthCamera.rawValue
        let wide = AVCaptureDevice.DeviceType.builtInWideAngleCamera.rawValue
        let ultra = AVCaptureDevice.DeviceType.builtInUltraWideCamera.rawValue
        let face = CameraCandidate(uniqueID: "profondeur", type: depth, front: true, name: "TrueDepth")
        let inner = CameraCandidate(uniqueID: "intérieure", type: ultra, front: true, name: "Intérieure")
        let front = CameraCandidate(uniqueID: "avant", type: wide, front: true, name: "Avant")
        let back = CameraCandidate(uniqueID: "arrière", type: wide, front: false, name: "Arrière")

        // Le système désigne les caméras tournées vers le spectateur : on prend parmi elles, la profondeur d'abord.
        let best = AdaptiveCameraManager.choose(forward: [inner, face], directionKnown: true, all: [inner, face, back],
                                                faceTracking: true, faceTrackingTypes: [depth])
        XCTAssertEqual(best.uniqueID, "profondeur")
        XCTAssertEqual(best.basis, .direction)
        XCTAssertTrue(best.depth)

        // L'autre écran : sa caméra n'est pas de celles qu'ARKit sait utiliser. Elle sert quand même, analysée
        // par Vision, et le suivi 3D d'ARKit n'est pas supposé.
        let other = AdaptiveCameraManager.choose(forward: [inner], directionKnown: true, all: [inner, face, back],
                                                 faceTracking: true, faceTrackingTypes: [depth])
        XCTAssertEqual(other.uniqueID, "intérieure")
        XCTAssertFalse(other.depth)
        // ARKit ne dit pas avec quelles caméras il travaille : on ne lui en attribue pas une désignée par direction.
        XCTAssertFalse(AdaptiveCameraManager.choose(forward: [inner], directionKnown: true, all: [inner], faceTracking: true,
                                                    faceTrackingTypes: []).depth)

        // Le système ne désigne rien : la caméra avant habituelle, jamais une caméra arrière.
        let usual = AdaptiveCameraManager.choose(forward: [], directionKnown: true, all: [back, front, face],
                                                 faceTracking: true, faceTrackingTypes: [depth])
        XCTAssertEqual(usual.uniqueID, "profondeur")
        XCTAssertEqual(usual.basis, .front)
        XCTAssertTrue(usual.depth)
        let plain = AdaptiveCameraManager.choose(forward: [], directionKnown: false, all: [back, front],
                                                 faceTracking: false, faceTrackingTypes: [])
        XCTAssertEqual(plain.uniqueID, "avant")
        XCTAssertFalse(plain.depth, "sans ARKit, pas de suivi en profondeur")

        // Aucune caméra tournée vers le spectateur : le suivi passera par l'inclinaison de l'appareil.
        XCTAssertEqual(AdaptiveCameraManager.choose(forward: [], directionKnown: true, all: [back], faceTracking: true,
                                                    faceTrackingTypes: [depth]), CameraChoice.none)
        XCTAssertEqual(AdaptiveCameraManager.choose(forward: [], directionKnown: false, all: [], faceTracking: false,
                                                    faceTrackingTypes: []).basis, CameraChoice.Basis.none)
    }
}
