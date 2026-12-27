// SAVEGIF : SaveGIF Pro. L'app est gratuite ; un seul achat, une fois pour toutes (pas d'abonnement), débloque
// le clavier, les stickers, l'éditeur, la taille cible, la Live Photo et les raccourcis d'automatisation.
// Avant d'acheter, trois créations Pro sont offertes pour essayer.
import Foundation
import Observation
import StoreKit

/// Ce que Pro débloque, tel que l'écran d'achat le présente.
enum ProFeature: String, CaseIterable, Identifiable {
    case keyboard, sticker, editor, target, livePhoto, shortcuts

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .keyboard: return "keyboard"
        case .sticker: return "face.smiling"
        case .editor: return "scissors"
        case .target: return "arrow.down.right.and.arrow.up.left"
        case .livePhoto: return "livephoto"
        case .shortcuts: return "bolt.fill"
        }
    }

    var title: String {
        switch self {
        case .keyboard: return tr("GIF keyboard", "Clavier GIF")
        case .sticker: return tr("Cut-out stickers", "Stickers détourés")
        case .editor: return tr("Editor", "Éditeur")
        case .target: return tr("Target size", "Taille cible")
        case .livePhoto: return "Live Photo"
        case .shortcuts: return tr("Automation shortcuts", "Raccourcis d'automatisation")
        }
    }

    var detail: String {
        switch self {
        case .keyboard: return tr("Your library in every app.", "Ta bibliothèque dans toutes tes apps.")
        case .sticker: return tr("For Messages and WhatsApp.", "Pour Messages et WhatsApp.")
        case .editor: return tr("Trim, crop, speed, reverse, caption.", "Couper, recadrer, vitesse, inverser, texte.")
        case .target: return tr("Fits Discord, X or WhatsApp limits.", "Passe sous la limite de Discord, X ou WhatsApp.")
        case .livePhoto: return tr("Turn a GIF into a Live Photo.", "Transforme un GIF en Live Photo.")
        case .shortcuts: return tr("Get the GIF file in Shortcuts and Siri.", "Récupère le fichier GIF dans Raccourcis et Siri.")
        }
    }
}

@MainActor @Observable
final class ProStore {
    static let shared = ProStore()

    /// Pro vraiment acheté (vérifié auprès de l'App Store).
    private(set) var owned = false
    private(set) var triesUsed = ProAccess.triesUsed
    var product: Product?
    var busy = false
    var message = ""
    /// L'écran d'achat est ouvert, et la fonction qui l'a ouvert.
    var paywall = false
    private(set) var paywallReason: ProFeature?

    /// Version de test (Xcode ou TestFlight) : on peut simuler l'achat pour voir les deux modes.
    let isTestBuild: Bool = {
        #if DEBUG
        return true
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }()

    private(set) var simulated = UserDefaults.standard.bool(forKey: "tester.simulatePro")
    /// Sur le simulateur seulement (captures, auto-test) : `-pro 1` fait comme si Pro était acheté.
    private var forced = Shot.pro
    @ObservationIgnored private var updates: Task<Void, Never>?

    var isPro: Bool { owned || forced || (isTestBuild && simulated) }
    var triesLeft: Int { max(0, ProAccess.freeTries - triesUsed) }
    /// Le prix affiché par l'App Store, dans la monnaie du pays.
    var price: String? { product?.displayPrice ?? Shot.price }

    /// À appeler au lancement : écoute les achats faits ailleurs, charge le prix, relit ce qui est acheté.
    func start() {
        guard updates == nil else { return }
        owned = ProAccess.unlocked && !forced && !(isTestBuild && simulated)
        updates = Task { [weak self] in
            for await update in StoreKit.Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task {
            await load()
            await refresh()
        }
    }

    func load() async {
        if product == nil {
            product = try? await Product.products(for: [ProAccess.productID]).first
        }
    }

    /// Relit auprès de l'App Store ce qui est acheté, et le dit au clavier et aux raccourcis.
    func refresh() async {
        var has = false
        for await entitlement in StoreKit.Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement, transaction.productID == ProAccess.productID,
               transaction.revocationDate == nil {
                has = true
            }
        }
        owned = has
        publish()
    }

    private func publish() {
        ProAccess.unlocked = isPro
    }

    // MARK: Les verrous

    /// Avant une création Pro : vrai si elle peut se faire (Pro, ou un essai gratuit restant).
    /// Sinon l'écran d'achat s'ouvre.
    func allow(_ feature: ProFeature) -> Bool {
        if isPro || triesLeft > 0 { return true }
        showPaywall(feature)
        return false
    }

    func showPaywall(_ reason: ProFeature? = nil) {
        message = ""
        paywallReason = reason
        paywall = true
    }

    /// Après une création Pro réussie : sans Pro, un essai de moins. Renvoie la phrase à ajouter au message.
    func used() -> String {
        guard !isPro else { return "" }
        triesUsed += 1
        ProAccess.triesUsed = triesUsed
        switch triesLeft {
        case 0: return tr(" · That was your last free try.", " · C'était ton dernier essai gratuit.")
        case 1: return tr(" · 1 free try left.", " · Il te reste 1 essai gratuit.")
        default: return tr(" · \(triesLeft) free tries left.", " · Il te reste \(triesLeft) essais gratuits.")
        }
    }

    // MARK: Acheter

    func buy() async {
        message = ""
        if product == nil { await load() }
        guard let product else {
            message = tr("The App Store isn't answering right now. Try again in a moment.",
                         "L'App Store ne répond pas pour l'instant. Réessaie dans un moment.")
            return
        }
        busy = true
        defer { busy = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refresh()
                } else {
                    message = tr("The purchase couldn't be verified.", "L'achat n'a pas pu être vérifié.")
                }
            case .pending:
                message = tr("Your purchase is waiting for approval.", "Ton achat attend une validation.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = tr("The purchase didn't go through. Try again in a moment.",
                         "L'achat n'a pas abouti. Réessaie dans un moment.")
        }
    }

    func restore() async {
        message = ""
        busy = true
        defer { busy = false }
        do {
            try await AppStore.sync()
        } catch {
            message = tr("Purchases can't be restored right now.", "Les achats ne peuvent pas être restaurés pour l'instant.")
        }
        await refresh()
        if !owned && message.isEmpty {
            message = tr("No purchase to restore on this Apple Account.", "Aucun achat à restaurer sur ce compte Apple.")
        }
    }

    // MARK: Versions de test

    /// TestFlight et Xcode : fait comme si Pro était acheté, pour voir les deux modes sur son téléphone.
    func setSimulated(_ on: Bool) {
        simulated = on
        UserDefaults.standard.set(on, forKey: "tester.simulatePro")
        publish()
    }

    /// TestFlight et Xcode : rend les trois essais gratuits.
    func resetTries() {
        triesUsed = 0
        ProAccess.triesUsed = 0
    }

    #if targetEnvironment(simulator)
    /// Auto-test sur le simulateur : passe d'un mode à l'autre sans App Store.
    func simulatorPro(_ on: Bool) {
        forced = on
        publish()
    }
    #endif
}
