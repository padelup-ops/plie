import Foundation
import StoreKit
import Capacitor

// Pass Arène : l'achat unique du jeu, via StoreKit 2.
// Côté page : window.Capacitor.nativePromise('LumenStore', 'product' | 'purchase' | 'restore' | 'entitlement')
// et l'évènement « pass ». Aucune méthode ne rejette : en cas de souci la réponse porte owned/available à false
// et un champ error, pour que la page n'ait qu'un seul chemin à gérer.
@objc(LumenStorePlugin)
public class LumenStorePlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "LumenStorePlugin"
    public let jsName = "LumenStore"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "product", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "purchase", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "restore", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "entitlement", returnType: CAPPluginReturnPromise)
    ]

    private static let passId = "com.padelup.lumenclash.pass"

    private var updatesTask: Task<Void, Never>?
    // Un seul achat à la fois : deux appuis rapides ne doivent pas ouvrir deux feuilles de paiement.
    // Le verrou expire tout seul : si StoreKit ne répondait jamais, l'achat ne resterait pas bloqué jusqu'au
    // prochain lancement (une fois la feuille d'Apple affichée, elle empêche de toute façon un second appui).
    private static let purchaseGuardSeconds: TimeInterval = 60
    private let purchaseLock = NSLock()
    private var purchaseStartedAt: Date?

    deinit {
        updatesTask?.cancel()
    }

    override public func load() {
        // Écoute dès le lancement : un achat approuvé plus tard (« Demander à acheter »), fait sur un autre
        // appareil ou remboursé arrive ici, hors de tout appel de la page.
        updatesTask = Task { [weak self] in
            for await update in StoreKit.Transaction.updates {
                guard let plugin = self else { return }
                await plugin.handleUpdate(update)
            }
        }
    }

    // MARK: - Méthodes appelées par la page

    @objc func product(_ call: CAPPluginCall) {
        Task {
            do {
                let found = try await StoreKit.Product.products(for: [LumenStorePlugin.passId])
                if let item = found.first {
                    call.resolve([
                        "available": true,
                        "id": item.id,
                        "title": item.displayName,
                        "price": item.displayPrice
                    ])
                } else {
                    call.resolve(self.missingProduct("product-not-found"))
                }
            } catch {
                call.resolve(self.missingProduct(error.localizedDescription))
            }
        }
    }

    @objc func purchase(_ call: CAPPluginCall) {
        if !beginPurchase() {
            call.resolve(["owned": false, "error": "purchase-in-progress"])
            return
        }
        Task {
            let payload = await self.runPurchase()
            self.endPurchase()
            call.resolve(payload)
        }
    }

    @objc func restore(_ call: CAPPluginCall) {
        Task {
            // La synchronisation peut échouer (hors ligne, identification annulée) : on répond quand même
            // avec ce que l'appareil sait déjà.
            var failure: String?
            var cancelled = false
            do {
                try await AppStore.sync()
            } catch {
                if let storeError = error as? StoreKitError, case .userCancelled = storeError {
                    cancelled = true
                } else {
                    failure = error.localizedDescription
                }
            }
            var payload = await self.entitlementPayload()
            let owned = (payload["owned"] as? Bool) ?? false
            if !owned {
                if cancelled {
                    payload["cancelled"] = true
                }
                if let message = failure {
                    payload["error"] = message
                }
            }
            call.resolve(payload)
        }
    }

    @objc func entitlement(_ call: CAPPluginCall) {
        Task {
            let payload = await self.entitlementPayload()
            call.resolve(payload)
        }
    }

    // MARK: - StoreKit

    private func runPurchase() async -> [String: Any] {
        do {
            let found = try await StoreKit.Product.products(for: [LumenStorePlugin.passId])
            guard let item = found.first else {
                return ["owned": false, "error": "product-not-found"]
            }
            let outcome = try await item.purchase()
            switch outcome {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    // Sans finish(), StoreKit représente la transaction à chaque lancement.
                    await transaction.finish()
                    return ["owned": true, "jws": verification.jwsRepresentation]
                }
                // Signature non reconnue par l'appareil : on n'accorde rien.
                return ["owned": false, "error": "unverified"]
            case .userCancelled:
                return ["owned": false, "cancelled": true]
            case .pending:
                return ["owned": false, "pending": true]
            @unknown default:
                return ["owned": false, "error": "unknown-result"]
            }
        } catch {
            return ["owned": false, "error": error.localizedDescription]
        }
    }

    // Ce que l'App Store accorde en ce moment : achat vérifié, du bon produit, non remboursé.
    private func entitlementPayload() async -> [String: Any] {
        for await result in StoreKit.Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            if transaction.productID == LumenStorePlugin.passId && transaction.revocationDate == nil {
                return ["owned": true, "jws": result.jwsRepresentation]
            }
        }
        return ["owned": false]
    }

    private func handleUpdate(_ update: VerificationResult<StoreKit.Transaction>) async {
        guard case .verified(let transaction) = update else { return }
        await transaction.finish()
        guard transaction.productID == LumenStorePlugin.passId else { return }
        // Un remboursement arrive aussi par ici : revocationDate est alors renseignée, la page retire le Pass.
        let owned = transaction.revocationDate == nil
        notifyListeners("pass", data: ["owned": owned, "jws": update.jwsRepresentation])
    }

    // MARK: - Utilitaires

    private func missingProduct(_ reason: String) -> [String: Any] {
        return [
            "available": false,
            "id": LumenStorePlugin.passId,
            "title": "",
            "price": "",
            "error": reason
        ]
    }

    private func beginPurchase() -> Bool {
        purchaseLock.lock()
        defer { purchaseLock.unlock() }
        let now = Date()
        if let started = purchaseStartedAt, now.timeIntervalSince(started) < LumenStorePlugin.purchaseGuardSeconds {
            return false
        }
        purchaseStartedAt = now
        return true
    }

    private func endPurchase() {
        purchaseLock.lock()
        purchaseStartedAt = nil
        purchaseLock.unlock()
    }
}
