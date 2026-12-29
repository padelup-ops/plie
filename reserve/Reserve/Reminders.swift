import Foundation
import Observation
import ReserveEngine
import UserNotifications

/// Les rappels de déclaration : des notifications programmées d'avance sur l'iPhone, sans serveur.
@MainActor @Observable
final class Reminders {
    enum Permission { case undecided, granted, denied }

    private(set) var permission: Permission

    /// Nil pour les captures d'écran et les essais : rien n'est demandé à l'iPhone.
    @ObservationIgnored private let center: UNUserNotificationCenter?
    @ObservationIgnored private let presenter = Presenter()

    /// L'heure des rappels, le matin.
    nonisolated static let hour = 9

    init(isLive: Bool) {
        center = isLive ? .current() : nil
        permission = isLive ? .undecided : .granted
        center?.delegate = presenter
    }

    /// Relit l'autorisation : elle a pu changer dans les réglages de l'iPhone.
    func refresh() async {
        guard let center else { return }
        switch await center.notificationSettings().authorizationStatus {
        case .notDetermined: permission = .undecided
        case .denied: permission = .denied
        default: permission = .granted
        }
    }

    /// Demande l'autorisation, si l'iPhone ne l'a pas déjà fait.
    func ask() async {
        await refresh()
        guard let center, permission == .undecided else { return }
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        await refresh()
    }

    /// Remplace tous les rappels programmés par ceux-ci.
    func schedule(_ reminders: [Reminder], frequency: Frequency) async {
        guard let center else { return }
        center.removeAllPendingNotificationRequests()
        guard permission == .granted else { return }
        for request in Self.requests(reminders, frequency: frequency, now: Date()) {
            guard !Task.isCancelled else { return }   // une liste plus récente la remplace
            try? await center.add(request)
        }
    }

    nonisolated static func requests(_ reminders: [Reminder], frequency: Frequency, now: Date) -> [UNNotificationRequest] {
        let calendar = Calendar(identifier: .gregorian)   // même si l'iPhone est réglé sur un autre
        return reminders.compactMap { reminder in
            let moment = DateComponents(calendar: calendar, year: reminder.day.year, month: reminder.day.month,
                                        day: reminder.day.day, hour: hour, minute: 0)
            guard let date = calendar.date(from: moment), date > now else { return nil }
            let content = UNMutableNotificationContent()
            content.title = reminder.daysBefore == 1 ? "Déclaration URSSAF : c'est demain" : "Déclaration URSSAF dans \(reminder.daysBefore) jours"
            content.body = "Déclare ton chiffre d'affaires \(Fmt.ofPeriod(reminder.period, frequency)) au plus tard le \(Fmt.longDay(reminder.period.due))."
            content.sound = .default
            return UNNotificationRequest(identifier: "declaration-\(reminder.day.iso)", content: content,
                                         trigger: UNCalendarNotificationTrigger(dateMatching: moment, repeats: false))
        }
    }

    /// Montre aussi le rappel quand l'app est ouverte à cette heure-là.
    private final class Presenter: NSObject, UNUserNotificationCenterDelegate {
        func userNotificationCenter(_ center: UNUserNotificationCenter,
                                    willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
            [.banner, .list, .sound]
        }
    }
}
