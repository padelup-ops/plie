import QuittanceEngine
import SwiftUI

/// Pourquoi l'écran d'achat s'ouvre.
enum PaywallReason: String, Identifiable {
    case firstReceipt, limit, homes, revision, history, reminders, offer
    var id: String { rawValue }
}

/// Quittance Pro. On peut toujours fermer : les reçus et les documents déjà établis restent gratuits.
struct PaywallScreen: View {
    let reason: PaywallReason

    @Environment(ProStore.self) private var pro
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selected = ProStore.yearlyID
    @State private var showsPrivacy = false

    private var plan: Plan? { pro.plans.first { $0.id == selected } ?? pro.plans.first }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    YearOfReceipts()
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Toutes vos quittances, sans limite")
                            .font(.plate(.largeTitle))
                            .foregroundStyle(Theme.ink)
                            .accessibilityAddTraits(.isHeader)
                        Text(introduction).foregroundStyle(Theme.softInk)
                    }
                    offers
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(Self.features, id: \.self) { feature in
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Image(systemName: "checkmark").font(.footnote.weight(.heavy)).foregroundStyle(Theme.accent).accessibilityHidden(true)
                                Text(feature).foregroundStyle(Theme.ink)
                            }
                        }
                    }
                    Text("Les reçus de paiement partiel restent gratuits et illimités, comme les documents déjà établis.")
                        .font(.footnote).foregroundStyle(Theme.softInk)
                    // En très gros caractères, tout garder sous le pouce cacherait l'offre.
                    if typeSize.isAccessibilitySize { conditions.frame(maxWidth: .infinity) }
                }
                .column()
                .padding(.bottom, 24)
            }
            .background(Theme.ground)
            .safeAreaInset(edge: .bottom) { purchase }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fermer", systemImage: "xmark") { dismiss() }
                }
            }
            .navigationTitle("Quittance Pro")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showsPrivacy) { NavigationStack { PrivacyScreen(isSheet: true) } }
        }
        .tint(Theme.accent)
        .task { await pro.load() }
        .onChange(of: pro.isPro) { _, isPro in if isPro { dismiss() } }
        .onDisappear { pro.message = nil }
        .sensoryFeedback(.success, trigger: pro.isPro) { _, now in now }
    }

    private var introduction: String {
        let left = pro.quota.left
        switch reason {
        case .firstReceipt:
            return "Votre première quittance est prête. "
                + (left == 1 ? "Il vous en reste une gratuite." : "Il vous en reste \(left) gratuites.")
        case .limit: return "Vos trois quittances gratuites sont utilisées. Le loyer reçu est bien noté."
        case .homes: return "La version gratuite suit un logement. Avec Pro, vous en gérez autant que vous voulez."
        case .revision: return "Pro calcule le nouveau loyer avec l’indice de l’Insee, et prépare la lettre au locataire."
        case .history: return "La version gratuite montre les trois derniers mois. Avec Pro, vous les retrouvez tous."
        case .reminders: return "Pro vous prévient le jour où le loyer est attendu, sauf si vous l’avez déjà noté."
        case .offer: return left > 0 ? "Vous pouvez continuer gratuitement : \(FreeQuota.limit) quittances sont offertes." : "Vos trois quittances gratuites sont utilisées."
        }
    }

    private static let features = [
        "Une quittance par mois, sans limite",
        "Plusieurs logements",
        "La révision annuelle du loyer avec l’IRL",
        "Un rappel le jour où le loyer est attendu",
        "Tous les mois passés dans le carnet",
    ]

    @ViewBuilder private var offers: some View {
        if pro.plans.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                if pro.isLoading {
                    ProgressView("Lecture des prix…").frame(maxWidth: .infinity, minHeight: 96)
                } else {
                    Text("Les prix n’ont pas pu être lus. Vérifiez la connexion à Internet.").foregroundStyle(Theme.ink)
                    Button("Réessayer") { Task { await pro.load() } }.buttonStyle(QuietButtonStyle())
                }
            }
        } else {
            VStack(spacing: 10) {
                ForEach(pro.plans) { plan in
                    Button { selected = plan.id } label: { PlanCard(plan: plan, isSelected: plan.id == self.plan?.id) }
                        .buttonStyle(.plain)
                }
            }
        }
    }

    /// Le bouton, et juste à côté ce qui sera vraiment payé.
    private var purchase: some View {
        VStack(spacing: 8) {
            if let plan {
                Button {
                    Task { await pro.buy(plan) }
                } label: {
                    ZStack {
                        Text(plan.trialDays > 0 ? "Essayer \(plan.trialDays) jours gratuitement" : "S’abonner").opacity(pro.isBusy ? 0 : 1)
                        if pro.isBusy { ProgressView().tint(.white) }
                    }
                }
                .buttonStyle(FilledButtonStyle())
                .disabled(pro.isBusy)
                Text(plan.trialDays > 0 ? "\(plan.trialDays) jours gratuits, puis \(plan.fullPrice)" : plan.fullPrice)
                    .font(.headline)
                    .foregroundStyle(Theme.ink)
            }
            if let message = pro.message { Text(message).font(.footnote.weight(.semibold)).foregroundStyle(Theme.late) }
            if !typeSize.isAccessibilitySize { conditions }
        }
        .multilineTextAlignment(.center)
        // Toute la hauteur nécessaire : sans cela, iOS coupe la phrase du renouvellement et empile les liens.
        .fixedSize(horizontal: false, vertical: true)
        .column()
        .padding(.top, 12)
        .padding(.bottom, typeSize.isAccessibilitySize ? 12 : 0)
        .background(Theme.ground)
        .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 0.5) }
    }

    /// Le renouvellement, et les liens qu'Apple demande.
    private var conditions: some View {
        VStack(spacing: 8) {
            if let plan {
                Text(plan.trialDays > 0
                    ? "Renouvelé chaque année. Annulez au moins 24 heures avant la fin de l’essai pour ne rien payer."
                    : "Renouvelé chaque \(plan.period == .year ? "année" : "mois"), jusqu’à ce que vous l’annuliez dans l’App Store.")
                    .font(.footnote)
                    .foregroundStyle(Theme.softInk)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) { links }
                VStack(spacing: 0) { links }
            }
            .font(.footnote.weight(.medium))
            .foregroundStyle(Theme.accent)
        }
        .multilineTextAlignment(.center)
    }

    @ViewBuilder private var links: some View {
        Button("Restaurer") { Task { await pro.restore() } }.frame(minHeight: 44).disabled(pro.isBusy)
        Link("Conditions", destination: Legal.terms).frame(minHeight: 44)
        Button("Confidentialité") { showsPrivacy = true }.frame(minHeight: 44)
    }
}

extension Plan {
    var fullPrice: String { "\(price) par \(period == .year ? "an" : "mois")" }
}

private struct PlanCard: View {
    let plan: Plan
    let isSelected: Bool
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 12))
        layout {
            HStack(spacing: 12) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? Theme.accent : Theme.softInk)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    Text(plan.period == .year ? "Annuel" : "Mensuel").font(.headline).foregroundStyle(Theme.ink)
                    if plan.trialDays > 0 { Text("\(plan.trialDays) jours gratuits").font(.subheadline).foregroundStyle(Theme.softInk) }
                }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 0) }
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 1) {
                Text(plan.fullPrice).font(.plate(.title3)).foregroundStyle(Theme.ink)
                if let monthly = plan.monthlyPrice { Text("soit \(monthly) par mois").font(.subheadline).foregroundStyle(Theme.softInk) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(Theme.surface, in: .rect(cornerRadius: Theme.radius))
        .overlay {
            RoundedRectangle(cornerRadius: Theme.radius)
                .strokeBorder(isSelected ? Theme.accent : Theme.line, lineWidth: isSelected ? 2 : 1)
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Douze quittances signées, une par mois : ce qu'on obtient en un an.
private struct YearOfReceipts: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = false

    var body: some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: 7), count: 6)
        LazyVGrid(columns: columns, spacing: 7) {
            ForEach(Array(["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"].enumerated()), id: \.offset) { index, letter in
                receipt(letter)
                    .opacity(shown || reduceMotion ? 1 : 0)
                    .offset(y: shown || reduceMotion ? 0 : -14)
                    .animation(.easeOut(duration: 0.3).delay(Double(index) * 0.05), value: shown)
            }
        }
        .padding(.top, 10)
        .onAppear { shown = true }
        .accessibilityHidden(true)
    }

    private func receipt(_ letter: String) -> some View {
        RoundedRectangle(cornerRadius: 3)
            .fill(Theme.whitePaper)
            .aspectRatio(1.15, contentMode: .fit)
            .overlay(alignment: .topLeading) {
                Text(letter).font(.plate(size: 15)).foregroundStyle(Color(red: 0.07, green: 0.09, blue: 0.11)).padding(.leading, 7).padding(.top, 4)
            }
            .overlay(alignment: .bottomTrailing) {
                Paraph()
                    .stroke(Color(red: 0.1, green: 0.25, blue: 0.56), style: StrokeStyle(lineWidth: 1.6, lineCap: .round, lineJoin: .round))
                    .frame(width: 26, height: 12)
                    .padding(6)
            }
            .shadow(color: .black.opacity(0.1), radius: 3, y: 2)
    }
}

private struct Paraph: Shape {
    func path(in rect: CGRect) -> Path {
        func at(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: rect.minX + x * rect.width, y: rect.minY + y * rect.height) }
        return Path { path in
            path.move(to: at(0.14, 1))
            path.addCurve(to: at(0.2, 0.05), control1: at(-0.06, 0.8), control2: at(0, 0.1))
            path.addCurve(to: at(0.14, 1), control1: at(0.36, 0), control2: at(0.36, 0.8))
            path.addCurve(to: at(0.52, 0.85), control1: at(0.4, 0.8), control2: at(0.42, 0.1))
            path.addCurve(to: at(1, 0.5), control1: at(0.66, 0.6), control2: at(0.72, 0.9))
        }
    }
}
