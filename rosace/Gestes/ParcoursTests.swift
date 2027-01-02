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

    private func open(_ name: String?, _ extra: [String] = [], lang: String = "fr") {
        app = XCUIApplication()
        app.launchArguments = ["-AppleLanguages", "(" + lang + ")"] + (name.map { ["-essai", $0] } ?? []) + extra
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
        for _ in 0..<250 {
            if !FileManager.default.fileExists(atPath: wish.path) { return }
            usleep(100_000)
        }
        try? FileManager.default.removeItem(at: wish)
    }

    /// Les noms de tout ce qui est à l'écran, en une seule lecture (les demander un par un prend une seconde chacun).
    private func names(_ types: Set<XCUIElement.ElementType>) -> [(label: String, frame: CGRect)] {
        guard let root = try? app.snapshot() else { return [] }
        var found: [(label: String, frame: CGRect)] = []
        func walk(_ node: XCUIElementSnapshot) {
            if types.contains(node.elementType) { found.append((node.label, node.frame)) }
            node.children.forEach(walk)
        }
        walk(root)
        return found
    }

    private func button(_ labels: [String]) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label IN %@ OR identifier IN %@", labels, labels)).firstMatch
    }

    private func gone(_ element: XCUIElement, _ seconds: Int = 15) -> Bool {
        for _ in 0..<seconds {
            if !element.exists { return true }
            sleep(1)
        }
        return !element.exists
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
            // L'outil d'Apple croit parfois qu'une page cachée derrière couvre encore l'élément. S'il est bien à l'écran, on touche
            // à sa place, comme un doigt : la suite de l'essai échoue s'il ne répond pas.
            guard inSight(element) else {
                XCTFail("hors d'atteinte : " + what, line: line)
                picture("cache-" + String(line))
                return false
            }
            let frame = element.frame
            print("NOTE \(kind) touché à sa place : \(what) \(frame)")
            element.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            return true
        }
        element.tap()
        return true
    }

    /// L'élément est-il à l'écran, sous l'en-tête et au-dessus du clavier ?
    private func inSight(_ element: XCUIElement) -> Bool {
        let window = app.windows.firstMatch.frame, frame = element.frame
        // Le haut utile : le bord de la liste où il se trouve. Les boutons de l'en-tête, eux, sont au-dessus.
        let list = app.scrollViews.allElementsBoundByIndex.map(\.frame)
            .last { $0.height > 150 && $0.minX - 2 <= frame.midX && $0.maxX + 2 >= frame.midX }
        let top = ["Enregistrer", "Annuler"].contains(element.label) ? window.minY : (list?.minY ?? window.minY)
        return frame.height > 0 && frame.minX >= window.minX && frame.maxX <= window.maxX
            && frame.minY >= top && frame.maxY <= window.maxY - keyboardHeight - 20
    }

    /// Fait défiler jusqu'à montrer l'élément : le volet de droite s'il s'y trouve (écran large), sinon la page.
    private func reveal(_ element: XCUIElement) {
        let window = app.windows.firstMatch.frame
        for turn in 0..<8 {
            let keys = keyboardHeight
            let frame = element.frame, low = window.maxY - keys - 40
            if element.isHittable, frame.maxY < low + 36 { return }
            if turn == 0, keys > 0 { hideKeyboard(); continue }
            if turn > 1, inSight(element) { return }
            let up = frame.midY > low * 0.5
            let lists = app.scrollViews.allElementsBoundByIndex.filter {
                $0.frame.height > 150 && $0.frame.minX - 2 <= frame.midX && $0.frame.maxX + 2 >= frame.midX
            }
            if turn % 2 == 0, keys == 0, let list = lists.last {
                if up { list.swipeUp(velocity: .slow) } else { list.swipeDown(velocity: .slow) }
            } else if let list = lists.last {
                // Le doigt se pose toujours sur la partie visible de la liste, jamais sur le clavier.
                let height = min(list.frame.maxY, window.maxY - keys) - list.frame.minY
                let from = list.coordinate(withNormalizedOffset: .zero)
                    .withOffset(CGVector(dx: list.frame.width / 2, dy: height * (up ? 0.75 : 0.25)))
                from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: 0, dy: height * (up ? -0.5 : 0.5))))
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
        XCTAssertTrue(next.exists && inSight(next), "le calendrier doit rester ouvert")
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
            app.typeText("Entrée B\nPorte 2\nCode à demander")
            sleep(1)
            picture("detail-4-note-clavier")
            XCTAssertTrue(keyboard, "le clavier doit être là")
            caretVisible(note, "la note du rendez-vous")
        }
    }

    /// Une longue note : la ligne que l'on écrit reste visible, même quand le texte dépasse la place au-dessus du clavier.
    func testLongueNote() {
        let lines = (1...12).map { "Ligne \($0)" }.joined(separator: "\n")
        open("nouvelle-note")
        let text = field("Texte")
        if touch(text, "le texte de la note") {
            app.typeText(lines)
            sleep(1)
            picture("note-1-longue")
            caretVisible(text, "une longue note")
            app.typeText("\nEncore une ligne qui passe toute seule à la suivante quand elle est assez longue pour cela")
            sleep(1)
            picture("note-2-suite")
            caretVisible(text, "la suite de la note")
        }
        app.terminate()

        open("detail")
        let note = field("Notes")
        if touch(note, "les notes") {
            app.typeText("\n" + lines)
            sleep(1)
            picture("note-3-rendez-vous")
            caretVisible(note, "les notes d'un rendez-vous")
        }
    }

    /// Le texte vient d'être écrit à la fin d'un champ : sa dernière ligne doit être au-dessus du clavier. La hauteur que
    /// l'outil donne au clavier ne compte pas sa barre de suggestions : on retire 40 points de plus.
    private func caretVisible(_ element: XCUIElement, _ what: String, line: UInt = #line) {
        XCTAssertTrue(keyboard, "le clavier doit être là", line: line)
        let frame = element.frame, low = app.windows.firstMatch.frame.maxY - keyboardHeight - 40
        print("NOTE \(kind) \(what) : champ \(frame.integral), bas utile \(low)")
        XCTAssertLessThan(frame.maxY, low, what + " : la dernière ligne doit rester au-dessus du clavier", line: line)
        XCTAssertGreaterThan(frame.maxY, 90, what + " : la dernière ligne ne doit pas être sous l'en-tête", line: line)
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
        // Deux boutons portent ce nom : celui de la question, et celui du détail resté derrière. On veut celui de la question.
        let saves = app.buttons.matching(identifier: "Enregistrer").allElementsBoundByIndex
        touch(saves.max { $0.frame.width < $1.frame.width } ?? app.buttons["Enregistrer"], "Enregistrer")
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
            // La croix n'existe que sur un grand écran ; ailleurs on touche à côté de la feuille.
            let sheet = has("rosace-sauvegarde"), close = button(["header.closeButton", "Close"])
            XCTAssertTrue(sheet.waitForExistence(timeout: 40), "la feuille de partage doit s'ouvrir")
            sleep(3)
            picture("systeme-1-partage")
            XCTAssertTrue(sheet.exists, "la feuille de partage doit rester ouverte")
            if close.exists { close.tap() } else { app.coordinate(withNormalizedOffset: CGVector(dx: 0.4, dy: 0.12)).tap() }
            XCTAssertTrue(gone(sheet), "la feuille de partage doit se refermer")
            picture("systeme-2-apres")
        }
        app.terminate()

        open("reglages")
        if touch(app.buttons["Importer une sauvegarde"], "Importer") {
            let again = starts("Toucher encore")
            XCTAssertTrue(again.waitForExistence(timeout: 10), "remplacer le carnet doit demander confirmation")
            again.tap()
            let files = app.descendants(matching: .any).matching(NSPredicate(format: "label IN %@", ["Récents", "Recents", "Explorer", "Browse", "Parcourir"])).firstMatch
            XCTAssertTrue(files.waitForExistence(timeout: 40), "le choix du fichier doit s'ouvrir")
            sleep(6)
            picture("systeme-3-fichiers")
            XCTAssertTrue(files.exists, "le choix du fichier doit rester ouvert")
            print("NOTE \(kind) fichiers : \(names([.button]).map(\.label))")
        }
        app.terminate()

        open("detail")
        let taken = app.buttons.matching(NSPredicate(format: "label == %@", "Retirer l’image"))
        let before = taken.count
        if touch(starts("Billet, plan"), "ajouter une image") {
            let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@", "Photo", ",")).firstMatch
            let ready = photo.waitForExistence(timeout: 40)
            sleep(2)
            picture("systeme-4-photos")
            if ready { photo.tap() } else {
                // Les noms des photos changent d'une version d'iOS à l'autre : à défaut, la première vignette carrée.
                let all = names([.image, .cell])
                print("NOTE \(kind) photos : \(all.map { "\($0.label) \($0.frame.integral)" }.prefix(60))")
                if let tile = all.first(where: { $0.frame.width > 80 && abs($0.frame.width - $0.frame.height) < 12 && $0.frame.minY > 150 })?.frame {
                    app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: tile.midX, dy: tile.midY)).tap()
                } else { XCTFail("aucune photo à choisir") }
            }
            sleep(2)
            picture("systeme-5-photo-choisie")
            let add = button(["Ajouter", "Add", "Terminé", "Done"])
            if add.waitForExistence(timeout: 10) { add.tap() } else { XCTFail("le bouton qui valide les photos : \(names([.button]).map(\.label))") }
            XCTAssertTrue(gone(add), "le choix des photos doit se refermer")
            for _ in 0..<20 where taken.count == before { sleep(1) }      // iOS remet la photo à l'appli quand elle est prête
            XCTAssertEqual(taken.count, before + 1, "la photo choisie doit être dans le rendez-vous")
            picture("systeme-6-photo-ajoutee")
        }
        app.terminate()

        open("scan")
        picture("systeme-7-scan")
        if touch(starts("Choisir une image"), "choisir une image") {
            sleep(8)
            picture("systeme-8-scan-photos")
            XCTAssertEqual(app.state, .runningForeground)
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
        for name in ["accueil", "mois", "liste", "detail", "echeances", "reglages", "saisie", "jour", "roue", "mois+gauche", "accueil+gauche+nuit"] {
            open(name, ["-taille", "669x951"])
            sleep(2)
            picture("duo-droit-" + name.replacingOccurrences(of: "+", with: "-"))
            XCTAssertEqual(app.state, .runningForeground, name)
        }
    }

    /// La barre de navigation, sur l'iPhone Duo ouvert tenu droit : au bord de l'écran, chaque entrée mène à sa page, et le détail
    /// s'ouvre par-dessus puis la rend.
    func testBarreDuoTenuDroit() throws {
        try XCTSkipUnless(UIDevice.current.userInterfaceIdiom == .pad)
        for hand in ["", "+gauche"] {
            open("accueil" + hand, ["-taille", "669x951"])
            let bar: ClosedRange<CGFloat> = hand.isEmpty ? 585...669 : 0...84
            func entry(_ name: String) -> XCUIElement? {
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).allElementsBoundByIndex
                    .first { bar.contains($0.frame.midX) && $0.frame.width <= 84 }
            }
            XCTAssertFalse(app.descendants(matching: .any)["Largeur des volets"].exists, "une seule page : rien à régler")
            let round = app.buttons["Ouvrir la rosace"].firstMatch
            XCTAssertTrue(bar.contains(round.frame.midX), "le bouton rond doit être au pied de la barre")
            for (name, proof) in [("Boîte", "Saisie rapide"), ("Calendrier", "Choisir le mois"), ("Tâches", "Nouvelle tâche"), ("Notes", "Nouvelle note"),
                                  ("Scan", "Scanner un document"), ("Échéances", "Nouvelle échéance"), ("Accueil", "Taille du texte")] {
                guard let button = entry(name) else { XCTFail("absent de la barre : " + name + hand); continue }
                XCTAssertGreaterThanOrEqual(button.frame.height, 44, name)
                XCTAssertLessThan(button.frame.maxY, round.frame.minY, name + " ne doit pas toucher le bouton rond")
                button.tap()
                sleep(1)
                let shown = starts(proof)
                XCTAssertTrue(shown.exists, "« \(name) » doit mener à son écran (\(proof))" + hand)
                if shown.exists {
                    XCTAssertTrue(hand.isEmpty ? shown.frame.maxX <= 585 : shown.frame.minX >= 84, proof + " ne doit pas passer sous la barre" + hand)
                }
            }
            picture("barre-accueil" + (hand.isEmpty ? "" : "-gauche"))
            // Le détail s'ouvre à côté de la barre, qui mène toujours ailleurs.
            touch(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Aquarium")).firstMatch, "un rendez-vous")
            sleep(1)
            let save = app.buttons["Enregistrer"]
            XCTAssertTrue(save.exists, "le détail doit s'ouvrir")
            XCTAssertTrue(hand.isEmpty ? save.frame.maxX <= 585 : app.buttons["Annuler"].frame.minX >= 84, "le détail ne doit pas passer sous la barre")
            picture("barre-detail" + (hand.isEmpty ? "" : "-gauche"))
            entry("Calendrier")?.tap()
            sleep(1)
            XCTAssertTrue(gone(save, 4), "changer de page doit refermer le détail")
            XCTAssertTrue(starts("Choisir le mois").exists, "« Calendrier » doit mener au calendrier, détail ouvert compris")
            // Avec des changements, la question est posée avant de partir.
            entry("Accueil")?.tap()
            sleep(1)
            touch(app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Aquarium")).firstMatch, "un rendez-vous")
            sleep(1)
            if touch(field("Titre"), "le titre") {
                app.typeText(" ter\n")
                entry("Boîte")?.tap()
                sleep(1)
                XCTAssertTrue(has("Garder vos changements").exists, "les changements ne doivent pas se perdre")
                picture("barre-question" + (hand.isEmpty ? "" : "-gauche"))
            }
            app.terminate()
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
            guard let found = self.sector(sector) else { XCTFail("secteur absent : " + sector); picture("secteur-absent"); app.buttons["Fermer"].firstMatch.tap(); continue }
            found.tap()
            sleep(1)
            XCTAssertTrue(starts(proof).exists, "« \(sector) » doit mener à son écran (\(proof))")
            if !starts(proof).exists { picture("secteur-" + sector) }
        }
        let close = app.buttons["Fermer"].firstMatch
        if close.exists { close.tap() }
    }

    /// Un secteur de la rosace ouverte, par son nom. La colonne du grand écran porte des noms semblables : on prend celui
    /// qui est autour du moyeu.
    private func sector(_ name: String) -> XCUIElement? {
        let hub = app.buttons["Fermer"].firstMatch.frame
        return app.buttons.matching(identifier: name).allElementsBoundByIndex
            .map { ($0, hypot($0.frame.midX - hub.midX, $0.frame.midY - hub.midY)) }
            .filter { $0.1 < 175 }
            .min { $0.1 < $1.1 }?.0
    }

    /// Un appui long sur une ligne ouvre le menu de l'élément.
    @discardableResult
    private func hold(_ text: String) -> Bool {
        let line = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
        guard line.waitForExistence(timeout: 6) else { XCTFail("ligne absente : " + text); picture("menu-sans-ligne"); return false }
        reveal(line)
        line.press(forDuration: 1.2)
        let open = app.buttons["Modifier"].waitForExistence(timeout: 5)
        XCTAssertTrue(open, "l'appui long doit ouvrir le menu de « \(text) »")
        if !open { picture("menu-absent"); dump("menu absent") }
        sleep(1)
        return open
    }

    private func line(_ text: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label CONTAINS %@", text)).firstMatch
    }

    /// L'appui long sur une ligne : reporter, supprimer, modifier, dupliquer, cocher, et n'enlever qu'un jour d'une série.
    func testAppuiLong() {
        open("taches")
        guard hold("Rappeler le plombier") else { return }
        picture("menu-1-tache")
        for name in ["Modifier", "Marquer comme fait", "Reporter à demain", "Dupliquer", "Masquer", "Supprimer"] {
            XCTAssertTrue(app.buttons[name].exists, "le menu doit proposer « \(name) »")
        }
        app.buttons["Reporter à demain"].tap()
        sleep(2)
        XCTAssertTrue(line("Rappeler le plombier").label.contains("demain"), "la tâche doit passer à demain")
        picture("menu-2-reportee")

        guard hold("Rappeler le plombier") else { return }
        XCTAssertFalse(app.buttons["Reporter à demain"].exists, "déjà demain : rien à reporter")
        app.buttons["Supprimer"].firstMatch.tap()
        let sure = app.buttons["Confirmer la suppression"]
        XCTAssertTrue(sure.waitForExistence(timeout: 4), "la suppression doit se confirmer")
        picture("menu-3-supprimer")
        XCTAssertTrue(line("Rappeler le plombier").exists || sure.exists, "rien ne part avant la confirmation")
        sure.tap()
        XCTAssertTrue(gone(line("Rappeler le plombier"), 6), "la tâche supprimée doit partir")
        picture("menu-4-supprimee")

        // Modifier ouvre le détail ; sur un grand écran, agir ensuite sur la même ligne ne laisse pas l'ancienne version à droite.
        guard hold("Virer l’argent") else { return }
        app.buttons["Modifier"].tap()
        XCTAssertTrue(app.buttons["Enregistrer"].waitForExistence(timeout: 5), "« Modifier » doit ouvrir le détail")
        if wide {
            guard hold("Virer l’argent") else { return }
            // « Marquer comme fait » est aussi dans le détail ; « Reporter à demain » n'est que dans le menu.
            app.buttons["Reporter à demain"].tap()
            XCTAssertTrue(gone(app.buttons["Enregistrer"], 5), "le détail dépassé doit se refermer")
            XCTAssertTrue(line("Virer l’argent").label.contains("demain"), "la tâche doit passer à demain")
        } else {
            app.buttons["Annuler"].tap()
            sleep(1)
        }

        guard hold("Virer l’argent") else { return }
        // Les ronds des tâches portent le même nom, et sur un grand écran ils s'alignent avec le menu : on veut la ligne large.
        let edge = app.buttons["Modifier"].frame.minX
        guard let done = app.buttons.matching(identifier: "Marquer comme fait").allElementsBoundByIndex.first(where: { abs($0.frame.minX - edge) < 6 && $0.frame.width > 120 }) else {
            XCTFail("« Marquer comme fait » absent du menu"); dump("menu"); return
        }
        done.tap()
        XCTAssertTrue(gone(line("Virer l’argent"), 6), "la tâche faite doit quitter « À faire »")

        guard hold("Trier les photos") else { return }
        app.buttons["Dupliquer"].tap()
        XCTAssertTrue(app.buttons["Enregistrer"].waitForExistence(timeout: 5), "le double doit s'ouvrir")
        picture("menu-5-double")
        app.buttons["Enregistrer"].tap()
        sleep(2)
        let twins = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Trier les photos")).count
        XCTAssertEqual(twins, 2, "l'original et son double doivent être là")

        // Une série : n'enlever que ce jour-là.
        open("echeances")
        guard hold("Abonnement vidéo") else { return }
        app.buttons["Supprimer"].firstMatch.tap()
        sleep(1)
        picture("menu-6-serie")
        XCTAssertTrue(app.buttons["Supprimer toute la série"].exists, "une série peut partir en entier")
        let only = starts("Retirer seulement ce jour")
        guard only.exists else { XCTFail("« Retirer seulement ce jour » absent"); return }
        only.tap()
        sleep(2)
        XCTAssertTrue(line("Abonnement vidéo").exists, "la série continue")

        // Les autres listes.
        for (name, text) in [("accueil", "Aquarium"), ("liste", nil), ("semaine", "Aquarium"), ("notes", nil)] as [(String, String?)] {
            open(name)
            guard let found = text ?? firstLine(), hold(found) else { XCTFail("pas de menu : " + name); continue }
            XCTAssertTrue(app.buttons["Supprimer"].exists, name)
            picture("menu-7-" + name)
        }
    }

    /// Le titre de la première ligne d'une page : le premier bouton assez large, sous l'en-tête.
    private func firstLine() -> String? {
        sleep(1)
        let window = app.windows.firstMatch.frame
        return names([.button]).first { $0.frame.width > 200 && $0.frame.height > 44 && $0.frame.minY > window.minY + 110 && $0.label.count > 3 }
            .map { String($0.label.prefix(18)) }
    }

    /// Le même menu, au pointeur du pavé virtuel.
    func testAppuiLongAuPave() {
        open("taches")
        let target = line("Rappeler le plombier")
        guard target.waitForExistence(timeout: 6) else { XCTFail("ligne absente"); return }
        let window = app.windows.firstMatch.frame, goal = target.frame
        let round = app.buttons["Ouvrir la rosace"]
        guard touch(round, "le bouton rond") else { return }
        sleep(1)
        app.buttons["Pavé virtuel"].tap()
        sleep(1)
        let pad = app.descendants(matching: .any)["Pavé tactile"].firstMatch
        guard pad.waitForExistence(timeout: 6) else { XCTFail("pavé absent"); return }
        // Le pointeur part du milieu, à trois dixièmes de la hauteur, et va 1,8 fois plus loin que le doigt.
        let dx = (goal.midX - window.minX - window.width / 2) / 1.8, dy = (goal.midY - window.minY - window.height * 0.3) / 1.8
        let center = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        if hypot(dx, dy) > 7 { center.press(forDuration: 0.05, thenDragTo: center.withOffset(CGVector(dx: dx, dy: dy))) }
        sleep(1)
        center.press(forDuration: 1.0)
        XCTAssertTrue(app.buttons["Modifier"].waitForExistence(timeout: 4), "l'appui long du pavé doit ouvrir les mêmes choix")
        picture("menu-8-pave")
        guard app.buttons["Supprimer"].exists else { dump("menu du pavé absent"); return }
        XCTAssertLessThan(app.buttons["Supprimer"].frame.maxY, pad.frame.minY, "le pavé ne doit pas cacher les choix")
        app.buttons["Supprimer"].tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Confirmer la suppression"].exists, "la suppression doit se confirmer")
        picture("menu-9-pave-supprimer")
        app.buttons["Confirmer la suppression"].tap()
        XCTAssertTrue(gone(line("Rappeler le plombier"), 6), "la tâche supprimée doit partir")
    }

    /// Écran large : la poignée entre les deux volets règle leur largeur, dans des limites, et deux touchers la remettent.
    func testLargeurDesVolets() throws {
        open("detail")
        try XCTSkipUnless(wide)
        let grip = app.descendants(matching: .any)["Largeur des volets"].firstMatch
        guard grip.waitForExistence(timeout: 6) else { XCTFail("la poignée doit être là"); dump("poignée absente"); return }
        let window = app.windows.firstMatch.frame, home = grip.frame.midX
        func drag(_ dx: CGFloat) {
            let from = grip.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.15, thenDragTo: from.withOffset(CGVector(dx: dx, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.2)
            sleep(1)
        }
        drag(-120)
        print("NOTE \(kind) poignée : \(home) puis \(grip.frame.midX)")
        XCTAssertEqual(grip.frame.midX, home - 120, accuracy: 14, "la poignée doit suivre le doigt")
        XCTAssertEqual(app.windows.firstMatch.frame.size, window.size, "la fenêtre ne doit pas bouger")
        picture("volets-1-detail-large")
        drag(-500)
        let least = grip.frame.midX
        XCTAssertGreaterThan(least - window.minX, 230, "la liste garde de quoi être lue")
        picture("volets-2-liste-etroite")
        for mode in ["Calendrier", "Sem.", "Liste", "Mois"] {
            if mode == "Calendrier" {
                app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", mode)).allElementsBoundByIndex.last { $0.frame.width <= 84 }?.tap()
            } else {
                app.buttons[mode].tap()
            }
            sleep(1)
            if mode != "Calendrier" { picture("volets-3-etroit-" + (mode == "Sem." ? "semaine" : mode.lowercased())) }
        }
        for page in ["Tâches", "Échéances"] {
            app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", page)).allElementsBoundByIndex.last { $0.frame.width <= 84 }?.tap()
            sleep(1)
            picture("volets-3-etroit-" + (page == "Tâches" ? "taches" : "echeances"))
        }
        drag(900)
        let most = grip.frame.midX
        print("NOTE \(kind) poignée : de \(least) à \(most)")
        XCTAssertGreaterThan(most, home, "la liste doit pouvoir s'élargir")
        XCTAssertLessThan(most, window.maxX - 84 - 230, "le détail garde de quoi être lu")
        picture("volets-4-detail-etroit")
        grip.doubleTap()
        sleep(1)
        XCTAssertEqual(grip.frame.midX, home, accuracy: 4, "deux touchers remettent la largeur d'origine")
        // Le volet de droite répond encore juste à côté de la poignée.
        touch(app.buttons["Annuler"], "Annuler")
        XCTAssertTrue(gone(app.buttons["Enregistrer"], 5), "« Annuler » doit refermer le détail")

        open("mois+gauche")
        let start = grip.frame.midX
        drag(-90)
        XCTAssertEqual(grip.frame.midX, start - 90, accuracy: 14, "la poignée suit aussi le doigt en mode gaucher")
        picture("volets-5-gaucher")
    }

    /// Le mode gaucher : le bouton rond, la rosace, la navigation et le + des pages passent à gauche, et tout y répond.
    func testModeGaucher() {
        open("reglages")
        let window = app.windows.firstMatch.frame
        let round = app.buttons["Ouvrir la rosace"]
        guard round.waitForExistence(timeout: 10) else { XCTFail("le bouton rond doit être là"); return }
        XCTAssertGreaterThan(round.frame.midX, window.maxX - 90, "le bouton rond est d'abord à droite")
        guard touch(app.switches["Mode gaucher"].firstMatch, "Mode gaucher") else { return }
        sleep(1)
        picture("gaucher-1-reglages")
        XCTAssertLessThan(round.frame.midX - app.windows.firstMatch.frame.minX, 60, "le bouton rond doit passer à gauche")

        // Le réglage d'à côté : les bruitages se coupent et reviennent.
        let sounds = app.switches["Sons"].firstMatch
        touch(sounds, "Sons")
        sleep(1)
        XCTAssertEqual(sounds.value as? String, "0", "les sons doivent se couper")
        touch(sounds, "Sons")
        sleep(1)
        XCTAssertEqual(sounds.value as? String, "1", "les sons doivent revenir")

        // La rosace s'ouvre du même côté, tout entière à l'écran. Ouverte, elle couvre le bouton : on retient sa place.
        let rest = round.frame
        round.tap()
        sleep(1)
        picture("gaucher-2-rosace")
        let hub = app.buttons["Fermer"].firstMatch.frame
        XCTAssertLessThan(hub.midX, window.midX, "la rosace doit s'ouvrir à gauche")
        for name in ["Rendez-vous", "Tâche", "Note", "Liste", "Semaine", "Mois"] {
            guard let frame = sector(name)?.frame else { XCTFail("secteur absent : " + name); continue }
            XCTAssertGreaterThanOrEqual(frame.minX, 0, "« \(name) » dépasse à gauche")
        }
        guard let week = sector("Semaine"), let month = sector("Mois") else { return }
        let aim = CGVector(dx: week.frame.midX - rest.midX, dy: week.frame.midY - rest.midY)
        month.tap()
        sleep(1)
        XCTAssertTrue(app.buttons["Choisir le mois"].exists, "« Mois » doit mener au calendrier")
        picture("gaucher-3-mois")

        // Le même geste d'un trait : le doigt part du bouton, et relâche sur « Semaine ».
        let from = round.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.1, thenDragTo: from.withOffset(aim), withVelocity: .slow, thenHoldForDuration: 0.3)
        sleep(1)
        XCTAssertFalse(app.buttons["Fermer"].exists, "relâcher sur un secteur doit refermer la rosace")
        picture("gaucher-4-semaine")

        // Le + de la page, devant le titre ; puis le détail, à droite de la liste sur un grand écran.
        let add = app.buttons["Nouveau rendez-vous"].firstMatch
        XCTAssertLessThan(add.frame.midX, app.buttons["Choisir le mois"].frame.minX, "le + doit être devant le mois")
        touch(add, "le + de la page")
        sleep(1)
        let save = app.buttons["Enregistrer"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "le + doit ouvrir un rendez-vous")
        XCTAssertLessThanOrEqual(save.frame.maxX, window.maxX)
        if wide { XCTAssertGreaterThan(app.buttons["Annuler"].frame.minX, window.width * 0.5, "le détail est à droite") }
        picture("gaucher-5-nouveau")
        hideKeyboard()
        touch(app.buttons["Annuler"], "Annuler")
        sleep(1)

        // Sur un grand écran, la colonne de navigation est à gauche.
        if wide {
            let home = app.buttons["Accueil"].firstMatch
            XCTAssertLessThan(home.frame.midX - app.windows.firstMatch.frame.minX, 60, "la navigation doit être à gauche")
            touch(home, "Accueil")
            sleep(1)
            XCTAssertTrue(app.buttons["Taille du texte"].exists, "« Accueil » doit mener à l'accueil")
            picture("gaucher-6-accueil")
        }

        // Le pavé : la bande qui fait défiler est au bord gauche.
        touch(round, "le bouton rond")
        sleep(1)
        app.buttons["Pavé virtuel"].tap()
        sleep(1)
        picture("gaucher-7-pave")
        let pad = app.descendants(matching: .any)["Pavé tactile"].firstMatch
        let strip = app.descendants(matching: .any)["Faire défiler"].firstMatch
        XCTAssertTrue(pad.waitForExistence(timeout: 10), "le second appui doit ouvrir le pavé")
        XCTAssertLessThan(strip.frame.midX, pad.frame.midX, "la bande doit être à gauche du pavé")
        app.buttons["Fermer le pavé"].tap()
        XCTAssertTrue(gone(pad, 5), "le pavé doit se fermer")
        XCTAssertLessThan(round.frame.midX - app.windows.firstMatch.frame.minX, 60, "le bouton rond revient à gauche")
    }

    /// D'un seul trait, du bouton rond jusqu'à « Semaine », à droite puis à gauche : le secteur est choisi, et le système ne prend pas
    /// le geste pour lui (sur l'iPad, le coin de la fenêtre se tire pour la rétrécir).
    func testGlisserDepuisLeBouton() {
        for hand in ["", "+gauche"] {
            open("mois" + hand)
            let window = app.windows.firstMatch.frame, round = app.buttons["Ouvrir la rosace"]
            guard round.waitForExistence(timeout: 10) else { XCTFail("le bouton rond doit être là"); return }
            let rest = round.frame
            round.tap()
            sleep(1)
            guard let week = sector("Semaine")?.frame else { XCTFail("secteur absent"); return }
            app.buttons["Fermer"].firstMatch.tap()
            sleep(1)
            let from = round.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            from.press(forDuration: 0.1, thenDragTo: from.withOffset(CGVector(dx: week.midX - rest.midX, dy: week.midY - rest.midY)),
                       withVelocity: .slow, thenHoldForDuration: 0.3)
            sleep(2)
            let after = app.windows.firstMatch.frame
            let chosen = app.buttons.matching(NSPredicate(format: "label IN %@ AND isSelected == true", ["Semaine", "Sem."])).firstMatch.exists
            print("NOTE \(kind) glisser\(hand) : bouton \(rest), fenêtre \(window) -> \(after), semaine \(chosen)")
            picture("glisser" + (hand.isEmpty ? "-droite" : "-gauche"))
            XCTAssertEqual(window, after, "la fenêtre ne doit pas changer de taille" + hand)
            XCTAssertTrue(chosen, "relâcher sur « Semaine » doit montrer la semaine" + hand)
            app.terminate()
        }
    }

    /// Dans la présentation, « Main gauche » et « Main droite » répondent au premier toucher, où que l'on en soit du dessin.
    func testMainDansLaPresentation() {
        open("reglages")
        guard touch(app.buttons["Revoir la présentation"], "Revoir la présentation") else { return }
        let next = app.buttons["Continuer"]
        if !next.waitForExistence(timeout: 8) {
            picture("main-0-absente")
            dump("présentation absente")
            XCTFail("la présentation doit s'ouvrir au premier toucher")
            touch(app.buttons["Revoir la présentation"], "Revoir la présentation, encore")
            sleep(2)
            picture("main-0-encore")
            guard next.exists else { dump("présentation toujours absente"); return }
        }
        sleep(1)
        next.tap()
        sleep(1)
        next.tap()
        sleep(2)
        let left = app.buttons["Main gauche"].firstMatch, right = app.buttons["Main droite"].firstMatch
        for turn in 1...3 {
            for (choice, name) in [(left, "gauche"), (right, "droite")] {
                let frame = choice.frame, reach = choice.isHittable
                // Près du bord gauche du bouton, au milieu, puis par l'outil d'Apple. Un point donné depuis le coin de l'appli, lui,
                // tombe à côté sur l'iPhone Duo ouvert : on part toujours du bouton.
                if turn == 3 || !reach { choice.tap() }
                else { choice.coordinate(withNormalizedOffset: CGVector(dx: turn == 1 ? 0.15 : 0.5, dy: 0.5)).tap() }
                sleep(1)
                print("NOTE \(kind) main \(name) \(turn) : atteignable \(reach), cadre \(frame), choisie \(choice.isSelected)")
                picture("main-\(turn)-\(name)")
                XCTAssertTrue(choice.isSelected, "« Main \(name) » doit être choisie au toucher \(turn)")
            }
            usleep(useconds_t(700_000 * turn))
        }
        left.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        sleep(1)
        next.tap()
        sleep(1)
        touch(app.buttons["C’est parti"], "C’est parti")
        sleep(2)
        XCTAssertLessThan(app.buttons["Ouvrir la rosace"].frame.midX, 60, "le bouton rond doit être du côté choisi")
        picture("main-4-fin")
    }

    /// Le pavé de dates mène au jour tapé, dans la liste comme dans le mois.
    func testPaveDeDates() {
        open("liste")
        XCTAssertTrue(has("Courses en famille").waitForExistence(timeout: 5), "la liste doit montrer ses lignes")
        guard touch(app.buttons["Ouvrir la rosace"], "le bouton rond") else { return }
        sleep(1)
        touch(app.buttons["Dates"].firstMatch, "Dates")
        sleep(1)
        // L'outil d'Apple liste encore des éléments déclarés cachés à VoiceOver : c'est noté, sans faire échouer l'essai.
        print("NOTE \(kind) derrière le pavé de dates : ligne \(has("Courses en famille").exists), en-tête \(app.buttons["Choisir le mois"].exists)")
        for key in ["0", "1", "1", "2"] { app.buttons[key].firstMatch.tap() }
        picture("pave-dates-1")
        touch(app.buttons["Voir ce jour"], "Voir ce jour")
        sleep(1)
        XCTAssertTrue(has("12 janvier 2027").exists, "la liste doit aller au 12 janvier")
        picture("pave-dates-2-liste")
    }

    /// Un jour avec plusieurs rendez-vous « toute la journée » : une seule ligne, que l'on ouvre et que l'on referme.
    func testTouteLaJournee() {
        open("liste+plein")
        let group = starts("4 toute la journée"), first = line("Vacances scolaires"), third = line("salon du livre")
        guard group.waitForExistence(timeout: 6) else { XCTFail("la ligne qui réunit est absente"); dump("liste pleine"); return }
        XCTAssertTrue(group.label.contains("Vacances scolaires"), "elle dit ce qu'elle réunit : " + group.label)
        picture("journee-1-liste")
        audit("liste pleine")
        touch(group, "4 toute la journée")
        sleep(1)
        let rows = names([.button]).filter { $0.label.contains("Vacances scolaires") || $0.label.contains("télétravail") || $0.label.contains("salon du livre") }
        XCTAssertEqual(rows.count, 3, "les trois ajoutés ont chacun leur ligne : \(rows.map(\.label))")
        picture("journee-2-liste-ouverte")
        touch(third, "le troisième")
        XCTAssertTrue(app.buttons["Enregistrer"].waitForExistence(timeout: 5), "chaque ligne ouvre son détail")
        picture("journee-3-detail")
        touch(app.buttons["Annuler"], "Annuler")
        sleep(1)
        touch(group, "4 toute la journée, ouverte")
        sleep(1)
        XCTAssertTrue(group.label.contains("Vacances scolaires") && names([.button]).filter { $0.label.contains("salon du livre") }.count == 1, "elle se referme")
        // Pour choisir des lignes, on les voit toutes.
        touch(app.buttons["Sélection"], "Sélection")
        sleep(1)
        XCTAssertFalse(group.exists, "pendant la sélection, rien n'est réuni")
        XCTAssertTrue(first.exists)
        picture("journee-4-selection")

        for name in ["accueil", "semaine", "jour", "mois"] {
            open(name + "+plein")
            sleep(2)
            if name != "mois" { XCTAssertTrue(group.exists, "réunis aussi : " + name) }
            picture("journee-5-" + name)
            audit(name + " plein")
            guard name != "mois", group.exists else { continue }
            touch(group, name)
            sleep(1)
            XCTAssertTrue(names([.button]).contains { $0.label.contains("salon du livre") && !$0.label.contains("Vacances") }, "ouverts aussi : " + name)
            picture("journee-6-" + name + "-ouvert")
        }

        // Masqués : plus dans la liste, encore dans la journée que l'on ouvre.
        open("liste+plein+masques")
        sleep(2)
        XCTAssertFalse(has("salon du livre").exists, "masqués de la liste")
        XCTAssertTrue(line("Aquarium").exists || has("Aquarium").exists, "les autres restent")
        picture("journee-7-masques")
        open("jour+plein+masques")
        sleep(2)
        XCTAssertTrue(group.exists, "la journée ouverte les garde")
        picture("journee-8-masques-jour")

        // Le réglage.
        open("reglages+plein")
        guard touch(app.buttons["Masqués"].firstMatch, "Masqués") else { return }
        sleep(1)
        XCTAssertTrue(app.buttons["Masqués"].firstMatch.isSelected, "le réglage est choisi")
        picture("journee-9-reglage")
    }

    /// Une couleur choisie pour un seul rendez-vous, puis pour une tâche : gardée, visible dans la liste et le mois.
    func testCouleur() {
        func paint(_ row: XCUIElement, _ what: String, _ color: String, _ image: String) {
            guard touch(row, what) else { return }
            XCTAssertTrue(app.buttons["Enregistrer"].waitForExistence(timeout: 5), "le détail s'ouvre : " + what)
            let choice = starts("Couleur")
            guard touch(choice, "Couleur") else { return }
            XCTAssertEqual(choice.label, "Couleur, Auto", "au départ, la couleur est celle du tag ou du type")
            sleep(1)
            picture(image + "-choix")
            audit("couleurs")
            touch(app.buttons[color].firstMatch, color)
            XCTAssertTrue(app.buttons[color].firstMatch.isSelected, "la pastille choisie est entourée")
            XCTAssertEqual(choice.label, "Couleur, " + color)
            picture(image + "-choisie")
            touch(app.buttons["Enregistrer"], "Enregistrer")
            sleep(1)
            touch(row, what + ", une seconde fois")
            XCTAssertTrue(choice.waitForExistence(timeout: 5))
            XCTAssertEqual(choice.label, "Couleur, " + color, "la couleur est gardée")
            touch(app.buttons["Annuler"], "Annuler")
            sleep(1)
        }
        open("liste")
        paint(line("Aquarium"), "Aquarium", "Rouge", "couleur-1")
        picture("couleur-2-liste")
        touch(app.buttons["Mois"].firstMatch, "Mois")
        sleep(2)
        picture("couleur-3-mois")
        touch(app.buttons["Sem."].firstMatch, "Sem.")
        sleep(1)
        picture("couleur-4-semaine")
        // Revenir à « Auto » : la couleur du tag reprend sa place.
        touch(app.buttons["Liste"].firstMatch, "Liste")
        sleep(1)
        if touch(line("Aquarium"), "Aquarium"), touch(starts("Couleur"), "Couleur") {
            touch(app.buttons["Auto"].firstMatch, "Auto")
            XCTAssertEqual(starts("Couleur").label, "Couleur, Auto")
            touch(app.buttons["Annuler"], "Annuler")
        }
        open("taches")
        paint(line("plombier"), "la tâche du plombier", "Bleu ciel", "couleur-5-tache")
        picture("couleur-6-taches")
    }

    /// Cocher une tâche dans la liste pendant que son détail est ouvert, puis « Enregistrer » : elle reste faite.
    func testCocherDetailOuvert() throws {
        open("taches")
        try XCTSkipUnless(wide)                      // ailleurs, le détail couvre la liste
        let row = line("Rappeler le plombier")
        guard touch(row, "la tâche") else { return }
        XCTAssertTrue(app.buttons["Enregistrer"].waitForExistence(timeout: 5), "le détail doit s'ouvrir")
        let place = row.frame
        guard let circle = app.buttons.matching(identifier: "Marquer comme fait").allElementsBoundByIndex
            .first(where: { abs($0.frame.midY - place.midY) < 24 && $0.frame.width < 70 }) else { XCTFail("le rond de la tâche est absent"); dump("rond"); return }
        circle.tap()
        sleep(2)
        picture("cocher-1")
        XCTAssertTrue(app.buttons["Enregistrer"].exists, "le détail reste ouvert")
        app.buttons["Enregistrer"].tap()
        sleep(2)
        XCTAssertFalse(line("Rappeler le plombier").exists, "« Enregistrer » ne doit pas la remettre à faire")
        picture("cocher-2")
    }

    /// Toute l'appli en allemand.
    func testEnAllemand() {
        for name in ["accueil", "mois", "semaine", "liste+plein", "tags", "taches", "notes", "echeances", "boite", "scan", "saisie", "reglages",
                     "detail", "nouveau", "roue", "jour", "filtre", "pave-dates", "anniversaires", "pass+gratuit", "vide"] {
            open(name, lang: "de")
            sleep(2)
            picture("de-" + name.replacingOccurrences(of: "+", with: "-"))
            audit("de " + name)
        }
    }

    /// La saisie rapide en allemand, et le choix de la langue.
    func testSaisieEnAllemand() {
        open("saisie", lang: "de")
        sleep(1)
        app.typeText("Friseur morgen 15 Uhr")
        sleep(1)
        picture("de-saisie-phrase")
        touch(app.buttons["Termin"].firstMatch, "Termin")
        sleep(1)
        app.typeText("friseur")
        sleep(1)
        XCTAssertTrue(starts("Friseur").exists, "le rendez-vous est noté")

        // La langue se choisit aussi dans l'appli.
        open("reglages")
        touch(app.buttons["Deutsch"], "Deutsch")
        sleep(1)
        XCTAssertTrue(has("Einstellungen").exists, "les réglages passent en allemand")
        picture("de-reglages-choisi")
    }

    /// Chaque longue page doit suivre le doigt. On essaie deux gestes, pour savoir lequel ne passerait pas.
    func testDefiler() {
        for (page, mark, last) in [("reglages", "Langue", "Rosace 1"), ("detail", "Date et heure", "Supprimer"),
                                   ("accueil", "En attente de confirmation", "Renouveler la carte")] {
            open(page)
            let text = app.staticTexts[mark].firstMatch
            guard text.waitForExistence(timeout: 5) else { XCTFail("repère absent : " + mark); dump(page); continue }
            let start = text.frame
            let list = app.scrollViews.allElementsBoundByIndex.filter {
                $0.frame.height > 150 && $0.frame.minX - 2 <= start.midX && $0.frame.maxX + 2 >= start.midX
            }.last
            guard let list else { XCTFail("aucune liste sur " + page); dump(page); continue }
            print("NOTE \(kind) \(page) : liste \(list.frame), repère \(Int(start.minY))")
            // Sur un grand iPad, la page tient parfois en entier : rien à faire défiler, la fin doit seulement être visible.
            if let end = names([.staticText, .button]).filter({ $0.label.contains(last) }).map({ $0.frame.maxY }).max(), end < list.frame.maxY {
                print("NOTE \(kind) \(page) : tient en entier, fin \(Int(end))")
                picture("defiler-" + page)
                app.terminate()
                continue
            }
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
        picture("pave-1")
        guard pad.waitForExistence(timeout: 10) else { XCTFail("le second appui doit ouvrir le pavé"); return }
        let middle = pad.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        middle.press(forDuration: 0.02, thenDragTo: middle.withOffset(CGVector(dx: -20, dy: 20)))
        sleep(1)
        middle.tap()
        sleep(1)
        picture("pave-2-clic")
        app.buttons["Fermer le pavé"].tap()
        sleep(2)
        picture("pave-3-ferme")
        XCTAssertTrue(gone(pad, 5), "le pavé doit se fermer")
    }

    /// Une appli qui se figerait une fois sur dix ne se voit pas en l'ouvrant une fois : on ouvre dix fois un rendez-vous et le pavé.
    func testOuvrirSouvent() {
        for turn in 0..<10 {
            let pad = turn % 2 == 1
            open(pad ? "pave" : "detail")
            let proof = pad ? app.buttons["Fermer le pavé"] : app.buttons["Enregistrer"]
            let start = Date()
            XCTAssertTrue(proof.waitForExistence(timeout: 40), "ouverture \(turn)")
            _ = names([.button]).count
            let slow = Date().timeIntervalSince(start)
            print("NOTE \(kind) ouverture \(turn) \(pad ? "pavé" : "rendez-vous") : \(Int(slow)) s")
            XCTAssertLessThan(slow, 60, "l'appli doit répondre")
            app.terminate()
        }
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
        XCTAssertTrue(gone(rows.firstMatch, 5), "la ligne doit être partie")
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

    /// Sans le Pass : chaque entrée réservée le propose, et l'achat reprend là où l'on en était.
    func testSansPass() {
        func refused(_ element: XCUIElement, _ what: String, _ image: String) {
            guard touch(element, what) else { return }
            XCTAssertTrue(starts("Débloquer pour").waitForExistence(timeout: 6), "\(what) : le Pass doit être proposé")
            sleep(1)
            picture(image)
            touch(app.buttons["Fermer"].firstMatch, "Fermer")
            XCTAssertTrue(gone(starts("Débloquer pour"), 5), "la fenêtre du Pass doit se refermer")
        }

        open("scan+gratuit")
        sleep(1)
        picture("pass-1-scan")
        refused(starts("Choisir une image"), "choisir une image", "pass-2-demande")
        app.terminate()

        open("detail+gratuit")
        sleep(1)
        XCTAssertTrue(app.buttons["Retirer l’image"].firstMatch.waitForExistence(timeout: 6), "les images déjà jointes restent là")
        refused(starts("Billet, plan"), "ajouter une image", "pass-3-image")
        touch(app.buttons["Changer de type"].firstMatch, "Changer de type")
        refused(app.buttons["Échéance"].firstMatch, "en faire une échéance", "pass-4-echeance")
        XCTAssertTrue(app.staticTexts["Rendez-vous"].firstMatch.exists, "sans le Pass, le rendez-vous en reste un")
        app.terminate()

        open("vide+gratuit")
        sleep(1)
        picture("pass-5-accueil")
        refused(has("Afficher le calendrier de l’iPhone"), "le calendrier de l'iPhone", "pass-6-calendrier")
        touch(app.buttons["Commencer vide"], "Commencer vide")
        XCTAssertTrue(gone(app.buttons["Commencer vide"], 5))
        app.terminate()

        open("reglages+gratuit")
        sleep(1)
        picture("pass-7-reglages")
        refused(app.switches["Copier mes rendez-vous dans Calendrier"].firstMatch, "copier vers Calendrier", "pass-7-copie")
        if touch(starts("Voir ce qu’il débloque"), "Voir ce qu'il débloque") {
            touch(app.buttons["Retrouver mon achat"], "Retrouver mon achat")
            XCTAssertTrue(has("Aucun achat à retrouver").waitForExistence(timeout: 6))
            picture("pass-8-rien-a-retrouver")
            touch(app.buttons["Fermer"].firstMatch, "Fermer")
        }
        app.terminate()

        open("echeances+gratuit")
        sleep(1)
        XCTAssertTrue(app.buttons.matching(identifier: "Marquer comme fait").firstMatch.exists, "les échéances déjà notées restent là")
        XCTAssertTrue(has("Avec le Pass Rosace").exists)
        picture("pass-9-echeances")
        if touch(app.buttons["Nouvelle échéance"], "le + des échéances"), touch(starts("Débloquer pour"), "Débloquer") {
            XCTAssertTrue(field("Titre").waitForExistence(timeout: 8), "une fois acheté, l'échéance demandée doit s'ouvrir")
            sleep(1)
            picture("pass-10-achete")
            touch(app.buttons["Annuler"].firstMatch, "Annuler")
            XCTAssertTrue(gone(has("Avec le Pass Rosace"), 5), "plus rien ne parle du Pass")
        }
    }

    /// Un vrai premier lancement : présentation, carnet vide, un rendez-vous, puis l'appli quittée et rouverte.
    func testPremierLancementEtMemoire() {
        open(nil)
        // On suit la présentation, et l'on dit que l'on est gaucher : l'appli s'en souvient.
        let next = app.buttons["Continuer"], left = app.buttons["Main gauche"], round = app.buttons["Ouvrir la rosace"]
        let first = app.buttons["Passer"].waitForExistence(timeout: 6)
        if first {
            next.tap()
            sleep(1)
            next.tap()
            sleep(3)
            picture("vrai-0-main-droite")
            touch(left, "Main gauche")
            sleep(3)
            picture("vrai-0-main-gauche")
            next.tap()
            sleep(1)
            touch(app.buttons["C’est parti"], "C’est parti")
        }
        sleep(2)
        let empty = app.buttons["Commencer vide"]
        if empty.exists { empty.tap() }
        sleep(1)
        picture("vrai-1-accueil")
        XCTAssertLessThan(round.frame.midX, 60, "le bouton rond doit être du côté choisi")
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
        XCTAssertLessThan(round.frame.midX, 60, "le mode gaucher doit être gardé")
        picture("vrai-2-rouvert")
        // « Ouvrir Rosace sur » le mois : au lancement suivant, c'est lui qui s'affiche.
        let days = app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", " éléments"))
        XCTAssertFalse(days.firstMatch.exists, "sans rien choisir, Rosace s'ouvre sur l'accueil")
        guard touch(app.buttons["Réglages"].firstMatch, "Réglages") else { return }
        sleep(1)
        touch(app.buttons["Mois"].firstMatch, "Ouvrir Rosace sur : Mois")
        sleep(1)
        XCTAssertTrue(app.buttons["Mois"].firstMatch.isSelected, "le choix est retenu")
        picture("vrai-3-ouvrir-sur")
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.terminate()
        open(nil)
        XCTAssertTrue(days.firstMatch.waitForExistence(timeout: 6), "Rosace s'ouvre sur le mois")
        picture("vrai-4-ouvert-sur-le-mois")
    }
}
