import Foundation
import StoreKit

/// La boutique : un seul achat, le Pass FoldNavy, payé une fois pour toujours.
///
/// Le jeu est gratuit : les premières batailles sont offertes (la page du jeu les compte), puis le Pass débloque
/// toutes les suivantes. La carte d'achat est dessinée par la page ; ici on parle à l'App Store.
@MainActor
final class Shop {
    static let passID = "com.padelup.duonavy.pass"

    /// Le Pass tel que l'App Store le décrit (son prix, dans la monnaie du joueur). `nil` tant qu'il n'est pas chargé.
    private(set) var pass: Product?
    /// Le joueur a-t-il le Pass ?
    private(set) var owned: Bool
    /// Un achat ou une restauration est en cours.
    private(set) var working = false
    /// Ce qu'il faut dire au joueur après un achat ou une restauration : « thanks », « failed », « pending »,
    /// « nothing », « offline ». La page a les phrases, en français et en anglais.
    private(set) var message: String?
    /// Appelé chaque fois que quelque chose change, pour prévenir la page.
    var onChange: (() -> Void)?

    private var updates: Task<Void, Never>?
    private var started = false
    private let defaults = UserDefaults.standard

    init() {
        // Ce qu'on savait au dernier lancement, pour ne pas faire attendre : l'App Store confirme juste après.
        owned = defaults.bool(forKey: "pass")
        #if DEBUG
        if defaults.bool(forKey: "unlockAll") { owned = true }
        #endif
    }

    var price: String? { pass?.displayPrice }

    func start() async {
        if !started {
            started = true
            // Un achat peut arriver à tout moment (autre appareil, partage familial, remboursement).
            updates = Task { [weak self] in
                for await update in StoreKit.Transaction.updates {
                    if case .verified(let transaction) = update { await transaction.finish() }
                    await self?.refresh()
                }
            }
        }
        if pass == nil, let found = try? await Product.products(for: [Shop.passID]).first { pass = found }
        await refresh()
    }

    /// Relit auprès de l'App Store ce que le joueur possède.
    func refresh() async {
        var has = false
        for await entitlement in StoreKit.Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement, transaction.productID == Shop.passID, transaction.revocationDate == nil {
                has = true
            }
        }
        #if DEBUG
        if defaults.bool(forKey: "unlockAll") { has = true }
        #endif
        owned = has
        defaults.set(has, forKey: "pass")
        onChange?()
    }

    func buy() async {
        guard !working else { return }
        working = true
        message = nil
        onChange?()
        defer { working = false; onChange?() }
        if pass == nil { await start() }
        guard let pass else { message = "offline"; return }
        do {
            switch try await pass.purchase() {
            case .success(let result):
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    message = "thanks"
                    await refresh()
                } else {
                    message = "failed"
                }
            case .pending:
                message = "pending"
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = "failed"
        }
    }

    func restore() async {
        guard !working else { return }
        working = true
        message = nil
        onChange?()
        defer { working = false; onChange?() }
        try? await AppStore.sync()
        await refresh()
        message = owned ? "thanks" : "nothing"
    }
}
