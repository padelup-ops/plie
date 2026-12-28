import SwiftUI
import UIKit

// Le décor vient de la rue : le zinc des toits pour le fond, la plaque émaillée bleue du numéro pour ce qui est actif,
// et le papier. Une quittance est un feuillet blanc, un reçu est un feuillet jaune, comme dans un carnet à souche.

enum Theme {
    static let ground = dynamic(0xE4E8EB, 0x101418)
    static let surface = dynamic(0xF4F6F7, 0x1B2127)
    static let ink = dynamic(0x12181D, 0xEEF2F4)
    static let softInk = dynamic(0x505C65, 0xA3AFB8)
    static let line = dynamic(0xC9D0D5, 0x323B43)
    static let enamel = dynamic(0x1A3F8F, 0x2F5DBD)
    /// Le bleu quand il écrit ou dessine sur le fond, au lieu de le remplir.
    static let accent = dynamic(0x1A3F8F, 0x8FB2F5)
    /// Le rail où l'on glisse.
    static let track = dynamic(0xC4CDDD, 0x22314D)
    static let paid = dynamic(0x1B6B43, 0x63C893)
    static let late = dynamic(0xA83A17, 0xF29A72)
    static let slot = dynamic(0x1C2329, 0x000000)
    static let whitePaper = dynamic(0xFFFFFF, 0xEDEFF0)
    static let yellowPaper = dynamic(0xFFEFA8, 0xF0DE92)

    static let maxWidth: CGFloat = 520
    static let radius: CGFloat = 14

    private static func dynamic(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Font {
    /// Les titres et les montants, étroits et gras comme les chiffres d'une plaque.
    static func plate(_ style: Font.TextStyle) -> Font { .system(style, weight: .bold).width(.condensed) }
    static func plate(size: CGFloat) -> Font { .system(size: size, weight: .bold).width(.condensed) }
}

/// Le bouton plein, pour l'action principale d'un écran.
struct FilledButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 30)
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .background(Theme.enamel, in: .rect(cornerRadius: Theme.radius))
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .contentShape(.rect)
    }
}

/// Le bouton discret, à côté ou en dessous du principal.
struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.accent)
            .frame(maxWidth: .infinity, minHeight: 30)
            .padding(.vertical, 12)
            .padding(.horizontal, 16)
            .background(Theme.surface, in: .rect(cornerRadius: Theme.radius))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.rect)
    }
}

extension View {
    /// Une colonne lisible, même sur un grand écran.
    func column() -> some View {
        frame(maxWidth: Theme.maxWidth).padding(.horizontal, 20).frame(maxWidth: .infinity)
    }
}
