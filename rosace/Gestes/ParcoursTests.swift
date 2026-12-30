import XCTest

// Le tour complet de l'appli, le même sur l'iPhone Duo ouvert, fermé, l'iPhone et l'iPad : chaque écran, chaque champ du
// détail, chaque fenêtre, et ce que le système ouvre par-dessus (photos, partage, fichiers, autorisations).
// Une vérification qui échoue n'arrête pas les autres. Les images vont dans /tmp/rosace-gestes, avec le nom de l'écran.
// `-essai nom` : les exemples et la date du 28 décembre 2026, mais une appli qui se comporte comme en vrai.

final class ParcoursTests: XCTestCase {
    private var app: XCUIApplication!
    private var kind = "ecran"
    private var wide = false
    private var count = 0

    override func setUp() {
        continueAfterFailure = true
    }

    // MARK: Outils

    private func open(_ name: String?, _ extra: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(fr)"] + (name.map { ["-essai", $0] } ?? []) + extra
        app.launch()
        XCTAssertTrue(app.buttons.firstMatch.waitForExistence(timeout: 25), "l'appli doit s'ouvrir")
        measure()
    }

    private func measure() {
        let size = app.windows.firstMatch.frame.size
        wide = size.width >= 700
        let long = max(size.width, size.height), short = min(size.width, size.height)
        if UIDevice.current.userInterfaceIdiom == .pad { kind = "ipad" }
        else if short >= 600 { kind = size.width > size.height ? "duo-ouvert" : "duo-ouvert-droit" }
        else if short >= 430 && long / short < 1.75 { kind = "duo-ferme" }
        else { kind = "iphone" }
    }

    /// L'image est prise de l'extérieur par tools/parcours.sh (l'écran intérieur du Duo sort noir depuis un essai) : on dépose
    /// une demande, et l'on attend qu'elle soit servie.
    private func picture(_ name: String) {
        let folder = URL(fileURLWithPath: "/tmp/rosace-gestes")
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let wish = folder.appendingPathComponent("tour-" + kind + "-" + name + ".want")
        try? Data().write(to: wish)
        for _ in 0..<80 {
            if !FileManager.default.fileExists(atPath: wish.path) { return }
            usleep(100_000)
        }
        try? FileManager.default.removeItem(at: wish)
    }

    /// Un champ de texte, par son nom.
    private func field(_ name: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "(elementType == %lu OR elementType == %lu) AND (label BEGINSWITH %@ OR placeholderValue BEGINSWITH %@)",
                                                             XCUIElement.ElementType.textView.rawValue, XCUIElement.ElementType.textField.rawValue, name, name)).firstMatch
    }

    /// Ce que l'écran contient, dans le journal : pour comprendre un élément introuvable.
    private func dump(_ what: String) {
        let lines = app.debugDescription.split(separator: "\n").filter { $0.contains("label:") || $0.contains("value:") || $0.contains("Text") }
        for line in lines.prefix(90) { print("NOTE \(kind) \(what) | " + line.trimmingCharacters(in: .whitespaces).prefix(170)) }
    }

    /// Un bouton dont le nom commence par ce texte.
    private func starts(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", text)).firstMatch
    }

    private func has(_ text: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// Amène l'élément à l'écran en faisant défiler le détail, puis le touche.
    @discardableResult
    private func touch(_ element: XCUIElement, _ what: String, line: UInt = #line) -> Bool {
        guard element.waitForExistence(timeout: 4) else {
            XCTFail("introuvable : " + what, line: line)
            picture("absent-" + String(line))
            dump(what)
            return false
        }
        reveal(element)
        guard element.isHittable else {
            XCTFail("hors d'atteinte : " + what, line: line)
            picture("cache-" + String(line))
            return false
        }
        element.tap()
        return true
    }

    /// Fait défiler jusqu'à montrer l'élément : le volet de droite s'il s'y trouve (écran large), sinon la page.
    private func reveal(_ element: XCUIElement) {
        let window = app.windows.firstMatch.frame
        for turn in 0..<8 {
            let frame = element.frame, low = window.maxY - keyboardHeight - 40
            if element.isHittable, frame.maxY < low + 36 { return }
            let up = frame.midY > low * 0.5
            let lists = app.scrollViews.allElementsBoundByIndex.filter {
                $0.frame.height > 150 && $0.frame.minX - 2 <= frame.midX && $0.frame.maxX + 2 >= frame.midX
            }
            if turn % 2 == 0, let list = lists.last {
                if up { list.swipeUp(velocity: .slow) } else { list.swipeDown(velocity: .slow) }
            } else if let list = lists.last {
                let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: up ? 0.6 : 0.3))
                from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: up ? -180 : 180)))
            }
            usleep(500_000)
            if turn < 2 { print("NOTE \(kind) défilement \(turn) (\(lists.count) listes) : \(Int(frame.minY)) -> \(Int(element.frame.minY))") }
        }
    }

    private var keyboard: Bool { app.keyboards.firstMatch.exists }
    private var keyboardHeight: CGFloat { app.keyboards.firstMatch.exists ? app.keyboards.firstMatch.frame.height : 0 }

    private func hideKeyboard() {
        guard keyboard else { return }
        let done = app.keyboards.buttons.matching(NSPredicate(format: "label IN %@", ["Terminé", "Done", "OK", "Return", "Retour", "return", "retour", "done", "terminé"])).firstMatch
        if done.exists { done.tap() }
        usleep(500_000)
    }

    /// Les textes coupés et les cibles trop petites que le système repère : notés, sans faire échouer l'essai.
    private func audit(_ name: String) {
        guard #available(iOS 17.0, *) else { return }
        try? app.performAccessibilityAudit(for: [.textClipped]) { issue in
            print("NOTE audit \(self.kind) \(name) : \(issue.compactDescription) — \(issue.element?.label ?? "?") \(issue.element.map { "\($0.frame)" } ?? "")")
            return true
        }
    }

    /// La question du système (rappels, position, calendrier) : on accepte.
    private func accept() {
        let board = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let yes = board.buttons.matching(NSPredicate(format: "label IN %@", ["Autoriser", "Allow", "Allow While Using App", "Autoriser lorsque l’app est active", "OK"])).firstMatch
        if yes.waitForExistence(timeout: 5) {
            picture("question-du-systeme")
            yes.tap()
            sleep(1)
        }
    }

    // MARK: Les essais

    /// Le défaut signalé : toucher la date d'une échéance, sur l'écran ouvert.
    func testDateDUneEcheance() {
        open("echeances")
        guard touch(app.buttons["Nouvelle échéance"], "le + des échéances") else { return }
        let title = field("Titre")
        XCTAssertTrue(title.waitForExistence(timeout: 4), "le détail doit s'ouvrir")
        sleep(1)
        picture("echeance-1-clavier")
        app.typeText("Assurance auto\n")
        sleep(1)
        XCTAssertFalse(keyboard, "« retour » doit fermer le clavier")
        guard touch(starts("Date, "), "la date") else { return }
        sleep(2)
        let next = app.buttons["Mois suivant"]
        XCTAssertTrue(next.exists && next.isHittable, "le calendrier doit rester ouvert")
        picture("echeance-2-calendrier")
        touch(next, "le mois suivant")
        sleep(1)
        touch(app.buttons["15 février 2027"], "le 15 février")
        sleep(1)
        XCTAssertFalse(next.exists, "choisir un jour doit refermer le calendrier")
        XCTAssertTrue(starts("Date, ").label.contains("15 févr. 2027"), "la date choisie doit s'afficher : \(starts("Date, ").label)")
        picture("echeance-3-choisie")
        touch(app.buttons["Enregistrer"], "Enregistrer")
        sleep(1)
        XCTAssertTrue(starts("Assurance auto").exists, "l'échéance doit être dans la liste")
        XCTAssertTrue(has("15 février 2027").exists, "avec sa date")
        picture("echeance-4-liste")
        let boxes = app.buttons.matching(identifier: "Marquer comme fait")
        let before = boxes.count
        boxes.element(boundBy: before - 1).tap()
        sleep(3)
        XCTAssertLessThan(boxes.count, before + 1)
        picture("echeance-5-cochee")
    }

    /// Un rendez-vous du début à la fin : tous les champs, puis on le rouvre.
    func testRendezVousComplet() {
        open("mois")
        guard touch(app.buttons["Nouveau rendez-vous"].firstMatch, "le + du calendrier") else { return }
        sleep(1)
        app.typeText("Concert\n")
        sleep(1)
        touch(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Début, ")).element(boundBy: 0), "le jour du début")
        sleep(1)
        picture("rdv-1-jour")
        touch(app.buttons["Mois suivant"], "le mois suivant")
        sleep(1)
        touch(app.buttons["8 janvier 2027"], "le 8 janvier")
        sleep(1)
        touch(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Début, ")).element(boundBy: 1), "l'heure du début")
        sleep(1)
        touch(app.buttons["21 h"], "21 h")
        touch(app.buttons["30 min"], "30 min")
        sleep(1)
        picture("rdv-2-heure")
        touch(app.buttons["OK"], "OK")
        sleep(1)
        XCTAssertTrue(app.buttons["Début, 21:30"].exists, "le début à 21:30")
        XCTAssertTrue(app.buttons["Fin, 22:30"].exists, "la fin suit d'une heure")
        touch(app.buttons["Fin, 22:30"], "l'heure de fin")
        sleep(1)
        touch(app.buttons["0 h"], "0 h")
        touch(app.buttons["OK"], "OK")
        sleep(1)
        XCTAssertTrue(app.buttons["Fin, 00:30"].exists, "la fin à 0:30")
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Fin, ", "9 janv.")).firstMatch.exists, "le lendemain")
        picture("rdv-3-nuit")

        touch(starts("Répéter"), "Répéter")
        sleep(1)
        picture("rdv-4-repeter")
        touch(app.buttons["Chaque semaine"], "Chaque semaine")
        sleep(1)
        touch(app.buttons["Jusqu’au, Sans fin"], "Jusqu'au")
        sleep(1)
        picture("rdv-5-jusquau")
        touch(app.buttons["Mois suivant"], "le mois suivant")
        sleep(1)
        touch(app.buttons["26 février 2027"], "le 26 février")
        sleep(1)
        touch(starts("Rappel"), "Rappel")
        sleep(1)
        touch(app.buttons["10 minutes avant"], "10 minutes avant")
        accept()
        picture("rdv-6-rappel")

        touch(app.buttons["# Ajouter un tag"], "les tags")
        sleep(1)
        picture("rdv-7-tags")
        touch(app.buttons["Choisir un emoji"], "les emojis")
        sleep(1)
        picture("rdv-8-emojis")
        touch(app.buttons["🎬"], "un emoji")
        sleep(1)
        let line = field("Ajouter un objet")
        if touch(line, "Ajouter un objet") {
            app.typeText("Billets\nJumelles\n")
            sleep(1)
            XCTAssertTrue(has("Jumelles").exists)
            picture("rdv-9-a-emporter")
        }
        let link = field("Lien")
        if touch(link, "le lien") { app.typeText("exemple.fr/billet\n") }
        sleep(1)
        picture("rdv-10-lien")
        touch(app.buttons["Enregistrer"], "Enregistrer")
        sleep(1)
        XCTAssertTrue(has("janvier 2027").exists, "le calendrier doit aller au mois du rendez-vous")
        picture("rdv-11-mois")

        // Le rouvrir : par la liste, au jour du 15 janvier.
        app.buttons["Liste"].firstMatch.tap()
        sleep(1)
        let row = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Concert")).element(boundBy: 1)
        if touch(row, "le deuxième concert") {
            sleep(1)
            picture("rdv-12-rouvert")
            XCTAssertTrue(app.buttons["Début, 21:30"].exists, "l'heure est gardée")
            touch(starts("Retirer seulement ce jour"), "retirer un seul jour")
            sleep(1)
            picture("rdv-13-un-jour-en-moins")
        }
    }

    /// Le trajet, le lieu, l'heure de départ.
    func testTrajet() {
        open("detail")
        XCTAssertTrue(app.buttons["Enregistrer"].waitForExistence(timeout: 6))
        sleep(1)
        picture("detail-1")
        audit("detail")
        let depart = app.buttons["8:40"].firstMatch
        if touch(depart, "l'heure de départ") {
            sleep(1)
            picture("detail-2-depart")
            touch(app.buttons["7 h"], "7 h")
            touch(app.buttons["OK"], "OK")
        }
        for mode in ["Voiture", "À pied", "Vélo", "Transports"] { touch(app.buttons[mode], mode) }
        sleep(1)
        picture("detail-3-trajet")
        let note = field("Notes")
        if touch(note, "les notes") {
            app.typeText("Entrée B")
            sleep(1)
            picture("detail-4-note-clavier")
            XCTAssertTrue(keyboard, "le clavier doit être là")
            XCTAssertLessThan(note.frame.maxY, app.windows.firstMatch.frame.maxY - keyboardHeight + 4, "le champ doit rester au-dessus du clavier")
        }
    }

    /// Quitter un détail modifié ne perd rien sans le dire.
    func testChangementsNonEnregistres() {
        open("liste")
        let first = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Aquarium")).firstMatch
        guard touch(first, "un rendez-vous") else { return }
        XCTAssertTrue(app.buttons["Enregistrer"].waitForExistence(timeout: 4))
        sleep(1)
        let title = field("Titre")
        // Toucher à droite du titre met le curseur à la fin, comme partout sur l'iPhone.
        guard title.waitForExistence(timeout: 4) else { XCTFail("le titre"); return }
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.96, dy: 0.5)).tap()
        sleep(1)
        app.typeText(" et goûter\n")
        sleep(1)
        XCTAssertEqual("\(title.value ?? "")", "Aquarium en famille et goûter", "le texte s'ajoute à la fin")
        if wide {
            let other = app.buttons.matching(NSPredicate(format: "label CONTAINS %@ OR label CONTAINS %@", "Courses en famille", "Figurine")).firstMatch
            if other.waitForExistence(timeout: 3) { other.tap() }
        } else {
            app.buttons["Annuler"].tap()
        }
        sleep(1)
        picture("question-1")
        XCTAssertTrue(app.buttons["Ne pas garder"].exists, "l'appli doit demander quoi faire des changements")
        touch(app.buttons["Continuer à modifier"], "Continuer à modifier")
        sleep(1)
        XCTAssertTrue("\(title.value ?? "")".contains("goûter"), "le texte doit être toujours là")
        app.buttons["Annuler"].tap()
        sleep(1)
        touch(app.buttons["Enregistrer"].firstMatch.exists ? app.buttons.matching(identifier: "Enregistrer").allElementsBoundByIndex.last! : app.buttons["Enregistrer"], "Enregistrer")
        sleep(1)
        XCTAssertFalse(app.buttons["Annuler"].exists, "le détail doit être refermé")
        XCTAssertTrue(has("goûter").exists, "et le changement gardé")
        picture("question-2-garde")
        // Sans changement, « Annuler » ne demande rien.
        touch(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "goûter")).firstMatch, "le même")
        sleep(1)
        app.buttons["Annuler"].tap()
        sleep(1)
        XCTAssertFalse(app.buttons["Ne pas garder"].exists)
        XCTAssertFalse(app.buttons["Annuler"].exists)
    }

    /// Changer la taille du texte pendant une saisie ne l'efface pas (écran large : les deux sont visibles).
    func testTexteAgrandiPendantLaSaisie() {
        open("accueil")
        guard wide else { return }
        touch(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Aquarium")).firstMatch, "un rendez-vous")
        sleep(1)
        let title = field("Titre")
        guard touch(title, "le titre") else { return }
        app.typeText(" bis\n")
        app.buttons["Taille du texte"].tap()
        sleep(2)
        let again = field("Titre")
        XCTAssertTrue("\(again.value ?? "")".contains("bis"), "la saisie doit survivre")
        picture("grand-texte")
        audit("grand texte")
    }

    /// Ce que le système ouvre par-dessus l'appli doit rester ouvert, et se refermer proprement.
    func testFenetresDuSysteme() {
        open("reglages")
        if touch(app.buttons["Exporter une sauvegarde"], "Exporter") {
            sleep(3)
            picture("systeme-1-partage")
            let sheet = app.otherElements["ActivityListView"].firstMatch
            XCTAssertTrue(sheet.exists || app.collectionViews.firstMatch.exists, "la feuille de partage doit rester ouverte")
            let close = app.buttons.matching(NSPredicate(format: "label IN %@", ["Fermer", "Close", "close"])).firstMatch
            if close.exists { close.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.05)).tap() }
            sleep(2)
            picture("systeme-2-apres")
        }
        app.terminate()

        open("reglages")
        if touch(app.buttons["Importer une sauvegarde"], "Importer") {
            let again = starts("Toucher encore")
            XCTAssertTrue(again.waitForExistence(timeout: 2), "remplacer le carnet doit demander confirmation")
            again.tap()
            sleep(4)
            picture("systeme-3-fichiers")
            let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["Annuler", "Cancel"])).firstMatch
            XCTAssertTrue(cancel.exists, "le choix du fichier doit rester ouvert")
            if cancel.exists { cancel.tap() }
            sleep(1)
        }
        app.terminate()

        open("detail")
        if touch(starts("Billet, plan"), "ajouter une image") {
            sleep(4)
            picture("systeme-4-photos")
            let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH %@ OR label BEGINSWITH %@", "Photo", "photo")).firstMatch
            print("NOTE photos : \(photo.exists), boutons \(app.buttons.allElementsBoundByIndex.prefix(60).map(\.label))")
            let cancel = app.buttons.matching(NSPredicate(format: "label IN %@", ["Annuler", "Cancel", "Fermer", "Close"])).allElementsBoundByIndex.last
            if photo.exists {
                photo.tap()
                sleep(1)
                let add = app.buttons.matching(NSPredicate(format: "label IN %@", ["Ajouter", "Add", "Terminé", "Done"])).allElementsBoundByIndex.last
                add?.tap()
                sleep(3)
                picture("systeme-5-photo-ajoutee")
            } else { cancel?.tap() }
        }
        app.terminate()

        open("scan")
        picture("systeme-6-scan")
        if touch(starts("Choisir une image"), "choisir une image") {
            sleep(4)
            picture("systeme-7-scan-photos")
        }
    }

    /// Chaque écran et chaque fenêtre, avec les textes coupés que le système repère.
    func testTousLesEcrans() {
        look(["accueil", "boite", "mois", "images", "semaine", "liste", "tags", "taches", "notes", "echeances", "scan"])
    }

    func testToutesLesFenetres() {
        look(["saisie", "reglages", "calendriers", "filtre", "choix-mois", "pave-dates", "anniversaires", "jour", "image",
              "nouvelle-tache", "nouvelle-note", "vide"])
    }

    private func look(_ names: [String]) {
        for name in names {
            open(name)
            sleep(2)
            picture("ecran-" + name)
            audit(name)
            XCTAssertEqual(app.state, .runningForeground, name)
        }
    }

    /// Le Duo ouvert tenu droit (669 x 951) : son simulateur ne se tourne pas, on dessine donc l'appli à cette taille sur l'iPad.
    func testDuoOuvertTenuDroit() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        for name in ["accueil", "mois", "liste", "detail", "echeances", "reglages", "saisie", "jour", "roue"] {
            open(name, ["-taille", "669x951"])
            sleep(2)
            picture("duo-droit-" + name)
            XCTAssertEqual(app.state, .runningForeground, name)
        }
    }

    /// Chaque secteur de la rosace mène là où il le dit.
    func testTousLesSecteurs() {
        open("accueil")
        let places: [(String, String)] = [("Liste", "Choisir le mois"), ("Semaine", "Choisir le mois"), ("Mois", "Choisir le mois"),
                                          ("Par tag", "Choisir le mois"), ("Boîte", "Saisie rapide"), ("Tâches et notes", "Nouvelle tâche"),
                                          ("Échéances", "Nouvelle échéance"), ("Accueil", "Taille du texte"), ("Scan", "Scanner un document"),
                                          ("Dates", "Voir ce jour")]
        for (sector, proof) in places {
            guard touch(app.buttons["Ouvrir la rosace"], "le bouton rond") else { return }
            sleep(1)
            // La colonne du grand écran porte des noms semblables : on prend celui qui est dans la rosace, autour de son moyeu.
            let hub = app.buttons["Fermer"].firstMatch.frame
            let found = app.buttons.matching(identifier: sector).allElementsBoundByIndex
                .map { ($0, hypot($0.frame.midX - hub.midX, $0.frame.midY - hub.midY)) }
                .filter { $0.1 < 175 }
                .min { $0.1 < $1.1 }?.0
            guard let found else { XCTFail("secteur absent : " + sector); picture("secteur-absent"); app.buttons["Fermer"].firstMatch.tap(); continue }
            found.tap()
            sleep(1)
            XCTAssertTrue(starts(proof).exists, "« \(sector) » doit mener à son écran (\(proof))")
            if !starts(proof).exists { picture("secteur-" + sector) }
        }
        let close = app.buttons["Fermer"].firstMatch
        if close.exists { close.tap() }
    }

    /// Le pavé de dates mène au jour tapé, dans la liste comme dans le mois.
    func testPaveDeDates() {
        open("liste")
        guard touch(app.buttons["Ouvrir la rosace"], "le bouton rond") else { return }
        sleep(1)
        touch(app.buttons["Dates"].firstMatch, "Dates")
        sleep(1)
        for key in ["0", "1", "1", "2"] { app.buttons[key].firstMatch.tap() }
        picture("pave-dates-1")
        touch(app.buttons["Voir ce jour"], "Voir ce jour")
        sleep(1)
        XCTAssertTrue(has("12 janvier 2027").exists, "la liste doit aller au 12 janvier")
        picture("pave-dates-2-liste")
    }

    /// Chaque longue page doit suivre le doigt. On essaie deux gestes, pour savoir lequel ne passerait pas.
    func testDefiler() {
        for (page, mark) in [("reglages", "Langue"), ("detail", "Date et heure"), ("accueil", "En attente de confirmation")] {
            open(page)
            let text = app.staticTexts[mark].firstMatch
            guard text.waitForExistence(timeout: 5) else { XCTFail("repère absent : " + mark); dump(page); continue }
            let start = text.frame
            let list = app.scrollViews.allElementsBoundByIndex.filter {
                $0.frame.height > 150 && $0.frame.minX - 2 <= start.midX && $0.frame.maxX + 2 >= start.midX
            }.last
            guard let list else { XCTFail("aucune liste sur " + page); dump(page); continue }
            print("NOTE \(kind) \(page) : liste \(list.frame), repère \(Int(start.minY))")
            list.swipeUp()
            sleep(1)
            let first = text.exists ? text.frame.minY : -10_000
            picture("defiler-" + page)
            list.swipeDown()
            sleep(1)
            let back = text.exists ? text.frame.minY : -10_000
            let from = list.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
            from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -200)))
            sleep(1)
            let second = text.exists ? text.frame.minY : -10_000
            print("NOTE \(kind) \(page) : balayage \(Int(start.minY)) -> \(Int(first)), retour \(Int(back)), doigt -> \(Int(second))")
            XCTAssertLessThan(first, start.minY - 60, page + " doit défiler quand on balaie")
            XCTAssertLessThan(second, back - 60, page + " doit suivre le doigt")
            app.terminate()
        }
    }

    /// Le pavé virtuel : il déplace le pointeur, clique, et se ferme.
    func testPaveVirtuel() {
        open("mois")
        guard touch(app.buttons["Ouvrir la rosace"], "le bouton rond") else { return }
        sleep(1)
        app.buttons["Pavé virtuel"].tap()
        sleep(1)
        let pad = app.descendants(matching: .any)["Pavé tactile"].firstMatch
        XCTAssertTrue(pad.waitForExistence(timeout: 3), "le second appui doit ouvrir le pavé")
        picture("pave-1")
        guard pad.exists else { return }
        let middle = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.02, thenDragTo: middle.withOffset(CGVector(dx: -20, dy: 20)))
        sleep(1)
        middle.tap()
        sleep(1)
        picture("pave-2-clic")
        app.buttons["Fermer le pavé"].tap()
        sleep(2)
        picture("pave-3-ferme")
        XCTAssertFalse(pad.exists, "le pavé doit se fermer")
    }

    /// Choisir plusieurs lignes, les marquer, en supprimer.
    func testSelection() {
        open("liste")
        guard touch(app.buttons["Sélection"], "Sélection") else { return }
        sleep(1)
        let rows = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Aquarium"))
        rows.firstMatch.tap()
        sleep(1)
        picture("selection-1")
        audit("selection")
        XCTAssertTrue(has("1 sélectionné(s)").exists)
        touch(app.buttons["Supprimer"], "Supprimer")
        sleep(1)
        XCTAssertTrue(has("1 sélectionné(s)").exists, "supprimer demande un second toucher")
        touch(app.buttons["Supprimer ?"], "Supprimer ?")
        sleep(1)
        XCTAssertFalse(rows.firstMatch.exists, "la ligne doit être partie")
        picture("selection-2")
    }

    /// La saisie rapide, puis la recherche sans accent.
    func testSaisieEtRecherche() {
        open("saisie")
        sleep(1)
        picture("saisie-1")
        XCTAssertTrue(keyboard, "le curseur doit être dans le champ")
        app.typeText("Réunion demain 15h")
        sleep(1)
        picture("saisie-2")
        touch(app.buttons["RDV"].firstMatch, "RDV")
        sleep(1)
        app.typeText("reunion")
        sleep(1)
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Réunion")).firstMatch.exists, "trouvée sans l'accent")
        picture("saisie-3-recherche")
    }

    /// Tourner l'appareil pendant qu'on écrit (Duo ouvert et iPad ; un iPhone reste droit).
    func testTourner() {
        open("accueil")
        guard wide else { return }
        touch(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Aquarium")).firstMatch, "un rendez-vous")
        sleep(1)
        let title = field("Titre")
        guard touch(title, "le titre") else { return }
        app.typeText(" ter\n")
        let before = XCUIDevice.shared.orientation, size = app.windows.firstMatch.frame.size
        var turned = false
        for (name, side) in [("droit", UIDeviceOrientation.portrait), ("gauche", .landscapeLeft), ("droite", .landscapeRight)] {
            XCUIDevice.shared.orientation = side
            sleep(3)
            measure()
            turned = turned || app.windows.firstMatch.frame.size != size
            picture("tourne-" + name)
            let again = field("Titre")
            XCTAssertTrue("\(again.value ?? "")".contains("ter"), "\(name) : la saisie doit survivre")
        }
        print("NOTE \(kind) tourné pour de vrai : \(turned)")
        for name in turned ? ["accueil", "mois", "reglages"] : [] {
            XCUIDevice.shared.orientation = .portrait
            open(name)
            sleep(2)
            measure()
            picture("droit-" + name)
        }
        XCUIDevice.shared.orientation = before == .unknown ? .portrait : before
    }

    /// Un vrai premier lancement : présentation, carnet vide, un rendez-vous, puis l'appli quittée et rouverte.
    func testPremierLancementEtMemoire() {
        open(nil)
        let skip = app.buttons["Passer"]
        if skip.waitForExistence(timeout: 6) { skip.tap() }
        sleep(2)
        let empty = app.buttons["Commencer vide"]
        if empty.exists { empty.tap() }
        sleep(1)
        picture("vrai-1-accueil")
        guard touch(app.buttons["Ouvrir la rosace"], "le bouton rond") else { return }
        sleep(1)
        touch(app.buttons["Tâche"].firstMatch, "Tâche")
        sleep(1)
        XCTAssertTrue(keyboard, "le clavier doit s'ouvrir sur le titre")
        app.typeText("Tâche d'essai\n")
        touch(app.buttons["Enregistrer"], "Enregistrer")
        XCUIDevice.shared.press(.home)               // tout de suite : ce qui vient d'être noté ne doit pas se perdre
        sleep(2)
        app.terminate()
        open(nil)
        sleep(2)
        XCTAssertFalse(app.buttons["Passer"].exists, "la présentation ne revient pas")
        XCTAssertTrue(has("Tâche d'essai").exists || has("Tâche d’essai").exists, "la tâche doit être encore là")
        picture("vrai-2-rouvert")
    }
}
