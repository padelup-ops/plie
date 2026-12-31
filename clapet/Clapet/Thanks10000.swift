import SwiftUI

// MARK: - Merci pour les 10 000 téléchargements, et KickFold
//
// Une carte sur l'accueil : le merci pour les 10 000 téléchargements, et le projet lancé en parallèle de l'app,
// KickFold, avec le lien vers sa page. Fermée d'une croix ; elle s'arrête toute seule le 1er mars 2027. Le même
// texte et le même lien restent dans « Quoi de neuf » (Réglages).

enum Thanks10000 {
    private static let hiddenKey = "thanks10000Hidden"

    /// 1er mars 2027, 0 h à Paris.
    static var end: Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        return cal.date(from: DateComponents(year: 2027, month: 3, day: 1)) ?? .distantPast
    }

    static var shouldShow: Bool {
        guard Date() < end, !Demo.seeded else { return false }
        return !UserDefaults.standard.bool(forKey: hiddenKey)
    }

    static func hide() { UserDefaults.standard.set(true, forKey: hiddenKey) }

    /// La page de KickFold, à la partie « commander » : en français pour un iPhone en français, la page d'accueil du
    /// site pour les autres langues.
    static var url: URL {
        let lang = Locale.current.language.languageCode?.identifier ?? "en"
        let path = lang == "fr" ? "fr/" : ""
        return URL(string: "https://kickfold-stand.netlify.app/\(path)?utm_source=foldly&utm_medium=app#order")!
    }
}

/// Le merci et KickFold, en deux lignes et un bouton (la carte de l'accueil et le haut de « Quoi de neuf »).
struct Thanks10000Card: View {
    var onHide: () -> Void
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "party.popper.fill")
                    .font(.title2)
                    .foregroundStyle(Color.dfAccent)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Thank you for 10,000 downloads! 🎉")
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Foldly just passed 10,000 downloads, thanks to everyone who uses it and shares it. Thank you! It gave me the push to launch a second project alongside the app: KickFold, a stand for the Duo. Having a look is the best way to support me.")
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
            Button { openURL(Thanks10000.url) } label: {
                Label { Text("Discover KickFold") } icon: { Image(systemName: "arrow.up.right") }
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
