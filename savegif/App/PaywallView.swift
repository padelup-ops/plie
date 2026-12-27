// SAVEGIF : l'écran d'achat de SaveGIF Pro. Ce que Pro débloque, le prix donné par l'App Store,
// la restauration des achats. Il s'ouvre quand on touche une fonction Pro sans essai restant.
import SwiftUI

struct PaywallView: View {
    /// La fonction qui a ouvert l'écran (affichée en premier), s'il y en a une.
    var reason: ProFeature?
    @Environment(\.dismiss) private var dismiss

    private var features: [ProFeature] {
        guard let reason else { return ProFeature.allCases }
        return [reason] + ProFeature.allCases.filter { $0 != reason }
    }

    var body: some View {
        let store = ProStore.shared
        return ScrollView {
            VStack(spacing: 14) {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Theme.forest)
                            .frame(width: 36, height: 36)
                            .background(Theme.mist, in: Circle())
                    }
                    .accessibilityLabel(tr("Close", "Fermer"))
                }
                HStack(spacing: 8) {
                    Logo(size: 30)
                    Text("Pro")
                        .font(.system(size: 30, weight: .heavy))
                        .tracking(-0.8)
                        .foregroundStyle(Theme.forest)
                }
                Text(headline(store))
                    .font(.system(size: 15))
                    .foregroundStyle(Theme.gray)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(features) { feature in
                        HStack(spacing: 12) {
                            Image(systemName: feature.icon)
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(Theme.forest)
                                .frame(width: 36, height: 36)
                                .background(Theme.lime, in: Circle())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(feature.title)
                                    .font(.system(size: 16, weight: .heavy))
                                    .foregroundStyle(Theme.forest)
                                Text(feature.detail)
                                    .font(.system(size: 13))
                                    .foregroundStyle(Theme.gray)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .padding(16)
                .background(Theme.mist, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                if store.isPro {
                    Label(tr("SaveGIF Pro is unlocked. Thank you!", "SaveGIF Pro est débloqué. Merci !"), systemImage: "checkmark.seal.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.forest)
                        .padding(.top, 4)
                    Button(tr("Continue", "Continuer")) { dismiss() }
                        .buttonStyle(PillButtonStyle())
                } else {
                    Button {
                        Task { await store.buy() }
                    } label: {
                        if store.busy {
                            ProgressView().tint(.white)
                        } else if let price = store.price {
                            Text(tr("Unlock · ", "Débloquer · ") + price)
                        } else {
                            Text(tr("Unlock SaveGIF Pro", "Débloquer SaveGIF Pro"))
                        }
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(store.busy)
                    Text(tr("One purchase, yours forever. No subscription.", "Un seul achat, pour toujours. Pas d'abonnement."))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.forest)
                    Button(tr("Restore my purchase", "Restaurer mon achat")) {
                        Task { await store.restore() }
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Theme.gray)
                    .disabled(store.busy)
                }
                if !store.message.isEmpty {
                    Text(store.message)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Theme.red)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 14)
            .padding(.bottom, 24)
        }
        .background(Color.white)
        .preferredColorScheme(.light)
        .task { await store.load() }
    }

    private func headline(_ store: ProStore) -> String {
        if store.isPro {
            return tr("Everything is open.", "Tout est ouvert.")
        }
        if reason == .keyboard || reason == .shortcuts {
            return tr("Saving GIFs stays free. The keyboard and the automation shortcuts come with Pro.",
                      "Enregistrer des GIFs reste gratuit. Le clavier et les raccourcis d'automatisation viennent avec Pro.")
        }
        switch store.triesLeft {
        case 0:
            return tr("Your \(ProAccess.freeTries) free tries are used. Saving GIFs stays free; Pro opens everything else.",
                      "Tes \(ProAccess.freeTries) essais gratuits sont utilisés. Enregistrer des GIFs reste gratuit ; Pro ouvre tout le reste.")
        case 1:
            return tr("Saving GIFs is free. You have 1 free try left for the Pro tools.",
                      "Enregistrer des GIFs est gratuit. Il te reste 1 essai gratuit des outils Pro.")
        default:
            return tr("Saving GIFs is free. You have \(store.triesLeft) free tries left for the Pro tools.",
                      "Enregistrer des GIFs est gratuit. Il te reste \(store.triesLeft) essais gratuits des outils Pro.")
        }
    }
}

/// La petite étiquette « PRO » posée sur ce qui demande l'achat.
struct ProBadge: View {
    var body: some View {
        Text("PRO")
            .font(.system(size: 9, weight: .heavy))
            .tracking(0.4)
            .foregroundStyle(Theme.forest)
            .padding(.horizontal, 5)
            .frame(height: 15)
            .background(Theme.lime, in: Capsule())
            .accessibilityLabel("SaveGIF Pro")
    }
}
