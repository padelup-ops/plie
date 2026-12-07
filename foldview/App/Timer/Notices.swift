import Foundation
import UserNotifications

/// Les notifications programmées (minuteur, alarme, concentration).
///
/// Retirer ou ajouter une notification, c'est interroger un service du système et attendre sa réponse. Fait sur le fil
/// principal, cet appel fige toute l'app quand le service tarde. Ils passent donc par une file à part, un par un et
/// dans l'ordre : « retire l'ancienne » reste toujours avant « pose la nouvelle ».
enum Notices {
    private static let queue = DispatchQueue(label: "foldview.notices", qos: .userInitiated)

    /// Retire des notifications qui n'ont pas encore sonné.
    static func forgetPending(_ identifiers: [String]) {
        queue.async { UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: identifiers) }
    }

    /// Retire des notifications déjà affichées.
    static func forgetDelivered(_ identifiers: [String]) {
        queue.async { UNUserNotificationCenter.current().removeDeliveredNotifications(withIdentifiers: identifiers) }
    }

    static func add(_ request: UNNotificationRequest) {
        queue.async { UNUserNotificationCenter.current().add(request, withCompletionHandler: nil) }
    }
}
