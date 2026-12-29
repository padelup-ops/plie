import XCTest

/// Du premier lancement à la quittance, au doigt et avec le vrai stockage : ce que les captures ne montrent pas.
final class FirstReceiptTests: XCTestCase {
    @MainActor
    func testFromFirstLaunchToReceipt() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()

        func type(_ text: String, in label: String) {
            var field = app.textFields[label].firstMatch
            if !field.waitForExistence(timeout: 20) { field = app.textViews[label].firstMatch }
            XCTAssertTrue(field.waitForExistence(timeout: 5), "champ introuvable : \(label)")
            field.tap()
            field.typeText(text)
        }
        func press(_ label: String) {
            let button = app.buttons[label].firstMatch
            XCTAssertTrue(button.waitForExistence(timeout: 20), "bouton introuvable : \(label)")
            button.tap()
        }
        func keep(_ name: String) {
            let shot = XCTAttachment(screenshot: app.screenshot())
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }

        type("Dominique Bernard", in: "Prénom et nom, ou société")
        type("4 place des Tilleuls", in: "Numéro et rue")
        type("69003", in: "Code postal")
        type("Lyon", in: "Ville")
        press("Continuer")
        type("12 rue des Lilas", in: "Numéro et rue")
        type("69007", in: "Code postal")
        type("Lyon", in: "Ville")
        keep("logement")
        press("Continuer")
        type("Camille Martin", in: "Prénom et nom")
        press("Continuer")
        type("600", in: "Loyer hors charges, en euros")
        type("50", in: "Charges, en euros")
        press("Continuer")
        press("Continuer")
        let pad = app.descendants(matching: .any)["Zone de signature"].firstMatch
        XCTAssertTrue(pad.waitForExistence(timeout: 10))
        pad.coordinate(withNormalizedOffset: .init(dx: 0.25, dy: 0.6))
            .press(forDuration: 0.05, thenDragTo: pad.coordinate(withNormalizedOffset: .init(dx: 0.7, dy: 0.35)))
        press("Terminer")

        // Sans toucher à la date du bail, le loyer est entier : pas de prorata caché.
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "650,00")).firstMatch.exists)

        // Un geste à moitié ne confirme rien ; un geste entier établit la quittance.
        let slider = app.buttons["Glisser : loyer reçu"].firstMatch
        XCTAssertTrue(slider.waitForExistence(timeout: 20))
        let start = slider.coordinate(withNormalizedOffset: .init(dx: 0.09, dy: 0.5))
        start.press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: .init(dx: 0.35, dy: 0.5)), withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertFalse(app.buttons["Envoyer au locataire"].waitForExistence(timeout: 3))
        start.press(forDuration: 0.1, thenDragTo: slider.coordinate(withNormalizedOffset: .init(dx: 0.98, dy: 0.5)), withVelocity: .default, thenHoldForDuration: 0.1)
        let send = app.buttons["Envoyer au locataire"].firstMatch
        XCTAssertTrue(send.waitForExistence(timeout: 20))
        XCTAssertTrue(send.isEnabled)
        keep("quittance")

        // L'offre suit la première quittance, se ferme librement, et une quittance est décomptée.
        let offer = app.staticTexts["Toutes vos quittances, sans limite"].firstMatch
        XCTAssertTrue(offer.waitForExistence(timeout: 30))
        keep("offre")
        // Ce qu'Apple exige sous le bouton se lit en entier : les liens tiennent sur une ligne, la phrase du renouvellement en prend deux.
        let restore = app.buttons["Restaurer"].firstMatch, privacy = app.buttons["Confidentialité"].firstMatch
        XCTAssertEqual(restore.frame.midY, privacy.frame.midY, accuracy: 2, "les liens de l'offre sont empilés")
        let renewal = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Renouvelé")).firstMatch
        if renewal.exists { XCTAssertGreaterThan(renewal.frame.height, 28, "la phrase du renouvellement est coupée") }
        press("Fermer")
        XCTAssertTrue(send.waitForExistence(timeout: 10))

        // Tout est encore là après avoir fermé l'app.
        app.terminate()
        app.launch()
        XCTAssertTrue(send.waitForExistence(timeout: 30))
        keep("rouverte")

        app.swipeUp()
        press("Corriger")
        press("Annuler le dernier versement")
        XCTAssertTrue(slider.waitForExistence(timeout: 10))
        XCTAssertFalse(send.exists)
        keep("annulee")
        app.swipeUp()
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Il vous reste 2 quittances")).firstMatch.exists)
    }
}
