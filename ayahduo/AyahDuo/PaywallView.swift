import StoreKit
import SwiftUI

// L'abonnement Famille : ce qu'il ajoute, les deux formules avec leur prix venu de l'App Store, l'essai gratuit, puis,
// écrit en clair, ce qui sera facturé, quand cela se renouvelle et comment l'arrêter. Cet écran ne s'ouvre que depuis
// l'espace parent. Le texte du Coran n'est jamais payant, et c'est écrit ici aussi.
//
// En haut, la nuit et les deux lanternes en fête ; dessous, sur le blanc, chaque avantage avec sa coche verte et les
// formules en cartes cernées.

struct PaywallView: View {
    @Environment(FamilyStore.self) private var store
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.screen) private var screen
    @State private var plan = Shop.Plan.yearly
    @State private var managing = false

    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")

    var body: some View {
        let active = store.state.plus
        Group {
            if screen.split {
                // iPhone Duo ouvert : ce que Famille ajoute sur la page de gauche, les formules sur celle de droite.
                HStack(spacing: 0) {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 0) {
                            header(active: active)
                            pitch(active: active)
                                .padding(.horizontal, 22)
                                .padding(.top, 20)
                                .padding(.bottom, 30)
                        }
                    }
                    .frame(maxWidth: .infinity)
                    ScrollView {
                        offer(active: active)
                            .padding(.horizontal, 22)
                            .padding(.top, 14)
                            .padding(.bottom, 30)
                    }
                    .frame(maxWidth: .infinity)
                }
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        header(active: active)
                        VStack(alignment: .leading, spacing: 0) {
                            pitch(active: active)
                            offer(active: active)
                        }
                        .padding(.horizontal, 22)
                        .padding(.top, 20)
                        .padding(.bottom, 30)
                        .column(620)
                    }
                }
            }
        }
        .scrollIndicators(.hidden)
        .backdrop()
        .task { if shop.offers.isEmpty { await shop.load() } }
        .onDisappear { shop.message = nil }
        .manageSubscriptionsSheet(isPresented: $managing)
    }

    /// Ce qui reste gratuit, puis ce que Famille ajoute : une coche verte par avantage.
    private func pitch(active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(active ? tr("Thank you. Everything below is open for your family.", "Merci. Tout ce qui suit est ouvert pour votre famille.")
                        : tr("Al-Fatiha, three short surahs, side-by-side duo and the first 7 lanterns stay free. Family adds:",
                             "Al-Fatiha, trois sourates courtes, le duo côte à côte et les 7 premières lanternes restent gratuits. Famille ajoute :"))
                .font(Look.font(15, .medium)).foregroundStyle(Look.ash)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)

            VStack(alignment: .leading, spacing: 11) {
                ForEach(Array(Perk.sold.enumerated()), id: \.offset) { _, perk in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: "checkmark")
                            .font(.system(size: 12, weight: .heavy))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .background(Circle().fill(Look.green))
                            .accessibilityHidden(true)
                        Text(perk.title)
                            .font(Look.font(16, .bold)).foregroundStyle(Look.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.top, 2)
                    }
                }
            }
            .padding(.top, 16)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Les formules (ou l'abonnement en cours), ce que répond l'App Store, puis les petites lignes.
    private func offer(active: Bool) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            if active { subscribed } else { plans }

            if let message = shop.message {
                Text(message)
                    .font(Look.font(15, .semibold)).foregroundStyle(Look.ink)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Look.goldSoft))
                    .padding(.top, 16)
            }

            footer.padding(.top, 20)
        }
    }

    /// Le nom de la formule, « Famille » en or.
    private var title: AttributedString {
        var text = AttributedString(Brand.family)
        text.foregroundColor = Color.white
        if Brand.family.hasPrefix(Brand.name), let range = text.range(of: String(Brand.family.dropFirst(Brand.name.count))) {
            text[range].foregroundColor = Look.gold
        }
        return text
    }

    /// Le haut de nuit : les deux lanternes en fête, le nom de la formule, et de quoi fermer. Il défile avec la page.
    private func header(active: Bool) -> some View {
        VStack(spacing: 10) {
            Duo(pose: .cheer, eyes: .happy, glow: true, onNight: true, size: 112)
            Text(title)
                .font(Look.display(28))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            if active { Pill(icon: "checkmark", text: tr("Active", "Actif"), color: Look.green, ink: .white) }
        }
        .padding(.horizontal, 22)
        .padding(.top, 30)
        .padding(.bottom, 24)
        .frame(maxWidth: .infinity)
        .background { NightSky(moon: false) }
        .clipped()
        // La nuit continue au-dessus : derrière l'heure, et quand on tire la page vers le bas.
        .background(alignment: .top) { Look.night.frame(height: 600).offset(y: -600) }
        // De quoi fermer : en haut à droite ; sur l'iPhone Duo ouvert, en haut à gauche, loin de la pliure.
        .overlay(alignment: screen.split ? .topLeading : .topTrailing) {
            IconTile(icon: "xmark", label: tr("Close", "Fermer"), size: 40, glaze: .ghost) { dismiss() }
                .padding(.top, 4)
                .padding(.leading, screen.split ? 12 : 0)
                .besideCamera(12)
        }
    }

    // MARK: Pas encore abonné

    @ViewBuilder private var plans: some View {
        if shop.offers.isEmpty {
            Card {
                VStack(alignment: .leading, spacing: 12) {
                    if shop.unavailable {
                        Text(tr("The App Store can't be reached right now, so the plans can't be shown.", "L'App Store ne répond pas pour l'instant : les formules ne peuvent pas être affichées."))
                            .font(Look.font(15, .semibold)).foregroundStyle(Look.ink).fixedSize(horizontal: false, vertical: true)
                        Button(tr("Try again", "Réessayer")) { Task { await shop.load() } }
                            .buttonStyle(Tile(glaze: .sky, height: 52))
                            .disabled(shop.loading)
                    } else {
                        HStack(spacing: 10) {
                            ProgressView().tint(Look.ash)
                            Text(tr("Loading plans from the App Store…", "Les formules arrivent de l'App Store…")).font(Look.font(15, .medium)).foregroundStyle(Look.ash)
                        }
                    }
                }
            }
            .padding(.top, 22)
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
            .padding(.top, 22)

            Button {
                Task { await shop.buy(chosen.plan) }
            } label: {
                if shop.working { ProgressView().tint(Look.ink) } else { Text(chosen.trial == nil ? tr("Subscribe", "S'abonner") : tr("Start the free trial", "Commencer l'essai gratuit")) }
            }
            .buttonStyle(Tile(glaze: .gold))
            .disabled(shop.working)
            .padding(.top, 16)

            // Ce qui sera facturé reste écrit en gris lisible.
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
        Card {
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
                    .buttonStyle(Quiet())
                    .padding(.leading, -14)
            }
        }
        .padding(.top, 22)
    }

    /// Un lien de bas de page : de petites capitales bleu ciel.
    private func link(_ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(Look.caps(12))
                .textCase(.uppercase)
                .tracking(0.8)
                .foregroundStyle(Look.sky)
                .padding(.vertical, 6)
                .contentShape(Rectangle())
        }
        .buttonStyle(Press())
    }

    private var footer: some View {
        let restore = link(tr("Restore purchases", "Restaurer les achats")) { Task { await shop.restore() } }.disabled(shop.working)
        let conditions = link(tr("Terms of use", "Conditions d'utilisation")) { if let url = Self.terms { openURL(url) } }
        let policy = link(tr("Privacy policy", "Confidentialité")) { if let url = URL(string: Brand.policy) { openURL(url) } }
        return VStack(alignment: .leading, spacing: 8) {
            Text(Brand.freeText).font(Look.font(12, .medium)).foregroundStyle(Look.mute).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            // Côte à côte s'ils tiennent, sinon sur deux lignes, sinon l'un sous l'autre.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 18) {
                    restore
                    conditions
                    policy
                }
                VStack(alignment: .leading, spacing: 0) {
                    restore
                    HStack(spacing: 18) {
                        conditions
                        policy
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    restore
                    conditions
                    policy
                }
            }
            Text(Brand.privacy).font(Look.font(12, .medium)).foregroundStyle(Look.mute).fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Une formule : une carte cernée sur son chant ; celle qu'on choisit passe au bleu ciel et son rond se remplit.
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
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        HStack(alignment: .center, spacing: 12) {
            // Le rond du choix.
            ZStack {
                if chosen {
                    Circle().fill(Look.white)
                    Circle().strokeBorder(Look.sky, lineWidth: 7)
                } else {
                    Circle().fill(Look.white)
                    Circle().strokeBorder(Look.edge, lineWidth: 2)
                }
            }
            .frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 4) {
                Text(offer.plan.title).font(Look.font(18, .heavy)).foregroundStyle(Look.ink)
                Text(line).font(Look.font(14, .medium)).foregroundStyle(Look.ash).fixedSize(horizontal: false, vertical: true)
                if let perMonth = offer.perMonth {
                    Text(tr("That is \(perMonth) a month", "Soit \(perMonth) par mois")).font(Look.font(13, .medium)).foregroundStyle(Look.ash)
                }
            }
            Spacer(minLength: 0)
            if let saving {
                // L'économie : une étiquette verte, comme une `Pill` sans image.
                Text(tr("Save \(saving)%", "−\(saving) %"))
                    .font(Look.caps(12))
                    .textCase(.uppercase)
                    .tracking(0.7)
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Look.green))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(shape.fill(chosen ? Look.skySoft : Look.white))
        .overlay(shape.strokeBorder(chosen ? Look.sky : Look.line, lineWidth: 2))
        .background(shape.fill(chosen ? Look.sky : Look.line).offset(y: 3))
        .padding(.bottom, 3)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}
