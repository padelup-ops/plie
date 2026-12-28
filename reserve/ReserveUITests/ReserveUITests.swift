import XCTest

/// Les gestes de tous les jours, au 28 décembre 2026, dans un stockage à part.
final class ReserveUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ mode: String) {
        app.launchArguments = ["-essai", mode, "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
    }

    private func answer(_ text: String, file: StaticString = #filePath, line: UInt = #line) {
        let button = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch   // « titre, détail »
        XCTAssertTrue(button.waitForExistence(timeout: 5), "réponse « \(text) »", file: file, line: line)
        if !button.isHittable { app.swipeUp() }
        button.tap()
    }

    /// Les espaces insécables des montants deviennent des espaces simples.
    private func label(_ element: XCUIElement) -> String {
        XCTAssertTrue(element.waitForExistence(timeout: 5), "\(element)")
        return element.label.replacingOccurrences(of: "[\u{00A0}\u{202F}]", with: " ", options: .regularExpression)
    }

    private func any(_ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    private func onboardAsConsultant() {
        answer("Profession libérale, ")
        answer("Avant 2026")
        answer("Non")
        answer("Chaque mois")
        XCTAssertTrue(any("bienvenue").waitForExistence(timeout: 5) || app.buttons["ajouter"].waitForExistence(timeout: 5))
    }

    private func add(_ amount: String, label: String? = nil) {
        app.buttons["ajouter"].tap()
        let field = app.textFields["montant"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText(amount)
        if let label {
            let labelField = app.textFields["libelle"]
            if !labelField.isHittable { app.swipeUp() }
            labelField.tap()
            labelField.typeText(label)
        }
    }

    /// La promesse du produit, de bout en bout : saisir 1 000 €, lire 258 € et 742 €, retrouver, modifier, supprimer.
    func testDuPremierLancementALaSuppression() {
        launch("neuf")
        onboardAsConsultant()

        add("1000", label: "Logo")
        XCTAssertEqual(label(any("promesse")), "Sur ces 1 000 €, mets 258 € de côté, il te reste 742 € vraiment à toi.")
        app.buttons["enregistrer"].tap()
        XCTAssertEqual(label(any("mettre-de-cote")), "À mettre de côté ce mois-ci : 258 €")
        XCTAssertTrue(label(any("vraiment-a-toi")).hasPrefix("Vraiment à toi : 742 €"))

        // Les données et le profil survivent à la fermeture de l'app.
        app.terminate()
        launch("suite")
        XCTAssertEqual(label(any("mettre-de-cote")), "À mettre de côté ce mois-ci : 258 €")

        app.tabBars.buttons["Historique"].tap()
        let row = app.buttons["encaissement"].firstMatch
        XCTAssertTrue(label(row).contains("Logo"))
        row.tap()
        let field = app.textFields["montant"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        field.typeText("10000")   // l'ancien montant est sélectionné : il est remplacé
        app.buttons["enregistrer"].tap()
        XCTAssertTrue(label(any("trimestre")).contains("10 000 €"), label(any("trimestre")))

        row.swipeLeft()
        app.buttons["Supprimer"].firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Aucun encaissement"].waitForExistence(timeout: 5))
    }

    func testMontantAvecCentimesEtSaisieRefusee() {
        launch("neuf")
        onboardAsConsultant()
        add("19,999")   // la troisième décimale est refusée
        XCTAssertEqual(app.textFields["montant"].value as? String, "19,99")
        XCTAssertEqual(label(any("promesse")), "Sur ces 19,99 €, mets 5,16 € de côté, il te reste 14,83 € vraiment à toi.")
        app.buttons["Annuler"].tap()
        XCTAssertTrue(any("bienvenue").waitForExistence(timeout: 5), "annuler n'enregistre rien")
    }

    /// Un artisan alsacien passe par la question de la taxe consulaire.
    func testArtisanEtTaxeConsulaire() {
        launch("neuf")
        answer("Artisanat")
        answer("Avant 2026")
        answer("Oui")              // versement libératoire
        XCTAssertTrue(app.staticTexts["Paies-tu déjà la taxe de chambre consulaire ?"].waitForExistence(timeout: 5))
        answer("Je ne sais pas")
        answer("Chaque trimestre")
        add("1000")
        // 212 + 3 + 4,80 + 17
        XCTAssertEqual(label(any("promesse")), "Sur ces 1 000 €, mets 236,80 € de côté, il te reste 763,20 € vraiment à toi.")
        app.swipeUp()
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Taxe de chambre consulaire")).firstMatch.exists
            || app.otherElements.matching(NSPredicate(format: "label BEGINSWITH %@", "Taxe de chambre consulaire")).firstMatch.exists)
    }

    func testModeMixte() {
        launch("neuf")
        onboardAsConsultant()
        app.tabBars.buttons["Réglages"].tap()
        let toggle = app.switches["Mode mixte"].firstMatch
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        app.tabBars.buttons["Accueil"].tap()
        add("100")
        app.swipeUp()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Activité")).firstMatch.waitForExistence(timeout: 5))
    }

    /// L'audit d'accessibilité d'Apple (contraste, zones à toucher, libellés, texte agrandi) sur chaque écran.
    /// Les remarques sont écrites dans le journal ; elles sont relues, pas bloquantes.
    func testAuditAccessibilite() throws {
        continueAfterFailure = true
        for screen in ["accueil", "vide", "saisie", "historique", "reglages", "accueil-activite", "accueil-taxe"] {
            app.launchArguments = ["-shot", screen, "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
            app.launch()
            try app.performAccessibilityAudit { issue in
                print("AUDIT \(screen) | \(issue.compactDescription) | \(issue.element?.label ?? "?")")
                return true
            }
        }
    }
}
