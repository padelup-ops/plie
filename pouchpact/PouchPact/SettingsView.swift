import SwiftUI

// Les réglages : l'habitude de départ, les sons, recommencer, tout effacer.

struct SettingsView: View {
    @Environment(PactStore.self) private var store
    @Environment(DuoEngine.self) private var duo
    @Environment(\.dismiss) private var dismiss
    @AppStorage("sounds") private var sounds = true
    @State private var restarting = false
    @State private var erasing = false
    @State private var privacy = false

    private func setting<T>(_ key: WritableKeyPath<PactState, T>) -> Binding<T> {
        Binding(get: { store.state[keyPath: key] }, set: { new in store.update { $0[keyPath: key] = new } })
    }

    var body: some View {
        let s = store.state
        NavigationStack {
            Form {
                Section {
                    Stepper(value: setting(\.pouchesPerDay), in: 1...40) {
                        LabeledContent("Pouches a day, before", value: "\(s.pouchesPerDay)")
                    }
                    Stepper(value: setting(\.canPrice), in: 1...25, step: 0.25) {
                        LabeledContent("Price of a can", value: String(format: "$%.2f", s.canPrice))
                    }
                    Stepper(value: setting(\.pouchesPerCan), in: 5...30) {
                        LabeledContent("Pouches per can", value: "\(s.pouchesPerCan)")
                    }
                } header: { Text("Your habit") } footer: {
                    Text("\(PactFormat.money(s.pricePerPouch)) a pouch, \(PactFormat.money(s.dailySpend)) a day. Changing these recalculates your savings from day one.")
                }
                Section { Toggle("Sounds", isOn: Binding(get: { sounds }, set: { sounds = $0; Feel.sounds = $0 })) }
                Section {
                    Button("Restart my pact from today") { restarting = true }
                    Button("Erase everything", role: .destructive) { erasing = true }
                } header: { Text("Data") } footer: { Text("\(Brand.storage) \(Brand.privacy)") }
                Section {
                    Button("Privacy") { privacy = true }
                    if let terms = PaywallView.terms { Link("Terms of Use", destination: terms) }
                }
                Section {
                    LabeledContent("Version", value: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0")
                } footer: {
                    Text(Brand.disclaimer + " If you have questions about nicotine or your health, talk to a healthcare professional.")
                        .padding(.top, 6)
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(white: 0.955))
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $privacy) {
                PrivacyView().presentationDragIndicator(.visible).environment(\.colorScheme, .light)
            }
            .alert("Restart your pact from today?", isPresented: $restarting) {
                Button("Restart", role: .destructive) {
                    store.update { $0.begin(Clock.now) }
                    store.forgetUndo()
                    dismiss()
                }
                Button("Keep going", role: .cancel) {}
            } message: { Text("Your savings, streak and history go back to zero. Your habit, goal and plan are kept.") }
            .alert("Erase everything?", isPresented: $erasing) {
                Button("Erase", role: .destructive) {
                    dismiss()
                    // Le duo se quitte aussi dans iCloud : le partenaire ne garde pas une fiche figée.
                    duo.leave()
                    store.startOver()
                }
                Button("Keep", role: .cancel) {}
            } message: { Text(store.state.duo == nil ? "This removes your pact from this iPhone. It cannot be undone."
                                                       : "This removes your pact from this iPhone and ends your duo. It cannot be undone.") }
        }
        .tint(Look.ink)
    }
}
