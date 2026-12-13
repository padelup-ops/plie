import Foundation
import SafariServices
import Security
import StoreKit

/// Le pavé de Foldboard dans Safari (le moteur de Foldpad, Pad/web). Tout son travail se fait dans la page ; son
/// script d'arrière-plan (background.js) demande ici deux choses :
/// - `pro` : Foldboard Pro est-il là ? L'accès est celui du clavier : l'app l'écrit dans le trousseau partagé (achat,
///   essai de 3 jours, version de test), l'extension le lit. Si le trousseau ne répond pas, les achats de l'App Store
///   sur ce téléphone font foi (l'extension fait partie de la même app).
/// - `sync` : les réglages du pavé. Ils vivent dans l'extension (le menu de Safari) : l'app n'en garde pas de copie.
/// Rien ne quitte le téléphone.
final class PadExtensionHandler: NSObject, NSExtensionRequestHandling {
    static let proID = "com.padelup.foldboard.pro"
    static let trialID = "com.padelup.foldboard.trial3"
    static let trialDays: Double = 3

    func beginRequest(with context: NSExtensionContext) {
        let message = (context.inputItems.first as? NSExtensionItem)?.userInfo?[SFExtensionMessageKey] as? [String: Any]
        if message?["type"] as? String == "sync" {
            Self.finish(context, ["stamp": 0])
            return
        }
        Task {
            let reply = await Self.answer()
            Self.finish(context, reply)
        }
    }

    private static func finish(_ context: NSExtensionContext, _ reply: [String: Any]) {
        let response = NSExtensionItem()
        response.userInfo = [SFExtensionMessageKey: reply]
        context.completeRequest(returningItems: [response], completionHandler: nil)
    }

    /// { pro, test, price } : Pro ou non ; une version de test (TestFlight) ; le prix de Foldboard Pro s'il arrive vite
    /// (affiché sur le bouton du menu).
    static func answer() async -> [String: Any] {
        let test = Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        var pro: Bool
        if let access = PadAccess.read() {
            pro = access.isPro(test: test)
        } else {
            pro = await bought(test: test)
        }
        var reply: [String: Any] = ["pro": pro, "test": test]
        if !pro, let price = await within(1.5, { try? await Product.products(for: [proID]).first?.displayPrice }) {
            reply["price"] = price
        }
        return reply
    }

    /// Les achats de l'App Store : Foldboard Pro, ou l'essai gratuit encore en cours.
    private static func bought(test: Bool) async -> Bool {
        var pro = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let t) = result, t.revocationDate == nil else { continue }
            if t.productID == proID { pro = true }
            if t.productID == trialID, test || Date() < t.originalPurchaseDate.addingTimeInterval(trialDays * 86400) { pro = true }
        }
        return pro
    }

    /// Le résultat de `work`, ou nil s'il n'arrive pas en `seconds` (l'App Store peut ne pas répondre).
    private static func within<T: Sendable>(_ seconds: Double, _ work: @escaping @Sendable () async -> T?) async -> T? {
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

/// L'accès Pro tel que l'app Foldboard l'écrit (KBAccess, Shared/Settings.swift), relu ici sans le reste du clavier.
struct PadAccess: Decodable {
    var trialStart: Date?
    var purchased: Bool?
    var simulated: Bool?

    /// Les mêmes règles que KBAccess.isPro : acheté, essai en cours, ou version de test (l'essai lancé ne finit pas,
    /// sauf « fin d'essai simulée »).
    func isPro(test: Bool, now: Date = Date()) -> Bool {
        if purchased == true { return true }
        guard let start = trialStart else { return false }
        if test, simulated != true { return true }
        return now < start.addingTimeInterval(PadExtensionHandler.trialDays * 86400)
    }

    static func read() -> PadAccess? {
        let named = Bundle.main.object(forInfoDictionaryKey: "FoldboardKeychainGroup") as? String
        let group = named.flatMap { $0.isEmpty || $0.hasPrefix(".") || $0.hasPrefix("$") ? nil : $0 }
        var groups: [String?] = [group]
        if group != nil { groups.append(nil) }
        for g in groups {
            var q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                    kSecAttrService as String: "com.padelup.foldboard",
                                    kSecAttrAccount as String: "access",
                                    kSecReturnData as String: true,
                                    kSecMatchLimit as String: kSecMatchLimitOne]
            if let g { q[kSecAttrAccessGroup as String] = g }
            var out: AnyObject?
            if SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data,
               let access = try? JSONDecoder().decode(PadAccess.self, from: data) {
                return access
            }
        }
        return nil
    }
}
