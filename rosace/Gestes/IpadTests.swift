import XCTest

// L'iPad : deux volets côte à côte, l'écran que l'on tourne, la rosace au pied de la colonne, la présentation.
// Ne tourne que sur un iPad simulé (devices=ipad dans ci.txt). Les images vont dans /tmp/rosace-gestes.

final class IpadTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
    }

    private func open(_ shot: String) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(fr)", "-shot", shot]
        app.launch()
    }

    private func picture(_ name: String) {
        let folder = URL(fileURLWithPath: "/tmp/rosace-gestes")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent("ipad-" + name + ".png"))
    }

    private func turn(_ orientation: UIDeviceOrientation) {
        XCUIDevice.shared.orientation = orientation
        sleep(2)
    }

    func testCoteACote() {
        open("accueil")
        let event = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Aquarium en famille")).firstMatch
        XCTAssertTrue(event.waitForExistence(timeout: 20))
        event.tap()
        let save = app.buttons["Enregistrer"]
        XCTAssertTrue(save.waitForExistence(timeout: 4), "toucher un rendez-vous doit l'ouvrir à droite")
        sleep(1)
        XCTAssertTrue(event.isHittable, "la liste doit rester visible à gauche")
        picture("1-cote-a-cote")

        turn(.landscapeLeft)
        XCTAssertTrue(save.exists, "tourner l'iPad ne doit pas fermer le détail")
        XCTAssertTrue(event.isHittable)
        picture("2-paysage")

        app.buttons["Ouvrir la rosace"].tap()
        let month = app.buttons["Mois"].firstMatch
        XCTAssertTrue(month.waitForExistence(timeout: 4))
        sleep(1)
        picture("3-paysage-rosace")
        month.tap()
        sleep(1)
        picture("4-paysage-mois")
        XCTAssertTrue(app.buttons["Mois"].firstMatch.isSelected, "le secteur « Mois » doit montrer le mois")

        turn(.portrait)
        picture("5-portrait-mois")
        XCTAssertTrue(app.buttons["Mois"].firstMatch.isHittable)
    }

    func testPresentation() {
        open("intro")
        let next = app.buttons["Continuer"]
        XCTAssertTrue(next.waitForExistence(timeout: 20))
        turn(.landscapeLeft)
        next.tap()
        sleep(4)
        picture("6-presentation-paysage")
        for _ in 0..<2 { next.tap() }
        let last = app.buttons["C’est parti"]
        XCTAssertTrue(last.waitForExistence(timeout: 4))
        sleep(4)
        picture("7-presentation-fin")
        last.tap()
        XCTAssertTrue(app.buttons["Commencer vide"].waitForExistence(timeout: 4), "l'accueil doit apparaître")
        sleep(1)
        picture("8-accueil-paysage")
    }
}
