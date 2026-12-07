import SwiftUI

/// Les mots retirés de la barre de suggestions (appui long sur une suggestion), avec de quoi les rétablir (Brett).
struct RemovedWordsView: View {
    @Environment(SettingsModel.self) private var model
    @State private var confirmAll = false

    var body: some View {
        @Bindable var m = model
        List {
            if m.settings.hiddenWords.isEmpty {
                Section {
                    Text("No removed words yet. Press and hold a word in the suggestion bar to stop it from being suggested.")
                        .foregroundStyle(.secondary)
                }
            } else {
                Section {
                    ForEach(m.settings.hiddenWords.sorted(), id: \.self) { w in
                        HStack {
                            Text(verbatim: w)
                            Spacer()
                            Button("Restore") { m.settings.hiddenWords.removeAll { $0 == w } }
                                .buttonStyle(.borderless)
                        }
                    }
                    .onDelete { idx in
                        let sorted = m.settings.hiddenWords.sorted()
                        let gone = Set(idx.map { sorted[$0] })
                        m.settings.hiddenWords.removeAll { gone.contains($0) }
                    }
                } footer: {
                    Text("These words are never suggested. Restore one to see it in the suggestion bar again.")
                }
                Section {
                    Button("Restore all", role: .destructive) { confirmAll = true }
                        .confirmationDialog("Restore all removed words?", isPresented: $confirmAll, titleVisibility: .visible) {
                            Button("Restore all", role: .destructive) { m.settings.hiddenWords = [] }
                        }
                }
            }
        }
        .navigationTitle(Text("Removed suggestions"))
    }
}
