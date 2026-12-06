import StoreKit
import Observation
import Foundation

// MARK: - Boutique (StoreKit 2)

/// Un seul achat non-consommable : Rewind Mirror Pro.
@Observable @MainActor
final class Store {
    static let productID = "com.padelup.dejavu.pro"

    var product: Product?
    var isPro: Bool = false
    var isPurchasing: Bool = false
    var message: String?

    @ObservationIgnored private var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await self?.refreshEntitlements()
            }
        }
    }

    /// Charge le produit et vérifie les droits.
    func load() async {
        do {
            product = try await Product.products(for: [Self.productID]).first
        } catch {
            message = T("La boutique ne répond pas pour le moment.", "Store unavailable right now.")
        }
        await refreshEntitlements()
    }

    /// Achète le produit Pro.
    func buy() async {
        guard let product else {
            message = T("Le produit n'est pas disponible pour le moment.", "Product not available right now.")
            return
        }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refreshEntitlements()
                    message = T("Merci ! Rewind Mirror Pro est débloqué.", "Thanks! Rewind Mirror Pro is unlocked.")
                } else {
                    message = T("L'achat n'a pas pu être vérifié.", "Purchase could not be verified.")
                }
            case .pending:
                message = T("Achat en attente de validation.", "Purchase pending approval.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = T("L'achat n'a pas abouti. Réessaie dans un instant.", "Purchase didn't go through. Try again in a moment.")
        }
    }

    /// Restaure les achats.
    func restore() async {
        do {
            try await AppStore.sync()
        } catch {
            message = T("Impossible de restaurer les achats pour le moment.", "Could not restore purchases right now.")
        }
        await refreshEntitlements()
        if isPro {
            message = T("Achats restaurés.", "Purchases restored.")
        }
    }

    /// Vérifie les transactions actuelles.
    private func refreshEntitlements() async {
        var owned = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               transaction.productID == Self.productID,
               transaction.revocationDate == nil {
                owned = true
            }
        }
        #if DEBUG
        if DemoFeed.unlockAll {
            isPro = true
            return
        }
        #endif
        // Builds de test (TestFlight / Xcode) : tout est offert sauf si simulateFree est actif.
        let isTestBuild = Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        let simulateFree = UserDefaults.standard.bool(forKey: "tester.simulateFree")
        isPro = owned || (isTestBuild && !simulateFree)
    }

    /// Prix affiché (fallback si le produit n'est pas encore chargé).
    var priceText: String {
        product?.displayPrice ?? "6,99 €"
    }
}