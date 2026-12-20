import StoreKit
import UIKit

/// L'extension clavier : elle affiche le clavier Foldboard et écrit dans le champ de texte.
final class KeyboardViewController: UIInputViewController, KBInput {
    /// Le clavier affiché. Créé à l'apparition et rendu dès que le clavier n'est plus à l'écran : iOS garde parfois
    /// de vieux contrôleurs de clavier en vie (des dizaines, vus sur le Duo : plus de 130 Mo), ils ne gardent ainsi
    /// presque plus rien en mémoire.
    private var canvas: KeyboardCanvas?
    private var lexicon: UILexicon?
    private var heightConstraint: NSLayoutConstraint?
    private var settings = KBSettings()
    private var access = KBAccess()

    /// Le même clavier pour chaque contrôleur qu'iOS crée (pli, rotation). On le déplace, on ne le reconstruit pas.
    @discardableResult
    private func ensureCanvas() -> KeyboardCanvas {
        let c = KeyboardCanvas.install(in: view)
        if canvas !== c || c.input !== self {
            c.input = self
            // Sans passer par ce contrôleur : iOS le remplace (et le libère parfois) pendant le dépli.
            c.onUnfold = { DispatchQueue.main.async { KeyboardViewController.screenUnfolded() } }
            c.onPreferredHeightChange = { [weak self] in
                guard let self, let c = self.canvas, c.superview === self.view else { return }
                self.applyHeight(c, settled: true)
            }
            if let lexicon { c.setLexicon(lexicon) }
            canvas = c
        }
        Self.latest = self
        for other in Self.kept.allObjects where other !== self && other.canvas === c {
            other.canvas = nil
        }
        Self.kept.add(self)
        return c
    }

    /// Le contrôleur qui porte le clavier. Les anciens ne détruisent pas le clavier partagé.
    private static weak var latest: KeyboardViewController?
    private static let kept = NSHashTable<KeyboardViewController>.weakObjects()
    /// Entre « va apparaître » et « a disparu » : ce contrôleur est celui qu'on voit.
    private var showing = false

    /// Ce contrôleur porte-t-il le clavier en ce moment ?
    private var ownsCanvas: Bool { Self.latest === self && canvas != nil && canvas?.superview === view }

    /// Vraiment à l'écran (iOS garde d'anciens contrôleurs attachés à des fenêtres cachées).
    private var onScreen: Bool {
        guard isViewLoaded, let w = view.window, !w.isHidden, w.alpha > 0.01 else { return false }
        return view.bounds.width > 50 && view.bounds.height > 50 && !view.isHidden
    }

    /// Quand ce contrôleur a pris le clavier (un instant de grâce : sa vue n'est pas encore dans sa fenêtre).
    private var claimedAt: TimeInterval = 0

    /// Le numéro de ce contrôleur dans le carnet (iOS en garde plusieurs en vie : on voit lequel fait quoi).
    private static var serial = 0
    private let tag: Int = { KeyboardViewController.serial += 1; return KeyboardViewController.serial }()

    /// Un doigt se pose sur la vue de ce contrôleur : c'est donc lui qu'on voit. S'il n'a pas les touches (clavier
    /// vide, Brett 14/12 : un autre contrôleur les avait reprises), il les prend ; s'il les a mais qu'elles ne sont
    /// pas faites pour cette taille, elles sont refaites.
    private func touched() {
        viewTouches += 1
        if !ownsCanvas {
            KBCrashNote.step("#\(tag) touché sans les touches (porteur #\(Self.latest?.tag ?? 0)) : reprises")
            takeCanvas()
            canvas?.setNeedsLayout()
            view.setNeedsLayout()
        } else if canvas?.unbuilt == true {
            KBCrashNote.step("#\(tag) touché, touches pas faites pour cette taille : refaites")
            canvas?.forceBuild()
        }
    }

    /// Les doigts posés sur la vue depuis la dernière apparition (carnet : un clavier vide n'en reçoit aucun).
    private var viewTouches = 0

    // MARK: Le Duo rouvert avec le clavier affiché (bug d'iOS)

    /// Chaque apparition de ce contrôleur a son numéro (une fermeture demandée pour une apparition ne vaut pas pour la suivante).
    private var appearSerial = 0
    /// Jusqu'à quand un clavier remontré fait encore partie du même dépli, quel que soit le contrôleur.
    private static var unfoldCloseUntil: TimeInterval = 0
    private static var unfoldSerial = 0

    /// Le clavier vient de passer de l'écran extérieur à l'écran intérieur alors qu'il était affiché (c'est le clavier
    /// qui en juge, voir « onUnfold »). Sur le Duo, iOS ne montre alors plus les claviers tiers : un panneau vide à la
    /// bonne taille, qui ne reçoit aucun doigt et ne se balaie pas (rapports du 19/12 : le clavier est entier de son
    /// côté ; même défaut avec un autre clavier tiers, pas avec celui d'Apple). Un clavier rouvert ensuite en touchant
    /// le champ de texte s'affiche bien. On ferme donc nous-mêmes le clavier resté affiché pendant le dépli.
    private static func screenUnfolded() {
        Self.unfoldCloseUntil = ProcessInfo.processInfo.systemUptime + 1.8
        Self.closeForUnfold("Duo rouvert avec le clavier affiché")
    }

    /// Les contrôleurs dont on voit le clavier. iOS en change pendant le dépli : avant, la fermeture était demandée
    /// à celui qui avait vu le dépli, et oubliée s'il avait déjà été remplacé (« ça marche neuf fois sur dix », 20/12).
    /// D'abord celui qui vient de partir : c'est à lui que la fermeture a été demandée le jour où elle a marché
    /// (build 281), puis ceux qu'on voit.
    private static var shownNow: [KeyboardViewController] {
        let now: TimeInterval = ProcessInfo.processInfo.systemUptime
        let all: [KeyboardViewController] = kept.allObjects
        let justLeft: [KeyboardViewController] = all.filter { $0.leaving && now - $0.leftAt < 3 }
        let showing: [KeyboardViewController] = all.filter { $0.showing && !$0.leaving }
        let targets: [KeyboardViewController] = justLeft + showing
        return targets.isEmpty ? all.filter { $0.onScreen } : targets
    }

    private static func closeForUnfold(_ why: String) {
        unfoldSerial += 1
        let serial = unfoldSerial
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
            guard serial == unfoldSerial else { return }
            let targets: [KeyboardViewController] = shownNow
            guard !targets.isEmpty else {
                KBCrashNote.step("\(why) : plus aucun clavier affiché, rien à fermer")
                return
            }
            let tags: String = targets.map { "#\($0.tag)" }.joined(separator: " ")
            KBCrashNote.step("\(tags) \(why) : fermé (iOS ne l'afficherait pas)")
            let marks: [(KeyboardViewController, Int)] = targets.map { ($0, $0.appearSerial) }
            for c in targets { c.dismissKeyboard() }
            // iOS n'a pas suivi (le même clavier est toujours là, sans être réapparu) : on redemande une fois.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                guard serial == unfoldSerial else { return }
                let still: [KeyboardViewController] = marks.filter { $0.0.showing && !$0.0.leaving && $0.0.onScreen && $0.0.appearSerial == $0.1 }.map { $0.0 }
                guard !still.isEmpty else { return }
                KBCrashNote.step("\(still.map { "#\($0.tag)" }.joined(separator: " ")) toujours affiché après la fermeture : redemandée")
                for c in still { c.dismissKeyboard() }
            }
        }
    }

    // MARK: Clavier rouvert juste après avoir été masqué (écran partagé du Duo)
    //
    // Rapport et vidéos du 20/12 : en écran partagé, on touche l'autre app (le clavier se masque) puis on revient au
    // champ de texte. iOS crée un contrôleur neuf ; s'il arrive moins d'une seconde après le départ du précédent, iOS
    // le retire environ une seconde plus tard, sans un doigt, et laisse un panneau vide. Dans le carnet, ce retrait
    // suit de 0,2 à 0,3 s la libération de l'ancien contrôleur (elle-même 1,06 s après son départ, à chaque fois). Le
    // clavier rouvert plus tard s'affiche bien. C'était déjà la suite d'événements du dépli.
    //
    // Essai : les contrôleurs masqués ne sont plus libérés tant qu'un clavier est à l'écran. Si c'est bien leur
    // libération qui fait retirer le clavier suivant, il reste affiché ; sinon rien ne change, et le carnet le dira.

    /// Les contrôleurs masqués, gardés en vie tant qu'un clavier est affiché (puis quelques secondes).
    private static var held: [KeyboardViewController] = []
    /// Le dernier contrôleur masqué, et quand.
    private static var lastLeftTag = 0
    private static var lastLeftAt: TimeInterval = 0
    /// Entre « va disparaître » et la prochaine apparition (iOS n'envoie pas toujours « a disparu »).
    private var leaving = false
    private var leftAt: TimeInterval = 0
    private var cameAt: TimeInterval = 0
    /// Combien de temps après le départ du contrôleur précédent celui-ci est apparu.
    private var gapBefore: TimeInterval = 999
    /// Le précédent avait-il servi (au moins un doigt, et pas fermé par nous) ? Dans quel champ de texte ?
    private static var lastLeftUsed = false
    private static var lastLeftDoc: UUID?
    /// Ce contrôleur a été fermé par nous parce qu'iOS ne l'aurait pas affiché.
    private var closedByUs = false
    /// Les messages d'iOS sur le texte depuis l'apparition (un clavier qu'iOS n'affiche pas en reçoit-il ?).
    private var textEvents = 0

    /// Écran partagé du Duo (retour d'un testeur, 20/12) : on touche l'autre app, le clavier se masque ; on revient
    /// au même champ de texte, iOS crée un contrôleur neuf et ne l'affiche pas (panneau vide), une fois sur deux : le
    /// clavier d'après s'affiche. Garder l'ancien contrôleur en vie n'y change rien (rapport du build 284). Comme au
    /// dépli, on ferme donc ce clavier-là : il suffit de retoucher le champ. Seulement sur l'écran intérieur, pour le
    /// même champ, quelques secondes au plus après un clavier qui servait ; jamais deux fois de suite.
    private func closeIfReopenedBlank() {
        guard Self.lastLeftTag != 0, Self.lastLeftTag != tag, gapBefore >= 0.15, gapBefore <= 3.0, Self.lastLeftUsed else { return }
        let serial = appearSerial
        let gap = gapBefore
        let prev = Self.lastLeftTag
        let prevDoc = Self.lastLeftDoc
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self, self.showing, !self.leaving, self.appearSerial == serial, self.viewTouches == 0 else { return }
            let inner: Bool = self.ownsCanvas && self.canvas?.onInnerScreen == true
            let same: Bool = prevDoc != nil && self.textDocumentProxy.documentIdentifier == prevDoc
            let what: String = String(format: "#%d rouvert %.2f s après #%d qui servait (écran intérieur %@, même champ %@)", self.tag, gap, prev, inner ? "oui" : "non", same ? "oui" : "non")
            guard inner, same else {
                KBCrashNote.step(what + " : laissé")
                return
            }
            self.closedByUs = true
            KBCrashNote.step(what + " : fermé (iOS ne l'afficherait pas)")
            for c in Self.shownNow { c.dismissKeyboard() }
        }
    }

    /// Un clavier est-il à l'écran en ce moment ?
    private static var someoneShown: Bool {
        kept.allObjects.contains { $0.showing && !$0.leaving }
    }

    private static func hold(_ c: KeyboardViewController) {
        if !held.contains(where: { $0 === c }) { held.append(c) }
        // Jamais plus d'une douzaine (alternances rapides sans fin) : les plus anciens sont rendus.
        if held.count > 12 { held.removeFirst(held.count - 12) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 4) { releaseHeld() }
    }

    /// Plus aucun clavier à l'écran : les contrôleurs masqués depuis un moment sont rendus à iOS.
    private static func releaseHeld() {
        guard !someoneShown else { return }
        let now: TimeInterval = ProcessInfo.processInfo.systemUptime
        let before: Int = held.count
        held.removeAll { $0.leaving && now - $0.leftAt > 3.5 }
        if held.count != before { KBCrashNote.step("anciens contrôleurs rendus : \(before - held.count), gardés \(held.count)") }
    }

    deinit {
        KBCrashNote.step("contrôleur #\(tag) rendu")
    }

    /// Prend le clavier partagé et le montre ici.
    private func takeCanvas() {
        showing = true
        claimedAt = ProcessInfo.processInfo.systemUptime
        ensureCanvas()
        reload()
        canvas?.appeared()
    }

    /// Plus à l'écran : on allège les caches, le clavier lui-même reste (une seule instance).
    private func releaseCanvasIfGone() {
        guard ownsCanvas, view.window == nil else { return }
        canvas?.trimMemory(flush: false)
        canvas?.disappeared()
    }

    private var settingsRelay: KBSettingsRelay?

    /// La vue du clavier accepte le clic d'iOS (UIDevice.playInputClick) : le son « clic » suit alors le réglage
    /// « Clics du clavier » d'iOS et le mode silencieux, comme le clavier d'Apple.
    override func loadView() {
        let v = KBClickInputView(frame: .zero, inputViewStyle: .keyboard)
        v.onTouch = { [weak self] in self?.touched() }
        inputView = v
    }

    override func viewDidLoad() {
        super.viewDidLoad()
        KBCrashNote.install()
        KBCrashNote.step("contrôleur #\(tag) chargé")
        let relay = KBSettingsRelay { [weak self] in self?.sharedChanged() }
        relay.start()
        settingsRelay = relay
        // L'app où l'on tape passe en arrière-plan ou revient : iOS n'annonce pas toujours la disparition du clavier,
        // et ses capteurs tournaient alors en arrière-plan (batterie).
        let nc = NotificationCenter.default
        nc.addObserver(self, selector: #selector(hostBackground), name: .NSExtensionHostDidEnterBackground, object: nil)
        nc.addObserver(self, selector: #selector(hostForeground), name: .NSExtensionHostDidBecomeActive, object: nil)
        nc.addObserver(self, selector: #selector(hostResigned), name: .NSExtensionHostWillResignActive, object: nil)
        nc.addObserver(self, selector: #selector(hostReturning), name: .NSExtensionHostWillEnterForeground, object: nil)
        // La hauteur de la dernière fois, avant même que le clavier soit construit : pas de clavier d'iOS par
        // défaut qui grandit ensuite.
        let lastH = UserDefaults.standard.double(forKey: "foldboard.lastHeight")
        if lastH > 100, heightConstraint == nil {
            let c = view.heightAnchor.constraint(equalToConstant: lastH)
            c.priority = UILayoutPriority(999)
            c.isActive = true
            heightConstraint = c
        }
        settings = KBVault.loadSettings()
        access = KBVault.loadAccess()
        // Un autre contrôleur montre encore le clavier (iOS prépare celui-ci pour un pli ou une rotation) : on ne le
        // lui retire pas avant d'apparaître vraiment.
        if Self.latest?.showing != true {
            ensureCanvas()
            reload()
        }
        requestSupplementaryLexicon { [weak self] lexicon in
            self?.lexicon = lexicon
            self?.canvas?.setLexicon(lexicon)
        }
        if !access.isPro() || Self.lastStoreCheck == 0 {
            Self.lastStoreCheck = ProcessInfo.processInfo.systemUptime
            Task { [weak self] in await self?.checkStore() }
        }
    }

    private static var lastStoreCheck: TimeInterval = 0

    @objc private func hostBackground() {
        if Self.latest === self { KBCrashNote.step("hôte : en arrière-plan") }
        if ownsCanvas { canvas?.hostWentBackground() }
    }

    @objc private func hostForeground() {
        if Self.latest === self { KBCrashNote.step("hôte : actif") }
        if ownsCanvas, onScreen { canvas?.hostCameBack() }
    }

    /// Pour le carnet seulement : l'app où l'on tape perd la main (l'autre app de l'écran partagé ?) ou revient.
    @objc private func hostResigned() {
        if Self.latest === self { KBCrashNote.step("hôte : inactif") }
    }

    @objc private func hostReturning() {
        if Self.latest === self { KBCrashNote.step("hôte : revient au premier plan") }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        let cameNow: TimeInterval = ProcessInfo.processInfo.systemUptime
        leaving = false
        cameAt = cameNow
        gapBefore = Self.lastLeftTag != 0 && Self.lastLeftTag != tag ? cameNow - Self.lastLeftAt : 999
        let after: String = gapBefore < 60 ? String(format: " · %.2f s après le départ de #%d", gapBefore, Self.lastLeftTag) : ""
        KBCrashNote.step("#\(tag) va apparaître\(after)")
        viewTouches = 0
        textEvents = 0
        closedByUs = false
        appearSerial += 1
        closeIfReopenedBlank()
        // iOS remontre parfois un clavier juste après le dépli (le même contrôleur ou un neuf) : c'est encore celui
        // qu'il n'affiche pas.
        if ProcessInfo.processInfo.systemUptime < Self.unfoldCloseUntil {
            Self.closeForUnfold("remontré par iOS juste après le dépli")
        }
        takeCanvas()
        // Les achats : relus au plus une fois toutes les dix minutes (StoreKit pèse dans la mémoire du clavier).
        let now = ProcessInfo.processInfo.systemUptime
        if !access.isPro(), now - Self.lastStoreCheck > 600 {
            Self.lastStoreCheck = now
            Task { [weak self] in await self?.checkStore() }
        }
    }

    /// Filet de sécurité : ce contrôleur est à l'écran sans le clavier (iOS le remontre parfois sans « apparition »,
    /// ou un autre contrôleur, plus à l'écran, l'avait gardé). On le reprend : jamais de clavier vide.
    override func viewWillLayoutSubviews() {
        super.viewWillLayoutSubviews()
        guard !ownsCanvas, onScreen else { return }
        guard let owner = Self.latest, owner !== self else { takeCanvas(); return }
        let settled = ProcessInfo.processInfo.systemUptime - owner.claimedAt > 1
        if !owner.showing || (settled && !owner.onScreen) {
            KBCrashNote.step("#\(tag) mis en page sans les touches (porteur #\(owner.tag), affiché \(owner.showing)) : reprises")
            takeCanvas()
        }
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        let cs = canvas.map { "\(Int($0.bounds.width))×\(Int($0.bounds.height))\($0.superview === view ? "" : " ailleurs")" } ?? "aucun"
        KBCrashNote.step("#\(tag) est apparu \(Int(view.bounds.width))×\(Int(view.bounds.height)) · clavier \(cs) · en vie \(Self.kept.allObjects.count)")
        let appeared = ProcessInfo.processInfo.systemUptime
        // Apparu sans « va apparaître » (iOS le fait parfois) : il est quand même celui qu'on montre.
        showing = true
        undelayTouches()
        // Le clavier qui ne s'affiche pas (Brett, 12/12 : il fallait le baisser puis le remonter) : à l'écran sans
        // les touches, ou les touches sans taille, ce contrôleur les reprend.
        for delay in [0.3, 1.2] {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
                // Plus affiché (masqué entre-temps), ou un autre contrôleur a pris les touches après cette apparition :
                // c'est lui qu'on voit, on ne les lui reprend pas. (Sans cela, masquer puis rouvrir le clavier, ou
                // changer de champ, en moins d'une seconde laissait le nouveau clavier vide : l'ancien reprenait
                // les touches dans sa fenêtre, qu'iOS garde un moment.)
                guard let self, self.showing, self.onScreen else { return }
                if let owner = Self.latest, owner !== self, owner.claimedAt > appeared {
                    KBCrashNote.step("#\(self.tag) sans les touches, prises depuis par #\(owner.tag) : laissées")
                    return
                }
                if self.ownsCanvas, self.canvas?.unbuilt == true, self.canvas?.isHidden == false, (self.canvas?.bounds.height ?? 0) >= 50 {
                    KBCrashNote.step("#\(self.tag) touches pas faites pour cette taille : refaites")
                    self.canvas?.forceBuild()
                    return
                }
                let empty = !self.ownsCanvas || (self.canvas?.bounds.height ?? 0) < 50 || self.canvas?.isHidden == true
                guard empty else { return }
                KBCrashNote.step("#\(self.tag) à l'écran sans clavier (\(self.ownsCanvas ? "touches sans taille" : "pas porteur, porteur #\(Self.latest?.tag ?? 0)")) : repris")
                self.takeCanvas()
                self.canvas?.setNeedsLayout()
                self.view.setNeedsLayout()
            }
        }
        // L'état une fois posé, pour comparer une apparition vide et une bonne dans le carnet.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, self.showing, self.isViewLoaded else { return }
            var line: String = "#\(self.tag) état · porteur \(self.ownsCanvas ? "oui" : "non (#\(Self.latest?.tag ?? 0))")"
            let w = self.view.window
            line += " · fenêtre \(w == nil ? "aucune" : (w?.isHidden == true ? "cachée" : "oui"))"
            if let c = KeyboardCanvas.shared { line += " · " + c.stateLine }
            KBCrashNote.step(line)
            // Ce qu'iOS dit de ce clavier : sa scène, son apparence, le champ de texte, les messages reçus sur le texte.
            let scene: String
            switch w?.windowScene?.activationState {
            case .foregroundActive?: scene = "active"
            case .foregroundInactive?: scene = "inactive"
            case .background?: scene = "arrière-plan"
            case .unattached?: scene = "détachée"
            default: scene = "aucune"
            }
            let look: String = self.traitCollection.activeAppearance == .active ? "active" : "inactive"
            let doc: UUID = self.textDocumentProxy.documentIdentifier
            let sameDoc: String = Self.lastLeftDoc == nil ? "" : (doc == Self.lastLeftDoc ? ", le même que #\(Self.lastLeftTag)" : ", un autre que #\(Self.lastLeftTag)")
            KBCrashNote.step("#\(self.tag) hôte · scène \(scene) · apparence \(look) · champ \(doc.uuidString.prefix(4))\(sameDoc) · messages texte \(self.textEvents) · gardés \(Self.held.count)")
        }
        // Certains gestes du système s'installent un peu après l'apparition.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self] in self?.undelayTouches() }
        if !showTrialOver() { showUpdateNotice() }
    }

    /// Une version plus récente est sur l'App Store (l'app l'a vu) : on le dit deux fois au plus, par version.
    /// Le clavier ne va jamais sur internet : il lit seulement ce que l'app a noté.
    private func showUpdateNotice() {
        guard let v = KBVersion.updateAvailable else { return }
        let key = "foldboard.updateNotice." + v
        let shown = UserDefaults.standard.integer(forKey: key)
        guard shown < 2 else { return }
        UserDefaults.standard.set(shown + 1, forKey: key)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            self?.canvas?.notice(L("New version of Foldboard: update it in the App Store"))
        }
    }

    /// L'essai est fini : le clavier ne suit plus la main. On le dit clairement, les 3 premières fois.
    @discardableResult
    private func showTrialOver() -> Bool {
        // Sans lecture fiable (accès complet coupé, réinstall) on ne dit pas « essai fini » : ce serait un faux état.
        guard KBVault.accessTrusted, access.trialOver() else { return false }
        let key = "foldboard.trialOverShown"
        let shown = UserDefaults.standard.integer(forKey: key)
        guard shown < 3 else { return false }
        UserDefaults.standard.set(shown + 1, forKey: key)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { [weak self] in
            self?.canvas?.notice(L("Trial over: open Foldboard to unlock Pro"))
        }
        return true
    }

    /// iOS retient les appuis rapides (il attend de voir si c'est un de ses gestes) et en avale certains :
    /// des lettres manquaient en tapant vite. Les appuis arrivent maintenant tout de suite au clavier, qui écrit
    /// la lettre dès que le doigt se pose : même si iOS reprend l'appui ensuite, la lettre est écrite.
    private func undelayTouches() {
        var v: UIView? = view
        while let cur = v {
            cur.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
            v = cur.superview
        }
        view.window?.gestureRecognizers?.forEach { $0.delaysTouchesBegan = false }
    }

    override func didReceiveMemoryWarning() {
        super.didReceiveMemoryWarning()
        // Tous les contrôleurs encore en vie reçoivent l'alerte : le clavier partagé ne la traite qu'une fois.
        if ownsCanvas { canvas?.memoryWarning() } else if Self.latest == nil { KeyboardCanvas.shared?.memoryWarning() }
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        let onKeys: Int = ownsCanvas ? (canvas?.touchesSinceAppear ?? 0) : -1
        let bar: String = ownsCanvas ? (canvas?.barShort ?? "") : ""
        KBCrashNote.step("#\(tag) va disparaître (porte le clavier : \(ownsCanvas)) · doigts sur la vue \(viewTouches), sur les touches \(onKeys)\(bar.isEmpty ? "" : " · " + bar)")
        // Seulement si le clavier est encore ici : un contrôleur remplacé ne l'éteint pas sous le suivant.
        if ownsCanvas { canvas?.disappeared() }
        let leftNow: TimeInterval = ProcessInfo.processInfo.systemUptime
        let life: TimeInterval = leftNow - cameAt
        // (iOS annonce parfois deux fois le même départ : le premier compte.)
        if !leaving {
            Self.lastLeftUsed = !closedByUs && viewTouches > 0
            Self.lastLeftDoc = textDocumentProxy.documentIdentifier
            Self.lastLeftTag = tag
            Self.lastLeftAt = leftNow
            leftAt = leftNow
        }
        leaving = true
        Self.hold(self)
        // Rouvert juste après le précédent, puis retiré presque aussitôt sans un doigt : c'est iOS qui l'a retiré, et
        // il laisse un panneau vide à sa place. Si aucun autre clavier n'a pris la suite, on demande la fermeture :
        // mieux vaut pas de clavier (on retouche le champ) qu'un panneau vide.
        if !closedByUs, gapBefore < 1.5, life < 2.5, viewTouches == 0 {
            let serial = appearSerial
            let gap = gapBefore
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                guard let self, self.leaving, self.appearSerial == serial, !Self.someoneShown else { return }
                KBCrashNote.step(String(format: "#%d retiré par iOS %.2f s après être apparu, sans un doigt (rouvert %.2f s après le précédent) : fermeture demandée", self.tag, life, gap))
                self.dismissKeyboard()
            }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        KBCrashNote.step("#\(tag) a disparu")
        showing = false
        // Un peu plus tard, si le clavier n'est vraiment plus à l'écran, on le rend (iOS envoie parfois ce message
        // alors que le clavier reste affiché : dans ce cas on n'y touche pas).
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.releaseCanvasIfGone() }
    }

    override func selectionDidChange(_ textInput: UITextInput?) {
        super.selectionDidChange(textInput)
        textEvents += 1
        if ownsCanvas { canvas?.textChanged() }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
        textEvents += 1
        if ownsCanvas { canvas?.textChanged() }
    }

    /// L'app (ou ce clavier lui-même) vient d'enregistrer. Seul le contrôleur qui porte le clavier relit, et le
    /// clavier n'est refait que si quelque chose a vraiment changé. Avant, chaque enregistrement du clavier (le côté
    /// de la main, un mot gardé, la taille de l'écran) revenait par cette notification à tous les contrôleurs encore
    /// en vie : chacun prenait le clavier pour lui et le refaisait, parfois sous le doigt.
    private func sharedChanged() {
        guard ownsCanvas, let c = canvas else { return }
        let fresh = KBVault.loadAccess()
        let proChanged = fresh.isPro() != access.isPro()
        access = fresh
        let stored = KBVault.loadSettings()
        let adopt = !KBVault.isOwn(stored) && c.shouldAdopt(stored)
        guard adopt || proChanged else { return }
        if adopt { settings = stored }
        c.configure(settings: settings, pro: access.isPro())
        applyHeight(c)
    }

    private func reload() {
        settings = KBVault.loadSettings()
        access = KBVault.loadAccess()
        let c = ensureCanvas()
        c.configure(settings: settings, pro: access.isPro())
        applyHeight(c)
    }

    /// La hauteur demandée à iOS. Elle dépend de la largeur du clavier (grandes touches sur l'écran déplié) : tant
    /// que le clavier n'est pas mis en page dans cette vue, on garde la hauteur de la dernière fois plutôt qu'une
    /// hauteur calculée sur une taille provisoire. Le clavier la redemande lui-même dès sa première mise en page.
    private func applyHeight(_ c: KeyboardCanvas, settled: Bool = false) {
        if !settled, !c.heightIsReliable, heightConstraint != nil { return }
        let h = c.preferredHeight
        UserDefaults.standard.set(Double(h), forKey: "foldboard.lastHeight")
        if let c = heightConstraint {
            if abs(c.constant - h) > 0.5 {
                KBCrashNote.step("#\(tag) hauteur \(Int(c.constant)) → \(Int(h))")
                c.constant = h
            }
        } else {
            let c = view.heightAnchor.constraint(equalToConstant: h)
            c.priority = UILayoutPriority(999)
            c.isActive = true
            heightConstraint = c
        }
    }

    /// Si l'app n'a pas pu partager l'accès (trousseau), le clavier regarde lui-même les achats.
    @discardableResult
    private func checkStore() async -> Bool {
        // L'app a peut-être débloqué Pro depuis : on relit d'abord le coffre.
        let stored = KBVault.loadAccess()
        // Version de test : fin d'essai simulée depuis l'app, on ne regarde pas les vrais achats.
        if stored.simulated == true { return stored.isPro() }
        if stored.isPro() && !access.isPro() {
            await MainActor.run {
                self.access = stored
                self.canvas?.configure(settings: self.settings, pro: true)
            }
            return true
        }
        guard !access.isPro() else { return true }
        var found = access
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.revocationDate == nil else { continue }
            if t.productID == KBProducts.pro { found.purchased = true }
            if t.productID == KBProducts.trial {
                found.trialStart = min(found.trialStart ?? t.originalPurchaseDate, t.originalPurchaseDate)
            }
        }
        // StoreKit muet (accès complet coupé) ne doit pas effacer un achat déjà connu.
        if !found.isPro(), access.purchased || access.trialStart != nil { return access.isPro() }
        let pro = found.isPro()
        if found.purchased != access.purchased || found.trialStart != access.trialStart {
            await MainActor.run {
                self.access = found
                KBVault.save(found)
                self.canvas?.configure(settings: self.settings, pro: pro)
            }
        }
        return pro
    }

    // MARK: KBInput

    func kbInsert(_ text: String) { textDocumentProxy.insertText(text) }
    func kbDelete() { textDocumentProxy.deleteBackward() }
    func kbMoveCursor(_ offset: Int) { textDocumentProxy.adjustTextPosition(byCharacterOffset: offset) }
    func kbTextBefore() -> String? { textDocumentProxy.documentContextBeforeInput }
    func kbTextAfter() -> String? { textDocumentProxy.documentContextAfterInput }
    func kbNextKeyboard() { advanceToNextInputMode() }
    func kbDismiss() { dismissKeyboard() }
    func kbSettingsChanged(_ settings: KBSettings) {
        self.settings = settings
        KBVault.save(settings)
        if let c = canvas { heightConstraint?.constant = c.preferredHeight }
    }
    var kbNeedsGlobe: Bool { needsInputModeSwitchKey }
    var kbInputController: UIInputViewController? { self }
    var kbFullAccess: Bool { hasFullAccess }
    var kbReturnType: UIReturnKeyType { textDocumentProxy.returnKeyType ?? .default }
    func kbRecheckPro(_ done: @escaping (Bool) -> Void) {
        Task {
            let ok = await checkStore()
            await MainActor.run { done(ok) }
        }
    }
}

/// Le groupe d'app a changé (l'app a bougé un interrupteur) : on relit, sans garder le clavier en mémoire en trop.
final class KBSettingsRelay {
    private let onFire: () -> Void
    init(_ onFire: @escaping () -> Void) { self.onFire = onFire }

    func start() {
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(),
            { _, observer, _, _, _ in
                guard let observer else { return }
                let relay = Unmanaged<KBSettingsRelay>.fromOpaque(observer).takeUnretainedValue()
                DispatchQueue.main.async { relay.onFire() }
            },
            KBVault.settingsNote.rawValue, nil, .deliverImmediately)
    }

    deinit {
        KBCrashNote.step("contrôleur libéré")
        CFNotificationCenterRemoveObserver(CFNotificationCenterGetDarwinNotifyCenter(),
            Unmanaged.passUnretained(self).toOpaque(), KBVault.settingsNote, nil)
    }
}

/// La vue d'un clavier qui joue le clic d'iOS.
final class KBClickInputView: UIInputView, UIInputViewAudioFeedback {
    var enableInputClicksWhenVisible: Bool { true }
    /// Un doigt vient de se poser dans cette vue (prévenu une fois par toucher).
    var onTouch: (() -> Void)?
    private var lastTouch: TimeInterval = 0

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if let event, event.type == .touches, event.timestamp != lastTouch, self.point(inside: point, with: event) {
            lastTouch = event.timestamp
            onTouch?()
        }
        return super.hitTest(point, with: event)
    }
}
