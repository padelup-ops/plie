import ReserveEngine
import SwiftData
import SwiftUI

/// Ajouter ou modifier un encaissement. Un seul écran : le montant, son partage en direct, le pavé.
struct IncomeEditor: View {
    /// Ce qui vient d'être enregistré, et le seuil passé s'il y en a un.
    struct Saved {
        let split: Split
        let day: Day
        let alert: ThresholdAlert?
    }

    /// L'encaissement à modifier, nil pour un nouveau.
    let income: Income?
    let onSave: (Saved) -> Void

    @Environment(Preferences.self) private var preferences
    @Environment(Store.self) private var store
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.today) private var today
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.verticalSizeClass) private var heightClass
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var input = AmountInput()
    @State private var day = Today.current
    @State private var label = ""
    @State private var activity: Activity?
    @State private var payment: PaymentMethod?
    @State private var refusals = 0
    @State private var keystrokes = 0
    @State private var isFilled = false
    @State private var paywall: PaywallReason?
    @FocusState private var isLabelFocused: Bool
    @Query private var incomes: [Income]

    init(income: Income?, onSave: @escaping (Saved) -> Void) {
        self.income = income
        self.onSave = onSave
    }

    private var isMixed: Bool { preferences.isMixed && store.isPro }

    /// Le choix du type n'apparaît qu'en mode mixte, ou si cet encaissement en porte déjà un.
    private var choosesActivity: Bool { isMixed || income?.activity != nil }

    /// Ce qu'il reste de gratuit pour le mois choisi. Nil sans limite : avec Pro, ou si l'encaissement y est déjà noté.
    private var remaining: Int? {
        if store.isPro { return nil }
        if let income, income.day.year == day.year, income.day.month == day.month { return nil }
        return FreePlan.remaining(inMonthOf: day, noted: incomes.map(\.day))
    }

    private var receipt: Receipt {
        Receipt(amount: input.amount, day: day, activity: activity ?? preferences.profile.activity)
    }

    var body: some View {
        let split = preferences.engine.split(receipt)
        NavigationStack {
            Group {
                if heightClass == .compact {
                    HStack(spacing: 0) {
                        content(split)
                        ScrollView { panel(split) }.frame(maxWidth: 380).scrollBounceBehavior(.basedOnSize)
                    }
                } else {
                    VStack(spacing: 0) {
                        content(split)
                        panel(split)
                    }
                }
            }
            .background(Theme.background)
            .navigationTitle(income == nil ? "Encaissement" : "Modifier")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Annuler") { dismiss() } }
            }
            .sensoryFeedback(.selection, trigger: keystrokes)
            .sensoryFeedback(.error, trigger: refusals)
            .onAppear(perform: fill)
            .sheet(item: $paywall, onDismiss: { if store.isPro { save(split) } }) { PaywallView(reason: $0) }
        }
    }

    // MARK: Le montant et son partage

    private func content(_ split: Split) -> some View {
        ScrollView {
            VStack(spacing: 16) {
                AmountDisplay(input: input, refusals: refusals)
                if !typeSize.isAccessibilitySize { labelField }
                if let remaining, remaining < 3 {
                    Text(remainingText(remaining)).font(.footnote).foregroundStyle(Theme.secondary)
                        .multilineTextAlignment(.center)
                        .accessibilityIdentifier("reste-gratuit")
                }
                Card {
                    if split.amount > .zero {
                        PromiseText(split: split, start: "Sur ces")
                            .font(.system(.title3, design: .rounded, weight: .semibold))
                            .contentTransition(.numericText())
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("promesse")
                        SplitBar(split: split)
                        Breakdown(split: split, engine: preferences.engine, receipt: receipt)
                        if !preferences.profile.paysIncomeTaxAtSource {
                            Text("L'impôt sur le revenu n'est pas compté.").font(.footnote).foregroundStyle(Theme.secondary)
                        }
                    } else {
                        Text("Tape le montant reçu : ton partage s'affiche ici.").foregroundStyle(Theme.secondary)
                        SplitBar(split: split)
                    }
                }
                // En très grand texte, le partage passe avant le libellé : il doit se lire sans défiler.
                if typeSize.isAccessibilitySize { labelField }
            }
            .padding(16)
            .frame(maxWidth: Theme.maxWidth)
            .frame(maxWidth: .infinity)
            .animation(reduceMotion ? nil : .snappy(duration: 0.3), value: split)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
    }

    private func remainingText(_ remaining: Int) -> String {
        let month = Fmt.of(Fmt.month(day))
        switch remaining {
        case 0: return "Tes \(FreePlan.incomesPerMonth) encaissements gratuits \(month) sont utilisés. Le calcul reste gratuit."
        case 1: return "C'est ton dernier encaissement gratuit \(month)."
        default: return "Il te reste \(remaining) encaissements gratuits \(month)."
        }
    }

    private var labelField: some View {
        TextField("Libellé", text: $label, prompt: Text("Ajouter un libellé").foregroundStyle(Theme.secondary))
            .multilineTextAlignment(.center)
            .submitLabel(.done)
            .focused($isLabelFocused)
            .accessibilityLabel("Libellé, facultatif")
            .accessibilityIdentifier("libelle")
    }

    // MARK: La date, le paiement, le pavé

    private func panel(_ split: Split) -> some View {
        VStack(spacing: 10) {
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    DatePicker("Date", selection: Binding(get: { day.date() }, set: { day = Day($0) }),
                               in: Day.firstDay(ofMonth: 1, year: Copy.firstYear).date()...today.date(), displayedComponents: .date)
                        .labelsHidden()
                    if choosesActivity {
                        chip(activity?.name ?? "Activité", symbol: "briefcase", label: "Activité") {
                            Picker("Activité", selection: $activity) {
                                ForEach(Activity.allCases, id: \.self) { Text($0.name).tag(Activity?.some($0)) }
                            }
                        }
                    }
                    chip(payment?.name ?? "Paiement", symbol: "creditcard", label: "Mode de paiement") {
                        Picker("Paiement", selection: $payment) {
                            Text("Non précisé").tag(PaymentMethod?.none)
                            ForEach(PaymentMethod.allCases) { Text($0.name).tag(PaymentMethod?.some($0)) }
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            if !isLabelFocused {
                AmountPad(press: press)
            }
            Button(income == nil ? "Ajouter" : "Enregistrer") { save(split) }
                .buttonStyle(MainButtonStyle())
                .disabled(split.amount == .zero)
                .accessibilityIdentifier("enregistrer")
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .frame(maxWidth: Theme.maxWidth)
    }

    private func chip(_ title: String, symbol: String, label: String, @ViewBuilder menu: () -> some View) -> some View {
        Menu(content: menu) {
            Label(title, systemImage: symbol)
                .lineLimit(1)
                .foregroundStyle(Color.primary)
                .padding(.horizontal, 14)
                .frame(minHeight: 44)
                .background(Theme.card, in: Capsule())
        }
        .accessibilityLabel(label)
        .accessibilityValue(title)
    }

    private func press(_ key: AmountPad.Key) {
        let accepted: Bool
        switch key {
        case .digit(let digit): accepted = input.type(digit: digit)
        case .comma: accepted = input.typeComma()
        case .erase: accepted = input.erase()
        }
        if accepted { keystrokes += 1 } else { refusals += 1 }
    }

    // MARK: Lecture et enregistrement

    private func fill() {
        guard !isFilled else { return }   // onAppear revient après un menu : ne pas effacer la saisie
        isFilled = true
        activity = isMixed ? preferences.profile.activity : nil
        if let income {
            input = AmountInput(amount: income.amount)
            day = income.day
            label = income.label
            activity = income.activity ?? activity
            payment = income.payment
        } else {
            day = today
            input = Demo.typedAmount ?? input
        }
    }

    private func save(_ split: Split) {
        if remaining == 0 { return paywall = .monthFull(day) }
        let label = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let alert = thresholdAlert()   // avant d'enregistrer : il compare les deux
        if let income {
            income.amount = split.amount
            income.day = day
            income.label = label
            income.activity = activity
            income.payment = payment
        } else {
            context.insert(Income(amount: split.amount, day: day, label: label, activity: activity, payment: payment))
        }
        try? context.save()
        preferences.hasCalculated = true
        onSave(Saved(split: split, day: day, alert: alert))
        dismiss()
    }

    /// Les alertes de seuils font partie de Pro.
    private func thresholdAlert() -> ThresholdAlert? {
        guard store.isPro else { return nil }
        let others = incomes.filter { $0 !== income }.map { $0.receipt(for: preferences.profile) }
        let before = income.map { others + [$0.receipt(for: preferences.profile)] } ?? others
        return ThresholdAlert(preferences.engine.crossedThresholds(from: before, to: others + [receipt], year: day.year), year: day.year)
    }
}

/// Le montant en cours de saisie. Rétrécit quand il s'allonge, et secoue la tête quand une touche est refusée.
private struct AmountDisplay: View {
    let input: AmountInput
    let refusals: Int
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 60
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shakes = !reduceMotion
        Text("\(input.display)\u{00A0}€")
            .font(.system(size: min(size, 72), weight: .bold, design: .rounded))
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.4)
            .foregroundStyle(input.text.isEmpty ? Theme.secondary : Color.primary)
            .contentTransition(.numericText())
            .padding(.horizontal, 12)
            .background(input.replacesOnNextKey ? Theme.accent.opacity(0.16) : .clear, in: RoundedRectangle(cornerRadius: 14))
            .animation(reduceMotion ? nil : .snappy(duration: 0.25), value: input)
            .keyframeAnimator(initialValue: 0.0, trigger: refusals) { text, x in
                text.offset(x: shakes ? x : 0)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(9, duration: 0.06)
                    CubicKeyframe(-8, duration: 0.08)
                    CubicKeyframe(5, duration: 0.07)
                    CubicKeyframe(0, duration: 0.08)
                }
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Montant encaissé")
            .accessibilityValue("\(input.display) €")
            .accessibilityAddTraits(.updatesFrequently)
            .accessibilityIdentifier("montant")
    }
}

/// Le pavé : les chiffres, la virgule, effacer. Garder le doigt sur effacer continue d'effacer.
private struct AmountPad: View {
    enum Key { case digit(Int), comma, erase }
    let press: (Key) -> Void

    var body: some View {
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            ForEach([1, 4, 7], id: \.self) { first in
                GridRow { ForEach(first..<first + 3, id: \.self) { digit($0) } }
            }
            GridRow {
                button("Virgule", .comma) { Text(verbatim: ",") }
                digit(0)
                button("Effacer", .erase) { Image(systemName: "delete.left") }.buttonRepeatBehavior(.enabled)
            }
        }
    }

    private func digit(_ value: Int) -> some View {
        button("\(value)", .digit(value)) { Text(verbatim: "\(value)") }
    }

    private func button(_ name: String, _ key: Key, @ViewBuilder label: () -> some View) -> some View {
        Button { press(key) } label: {
            label()
                .font(.system(.title2, design: .rounded, weight: .medium))
                .foregroundStyle(Color.primary)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(name)
        .accessibilityAddTraits(.isKeyboardKey)
        .accessibilityIdentifier("touche-\(name)")
    }
}
