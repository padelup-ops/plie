import UIKit
import UserNotifications

/// Alertes de limite (Foldly+) : une notification à 80 % puis à 100 % de la limite du jour.
enum LimitAlerts {
    static var enabled: Bool { UserDefaults.standard.bool(forKey: "alerts") }

    static func setEnabled(_ on: Bool) { UserDefaults.standard.set(on, forKey: "alerts") }

    /// Demande la permission d'afficher des notifications.
    static func requestPermission() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    /// Après un pli : prévient quand on passe 80 % puis 100 % de la limite.
    static func check(before: Int, after: Int, limit: Int, plus: Bool) {
        guard plus, enabled, limit > 0 else { return }
        let warn = Int((Double(limit) * 0.8).rounded(.up))
        if before < limit && after >= limit {
            post(id: "limit",
                 title: String(localized: "Daily limit reached"),
                 body: String(localized: "\(after) folds today. Time for a break from your phone?"))
        } else if before < warn && after >= warn {
            post(id: "warn",
                 title: String(localized: "Almost at your limit"),
                 body: String(localized: "\(after) folds today, your limit is \(limit)."))
        }
    }

    private static func post(id: String, title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(identifier: "duofolds.\(id)", content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}

/// L'automatisation « iPhone fermé » qui ne répond plus. un utilisateur (12/12) : elle s'est arrêtée un soir, Foldly n'a plus
/// compté que les plis faits app ouverte, et il ne s'en est rendu compte que des jours plus tard. Chaque appel repousse
/// une notification à un jour plus tard ; si l'automatisation se tait, elle part une fois (pas la nuit) et ouvre l'écran
/// « Comptage automatique ». Aucune demande d'autorisation ici : sans notifications permises, rien ne part.
enum AutoQuietAlert {
    static let id = "foldly.autoQuiet"

    static func schedule(after last: Date = Date()) {
        guard !Demo.seeded else { return }
        let c = UNMutableNotificationContent()
        c.title = String(localized: "Foldly may have stopped counting")
        c.body = String(localized: "No fold counted since yesterday. If you folded your iPhone since then, your “iPhone is Closed” automation is off. Tap to check it.")
        c.userInfo = ["url": "clapet://automation"]
        c.sound = nil
        let when = max(60, AutoHealth.quietAlertDate(after: last).timeIntervalSinceNow)
        let request = UNNotificationRequest(identifier: id, content: c,
                                            trigger: UNTimeIntervalNotificationTrigger(timeInterval: when, repeats: false))
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [id])
        center.add(request)
    }
}

/// Montre aussi les alertes quand l'app est à l'écran.
final class AlertPresenter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AlertPresenter()

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification,
                                withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void) {
        completionHandler([.banner, .sound, .list])
    }

    /// Une réponse à « Pourquoi tu l'ouvres ? » depuis la notification.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let action = response.actionIdentifier
        let link = (response.notification.request.content.userInfo["url"] as? String).flatMap(URL.init(string:))
        Task { @MainActor in
            if let link, action == UNNotificationDefaultActionIdentifier { UIApplication.shared.open(link) }
            WhyRule.handle(action: action)
            completionHandler()
        }
    }
}
