import SwiftUI
import UIKit
import WidgetKit

/// Le compteur : il écoute la charnière tant que l'app est à l'écran,
/// et reçoit les plis de l'automatisation Raccourcis « iPhone fermé » quand elle n'y est pas.
@Observable
final class ClapetModel {
    /// Le compteur de l'app en cours (pour les actions Raccourcis qui tournent dans l'app).
    static weak var current: ClapetModel?

    private(set) var stats = ClapetVault.load()
    /// Angle de la charnière (degrés), nil si l'appareil n'en a pas.
    private(set) var degrees: Double?
    private(set) var hasHinge = false
    private(set) var isClosed = false
    /// Change à chaque clapet (pour l'animation).
    private(set) var claps = 0
    private(set) var lastClapAt = Date.distantPast

    private(set) var soundOn: Bool
    private(set) var hapticsOn: Bool

    func setSound(_ on: Bool) {
        soundOn = on
        UserDefaults.standard.set(on, forKey: "sound")
    }

    func setHaptics(_ on: Bool) {
        hapticsOn = on
        UserDefaults.standard.set(on, forKey: "haptics")
    }

    /// « Pourquoi tu l'ouvres ? » est à l'écran.
    var askWhy = false
    @ObservationIgnored private var state: Bool?   // vrai : fermé, faux : ouvert, nil : pas encore vu
    /// La charnière était en train de se refermer (pour l'écran qui s'éteint avant la fin du geste).
    @ObservationIgnored private var closing = false
    @ObservationIgnored private var lastAngleAt = Date.distantPast
    /// L'app revient à l'écran : la prochaine lecture de la charnière peut relancer la mesure du temps ouvert.
    @ObservationIgnored private var resumed = false
    /// Un même pli peut arriver par la charnière et par l'automatisation : on ne le compte qu'une fois.
    @ObservationIgnored private var lastHingeClose = Date.distantPast
    @ObservationIgnored private var lastAutoClose = Date.distantPast
    @ObservationIgnored private var lastHingeOpen = Date.distantPast
    @ObservationIgnored private var lastAutoOpen = Date.distantPast
    private let sameFold: TimeInterval = 3
    /// L'automatisation Raccourcis suit-elle les plis vus par la charnière ? (voir AutoHealth)
    private(set) var autoHealth = AutoHealth()
    /// Le test en direct de l'écran « Comptage automatique », quand il est lancé.
    private(set) var autoTest: AutoTest?
    @ObservationIgnored private var lastWidgetReload = Date.distantPast
    @ObservationIgnored private var pendingReload = false

    init() {
        let d = UserDefaults.standard
        soundOn = d.object(forKey: "sound") as? Bool ?? false
        hapticsOn = d.object(forKey: "haptics") as? Bool ?? true
        if Demo.seeded { Demo.seed(&stats) }
        autoHealth = Demo.seeded ? Demo.autoHealth : AutoHealth.load(seed: stats.autoLast)
        ClapetModel.current = self
        if !Demo.seeded { WhyRule.settleDefault(answered: !stats.whyLog.isEmpty) }
        // Fondateur : ouvert avant le 1er décembre 2026 (gardé pour toujours).
        if FounderRule.open && !stats.founder && !Demo.seeded { stats.founder = true; ClapetVault.save(stats) }
        // Lancée avant le premier déverrouillage (après un redémarrage) : dès que l'iPhone est déverrouillé, on
        // relit les vrais chiffres au lieu de garder les chiffres vides chargés au lancement.
        NotificationCenter.default.addObserver(forName: UIApplication.protectedDataDidBecomeAvailableNotification, object: nil, queue: .main) { [weak self] _ in
            self?.reload()
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    // MARK: Charnière

    /// `closed` : l'état donné par iOS (nil s'il ne sait pas). `degrees` : l'angle.
    func hinge(closed: Bool?, degrees: Double?) {
        guard let degrees else { return }
        hasHinge = true
        if let previous = self.degrees {
            if degrees < previous - 0.5 { closing = true } else if degrees > previous + 0.5 { closing = false }
        }
        lastAngleAt = Date()
        self.degrees = degrees
        guard let nowClosed = ClapetStats.hingeReading(closed: closed, degrees: degrees, wasClosed: state) else { return }
        isClosed = nowClosed
        if !nowClosed { autoTestReopened() }
        // Vu ouvert sans ouverture en cours (app lancée Duo ouvert) : on commence à mesurer.
        if !nowClosed && stats.openSince == nil && (state != false || resumed) { stats.startOpen(); BreakReminder.schedule(stats) }
        resumed = false
        defer { state = nowClosed }
        guard let previous = state, previous != nowClosed else { return }
        // Une lecture de la charnière alors que l'app n'est plus à l'écran (iPhone en veille) : on note l'état sans
        // compter, pour ne pas compter un pli fantôme.
        if MainActor.assumeIsolated({ UIApplication.shared.applicationState == .background }) {
            FoldJournal.note("\(nowClosed ? "close" : "open") · hinge ignored (app in background)")
            return
        }
        if nowClosed { clap(source: "hinge") } else { opened() }
    }

    /// L'app quitte l'écran. Si c'est parce que le Duo se referme (l'écran s'éteint pendant le geste),
    /// iOS ne nous donne pas la fin du mouvement : on compte quand même ce pli.
    func leavingScreen() {
        guard state == false, closing, let d = degrees, d < 75,
              Date().timeIntervalSince(lastAngleAt) < 1.2 else {
            // Sans l'automatisation, on ne saura pas quand le Duo se ferme : on arrête de mesurer ici.
            if stats.autoLast == nil && stats.openSince != nil {
                stats.endOpen()
                changed()
            }
            return
        }
        state = true
        isClosed = true
        clap(source: "leaving screen")
    }

    // MARK: Compter

    /// Un pli vu par l'app (charnière, ou toucher sans charnière).
    func clap(source: String = "tap") {
        lastHingeClose = Date()
        // Un vrai pli vu par la charnière : l'automatisation doit suivre.
        if source != "tap" {
            autoTest?.hingeClosed = Date()
            health { $0.hingeClose() }
        }
        if soundOn { ClapetSound.shared.play(ClapetSound.closeEffect) }
        if hapticsOn { ClapetHaptics.clap() }
        // Déjà compté par l'automatisation il y a un instant ?
        guard Date().timeIntervalSince(lastAutoClose) > sameFold else {
            FoldJournal.note("close · \(source) (already counted)")
            return
        }
        FoldJournal.note("close · \(source)")
        countClose()
    }

    private func opened() {
        FoldJournal.note("open · hinge")
        lastHingeOpen = Date()
        if autoTest?.hingeClosed != nil { autoTest?.hingeOpened = Date() }
        health { $0.hingeOpen() }
        if soundOn { ClapetSound.shared.play(.pop) }
        if hapticsOn { ClapetHaptics.tick() }
        guard Date().timeIntervalSince(lastAutoOpen) > sameFold else { return }
        stats.addOpen()
        stats.noteOpen()
        stats.startOpen(event: true)
        changed()
        if WhyRule.claim(plus: stats.plus) { askWhy = true }
    }

    /// La raison donnée à l'ouverture (Foldly+).
    func recordWhy(_ reason: WhyReason) {
        stats.addWhy(reason)
        askWhy = false
        if hapticsOn { ClapetHaptics.tick() }
        changed()
    }

    /// Un pli envoyé par l'automatisation Raccourcis « iPhone fermé ». Faux : pli fantôme de la nuit, ignoré.
    @discardableResult
    func automationClose(screen: Double? = nil) -> Bool {
        let idle = FoldJournal.idleNight(stats)
        guard NightGhost.judge({ $0.close(stats, idle: idle) }) == .real else {
            FoldJournal.note("close · automation (night, charging: stray signal ignored)")
            stats.autoLast = Date()
            ClapetVault.save(stats)
            return false
        }
        lastAutoClose = Date()
        stats.autoLast = Date()
        health { $0.autoClose(screen: screen) }
        if Date().timeIntervalSince(lastHingeClose) > sameFold && !stats.isRepeatClose() {
            FoldJournal.note("close · automation")
            countClose()
        } else {
            FoldJournal.note("close · automation (already counted)")
            changed()
        }
        // L'app peut être remise en veille juste après : les widgets tout de suite.
        WidgetCenter.shared.reloadAllTimelines()
        return true
    }

    /// Une ouverture envoyée par l'automatisation Raccourcis « iPhone ouvert ». Faux : signal parasite de la nuit, ignoré.
    @discardableResult
    func automationOpen(screen: Double? = nil) -> Bool {
        let idle = FoldJournal.idleNight(stats)
        switch NightGhost.judge({ $0.open(stats, idle: idle) }) {
        case .real:
            break
        case .stray:
            FoldJournal.note("open · automation (night, charging: stray signal ignored)")
            stats.autoLast = Date()
            ClapetVault.save(stats)
            return false
        case .undo(let before):
            FoldJournal.note("open · automation (night, charging: stray signals, last close undone)")
            stats = before
            stats.autoLast = Date()
            changed()
            WidgetCenter.shared.reloadAllTimelines()
            return false
        }
        lastAutoOpen = Date()
        stats.autoLast = Date()
        health { $0.autoOpen(screen: screen) }
        if Date().timeIntervalSince(lastHingeOpen) > sameFold {
            FoldJournal.note(stats.closeIfMissed() ? "open · automation (+ inferred close)" : "open · automation")
            stats.addOpen()
        } else {
            FoldJournal.note("open · automation (already counted)")
        }
        stats.noteOpen()
        stats.startOpen(event: true)
        changed()
        WhyRule.askByNotification(plus: stats.plus)
        WidgetCenter.shared.reloadAllTimelines()
        return true
    }

    /// Raccourci « Foldly repos » : le téléphone ne sert pas (clapet://repos) ou sert de nouveau (clapet://utilise).
    func setRest(_ resting: Bool) {
        if resting { stats.startRest() } else { stats.endRest() }
        changed()
    }

    /// Heures de repos : le Duo ouvert dans cette plage compte comme au repos.
    func setNight(on: Bool? = nil, from: Int? = nil, to: Int? = nil) {
        if let on { stats.nightOn = on }
        if let from { stats.nightFrom = from }
        if let to { stats.nightTo = to }
        changed()
    }

    private func countClose() {
        let before = stats.today
        stats.addClose()
        stats.endOpen(event: true)
        LimitAlerts.check(before: before, after: stats.today, limit: stats.activeLimit, plus: stats.plus)
        claps += 1
        lastClapAt = Date()
        changed()
    }

    /// La limite du jour, facultative (désactivée par défaut : Foldly compare à la moyenne).
    func setGoalOn(_ on: Bool) {
        stats.goalOn = on
        changed()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// Chaque mouvement compte (ouvrir + fermer = 2) : seul l'affichage change.
    func setEachMove(_ on: Bool) {
        stats.eachMove = on
        changed()
        WidgetCenter.shared.reloadAllTimelines()
    }

    func setGoal(_ g: Int) {
        stats.goal = max(5, min(2000, g))
        changed()
    }

    /// Corrections à la main : les plis d'aujourd'hui et le total depuis le début.
    /// `nil` : pas touché. Sans total donné, le total suit la correction d'aujourd'hui.
    func adjust(today: Int?, total: Int?, totalOpens: Int? = nil, past: (date: Date, closes: Int, opens: Int)? = nil) {
        // Corriger le compteur peut le faire baisser : c'est voulu.
        ClapetVault.allowDecreaseOnce = true
        if let past { stats.setPastDay(closes: past.closes, opens: past.opens, on: past.date) }
        if let today { stats.setCloses(today) }
        if let total { stats.setTotal(total) }
        if let totalOpens { stats.setTotalOpens(totalOpens) }
        if past != nil || today != nil || total != nil { stats.handEdited = true }
        flush()
    }

    /// Un historique importé (fichier) : rend le nombre de jours ajoutés.
    @discardableResult
    func importHistory(_ imp: HistoryImport) -> Int {
        let n = stats.importHistory(imp)
        if n > 0 { stats.handEdited = true }
        flush()
        return n
    }

    func reset() {
        ClapetVault.allowDecreaseOnce = true
        var fresh = ClapetStats()
        fresh.goal = stats.goal
        fresh.goalOn = stats.goalOn
        fresh.plus = stats.plus
        fresh.theme = stats.theme
        fresh.widgetLook = stats.widgetLook
        fresh.widgetTotalFirst = stats.widgetTotalFirst
        fresh.founder = stats.founder
        stats = fresh
        changed()
    }

    // MARK: Foldly+

    /// Écrit dans le coffre partagé, pour que les widgets se débloquent aussitôt.
    func setPlus(_ on: Bool) {
        guard stats.plus != on else { return }
        stats.plus = on
        // Le coffre garde d'habitude Foldly+ quoi qu'il arrive : ici, la fin est sûre.
        if !on { ClapetVault.dropPlusOnce = true }
        flush()
    }

    func setWidgetLook(_ look: Int) {
        stats.widgetLook = look
        flush()
    }

    func setWidgetTotalFirst(_ on: Bool) {
        stats.widgetTotalFirst = on
        flush()
        WidgetCenter.shared.reloadAllTimelines()
    }

    /// « J'ai un nouveau Duo » : la charnière repart de zéro, l'historique et le total de tous les Duo restent.
    func startNewDuo() {
        stats.duoStart = stats.totalCloses
        stats.duoSince = Date()
        stats.handEdited = false
        changed()
    }

    func setTheme(_ theme: ClapetTheme) {
        stats.theme = theme.rawValue
        flush()
    }

    /// Alertes de limite (Foldly+).
    private(set) var alertsOn = LimitAlerts.enabled

    /// Renvoie faux si iOS refuse les notifications.
    @MainActor
    func setAlerts(_ on: Bool) async -> Bool {
        if on {
            let ok = await LimitAlerts.requestPermission()
            LimitAlerts.setEnabled(ok)
            alertsOn = ok
            return ok
        }
        LimitAlerts.setEnabled(false)
        alertsOn = false
        return true
    }

    // MARK: L'automatisation répond-elle ?

    private func health(_ change: (inout AutoHealth) -> Void) {
        guard !Demo.seeded else { return }
        var h = autoHealth
        change(&h)
        guard h != autoHealth else { return }
        autoHealth = h
        h.save()
    }

    /// À signaler sur l'accueil : l'automatisation a déjà marché, et ne suit plus les plis vus par la charnière.
    var autoSilent: Bool { stats.autoLast != nil && autoHealth.silent }
    /// Les automatisations envoient « fermé » et « ouvert » ensemble (voir AutoHealth.together).
    var autoTogether: Bool { stats.autoLast != nil && autoHealth.together }

    /// Jamais répondu, et ce n'est plus normal : installée sans réponse, ou déjà plusieurs plis (voir AutoSetup).
    var autoNeedsHelp: Bool {
        guard !Demo.seeded else { return false }
        return AutoSetup.needsHelp(autoLast: stats.autoLast,
                                   installed: UserDefaults.standard.object(forKey: AutoSetup.installedKey) as? Date,
                                   folds: stats.totalCloses)
    }
    /// Les plis sont bien comptés quand l'app est fermée.
    var autoCounting: Bool { stats.autoLast != nil && !autoSilent && !autoTogether }

    /// « Ne plus me le dire » (jusqu'à ce que l'automatisation réponde de nouveau).
    func muteAutoAlert() {
        health {
            $0.muted = true
            // Mal réglées : on repart de zéro, l'alerte revient seulement si les paires continuent.
            $0.paired = []
        }
    }

    /// Le test en direct : Foldly attend un pli puis une ouverture, et regarde quelles automatisations suivent.
    func startAutoTest() {
        autoTest = AutoTest(started: Date())
    }

    func endAutoTest() {
        autoTest = nil
    }

    /// Pendant le test, le Duo est de nouveau ouvert et l'app à l'écran, sans que la charnière ait donné l'ouverture
    /// (ou la fermeture) : l'automatisation « fermé » a répondu, donc le geste a bien eu lieu.
    private func autoTestReopened() {
        guard let test = autoTest, test.hingeOpened == nil else { return }
        let answered = autoHealth.closeLast.map { $0 >= test.started } ?? false
        guard answered, MainActor.assumeIsolated({ UIApplication.shared.applicationState == .active }) else { return }
        autoTest?.hingeOpened = Date()
    }

    // MARK: Sauvegarde et widgets

    func reload() {
        resumed = true
        guard !Demo.seeded else { return }
        health { $0.settle() }
        let plus = stats.plus
        let loaded = ClapetVault.load()
        // iPhone pas encore déverrouillé depuis le redémarrage : on garde ce qu'on a (rien n'est lisible).
        guard !ClapetVault.lastLoadLocked else { return }
        // Ce qui a été compté pendant que le coffre était fermé s'ajoute aux vrais chiffres.
        stats = stats.isBehind(loaded) || stats.totalCloses == 0 ? loaded.merged(with: stats) : loaded
        stats.plus = plus || loaded.plus
    }

    func flush() {
        ClapetVault.save(stats)
        WidgetCenter.shared.reloadAllTimelines()
        LiveCounter.refresh(stats)
        WatchSync.shared.push(stats)
    }

    private func changed() {
        ClapetVault.save(stats)
        LiveCounter.refresh(stats)
        WatchSync.shared.push(stats)
        EveningSummary.schedule(stats)
        BreakReminder.schedule(stats)
        let snapshot = stats
        Task { @MainActor in GameCenter.shared.submit(snapshot) }
        // Les widgets suivent, sans les recharger à chaque clapet.
        let wait = 1.5 - Date().timeIntervalSince(lastWidgetReload)
        if wait <= 0 {
            lastWidgetReload = Date()
            WidgetCenter.shared.reloadAllTimelines()
        } else if !pendingReload {
            pendingReload = true
            DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
                guard let self else { return }
                self.pendingReload = false
                self.lastWidgetReload = Date()
                WidgetCenter.shared.reloadAllTimelines()
            }
        }
    }
}

/// Lit la charnière de l'iPhone Duo (iOS 27.1). Ailleurs, ne fait rien.
struct HingeReader: ViewModifier {
    let action: (Bool?, Double?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, context in
                guard let hinge = context.hinge else {
                    action(nil, nil)
                    return
                }
                let closed: Bool?
                if hinge.status == .closed {
                    closed = true
                } else if hinge.status == .fullyOpen || hinge.status == .partiallyOpen {
                    closed = false
                } else {
                    closed = nil
                }
                action(closed, hinge.angle.degrees)
            }
        } else {
            content
        }
    }
}
