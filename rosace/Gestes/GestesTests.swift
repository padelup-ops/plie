import XCTest

// Un doigt simulé essaie ce que les captures ne montrent pas : tourner les mois, cocher, la rosace, la présentation.
// La date est figée au 28 décembre 2026 et les exemples sont chargés (`-shot`). Les images vont dans /tmp/rosace-gestes.

final class GestesTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
    }

    private func open(_ shot: String) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(fr)", "-shot", shot]
        app.launch()
    }

    private func day(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", " " + text)).firstMatch
    }

    private func picture(_ name: String) {
        let folder = URL(fileURLWithPath: "/tmp/rosace-gestes")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent(name + ".png"))
    }

    private func touch(_ from: CGRect, dx: CGFloat, dy: CGFloat) {
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: from.midX + dx, dy: from.midY + dy)).tap()
    }

    private func pull(_ element: XCUIElement, dx: CGFloat, dy: CGFloat = 0, slow: Bool = false) {
        let from = element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let to = from.withOffset(CGVector(dx: dx, dy: dy))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: slow ? .slow : .default, thenHoldForDuration: slow ? 0.4 : 0)
    }

    func testTournerLesMois() {
        open("mois")
        let december = day("15 décembre 2026"), january = day("20 janvier 2027")
        XCTAssertTrue(december.waitForExistence(timeout: 20))
        XCTAssertFalse(january.exists)

        pull(day("19 décembre 2026"), dx: -250)
        XCTAssertTrue(january.waitForExistence(timeout: 4), "glisser vers la gauche doit mener à janvier")
        sleep(1)
        XCTAssertFalse(december.exists, "décembre doit être parti")
        XCTAssertFalse(app.buttons["Fermer"].exists, "glisser ne doit ouvrir aucun jour")
        picture("mois-1-janvier")

        pull(day("12 janvier 2027"), dx: 250)
        XCTAssertTrue(december.waitForExistence(timeout: 4), "glisser vers la droite doit revenir en décembre")
        sleep(1)
        XCTAssertFalse(january.exists)

        // Un petit glissement lent ne change pas de mois.
        pull(day("18 décembre 2026"), dx: -60, slow: true)
        sleep(1)
        XCTAssertTrue(december.exists)
        XCTAssertFalse(january.exists, "un petit glissement doit revenir en place")
        XCTAssertFalse(app.buttons["Fermer"].exists)
        picture("mois-2-revenu")

        app.buttons["Période suivante"].tap()
        XCTAssertTrue(january.waitForExistence(timeout: 4))
        sleep(1)
        january.tap()
        XCTAssertTrue(app.buttons["Fermer"].waitForExistence(timeout: 4), "toucher un jour doit l'ouvrir")
        picture("mois-3-jour")
    }

    func testCocherUneTache() {
        open("taches")
        let boxes = app.buttons.matching(identifier: "Marquer comme fait")
        XCTAssertTrue(boxes.firstMatch.waitForExistence(timeout: 20))
        let before = boxes.count
        boxes.firstMatch.tap()
        picture("tache-1-cochee")
        sleep(2)
        XCTAssertEqual(boxes.count, before - 1, "la tâche cochée ne doit plus être à faire")
        picture("tache-2-partie")
    }

    func testLaRosace() {
        open("mois")
        let button = app.buttons["Ouvrir la rosace"]
        XCTAssertTrue(button.waitForExistence(timeout: 20))
        let corner = button.frame
        button.tap()
        let week = app.buttons["Semaine"]
        XCTAssertTrue(week.waitForExistence(timeout: 4))
        sleep(1)
        picture("rosace-1-ouverte")
        // Le doigt posé sur le mot « Semaine », à sa place dans la rosace par rapport au bouton rond.
        touch(corner, dx: -84, dy: -236)
        sleep(1)
        XCTAssertFalse(week.exists, "la rosace doit se refermer")
        picture("rosace-2-semaine")
        XCTAssertTrue(app.buttons["Sem."].isSelected, "toucher « Semaine » doit montrer la semaine")

        // Le même choix pour VoiceOver, qui se fie au contour annoncé de chaque secteur.
        button.tap()
        XCTAssertTrue(app.buttons["Mois"].firstMatch.waitForExistence(timeout: 4))
        sleep(1)
        let lists = app.buttons.matching(identifier: "Liste").allElementsBoundByIndex
        let places = lists.map { $0.frame }
        print("NOTE bouton rond \(corner) ; « Liste » \(places)")
        let list = places.indices.max { places[$0].midY < places[$1].midY }!   // l'autre est en haut de l'écran
        XCTAssertLessThan(places[list].width, 100, "un secteur ne doit pas annoncer tout l'écran")
        picture("rosace-3-rouverte")
        lists[list].tap()
        sleep(1)
        picture("rosace-4-liste")
        XCTAssertTrue(app.buttons.matching(identifier: "Liste").firstMatch.isSelected, "le secteur « Liste » doit montrer la liste")

        // Glisser depuis le bouton jusqu'au secteur du haut, « Rendez-vous », et relâcher.
        pull(button, dx: -149, dy: -180, slow: true)
        XCTAssertTrue(app.buttons["Enregistrer"].waitForExistence(timeout: 4), "relâcher sur « Rendez-vous » doit ouvrir un nouveau rendez-vous")
        picture("rosace-5-nouveau")
    }

    func testLaPresentation() {
        open("intro")
        let next = app.buttons["Continuer"]
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        for _ in 0..<3 { next.tap() }
        let last = app.buttons["C’est parti"]
        XCTAssertTrue(last.waitForExistence(timeout: 4))
        picture("presentation-1-fin")
        last.tap()
        XCTAssertTrue(app.buttons["Commencer vide"].waitForExistence(timeout: 4), "l'accueil doit apparaître")
        sleep(1)
        XCTAssertFalse(last.exists)
        app.buttons["Commencer vide"].tap()
        sleep(1)
        XCTAssertFalse(app.buttons["Commencer vide"].exists, "l'accueil doit répondre au doigt")
        picture("presentation-2-accueil")
    }

    func testPasserLaPresentation() {
        open("intro")
        XCTAssertTrue(app.buttons["Passer"].waitForExistence(timeout: 20))
        app.buttons["Passer"].tap()
        XCTAssertTrue(app.buttons["Commencer vide"].waitForExistence(timeout: 4))
        sleep(1)
        XCTAssertFalse(app.buttons["Passer"].exists)
    }
}
