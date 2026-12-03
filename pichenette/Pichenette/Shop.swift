import StoreKit
import SwiftUI

// MARK: - La boutique

/// La boutique : un seul achat, Punching Pro, payé une fois pour toujours. Le jeu est gratuit et montre une publicité
/// entre deux parties, de temps en temps ; avec Punching Pro, il n'y en a plus aucune.
@Observable
final class Shop {
    static let proID = "com.padelup.pichenette.pro"
    private static let ownedKey = "punching.pro"

    /// Punching Pro tel que l'App Store le décrit (son prix, dans la monnaie du joueur). `nil` tant qu'il n'est pas chargé.
    var pro: Product?
    /// Le joueur a-t-il Punching Pro ?
    private(set) var owned: Bool
    /// Un achat ou une restauration est en cours.
    var working = false
    /// Ce qu'il faut dire au joueur après un achat ou une restauration.
    var message: String?

    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        // Ce qu'on savait au dernier lancement, pour ne pas faire attendre : l'App Store confirme juste après.
        owned = defaults.bool(forKey: Shop.ownedKey)
        guard Shot.route == nil else {
            owned = false
            return
        }
        // Un achat peut arriver à tout moment (autre appareil, remboursement).
        updates = Task { [weak self] in
            for await _ in Transaction.updates { await self?.refresh() }
        }
    }

    deinit { updates?.cancel() }

    /// Le prix à afficher : celui de l'App Store, ou à défaut celui qu'on vise.
    var price: String { pro?.displayPrice ?? T("0,99 €", "$0.99") }

    @MainActor
    func start() async {
        guard Shot.route == nil else { return }
        if let found = try? await Product.products(for: [Shop.proID]).first { pro = found }
        await refresh()
    }

    /// Relit auprès de l'App Store ce que le joueur possède.
    @MainActor
    func refresh() async {
        var has = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement, transaction.productID == Shop.proID, transaction.revocationDate == nil {
                has = true
            }
        }
        owned = has
        defaults.set(has, forKey: Shop.ownedKey)
    }

    @MainActor
    func buy() async {
        guard !working else { return }
        if pro == nil { await start() }
        guard let pro else {
            message = T("La boutique ne répond pas. Vérifie ta connexion et réessaie.", "The store isn't responding. Check your connection and try again.")
            return
        }
        working = true
        defer { working = false }
        do {
            switch try await pro.purchase() {
            case .success(let result):
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await refresh()
                    message = T("Merci ! Plus aucune pub.", "Thank you! No more ads.")
                } else {
                    message = T("L'achat n'a pas abouti.", "The purchase didn't go through.")
                }
            case .pending:
                message = T("L'achat attend une validation.", "The purchase is waiting for approval.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = T("L'achat n'a pas abouti.", "The purchase didn't go through.")
        }
    }

    @MainActor
    func restore() async {
        guard !working else { return }
        working = true
        defer { working = false }
        try? await AppStore.sync()
        await refresh()
        message = owned ? T("Punching Pro est de retour. Plus aucune pub.", "Punching Pro is back. No more ads.")
            : T("Rien à restaurer sur ce compte.", "Nothing to restore on this account.")
    }
}

// MARK: - La carte Punching Pro

/// La carte d'achat : ce que Punching Pro apporte, son prix, de quoi retrouver un achat déjà fait, et les choix de
/// publicité là où la loi les demande.
struct ProView: View {
    @Environment(Shop.self) private var shop
    @Environment(Ads.self) private var ads
    @Environment(\.dismiss) private var dismiss
    @State private var copied = false

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Image(systemName: shop.owned ? "checkmark.seal.fill" : "bolt.circle.fill")
                    .font(.system(size: 46, weight: .bold))
                    .foregroundStyle(Ink.gold)
                    .padding(.top, 26)
                Text("PUNCHING PRO")
                    .font(.punch(34))
                    .foregroundStyle(.white)
                Text(shop.owned ? T("Tu l'as. Merci !", "It's yours. Thank you!") : T("Le jeu, sans aucune publicité.", "The game, with no ads at all."))
                    .font(.system(size: 16, weight: .bold))
                    .foregroundStyle(Ink.gold)
            }
            VStack(alignment: .leading, spacing: 12) {
                line("nosign", T("Plus aucune pub entre les parties", "No more ads between games"))
                line("infinity", T("Payé une fois, gardé pour toujours", "Pay once, keep it forever"))
                line("iphone.and.arrow.forward", T("Valable sur tous tes appareils", "Works on all your devices"))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.white.opacity(0.07)))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Ink.line, lineWidth: 1))
            if let message = shop.message {
                Text(message)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(.white)
                    .multilineTextAlignment(.center)
            }
            if !shop.owned {
                Button {
                    Haptics.tap()
                    Task { await shop.buy() }
                } label: {
                    HStack(spacing: 8) {
                        if shop.working { ProgressView().tint(.white) }
                        Text(T("ENLEVER LES PUBS · \(shop.price)", "REMOVE ADS · \(shop.price)"))
                    }
                    .font(.punch(22))
                    .frame(maxWidth: .infinity)
                    .frame(height: 56)
                }
                .buttonStyle(PunchButton())
                .disabled(shop.working)
                Button {
                    Haptics.tap()
                    Task { await shop.restore() }
                } label: {
                    Text(T("Restaurer mes achats", "Restore purchases"))
                        .font(.system(size: 15, weight: .bold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 46)
                }
                .buttonStyle(PunchButton(fill: Color.white.opacity(0.1), border: true))
                .disabled(shop.working)
                if ads.hasChoices {
                    Button {
                        Haptics.tap()
                        ads.showChoices()
                    } label: {
                        Text(T("Mes choix de publicité", "My ad choices"))
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(Ink.dim)
                            .underline()
                            .frame(maxWidth: .infinity, minHeight: 30)
                    }
                    .buttonStyle(.plain)
                }
                if Ads.trial { testDevice }
            }
            Button {
                dismiss()
            } label: {
                Text(shop.owned ? T("Terminé", "Done") : T("Plus tard", "Not now"))
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Ink.dim)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .background(Ink.panel.ignoresSafeArea())
        .presentationDetents([.large])
        .task { await shop.start() }
        .onDisappear { shop.message = nil }
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Ink.gold)
                .frame(width: 26)
            Text(text)
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// En version d'essai seulement : l'identifiant publicitaire de l'appareil, à copier dans AdMob (« Appareils de
    /// test ») pour y voir des annonces de test sans risque pour le compte.
    private var testDevice: some View {
        VStack(spacing: 4) {
            Text(T("Appareil de test AdMob (version d'essai)", "AdMob test device (trial build)"))
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(Ink.dim)
            if let id = Ads.deviceID {
                Button {
                    UIPasteboard.general.string = id
                    copied = true
                } label: {
                    Text(copied ? T("Copié", "Copied") : id)
                        .font(.system(size: 11, weight: .medium).monospaced())
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .buttonStyle(.plain)
            } else {
                Text(T("Autorise le suivi (Réglages > Punching) pour le voir.", "Allow tracking (Settings > Punching) to see it."))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(Ink.dim)
            }
        }
        .padding(.top, 2)
    }
}
