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

/// Palette : du noir, un blanc cassé, et une seule couleur vive, l'orange d'un voyant d'enregistrement.
enum Tint {
    static let ink    = Color(hex: 0x0A0A0A) // fond
    static let panel  = Color(hex: 0x181715) // touches et panneaux
    static let line   = Color(hex: 0x383531) // traits fins
    static let signal = Color(hex: 0xFF5B26) // le voyant : ce qui est choisi, ce qui tourne
    static let text   = Color(hex: 0xEFEBE2) // texte principal
    static let dim    = Color(hex: 0x948F85) // texte secondaire
}

/// Les écritures, comme sur un appareil : des étiquettes étroites en capitales, des chiffres de compteur,
/// et un titre à empattements pour l'écran d'achat.
enum Face {
    static func label(_ size: CGFloat, weight: Font.Weight = .semibold) -> Font {
        .system(size: size, weight: weight).width(.condensed)
    }

    static func digits(_ size: CGFloat, weight: Font.Weight = .medium) -> Font {
        .system(size: size, weight: weight, design: .monospaced)
    }

    static func title(_ size: CGFloat) -> Font {
        .system(size: size, weight: .bold, design: .serif)
    }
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