import Foundation
import Observation
import StoreKit

// Le Pass : un seul achat, pour toujours. Pas d'abonnement, pas de crédits, pas d'essai qui se transforme.

@MainActor @Observable
final class PassStore {
    static let shared = PassStore()
    static let productID = "com.padelup.tacot.pass"

    private(set) var bought = false
    private(set) var product: Product?
    private(set) var busy = false
    var message: String?
    @ObservationIgnored private var updates: Task<Void, Never>?

    /// Version de développement (Xcode) : on peut simuler l'achat pour voir les deux états. Jamais sur TestFlight ni sur
    /// l'App Store : Apple vérifie l'appli dans le même mode que TestFlight, où le vrai achat se teste sans rien payer.
    #if DEBUG
    let isTestBuild = true
    #else
    let isTestBuild = false
    #endif
    var simulated = UserDefaults.standard.bool(forKey: "testPass") {
        didSet { UserDefaults.standard.set(simulated, forKey: "testPass") }
    }

    var owned: Bool { bought || (isTestBuild && simulated) }
    /// Le prix vient toujours de l'App Store, dans la monnaie du pays.
    var price: String? { product?.displayPrice ?? (Launch.screen == nil ? nil : "2,99 €") }

    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await update in StoreKit.Transaction.updates {
                if case .verified(let t) = update { await t.finish() }
                await self?.refresh()
            }
        }
        Task {
            await load()
            await refresh()
        }
    }

    func load() async {
        if product == nil { product = try? await Product.products(for: [Self.productID]).first }
    }

    func refresh() async {
        var has = false
        for await entitlement in StoreKit.Transaction.currentEntitlements {
            if case .verified(let t) = entitlement, t.productID == Self.productID, t.revocationDate == nil { has = true }
        }
        bought = has
    }

    func buy() async {
        message = nil
        busy = true
        defer { busy = false }
        await load()
        guard let product else {
            message = tr("L'App Store ne répond pas pour l'instant. Réessayez dans un moment.")
            return
        }
        do {
            switch try await product.purchase() {
            case .success(.verified(let t)):
                await t.finish()
                await refresh()
            case .success(.unverified):
                message = tr("L'achat n'a pas pu être vérifié. Vous n'avez rien perdu : touchez « Restaurer un achat ».")
            case .pending:
                message = tr("L'achat attend une validation. Le Pass s'ouvrira tout seul.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = tr("L'achat n'a pas abouti. Réessayez dans un moment.")
        }
    }

    func restore() async {
        message = nil
        busy = true
        defer { busy = false }
        try? await AppStore.sync()
        await refresh()
        if !bought { message = tr("Aucun Pass trouvé sur ce compte Apple.") }
    }
}
