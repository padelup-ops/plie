import StoreKit
import SwiftUI

/// La boutique : un seul achat, le Pass Peekaclaw, payé une fois pour toujours.
///
/// Le jeu est gratuit. Sans le Pass, on reçoit des pièces en cadeau une fois par jour ; avec, elles sont à volonté
/// et la pince devient dorée. Les machines à thème viendront s'ajouter ici, vendues une par une.
@Observable
final class Shop {
    static let passID = "com.padelup.pince.pass"

    /// Le Pass tel que l'App Store le décrit (son prix, dans la monnaie du joueur). `nil` tant qu'il n'est pas chargé.
    var pass: Product?
    /// Le joueur a-t-il le Pass ?
    var owned: Bool
    /// Un achat ou une restauration est en cours.
    var working = false
    /// Ce qu'il faut dire au joueur après un achat ou une restauration.
    var message: String?

    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private let defaults = UserDefaults.standard

    init() {
        // Ce qu'on savait au dernier lancement, pour ne pas faire attendre : l'App Store confirme juste après.
        owned = defaults.bool(forKey: "pass")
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
    var price: String { pass?.displayPrice ?? "2,99 €" }

    @MainActor
    func start() async {
        if let found = try? await Product.products(for: [Shop.passID]).first { pass = found }
        await refresh()
    }

    /// Relit auprès de l'App Store ce que le joueur possède.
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
        defaults.set(has, forKey: "pass")
    }

    @MainActor
    func buy() async {
        guard !working else { return }
        if pass == nil { await start() }
        guard let pass else {
            message = T("La boutique ne répond pas. Vérifie ta connexion et réessaie.", "The store isn't responding. Check your connection and try again.")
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
                    message = T("Merci ! Le Pass est à toi.", "Thank you! The Pass is yours.")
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
        message = owned ? T("Merci ! Le Pass est à toi.", "Thank you! The Pass is yours.")
            : T("Rien à restaurer sur ce compte.", "Nothing to restore on this account.")
    }
}

/// Demande une note à l'App Store quand le jeu le propose. Apple décide de l'afficher ou non (trois fois par an au plus).
struct ReviewPrompt: ViewModifier {
    @Environment(Game.self) private var game
    @Environment(\.requestReview) private var requestReview

    func body(content: Content) -> some View {
        content.onChange(of: game.askReview) { _, ask in
            guard ask else { return }
            game.askReview = false
            requestReview()
        }
    }
}
