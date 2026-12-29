import XCTest

// Deux appuis rapides dans la vraie app, sur un simulateur iPhone : rien ne doit zoomer.
// La mesure : la largeur d'un élément fixe de l'écran, avant et après. Si la page zoome, il s'élargit.
final class DoubleAppui: XCTestCase {
    let app = XCUIApplication(bundleIdentifier: "com.padelup.carrure")
    // « avant » : la version qui a le défaut. On note ce qu'elle fait sans échouer, pour savoir que l'essai le voit.
    let before = ProcessInfo.processInfo.environment["ETAPE"] == "avant"
    var measured = 0

    func button(_ label: String) -> XCUIElement {
        app.webViews.buttons.matching(NSPredicate(format: "label CONTAINS[cd] %@", label)).firstMatch
    }

    func press(_ label: String) {
        let b = button(label)
        XCTAssertTrue(b.waitForExistence(timeout: 20), "bouton introuvable : \(label)")
        b.tap()
    }

    func snap(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name
        shot.lifetime = .keepAlways
        add(shot)
    }

    // Double appui en un point de l'écran ; `fixed` est l'élément qui sert de règle.
    func probe(_ place: String, x: CGFloat, y: CGFloat, fixed: String) {
        let ruler = button(fixed)
        guard ruler.waitForExistence(timeout: 10) else { return XCTFail("\(place) : \(fixed) introuvable") }
        let width = ruler.frame.width
        app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: x, dy: y)).doubleTap()
        Thread.sleep(forTimeInterval: 1.2)
        let now = button(fixed)
        guard now.exists, width > 0 else { return XCTFail("\(place) : la règle a disparu") }
        let scale = now.frame.width / width
        measured += 1
        print(String(format: "MESURE | %@ | zoom %.2f", place, scale))
        if abs(scale - 1) > 0.02 {
            snap("zoom - \(place)")
            if !before { XCTFail("\(place) : la page a zoomé (\(scale))") }
            // On repart d'une page à sa taille pour l'essai suivant.
            app.terminate(); app.launch()
        }
    }

    func center(_ label: String) -> CGPoint {
        let f = button(label).frame
        return CGPoint(x: f.midX, y: f.midY)
    }

    func testDoubleAppui() {
        continueAfterFailure = true
        app.launchArguments = ["-AppleLanguages", "(fr)", "-AppleLocale", "fr_FR"]
        app.launch()
        press("passer les questions")
        // Selon la version, un écran « ton programme est prêt » s'affiche d'abord.
        if button("voir ma première séance").waitForExistence(timeout: 5) { press("voir ma première séance") }
        XCTAssertTrue(button("choisir une autre séance").waitForExistence(timeout: 20))
        snap("aujourd'hui")
        let size = app.frame.size

        // Du texte et des cartes, là où un appui ne fait rien.
        for (name, y) in [("titre", 0.11), ("carte de la séance", 0.24), ("liste des exercices", 0.42)] {
            probe("Aujourd'hui, \(name)", x: size.width * 0.3, y: size.height * y, fixed: "nutrition")
        }
        press("progrès")
        probe("Progrès", x: size.width * 0.35, y: size.height * 0.4, fixed: "nutrition")

        // Le geste du quotidien : appuyer vite deux fois sur « + » pendant une séance.
        if !button("terminer").exists {
            press("aujourd'hui")
            press("commencer")
        }
        XCTAssertTrue(button("terminer").waitForExistence(timeout: 20))
        snap("séance")
        for label in ["charge, série 1 +", "répétitions, série 1 +"] {
            guard button(label).exists else { continue }
            let p = center(label)
            probe("Séance, bouton « \(label) »", x: p.x, y: p.y, fixed: "terminer")
        }
        snap("fin")
        XCTAssertGreaterThanOrEqual(measured, 5, "trop peu de mesures")
    }
}
