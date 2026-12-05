import Foundation
import Observation
import UIKit
import UserNotifications

/// Le mode concentration, vu depuis l'interface : un minuteur Pomodoro (une séance de travail, une pause, et ainsi de
/// suite, avec une pause longue à la fin du cycle), son objet 3D dans la pièce et ses statistiques.
///
/// L'état en cours (phase, heure de fin, séance du cycle) est gardé : si l'app est relancée au milieu d'une séance,
/// elle la retrouve où elle en est. Tout se passe sur le fil principal ; `AppModel` appelle `tick` chaque seconde.
@Observable
final class FocusDesk {
    static let key = "focus"
    /// L'identifiant de la notification de fin de phase : il n'y en a jamais qu'une.
    static let notificationID = "foldview.focus"

    enum Phase: String, Codable { case idle, work, rest }

    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private let shop: Shop
    @ObservationIgnored private let store = UserDefaults.standard
    @ObservationIgnored private var display: FocusDisplay?
    /// L'autorisation des notifications a-t-elle été demandée depuis le lancement ?
    @ObservationIgnored private var asked = false
    /// La notification de fin a été retirée parce que l'app est à l'écran et sonnera elle-même (voir `tick`).
    @ObservationIgnored private var silenced = false
    @ObservationIgnored private var resignObserver: NSObjectProtocol?

    /// Les séances terminées.
    @ObservationIgnored let stats = FocusStats()
    /// La phase a changé : `AppModel` y branche la lumière de la pièce et le personnage.
    @ObservationIgnored var onPhaseChange: ((Phase) -> Void)?

    // MARK: L'état en cours

    private(set) var phase: Phase
    /// La fin de la phase en cours. `nil` au repos et en pause.
    private(set) var endsAt: Date?
    /// En pause (ou en attente d'être lancée) : le temps qu'il restait.
    private(set) var pausedRemaining: TimeInterval?
    /// Le numéro de la séance en cours dans le cycle, de 1 à `rounds`.
    private(set) var round: Int
    /// La durée entière de la phase en cours, en secondes.
    private(set) var total: TimeInterval
    /// La pause en cours est-elle la pause longue de fin de cycle ?
    private(set) var longBreak: Bool

    // MARK: Les réglages (gardés d'un lancement à l'autre)

    /// La durée d'une séance, en minutes (5…90). Sans Pro : 25, quoi qu'il y ait ici.
    var workMinutes: Int { didSet { store.set(workMinutes, forKey: "focus.work") } }
    /// La durée d'une pause, en minutes (1…30). Sans Pro : 5.
    var restMinutes: Int { didSet { store.set(restMinutes, forKey: "focus.rest") } }
    /// La durée de la pause longue, en minutes (5…60). Pro seulement.
    var longRestMinutes: Int { didSet { store.set(longRestMinutes, forKey: "focus.longRest") } }
    /// Le nombre de séances d'un cycle : la pause longue vient après la dernière (2…8).
    var roundsBeforeLongBreak: Int {
        didSet {
            store.set(roundsBeforeLongBreak, forKey: "focus.rounds")
            refreshDisplay()
        }
    }
    /// Enchaîne séance et pause sans appui. Sinon, la phase suivante attend qu'on la lance.
    var autoContinue: Bool { didSet { store.set(autoContinue, forKey: "focus.autoContinue") } }

    /// Ce qui est gardé de l'état en cours.
    private struct Saved: Codable {
        var phase: Phase
        var endsAt: Date?
        var pausedRemaining: TimeInterval?
        var round: Int
        var total: TimeInterval
        var longBreak: Bool
    }

    init(stage: RoomStage, shop: Shop) {
        self.stage = stage
        self.shop = shop
        let defaults = UserDefaults.standard
        workMinutes = defaults.object(forKey: "focus.work") as? Int ?? 25
        restMinutes = defaults.object(forKey: "focus.rest") as? Int ?? 5
        longRestMinutes = defaults.object(forKey: "focus.longRest") as? Int ?? 15
        roundsBeforeLongBreak = defaults.object(forKey: "focus.rounds") as? Int ?? 4
        autoContinue = defaults.object(forKey: "focus.autoContinue") as? Bool ?? true

        // L'état retrouvé. Une phase sans heure de fin ni temps restant n'a pas de sens : retour au repos.
        var saved: Saved?
        if let data = defaults.data(forKey: "focus.state") {
            saved = try? JSONDecoder().decode(Saved.self, from: data)
        }
        if let found = saved, found.endsAt == nil, found.pausedRemaining == nil { saved = nil }
        if let found = saved, found.phase == .idle { saved = nil }
        let restored: Saved? = saved
        phase = restored?.phase ?? .idle
        endsAt = restored?.endsAt
        pausedRemaining = restored?.pausedRemaining
        round = max(1, restored?.round ?? 1)
        total = max(60, restored?.total ?? 25 * 60)
        longBreak = restored?.longBreak ?? false
        // Une séance était en cours : l'objet revient dans la pièce. Si elle a fini entre-temps, le premier `tick`
        // passera à la suite.
        refreshDisplay()
        resignObserver = NotificationCenter.default.addObserver(forName: UIApplication.willResignActiveNotification, object: nil,
                                                                queue: .main) { [weak self] _ in
            self?.leaveFront()
        }
    }

    deinit {
        if let resignObserver { NotificationCenter.default.removeObserver(resignObserver) }
    }

    // MARK: Les durées qui s'appliquent

    private var pro: Bool { shop.allows(.pro) }

    /// La durée d'une séance, en secondes : celle réglée avec Pro, 25 minutes sinon.
    var workLength: TimeInterval {
        let minutes: Int = pro ? min(90, max(5, workMinutes)) : 25
        return TimeInterval(minutes * 60)
    }

    /// La durée d'une pause, en secondes : celle réglée avec Pro, 5 minutes sinon.
    var restLength: TimeInterval {
        let minutes: Int = pro ? min(30, max(1, restMinutes)) : 5
        return TimeInterval(minutes * 60)
    }

    var longRestLength: TimeInterval {
        let minutes: Int = min(60, max(5, longRestMinutes))
        return TimeInterval(minutes * 60)
    }

    /// Le nombre de séances du cycle : celui réglé avec Pro, 4 sinon.
    var rounds: Int { pro ? min(8, max(2, roundsBeforeLongBreak)) : 4 }

    // MARK: Où l'on en est

    /// Le temps qu'il reste dans la phase en cours ; au repos, la durée de la prochaine séance.
    var remaining: TimeInterval { timeLeft(at: Date()) }

    /// Le même, à un instant donné (pour un affichage qui se rafraîchit chaque seconde).
    func timeLeft(at now: Date) -> TimeInterval {
        if phase == .idle { return workLength }
        if let pausedRemaining { return max(0, pausedRemaining) }
        guard let endsAt else { return 0 }
        return max(0, endsAt.timeIntervalSince(now))
    }

    /// Le minuteur est-il arrêté au milieu d'une phase (ou juste avant) ?
    var isPaused: Bool { phase != .idle && pausedRemaining != nil }

    /// La phase est prête mais pas lancée : elle attend un appui (enchaînement automatique coupé, ou retour après une
    /// longue absence).
    var isWaiting: Bool {
        guard phase != .idle, let left = pausedRemaining else { return false }
        return left >= total - 0.5
    }

    // MARK: Les commandes

    /// Démarre une séance ; ou relance la phase en pause ou en attente.
    func start() {
        guard phase == .idle else {
            resume()
            return
        }
        askPermission()
        round = 1
        enter(.work)
        run(from: Date())
        sync()
        onPhaseChange?(phase)
    }

    func pause() {
        guard phase != .idle, pausedRemaining == nil, let end = endsAt else { return }
        pausedRemaining = max(0, end.timeIntervalSinceNow)
        endsAt = nil
        sync()
    }

    func resume() {
        guard phase != .idle, let left = pausedRemaining else { return }
        endsAt = Date().addingTimeInterval(left)
        pausedRemaining = nil
        sync()
    }

    /// Passe tout de suite à la phase suivante.
    func skip() {
        guard phase != .idle else { return }
        let now = Date()
        finish(at: now, now: now, skipped: true)
    }

    /// Arrête tout : retour au repos, le cycle repart de la première séance.
    func stop() {
        guard phase != .idle else { return }
        if phase == .work { recordPartial(Date()) }
        round = 1
        enter(.idle)
        endsAt = nil
        pausedRemaining = nil
        sync()
        onPhaseChange?(phase)
    }

    /// Appelé chaque seconde par `AppModel` : la phase en cours est-elle finie ?
    func tick(_ now: Date) {
        guard phase != .idle, pausedRemaining == nil, let end = endsAt else { return }
        guard now >= end else {
            // À l'écran, c'est le pupitre qui sonne : à deux secondes de la fin, la notification est retirée, pour ne
            // pas entendre deux sonneries (si l'app quitte l'écran d'ici là, `leaveFront` la remet).
            if !silenced, end.timeIntervalSince(now) < 2.5, UIApplication.shared.applicationState == .active {
                silenced = true
                UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [FocusDesk.notificationID])
            }
            return
        }
        finish(at: end, now: now, skipped: false)
    }

    /// L'app quitte l'écran : si la notification de fin avait été retirée, elle est reprogrammée.
    private func leaveFront() {
        guard silenced else { return }
        scheduleNotification()
    }

    // MARK: Les phases

    /// La phase en cours se termine : d'elle-même à `end` (on s'en aperçoit à `now`, parfois bien plus tard si l'app
    /// dormait), ou parce que l'utilisateur la passe. Compte la séance, sonne, puis prépare la suite.
    private func finish(at end: Date, now: Date, skipped: Bool) {
        let ended: Phase = phase
        guard ended != .idle else { return }
        let late: TimeInterval = max(0, now.timeIntervalSince(end))
        if ended == .work {
            if skipped {
                recordPartial(now)
            } else {
                let minutes: Int = max(1, Int((total / 60).rounded()))
                stats.record(minutes: minutes, at: end)
            }
        }
        // Le son, seulement si l'on est là pour l'entendre : après une absence, la notification a déjà sonné.
        if late < 2 { SoundBox.shared.play(ended == .work ? "chime" : "kalimba") }

        if ended == .work {
            enter(.rest)
            if skipped {
                run(from: now)
            } else if late >= total {
                // L'app dormait et la pause est passée elle aussi : la séance suivante attend qu'on la lance.
                advanceRound()
                enter(.work)
                hold()
            } else if autoContinue {
                // La pause a commencé à la fin de la séance, même si l'on ne s'en aperçoit que maintenant.
                run(from: end)
            } else {
                hold()
            }
        } else {
            advanceRound()
            enter(.work)
            // Une séance ne démarre toute seule que si l'on est là : pas de travail compté pendant une absence.
            if skipped || (autoContinue && late < 30) {
                run(from: now)
            } else {
                hold()
            }
        }
        sync()
        onPhaseChange?(phase)
    }

    /// Entre dans une phase : sa durée, et si c'est la pause longue.
    private func enter(_ new: Phase) {
        switch new {
        case .idle, .work:
            longBreak = false
            total = workLength
        case .rest:
            let long: Bool = pro && round >= rounds
            longBreak = long
            total = long ? longRestLength : restLength
        }
        phase = new
    }

    /// Lance la phase en cours, commencée à `start`.
    private func run(from start: Date) {
        endsAt = start.addingTimeInterval(total)
        pausedRemaining = nil
    }

    /// La phase en cours attend, entière, qu'on la lance.
    private func hold() {
        endsAt = nil
        pausedRemaining = total
    }

    private func advanceRound() {
        round = round >= rounds ? 1 : round + 1
    }

    /// Une séance interrompue ne compte que pour les minutes réellement faites, et seulement au-delà de cinq.
    private func recordPartial(_ now: Date) {
        let done: TimeInterval = total - timeLeft(at: now)
        guard done > 5 * 60 else { return }
        stats.record(minutes: Int(done / 60), at: now, completed: done >= total - 1)
    }

    // MARK: Garder, afficher, prévenir

    /// Après chaque changement : l'état est gardé, l'objet 3D mis à jour, la notification reprogrammée.
    private func sync() {
        save()
        refreshDisplay()
        scheduleNotification()
    }

    private func save() {
        guard phase != .idle else {
            store.removeObject(forKey: "focus.state")
            return
        }
        let state = Saved(phase: phase, endsAt: endsAt, pausedRemaining: pausedRemaining, round: round, total: total, longBreak: longBreak)
        if let data = try? JSONEncoder().encode(state) { store.set(data, forKey: "focus.state") }
    }

    /// Pose l'objet dans la pièce tant qu'une phase est en cours, et lui donne l'état du moment.
    private func refreshDisplay() {
        guard phase != .idle else {
            if display != nil {
                display = nil
                stage.set(nil, key: FocusDesk.key)
            }
            return
        }
        let shownPhase: Phase = phase
        let shownEnd: Date? = endsAt
        let shownFrozen: TimeInterval? = pausedRemaining
        let shownTotal: TimeInterval = total
        let cycle: Int = rounds
        let shownRound: Int = min(round, cycle)
        if let current = display {
            // Déjà dans la pièce : on ne le touche plus que sur le fil du rendu.
            stage.rig.perform {
                current.phase = shownPhase
                current.endsAt = shownEnd
                current.frozenRemaining = shownFrozen
                current.total = shownTotal
                current.round = shownRound
                current.rounds = cycle
            }
        } else {
            let new = FocusDisplay()
            new.phase = shownPhase
            new.endsAt = shownEnd
            new.frozenRemaining = shownFrozen
            new.total = shownTotal
            new.round = shownRound
            new.rounds = cycle
            display = new
            stage.set(new, key: FocusDesk.key)
        }
    }

    /// Demande le droit d'envoyer des notifications, au premier démarrage (le système ne pose la question qu'une fois).
    private func askPermission() {
        guard !asked else { return }
        asked = true
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            guard granted else { return }
            // La séance a démarré avant la réponse : sa notification n'a pas pu être programmée.
            DispatchQueue.main.async { self?.scheduleNotification() }
        }
    }

    /// Une notification pour la fin de la phase en cours, pour que ça sonne même si l'app est à l'arrière-plan.
    /// Toujours le même identifiant : la nouvelle remplace l'ancienne. En pause ou au repos, elle est retirée.
    private func scheduleNotification() {
        silenced = false
        let center = UNUserNotificationCenter.current()
        // Celle qui a déjà sonné n'a plus à traîner dans le centre de notifications.
        center.removeDeliveredNotifications(withIdentifiers: [FocusDesk.notificationID])
        var left: TimeInterval = 0
        if phase != .idle, pausedRemaining == nil, let end = endsAt { left = end.timeIntervalSinceNow }
        guard left > 1 else {
            center.removePendingNotificationRequests(withIdentifiers: [FocusDesk.notificationID])
            return
        }
        let content = UNMutableNotificationContent()
        if phase == .work {
            content.title = T("Séance terminée", "Session complete")
            content.body = T("C'est l'heure de la pause.", "Time for a break.")
            content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: "chime.wav"))
        } else {
            content.title = T("La pause est finie", "Break is over")
            content.body = T("On s'y remet ?", "Ready to focus again?")
            content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: "kalimba.wav"))
        }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: left, repeats: false)
        let request = UNNotificationRequest(identifier: FocusDesk.notificationID, content: content, trigger: trigger)
        center.add(request, withCompletionHandler: nil)
    }

    // MARK: Les captures

    #if DEBUG
    /// Pour les captures : impose une phase en cours, sans notification ni rien de gardé. `.idle` : retire l'objet.
    func force(_ phase: Phase, remaining: TimeInterval, round: Int = 2) {
        self.round = max(1, min(rounds, round))
        enter(phase)
        if phase == .idle {
            endsAt = nil
        } else {
            endsAt = Date().addingTimeInterval(max(1, min(total, remaining)))
        }
        pausedRemaining = nil
        refreshDisplay()
        onPhaseChange?(phase)
    }
    #endif
}
