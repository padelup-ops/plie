import StoreKit
import SwiftUI

// L'abonnement Famille : ce qu'il ajoute, les deux formules avec leur prix venu de l'App Store, l'essai gratuit, puis,
// écrit en clair, ce qui sera facturé, quand cela se renouvelle et comment l'arrêter. Cet écran ne s'ouvre que depuis
// l'espace parent. Le texte du Coran n'est jamais payant, et c'est écrit ici aussi.
//
// Sur le plâtre du parent, sous une frise de zellige en pleines couleurs : chaque avantage a son petit carreau.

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
                frieze
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .center, spacing: 10) {
                        Text(Brand.family)
                            .font(Look.display(34))
                            .foregroundStyle(Look.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        if active { Pill(icon: "checkmark", text: tr("Active", "Actif"), color: Look.emerald, ink: .white) }
                        Spacer(minLength: 0)
                    }
                    Text(active ? tr("Thank you. Everything below is open for your family.", "Merci. Tout ce qui suit est ouvert pour votre famille.")
                                : tr("Al-Fatiha, three short surahs, side-by-side duo and the first 7 lanterns stay free. Family adds:",
                                     "Al-Fatiha, trois sourates courtes, le duo côte à côte et les 7 premières lanternes restent gratuits. Famille ajoute :"))
                        .font(Look.font(15, .medium)).foregroundStyle(Look.ash)
                        .lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)

                    // Ce que Famille ajoute : un petit carreau par avantage, dans l'ordre des émaux.
                    VStack(alignment: .leading, spacing: 13) {
                        ForEach(Array(Perk.sold.enumerated()), id: \.offset) { i, perk in
                            HStack(alignment: .top, spacing: 12) {
                                ZStack {
                                    Khatam().fill(active ? Look.emerald : Look.glaze(i))
                                    if active {
                                        Image(systemName: "checkmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(.white)
                                    }
                                }
                                .frame(width: 20, height: 20)
                                .padding(.top, 1)
                                .accessibilityHidden(true)
                                Text(perk.title).font(Look.font(16, .bold)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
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
                            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.saffron.opacity(0.18)))
                            .padding(.top, 16)
                    }

                    footer.padding(.top, 20)
                }
                .padding(.horizontal, 22)
                .padding(.top, 24)
                .padding(.bottom, 30)
            }
        }
        .scrollIndicators(.hidden)
        .ignoresSafeArea(edges: .top)
        .background(Look.plaster.ignoresSafeArea())
        .task { if shop.offers.isEmpty { await shop.load() } }
        .onDisappear { shop.message = nil }
        .manageSubscriptionsSheet(isPresented: $managing)
    }

    /// La frise de zellige, tout en haut, et le carreau pour fermer.
    private var frieze: some View {
        Zellige(glaze: .bright, columns: 8)
            .frame(height: 140)
            .frame(maxWidth: .infinity)
            .clipped()
            .overlay(alignment: .topTrailing) {
                IconTile(icon: "xmark", label: tr("Close", "Fermer"), size: 44) { dismiss() }
                    .background(RoundedRectangle(cornerRadius: 44 * 0.28, style: .continuous).fill(Look.night.opacity(0.3)).offset(y: 4))
                    .padding(.top, 18)
                    .padding(.trailing, 18)
            }
    }

    /// Un panneau blanc cerné d'un filet, comme ceux des formules.
    private func panel<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        content()
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.white))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Look.line, lineWidth: 1.5))
            .padding(.top, 24)
    }

    // MARK: Pas encore abonné

    @ViewBuilder private var plans: some View {
        if shop.offers.isEmpty {
            panel {
                VStack(alignment: .leading, spacing: 12) {
                    if shop.unavailable {
                        Text(tr("The App Store can't be reached right now, so the plans can't be shown.", "L'App Store ne répond pas pour l'instant : les formules ne peuvent pas être affichées."))
                            .font(Look.font(15, .semibold)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                        Button(tr("Try again", "Réessayer")) { Task { await shop.load() } }
                            .buttonStyle(Tile(glaze: .cobalt, height: 52))
                            .disabled(shop.loading)
                    } else {
                        HStack(spacing: 10) {
                            ProgressView().tint(Look.ash)
                            Text(tr("Loading plans from the App Store…", "Les formules arrivent de l'App Store…")).font(Look.font(15, .medium)).foregroundStyle(Look.ash)
                        }
                    }
                }
            }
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
            .buttonStyle(Tile(glaze: .cobalt))
            .disabled(shop.working)
            .padding(.top, 16)

            Text(terms(chosen))
                .font(Look.font(12, .medium)).foregroundStyle(Look.ash)
                .lineSpacing(2)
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

    private var subscribed: some View {
        panel {
            VStack(alignment: .leading, spacing: 8) {
                if let status = shop.status {
                    Text(status.plan.title).font(Look.font(19, .heavy)).foregroundStyle(Look.ink)
                    if let until = status.until {
                        Text((status.renews ? tr("Renews on ", "Se renouvelle le ") : tr("Ends on ", "S'arrête le ")) + Say.date(Day.key(until)))
                            .font(Look.font(15, .medium)).foregroundStyle(Look.ash)
                    }
                } else if store.state.plusShared != nil, !store.state.plus {
                    Text(tr("Shared by another device of your family.", "Partagé par un autre appareil de votre famille."))
                        .font(Look.font(15, .medium)).foregroundStyle(Look.ash)
                }
                Button(tr("Manage the subscription", "Gérer l'abonnement")) { managing = true }
                    .buttonStyle(Quiet(color: Look.cobalt))
                    .padding(.leading, -14)
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Brand.freeText).font(Look.font(12, .medium)).foregroundStyle(Look.ash).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 18) {
                Button(tr("Restore purchases", "Restaurer les achats")) { Task { await shop.restore() } }
                    .disabled(shop.working)
                Button(tr("Terms of use", "Conditions d'utilisation")) { if let url = Self.terms { openURL(url) } }
            }
            .font(Look.font(14, .bold))
            .foregroundStyle(Look.cobalt)
            Text(Brand.privacy).font(Look.font(12, .medium)).foregroundStyle(Look.ash)
        }
    }
}

/// Une formule : un panneau blanc ; celle qu'on choisit est cernée de cobalt et porte une étoile pleine.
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
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 8) {
                    Text(offer.plan.title).font(Look.font(19, .heavy)).foregroundStyle(Look.ink)
                    if let saving {
                        Text(tr("Save \(saving)%", "−\(saving) %")).font(Look.font(12, .heavy)).foregroundStyle(Look.ink)
                            .padding(.horizontal, 7).padding(.vertical, 3)
                            .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Look.saffron))
                    }
                }
                Text(line).font(Look.font(15, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                if let perMonth = offer.perMonth {
                    Text(tr("That is \(perMonth) a month", "Soit \(perMonth) par mois")).font(Look.font(13, .medium)).foregroundStyle(Look.ash)
                }
            }
            Spacer(minLength: 0)
            ZStack {
                if chosen { Khatam().fill(Look.cobalt) } else { Khatam().stroke(Look.faint, lineWidth: 1.6).padding(1) }
            }
            .frame(width: 24, height: 24)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.white))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(chosen ? Look.cobalt : Look.line, lineWidth: chosen ? 2.5 : 1.5))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
