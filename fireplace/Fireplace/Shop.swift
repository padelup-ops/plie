import StoreKit
import SwiftUI

/// La boutique : un seul achat, Fireplace+, payé une fois pour toujours.
///
/// Le feu, le chat et le relief sont gratuits. Fireplace+ ajoute le décor de Noël (guirlande, cadeaux, bonnet du chat)
/// et les veilles longues ; les ambiances à venir s'y ajouteront.
@Observable
final class Shop {
    static let passID = "com.padelup.fireplace.plus"

    /// L'achat tel que l'App Store le décrit (son prix, dans la monnaie de l'acheteur). `nil` tant qu'il n'est pas chargé.
    var pass: Product?
    /// Fireplace+ est-il acheté ?
    var owned: Bool
    /// Un achat ou une restauration est en cours.
    var working = false
    /// Ce qu'il faut dire après un achat ou une restauration.
    var message: String?
    /// Le nombre d'achats aboutis depuis le lancement : chacun vaut un merci (la boîte à musique).
    private(set) var thanks = 0

    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        // Ce qu'on savait au dernier lancement, pour ne pas faire attendre : l'App Store confirme juste après.
        owned = defaults.bool(forKey: "plus")
        #if DEBUG
        if defaults.bool(forKey: "unlockAll") { owned = true }
        #endif
        // Un achat peut arriver à tout moment (autre appareil, partage familial, remboursement).
        updates = Task { [weak self] in
            for await _ in Transaction.updates { await self?.refresh() }
        }
    }

    deinit { updates?.cancel() }

    /// Le prix à afficher : celui de l'App Store, ou à défaut celui qu'on vise.
    var price: String { pass?.displayPrice ?? "0,99 €" }

    @MainActor
    func start() async {
        if let found = try? await Product.products(for: [Shop.passID]).first { pass = found }
        await refresh()
    }

    /// Relit auprès de l'App Store ce qui a été acheté.
    @MainActor
    func refresh() async {
        var has = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement, transaction.productID == Shop.passID, transaction.revocationDate == nil {
                has = true
            }
        }
        #if DEBUG
        if defaults.bool(forKey: "unlockAll") { has = true }
        #endif
        owned = has
        defaults.set(has, forKey: "plus")
    }

    @MainActor
    func buy() async {
        guard !working else { return }
        if pass == nil { await start() }
        guard let pass else {
            message = T("La boutique ne répond pas. Vérifiez votre connexion et réessayez.", "The store isn't responding. Check your connection and try again.")
            return
        }
        working = true
        defer { working = false }
        do {
            switch try await pass.purchase() {
            case .success(let result):
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await refresh()
                    message = T("Merci ! Fireplace+ est à vous.", "Thank you! Fireplace+ is yours.")
                    thanks += 1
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
        message = owned ? T("Merci ! Fireplace+ est à vous.", "Thank you! Fireplace+ is yours.")
            : T("Rien à restaurer sur ce compte.", "Nothing to restore on this account.")
    }
}
