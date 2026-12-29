import SwiftUI

enum Legal {
    static let notice = "Quittance est un outil d’aide à la rédaction. Il ne remplace pas un conseil juridique."
    /// Le contrat standard d'Apple, celui des apps qui n'en fournissent pas d'autre.
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    /// La même politique de confidentialité, sur le web : l'adresse de la fiche App Store (`site/fr/privacy.html`).
    static let privacy = URL(string: "https://quittance-app.netlify.app/fr/privacy.html")!
}

/// La politique de confidentialité, dans l'app : elle se lit aussi hors ligne.
struct PrivacyScreen: View {
    var isSheet = false
    @Environment(\.dismiss) private var dismiss

    private let parts: [(title: String, text: String)] = [
        ("Ce que nous recueillons", "Rien. L’app n’a ni compte, ni publicité, ni mesure d’audience. Nous ne recevons aucune de vos données."),
        ("Où sont vos données", "Les noms, les adresses, les loyers, la signature et les documents sont enregistrés sur cet iPhone. "
            + "Ils font partie de sa sauvegarde, si vous l’avez activée."),
        ("Quand elles en sortent", "Seulement quand vous envoyez un document. Il passe alors par l’app que vous choisissez : Mail, Messages ou une autre."),
        ("L’abonnement", "Apple gère le paiement. L’app sait seulement si l’abonnement est actif, sans connaître votre nom ni votre carte."),
        ("Tout effacer", "Supprimez un logement dans les réglages, ou supprimez l’app : ses données partent avec elle."),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(parts, id: \.title) { part in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(part.title).font(.plate(.title3)).accessibilityAddTraits(.isHeader)
                        Text(part.text)
                    }
                    .foregroundStyle(Theme.ink)
                }
                Link("Lire cette page sur le web", destination: Legal.privacy).frame(minHeight: 44).foregroundStyle(Theme.accent)
            }
            .column()
            .padding(.vertical, 20)
        }
        .background(Theme.ground)
        .navigationTitle("Confidentialité")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { if isSheet { ToolbarItem(placement: .confirmationAction) { Button("Fermer") { dismiss() } } } }
    }
}
