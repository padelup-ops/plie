import Foundation

// Le nom de l'appli, à un seul endroit : APP_DISPLAY_NAME dans project.yml. Le code ne l'écrit nulle part ailleurs.

enum Brand {
    static let name: String = {
        let n = Bundle.main.object(forInfoDictionaryKey: "AppName") as? String ?? ""
        return n.isEmpty ? "AyahDuo" : n
    }()
    /// Le nom de l'abonnement.
    static var family: String { tr("\(name) Family", "\(name) Famille") }
    /// Vrai dans tous les cas : l'éditeur ne reçoit rien.
    static var privacy: String {
        tr("No ads. No account. Nothing is collected by \(name).", "Aucune pub. Aucun compte. \(name) ne collecte rien.")
    }
    /// Où vivent les données.
    static var storage: String {
        tr("Progress and recordings stay on this device. If you link a second device, they sync through your family's own iCloud, which \(name) cannot read.",
           "La progression et les enregistrements restent sur cet appareil. Si vous reliez un deuxième appareil, ils passent par l'iCloud de votre famille, que \(name) ne peut pas lire.")
    }
    /// Le texte du Coran n'est jamais payant.
    static var freeText: String {
        tr("The text of the Quran is always free in \(name). The subscription pays for the guided path, the family link, the Ramadan calendar and the parent reports.",
           "Le texte du Coran est toujours gratuit dans \(name). L'abonnement porte sur le parcours guidé, le lien familial, le calendrier du Ramadan et les rapports parent.")
    }
}
