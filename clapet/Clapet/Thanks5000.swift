import SwiftUI

// MARK: - Merci pour les 5 000 téléchargements, et la presse
//
// Une carte sur l'accueil (jusqu'au 31 décembre, comme le code FOLDLY50), qui ouvre « Quoi de neuf » : le merci,
// les deux articles (BGR et Gadget Review) et la nouveauté de la version. « Quoi de neuf » reste aussi dans les Réglages.

enum Thanks5000 {
    private static let hiddenKey = "thanks5000Hidden"

    /// 1er janvier 2027, 0 h à Paris : la carte couvre tout le 31 décembre.
    static var end: Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Paris") ?? .current
        return cal.date(from: DateComponents(year: 2027, month: 1, day: 1)) ?? .distantPast
    }

    static var shouldShow: Bool {
        guard Date() < end, !Demo.seeded else { return false }
        return !UserDefaults.standard.bool(forKey: hiddenKey)
    }

    static func hide() { UserDefaults.standard.set(true, forKey: hiddenKey) }
}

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

struct Thanks5000Card: View {
    var hasPlus: Bool
    var onOpen: () -> Void
    var onHide: () -> Void
    @State private var showNews = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: "party.popper.fill")
                    .font(.title2)
                    .foregroundStyle(Color.dfAccent)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Thank you for 5,000 downloads! 🎉")
                        .font(.headline)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Foldly just passed 5,000 downloads, and the press is talking about it: BGR and Gadget Review wrote about Foldly. Thank you for folding with us and for all your ideas!")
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
            Button { showNews = true } label: {
                Label { Text("Read the articles") } icon: { Image(systemName: "newspaper") }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(.dfAccent)
            .foregroundStyle(Color.dfOnAccent)
        }
        .sheet(isPresented: $showNews) { WhatsNewView() }
    }
}

/// « Quoi de neuf » : le merci pour les 5 000 téléchargements, les articles de presse, la nouveauté de la version.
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
                        Text("Thank you for 5,000 downloads! 🎉")
                            .font(.headline)
                        Text("Foldly passed 5,000 downloads, with no ads, just you sharing it. Thank you for folding with us, for your reviews and for every idea in the idea box.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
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
                        Label { Text("Hinge check-up") } icon: { Image(systemName: "stethoscope") }
                            .font(.headline)
                        Text("Every month, 30 seconds to see if your hinge still closes, opens and holds its position like on day one.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text("New in this version")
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
