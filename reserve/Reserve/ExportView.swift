import ReserveEngine
import SwiftData
import SwiftUI

/// L'export du livre des recettes, une année ou tout, en PDF et en CSV.
struct ExportView: View {
    @Environment(\.today) private var today
    @Environment(\.dismiss) private var dismiss
    @Query(sort: [SortDescriptor(\Income.dayKey), SortDescriptor(\Income.createdAt)]) private var incomes: [Income]
    /// L'année choisie. 0 : toutes.
    @State private var year: Int?
    @State private var files: Files?
    @State private var hasFailed = false
    @ScaledMetric(relativeTo: .title3) private var iconWidth: CGFloat = 28

    private struct Files {
        let pdf: URL
        let csv: URL
    }

    private var years: [Int] { Set(incomes.map(\.day.year)).sorted(by: >) }
    /// L'année en cours, ou la dernière notée.
    private var chosen: Int { year ?? years.first { $0 <= today.year } ?? today.year }

    private var entries: [BookEntry] {
        incomes.filter { chosen == 0 || $0.day.year == chosen }
            .map { BookEntry(day: $0.day, label: $0.label, amount: $0.amount, payment: $0.payment?.name ?? "") }
    }

    private var period: String {
        guard chosen == 0, let first = years.last, let last = years.first else { return String(chosen) }
        return first == last ? String(first) : "De \(first) à \(last)"
    }

    var body: some View {
        let entries = entries
        NavigationStack {
            Form {
                Section {
                    Picker("Période", selection: Binding(get: { chosen }, set: { year = $0 })) {
                        ForEach(years, id: \.self) { Text(String($0)).tag($0) }
                        if years.count > 1 { Text("Tout").tag(0) }
                    }
                    ValueRow(value: Fmt.euros(entries.map(\.amount).reduce(.zero, +)), bold: true) {
                        Text("\(entries.count) encaissement\(entries.count > 1 ? "s" : "")")
                    }
                    .accessibilityIdentifier("export-total")
                }
                .listRowBackground(Theme.card)
                Section {
                    row("PDF", "À imprimer ou à envoyer", "doc.richtext", files?.pdf)
                    row("CSV", "Pour Excel ou Numbers", "tablecells", files?.csv)
                } footer: {
                    Text(hasFailed ? "Le fichier n'a pas pu être créé. Vérifie qu'il reste de la place sur ton iPhone."
                         : "Un livre des recettes indique aussi le client et le numéro de facture : note-les dans le libellé.")
                        .foregroundStyle(hasFailed ? Theme.reached : Theme.secondary)
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Livre des recettes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer", systemImage: "xmark") { dismiss() }
                }
            }
            .task(id: entries) { write(entries) }
        }
    }

    @ViewBuilder
    private func row(_ title: String, _ detail: String, _ symbol: String, _ file: URL?) -> some View {
        let label = HStack(spacing: 14) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Theme.accent).frame(width: iconWidth)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.medium)
                Text(detail).font(.footnote).foregroundStyle(Theme.secondary)
            }
            Spacer()
            Image(systemName: "square.and.arrow.up").foregroundStyle(Theme.accent)
        }
        .foregroundStyle(Color.primary)
        .contentShape(Rectangle())
        if let file {
            ShareLink(item: file, preview: SharePreview(file.deletingPathExtension().lastPathComponent)) { label }
                .accessibilityLabel("Partager en \(title)")
                .accessibilityIdentifier("partager-\(title)")
        } else {
            label.opacity(0.5)
        }
    }

    /// Les deux fichiers, dans le dossier temporaire de l'app : iOS le vide tout seul.
    private func write(_ entries: [BookEntry]) {
        files = nil
        hasFailed = false
        let folder = URL.temporaryDirectory.appending(path: "export", directoryHint: .isDirectory)
        let name = "Livre des recettes " + (chosen == 0 ? "complet" : String(chosen))
        let written = Files(pdf: folder.appending(path: "\(name).pdf"), csv: folder.appending(path: "\(name).csv"))
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try ReceiptsBookPDF(period: period, entries: entries, today: today).data().write(to: written.pdf, options: .atomic)
            try Data(ReceiptsBook.csv(entries).utf8).write(to: written.csv, options: .atomic)
            files = written
        } catch {
            hasFailed = true
        }
    }
}
