import ReserveEngine
import SwiftData
import SwiftUI

/// Ajouter ou modifier un encaissement. Le partage se calcule pendant la saisie.
struct IncomeEditor: View {
    /// L'encaissement à modifier, nil pour un nouveau.
    let income: Income?

    @Environment(Preferences.self) private var preferences
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.today) private var today
    @State private var text = ""
    @State private var day = Today.current
    @State private var label = ""
    @State private var activity: Activity?
    @State private var payment: PaymentMethod?
    @State private var saved = false
    @FocusState private var isAmountFocused: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var amountSize: CGFloat = 52

    private var amount: Money { Money(typed: text) ?? .zero }

    /// Le choix du type n'apparaît qu'en mode mixte, ou si cet encaissement en porte déjà un.
    private var choosesActivity: Bool { preferences.isMixed || income?.activity != nil }

    var body: some View {
        let engine = preferences.engine
        let receipt = Receipt(amount: amount, day: day, activity: activity ?? preferences.profile.activity)
        let split = engine.split(receipt)
        NavigationStack {
            Form {
                Section {
                    amountField.listRowSeparator(.hidden)
                    if amount > .zero {
                        VStack(alignment: .leading, spacing: 14) {
                            PromiseText(split: split, start: "Sur ces")
                                .font(.system(.title3, design: .rounded, weight: .semibold))
                                .fixedSize(horizontal: false, vertical: true)
                                .accessibilityIdentifier("promesse")
                            SplitBar(split: split)
                            Breakdown(split: split, engine: engine, receipt: receipt)
                            if !engine.profile.paysIncomeTaxAtSource {
                                Text("L'impôt sur le revenu n'est pas compté.").font(.footnote).foregroundStyle(Theme.secondary)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                }
                .listRowBackground(Theme.card)
                Section {
                    DatePicker("Date", selection: Binding(get: { day.date() }, set: { day = Day($0) }),
                               in: Day.firstDay(ofMonth: 1, year: Copy.firstYear).date()...today.date(), displayedComponents: .date)
                    if choosesActivity {
                        Picker("Activité", selection: $activity) {
                            ForEach(Activity.allCases, id: \.self) { Text($0.name).tag(Activity?.some($0)) }
                        }
                    }
                    TextField("Libellé (facultatif)", text: $label)
                        .accessibilityIdentifier("libelle")
                    Picker("Paiement", selection: $payment) {
                        Text("Non précisé").tag(PaymentMethod?.none)
                        ForEach(PaymentMethod.allCases) { Text($0.name).tag(PaymentMethod?.some($0)) }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .scrollDismissesKeyboard(.interactively)
            .navigationTitle(income == nil ? "Encaissement" : "Modifier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(income == nil ? "Ajouter" : "Enregistrer", action: save)
                        .disabled(amount == .zero)
                        .accessibilityIdentifier("enregistrer")
                }
            }
            .sensoryFeedback(.success, trigger: saved)
            .onAppear(perform: fill)
        }
    }

    private var amountField: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            TextField("0", text: $text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .focused($isAmountFocused)
                .accessibilityLabel("Montant encaissé en euros")
                .accessibilityIdentifier("montant")
                .onChange(of: text) { old, new in
                    // Une virgule seule est le début de « ,50 » ; tout le reste doit être un montant.
                    if !new.isEmpty, new != ",", new != ".", Money(typed: new) == nil { text = old }
                }
                .onReceive(NotificationCenter.default.publisher(for: UITextField.textDidBeginEditingNotification)) { note in
                    // Toucher un montant déjà rempli le sélectionne : ce qu'on tape le remplace.
                    guard let field = note.object as? UITextField, field.keyboardType == .decimalPad else { return }
                    DispatchQueue.main.async {
                        field.selectedTextRange = field.textRange(from: field.beginningOfDocument, to: field.endOfDocument)
                    }
                }
            Text("€").foregroundStyle(Theme.secondary).accessibilityHidden(true)
        }
        .font(.system(size: min(amountSize, 84), weight: .bold, design: .rounded))
        .minimumScaleFactor(0.5)
        .monospacedDigit()
        .frame(maxWidth: .infinity)
    }

    private func fill() {
        if let income {
            text = Fmt.typed(income.amount)
            day = income.day
            label = income.label
            activity = income.activity ?? (preferences.isMixed ? preferences.profile.activity : nil)
            payment = income.payment
        } else {
            day = today
            activity = preferences.isMixed ? preferences.profile.activity : nil
            isAmountFocused = true
            text = Demo.typedAmount ?? ""
        }
    }

    private func save() {
        let label = label.trimmingCharacters(in: .whitespacesAndNewlines)
        if let income {
            income.amount = amount
            income.day = day
            income.label = label
            income.activity = activity
            income.payment = payment
        } else {
            context.insert(Income(amount: amount, day: day, label: label, activity: activity, payment: payment))
        }
        try? context.save()
        saved = true
        dismiss()
    }
}
