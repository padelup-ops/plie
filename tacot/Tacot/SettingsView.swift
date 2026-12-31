import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(Garage.self) private var garage
    @Environment(PassStore.self) private var pass
    @Environment(\.dismiss) private var dismiss
    var replay: () -> Void = {}
    @State private var erasing = false
    @State private var selling = false
    @State private var saved: BackupFile?
    @State private var saving = false
    @State private var opening = false
    @State private var note: String?

    var body: some View {
        @Bindable var pass = pass
        NavigationStack {
            Form {
                Section {
                    Button { selling = true } label: { LabeledContent("Pass Tacot") { Text(pass.owned ? "Ouvert" : pass.price ?? "Voir") } }
                    Button("Restaurer un achat") { Task { await pass.restore() } }
                    if pass.isTestBuild { Toggle("Simuler le Pass (version de test)", isOn: $pass.simulated) }
                } footer: { if let m = pass.message { Text(m) } }
                Section("Si vous avez un doute ou déjà payé") { NavigationLink("Que faire, qui prévenir") { LegalView(page: .help) } }
                Section { Button("Revoir la présentation") {
                    dismiss()
                    // Le temps que cette fenêtre se referme.
                    Task { try? await Task.sleep(for: .seconds(0.6)); replay() }
                } }
                Section("Informations") { ForEach([LegalPage.privacy, .terms, .notice, .sources]) { p in NavigationLink(p.title) { LegalView(page: p) } } }
                Section {
                    Button("Enregistrer une sauvegarde") {
                        do { saved = BackupFile(data: try garage.backup()); saving = true } catch { note = "La sauvegarde n'a pas pu être faite." }
                    }
                    .disabled(!garage.canBackUp)
                    Button("Remettre une sauvegarde") { opening = true }
                } header: { Text("Sauvegarde") } footer: {
                    Text(note ?? "Un seul fichier, avec vos annonces, vos captures et ce qui a été lu sur les documents. Vous choisissez où le ranger. Gardez-le pour vous.")
                }
                Section {
                    if garage.ads.isEmpty { Button("Remettre les exemples") { garage.addSamples(); dismiss() } }
                    Button("Effacer toutes mes annonces", role: .destructive) { erasing = true }.disabled(garage.ads.isEmpty)
                } footer: { Text("Tacot \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "") · vos annonces restent sur cet iPhone.") }
            }
            .scrollContentBackground(.hidden).background(Theme.ground)
            .navigationTitle("Réglages").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
            .confirmationDialog("Effacer toutes les annonces, les captures et les documents ?", isPresented: $erasing, titleVisibility: .visible) { Button("Tout effacer", role: .destructive) { garage.deleteAll() } }
            .sheet(isPresented: $selling) { PassView() }
            .fileExporter(isPresented: $saving, document: saved, contentType: .json, defaultFilename: "Tacot, sauvegarde du \(Day(Date()).text.replacingOccurrences(of: "/", with: "-"))") { result in
                saved = nil
                if case .success = result { note = "Sauvegarde enregistrée." }
            }
            .fileImporter(isPresented: $opening, allowedContentTypes: [.json]) { result in
                guard case .success(let file) = result else { return }
                note = restore(file)
            }
        }
    }
}

extension SettingsView {
    private func restore(_ file: URL) -> String {
        let open = file.startAccessingSecurityScopedResource()
        defer { if open { file.stopAccessingSecurityScopedResource() } }
        do {
            let r = try garage.restore(try Data(contentsOf: file))
            var text = r.added == 0 ? "Aucune annonce à ajouter." : Say.plural(r.added, "annonce remise.", "annonces remises.")
            if r.known > 0 { text += " " + Say.plural(r.known, "était déjà là.", "étaient déjà là.") }
            if r.lost > 0 { text += " " + Say.plural(r.lost, "n'a pas pu être lue.", "n'ont pas pu être lues.") }
            return text
        } catch { return "Ce fichier n'est pas une sauvegarde de Tacot." }
    }
}

struct BackupFile: FileDocument {
    static let readableContentTypes: [UTType] = [.json]
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct LegalView: View {
    let page: LegalPage
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                ForEach(Array(page.blocks.enumerated()), id: \.offset) { _, b in
                    if let t = b.title { Text(t).font(.headline).foregroundStyle(Theme.ink).padding(.top, 6).accessibilityAddTraits(.isHeader) }
                    if let t = b.text { Text(t).font(.subheadline).foregroundStyle(Theme.ink).textSelection(.enabled) }
                    if let l = b.link, let url = URL(string: l) { Link(b.linkName ?? l, destination: url).font(.subheadline.weight(.semibold)).frame(minHeight: 32) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(20)
        }
        .background(Theme.ground)
        .navigationTitle(page.title).navigationBarTitleDisplayMode(.inline)
    }
}
