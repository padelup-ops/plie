import PDFKit
import SwiftUI

/// Le document en grand : on zoome, on le lit, on l'envoie.
struct DocumentScreen: View {
    let document: AppDocument
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            PDFPage(data: document.pdf)
                .ignoresSafeArea(edges: .horizontal)
                .background(Theme.ground)
                .safeAreaInset(edge: .bottom) {
                    VStack(spacing: 10) {
                        SendButton(document: document)
                        Text("Par e-mail ou message, demandez d’abord son accord au locataire.")
                            .font(.footnote)
                            .foregroundStyle(Theme.softInk)
                            .multilineTextAlignment(.center)
                    }
                    .column()
                    .padding(.vertical, 14)
                    .background(Theme.ground)
                }
                .navigationTitle(document.title)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Fermer") { dismiss() } } }
        }
        .tint(Theme.accent)
    }
}

/// Ouvre la feuille de partage d'iOS : e-mail, message, impression, fichiers…
struct SendButton: View {
    let document: AppDocument
    var filled = true
    @State private var url: URL?

    var body: some View {
        if filled { link.buttonStyle(FilledButtonStyle()) } else { link.buttonStyle(QuietButtonStyle()) }
    }

    private var link: some View {
        // Le bouton est là dès le départ ; il s'active quand le fichier est prêt.
        ShareLink(item: url ?? FileManager.default.temporaryDirectory, preview: SharePreview(document.title)) {
            Label(document.isReceipt ? "Envoyer le reçu" : "Envoyer au locataire", systemImage: "square.and.arrow.up")
        }
        .disabled(url == nil)
        .task(id: document) { url = document.file() }
    }
}

private struct PDFPage: UIViewRepresentable {
    let data: Data

    func makeUIView(context: Context) -> PDFView {
        let view = PDFView()
        view.displayMode = .singlePage
        view.autoScales = true
        view.backgroundColor = .clear
        view.pageShadowsEnabled = true
        view.document = PDFDocument(data: data)
        return view
    }

    func updateUIView(_ view: PDFView, context: Context) {
        if view.document?.dataRepresentation() != data { view.document = PDFDocument(data: data) }
    }
}
