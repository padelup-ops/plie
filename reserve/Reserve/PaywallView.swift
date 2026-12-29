import ReserveEngine
import SwiftUI

/// Ce qui a mené à l'écran d'abonnement : il en reprend les mots.
enum PaywallReason: Hashable, Identifiable {
    /// Une seule fois, après le premier encaissement noté.
    case firstCalculation
    /// Les encaissements gratuits de ce mois sont utilisés.
    case monthFull(Day)
    case mixed
    case history
    case reminders
    case export
    case settings

    var id: Self { self }

    var title: String {
        switch self {
        case .firstCalculation: return "Ton premier calcul est fait"
        case .monthFull(let day): return "Tu as utilisé tes \(FreePlan.incomesPerMonth) encaissements gratuits \(Fmt.of(Fmt.month(day)))"
        case .mixed: return "Plusieurs activités, le bon taux à chaque fois"
        case .history: return "Retrouve tout ton historique"
        case .reminders: return "Un rappel avant chaque déclaration"
        case .export: return "Ton livre des recettes, prêt à envoyer"
        case .settings: return "Réserve Pro"
        }
    }

    var detail: String {
        switch self {
        case .firstCalculation: return "Avec Pro, Réserve surveille aussi tes échéances et tes seuils."
        case .monthFull: return "Passe à Pro pour en noter autant que tu veux."
        case .mixed: return "Avec Pro, choisis le type d'activité de chaque encaissement."
        case .history: return "Rien n'est effacé : Pro rouvre tous tes mois."
        case .reminders: return "Avec Pro, Réserve te prévient 7 jours avant, puis la veille."
        case .export: return "Avec Pro, exporte-le en PDF ou en CSV."
        case .settings: return "Ne te fais plus surprendre par l'URSSAF."
        }
    }
}

/// L'abonnement : ce que Pro débloque, les deux prix, l'essai et sa date de fin. Se referme dès que Pro est ouvert.
struct PaywallView: View {
    let reason: PaywallReason

    @Environment(Store.self) private var store
    @Environment(Preferences.self) private var preferences
    @Environment(\.today) private var today
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var plan = Plan.yearly
    @ScaledMetric(relativeTo: .subheadline) private var iconWidth: CGFloat = 28

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    header
                    benefits
                    if store.offers.isEmpty { unavailable } else { plans }
                    terms
                }
                .frame(maxWidth: Theme.maxWidth)
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
                .frame(maxWidth: .infinity)
            }
            .background(Theme.background)
            .safeAreaInset(edge: .bottom) { if !store.offers.isEmpty { action } }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer", systemImage: "xmark") { dismiss() }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .sensoryFeedback(.success, trigger: store.isPro)
        .onChange(of: store.isPro) { if store.isPro { dismiss() } }
        .onAppear {
            preferences.hasSeenOffer = true
            store.message = nil
        }
        .task { await store.load() }
    }

    private var header: some View {
        VStack(spacing: 8) {
            Text(reason.title)
                .font(.system(.title, design: .rounded, weight: .bold))
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("abonnement")
            Text(reason.detail).foregroundStyle(Theme.secondary)
        }
        .multilineTextAlignment(.center)
        .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: Ce que Pro débloque

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 12) {
            benefit("Encaissements illimités", "infinity")
            benefit("Rappels avant chaque déclaration", "bell.fill")
            benefit("Alertes avant tes plafonds micro et TVA", "gauge.with.dots.needle.67percent")
            benefit("Livre des recettes en PDF et en CSV", "doc.text.fill")
            benefit("Plusieurs activités, chacune à son taux", "square.on.square")
            benefit("Tout ton historique", "clock.arrow.circlepath")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func benefit(_ text: String, _ symbol: String) -> some View {
        Label {
            Text(text).fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: symbol).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.aside).frame(width: iconWidth)
        }
    }

    // MARK: Les prix

    private var plans: some View {
        VStack(spacing: 10) {
            ForEach(Plan.allCases) { plan in
                if let offer = store.offers[plan] {
                    PlanCard(plan: plan, offer: offer, isSelected: plan == self.plan, today: today) {
                        withAnimation(reduceMotion ? nil : .snappy(duration: 0.35)) { self.plan = plan }
                    }
                }
            }
        }
    }

    @ViewBuilder private var unavailable: some View {
        if !store.isUnreachable {
            ProgressView().frame(maxWidth: .infinity, minHeight: 120).accessibilityLabel("Chargement des prix")
        } else {
            VStack(spacing: 12) {
                Text(Store.unreachable).foregroundStyle(Theme.secondary).multilineTextAlignment(.center)
                Button("Réessayer") { Task { await store.load() } }.font(.headline).frame(minHeight: 44)
            }
            .frame(maxWidth: .infinity)
        }
    }

    // MARK: S'abonner

    private var action: some View {
        VStack(spacing: 8) {
            if let message = store.message {
                Text(message).font(.footnote).foregroundStyle(Theme.reached).multilineTextAlignment(.center)
            }
            Button { Task { await store.buy(plan) } } label: {
                if store.isBusy {
                    ProgressView().tint(Theme.onAccent)
                } else {
                    Text(actionTitle).contentTransition(.numericText())
                }
            }
            .buttonStyle(MainButtonStyle())
            .disabled(store.isBusy || store.offers[plan] == nil)
            .accessibilityIdentifier("abonner")
            Text(price)
                .font(.footnote)
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
                .contentTransition(.numericText())
        }
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(.bar)
    }

    private var actionTitle: String {
        guard let days = store.offers[plan]?.trialDays else { return "S'abonner" }
        return "Essayer \(days) jours gratuitement"
    }

    private var price: String {
        guard let offer = store.offers[plan] else { return "" }
        let price = "\(offer.price) \(plan.period). Annule quand tu veux."
        return offer.trialDays == nil ? price : "Puis \(price)"
    }

    // MARK: Conditions

    private var terms: some View {
        VStack(spacing: 6) {
            Text("L'abonnement se renouvelle automatiquement. Pour l'arrêter : Réglages de l'iPhone, ton nom, Abonnements, au moins 24 heures avant la fin de la période.")
                .foregroundStyle(Theme.secondary)
                .multilineTextAlignment(.center)
            Button("Restaurer mes achats") { Task { await store.restore() } }
                .frame(minHeight: 44)
                .disabled(store.isBusy)
            ViewThatFits {
                HStack(spacing: 24) { links }
                VStack(spacing: 0) { links }
            }
        }
        .font(.footnote)
    }

    @ViewBuilder private var links: some View {
        Link("Conditions d'utilisation", destination: Copy.terms).frame(minHeight: 44)
        Link("Confidentialité", destination: Copy.privacy).frame(minHeight: 44)
    }
}

extension Plan {
    var name: String { self == .yearly ? "Annuel" : "Mensuel" }
    var period: String { self == .yearly ? "par an" : "par mois" }
}

/// Un abonnement à choisir. Choisi, il montre ce qui sera débité, et quand.
private struct PlanCard: View {
    let plan: Plan
    let offer: Offer
    let isSelected: Bool
    let today: Day
    let select: () -> Void

    var body: some View {
        Button(action: select) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? Theme.accent : Theme.secondary)
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) {
                            title
                            Spacer(minLength: 12)
                            price
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            title
                            price
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                if isSelected, let days = offer.trialDays {
                    Divider()
                    step("Aujourd'hui", "0 €, tout Pro est ouvert")
                    step("Le \(Fmt.dayAndMonth(today.adding(days: days)))", "\(offer.price), sauf si tu annules avant")
                }
            }
            .foregroundStyle(Color.primary)
            .padding(16)
            .background(Theme.card, in: shape)
            .overlay { shape.strokeBorder(isSelected ? Theme.accent : .clear, lineWidth: 2) }
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .accessibilityIdentifier(plan == .yearly ? "annuel" : "mensuel")
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 20, style: .continuous) }

    private var title: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(plan.name).font(.headline)
            if let days = offer.trialDays {
                Text("\(days) jours gratuits").font(.subheadline.weight(.medium)).foregroundStyle(Theme.yours)
            }
        }
    }

    private var price: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text("\(offer.price) \(plan.period)").font(.headline)
            if let perMonth = offer.perMonth {
                Text("soit \(perMonth) par mois").font(.subheadline).foregroundStyle(Theme.secondary)
            }
        }
    }

    private func step(_ when: String, _ what: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(when).font(.subheadline.weight(.semibold))
            Text(what).font(.subheadline).foregroundStyle(Theme.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// La petite étiquette à côté de ce qui demande l'abonnement.
struct ProTag: View {
    var body: some View {
        Text("Pro")
            .font(.caption.weight(.bold))
            .foregroundStyle(Theme.aside)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Theme.aside.opacity(0.14), in: Capsule())
            .accessibilityLabel("Réserve Pro")
    }
}
