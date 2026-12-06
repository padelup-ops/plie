import SwiftUI

/// « Noms à mettre en majuscule » : des prénoms (Mom, Brody…) écrits avec leur majuscule, sans jamais être proposés
/// dans la barre de suggestions. On colle une liste séparée par des virgules ou des retours à la ligne.
struct CapitalNamesView: View {
    @Environment(SettingsModel.self) private var model
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        @Bindable var m = model
        List {
            Section {
                TextEditor(text: $text)
                    .frame(minHeight: 160)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
                    .focused($focused)
            } header: {
                Text("Names, separated by commas")
            } footer: {
                Text("Foldboard writes these names with their capital letter when you type them in lowercase (brody → Brody). Words with a capital inside, like iPhone or eBay, are kept exactly as written, even at the start of a sentence. Unlike My words, they never show up in the suggestion bar.")
            }
            Section {
                Button("Save") {
                    m.settings.capitalNames = Self.parse(text)
                    text = m.settings.capitalNames.joined(separator: ", ")
                    focused = false
                }
                .disabled(Self.parse(text) == m.settings.capitalNames)
            }
        }
        .navigationTitle(Text("Names to capitalize"))
        .onAppear { text = model.settings.capitalNames.joined(separator: ", ") }
    }

    /// Une liste collée : virgules, points-virgules ou retours à la ligne ; chaque nom prend sa majuscule ; sans doublons.
    static func parse(_ s: String) -> [String] {
        var seen = Set<String>(), out: [String] = []
        for raw in s.split(whereSeparator: { $0 == "," || $0 == ";" || $0 == "\n" }) {
            let w = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard w.count >= 2, w.allSatisfy({ $0.isLetter || $0 == "-" || $0 == "'" || $0 == "’" }) else { continue }
            // Une capitale quelque part (iPhone, eBay, AFK) : gardé tel quel. Tout en minuscules : la première prend sa capitale.
            let n = w.contains(where: { $0.isUppercase }) ? w : w.prefix(1).uppercased() + w.dropFirst()
            if seen.insert(n.lowercased()).inserted { out.append(n) }
        }
        return out
    }
}
