import Foundation
import SafariServices
import StoreKit

/// Foldpad's extension does its work in the page (foldpad.js, wide.js). It asks two things here, through its
/// background script (background.js):
/// - whether Foldpad Pro was bought: the purchase is made in the app, and the extension, part of the same app, reads
///   the same App Store purchases on the phone;
/// - `sync`: the person's settings, which the app shows and changes too (SharedPrefs): the latest are kept.
final class SafariWebExtensionHandler: NSObject, NSExtensionRequestHandling {
    static let proID = "com.padelup.foldpad.pro"

    func beginRequest(with context: NSExtensionContext) {
        let message = (context.inputItems.first as? NSExtensionItem)?.userInfo?[SFExtensionMessageKey] as? [String: Any]
        if message?["type"] as? String == "sync" {
            let values = message?["values"] as? [String: Any] ?? [:]
            let stamp = (message?["stamp"] as? NSNumber)?.doubleValue ?? 0
            var reply: [String: Any] = ["stamp": 0]
            if let kept = SharedPrefs.meet(values: values, stamp: stamp) {
                reply = ["values": kept.values, "stamp": kept.stamp]
            }
            let response = NSExtensionItem()
            response.userInfo = [SFExtensionMessageKey: reply]
            context.completeRequest(returningItems: [response], completionHandler: nil)
            return
        }
        Task {
            let reply = await Self.answer()
            let response = NSExtensionItem()
            response.userInfo = [SFExtensionMessageKey: reply]
            context.completeRequest(returningItems: [response], completionHandler: nil)
        }
    }

    /// { pro, test, price }: Pro bought or not; a test build (TestFlight, Xcode); the price in the App Store, if it
    /// answers quickly (shown on the popup's Unlock button).
    static func answer() async -> [String: Any] {
        async let test = isTestBuild()
        var pro = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == proID, transaction.revocationDate == nil {
                pro = true
            }
        }
        let isTest = await test
        var reply: [String: Any] = ["pro": pro, "test": isTest]
        if !pro, let price = await within(1.5, { try? await Product.products(for: [proID]).first?.displayPrice }) {
            reply["price"] = price
        }
        return reply
    }

    static func isTestBuild() async -> Bool {
        let test = await within(1.5) { () -> Bool? in
            guard let shared = try? await AppTransaction.shared, case .verified(let transaction) = shared else { return nil }
            return transaction.environment != .production
        }
        return test ?? false
    }

    /// What `work` gives, or nil if it takes longer than `seconds`.
    static func within<T: Sendable>(_ seconds: Double, _ work: @escaping @Sendable () async -> T?) async -> T? {
        await withTaskGroup(of: T?.self) { group in
            group.addTask { await work() }
            group.addTask {
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
                return nil
            }
            let first = await group.next() ?? nil
            group.cancelAll()
            return first
        }
    }
}
