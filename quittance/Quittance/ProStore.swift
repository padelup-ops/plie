import Foundation
import Observation
import QuittanceEngine
import StoreKit
import UIKit

/// Une formule, telle que l'écran d'achat la montre.
struct Plan: Identifiable, Hashable {
    enum Period { case month, year }
    let id: String
    let period: Period
    /// Le prix de l'App Store, dans la monnaie du pays.
    let price: String
    /// Le prix de l'année ramené au mois.
    let monthlyPrice: String?
    /// Les jours d'essai gratuit auxquels ce compte Apple a encore droit.
    let trialDays: Int
}

/// Quittance Pro : l'abonnement, et le compteur de la version gratuite.
@MainActor @Observable
final class ProStore {
    static let yearlyID = "com.padelup.quittance.pro.yearly"
    static let monthlyID = "com.padelup.quittance.pro.monthly"

    private(set) var isPro: Bool
    private(set) var quota: FreeQuota
    /// L'annuel d'abord. Vide tant que l'App Store n'a pas répondu.
    private(set) var plans: [Plan] = []
    private(set) var isLoading = false
    private(set) var isBusy = false
    /// Ce qu'il faut dire après un achat ou une restauration qui n'a pas abouti.
    var message: String?

    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var products: [String: Product] = [:]
    @ObservationIgnored private var updates: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        // Le dernier état connu, le temps de le relire : un abonné ne voit pas de verrou au lancement.
        isPro = defaults.bool(forKey: "pro")
        quota = defaults.data(forKey: "quota").flatMap { try? JSONDecoder().decode(FreeQuota.self, from: $0) } ?? FreeQuota()
    }

    /// À appeler au lancement : suit les renouvellements et les achats faits ailleurs.
    func start() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refresh()
            }
        }
        Task {
            await refresh()
            await load()
        }
    }

    /// Relit l'abonnement auprès de l'App Store. Marche aussi hors ligne.
    func refresh() async {
        guard updates != nil else { return }
        var found = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement, transaction.revocationDate == nil,
               [Self.yearlyID, Self.monthlyID].contains(transaction.productID) {
                found = true
            }
        }
        isPro = found
        defaults.set(found, forKey: "pro")
    }

    /// Lit les prix, et le droit à l'essai gratuit.
    func load() async {
        guard updates != nil, !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        guard let found = try? await Product.products(for: [Self.yearlyID, Self.monthlyID]), !found.isEmpty else { return }
        var plans: [Plan] = []
        for id in [Self.yearlyID, Self.monthlyID] {
            guard let product = found.first(where: { $0.id == id }), let subscription = product.subscription else { continue }
            let isYearly = subscription.subscriptionPeriod.unit == .year
            var trial = 0
            if let offer = subscription.introductoryOffer, offer.paymentMode == .freeTrial, await subscription.isEligibleForIntroOffer {
                trial = Self.days(offer.period)
            }
            plans.append(Plan(
                id: id, period: isYearly ? .year : .month, price: product.displayPrice,
                monthlyPrice: isYearly ? (product.price / 12).formatted(product.priceFormatStyle) : nil, trialDays: trial))
            products[id] = product
        }
        self.plans = plans
    }

    private static func days(_ period: Product.SubscriptionPeriod) -> Int {
        switch period.unit {
        case .day: return period.value
        case .week: return period.value * 7
        case .month: return period.value * 30
        case .year: return period.value * 365
        @unknown default: return 0
        }
    }

    // MARK: Acheter

    func buy(_ plan: Plan) async {
        guard let product = products[plan.id], !isBusy else { return }
        message = nil
        isBusy = true
        defer { isBusy = false }
        do {
            switch try await purchase(product) {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
            case .success(.unverified):
                message = "L’achat n’a pas pu être vérifié. S’il a été débité, touchez « Restaurer »."
            case .pending:
                message = "L’achat attend une validation. Quittance Pro s’activera dès qu’elle sera donnée."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = "L’achat n’a pas abouti. Vérifiez la connexion, puis réessayez."
        }
    }

    /// On désigne à Apple la fenêtre où poser sa feuille d'achat. Laissé à lui-même, iOS la cherche, et ne la trouve pas toujours.
    private func purchase(_ product: Product) async throws -> Product.PurchaseResult {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        guard let scene = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first else {
            return try await product.purchase()
        }
        return try await product.purchase(confirmIn: scene)
    }

    func restore() async {
        guard !isBusy else { return }
        message = nil
        isBusy = true
        defer { isBusy = false }
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return
        } catch {
            message = "L’App Store ne répond pas. Vérifiez la connexion, puis réessayez."
            return
        }
        await refresh()
        if !isPro { message = "Aucun abonnement en cours sur ce compte Apple." }
    }

    // MARK: Le compteur gratuit

    func allowsQuittance(_ month: String) -> Bool { isPro || quota.allows(month) }

    /// Compte une quittance établie. Rend vrai si c'est la toute première.
    func countQuittance(_ month: String) -> Bool {
        let isFirst = quota.used.isEmpty
        quota.use(month)
        defaults.set(try? JSONEncoder().encode(quota), forKey: "quota")
        return isFirst
    }

    #if DEBUG
    /// Pour les captures : un état inventé, sans App Store. `start` n'est jamais appelé.
    static func sample(isPro: Bool, used: Int) -> ProStore {
        let store = ProStore(defaults: UserDefaults(suiteName: "captures")!)
        store.isPro = isPro
        store.quota = FreeQuota(used: Set((0..<used).map(String.init)))
        store.plans = [
            Plan(id: yearlyID, period: .year, price: "24,99 €", monthlyPrice: "2,08 €", trialDays: 7),
            Plan(id: monthlyID, period: .month, price: "2,99 €", monthlyPrice: nil, trialDays: 0),
        ]
        return store
    }
    #endif
}
