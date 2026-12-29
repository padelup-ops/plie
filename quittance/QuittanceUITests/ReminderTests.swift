import XCTest

/// Le rappel, comme on le vit : on l'allume, iOS demande l'autorisation, la notification arrive, on la touche.
final class ReminderTests: XCTestCase {
    @MainActor
    func testReminderArrivesAndOpensItsMonth() {
        continueAfterFailure = false
        let app = XCUIApplication()
        // Un bail inventé, sur les réglages ouverts. Le rappel du mois part au bout de quelques secondes.
        app.launchArguments = ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR", "-shot", "rappel"]
        app.launch()
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")

        func keep(_ name: String, _ screenshot: XCUIScreenshot) {
            let shot = XCTAttachment(screenshot: screenshot)
            shot.name = name
            shot.lifetime = .keepAlways
            add(shot)
        }
        func text(_ words: String, in app: XCUIApplication) -> XCUIElement {
            app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", words)).firstMatch
        }

        let toggle = app.switches["Me prévenir quand le loyer est attendu"].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 60))
        toggle.coordinate(withNormalizedOffset: .init(dx: 0.93, dy: 0.5)).tap()
        let alert = springboard.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 30), "iOS n'a pas demandé l'autorisation")
        keep("autorisation", XCUIScreen.main.screenshot())
        alert.buttons.element(boundBy: 1).tap()
        XCTAssertTrue(text("Prochain rappel le 5 décembre 2026", in: app).waitForExistence(timeout: 20))
        keep("rappels", app.screenshot())

        XCUIDevice.shared.press(.home)
        let banner = text("Loyer de décembre 2026", in: springboard)
        XCTAssertTrue(banner.waitForExistence(timeout: 120), "le rappel n'est pas arrivé")
        keep("notification", XCUIScreen.main.screenshot())
        banner.tap()

        // Les réglages se ferment, et le mois du rappel attend le geste.
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertTrue(app.descendants(matching: .any)["Glisser : loyer reçu"].firstMatch.waitForExistence(timeout: 30))
        XCTAssertFalse(app.navigationBars["Réglages"].exists)
        keep("ouvert", app.screenshot())
    }
}
