import Foundation
import Capacitor
import StoreKit

/**
 * Repline Pass: the app's one purchase, a non-consumable bought once (StoreKit 2).
 *
 *   const Pass = registerPlugin('Pass')
 *   await Pass.status()     // { owned, price, available }
 *   await Pass.purchase()   // { owned: true } | { owned: false, pending: true } | rejects "cancelled"
 *   await Pass.restore()    // { owned }
 *   Pass.addListener('change', ({ owned }) => …)   // a purchase approved later, a refund
 *
 * What the phone owns is read from Transaction.currentEntitlements each time: the App Store's
 * signed answer, which also covers a reinstall and a second device on the same Apple Account.
 * Nothing is kept here; the page keeps the last answer for a launch without a network
 * (src/lib/pass.js).
 */
@objc(PassPlugin)
public class PassPlugin: CAPPlugin, CAPBridgedPlugin {
    public let identifier = "PassPlugin"
    public let jsName = "Pass"
    public let pluginMethods: [CAPPluginMethod] = [
        CAPPluginMethod(name: "status", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "purchase", returnType: CAPPluginReturnPromise),
        CAPPluginMethod(name: "restore", returnType: CAPPluginReturnPromise),
    ]

    static let productId = "com.padelup.repline.pass"
    private var updates: Task<Void, Never>?

    override public func load() {
        // Purchases that finish outside a purchase() call: Ask to Buy approved, a purchase made on
        // another device, a refund.
        updates = Task.detached { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                }
                await self?.announce()
            }
        }
    }

    deinit { updates?.cancel() }

    private func owned() async -> Bool {
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.productID == PassPlugin.productId,
               transaction.revocationDate == nil {
                return true
            }
        }
        return false
    }

    private func announce() async {
        let has = await owned()
        notifyListeners("change", data: ["owned": has])
    }

    private func product() async -> Product? {
        return try? await Product.products(for: [PassPlugin.productId]).first
    }

    @objc func status(_ call: CAPPluginCall) {
        Task {
            let has = await owned()
            let item = await product()
            var out: [String: Any] = ["owned": has, "available": item != nil]
            if let item = item { out["price"] = item.displayPrice }
            call.resolve(out)
        }
    }

    @objc func purchase(_ call: CAPPluginCall) {
        Task {
            guard let item = await product() else {
                call.reject("The purchase is not available right now", "unavailable")
                return
            }
            do {
                let result = try await item.purchase()
                switch result {
                case .success(let verification):
                    if case .verified(let transaction) = verification {
                        await transaction.finish()
                        call.resolve(["owned": true])
                    } else {
                        call.reject("The purchase could not be verified", "unverified")
                    }
                case .pending:
                    call.resolve(["owned": false, "pending": true])
                case .userCancelled:
                    call.reject("Cancelled", "cancelled")
                @unknown default:
                    call.reject("Unknown purchase result", "failed")
                }
            } catch {
                call.reject(error.localizedDescription, "failed")
            }
        }
    }

    @objc func restore(_ call: CAPPluginCall) {
        Task {
            // Asks the App Store again (this may show the Apple Account sign-in), then reads what
            // the account owns.
            try? await AppStore.sync()
            let has = await owned()
            call.resolve(["owned": has])
        }
    }
}
