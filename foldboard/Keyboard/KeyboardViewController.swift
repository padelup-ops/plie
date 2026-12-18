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

    /// Les doigts arrivés sur la vue de ce contrôleur depuis son apparition (clavier vide : le doigt arrive-t-il ?).
    private var viewTouches = 0

    /// Les doigts de suite restés sans effet, et les remises à neuf faites depuis l'apparition.
    private var deadTouches = 0
    private var heals = 0

    /// Le clavier vide de Brett (rapport du 17/12, build 274) : ce contrôleur porte bien les touches, elles sont mises
    /// en page à la bonne taille, sa vue reçoit les doigts, mais aucun n'arrive aux touches et rien n'est dessiné.
    /// Un doigt posé sur les touches (ou sur rien du tout) qui n'arrive pas au clavier dans la demi-seconde est
    /// « sans effet » ; au deuxième de suite (au premier si le doigt n'a même pas trouvé le clavier), le clavier est
    /// remis à neuf dans cette vue, comme le fait masquer puis rouvrir le clavier.
    private func hitResult(_ hit: UIView?) {
        guard ownsCanvas, let c = canvas else { return }
        let name: String = hit.map { String(describing: type(of: $0)) } ?? "rien"
        // Vidéo de Brett (18/12, build 276) : il touche le panneau vide plusieurs fois, rien ne revient. Le doigt ne
        // trouvait donc ni les touches ni « rien » (ces deux cas étaient réparés) : il trouvait autre chose que le
        // clavier, alors que le clavier couvre toute cette vue. Tout doigt qui ne tombe pas dans le clavier est
        // maintenant anormal : on note ce qu'il a trouvé et on remet le clavier devant, visible, tout de suite.
        var inKeys = false
        if let hit { inKeys = hit.isDescendant(of: c) }
        if !inKeys {
            DispatchQueue.main.async { [weak self, weak c] in
                guard let self, let c, self.ownsCanvas, self.heals < 3 else { return }
                self.heals += 1
                KBCrashNote.step("#\(self.tag) doigt hors des touches (trouvé : \(name)) · " + self.viewLine)
                KBCrashNote.step("#\(self.tag) … " + c.stateLine)
                self.mendView("doigt hors des touches", deep: true)
                c.revive(in: self.view)
                self.takeCanvas()
                self.view.setNeedsLayout()
                c.forceBuild()
                KBCrashNote.step("#\(self.tag) clavier remis à neuf (\(self.heals)) · " + self.viewLine)
            }
            return
        }
        guard hit === c || hit is KeyView else { deadTouches = 0; return }
        let before = c.touchesSinceAppear
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [weak self, weak c] in
            guard let self, let c, self.ownsCanvas, self.showing else { return }
            if c.touchesSinceAppear != before { self.deadTouches = 0; return }
            self.deadTouches += 1
            KBCrashNote.step("#\(self.tag) doigt sans effet \(self.deadTouches) (trouvé : \(name)) · " + c.stateLine)
            guard self.deadTouches >= 2, self.heals < 3 else { return }
            self.heals += 1
            self.deadTouches = 0
            self.mendView("doigts sans effet", deep: true)
            c.revive(in: self.view)
            self.takeCanvas()
            self.view.setNeedsLayout()
            c.forceBuild()
            KBCrashNote.step("#\(self.tag) clavier remis à neuf (\(self.heals)) · " + c.stateLine)
        }
    }

    /// Cette vue en une ligne : sa taille, si elle se voit, et ce qu'elle contient, dans l'ordre (le dernier est devant).
    private var viewLine: String {
        let subs: String = view.subviews.map { String(describing: type(of: $0)) }.joined(separator: " > ")
        var line: String = "vue \(Int(view.bounds.width))×\(Int(view.bounds.height)) alpha \(Int(view.alpha * 100))"
        if view.isHidden { line += " cachée" }
        if !view.isUserInteractionEnabled { line += " doigts refusés" }
        line += " · dedans : " + subs
        if let p = view.superview {
            line += " · parent \(String(describing: type(of: p))) alpha \(Int(p.alpha * 100))"
            if p.isHidden { line += " caché" }
        }
        return line
    }

    /// Ce qui empêche de voir ou de toucher les touches dans cette vue, réparé sur place : une vue d'iOS passée devant
    /// le clavier (le fond du clavier, refait par iOS quand le Duo se rouvre), le clavier caché ou transparent, et,
    /// si `deep`, la vue elle-même cachée ou transparente. Rien n'est fait, ni écrit, quand tout va bien.
    private func mendView(_ why: String, deep: Bool) {
        guard ownsCanvas, let c = canvas else { return }
        var found: [String] = []
        if let top = view.subviews.last, top !== c {
            found.append("\(String(describing: type(of: top))) devant les touches")
            view.bringSubviewToFront(c)
        }
        if c.isHidden { c.isHidden = false; found.append("touches cachées") }
        if c.alpha < 0.99 { found.append("touches à \(Int(c.alpha * 100)) %"); c.alpha = 1 }
        if !c.isUserInteractionEnabled { c.isUserInteractionEnabled = true; found.append("touches sans doigts") }
        if deep {
            if !c.transform.isIdentity { c.transform = .identity; found.append("touches déplacées") }
            if view.isHidden { view.isHidden = false; found.append("vue cachée") }
            if view.alpha < 0.99 { found.append("vue à \(Int(view.alpha * 100)) %"); view.alpha = 1 }
            if !view.isUserInteractionEnabled { view.isUserInteractionEnabled = true; found.append("vue sans doigts") }
        }
        guard !found.isEmpty else { return }
        KBCrashNote.step("#\(tag) \(why) : " + found.joined(separator: ", ") + " → réparé")
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        mendView("mise en page", deep: false)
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
        v.onHit = { [weak self] hit in self?.hitResult(hit) }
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
        if ownsCanvas { canvas?.hostWentBackground() }
    }

    @objc private func hostForeground() {
        if ownsCanvas, onScreen { canvas?.hostCameBack() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        KBCrashNote.step("#\(tag) va apparaître")
        viewTouches = 0
        deadTouches = 0
        heals = 0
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
        // L'état une demi-seconde après l'apparition : si le clavier est vide (Brett, 15/12, build 272 : toucher le
        // vide ne ramène rien), le carnet dit où sont les touches et si elles sont dessinées.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in
            guard let self, self.showing else { return }
            var win = "aucune"
            if let w = self.view.window { win = w.isHidden ? "cachée" : "oui" }
            let owner: Int = Self.latest?.tag ?? 0
            let keys: String = KeyboardCanvas.shared?.stateLine ?? "aucun clavier"
            var line: String = "#\(self.tag) état · porteur \(self.ownsCanvas) (#\(owner)) · vue \(Int(self.view.bounds.width))×\(Int(self.view.bounds.height))"
            line += " fenêtre \(win) · " + keys
            KBCrashNote.step(line)
            KBCrashNote.step("#\(self.tag) " + self.viewLine)
        }
        // Une seconde après l'apparition (l'animation d'iOS est finie) : tout ce qui cacherait encore les touches.
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
            guard let self, self.showing else { return }
            self.mendView("après l'apparition", deep: true)
        }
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
        let onKeys: Int = KeyboardCanvas.shared?.touchesSinceAppear ?? -1
        KBCrashNote.step("#\(tag) va disparaître (porte le clavier : \(ownsCanvas)) · doigts sur la vue \(viewTouches), sur les touches \(onKeys)")
        // Seulement si le clavier est encore ici : un contrôleur remplacé ne l'éteint pas sous le suivant.
        if ownsCanvas { canvas?.disappeared() }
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
        if ownsCanvas { canvas?.textChanged() }
    }

    override func textDidChange(_ textInput: UITextInput?) {
        super.textDidChange(textInput)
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
            if abs(c.constant - h) > 0.5 { c.constant = h }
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
    /// Ce que ce doigt a trouvé sous lui (rien, cette vue, le clavier, un bouton…).
    var onHit: ((UIView?) -> Void)?
    private var lastTouch: TimeInterval = 0

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        var fresh = false
        if let event, event.type == .touches, event.timestamp != lastTouch, self.point(inside: point, with: event) {
            lastTouch = event.timestamp
            fresh = true
            onTouch?()
        }
        let hit = super.hitTest(point, with: event)
        if fresh { onHit?(hit) }
        return hit
    }
}
