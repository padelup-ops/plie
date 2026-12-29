import Foundation
import UserNotifications

// Les rappels : des notifications locales, programmées sur l'appareil, avec « Pris » et « Plus tard ».

enum Notify {
    static var enabled = true
    private static var pending: DispatchWorkItem?
    static let category = "PRISE", take = "PRIS", later = "PLUS_TARD"
    /// iOS garde 64 notifications en attente ; on en laisse quelques-unes pour le stock et le dernier message.
    private static let room = 58

    static func setup() {
        let actions = [UNNotificationAction(identifier: take, title: L("Pris"), options: []),
                       UNNotificationAction(identifier: later, title: L("Plus tard"), options: [])]
        UNUserNotificationCenter.current().setNotificationCategories([UNNotificationCategory(identifier: category, actions: actions, intentIdentifiers: [], options: [])])
    }

    static func ask(_ store: Store) {
        guard enabled else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { ok, _ in
            if ok { DispatchQueue.main.async { sync(store) } }
        }
    }

    /// Reprogramme tout, un peu plus tard : les changements arrivent souvent par rafales.
    static func sync(_ store: Store) {
        guard enabled else { return }
        pending?.cancel()
        let work = DispatchWorkItem { schedule(store) {} }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6, execute: work)
    }

    static func schedule(_ store: Store, done: @escaping () -> Void) {
        guard enabled else { done(); return }
        pending?.cancel()
        pending = nil
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { status in
            guard [.authorized, .provisional, .ephemeral].contains(status.authorizationStatus) else { DispatchQueue.main.async(execute: done); return }
            center.getDeliveredNotifications { shown in
                DispatchQueue.main.async {
                    // Une prise notée n'a plus besoin de son rappel.
                    let old = shown.map(\.request.identifier).filter { id in id.contains("|") && store.dose(id)?.status != .pending }
                    if !old.isEmpty { center.removeDeliveredNotifications(withIdentifiers: old) }
                    center.removeAllPendingNotificationRequests()
                    if store.settings.reminders { doses(store, center) }
                    stock(store, center)
                    // Le centre a tout reçu quand il répond.
                    center.getPendingNotificationRequests { _ in DispatchQueue.main.async(execute: done) }
                }
            }
        }
    }

    private static func doses(_ store: Store, _ center: UNUserNotificationCenter) {
        let list = Planner.upcoming(store.book, from: Date(), limit: room)
        for (date, d) in list {
            let content = UNMutableNotificationContent()
            if store.settings.hideNames {
                content.title = L("C’est l’heure de votre prise")
                content.body = Show.time(d.minutes)
            } else {
                content.title = d.treatment.name + (d.time.count > 1 ? " ×\(d.time.count)" : "")
                content.body = Show.time(d.minutes) + (d.time.moment == .none ? "" : ", " + d.time.moment.label)
            }
            content.sound = .default
            content.categoryIdentifier = category
            content.threadIdentifier = "prises"
            content.interruptionLevel = .active
            add(center, d.id, content, date)
        }
        // Au-delà, il faut rouvrir l'app : on prévient juste après le dernier rappel programmé.
        if list.count == room, let last = list.last {
            let content = UNMutableNotificationContent()
            content.title = L("Vos prochains rappels")
            content.body = L("Ouvrez Hélium pour programmer la suite de vos rappels.")
            content.sound = .default
            add(center, "suite", content, last.0.addingTimeInterval(60))
        }
    }

    private static func stock(_ store: Store, _ center: UNUserNotificationCenter) {
        for t in store.treatments where !t.stockWarned && (t.stock ?? .max) <= t.stockAlert {
            let content = UNMutableNotificationContent()
            content.title = store.settings.hideNames ? L("Un traitement arrive au bout de sa boîte") : L("Bientôt à court")
            if !store.settings.hideNames { content.body = LF("%@ : il en reste %d", t.name, t.stock ?? 0) }
            center.add(UNNotificationRequest(identifier: "stock-" + t.id.uuidString, content: content,
                                             trigger: UNTimeIntervalNotificationTrigger(timeInterval: 2, repeats: false)))
            store.warned(t.id)
        }
    }

    private static func add(_ center: UNUserNotificationCenter, _ id: String, _ content: UNNotificationContent, _ date: Date) {
        let parts = Day.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
        center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
    }
}

final class NotifyDelegate: NSObject, UNUserNotificationCenterDelegate {
    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void) {
        done([.banner, .sound, .list])
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler done: @escaping () -> Void) {
        let id = response.notification.request.identifier, action = response.actionIdentifier
        DispatchQueue.main.async {
            let store = Launch.store
            guard let d = store.dose(id), d.status == .pending, action == Notify.take || action == Notify.later else { done(); return }
            if action == Notify.take { store.take(d) } else { store.move(d, to: Planner.later(d, 30, now: Date())) }
            // Les rappels sont reprogrammés avant de rendre la main : l'app peut être en arrière-plan.
            Notify.schedule(store, done: done)
        }
    }
}
