import SwiftUI

// L'objectif : ce pour quoi le porte-monnaie se remplit. Atteint, on en choisit un autre et le porte-monnaie repart vide ;
// l'argent déjà mis de côté reste compté.

struct GoalView: View {
    @Environment(PactStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var amount = 400.0
    @State private var paywall = false
    @FocusState private var typing: Bool

    private var now: Date { Clock.now }
    private var reached: Bool { store.state.goalProgress(now) >= 1 }
    private var valid: Bool { !name.trimmingCharacters(in: .whitespaces).isEmpty && amount >= 1 }
    private var changed: Bool { name != store.state.goalName || amount != store.state.goalAmount }
    /// L'objectif est atteint et en lancer un autre demande PouchPact Premium (changer un objectif en cours reste gratuit).
    private var gated: Bool { reached && !store.state.has(.nextGoal) }

    var body: some View {
        let s = store.state
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(reached ? "Next goal" : "Your goal").font(.system(size: 28, weight: .semibold)).tracking(-0.7)
                    Spacer()
                    RoundButton(icon: "xmark", label: "Close", size: 44) { dismiss() }
                }
                Text(progress(s))
                    .font(.system(size: 17)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                gauge(s).padding(.top, 18)

                VStack(spacing: 0) {
                    TextField("What are you saving for?", text: $name)
                        .font(.system(size: 17)).focused($typing).submitLabel(.done)
                        .padding(.horizontal, 20).frame(height: 56)
                    Rectangle().fill(Look.hair).frame(height: 1).padding(.leading, 20)
                    AmountRow(amount: $amount)
                }
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Look.button))
                .padding(.top, 26)

                Text("Ideas").font(.system(size: 15, weight: .medium)).foregroundStyle(Look.grey).padding(.top, 24)
                VStack(spacing: 8) {
                    ForEach(GoalPreset.all) { g in
                        Button {
                            typing = false
                            Feel.press(0.4)
                            withAnimation(.smooth(duration: 0.2)) { name = g.name; amount = g.amount }
                        } label: {
                            HStack(spacing: 14) {
                                Image(systemName: g.icon).font(.system(size: 18, weight: .medium)).frame(width: 28)
                                Text(g.name).font(.system(size: 17, weight: .medium))
                                Spacer()
                                Text(PactFormat.dollars(g.amount)).font(.system(size: 17)).foregroundStyle(Look.grey).monospacedDigit()
                            }
                            .foregroundStyle(Look.ink)
                            .padding(.horizontal, 20).frame(height: 54)
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(name == g.name && amount == g.amount ? Look.ink : Look.hair, lineWidth: name == g.name && amount == g.amount ? 1.6 : 1))
                            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        }
                        .buttonStyle(Press())
                    }
                }
                .padding(.top, 10)

                Button(gated ? "Start it with \(Brand.plusShort)" : reached ? "Start this goal" : "Save goal") {
                    if gated { paywall = true } else { save() }
                }
                .buttonStyle(BlackCapsule(width: 260))
                .disabled(!gated && (!valid || (!changed && !reached)))
                .frame(maxWidth: .infinity)
                .padding(.top, 28)
                if gated {
                    Text("Starting a new goal after a finished one is part of \(Brand.plus). Your savings keep counting either way.")
                        .font(.system(size: 14)).foregroundStyle(Look.grey)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                        .multilineTextAlignment(.center)
                        .padding(.top, 12)
                }
                Text("The date is arithmetic from your own numbers, if you stick to your plan. It is not a promise.")
                    .font(.system(size: 13)).foregroundStyle(Look.faint)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .multilineTextAlignment(.center)
                    .padding(.top, 12)
            }
            .padding(.horizontal, 24)
            .padding(.top, 34)
            .padding(.bottom, 30)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Look.paper)
        .foregroundStyle(Look.ink)
        .sheet(isPresented: $paywall) { Sheets(sheet: .plus) }
        .onAppear {
            name = reached ? "" : store.state.goalName
            amount = store.state.goalAmount
        }
    }

    private func progress(_ s: PactState) -> String {
        if reached { return "You filled the pouch for \(s.goalName). Pick what comes next: the pouch starts empty again, your total savings keep counting." }
        let line = "\(PactFormat.money(s.goalSaved(now))) of \(PactFormat.dollars(s.goalAmount)) for \(s.goalName)."
        guard let date = s.goalDate(now) else { return line }
        return line + " On track for \(date.formatted(.dateTime.month(.abbreviated).day()))."
    }

    private func gauge(_ s: PactState) -> some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Look.button)
                Capsule().fill(Look.ink).frame(width: max(12, geo.size.width * s.goalProgress(now)))
            }
        }
        .frame(height: 12)
        .accessibilityLabel("\(Int(s.goalProgress(now) * 100)) percent of your goal")
    }

    private func save() {
        Feel.success()
        let n = name.trimmingCharacters(in: .whitespaces), a = amount
        store.update { $0.nextGoal(n, a, Clock.now) }
        dismiss()
    }
}
