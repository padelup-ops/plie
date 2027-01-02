import StoreKit
import SwiftUI

// L'abonnement Famille : ce qu'il ajoute, les deux formules avec leur prix venu de l'App Store, l'essai gratuit, puis,
// écrit en clair, ce qui sera facturé, quand cela se renouvelle et comment l'arrêter. Cet écran ne s'ouvre que depuis
// l'espace parent. Le texte du Coran n'est jamais payant, et c'est écrit ici aussi.

struct PaywallView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @State private var plan = Shop.Plan.yearly
    @State private var managing = false

    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")

    var body: some View {
        let active = store.state.plus
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text(Brand.family).font(Look.font(28, .heavy)).foregroundStyle(Look.ink)
                    if active { Pill(icon: "checkmark", text: tr("Active", "Actif"), color: Look.teal) }
                    Spacer()
                    RoundIcon(icon: "xmark", label: tr("Close", "Fermer"), size: 44, color: Look.card, ink: Look.grey) { dismiss() }
                }
                Text(active ? tr("Thank you. Everything below is open for your family.", "Merci. Tout ce qui suit est ouvert pour votre famille.")
                            : tr("Al-Fatiha, three short surahs, side-by-side duo and the first 7 lanterns stay free. Family adds:",
                                 "Al-Fatiha, trois sourates courtes, le duo côte à côte et les 7 premières lanternes restent gratuits. Famille ajoute :"))
                    .font(Look.font(16, .medium)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Perk.sold, id: \.self) { perk in
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Image(systemName: active ? "checkmark" : perk.icon).font(.system(size: 17, weight: .bold)).foregroundStyle(Look.tealDeep).frame(width: 28)
                            Text(perk.title).font(Look.font(16, .semibold)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 20)

                if active { subscribed } else { plans }

                if let message = shop.message {
                    Text(message)
                        .font(Look.font(15, .semibold)).foregroundStyle(Look.ink)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(14)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.gold.opacity(0.18)))
                        .padding(.top, 16)
                }

                footer.padding(.top, 20)
            }
            .padding(.horizontal, 22)
            .padding(.top, 26)
            .padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .background(Look.paper.ignoresSafeArea())
        .task { if shop.offers.isEmpty { await shop.load() } }
        .onDisappear { shop.message = nil }
        .manageSubscriptionsSheet(isPresented: $managing)
    }

    // MARK: Pas encore abonné

    @ViewBuilder private var plans: some View {
        if shop.offers.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if shop.unavailable {
                    Text(tr("The App Store can't be reached right now, so the plans can't be shown.", "L'App Store ne répond pas pour l'instant : les formules ne peuvent pas être affichées."))
                        .font(Look.font(15, .semibold)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                    Button(tr("Try again", "Réessayer")) { Task { await shop.load() } }
                        .buttonStyle(Chunky(height: 52))
                        .disabled(shop.loading)
                } else {
                    HStack(spacing: 10) {
                        ProgressView().tint(Look.grey)
                        Text(tr("Loading plans from the App Store…", "Les formules arrivent de l'App Store…")).font(Look.font(15, .medium)).foregroundStyle(Look.grey)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Look.card))
            .padding(.top, 24)
        } else {
            let chosen = shop.offer(plan) ?? shop.offers[0]
            VStack(spacing: 10) {
                ForEach(shop.offers, id: \.plan) { offer in
                    Button {
                        Feel.tick()
                        plan = offer.plan
                    } label: {
                        PlanCard(offer: offer, chosen: offer.plan == chosen.plan, saving: offer.plan == .yearly ? shop.saving : nil)
                    }
                    .buttonStyle(Press())
                }
            }
            .padding(.top, 24)

            Button {
                Task { await shop.buy(chosen.plan) }
            } label: {
                if shop.working { ProgressView().tint(.white) } else { Text(chosen.trial == nil ? tr("Subscribe", "S'abonner") : tr("Start the free trial", "Commencer l'essai gratuit")) }
            }
            .buttonStyle(Chunky())
            .disabled(shop.working)
            .padding(.top, 16)

            Text(terms(chosen))
                .font(Look.font(13, .medium)).foregroundStyle(Look.grey)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
    }

    /// Ce qui sera facturé, écrit en clair.
    private func terms(_ offer: Shop.Offer) -> String {
        let renew = tr("The subscription renews automatically at \(offer.price) \(offer.plan.unit) until you cancel it, at least 24 hours before the end of the period, in your Apple Account settings.",
                       "L'abonnement se renouvelle automatiquement à \(offer.price) \(offer.plan.unit) jusqu'à ce que vous l'arrêtiez, au moins 24 heures avant la fin de la période, dans les réglages de votre compte Apple.")
        if let trial = offer.trial {
            return tr("Free for \(trial), then \(offer.price) \(offer.plan.unit). Nothing is charged if you cancel before the trial ends. ",
                      "Gratuit pendant \(trial), puis \(offer.price) \(offer.plan.unit). Rien n'est prélevé si vous arrêtez avant la fin de l'essai. ") + renew
        }
        return renew
    }

    // MARK: Abonné

    @ViewBuilder private var subscribed: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let status = shop.status {
                Text(status.plan.title).font(Look.font(18, .bold)).foregroundStyle(Look.ink)
                if let until = status.until {
                    Text((status.renews ? tr("Renews on ", "Se renouvelle le ") : tr("Ends on ", "S'arrête le ")) + Say.date(Day.key(until)))
                        .font(Look.font(15, .medium)).foregroundStyle(Look.grey)
                }
            } else if store.state.plusShared != nil, !store.state.plus {
                Text(tr("Shared by another device of your family.", "Partagé par un autre appareil de votre famille."))
                    .font(Look.font(15, .medium)).foregroundStyle(Look.grey)
            }
            Button(tr("Manage the subscription", "Gérer l'abonnement")) { managing = true }
                .buttonStyle(Quiet(color: Look.tealDeep))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Look.card))
        .padding(.top, 24)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Brand.freeText).font(Look.font(13, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 18) {
                Button(tr("Restore purchases", "Restaurer les achats")) { Task { await shop.restore() } }
                    .disabled(shop.working)
                Button(tr("Terms of use", "Conditions d'utilisation")) { if let url = Self.terms { openURL(url) } }
            }
            .font(Look.font(14, .bold))
            .foregroundStyle(Look.tealDeep)
            Text(Brand.privacy).font(Look.font(13, .medium)).foregroundStyle(Look.grey)
        }
    }
}

struct PlanCard: View {
    var offer: Shop.Offer
    var chosen: Bool
    var saving: Int?

    private var line: String {
        if let trial = offer.trial {
            return tr("\(trial) free, then \(offer.price) \(offer.plan.unit)", "\(trial) gratuits, puis \(offer.price) \(offer.plan.unit)")
        }
        return "\(offer.price) \(offer.plan.unit)"
    }

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: chosen ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 26, weight: .semibold))
                .foregroundStyle(chosen ? Look.teal : Look.faint)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 8) {
                    Text(offer.plan.title).font(Look.font(18, .bold)).foregroundStyle(Look.ink)
                    if let saving {
                        Text(tr("Save \(saving)%", "−\(saving) %")).font(Look.font(12, .heavy)).foregroundStyle(Look.nightDeep)
                            .padding(.horizontal, 8).padding(.vertical, 3).background(Capsule().fill(Look.gold))
                    }
                }
                Text(line).font(Look.font(15, .medium)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
                if let perMonth = offer.perMonth {
                    Text(tr("That is \(perMonth) a month", "Soit \(perMonth) par mois")).font(Look.font(13, .medium)).foregroundStyle(Look.faint)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Look.card))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(chosen ? Look.teal : Look.hair, lineWidth: chosen ? 3 : 1))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
