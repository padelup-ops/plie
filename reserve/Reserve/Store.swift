import Foundation
import Observation
import StoreKit

/// Les deux abonnements, avec leur identifiant App Store Connect.
enum Plan: String, CaseIterable, Identifiable {
    case yearly = "com.padelup.reserve.pro.yearly"
    case monthly = "com.padelup.reserve.pro.monthly"
    var id: Self { self }
}

/// Ce que l'App Store propose pour un abonnement, dans la monnaie de l'utilisateur.
struct Offer: Equatable {
    let price: String
    /// Le prix annuel ramené au mois.
    var perMonth: String?
    /// Les jours d'essai, tant que l'utilisateur y a droit.
    var trialDays: Int?
}

/// Réserve Pro : les prix, l'achat, la restauration. L'App Store fait foi, sur l'appareil, sans serveur à nous.
@MainActor @Observable
final class Store {
    /// Gardé d'un lancement à l'autre, puis relu auprès de l'App Store dès l'ouverture.
    private(set) var isPro: Bool { didSet { defaults?.set(isPro, forKey: Self.key) } }
    private(set) var offers: [Plan: Offer]
    /// Les prix ont été demandés, sans réponse.
    private(set) var isUnreachable = false
    private(set) var isBusy = false
    /// Une phrase à montrer après un achat ou une restauration qui n'aboutit pas.
    var message: String?

    @ObservationIgnored private let defaults: UserDefaults?
    @ObservationIgnored private var products: [Plan: Product] = [:]
    /// Faux pour les captures d'écran : rien n'est demandé à l'App Store.
    @ObservationIgnored private let isLive: Bool
    private static let key = "pro"

    init(defaults: UserDefaults?) {
        self.defaults = defaults
        isPro = defaults?.bool(forKey: Self.key) ?? false
        offers = [:]
        isLive = true
    }

    #if DEBUG
    /// Des prix d'exemple, pour les captures d'écran et les essais.
    init(sampleIsPro: Bool) {
        defaults = nil
        isPro = sampleIsPro
        offers = [.yearly: Offer(price: "24,99 €", perMonth: "2,08 €", trialDays: 7), .monthly: Offer(price: "3,99 €")]
        isLive = false
    }
    #endif

    // MARK: Ce qui est en vente, ce qui est acheté

    /// À garder en marche tant que l'app est ouverte : renouvellements, remboursements, achats faits sur un autre appareil.
    func listen() async {
        guard isLive else { return }
        await refresh()
        for await update in StoreKit.Transaction.updates {
            if case .verified(let transaction) = update { await transaction.finish() }
            await refresh()
        }
    }

    func load() async {
        guard isLive else { return }
        isUnreachable = false
        if products.count < Plan.allCases.count {
            for product in (try? await Product.products(for: Plan.allCases.map(\.rawValue))) ?? [] {
                if let plan = Plan(rawValue: product.id) { products[plan] = product }
            }
        }
        var offers: [Plan: Offer] = [:]
        for (plan, product) in products { offers[plan] = await offer(for: product) }
        self.offers = offers
        isUnreachable = offers.isEmpty
    }

    private func offer(for product: Product) async -> Offer {
        var offer = Offer(price: product.displayPrice)
        guard let subscription = product.subscription else { return offer }
        if subscription.subscriptionPeriod.unit == .year {
            offer.perMonth = (product.price / 12).formatted(product.priceFormatStyle)
        }
        if let intro = subscription.introductoryOffer, intro.paymentMode == .freeTrial, await subscription.isEligibleForIntroOffer {
            offer.trialDays = Self.days(intro.period)
        }
        return offer
    }

    private static func days(_ period: Product.SubscriptionPeriod) -> Int {
        switch period.unit {
        case .day: return period.value
        case .week: return period.value * 7
        case .month: return period.value * 30
        case .year: return period.value * 365
        @unknown default: return period.value
        }
    }

    /// Relit ce qui est acheté. Marche aussi hors connexion.
    func refresh() async {
        guard isLive else { return }
        var isActive = false
        for await entitlement in StoreKit.Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement, Plan(rawValue: transaction.productID) != nil,
               transaction.revocationDate == nil {
                isActive = true
            }
        }
        if isPro != isActive { isPro = isActive }
    }

    // MARK: Acheter, restaurer

    func buy(_ plan: Plan) async {
        message = nil
        guard isLive, !isBusy else { return }
        guard let product = products[plan] else { return message = Self.unreachable }
        isBusy = true
        defer { isBusy = false }
        do {
            switch try await product.purchase() {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
            case .success(.unverified):
                message = "L'App Store n'a pas pu vérifier cet achat."
            case .pending:
                message = "Ton achat attend une validation. Réserve Pro s'ouvrira dès qu'elle est donnée."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = "L'achat n'a pas abouti. Rien n'a été débité, tu peux réessayer."
        }
    }

    func restore() async {
        message = nil
        guard isLive, !isBusy else { return }
        isBusy = true
        defer { isBusy = false }
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return
        } catch {
            message = Self.unreachable
        }
        await refresh()
        if !isPro, message == nil { message = "Aucun abonnement en cours sur ce compte Apple." }
    }

    static let unreachable = "L'App Store ne répond pas pour l'instant. Réessaie dans un moment."
}
