import CoreTransferable
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import UserNotifications

// Les réglages : rappels, sons, apports de référence, données.

struct SettingsView: View {
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var refused = false
    @State private var loading = false
    @State private var erasing = false

    private func setting<T>(_ key: WritableKeyPath<Settings, T>) -> Binding<T> {
        Binding(get: { store.settings[keyPath: key] }, set: { new in store.update { $0[keyPath: key] = new } })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section(L("Rappels")) {
                    Toggle(L("Rappels à l’heure des prises"), isOn: Binding(get: { store.settings.reminders }, set: { on in
                        store.update { $0.reminders = on }
                        if on { Notify.ask(store) }
                    }))
                    Toggle(L("Masquer les noms dans les rappels"), isOn: setting(\.hideNames)).disabled(!store.settings.reminders)
                    if refused && store.settings.reminders {
                        VStack(alignment: .leading, spacing: 8) {
                            Text(L("Les notifications sont coupées pour Hélium.")).font(.system(size: 15)).foregroundStyle(Look.grey)
                            Button(L("Ouvrir les réglages de l’iPhone")) { if let u = URL(string: UIApplication.openSettingsURLString) { openURL(u) } }
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section { Toggle(L("Sons"), isOn: Binding(get: { store.settings.sounds }, set: { on in store.update { $0.sounds = on }; Feel.sounds = on })) }
                Section(L("Apports de référence")) {
                    Picker(L("Étiquetage"), selection: setting(\.reference)) { ForEach(Reference.allCases) { Text($0.label).tag($0) } }
                    DisclosureGroup(L("À propos des apports de référence")) {
                        Text(L("Le pourcentage est la quantité que vous avez saisie, divisée par la valeur de référence des étiquettes : règlement (UE) n° 1169/2011, annexe XIII, ou Daily Values de la FDA (21 CFR 101.9). C’est un repère d’étiquetage pour un adulte, pas une dose conseillée."))
                            .font(.system(size: 15)).foregroundStyle(Look.grey)
                        Link("Règlement (UE) n° 1169/2011", destination: URL(string: "https://eur-lex.europa.eu/eli/reg/2011/1169/oj")!)
                        Link("FDA Daily Value", destination: URL(string: "https://www.fda.gov/food/nutrition-facts-label/daily-value-nutrition-and-supplement-facts-labels")!)
                    }
                }
                Section {
                    ShareLink(item: History(book: store.book), preview: SharePreview(L("Partager l’historique"))) {
                        Label(L("Partager l’historique"), systemImage: "square.and.arrow.up")
                    }
                    Button(L("Charger l’exemple")) { if store.treatments.isEmpty { example() } else { loading = true } }
                    Button(L("Tout effacer"), role: .destructive) { erasing = true }
                } header: { Text(L("Données")) } footer: { Text(L("Les 90 derniers jours, dans un tableau.")) }
                Section {
                    Link(L("Confidentialité"), destination: URL(string: Site.privacy)!)
                    Link(L("Assistance"), destination: URL(string: Site.support)!)
                } footer: {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(L("Hélium est un aide-mémoire. L’app ne donne pas de conseil médical et ne remplace ni votre médecin ni votre pharmacien. Vos données restent sur cet iPhone."))
                        Text(LF("Version %@", Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"))
                    }
                    .padding(.top, 6)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(white: 0.955))
            .navigationTitle(L("Réglages"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(L("Fermer")) { dismiss() } } }
            .alert(L("Remplacer vos traitements par l’exemple ?"), isPresented: $loading) {
                Button(L("Remplacer"), role: .destructive) { example() }
                Button(L("Garder"), role: .cancel) {}
            } message: { Text(L("Cette action ne peut pas être annulée.")) }
            .alert(L("Effacer tous les traitements et tout l’historique ?"), isPresented: $erasing) {
                Button(L("Tout effacer"), role: .destructive) {
                    let kept = store.settings
                    store.replace(Book(settings: kept))
                    dismiss()
                }
                Button(L("Garder"), role: .cancel) {}
            } message: { Text(L("Cette action ne peut pas être annulée.")) }
        }
        .tint(Look.ink)
        .task { refused = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .denied }
    }

    private func example() {
        var book = Samples.book(today: Day.today)
        book.settings = store.settings
        store.replace(book)
        dismiss()
    }
}

/// L'historique en CSV, écrit dans le dossier temporaire au moment où on le partage.
struct History: Transferable {
    var book: Book
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { SentTransferredFile(try $0.write()) }
    }
    func write() throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("Helium.csv")
        // L'en-tête UTF-8 garde les accents dans un tableur.
        try Data(("\u{FEFF}" + Planner.csv(book)).utf8).write(to: url, options: .atomic)
        return url
    }
}

enum Site {
    static let home = "https://helium-traitement.netlify.app"
    static var support: String { home + (Lang.current == .fr ? "/fr/" : "/en/") }
    static var privacy: String { support + "privacy.html" }
}
