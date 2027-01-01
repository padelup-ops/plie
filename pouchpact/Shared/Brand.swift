import Foundation

// Le nom de l'appli, à un seul endroit : APP_DISPLAY_NAME dans project.yml. Le code ne l'écrit nulle part ailleurs.

enum Brand {
    static let name: String = {
        let n = Bundle.main.object(forInfoDictionaryKey: "AppName") as? String ?? ""
        return n.isEmpty ? "PouchPact" : n
    }()
    /// La mention obligatoire, en entier et en court.
    static let disclaimer = "\(name) is a self-tracking tool. It does not give medical advice and does not replace a doctor."
    static let shortDisclaimer = "Self-tracking tool. Not medical advice."
    static let privacy = "Everything stays on this iPhone. No account, nothing collected."
}
