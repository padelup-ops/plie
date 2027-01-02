import Foundation

// Le nom de l'appli, à un seul endroit : APP_DISPLAY_NAME dans project.yml. Le code ne l'écrit nulle part ailleurs.

enum Brand {
    static let name: String = {
        let n = Bundle.main.object(forInfoDictionaryKey: "AppName") as? String ?? ""
        return n.isEmpty ? "PouchPact" : n
    }()
    /// La mention obligatoire, en entier et en court.
    static let disclaimer = "\(name) is a self-tracking tool. It does not give medical advice and does not replace a doctor."
    /// L'abonnement, sous le nom qu'il porte sur l'App Store (groupe « PouchPact Premium »).
    static let plus = "\(name) Premium"
    /// Le même, en court, pour les étiquettes et les boutons étroits.
    static let plusShort = "Premium"
    static let shortDisclaimer = "Self-tracking tool. Not medical advice."
    /// Vrai dans tous les cas, avec ou sans duo : l'éditeur ne reçoit rien.
    static let privacy = "No account. Nothing is collected by \(name)."
    /// Où vivent les données : sur l'iPhone, et dans iCloud entre les deux partenaires si un duo est lancé.
    static let storage = "Your tracking stays on this iPhone. If you start a duo, a summary of your pact syncs with your partner through iCloud."
    /// Ce que le partenaire voit, dit sur l'écran du duo.
    static let duoPrivacy = "Duo shares a summary of your pact with your partner through iCloud: first name, streak, savings, goal, today's count, cravings beaten and slips. No new account, and nothing is collected by \(name)."
}
