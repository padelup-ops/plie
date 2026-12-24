import SwiftUI

// MARK: - Merci pour les 10 000 téléchargements, et bonne année
//
// Du 24 au 31 décembre 2026, Foldly+ à vie est à prix réduit pour remercier des 10 000 téléchargements (le prix est
// réglé chez Apple, et il reprend sa valeur habituelle le 1er janvier : l'app affiche toujours le prix lu sur l'App Store).
// - Une carte sur l'accueil, pour tout le monde : le merci et les vœux ; pour ceux qui n'ont pas Foldly+, le prix
//   et un bouton vers l'écran d'achat. Fermée d'une croix, elle ne revient pas.
// - Un bandeau sur l'écran Foldly+, où l'offre « 1 an » est masquée tant que « à vie » coûte moins cher qu'elle.
// Tout s'arrête seul le 1er janvier 2027.

enum NewYearOffer {
    private static let hiddenKey = "newYearOffer2027Hidden"

    /// -demoNewYear : la carte s'affiche même avec l'historique de démo (captures).
    static var demo: Bool { ProcessInfo.processInfo.arguments.contains("-demoNewYear") }

    /// 1er janvier 2027, 0 h à l'heure de l'iPhone (calendrier grégorien, quel que soit celui de l'utilisateur).
    static var end: Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        return cal.date(from: DateComponents(year: 2027, month: 1, day: 1)) ?? .distantPast
    }

    static var isOn: Bool { Date() < end }

    static var shouldShow: Bool {
        if demo { return true }
        guard isOn, !Demo.seeded else { return false }
        return !UserDefaults.standard.bool(forKey: hiddenKey)
    }

    static func hide() { UserDefaults.standard.set(true, forKey: hiddenKey) }
}

/// La carte de l'accueil : le merci, les vœux, et le prix de remerciement pour ceux qui n'ont pas Foldly+.
struct NewYearCard: View {
    var hasPlus: Bool
    /// Le prix de Foldly+ à vie lu sur l'App Store (nil tant qu'il n'est pas chargé).
    var price: String?
    var onOpen: () -> Void
    var onHide: () -> Void

    private var message: Text {
        if hasPlus {
            return Text("Foldly just passed 10,000 downloads, and you are part of it with Foldly+. Thank you, and happy New Year!")
        }
        if let price {
            return Text("Foldly just passed 10,000 downloads, thanks to you. To say thank you, Foldly+ for life is \(price) until December 31. Happy New Year!")
        }
        return Text("Foldly just passed 10,000 downloads, thanks to you. To say thank you, Foldly+ for life is at a special price until December 31. Happy New Year!")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title2)
                    .foregroundStyle(Color.dfAccent)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 4) {
                    Text("10,000 downloads: thank you, and happy New Year!")
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    message
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Button(action: onHide) {
                    Image(systemName: "xmark")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color.dfFill))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text("Not now"))
            }
            if !hasPlus {
                Button(action: onOpen) {
                    Label {
                        if let price { Text("Unlock for \(price)") } else { Text("Unlock Foldly+") }
                    } icon: { Image(systemName: "gift.fill") }
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 4)
                }
                .buttonStyle(.borderedProminent)
                .tint(.dfAccent)
                .foregroundStyle(Color.dfOnAccent)
            }
        }
    }
}
