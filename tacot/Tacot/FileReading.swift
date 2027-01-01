import CoreGraphics
import Foundation
import PDFKit
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

/// Un document reçu par e-mail est souvent un PDF (HistoVec, facture, contrôle technique) : Tacot en lit le texte, ou la photo si c'est un scan.
enum FileReading {
    static let types: [UTType] = [.pdf, .image]

    static func lines(in file: URL) -> [String] {
        let open = file.startAccessingSecurityScopedResource()
        defer { if open { file.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: file) else { return [] }
        guard let pdf = PDFDocument(data: data) else { return (try? TextReading.lines(in: data)) ?? [] }
        return (0..<min(pdf.pageCount, 12)).flatMap { i -> [String] in
            guard let page = pdf.page(at: i) else { return [] }
            let text = (page.string ?? "").components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
            if text.joined().count > 40 { return text }
            let box = page.bounds(for: .mediaBox), scale = min(3, 2400 / max(box.width, box.height, 1))
            guard let picture = page.thumbnail(of: CGSize(width: box.width * scale, height: box.height * scale), for: .mediaBox).pngData() else { return text }
            return (try? TextReading.lines(in: picture)) ?? text
        }
    }
}

/// Deux boutons : une photo, ou un fichier. Rend les lignes de texte lues.
struct DocumentButtons: View {
    let photo: String
    let done: ([String]) -> Void
    @State private var picked: [PhotosPickerItem] = []
    @State private var opening = false
    @State private var busy = false
    @State private var problem = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                PhotosPicker(selection: $picked, maxSelectionCount: 5, matching: .images) { Label(photo, systemImage: "doc.text.viewfinder") }.buttonStyle(SoftButton())
                Button { opening = true } label: { Label("PDF", systemImage: "doc") }.buttonStyle(SoftButton()).frame(width: 96).accessibilityLabel(tr("Ouvrir un PDF ou un fichier"))
            }
            if busy { ProgressView(tr("Lecture…")) }
            if problem { Text(tr("Aucun texte lisible. Demandez une photo plus nette.")).font(.footnote).foregroundStyle(Theme.red) }
        }
        .fileImporter(isPresented: $opening, allowedContentTypes: FileReading.types) { result in
            guard case .success(let file) = result else { return }
            Task { await read { FileReading.lines(in: file) } }
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task {
                let images = await Images.load(items)
                await read { images.flatMap { (try? TextReading.lines(in: $0)) ?? [] } }
            }
        }
    }

    private func read(_ work: @escaping @Sendable () -> [String]) async {
        busy = true
        problem = false
        defer { busy = false }
        let lines = await Task.detached(operation: work).value
        guard lines.joined().count > 12 else { problem = true; return }
        done(lines)
    }
}
