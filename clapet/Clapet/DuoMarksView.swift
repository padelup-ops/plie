import SwiftUI

// MARK: - Le carnet du Duo (l'écran)
//
// Réglages › Carnet du Duo. Une idée de la boîte à idées : noter quand une bosse est apparue dans le pli, quand
// l'écran s'est fissuré, quand le film a été changé… Chaque repère garde sa date et le nombre de plis de ce jour-là.

extension DuoMark.Kind {
    var title: Text {
        switch self {
        case .crease: return Text("Bump or mark in the crease")
        case .crack: return Text("Crack or dead pixels")
        case .protector: return Text("New screen protector")
        case .repair: return Text("Repair or replacement")
        case .drop: return Text("Drop or impact")
        case .other: return Text("Something else")
        }
    }
}

struct DuoMarksView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(ClapetModel.self) private var model
    @State private var marks = DuoLog.load()
    @State private var adding = false
    @State private var editing: DuoMark?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 10) {
                        Image(systemName: "book.closed.fill")
                            .font(.largeTitle)
                            .foregroundStyle(Color.dfAccent)
                        Text("Note what happens to your Duo: a bump in the crease, a crack, a new screen protector, a repair.")
                            .font(.headline)
                        Text("Foldly keeps the date and your fold count at that moment.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                    Button { adding = true } label: {
                        Label { Text("Add a mark") } icon: { Image(systemName: "plus") }
                    }
                }
                if !marks.isEmpty {
                    Section {
                        ForEach(marks) { mark in
                            Button { editing = mark } label: {
                                DuoMarkRow(mark: mark, total: model.stats.totalCloses)
                            }
                            .buttonStyle(.plain)
                        }
                        .onDelete { offsets in
                            var all = marks
                            all.remove(atOffsets: offsets)
                            store(all)
                        }
                    }
                }
            }
            .navigationTitle(Text("Duo logbook"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { dismiss() } label: { Text("Done") }
                }
            }
        }
        .tint(.dfAccent)
        .sheet(isPresented: $adding) {
            DuoMarkForm(stats: model.stats, existing: nil) { store(DuoLog.put($0, in: marks)) }
        }
        .onAppear {
            // Mode démo (captures) : un carnet d'exemple, jamais enregistré ; « -screen markNew » ouvre la fiche.
            guard Demo.seeded else { return }
            marks = Self.demoMarks(model.stats)
            if Demo.screen == "markNew" { adding = true }
        }
        .sheet(item: $editing) { mark in
            DuoMarkForm(stats: model.stats, existing: mark) { store(DuoLog.put($0, in: marks)) } onDelete: {
                store(marks.filter { $0.id != mark.id })
            }
        }
    }

    private func store(_ list: [DuoMark]) {
        marks = DuoLog.sorted(list)
        if !Demo.seeded { DuoLog.save(marks) }
    }

    /// Le carnet d'exemple du mode démo.
    static func demoMarks(_ stats: ClapetStats) -> [DuoMark] {
        let now = Date()
        func mark(_ back: Int, _ kind: DuoMark.Kind, _ note: String) -> DuoMark {
            DuoLog.make(kind: kind, date: Calendar.current.date(byAdding: .day, value: -back, to: now) ?? now, note: note, stats: stats, now: now)
        }
        let fr = Locale.preferredLanguages.first?.hasPrefix("fr") == true
        return DuoLog.sorted([mark(5, .crease, fr ? "Petite bosse en haut du pli" : "Small bump near the top of the crease"),
                              mark(19, .protector, ""),
                              mark(38, .drop, fr ? "Glissé du canapé, rien de cassé" : "Slipped off the couch, no damage")])
    }
}

/// Un repère : ce qui s'est passé, la note, la date, le nombre de plis ce jour-là et depuis.
struct DuoMarkRow: View {
    let mark: DuoMark
    let total: Int

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: mark.kind.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 32, height: 32)
                .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.dfAccent.gradient))
            VStack(alignment: .leading, spacing: 3) {
                mark.kind.title
                    .font(.body.weight(.semibold))
                if !mark.note.isEmpty {
                    Text(verbatim: mark.note)
                        .font(.subheadline)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(mark.date, format: .dateTime.day().month(.abbreviated).year())
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Text("At \(FoldUnit.shown(mark.folds)) folds · \(FoldUnit.shown(max(0, total - mark.folds))) since")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Noter un repère, ou en corriger un.
struct DuoMarkForm: View {
    @Environment(\.dismiss) private var dismiss
    let stats: ClapetStats
    let existing: DuoMark?
    var onSave: (DuoMark) -> Void
    var onDelete: (() -> Void)?

    @State private var kind: DuoMark.Kind
    @State private var date: Date
    @State private var note: String

    init(stats: ClapetStats, existing: DuoMark?, onSave: @escaping (DuoMark) -> Void, onDelete: (() -> Void)? = nil) {
        self.stats = stats
        self.existing = existing
        self.onSave = onSave
        self.onDelete = onDelete
        _kind = State(initialValue: existing?.kind ?? .crease)
        _date = State(initialValue: existing?.date ?? Date())
        _note = State(initialValue: existing?.note ?? "")
    }

    private var draft: DuoMark {
        DuoLog.make(existing, kind: kind, date: date, note: note, stats: stats)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker(selection: $kind) {
                        ForEach(DuoMark.Kind.allCases) { k in
                            Label { k.title } icon: { Image(systemName: k.symbol) }.tag(k)
                        }
                    } label: {
                        Text("What happened?")
                    }
                    .pickerStyle(.inline)
                }
                Section {
                    DatePicker(selection: $date, in: ...Date(), displayedComponents: .date) {
                        Text("When?")
                    }
                    LabeledContent {
                        Text(verbatim: "\(FoldUnit.shown(draft.folds))").monospacedDigit()
                    } label: {
                        Text("Total folds at that date")
                    }
                }
                Section {
                    TextField(text: $note, axis: .vertical) {
                        Text("Note (optional)")
                    }
                    .lineLimit(1...4)
                }
                if let onDelete {
                    Section {
                        Button(role: .destructive) {
                            onDelete()
                            dismiss()
                        } label: {
                            Text("Delete this mark")
                        }
                    }
                }
            }
            .navigationTitle(existing == nil ? Text("New mark") : Text("Edit the mark"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text("Cancel") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        onSave(draft)
                        dismiss()
                    } label: {
                        Text("Save")
                    }
                }
            }
        }
        .tint(.dfAccent)
    }
}
