import Foundation
import Observation
import OSLog
import QuittanceData
import QuittanceEngine
import UserNotifications

/// Ce que les rappels demandent au centre de notifications d'iOS. Les essais le remplacent.
protocol NotificationCenterClient: Sendable {
    func authorize() async -> Bool
    func isRefused() async -> Bool
    func pendingIDs() async -> [String]
    func remove(_ ids: [String])
    func add(_ request: UNNotificationRequest) async throws
}

struct SystemNotifications: NotificationCenterClient {
    private var center: UNUserNotificationCenter { .current() }
    func authorize() async -> Bool { (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false }
    func isRefused() async -> Bool { await center.notificationSettings().authorizationStatus == .denied }
    func pendingIDs() async -> [String] { await center.pendingNotificationRequests().map(\.identifier) }
    func remove(_ ids: [String]) { center.removePendingNotificationRequests(withIdentifiers: ids) }
    func add(_ request: UNNotificationRequest) async throws { try await center.add(request) }
}

/// Les rappels du loyer : des notifications programmées sur l'iPhone, sans serveur.
@MainActor @Observable
final class Reminders: NSObject {
    /// iOS garde 64 notifications programmées au plus, les plus proches d'abord.
    static let limit = 60

    private(set) var isOn: Bool
    /// L'heure du rappel, en minutes depuis minuit.
    private(set) var minutes: Int
    /// Vrai si les notifications de Quittance sont coupées dans les réglages d'iOS.
    private(set) var isRefused = false
    /// Vrai si iOS n'a pas voulu enregistrer un rappel, alors qu'il est autorisé.
    private(set) var isBlocked = false
    /// Le rappel qu'on vient de toucher, tant que l'app ne s'est pas ouverte sur son mois.
    var opened: String?

    private static let log = Logger(subsystem: "com.padelup.quittance", category: "rappels")
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let center: NotificationCenterClient

    init(defaults: UserDefaults = .standard, center: NotificationCenterClient = SystemNotifications()) {
        self.defaults = defaults
        self.center = center
        isOn = defaults.bool(forKey: "rappels")
        minutes = defaults.object(forKey: "rappels.heure") as? Int ?? 9 * 60
    }

    /// Allume ou éteint les rappels. iOS demande l'autorisation la première fois.
    func turn(_ on: Bool) async {
        let granted = on ? await center.authorize() : false
        isRefused = on && !granted
        isOn = granted
        defaults.set(isOn, forKey: "rappels")
    }

    /// Relit l'autorisation : elle se change aussi dans les réglages d'iOS.
    func check() async {
        if isOn || isRefused { isRefused = await center.isRefused() }
    }

    var time: Date {
        get { Calendar.current.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: .now) ?? .now }
        set {
            let parts = Calendar.current.dateComponents([.hour, .minute], from: newValue)
            minutes = (parts.hour ?? 9) * 60 + (parts.minute ?? 0)
            defaults.set(minutes, forKey: "rappels.heure")
        }
    }

    /// Le moment exact d'un rappel, à l'heure de l'iPhone.
    func moment(of reminder: RentReminder) -> DateComponents {
        DateComponents(
            year: reminder.day.year, month: reminder.day.month, day: reminder.day.day, hour: minutes / 60, minute: minutes % 60)
    }

    /// Le prochain rappel : celui d'aujourd'hui ne compte plus une fois l'heure passée.
    func next(in reminders: [RentReminder], after now: Date = Today.now) -> RentReminder? {
        reminders.filter { (Calendar.current.date(from: moment(of: $0)) ?? .distantPast) > now }.min { $0.day < $1.day }
    }

    /// Remplace tout ce qui est programmé. Une liste vide retire les rappels.
    func schedule(_ reminders: [RentReminder], now: Date = .now) async {
        #if DEBUG
        if let shot = Shot.requested, shot != .rappel { return }
        #endif
        // Tant qu'on n'a pas demandé l'autorisation, il n'y a rien à programmer ni à retirer. On n'y touche pas : sous iOS 27, le
        // centre de notifications refuse ensuite les rappels d'une app autorisée après coup (« Source is not authorized »).
        guard defaults.object(forKey: "rappels") != nil else { return }
        let coming = reminders.filter { trigger(for: $0, after: now) != nil }
            .sorted { ($0.day, $0.id) < ($1.day, $1.id) }.prefix(Reminders.limit)
        let kept = Set(coming.map(\.id))
        center.remove(await center.pendingIDs().filter { !kept.contains($0) })
        // Un rappel qu'iOS refuse est proposé de nouveau, deux fois, un instant plus tard : sinon il manquerait sans qu'on le sache.
        var left = Array(coming)
        for pause in [0, 1, 3] where !left.isEmpty {
            if pause > 0 { try? await Task.sleep(for: .seconds(pause)) }
            var refused: [RentReminder] = []
            for reminder in left {
                guard !Task.isCancelled else { return }
                let content = UNMutableNotificationContent()
                content.title = reminder.title
                content.body = reminder.text
                content.sound = .default
                do {
                    // Le même nom remplace le rappel déjà programmé.
                    try await center.add(UNNotificationRequest(
                        identifier: reminder.id, content: content, trigger: trigger(for: reminder, after: now)))
                } catch {
                    Self.log.error("com.padelup.quittance notification refusée : \(error, privacy: .public)")
                    refused.append(reminder)
                }
            }
            left = refused
        }
        isBlocked = !left.isEmpty
        let planned = coming.count - left.count, wanted = coming.count
        Self.log.info("com.padelup.quittance notifications programmées : \(planned) sur \(wanted)")
    }

    private func trigger(for reminder: RentReminder, after now: Date) -> UNNotificationTrigger? {
        #if DEBUG
        // L'essai au doigt n'attend pas l'échéance : le rappel du mois montré arrive quelques secondes plus tard.
        if Shot.requested == .rappel {
            return reminder.day == Today.day ? UNTimeIntervalNotificationTrigger(timeInterval: 40, repeats: false) : nil
        }
        #endif
        let moment = moment(of: reminder)
        guard let date = Calendar.current.date(from: moment), date > now else { return nil }
        return UNCalendarNotificationTrigger(dateMatching: moment, repeats: false)
    }
}

extension Reminders: UNUserNotificationCenterDelegate {
    /// À appeler au lancement, avant qu'iOS ne transmette le rappel qui a ouvert l'app.
    func listen() { UNUserNotificationCenter.current().delegate = self }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler done: @escaping (UNNotificationPresentationOptions) -> Void
    ) { done([.banner, .list, .sound]) }

    // iOS attend la réponse sur le fil principal : la version « async » de cette méthode la donne parfois ailleurs, et plante.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse, withCompletionHandler done: @escaping () -> Void
    ) {
        let id = response.notification.request.identifier
        Task { @MainActor in
            opened = id
            done()
        }
    }
}
