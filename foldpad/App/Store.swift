import StoreKit
import SwiftUI

/// Foldpad Pro: one purchase (non-consumable), made here in the app. The Safari extension reads the same purchases
/// on its own side (Extension/SafariWebExtensionHandler.swift), so nothing has to be passed to it.
@MainActor
final class ProStore: ObservableObject {
    static let productID = "com.padelup.foldpad.pro"

    enum Note { case notFound, offline, failed(String) }

    @Published private(set) var product: Product?
    @Published private(set) var isPro = false
    @Published private(set) var busy = false
    @Published var note: Note?
    private var updates: Task<Void, Never>?

    init() {
        // Purchases made elsewhere (another device, Ask to Buy approved later, a refund) arrive here.
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task {
            await refresh()
            await load()
        }
    }

    func load() async {
        if product == nil, let found = try? await Product.products(for: [Self.productID]).first {
            product = found
        }
    }

    func refresh() async {
        var owned = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == Self.productID, transaction.revocationDate == nil {
                owned = true
            }
        }
        isPro = owned
    }

    func buy() async {
        await load()
        guard let product else {
            note = .offline
            return
        }
        busy = true
        defer { busy = false }
        do {
            let result = try await product.purchase()
            if case .success(let verification) = result, case .verified(let transaction) = verification {
                await transaction.finish()
                note = nil
            }
        } catch {
            note = .failed(error.localizedDescription)
        }
        await refresh()
    }

    func restore() async {
        busy = true
        defer { busy = false }
        try? await AppStore.sync()
        await refresh()
        note = isPro ? nil : .notFound
    }
}
