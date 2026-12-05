import Foundation
import Observation
import SwiftUI
import UIKit
import UserNotifications

/// Ce qui sonne.
enum Ringing {
    case timer, alarm
}

/// Ce que l'app fait d'une notification du minuteur ou de l'alarme quand elle est à l'écran : rien à afficher, c'est
/// `TimerDesk.tick` qui fait sonner (sinon on entendrait deux sonneries). Si l'utilisateur ouvre l'app en touchant la
/// notification, on le signale : il a vu, inutile de resonner.
final class RingNotifications: NSObject, UNUserNotificationCenterDelegate {
    /// L'identifiant de la notification touchée. Appelé sur le fil principal.
    var onOpened: ((String) -> Void)?

    private static func isOurs(_ id: String) -> Bool {
        id == TimerDesk.timerNotification || id == TimerDesk.alarmNotification || id == TimerDesk.snoozeNotification
            || id == FocusDesk.notificationID
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        // Rien à l'écran, pas de son : comme si l'app n'avait pas de délégué. (Cela vaut aussi pour les notifications
        // des autres modules, qui sonnent eux-mêmes quand l'app est ouverte.)
        completionHandler([])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let id: String = response.notification.request.identifier
        if RingNotifications.isOurs(id) {
            DispatchQueue.main.async { [weak self] in self?.onOpened?(id) }
        }
        completionHandler()
    }
}

/// Le minuteur et l'alarme, vus depuis l'interface. Tout vit sur le fil principal.
///
/// App à l'écran, c'est `tick` (appelé chaque seconde par `AppModel`) qui fait sonner, par `SoundBox`, jusqu'à ce qu'on
/// arrête. App fermée ou en veille, c'est une notification locale, programmée à l'avance, qui sonne à sa place.
/// Le compte à rebours 3D (`CountdownDisplay`) et l'effet de fin (`Celebration`) sont posés dans la pièce d'ici.
@Observable
final class TimerDesk {
    static let countdownKey = "countdown"
    static let celebrationKey = "celebration"
    static let timerNotification = "foldview.timer"
    static let alarmNotification = "foldview.alarm"
    /// La répétition de l'alarme a sa propre notification : celle de tous les jours reste programmée derrière.
    static let snoozeNotification = "foldview.alarm.snooze"

    /// « Répéter » : l'alarme resonne dans neuf minutes.
    static let snoozeDelay: TimeInterval = 9 * 60
    /// Sans personne pour l'arrêter, un minuteur sonne une minute et une alarme trois.
    static let timerRingTime: TimeInterval = 60
    static let alarmRingTime: TimeInterval = 180
    /// Le compte à rebours reste posé quelques secondes après la fin.
    static let lingerTime: TimeInterval = 4

    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private let shop: Shop
    @ObservationIgnored private let store = UserDefaults.standard
    @ObservationIgnored private let gate = RingNotifications()
    @ObservationIgnored private var display: CountdownDisplay?
    @ObservationIgnored private var ringStops: Date?
    @ObservationIgnored private var ringSound = ""
    @ObservationIgnored private var hideCountdownAt: Date?
    @ObservationIgnored private var celebrationUntil: Date?
    @ObservationIgnored private var holdAlarm = false
    @ObservationIgnored private var previewing: String?
    @ObservationIgnored private var previewCount = 0

    // MARK: Minuteur

    /// La durée choisie, en secondes.
    var duration: TimeInterval { didSet { store.set(duration, forKey: "timer.duration") } }
    /// En marche : l'instant de la fin. Gardé : le minuteur survit à un relancement de l'app.
    private(set) var endsAt: Date?
    /// En pause : ce qu'il restait.
    private(set) var pausedRemaining: TimeInterval?
    /// La durée complète du minuteur en cours (pour la barre du compte à rebours).
    private(set) var total: TimeInterval
    /// Le compte à rebours est-il posé dans la pièce ? (On peut alors le déplacer.)
    private(set) var countdownShown = false
    /// L'utilisateur a refusé les notifications : rien ne sonnera si l'app n'est pas à l'écran.
    private(set) var notificationsDenied = false

    var isRunning: Bool { endsAt != nil }
    var isPaused: Bool { pausedRemaining != nil }
    var remaining: TimeInterval { remaining(at: Date()) }

    /// Le temps restant à cet instant : celui du minuteur en marche ou en pause, sinon la durée choisie.
    func remaining(at now: Date) -> TimeInterval {
        if let endsAt { return max(0, endsAt.timeIntervalSince(now)) }
        if let pausedRemaining { return pausedRemaining }
        return ringing == .timer ? 0 : duration
    }

    // MARK: Alarme

    var alarmEnabled: Bool {
        didSet {
            guard oldValue != alarmEnabled else { return }
            // L'alarme fait partie de « Pro » : sans le droit, l'interrupteur revient et la page d'achat s'ouvre.
            if alarmEnabled, !shop.require(.pro) { alarmEnabled = false }
            store.set(alarmEnabled, forKey: "alarm.enabled")
            rearm()
        }
    }
    /// De 0 à 23.
    var alarmHour: Int {
        didSet {
            guard oldValue != alarmHour else { return }
            store.set(alarmHour, forKey: "alarm.hour")
            alarmChanged()
        }
    }
    var alarmMinute: Int {
        didSet {
            guard oldValue != alarmMinute else { return }
            store.set(alarmMinute, forKey: "alarm.minute")
            alarmChanged()
        }
    }
    /// Tous les jours. Sinon elle sonne une fois, puis se coupe.
    var alarmRepeats: Bool {
        didSet {
            guard oldValue != alarmRepeats else { return }
            store.set(alarmRepeats, forKey: "alarm.repeats")
            alarmChanged()
        }
    }
    /// La prochaine sonnerie ordinaire (`nil` : alarme coupée, ou alarme d'un jour qui vient de sonner).
    private var alarmDue: Date?
    /// La sonnerie remise à plus tard par « Répéter ».
    private var snoozeUntil: Date?
    /// `.timer` ou `.alarm` tant que ça sonne.
    private(set) var ringing: Ringing?

    /// La prochaine sonnerie de l'alarme. `nil` : l'alarme est coupée.
    var nextAlarmDate: Date? {
        guard alarmEnabled else { return nil }
        if let snoozeUntil {
            if let alarmDue, alarmDue < snoozeUntil { return alarmDue }
            return snoozeUntil
        }
        return alarmDue
    }

    /// L'heure de l'alarme sous forme de date (aujourd'hui, à cette heure-là) : pour un `DatePicker`.
    var alarmTime: Date {
        get { Calendar.current.date(bySettingHour: alarmHour, minute: alarmMinute, second: 0, of: Date()) ?? Date() }
        set {
            let parts = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            let hour: Int = parts.hour ?? alarmHour
            let minute: Int = parts.minute ?? alarmMinute
            guard hour != alarmHour || minute != alarmMinute else { return }
            // Heure et minute changent ensemble : une seule reprogrammation.
            holdAlarm = true
            alarmHour = hour
            alarmMinute = minute
            holdAlarm = false
            rearm()
        }
    }

    // MARK: Réglages

    /// La sonnerie (un identifiant de `SoundBox.alarms`).
    var soundID: String {
        didSet {
            guard oldValue != soundID else { return }
            store.set(soundID, forKey: "timer.sound")
            // Les notifications déjà programmées portent l'ancien son.
            if endsAt != nil { scheduleTimer() }
            if alarmEnabled, alarmDue != nil { scheduleAlarm() }
            if let snoozeUntil { scheduleSnooze(snoozeUntil) }
        }
    }
    /// L'effet de fin (un identifiant de `Catalog.effects`).
    var effectID: String { didSet { store.set(effectID, forKey: "timer.effect") } }

    // MARK: Pour les autres modules

    /// Ça se met à sonner (mode nuit : réveil ; mode concentration).
    @ObservationIgnored var onRing: ((Ringing) -> Void)?
    /// La sonnerie s'arrête (arrêtée, répétée ou éteinte d'elle-même).
    @ObservationIgnored var onStop: (() -> Void)?

    init(stage: RoomStage, shop: Shop) {
        self.stage = stage
        self.shop = shop
        let saved = UserDefaults.standard

        // D'abord tout ce qui n'a pas de valeur par défaut ; les optionnels (`endsAt`, `alarmDue`…) viennent après,
        // une fois l'objet entièrement construit.
        duration = max(1, saved.object(forKey: "timer.duration") as? Double ?? 300)
        total = max(1, saved.object(forKey: "timer.total") as? Double ?? 300)
        alarmEnabled = saved.bool(forKey: "alarm.enabled")
        alarmHour = saved.object(forKey: "alarm.hour") as? Int ?? 7
        alarmMinute = saved.object(forKey: "alarm.minute") as? Int ?? 0
        alarmRepeats = saved.object(forKey: "alarm.repeats") as? Bool ?? true
        let wanted: String = saved.string(forKey: "timer.sound") ?? ""
        let known: Bool = SoundBox.alarms.contains { $0.id == wanted }
        soundID = known ? wanted : (SoundBox.alarms.first?.id ?? "")
        effectID = saved.string(forKey: "timer.effect") ?? Catalog.baseEffects.first?.id ?? "confetti"

        // Le minuteur en cours au dernier arrêt de l'app.
        let now = Date()
        var end: Date? = (saved.object(forKey: "timer.endsAt") as? Double).map { Date(timeIntervalSince1970: $0) }
        // Fini depuis longtemps, app fermée : la notification a sonné, il n'y a plus rien à montrer.
        if let passed = end, now.timeIntervalSince(passed) > TimerDesk.timerRingTime { end = nil }
        let paused: Double? = saved.object(forKey: "timer.paused") as? Double
        endsAt = end
        pausedRemaining = end == nil ? paused : nil
        alarmDue = (saved.object(forKey: "alarm.due") as? Double).map { Date(timeIntervalSince1970: $0) }
        snoozeUntil = (saved.object(forKey: "alarm.snooze") as? Double).map { Date(timeIntervalSince1970: $0) }

        gate.onOpened = { [weak self] id in self?.opened(id) }
        UNUserNotificationCenter.current().delegate = gate

        if endsAt != nil || pausedRemaining != nil { syncCountdown() }
        if endsAt == nil { saveTimer() }
        // Une alarme en marche sans prochaine sonnerie : celle de tous les jours est recalculée ; celle d'un jour avait
        // déjà sonné quand l'app s'est fermée, elle se coupe. (Les sonneries manquées pendant que l'app était fermée
        // sont réglées au premier `tick`.)
        if alarmEnabled, alarmDue == nil, snoozeUntil == nil {
            if alarmRepeats {
                rearm()
            } else {
                alarmEnabled = false
                store.set(false, forKey: "alarm.enabled")
            }
        }
    }

    // MARK: Minuteur : les commandes

    /// Lance le minuteur pour `duration`, si l'utilisateur a « Pro » (sinon, la page d'achat s'ouvre).
    func start() {
        guard shop.require(.pro) else { return }
        if ringing == .timer { endRing(snoozed: false) }
        let length: TimeInterval = max(1, duration)
        let end = Date().addingTimeInterval(length)
        total = length
        pausedRemaining = nil
        endsAt = end
        hideCountdownAt = nil
        saveTimer()
        syncCountdown()
        scheduleTimer()
        wake(at: end)
    }

    func pause() {
        guard let end = endsAt else { return }
        pausedRemaining = max(0, end.timeIntervalSinceNow)
        endsAt = nil
        saveTimer()
        syncCountdown()
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [TimerDesk.timerNotification])
    }

    func resume() {
        guard let left = pausedRemaining else { return }
        let end = Date().addingTimeInterval(max(0, left))
        pausedRemaining = nil
        endsAt = end
        saveTimer()
        syncCountdown()
        scheduleTimer()
        wake(at: end)
    }

    func cancel() {
        if ringing == .timer { endRing(snoozed: false) }
        endsAt = nil
        pausedRemaining = nil
        saveTimer()
        hideCountdown()
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [TimerDesk.timerNotification])
        center.removeDeliveredNotifications(withIdentifiers: [TimerDesk.timerNotification])
    }

    /// Pour les captures : pose un compte à rebours figé, sans rien vérifier ni enregistrer.
    func force(remaining: TimeInterval, of whole: TimeInterval) {
        endsAt = nil
        pausedRemaining = max(0, remaining)
        total = max(1, whole, remaining)
        syncCountdown()
    }

    // MARK: Sonner

    /// Arrête la sonnerie en cours.
    func stopRinging() {
        endRing(snoozed: false)
    }

    /// Alarme : se tait et resonne dans neuf minutes.
    func snooze() {
        guard ringing == .alarm else { return }
        let until = Date().addingTimeInterval(TimerDesk.snoozeDelay)
        endRing(snoozed: true)
        snoozeUntil = until
        saveAlarm()
        scheduleSnooze(until)
    }

    /// Le battement de l'app, une fois par seconde : déclenche les sonneries à l'heure, les arrête au bout d'un
    /// moment si personne ne le fait, range le compte à rebours et l'effet de fin.
    func tick(_ now: Date) {
        // Le minuteur arrive au bout.
        if let end = endsAt, now >= end {
            endsAt = nil
            saveTimer()
            if now.timeIntervalSince(end) < TimerDesk.timerRingTime {
                ring(.timer, now: now)
                syncCountdown()
                celebrate(now: now)
            } else {
                // L'app dormait : la notification a sonné à sa place, il y a longtemps.
                hideCountdown()
            }
        }

        // L'alarme : la sonnerie ordinaire, ou celle remise par « Répéter ».
        if alarmEnabled {
            var due: Date?
            if let snooze = snoozeUntil, now >= snooze {
                due = snooze
                snoozeUntil = nil
            }
            if let regular = alarmDue, now >= regular {
                if let other = due { due = max(other, regular) } else { due = regular }
                alarmDue = alarmRepeats ? nextMatch(after: now) : nil
            }
            if let due {
                saveAlarm()
                if now.timeIntervalSince(due) < TimerDesk.alarmRingTime {
                    ring(.alarm, now: now)
                } else if alarmDue == nil, snoozeUntil == nil {
                    // Une alarme d'un jour qui a sonné pendant que l'app dormait : elle a fait son travail.
                    alarmEnabled = false
                }
            }
        }

        if let stop = ringStops, now >= stop { endRing(snoozed: false) }
        if let hide = hideCountdownAt, now >= hide { hideCountdown() }
        if let until = celebrationUntil, now >= until {
            celebrationUntil = nil
            stage.set(nil, key: TimerDesk.celebrationKey)
        }
    }

    private func ring(_ kind: Ringing, now: Date) {
        if ringing != nil { endRing(snoozed: false) }
        stopPreview()
        ringing = kind
        ringStops = now.addingTimeInterval(kind == .timer ? TimerDesk.timerRingTime : TimerDesk.alarmRingTime)
        ringSound = soundID
        if !ringSound.isEmpty { SoundBox.shared.play(ringSound, loops: -1) }
        onRing?(kind)
    }

    private func endRing(snoozed: Bool) {
        guard let kind = ringing else { return }
        ringing = nil
        ringStops = nil
        if !ringSound.isEmpty { SoundBox.shared.stop(ringSound) }
        // La notification qui a sonné en même temps n'a plus rien à dire.
        UNUserNotificationCenter.current().removeDeliveredNotifications(
            withIdentifiers: [TimerDesk.timerNotification, TimerDesk.alarmNotification, TimerDesk.snoozeNotification])
        switch kind {
        case .timer:
            // Le compte à rebours reste un instant sur « 00:00 », puis s'en va.
            hideCountdownAt = Date().addingTimeInterval(TimerDesk.lingerTime)
            syncCountdown()
        case .alarm:
            // Une alarme d'un jour, une fois arrêtée pour de bon, se coupe.
            if !snoozed, alarmEnabled, alarmDue == nil, snoozeUntil == nil { alarmEnabled = false }
        }
        onStop?()
    }

    /// L'utilisateur a ouvert l'app en touchant la notification : il a vu, on ne resonne pas.
    private func opened(_ id: String) {
        let now = Date()
        if id == TimerDesk.timerNotification {
            if ringing == .timer {
                endRing(snoozed: false)
            } else if let end = endsAt, now >= end {
                endsAt = nil
                saveTimer()
                hideCountdown()
            }
            return
        }
        if ringing == .alarm {
            endRing(snoozed: false)
            return
        }
        guard alarmEnabled else { return }
        var passed = false
        if let snooze = snoozeUntil, now >= snooze {
            snoozeUntil = nil
            passed = true
        }
        if let regular = alarmDue, now >= regular {
            alarmDue = alarmRepeats ? nextMatch(after: now) : nil
            passed = true
        }
        guard passed else { return }
        saveAlarm()
        if alarmDue == nil, snoozeUntil == nil { alarmEnabled = false }
    }

    // MARK: Écouter une sonnerie, voir un effet

    /// Fait entendre une sonnerie deux secondes (dans la liste des sons).
    func preview(sound id: String) {
        guard ringing == nil, !id.isEmpty else { return }
        stopPreview()
        previewing = id
        previewCount += 1
        let mine: Int = previewCount
        SoundBox.shared.play(id)
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            guard let self, self.previewCount == mine, self.previewing == id else { return }
            self.previewing = nil
            SoundBox.shared.stop(id, fade: 0.25)
        }
    }

    private func stopPreview() {
        guard let id = previewing else { return }
        previewing = nil
        previewCount += 1
        SoundBox.shared.stop(id)
    }

    /// Montre l'effet de fin choisi dans la pièce, sans attendre la fin d'un minuteur.
    func previewEffect() {
        celebrate(now: Date())
    }

    private func celebrate(now: Date) {
        stage.set(Celebration(effectID: effectID), key: TimerDesk.celebrationKey)
        celebrationUntil = now.addingTimeInterval(Celebration.duration + 0.5)
    }

    // MARK: Le compte à rebours dans la pièce

    /// Met le compte à rebours de la pièce d'accord avec le minuteur ; le pose s'il n'y est pas.
    private func syncCountdown() {
        let end: Date? = endsAt
        let frozen: TimeInterval? = end == nil ? (pausedRemaining ?? 0) : nil
        let length: TimeInterval = total
        let loud: Bool = ringing == .timer
        if let display {
            stage.change(display) { shown in
                shown.endsAt = end
                shown.frozenRemaining = frozen
                shown.total = length
                shown.ringing = loud
            }
            return
        }
        let new = CountdownDisplay()
        new.endsAt = end
        new.frozenRemaining = frozen
        new.total = length
        new.ringing = loud
        display = new
        stage.set(new, key: TimerDesk.countdownKey)
        countdownShown = true
    }

    private func hideCountdown() {
        hideCountdownAt = nil
        guard display != nil else { return }
        display = nil
        stage.set(nil, key: TimerDesk.countdownKey)
        countdownShown = false
    }

    /// Un `tick` de plus, pile à cet instant : la sonnerie part à l'heure, sans attendre le prochain battement.
    private func wake(at date: Date) {
        let wait: TimeInterval = max(0, date.timeIntervalSinceNow) + 0.02
        DispatchQueue.main.asyncAfter(deadline: .now() + wait) { [weak self] in
            // App en veille : c'est la notification qui sonne, pas nous.
            guard UIApplication.shared.applicationState == .active else { return }
            self?.tick(Date())
        }
    }

    // MARK: L'alarme : la prochaine sonnerie

    private func alarmChanged() {
        if !holdAlarm { rearm() }
    }

    /// L'alarme a changé : on oublie la répétition en cours, on recalcule la prochaine sonnerie et on reprogramme
    /// la notification.
    private func rearm() {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: [TimerDesk.alarmNotification, TimerDesk.snoozeNotification])
        snoozeUntil = nil
        if alarmEnabled {
            alarmDue = nextMatch(after: Date())
            scheduleAlarm()
        } else {
            alarmDue = nil
            if ringing == .alarm { endRing(snoozed: false) }
        }
        saveAlarm()
    }

    /// La prochaine fois qu'il sera l'heure de l'alarme, après cet instant.
    private func nextMatch(after date: Date) -> Date? {
        var at = DateComponents()
        at.hour = alarmHour
        at.minute = alarmMinute
        at.second = 0
        return Calendar.current.nextDate(after: date, matching: at, matchingPolicy: .nextTime)
    }

    // MARK: Garder

    private func saveTimer() {
        if let endsAt {
            store.set(endsAt.timeIntervalSince1970, forKey: "timer.endsAt")
        } else {
            store.removeObject(forKey: "timer.endsAt")
        }
        if let pausedRemaining {
            store.set(pausedRemaining, forKey: "timer.paused")
        } else {
            store.removeObject(forKey: "timer.paused")
        }
        store.set(total, forKey: "timer.total")
    }

    private func saveAlarm() {
        if let alarmDue {
            store.set(alarmDue.timeIntervalSince1970, forKey: "alarm.due")
        } else {
            store.removeObject(forKey: "alarm.due")
        }
        if let snoozeUntil {
            store.set(snoozeUntil.timeIntervalSince1970, forKey: "alarm.snooze")
        } else {
            store.removeObject(forKey: "alarm.snooze")
        }
    }

    // MARK: Les notifications locales

    /// Demande le droit d'envoyer des notifications (la question n'est posée qu'une fois par iOS), puis programme.
    private func whenAllowed(_ schedule: @escaping () -> Void) {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            DispatchQueue.main.async {
                guard let self else { return }
                if self.notificationsDenied == granted { self.notificationsDenied = !granted }
                if granted { schedule() }
            }
        }
    }

    private func notice(title: String, body: String) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if soundID.isEmpty {
            content.sound = UNNotificationSound.default
        } else {
            content.sound = UNNotificationSound(named: UNNotificationSoundName(rawValue: soundID + ".wav"))
        }
        return content
    }

    /// La notification de fin du minuteur : remplacée à chaque départ, retirée à la pause et à l'annulation.
    private func scheduleTimer() {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [TimerDesk.timerNotification])
        guard let end = endsAt else { return }
        whenAllowed { [weak self] in
            // Entre la question et la réponse, le minuteur a pu être arrêté ou relancé.
            guard let self, self.endsAt == end else { return }
            let wait: TimeInterval = end.timeIntervalSinceNow
            guard wait > 1 else { return }
            let content = self.notice(title: T("Minuteur terminé", "Timer done"), body: T("Le temps est écoulé.", "Time is up."))
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)
            let request = UNNotificationRequest(identifier: TimerDesk.timerNotification, content: content, trigger: trigger)
            center.add(request, withCompletionHandler: nil)
        }
    }

    /// La notification de l'alarme : à l'heure dite, tous les jours ou une fois.
    private func scheduleAlarm() {
        let hour: Int = alarmHour
        let minute: Int = alarmMinute
        let repeats: Bool = alarmRepeats
        whenAllowed { [weak self] in
            guard let self, self.alarmEnabled, self.alarmDue != nil else { return }
            guard self.alarmHour == hour, self.alarmMinute == minute, self.alarmRepeats == repeats else { return }
            var at = DateComponents()
            at.hour = hour
            at.minute = minute
            let content = self.notice(title: T("Alarme", "Alarm"), body: String(format: "%02d:%02d", hour, minute))
            let trigger = UNCalendarNotificationTrigger(dateMatching: at, repeats: repeats)
            let request = UNNotificationRequest(identifier: TimerDesk.alarmNotification, content: content, trigger: trigger)
            UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
        }
    }

    private func scheduleSnooze(_ until: Date) {
        whenAllowed { [weak self] in
            guard let self, self.snoozeUntil == until else { return }
            let wait: TimeInterval = until.timeIntervalSinceNow
            guard wait > 1 else { return }
            let content = self.notice(title: T("Alarme", "Alarm"), body: T("C'est l'heure, cette fois.", "It's time, for real now."))
            let trigger = UNTimeIntervalNotificationTrigger(timeInterval: wait, repeats: false)
            let request = UNNotificationRequest(identifier: TimerDesk.snoozeNotification, content: content, trigger: trigger)
            UNUserNotificationCenter.current().add(request, withCompletionHandler: nil)
        }
    }
}
