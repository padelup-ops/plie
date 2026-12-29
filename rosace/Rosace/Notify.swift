import Foundation
import UserNotifications
import CoreLocation
import UIKit

// Les rappels : des notifications locales, programmées sur l'appareil. « Prévenir à l'arrivée » utilise une
// notification déclenchée par le lieu (le système s'en charge ; l'appli ne suit pas la position).

enum Notify {
    static var enabled = true
    private static var pending: DispatchWorkItem?
    private static let locationManager = CLLocationManager()

    /// Demande le droit d'envoyer des rappels. `done` : accordé ou non, et si la réponse date d'une fois précédente
    /// (iOS ne pose la question qu'une fois ; ensuite cela se change dans l'app Réglages).
    static func ask(_ done: @escaping (_ granted: Bool, _ before: Bool) -> Void = { _, _ in }) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            let before = settings.authorizationStatus != .notDetermined
            center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                DispatchQueue.main.async {
                    // Les rappels déjà notés n'attendaient que cet accord.
                    if granted && !before { sync(Launch.store.items) }
                    done(granted, before)
                }
            }
        }
    }

    /// Faux si la position a déjà été refusée.
    static func askLocation() -> Bool {
        locationManager.requestWhenInUseAuthorization()
        return locationManager.authorizationStatus != .denied && locationManager.authorizationStatus != .restricted
    }

    /// Reprogramme tous les rappels, un peu plus tard (les changements arrivent souvent par rafales).
    static func sync(_ items: [Item]) {
        guard enabled else { return }
        pending?.cancel()
        let work = DispatchWorkItem { schedule(items) }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.8, execute: work)
    }

    private static func schedule(_ items: [Item]) {
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
            DispatchQueue.main.async {
                center.removeAllPendingNotificationRequests()
                let now = Date()
                let today = Cal.startOfDay(now)
                var requests: [(Date, UNNotificationRequest)] = []
                for item in items where !item.hidden && !item.inbox && item.start != nil && !(item.done && item.repeatRule == .none) {
                    // Rappels à l'heure : les huit prochaines fois, même lointaines (un passeport à renouveler dans dix-huit
                    // mois doit prévenir, que l'on ait rouvert l'appli entre-temps ou non). Un seul par rendez-vous, le
                    // premier jour, même s'il en dure plusieurs.
                    if let minutes = item.reminder {
                        let far: Int
                        switch item.repeatRule {
                        case .daily: far = 10
                        case .weekly, .biweekly: far = 130
                        case .none, .monthly, .yearly: far = 1500
                        }
                        for day in Planner.starts(of: item, from: today, to: Cal.addDays(today, far)).prefix(8) {
                            let occ = Occ(item: item, day: day, first: true)
                            if occ.done { continue }
                            let start = occ.allDay ? Cal.at(day, 9 * 60) : occ.startDate
                            let fire = Cal.addMinutes(start, -minutes)
                            if fire <= now { continue }
                            let content = UNMutableNotificationContent()
                            content.title = item.title.isEmpty ? L("Sans titre") : item.title
                            var parts: [String] = []
                            if !occ.allDay { parts.append(Fmt.time(occ.startMinutes ?? 0)) } else { parts.append(Fmt.shortDate(day)) }
                            if let place = item.place?.name, !place.isEmpty { parts.append(place) }
                            content.body = parts.joined(separator: " · ")
                            content.sound = .default
                            let comps = Cal.calendar.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
                            let id = "r-" + item.id.uuidString + "-" + String(Cal.key(day))
                            requests.append((fire, UNNotificationRequest(identifier: id, content: content, trigger: trigger)))
                        }
                    }
                    // Arrivée sur place : seulement pour aujourd'hui et demain.
                    if item.arrivalAlert, let place = item.place, let lat = place.lat, let lon = place.lon,
                       !Planner.days(of: item, from: today, to: Cal.addDays(today, 1)).isEmpty {
                        let region = CLCircularRegion(center: CLLocationCoordinate2D(latitude: lat, longitude: lon), radius: 180,
                                                      identifier: "a-" + item.id.uuidString)
                        region.notifyOnEntry = true
                        region.notifyOnExit = false
                        let content = UNMutableNotificationContent()
                        content.title = LF("Vous êtes arrivé : %@", place.name)
                        content.body = item.title
                        content.sound = .default
                        let trigger = UNLocationNotificationTrigger(region: region, repeats: false)
                        requests.append((now, UNNotificationRequest(identifier: "a-" + item.id.uuidString, content: content, trigger: trigger)))
                    }
                }
                // iOS garde 64 notifications en attente au plus : les plus proches d'abord.
                for (_, request) in requests.sorted(by: { $0.0 < $1.0 }).prefix(56) {
                    center.add(request)
                }
            }
        }
    }
}
