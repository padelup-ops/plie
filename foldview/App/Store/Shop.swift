import Observation
import StoreKit
import SwiftUI

/// Ce qu'il faut posséder pour utiliser un décor, une horloge, une fonction.
enum Access: Equatable {
    /// Offert à tout le monde.
    case free
    /// Compris dans l'achat « Pro ».
    case pro
    /// Compris dans un pack saisonnier (son identifiant : `christmas`, `halloween`, `valentine`…).
    case pack(String)
}

/// Les achats : « Pro » et les packs saisonniers. Des achats uniques (StoreKit 2), pas d'abonnement.
@Observable
final class Shop {
    static let proID = "com.padelup.foldview.pro"
    static func packID(_ pack: String) -> String { "com.padelup.foldview.pack.\(pack)" }

    /// La version gratuite accroche trois photos au plus.
    static let freePhotos = 3

    /// Ce que l'utilisateur possède.
    private(set) var isPro = false
    private(set) var ownedPacks: Set<String> = []
    /// Les produits tels que l'App Store les décrit (prix dans la monnaie de l'utilisateur).
    private(set) var products: [String: Product] = [:]
    private(set) var busy = false
    var lastError: String?

    /// Ouvre la page d'achat. `paywallPack` : le pack mis en avant, ou `nil` pour « Pro ».
    var showPaywall = false
    var paywallPack: String?

    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private var forced = false

    init() {
        #if DEBUG
        // Pour les captures : `-pro YES` débloque tout.
        if UserDefaults.standard.bool(forKey: "pro") {
            forced = true
            isPro = true
            ownedPacks = Set(Catalog.packs.map(\.id))
        }
        #endif
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task { [weak self] in
            await self?.refresh()
            await self?.loadProducts()
        }
    }

    deinit { updates?.cancel() }

    // MARK: Ce qui est permis

    func allows(_ access: Access) -> Bool {
        switch access {
        case .free: return true
        case .pro: return isPro
        case .pack(let id): return ownedPacks.contains(id)
        }
    }

    /// Vérifie le droit ; s'il manque, ouvre la page d'achat et répond non.
    @discardableResult
    func require(_ access: Access) -> Bool {
        if allows(access) { return true }
        if case .pack(let id) = access { paywallPack = id } else { paywallPack = nil }
        showPaywall = true
        return false
    }

    /// Le prix affiché d'un produit, ou le prix prévu tant que l'App Store n'a pas répondu.
    func price(_ productID: String) -> String {
        if let product = products[productID] { return product.displayPrice }
        return productID == Shop.proID ? T("4,99 €", "€4.99") : T("1,99 €", "€1.99")
    }

    // MARK: Acheter

    @MainActor
    func loadProducts() async {
        let ids = [Shop.proID] + Catalog.packs.map { Shop.packID($0.id) }
        guard let found = try? await Product.products(for: ids) else { return }
        var byID: [String: Product] = [:]
        for product in found { byID[product.id] = product }
        products = byID
        if byID.isEmpty, !forced, Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" {
            // Version TestFlight, et l'App Store ne connaît encore aucun de nos achats (ils ne sont pas créés sur
            // App Store Connect) : rien ne peut s'acheter, donc les testeurs voient tout. Dès que les achats existent,
            // cette porte se referme d'elle-même.
            forced = true
            isPro = true
            ownedPacks = Set(Catalog.packs.map(\.id))
        }
    }

    @MainActor
    func buy(_ productID: String) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        lastError = nil
        if products[productID] == nil { await loadProducts() }
        guard let product = products[productID] else {
            lastError = T("L'App Store ne répond pas. Réessaie dans un instant.", "The App Store is not responding. Try again in a moment.")
            return
        }
        do {
            let result = try await product.purchase()
            if case .success(let verification) = result, case .verified(let transaction) = verification {
                await transaction.finish()
                await refresh()
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// « Restaurer les achats ».
    @MainActor
    func restore() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        lastError = nil
        do {
            try await AppStore.sync()
            await refresh()
            if !isPro, ownedPacks.isEmpty {
                lastError = T("Aucun achat à restaurer sur ce compte.", "No purchase to restore on this account.")
            }
        } catch {
            lastError = error.localizedDescription
        }
    }

    /// Relit ce que l'utilisateur possède.
    @MainActor
    func refresh() async {
        guard !forced else { return }
        var pro = false
        var packs: Set<String> = []
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement, transaction.revocationDate == nil else { continue }
            if transaction.productID == Shop.proID {
                pro = true
            } else if let pack = Catalog.packs.first(where: { Shop.packID($0.id) == transaction.productID }) {
                packs.insert(pack.id)
            }
        }
        isPro = pro
        ownedPacks = packs
    }
}
