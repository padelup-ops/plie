import SwiftUI

// L'installation, en moins d'une minute : combien de sachets, le prix de la boîte, l'objectif, arrêt net ou réduction.
// Chaque écran a déjà une réponse raisonnable : cinq touchers suffisent.

/// Les objectifs proposés.
struct GoalPreset: Identifiable, Equatable {
    var name: String
    var amount: Double
    var icon: String
    var id: String { name }

    static let all = [
        GoalPreset(name: "New sneakers", amount: 150, icon: "shoe"),
        GoalPreset(name: "Weekend trip", amount: 400, icon: "airplane"),
        GoalPreset(name: "Game console", amount: 500, icon: "gamecontroller"),
        GoalPreset(name: "New phone", amount: 900, icon: "iphone"),
    ]
}

struct OnboardingView: View {
    @Environment(PactStore.self) private var store
    @State private var step = Launch.step
    @State private var draft = PactState()
    @State private var custom = false
    @State private var customName = ""
    @State private var customAmount = 250.0
    @State private var forward = true
    @FocusState private var typing: Bool

    private let last = 4

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                header
                ScrollView {
                    page(geo.size.width)
                        .padding(.horizontal, 24)
                        .padding(.top, 8)
                        .padding(.bottom, 24)
                        .frame(maxWidth: 560)
                        .frame(maxWidth: .infinity)
                        .id(step)
                        .transition(.asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                                                removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
                footer
            }
        }
        .background(Look.paper.ignoresSafeArea())
        .foregroundStyle(Look.ink)
    }

    // MARK: Le haut et le bas

    private var header: some View {
        HStack {
            RoundButton(icon: "chevron.left", label: "Back", size: 44) { go(step - 1) }
                .opacity(step > 0 ? 1 : 0)
                .disabled(step == 0)
            Spacer()
            HStack(spacing: 6) {
                ForEach(0...last, id: \.self) { i in
                    Capsule().fill(i == step ? Look.ink : Look.hair).frame(width: i == step ? 22 : 7, height: 7)
                }
            }
            .accessibilityHidden(true)
            Spacer()
            Color.clear.frame(width: 44, height: 44)
        }
        .padding(.horizontal, 20)
        .padding(.top, 6)
        .frame(height: 56)
    }

    private var footer: some View {
        VStack(spacing: 10) {
            Button(step == 0 ? "Get started" : step == last ? "Start my pact" : "Continue") { next() }
                .buttonStyle(BlackCapsule(width: 260))
                .disabled(!ready)
            Text(step == last ? Brand.shortDisclaimer : step == 0 ? Brand.privacy : " ")
                .font(.system(size: 13)).foregroundStyle(Look.faint)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
        .padding(.top, 10)
        .padding(.bottom, 10)
    }

    private var ready: Bool {
        if step == 3 && custom { return !customName.trimmingCharacters(in: .whitespaces).isEmpty && customAmount >= 1 }
        return true
    }

    private func go(_ to: Int) {
        guard (0...last).contains(to) else { return }
        typing = false
        forward = to > step
        Feel.press(0.4)
        withAnimation(.smooth(duration: 0.35)) { step = to }
    }

    private func next() {
        guard step == last else { go(step + 1); return }
        var s = draft
        if custom {
            s.goalName = customName.trimmingCharacters(in: .whitespaces)
            s.goalAmount = customAmount
        }
        s.weekly = PactState.suggestedPlan(for: s.pouchesPerDay)
        var generator = SystemRandomNumberGenerator()
        s.inviteCode = PactState.newInviteCode(using: &generator)
        s.begin(Clock.now)
        Feel.success()
        store.replace(s)
    }

    // MARK: Les pages

    @ViewBuilder
    private func page(_ width: CGFloat) -> some View {
        switch step {
        case 0: welcome(width)
        case 1: perDay
        case 2: price
        case 3: goal
        default: mode
        }
    }

    private func title(_ text: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(text)
                .font(.system(size: 34, weight: .semibold)).tracking(-1)
                .fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .font(.system(size: 17)).foregroundStyle(Look.grey)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func welcome(_ width: CGFloat) -> some View {
        VStack(spacing: 0) {
            PurseStill(cents: 18_743, top: 20, full: 22, width: min(Double(width) - 120, 250))
                .padding(.top, 4)
            title("Quit pouches.\nWatch the money pile up.",
                  "Every pouch you skip drops real money into your purse, toward something you actually want. Go solo or make a pact with a friend.")
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 14) {
                point("dollarsign.circle", "Your savings, counted live to the cent")
                point("wind", "A 60-second SOS when a craving hits")
                point("person.2", "A duo pact by invite code")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 24)
            Text(Brand.disclaimer)
                .font(.system(size: 13)).foregroundStyle(Look.grey)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Look.button))
                .padding(.top, 24)
        }
    }

    private func point(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 18, weight: .medium)).frame(width: 26)
            Text(text).font(.system(size: 17))
        }
    }

    private var perDay: some View {
        VStack(spacing: 0) {
            title("How many pouches a day?", "An honest average is enough. You can change it later.")
            BigStepper(text: "\(draft.pouchesPerDay)", caption: draft.pouchesPerDay == 1 ? "pouch a day" : "pouches a day",
                       minus: { bump(\.pouchesPerDay, -1, 1...40) }, plus: { bump(\.pouchesPerDay, 1, 1...40) },
                       canMinus: draft.pouchesPerDay > 1, canPlus: draft.pouchesPerDay < 40)
                .padding(.top, 56)
            spend.padding(.top, 48)
        }
    }

    private var price: some View {
        VStack(spacing: 0) {
            title("What does a can cost you?", "Tax included, at the store where you usually buy.")
            BigStepper(text: String(format: "$%.2f", draft.canPrice), caption: "per can",
                       minus: { bumpPrice(-0.25) }, plus: { bumpPrice(0.25) },
                       canMinus: draft.canPrice > 1, canPlus: draft.canPrice < 25)
                .padding(.top, 56)
            HStack(spacing: 10) {
                Text("Pouches per can").font(.system(size: 17, weight: .medium))
                Spacer(minLength: 8)
                ForEach([15, 20, 24], id: \.self) { n in
                    Button {
                        Feel.press(0.4)
                        withAnimation(.smooth(duration: 0.2)) { draft.pouchesPerCan = n }
                    } label: {
                        Text("\(n)")
                            .font(.system(size: 17, weight: .medium)).monospacedDigit()
                            .foregroundStyle(draft.pouchesPerCan == n ? .white : Look.ink)
                            .frame(width: 48, height: 40)
                            .background(Capsule().fill(draft.pouchesPerCan == n ? Look.ink : Look.paper))
                    }
                    .buttonStyle(Press())
                    .accessibilityAddTraits(draft.pouchesPerCan == n ? .isSelected : [])
                }
            }
            .padding(.leading, 20).padding(.trailing, 9).frame(height: 58)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Look.button))
            .padding(.top, 40)
            spend.padding(.top, 16)
        }
    }

    /// Ce que l'habitude coûte : le chiffre qui donne envie de commencer.
    private var spend: some View {
        HStack(spacing: 0) {
            figure(PactFormat.money(draft.dailySpend), "a day")
            Rectangle().fill(Look.hair).frame(width: 1, height: 40)
            figure(PactFormat.dollars(draft.dailySpend * 30), "a month")
            Rectangle().fill(Look.hair).frame(width: 1, height: 40)
            figure(PactFormat.dollars(draft.yearlySpend), "a year")
        }
        .padding(.vertical, 18)
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Look.hair, lineWidth: 1))
        .accessibilityElement(children: .combine)
    }

    private func figure(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.system(size: 22, weight: .semibold)).tracking(-0.4).monospacedDigit()
                .contentTransition(.numericText()).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.system(size: 14)).foregroundStyle(Look.grey)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
    }

    private var goal: some View {
        VStack(spacing: 10) {
            title("What are you saving for?", "Your purse fills up toward it. Pick something you really want.")
                .padding(.bottom, 14)
            ForEach(GoalPreset.all) { g in
                ChoiceCard(chosen: !custom && draft.goalName == g.name && draft.goalAmount == g.amount) {
                    typing = false
                    Feel.press(0.4)
                    withAnimation(.smooth(duration: 0.2)) { custom = false; draft.goalName = g.name; draft.goalAmount = g.amount }
                } content: {
                    Image(systemName: g.icon).font(.system(size: 19, weight: .medium)).frame(width: 30)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(g.name).font(.system(size: 17, weight: .medium))
                        Text(reach(g.amount)).font(.system(size: 14)).foregroundStyle(Look.grey)
                    }
                    Spacer(minLength: 6)
                    Text(PactFormat.dollars(g.amount)).font(.system(size: 17, weight: .medium)).monospacedDigit()
                }
            }
            ChoiceCard(chosen: custom) {
                Feel.press(0.4)
                withAnimation(.smooth(duration: 0.2)) { custom = true }
                typing = true
            } content: {
                Image(systemName: "pencil").font(.system(size: 19, weight: .medium)).frame(width: 30)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Something else").font(.system(size: 17, weight: .medium))
                    Text("Name it and set the price").font(.system(size: 14)).foregroundStyle(Look.grey)
                }
            }
            if custom {
                VStack(spacing: 0) {
                    TextField("What is it?", text: $customName)
                        .font(.system(size: 17)).focused($typing).submitLabel(.done)
                        .padding(.horizontal, 20).frame(height: 56)
                    Rectangle().fill(Look.hair).frame(height: 1).padding(.leading, 20)
                    AmountRow(amount: $customAmount)
                }
                .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Look.button))
                .transition(.opacity)
            }
        }
    }

    /// « about 5 weeks » : le temps pour y arriver sans aucun sachet. Un calcul d'argent, pas une promesse.
    private func reach(_ amount: Double) -> String {
        guard draft.dailySpend > 0 else { return "" }
        return "about " + Self.duration(amount / draft.dailySpend) + " pouch-free"
    }

    static func duration(_ days: Double) -> String {
        let d = max(1, Int(days.rounded(.up)))
        if d < 14 { return d == 1 ? "1 day" : "\(d) days" }
        if d < 84 { return "\(Int((Double(d) / 7).rounded())) weeks" }
        return "\(Int((Double(d) / 30.4).rounded())) months"
    }

    private var mode: some View {
        VStack(spacing: 10) {
            title("How do you want to quit?", "Both work with the purse. You can switch at any time.")
                .padding(.bottom, 14)
            ChoiceCard(chosen: draft.mode == .coldTurkey) { pick(.coldTurkey) } content: {
                VStack(alignment: .leading, spacing: 5) {
                    Text("Cold turkey").font(.system(size: 20, weight: .semibold)).tracking(-0.3)
                    Text("Zero pouches from right now. If you slip, you log it in one tap: the streak restarts, your savings stay.")
                        .font(.system(size: 15)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                }
            }
            ChoiceCard(chosen: draft.mode == .taper) { pick(.taper) } content: {
                VStack(alignment: .leading, spacing: 5) {
                    Text("4-week taper").font(.system(size: 20, weight: .semibold)).tracking(-0.3)
                    Text("Step down week by week, then zero. Every pouch under your old habit still fills the purse.")
                        .font(.system(size: 15)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        ForEach(Array(PactState.suggestedPlan(for: draft.pouchesPerDay).enumerated()), id: \.offset) { i, n in
                            VStack(spacing: 1) {
                                Text("\(n)").font(.system(size: 17, weight: .semibold)).monospacedDigit()
                                Text("wk \(i + 1)").font(.system(size: 11)).foregroundStyle(Look.grey)
                            }
                            .frame(width: 44, height: 44)
                            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(draft.mode == .taper ? Look.paper : Look.button))
                        }
                        Text("a day").font(.system(size: 14)).foregroundStyle(Look.grey).padding(.leading, 2)
                    }
                    .padding(.top, 6)
                }
            }
            Text("The plan is yours to edit later. \(Brand.name) tracks what you tell it; it does not prescribe anything.")
                .font(.system(size: 13)).foregroundStyle(Look.faint)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 8)
        }
    }

    private func pick(_ m: QuitMode) {
        Feel.press(0.4)
        withAnimation(.smooth(duration: 0.2)) { draft.mode = m }
    }

    private func bump(_ key: WritableKeyPath<PactState, Int>, _ by: Int, _ range: ClosedRange<Int>) {
        Feel.press(0.4)
        withAnimation(.smooth(duration: 0.2)) { draft[keyPath: key] = min(max(draft[keyPath: key] + by, range.lowerBound), range.upperBound) }
    }

    private func bumpPrice(_ by: Double) {
        Feel.press(0.4)
        withAnimation(.smooth(duration: 0.2)) { draft.canPrice = min(max(((draft.canPrice + by) * 4).rounded() / 4, 1), 25) }
    }
}

/// Le prix d'un objectif : moins, le montant, plus. Le pas grandit avec la somme.
struct AmountRow: View {
    @Binding var amount: Double

    private func step(_ up: Bool) -> Double {
        let a = up ? amount : amount - 1
        return a < 100 ? 10 : a < 500 ? 25 : a < 2000 ? 50 : 250
    }

    var body: some View {
        HStack(spacing: 12) {
            Text("Price").font(.system(size: 17, weight: .medium))
            Spacer(minLength: 8)
            RoundButton(icon: "minus", label: "Lower price", size: 38) { set(amount - step(false)) }
            Text(PactFormat.dollars(amount))
                .font(.system(size: 20, weight: .semibold)).monospacedDigit()
                .contentTransition(.numericText())
                .frame(minWidth: 78)
            RoundButton(icon: "plus", label: "Higher price", size: 38) { set(amount + step(true)) }
        }
        .padding(.leading, 20).padding(.trailing, 12).frame(height: 62)
    }

    private func set(_ v: Double) {
        Feel.press(0.35)
        withAnimation(.smooth(duration: 0.2)) { amount = min(max(v, 10), 20_000) }
    }
}
