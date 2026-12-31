import SwiftUI

// MARK: - « Quoi de neuf » et la presse
//
// Le merci pour les 10 000 téléchargements et KickFold (voir Thanks10000), les deux articles (BGR et Gadget Review)
// et la nouveauté de la version. La carte de l'accueil est dans Thanks10000 ; « Quoi de neuf » reste dans les Réglages.

struct PressArticle: Identifiable {
    let id: String
    let outlet: String
    let title: String
    let url: URL

    /// Les titres restent dans leur langue d'origine (ce sont des citations).
    static let all: [PressArticle] = [
        PressArticle(id: "bgr", outlet: "BGR",
                     title: "This Free App Tells You How Many Times You've Unfolded Your iPhone Duo In A Day",
                     url: URL(string: "https://www.bgr.com/2330024/foldly-app-counts-how-many-times-you-fold-iphone-duo/")!),
        PressArticle(id: "gadgetreview", outlet: "Gadget Review",
                     title: "iPhone Duo Has No Fold Limit. This Free App Counts How Many Times You Unfold It.",
                     url: URL(string: "https://www.gadgetreview.com/iphone-duo-has-no-fold-limit-this-free-app-counts-how-many-times-you-unfold-it")!),
    ]
}

/// « Quoi de neuf » : le merci pour les 10 000 téléchargements et KickFold, les articles de presse, la nouveauté de la version.
struct WhatsNewView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        Image(systemName: "party.popper.fill")
                            .font(.largeTitle)
                            .foregroundStyle(Color.dfAccent)
                        Text("Thank you for 10,000 downloads! 🎉")
                            .font(.headline)
                        Text("Foldly just passed 10,000 downloads, thanks to everyone who uses it and shares it. Thank you! It gave me the push to launch a second project alongside the app: KickFold, a stand for the Duo. Having a look is the best way to support me.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                    Link(destination: Thanks10000.url) {
                        Label { Text("Discover KickFold") } icon: { Image(systemName: "arrow.up.right") }
                            .font(.body.weight(.semibold))
                    }
                }
                Section {
                    ForEach(PressArticle.all) { a in
                        Link(destination: a.url) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(verbatim: a.outlet)
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.dfAccent)
                                Text(verbatim: "“\(a.title)”")
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(.primary)
                                    .multilineTextAlignment(.leading)
                                Label { Text("Read on \(a.outlet)") } icon: { Image(systemName: "arrow.up.forward") }
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(.vertical, 4)
                        }
                    }
                } header: {
                    Text("In the press")
                }
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Label { Text("Duo logbook") } icon: { Image(systemName: "book.closed.fill") }
                            .font(.headline)
                        Text("A bump in the crease, a crack, a new screen protector? Note it: Foldly keeps the date and your fold count at that moment.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("New in this version")
                } footer: {
                    Text("Settings › Duo logbook. An idea from the community: thank you!")
                }
                Section {
                    VStack(alignment: .leading, spacing: 4) {
                        Label { Text("Hinge check-up") } icon: { Image(systemName: "stethoscope") }
                            .font(.headline)
                        Text("Every month, 30 seconds to see if your hinge still closes, opens and holds its position like on day one.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } footer: {
                    Text("Settings › Hinge check-up.")
                }
            }
            .navigationTitle(Text("What's new"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("Done") }
                }
            }
        }
        .tint(.dfAccent)
    }
}
