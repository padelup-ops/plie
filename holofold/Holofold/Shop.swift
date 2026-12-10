import StoreKit
import SwiftUI

// MARK: - La boutique

/// La boutique : un seul achat, Fold Holo Pro, payé une fois pour toujours.
///
/// L'app est gratuite : elle ne marche que sur un iPhone Duo, et l'App Store ne sait pas la réserver à ce modèle.
/// Personne ne paie donc avant d'avoir vu l'effet sur son propre appareil. L'accueil et la Terre sont offerts ;
/// Fold Holo Pro ouvre tous les autres objets et l'importation de modèles 3D.
final class Shop: ObservableObject {
    static let proID = "com.padelup.holofold.pro"
    private static let ownedKey = "duogram.pro"

    /// Fold Holo Pro tel que l'App Store le décrit (son prix, dans la monnaie du spectateur). `nil` tant qu'il
    /// n'est pas chargé.
    @Published private(set) var pro: Product?
    /// Le spectateur a-t-il Fold Holo Pro ?
    @Published private(set) var owned = false
    /// Un achat ou une restauration est en cours.
    @Published private(set) var working = false
    /// Ce qu'il faut dire au spectateur après un achat ou une restauration.
    @Published var message: String?

    private var updates: Task<Void, Never>?
    private let defaults = UserDefaults.standard

    #if DEBUG
    /// Pour les captures d'écran : « -unlock 1 » ouvre tout sans passer par l'App Store.
    private static var forced: Bool { UserDefaults.standard.string(forKey: "unlock") == "1" }
    /// Pour les captures d'écran : aucune route « -shot » ne parle à l'App Store.
    private static var staged: Bool { UserDefaults.standard.string(forKey: "shot") != nil }
    #else
    private static let forced = false
    private static let staged = false
    #endif

    init() {
        // Ce qu'on savait au dernier lancement, pour ne pas faire attendre : l'App Store confirme juste après.
        owned = Shop.forced || (!Shop.staged && defaults.bool(forKey: Shop.ownedKey))
        guard !Shop.staged else { return }
        // Un achat peut arriver à tout moment (autre appareil, remboursement).
        updates = Task { [weak self] in
            for await _ in Transaction.updates { await self?.refresh() }
        }
    }

    deinit { updates?.cancel() }

    /// Cet objet est-il ouvert au spectateur ?
    func allows(_ id: String) -> Bool { owned || Gallery.isFree(id) }

    @MainActor
    func start() async {
        guard !Shop.staged else { return }
        if pro == nil, let found = try? await Product.products(for: [Shop.proID]).first { pro = found }
        await refresh()
    }

    /// Relit auprès de l'App Store ce que le spectateur possède.
    @MainActor
    func refresh() async {
        guard !Shop.staged else { return }
        var has = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement, transaction.productID == Shop.proID, transaction.revocationDate == nil {
                has = true
            }
        }
        defaults.set(has, forKey: Shop.ownedKey)
        let now = has || Shop.forced
        if owned != now { owned = now }
    }

    @MainActor
    func buy() async {
        guard !working else { return }
        if pro == nil { await start() }
        guard let pro else {
            message = T("La boutique ne répond pas. Vérifiez votre connexion et réessayez.",
                        "The store isn't responding. Check your connection and try again.")
            return
        }
        working = true
        defer { working = false }
        do {
            switch try await pro.purchase() {
            case .success(let result):
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await refresh()
                    message = T("Merci ! Tout est ouvert.", "Thank you! Everything is unlocked.")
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
        message = owned ? T("Fold Holo Pro est de retour.", "Fold Holo Pro is back.")
            : T("Rien à restaurer sur ce compte.", "Nothing to restore on this account.")
    }
}

// MARK: - La carte Fold Holo Pro

/// La carte d'achat : ce que Fold Holo Pro apporte, son prix, et de quoi retrouver un achat déjà fait.
struct ProView: View {
    @EnvironmentObject private var shop: Shop
    @Environment(\.dismiss) private var dismiss
    /// Vrai si l'appareil n'a pas d'écran pliable : on le dit avant tout achat, Fold Holo n'y affiche pas de scène.
    var unsupported = false

    private var buyTitle: String {
        if let price = shop.pro?.displayPrice { return TF("Débloquer · %@", "Unlock · %@", price) }
        return T("Débloquer", "Unlock")
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                LogoMark(size: 84)
                    .padding(.top, 22)
                Text("Fold Holo Pro")
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(Holo.ink)
                Text(shop.owned ? T("Vous l'avez. Merci !", "It's yours. Thank you!")
                     : T("Tous les objets, et vos propres modèles 3D.", "Every object, and your own 3D models."))
                    .font(.headline)
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                VStack(alignment: .leading, spacing: 12) {
                    line("sparkles", T("L'hologramme, la Lune, Saturne, Jupiter, Mars, les dinosaures et tous les autres objets",
                                       "The hologram, the Moon, Saturn, Jupiter, Mars, the dinosaurs and every other object"))
                    line("square.and.arrow.down", T("Importez vos propres modèles 3D (fichiers USDZ)", "Import your own 3D models (USDZ files)"))
                    line("infinity", T("Payé une fois, valable pour toujours", "Pay once, keep it forever"))
                    if unsupported {
                        line("exclamationmark.triangle", T("Cet appareil n'a pas d'écran pliable : Fold Holo n'y affiche pas la scène. L'achat sert sur un iPhone Duo avec le même compte.",
                                                           "This device has no folding screen: Fold Holo cannot show its scene here. The purchase is for an iPhone Duo signed in with the same account."))
                    }
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                if let message = shop.message {
                    Text(message)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.center)
                }
                if !shop.owned {
                    Button {
                        Task { await shop.buy() }
                    } label: {
                        HStack(spacing: 8) {
                            if shop.working { ProgressView().tint(.black) }
                            Text(buyTitle)
                        }
                        .font(.headline)
                        .foregroundStyle(.black)
                        .frame(maxWidth: .infinity, minHeight: 52)
                        .background(Holo.ink, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(shop.working)
                    Button {
                        Task { await shop.restore() }
                    } label: {
                        Text(T("Restaurer mes achats", "Restore purchases"))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Holo.blue)
                            .frame(maxWidth: .infinity, minHeight: 40)
                    }
                    .buttonStyle(.plain)
                    .disabled(shop.working)
                }
                Button {
                    dismiss()
                } label: {
                    Text(shop.owned ? T("Terminé", "Done") : T("Plus tard", "Not now"))
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.6))
                        .frame(maxWidth: .infinity, minHeight: 36)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 16)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
        .background(Color.black.ignoresSafeArea())
        .task { await shop.start() }
        .onDisappear { shop.message = nil }
    }

    private func line(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 17, weight: .bold))
                .foregroundStyle(Holo.blue)
                .frame(width: 26)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(.white)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
