import SwiftUI
import UIKit

// MARK: - App principal

@main
struct DejaVuApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.dark)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
        }
    }
}

// MARK: - Localisation

enum Lang {
    /// Vrai quand la langue préférée de l'utilisateur est le français.
    static let french: Bool = (Locale.preferredLanguages.first ?? "").hasPrefix("fr")

    /// Renvoie la chaîne dans la langue de l'appareil (français ou anglais).
    static func T(_ fr: String, _ en: String) -> String {
        french ? fr : en
    }
}

/// Raccourci global pour les chaînes localisées.
func T(_ fr: String, _ en: String) -> String { Lang.T(fr, en) }

// MARK: - Couleurs

extension Color {
    /// Crée une couleur à partir d'une valeur hexadécimale 0xRRGGBB.
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// Palette de l'application.
enum Tint {
    static let ink    = Color(hex: 0x0B0D10) // fond
    static let panel  = Color(hex: 0x171A1F) // panneaux
    static let line   = Color(hex: 0x2A2F37) // traits
    static let lime   = Color(hex: 0xC6FF3D) // accent
    static let text   = Color(hex: 0xF4F6F8) // texte principal
    static let dim    = Color(hex: 0x9AA3AF) // texte secondaire
    static let red    = Color(hex: 0xFF4D5E) // alerte
}

// MARK: - Retours haptiques

enum Haptic {
    static func tap() {
        let g = UIImpactFeedbackGenerator(style: .light)
        g.prepare()
        g.impactOccurred(intensity: 0.7)
    }

    /// Un cran de molette.
    static func tick() {
        let g = UISelectionFeedbackGenerator()
        g.prepare()
        g.selectionChanged()
    }

    static func success() {
        let g = UINotificationFeedbackGenerator()
        g.prepare()
        g.notificationOccurred(.success)
    }
}