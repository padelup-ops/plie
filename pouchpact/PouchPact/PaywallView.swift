import StoreKit
import SwiftUI

// L'abonnement PouchPact Premium : ce qu'il ajoute, les deux formules avec leur prix venu de l'App Store, l'essai gratuit,
// puis, écrit en clair, ce qui sera facturé, quand cela se renouvelle et comment l'arrêter. « Restore purchases »,
// les conditions d'utilisation et la confidentialité sont sur le même écran.

struct PaywallView: View {
    @Environment(PactStore.self) private var store
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss
    @State private var plan = Shop.Plan.yearly
    @State private var managing = false
    @State private var privacy = false

    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")

    var body: some View {
        let active = store.state.plus
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text(Brand.plus).font(.system(size: 28, weight: .semibold)).tracking(-0.7).lineLimit(1).minimumScaleFactor(0.75)
                    if active { PouchBadge(text: "Active") }
                    Spacer()
                    RoundButton(icon: "xmark", label: "Close", size: 44) { dismiss() }
                }
                Text(active ? "Thank you. Everything below is unlocked."
                            : "The counter, your goal, the basic plan and the Craving SOS stay free. \(Brand.plusShort) adds:")
                    .font(.system(size: 17)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Perk.sold, id: \.self) { perk in
                        HStack(alignment: .firstTextBaseline, spacing: 14) {
                            Image(systemName: active ? "checkmark" : perk.icon).font(.system(size: 17, weight: .medium)).frame(width: 26)
                            Text(perk.title).font(.system(size: 17)).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .padding(.top, 22)

                if active { subscribed } else { plans }

                if let message = shop.message {
                    Text(message)
                        .font(.system(size: 15, weight: .medium))
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18).padding(.vertical, 14)
                        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Look.button))
                        .padding(.top, 16)
                }

                footer.padding(.top, 20)
            }
            .padding(.horizontal, 24)
            .padding(.top, 34)
            .padding(.bottom, 30)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Look.paper)
        .foregroundStyle(Look.ink)
        .task { if shop.offers.isEmpty { await shop.load() } }
        .onDisappear { shop.message = nil }
        .manageSubscriptionsSheet(isPresented: $managing)
        .sheet(isPresented: $privacy) {
            PrivacyView()
                .presentationDragIndicator(.visible)
                .environment(\.colorScheme, .light)
        }
    }

    // MARK: Pas encore abonné

    @ViewBuilder private var plans: some View {
        if shop.offers.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                if shop.unavailable {
                    Text("The App Store can't be reached right now, so the plans can't be shown.")
                        .font(.system(size: 15, weight: .medium)).fixedSize(horizontal: false, vertical: true)
                    Button("Try again") { Task { await shop.load() } }
                        .buttonStyle(BlackCapsule(height: 50))
                        .disabled(shop.loading)
                } else {
                    HStack(spacing: 10) {
                        ProgressView().tint(Look.grey)
                        Text("Loading plans from the App Store…").font(.system(size: 15)).foregroundStyle(Look.grey)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Look.hair, lineWidth: 1))
            .padding(.top, 26)
        } else {
            let chosen = shop.offer(plan) ?? shop.offers[0]
            VStack(spacing: 10) {
                ForEach(shop.offers, id: \.plan) { offer in
                    ChoiceCard(chosen: offer.plan == chosen.plan) { choose(offer.plan) } content: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text(offer.plan.title).font(.system(size: 17, weight: .semibold))
                                if offer.plan == .yearly, let saving = shop.saving {
                                    PouchBadge(text: "Save \(saving)%").scaleEffect(0.82, anchor: .leading)
                                }
                            }
                            Text(line(offer)).font(.system(size: 15)).foregroundStyle(Look.grey)
                                .fixedSize(horizontal: false, vertical: true)
                            if let perMonth = offer.perMonth {
                                Text("That is \(perMonth) a month").font(.system(size: 14)).foregroundStyle(Look.faint)
                            }
                        }
                    }
                }
            }
            .padding(.top, 26)

            let start = chosen.trial.map { "Try free for \($0)" } ?? "Subscribe"
            Button(shop.working ? "One moment…" : start) {
                Task { await shop.buy(chosen.plan) }
            }
            .buttonStyle(BlackCapsule(width: 260))
            .disabled(shop.working)
            .frame(maxWidth: .infinity)
            .padding(.top, 24)

            // Ce qui sera facturé, quand cela se renouvelle et comment l'arrêter : lisible, pas en gris pâle.
            Text(smallPrint(chosen))
                .font(.system(size: 14)).foregroundStyle(Look.grey)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.top, 16)
        }
    }

    /// « 3 days free, then $39.99 a year »
    private func line(_ offer: Shop.Offer) -> String {
        let price = "\(offer.price) a \(offer.plan.unit)"
        return offer.trial.map { "\($0) free, then \(price)" } ?? price
    }

    private func smallPrint(_ offer: Shop.Offer) -> String {
        let unit = offer.plan.unit
        let first = offer.trial.map { "Free for \($0), then \(offer.price) a \(unit), charged to your Apple Account when the trial ends." }
            ?? "\(offer.price) a \(unit), charged to your Apple Account when you confirm."
        let renew = "It renews automatically every \(unit) at the same price until you cancel."
        let cancel = "Cancel any time in Settings › your name › Subscriptions, at least 24 hours before the \(offer.trial == nil ? "period" : "trial or the period") ends, and you are not charged for the next one."
        return "\(first) \(renew) \(cancel)"
    }

    private func choose(_ new: Shop.Plan) {
        Feel.press(0.4)
        withAnimation(.smooth(duration: 0.2)) { plan = new }
    }

    // MARK: Abonné

    private var subscribed: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text(shop.status.map { "Your plan: \($0.plan.title)" } ?? "Your plan").font(.system(size: 17, weight: .medium))
                Text(renewal).font(.system(size: 15)).foregroundStyle(Look.grey).fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(20)
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Look.hair, lineWidth: 1))
            Button("Manage or cancel subscription") { managing = true }
                .buttonStyle(BlackCapsule(height: 50))
            Text("You manage and cancel it with Apple: Settings › your name › Subscriptions.")
                .font(.system(size: 14)).foregroundStyle(Look.grey)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 26)
    }

    private var renewal: String {
        guard let status = shop.status else { return "Active on this iPhone." }
        guard let until = status.until else { return "Active." }
        let day = until.formatted(.dateTime.month(.abbreviated).day().year())
        if !status.renews { return "Ends on \(day). It will not renew." }
        let price = shop.offer(status.plan).map { " at \($0.price) a \(status.plan.unit)" } ?? ""
        return "Renews on \(day)\(price) unless you cancel at least 24 hours before."
    }

    // MARK: Le bas de l'écran

    private var footer: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(shop.working ? "One moment…" : "Restore purchases") { Task { await shop.restore() } }
                .font(.system(size: 15, weight: .medium)).foregroundStyle(Look.ink)
                .disabled(shop.working || shop.mode == .demo)
            HStack(spacing: 18) {
                if let terms = Self.terms {
                    Link("Terms of Use", destination: terms)
                }
                Button("Privacy") { privacy = true }
            }
            .font(.system(size: 15, weight: .medium)).foregroundStyle(Look.ink)
            Text(Brand.shortDisclaimer + " A subscription does not guarantee that you quit.")
                .font(.system(size: 13)).foregroundStyle(Look.faint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// La confidentialité, dans l'appli : où vit chaque chose, et ce que l'éditeur reçoit (rien).
struct PrivacyView: View {
    @Environment(\.dismiss) private var dismiss

    private static let parts: [(String, String)] = [
        ("Your pact", "Your habit, goal, plan, logged pouches and cravings are stored on this iPhone, in its keychain, shared only with the \(Brand.name) widgets. We have no access to them. Settings › Erase everything removes them at any time; do it before deleting the app, because the keychain can outlive it."),
        ("Duo", "If you start or join a duo, a summary of your pact is stored in iCloud and shown to your partner, and theirs to you: first name, start date, streak, savings, goal, today's count, cravings beaten, slips and nudges. It lives in the iCloud accounts of the two of you, run by Apple. We cannot read it. Leaving the duo removes your summary; when the person who invited ends it, the shared space is deleted."),
        ("Notifications", "When your partner's update arrives, iCloud wakes the app silently and the app writes the notification on this iPhone. Nothing passes through a server of ours."),
        (Brand.plus, "Subscriptions are sold by Apple through the App Store. Apple handles the payment; we never see your payment details. The app only checks, on this iPhone, whether a subscription is active."),
        ("Device motion", "The app reads the tilt of the iPhone to make the coins roll in the pouch. This is neither stored nor sent."),
        ("Not medical advice", Brand.disclaimer)
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Privacy").font(.system(size: 28, weight: .semibold)).tracking(-0.7)
                    Spacer()
                    RoundButton(icon: "xmark", label: "Close", size: 44) { dismiss() }
                }
                Text("\(Brand.name) collects no data. There is no account, no advertising, no analytics and no server of ours: the app sends us nothing.")
                    .font(.system(size: 17)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)
                ForEach(Self.parts, id: \.0) { part in
                    Text(part.0).font(.system(size: 17, weight: .semibold)).padding(.top, 24)
                    Text(part.1).font(.system(size: 15)).foregroundStyle(Look.grey)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 34)
            .padding(.bottom, 30)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .background(Look.paper)
        .foregroundStyle(Look.ink)
    }
}
