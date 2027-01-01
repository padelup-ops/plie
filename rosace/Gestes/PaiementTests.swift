import StoreKitTest
import XCTest

// Le Pass acheté comme le fait une personne : ouvrir la fenêtre, toucher « Débloquer », payer sur la feuille d'Apple,
// puis rouvrir l'appli. La boutique est celle d'essai (Rosace.storekit) : aucun compte, aucun paiement.
// Les images vont dans /tmp/rosace-gestes ; ce qu'affiche la feuille d'Apple, dans paiement.txt.

final class PaiementTests: XCTestCase {
    private let folder = URL(fileURLWithPath: "/tmp/rosace-gestes")
    private var session: SKTestSession?
    private var notes = ""

    override func setUp() {
        continueAfterFailure = false
        let shop = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Rosace.storekit")
        session = try? SKTestSession(contentsOf: shop)
        session?.resetToDefaultState()
        session?.clearTransactions()
        note("boutique d'essai ouverte par l'essai : \(session != nil)")
    }

    override func tearDown() {
        try? notes.write(to: folder.appendingPathComponent("paiement.txt"), atomically: true, encoding: .utf8)
    }

    private func note(_ text: String) {
        notes += text + "\n"
        print("ETAPE " + text)
    }

    private func picture(_ name: String) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: folder.appendingPathComponent(name + ".png"))
    }

    private func open() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(fr)", "-shot", "pass+boutique"]
        app.launch()
        return app
    }

    /// La feuille de paiement n'appartient pas à l'appli : selon la version d'iOS, l'un de ces programmes l'affiche.
    private func places(_ app: XCUIApplication) -> [XCUIApplication] {
        [app] + ["com.apple.springboard", "com.apple.ios.StoreKitUIService", "com.apple.StoreKitUISceneService",
                 "com.apple.InAppPurchaseUIService", "com.apple.PassbookUIService"].map { XCUIApplication(bundleIdentifier: $0) }
    }

    private func press(_ labels: [String], in app: XCUIApplication, within seconds: TimeInterval) -> String? {
        let wanted = NSPredicate(format: "label IN[c] %@", labels)
        let end = Date().addingTimeInterval(seconds)
        while Date() < end {
            for place in places(app) where place.state == .runningForeground || place.state == .runningBackground {
                let button = place.buttons.matching(wanted).firstMatch
                if button.exists, button.isHittable {
                    let label = button.label
                    button.tap()
                    return label
                }
            }
            usleep(400_000)
        }
        return nil
    }

    func testPayerPuisRouvrir() {
        var app = open()
        let buy = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Débloquer pour")).firstMatch
        XCTAssertTrue(buy.waitForExistence(timeout: 25), "le prix de la boutique doit s'afficher")
        note("bouton : \(buy.label)")
        XCTAssertTrue(buy.label.contains("1,99"))
        sleep(1)
        picture("paiement-1-fenetre")
        buy.tap()
        sleep(4)
        picture("paiement-2-feuille")
        for place in places(app) where place.state == .runningForeground {
            notes += "\n=== \(place)\n" + String(place.debugDescription.prefix(9000)) + "\n"
        }

        let paid = press(["Purchase", "Buy", "Acheter", "Confirm", "Confirmer", "Payer", "Achat"], in: app, within: 12)
        note("bouton de la feuille d'Apple : \(paid ?? "introuvable")")
        if paid == nil {                                  // pas lisible : on touche là où il est, en bas au milieu
            for height in [0.93, 0.90, 0.87] {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: height)).tap()
                sleep(2)
            }
        }
        sleep(3)
        picture("paiement-3-paye")
        let closed = press(["OK", "Done", "Terminé"], in: app, within: 8)
        note("message d'Apple refermé : \(closed ?? "aucun")")
        sleep(2)
        picture("paiement-4-apres")

        app.terminate()
        app = open()
        let thanks = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Tout est débloqué")).firstMatch
        let kept = thanks.waitForExistence(timeout: 20)
        picture("paiement-5-rouverte")
        note("appli rouverte, Pass toujours là : \(kept)")
        XCTAssertTrue(kept, "payé puis rouvert, le Pass doit être là")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Débloquer")).firstMatch.exists)
    }
}
