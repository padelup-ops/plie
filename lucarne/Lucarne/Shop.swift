import StoreKit
import SwiftUI

// MARK: - La boutique

/// La boutique : un seul achat, Lucarne Pro, payé une fois pour toujours. Le jeu est gratuit et montre une publicité
/// entre deux parties, de temps en temps ; avec Lucarne Pro, il n'y en a plus aucune.
@Observable
final class Shop {
    static let proID = "com.padelup.lucarne.pro"
    private static let ownedKey = "lucarne.pro"

    /// Lucarne Pro tel que l'App Store le décrit (son prix, dans la monnaie du joueur). `nil` tant qu'il n'est pas chargé.
    var pro: Product?
    /// Le joueur a-t-il Lucarne Pro ?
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
    var price: String { pro?.displayPrice ?? "2,99 €" }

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
        message = owned ? T("Lucarne Pro est de retour. Plus aucune pub.", "Lucarne Pro is back. No more ads.")
            : T("Rien à restaurer sur ce compte.", "Nothing to restore on this account.")
    }
}

// MARK: - La carte Lucarne Pro

/// La carte d'achat : ce que Lucarne Pro apporte, son prix, et de quoi retrouver un achat déjà fait.
struct ProView: View {
    @Environment(Shop.self) private var shop
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                Image(systemName: shop.owned ? "checkmark.seal.fill" : "star.circle.fill")
                    .font(.system(size: 46, weight: .bold))
                    .foregroundStyle(Ink.gold)
                    .padding(.top, 24)
                Text("Lucarne Pro")
                    .font(.round(30, .black))
                    .foregroundStyle(Ink.chalk)
                Text(shop.owned ? T("Tu l'as. Merci !", "It's yours. Thank you!") : T("Le jeu, sans aucune publicité.", "The game, with no ads at all."))
                    .font(.round(16, .heavy))
                    .foregroundStyle(Ink.gold)
            }
            VStack(alignment: .leading, spacing: 12) {
                line("nosign", T("Plus aucune pub entre les parties", "No more ads between runs"))
                line("infinity", T("Payé une fois, valable pour toujours", "Pay once, keep it forever"))
                line("iphone", T("Sur tous tes appareils, avec le même compte Apple", "On all your devices, with the same Apple account"))
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Ink.card))
            if let message = shop.message {
                Text(message)
                    .font(.round(14, .heavy))
                    .foregroundStyle(Ink.chalk)
                    .multilineTextAlignment(.center)
            }
            if !shop.owned {
                Button {
                    Haptics.tap()
                    Task { await shop.buy() }
                } label: {
                    HStack(spacing: 8) {
                        if shop.working { ProgressView().tint(Ink.night) }
                        Text(T("Passer à Pro · \(shop.price)", "Go Pro · \(shop.price)"))
                    }
                    .font(.round(20, .black))
                    .frame(maxWidth: .infinity, minHeight: 54)
                }
                .buttonStyle(PitchButton())
                .disabled(shop.working)
                Button {
                    Haptics.tap()
                    Task { await shop.restore() }
                } label: {
                    Text(T("Restaurer mes achats", "Restore purchases")).frame(maxWidth: .infinity)
                }
                .buttonStyle(PitchButton(filled: false))
                .disabled(shop.working)
            }
            Button {
                dismiss()
            } label: {
                Text(shop.owned ? T("Terminé", "Done") : T("Plus tard", "Not now"))
                    .font(.round(15, .heavy))
                    .foregroundStyle(Ink.dim)
                    .frame(maxWidth: .infinity, minHeight: 36)
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 22)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
        .background(Ink.deep.ignoresSafeArea())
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
                .font(.round(15, .heavy))
                .foregroundStyle(Ink.chalk)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
