import SwiftUI

// L'abonnement, en maquette : 9,99 $ par mois ou 39,99 $ par an, 7 jours d'essai. Rien n'est facturé :
// StoreKit sera branché à l'étape suivante.

struct PaywallView: View {
    @Environment(PactStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var yearly = true

    static let monthly = 9.99, yearlyPrice = 39.99
    private var saving: Int { Int(((1 - Self.yearlyPrice / (Self.monthly * 12)) * 100).rounded(.down)) }

    var body: some View {
        let on = store.state.premiumPreview
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    Text("\(Brand.name)+").font(.system(size: 28, weight: .semibold)).tracking(-0.7)
                    PouchBadge(text: on ? "Preview on" : "Preview")
                    Spacer()
                    RoundButton(icon: "xmark", label: "Close", size: 44) { dismiss() }
                }
                Text("The counter, the basic plan and the Craving SOS stay free. Plus adds the rest.")
                    .font(.system(size: 17)).foregroundStyle(Look.grey)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 8)

                VStack(alignment: .leading, spacing: 15) {
                    perk("person.2", "Unlimited duo pacts")
                    perk("target", "Advanced money goals, one after another")
                    perk("chart.bar", "Full stats and history")
                    perk("square.grid.2x2", "Premium home and lock screen widgets")
                    perk("slider.horizontal.3", "Custom taper plans")
                }
                .padding(.top, 24)

                VStack(spacing: 10) {
                    ChoiceCard(chosen: yearly) { choose(true) } content: {
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 8) {
                                Text("Yearly").font(.system(size: 17, weight: .semibold))
                                PouchBadge(text: "Save \(saving)%").scaleEffect(0.82, anchor: .leading)
                            }
                            Text("$39.99 a year after a 7-day free trial").font(.system(size: 15)).foregroundStyle(Look.grey)
                            Text("That is $3.33 a month").font(.system(size: 14)).foregroundStyle(Look.faint)
                        }
                    }
                    ChoiceCard(chosen: !yearly) { choose(false) } content: {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Monthly").font(.system(size: 17, weight: .semibold))
                            Text("$9.99 a month after a 7-day free trial").font(.system(size: 15)).foregroundStyle(Look.grey)
                        }
                    }
                }
                .padding(.top, 26)

                Button(on ? "Turn preview off" : "Try 7 days free") {
                    Feel.success()
                    withAnimation(.smooth(duration: 0.3)) { store.update { $0.premiumPreview.toggle() } }
                }
                .buttonStyle(BlackCapsule(width: 250))
                .frame(maxWidth: .infinity)
                .padding(.top, 26)

                Text("Prototype: nothing is charged and no purchase is made. This button only switches the preview on. Real subscriptions, with Restore Purchases and the App Store terms, come in the next build.")
                    .font(.system(size: 13)).foregroundStyle(Look.faint)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 14)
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

    private func choose(_ y: Bool) {
        Feel.press(0.4)
        withAnimation(.smooth(duration: 0.2)) { yearly = y }
    }

    private func perk(_ icon: String, _ text: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.system(size: 17, weight: .medium)).frame(width: 26)
            Text(text).font(.system(size: 17))
        }
    }
}
