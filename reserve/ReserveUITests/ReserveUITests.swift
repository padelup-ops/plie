import StoreKitTest
import XCTest

/// Les gestes de tous les jours, au 28 décembre 2026, dans un stockage à part.
final class ReserveUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() {
        continueAfterFailure = false
        app = XCUIApplication()
    }

    private func launch(_ mode: String, _ options: String...) {
        app.launchArguments = ["-essai", mode, "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"] + options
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
        type(amount)
        if let label {
            let field = app.textFields["libelle"]
            field.tap()
            field.typeText(label + "\n")   // « OK » referme le clavier : le pavé revient
            XCTAssertTrue(any("touche-1").waitForExistence(timeout: 5))
        }
    }

    /// Tape un montant sur le pavé de l'app.
    private func type(_ amount: String) {
        XCTAssertTrue(any("montant").waitForExistence(timeout: 5))
        for key in amount { any("touche-\(key == "," ? "Virgule" : String(key))").tap() }
    }

    private var typedAmount: String {
        (any("montant").value as? String ?? "").replacingOccurrences(of: "[\u{00A0}\u{202F}]", with: " ", options: .regularExpression)
    }

    /// Garde une image de l'écran dans les résultats, pour la relire.
    private func keepScreenshot(_ name: String) {
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    /// La promesse du produit, de bout en bout : saisir 1 000 €, lire 258 € et 742 €, retrouver, modifier, supprimer.
    func testDuPremierLancementALaSuppression() {
        launch("neuf", "-lent")
        onboardAsConsultant()

        add("1000", label: "Logo")
        XCTAssertEqual(label(any("promesse")), "Sur ces 1 000 €, mets 258 € de côté, il te reste 742 € vraiment à toi.")
        app.buttons["enregistrer"].tap()
        XCTAssertTrue(any("confirmation").waitForExistence(timeout: 5))
        keepScreenshot("confirmation")
        XCTAssertEqual(label(any("mettre-de-cote")), "À mettre de côté ce mois-ci : 258 €")
        XCTAssertTrue(label(any("vraiment-a-toi")).hasPrefix("Vraiment à toi : 742 €"))

        // L'abonnement s'ouvre après ce premier calcul, une seule fois.
        XCTAssertTrue(any("abonnement").waitForExistence(timeout: 20))
        XCTAssertEqual(label(any("abonnement")), "Ton premier calcul est fait")
        app.buttons["Fermer"].tap()
        XCTAssertTrue(any("abonnement").waitForNonExistence(timeout: 5))
        XCTAssertTrue(any("confirmation").waitForNonExistence(timeout: 10), "la confirmation s'efface toute seule")

        // Les données et le profil survivent à la fermeture de l'app.
        app.terminate()
        launch("suite")
        XCTAssertEqual(label(any("mettre-de-cote")), "À mettre de côté ce mois-ci : 258 €")
        XCTAssertFalse(any("abonnement").waitForExistence(timeout: 6), "ne se rouvre pas tout seul")

        app.tabBars.buttons["Historique"].tap()
        let row = app.buttons["encaissement"].firstMatch
        XCTAssertTrue(label(row).contains("Logo"))
        row.tap()
        XCTAssertTrue(any("montant").waitForExistence(timeout: 5))
        XCTAssertEqual(typedAmount, "1 000 €")
        keepScreenshot("modifier")
        type("10000")   // la première touche remplace l'ancien montant
        XCTAssertEqual(typedAmount, "10 000 €")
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
        XCTAssertEqual(typedAmount, "19,99 €")
        XCTAssertEqual(label(any("promesse")), "Sur ces 19,99 €, mets 5,16 € de côté, il te reste 14,83 € vraiment à toi.")
        any("touche-Effacer").tap()
        XCTAssertEqual(typedAmount, "19,9 €")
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
        let tax = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", "Taxe consulaire")).firstMatch
        XCTAssertTrue(tax.exists)
    }

    /// D'un mois à l'autre, avec les flèches puis en glissant.
    func testChangerDeMois() {
        app.launchArguments = ["-shot", "accueil", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        XCTAssertTrue(label(any("mettre-de-cote")).hasPrefix("À mettre de côté ce mois-ci"))
        XCTAssertFalse(app.buttons["Mois suivant"].isEnabled)
        app.buttons["Mois précédent"].tap()
        // 2 340 + 980 = 3 320 € en novembre
        XCTAssertEqual(label(any("mettre-de-cote")), "À mettre de côté en novembre : 856,56 €")
        XCTAssertTrue(label(any("vraiment-a-toi")).contains("sur 3 320 € encaissés"), label(any("vraiment-a-toi")))
        keepScreenshot("novembre")
        any("vraiment-a-toi").swipeRight()
        XCTAssertTrue(label(any("mettre-de-cote")).contains("en octobre"), label(any("mettre-de-cote")))
        any("vraiment-a-toi").swipeLeft()
        app.buttons["Mois suivant"].tap()
        XCTAssertTrue(label(any("mettre-de-cote")).contains("ce mois-ci"), label(any("mettre-de-cote")))
    }

    /// Un App Store simulé, à créer avant de lancer l'app.
    private func appStore() throws -> SKTestSession {
        let configuration = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Reserve.storekit")
        let session = try SKTestSession(contentsOf: configuration)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        return session
    }

    /// L'abonnement s'arrête : Pro se referme au retour dans l'app, et les encaissements restent.
    /// Une période dure ici dix secondes.
    func testFinDeLAbonnement() throws {
        let session = try appStore()
        session.timeRate = .oneRenewalEveryTenSeconds
        defer { session.clearTransactions() }

        launch("cinq")
        app.tabBars.buttons["Réglages"].tap()
        let discover = app.buttons["Découvrir Réserve Pro"], manage = app.buttons["Gérer mon abonnement"]
        for _ in 0..<4 where !discover.isHittable { app.swipeUp() }
        discover.tap()
        let buy = app.buttons["abonner"]
        XCTAssertTrue(buy.waitForExistence(timeout: 15))
        buy.tap()
        XCTAssertTrue(manage.waitForExistence(timeout: 20), "Pro est ouvert")

        try session.disableAutoRenewForTransaction(identifier: XCTUnwrap(session.allTransactions().last).identifier)
        for _ in 0..<8 where !discover.exists {
            XCUIDevice.shared.press(.home)
            Thread.sleep(forTimeInterval: 5)
            app.activate()
            _ = discover.waitForExistence(timeout: 3)
        }
        XCTAssertTrue(discover.exists, "Pro s'est refermé")
        app.tabBars.buttons["Accueil"].tap()
        XCTAssertTrue(label(any("vraiment-a-toi")).contains("sur 500 € encaissés"), label(any("vraiment-a-toi")))
    }

    /// Le sixième encaissement du mois mène à l'abonnement ; une fois pris, il est noté sans rien retaper.
    func testLimiteGratuitePuisAbonnement() throws {
        let session = try appStore()
        defer { session.clearTransactions() }

        launch("cinq")
        add("1000")
        XCTAssertEqual(label(any("reste-gratuit")), "Tes 5 encaissements gratuits de décembre sont utilisés.")
        XCTAssertTrue(any("promesse").exists)
        app.buttons["enregistrer"].tap()
        XCTAssertEqual(label(any("abonnement")), "Tu as utilisé tes 5 encaissements gratuits de décembre")

        let buy = app.buttons["abonner"]
        XCTAssertTrue(buy.waitForExistence(timeout: 15), "les prix sont affichés")
        XCTAssertEqual(label(buy), "Essayer 7 jours gratuitement")
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Puis 24,99")).firstMatch.exists)
        app.buttons["mensuel"].tap()
        XCTAssertEqual(label(buy), "S'abonner")
        app.buttons["annuel"].tap()
        keepScreenshot("abonnement")
        buy.tap()

        XCTAssertTrue(any("confirmation").waitForExistence(timeout: 20))
        XCTAssertTrue(label(any("vraiment-a-toi")).contains("sur 1 500 € encaissés"), label(any("vraiment-a-toi")))
    }

    /// Fermer l'abonnement n'enregistre rien et ne perd rien.
    func testLimiteGratuiteSansAbonnement() {
        launch("cinq")
        add("1000")
        app.buttons["enregistrer"].tap()
        XCTAssertTrue(any("abonnement").waitForExistence(timeout: 5))
        app.buttons["Fermer"].tap()
        XCTAssertTrue(any("abonnement").waitForNonExistence(timeout: 5))
        XCTAssertEqual(typedAmount, "1 000 €")
        app.buttons["Annuler"].tap()
        XCTAssertTrue(label(any("vraiment-a-toi")).contains("sur 500 € encaissés"), label(any("vraiment-a-toi")))
    }

    /// Sans Pro : les anciens mois sont repliés, et les réglages mènent à l'abonnement.
    func testVersionGratuite() {
        app.launchArguments = ["-shot", "historique-gratuit", "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        let older = app.buttons["anciens"]
        for _ in 0..<6 where !older.exists || !older.isHittable { app.swipeUp() }
        keepScreenshot("historique-gratuit")
        XCTAssertTrue(label(older).contains("Avant juillet 2026"), label(older))
        older.tap()
        XCTAssertEqual(label(any("abonnement")), "Retrouve tout ton historique")
        app.buttons["Fermer"].tap()
        XCTAssertTrue(any("abonnement").waitForNonExistence(timeout: 5))

        app.tabBars.buttons["Réglages"].tap()
        let restore = app.buttons["Restaurer mes achats"]
        for _ in 0..<4 where !restore.isHittable { app.swipeUp() }
        keepScreenshot("reglages-gratuit")
        app.buttons["Découvrir Réserve Pro"].tap()
        XCTAssertEqual(label(any("abonnement")), "Réserve Pro")
    }

    func testModeMixte() {
        launch("neuf", "-pro")
        onboardAsConsultant()
        app.tabBars.buttons["Réglages"].tap()
        let toggle = app.switches["Mode mixte"].firstMatch
        for _ in 0..<4 where !toggle.isHittable { app.swipeUp() }
        toggle.switches.firstMatch.exists ? toggle.switches.firstMatch.tap() : toggle.tap()
        app.tabBars.buttons["Accueil"].tap()
        add("100")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Activité")).firstMatch.waitForExistence(timeout: 5))
    }

    private func open(_ screen: String) {
        app.launchArguments = ["-shot", screen, "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
    }

    /// Activer un rappel demande l'autorisation de l'iPhone, puis annonce le prochain.
    /// iOS ne la demande qu'une fois : pour relancer cet essai chez soi, supprimer d'abord l'app du simulateur.
    func testRappels() {
        launch("neuf", "-pro", "-rappels")
        onboardAsConsultant()
        app.tabBars.buttons["Réglages"].tap()
        let week = app.switches["7 jours avant"].firstMatch
        for _ in 0..<4 where !week.isHittable { app.swipeUp() }
        XCTAssertEqual(week.value as? String, "0", "rien d'actif sans autorisation")
        week.switches.firstMatch.exists ? week.switches.firstMatch.tap() : week.tap()
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.buttons
            .matching(NSPredicate(format: "label IN %@", ["Allow", "Autoriser"])).firstMatch
        XCTAssertTrue(allow.waitForExistence(timeout: 10))
        allow.tap()
        let next = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Prochain rappel : mercredi 30 décembre")).firstMatch
        XCTAssertTrue(next.waitForExistence(timeout: 10))
        XCTAssertEqual(week.value as? String, "1")
        keepScreenshot("rappels")
    }

    /// De 30 520 € à 37 520 € en 2026 : le seuil de TVA de 37 500 € est passé, une seule fois.
    func testAlerteDeSeuil() {
        open("accueil")
        add("7000")
        app.buttons["enregistrer"].tap()
        XCTAssertEqual(label(any("alerte-seuil")), "Tu as atteint le seuil de TVA")
        keepScreenshot("alerte")
        app.buttons["Compris"].tap()
        XCTAssertTrue(any("alerte-seuil").waitForNonExistence(timeout: 5))
        add("10")
        app.buttons["enregistrer"].tap()
        XCTAssertFalse(any("alerte-seuil").waitForExistence(timeout: 4), "déjà signalé")
    }

    /// Le livre des recettes, jusqu'à la feuille de partage.
    func testExport() {
        open("historique")
        app.buttons["Exporter"].tap()
        XCTAssertTrue(label(any("export-total")).contains("15 encaissements"), label(any("export-total")))
        XCTAssertTrue(any("partager-CSV").waitForExistence(timeout: 10))
        keepScreenshot("export")
        any("partager-PDF").tap()
        let sheet = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier IN %@", ["ActivityListView", "UIActivityContentView"])).firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 20))
        keepScreenshot("partage")
    }

    /// Sans Pro, l'export et les rappels mènent à l'abonnement.
    func testExportEtRappelsSansPro() {
        open("historique-gratuit")
        app.buttons["Exporter"].tap()
        XCTAssertEqual(label(any("abonnement")), "Ton livre des recettes, prêt à envoyer")
        app.buttons["Fermer"].tap()
        XCTAssertTrue(any("abonnement").waitForNonExistence(timeout: 5))
        app.tabBars.buttons["Réglages"].tap()
        answer("Rappels")
        XCTAssertEqual(label(any("abonnement")), "Un rappel avant chaque déclaration")
    }

    /// L'audit d'accessibilité d'Apple (contraste, zones à toucher, libellés, texte agrandi) sur chaque écran.
    /// Les remarques sont écrites dans le journal ; elles sont relues, pas bloquantes.
    func testAuditAccessibilite() throws {
        continueAfterFailure = true
        for screen in ["accueil", "vide", "saisie", "historique", "reglages", "accueil-activite", "accueil-taxe", "abonnement", "export", "alerte"] {
            app.launchArguments = ["-shot", screen, "-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
            app.launch()
            try app.performAccessibilityAudit { issue in
                print("AUDIT \(screen) | \(issue.compactDescription) | \(issue.element?.label ?? "?")")
                return true
            }
        }
    }
}
