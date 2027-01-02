import StoreKit
import SwiftUI

// PouchPact Premium pour de vrai : deux abonnements de l'App Store, au mois et à l'année, avec leur essai gratuit.
// L'App Store est la seule source : les prix affichés, la durée de l'essai et ce qui est actif viennent de lui
// (StoreKit 2). L'achat est vérifié sur l'appareil ; rien n'est envoyé à un serveur de l'éditeur.
//
// Les deux produits se créent sur App Store Connect avec tools/iap.py. Leurs identifiants suivent celui de l'appli :
// <identifiant>.premium.monthly et <identifiant>.premium.yearly.

@Observable
final class Shop {
    enum Plan: String, CaseIterable {
        case yearly, monthly
        var title: String { self == .yearly ? "Yearly" : "Monthly" }
        /// « a year », « every month ».
        var unit: String { self == .yearly ? "year" : "month" }
    }

    /// Une formule, telle que l'App Store la vend à cette personne.
    struct Offer: Equatable {
        var plan: Plan
        /// Le prix dans la monnaie du compte : « $39.99 ».
        var price: String
        var amount: Decimal
        /// Pour l'année : ce que cela fait par mois.
        var perMonth: String?
        /// L'essai gratuit (« 3 days »), si cette personne y a encore droit.
        var trial: String?
    }

    /// Ce que l'abonné a en ce moment.
    struct Status: Equatable {
        var plan: Plan
        /// La fin de la période payée (ou de l'essai).
        var until: Date?
        /// Faux quand le renouvellement a été coupé : l'abonnement s'arrête à cette date.
        var renews = true
    }

    enum Mode {
        /// L'App Store, pour de vrai.
        case store
        /// Des formules d'exemple, pour les captures d'écran.
        case demo
    }

    let mode: Mode
    private(set) var offers: [Offer] = []
    /// Les formules sont en train d'arriver de l'App Store.
    private(set) var loading = false
    /// L'App Store n'a pas répondu : aucun prix à montrer.
    private(set) var unavailable = false
    /// Un achat ou une restauration est en cours.
    private(set) var working = false
    /// Ce qu'il faut dire après un achat ou une restauration.
    var message: String?
    private(set) var status: Status?

    private let store: PactStore
    @ObservationIgnored private var products: [Plan: Product] = [:]
    @ObservationIgnored private var updates: Task<Void, Never>?

    static func id(_ plan: Plan) -> String {
        (Bundle.main.bundleIdentifier ?? "com.padelup.pouchpact") + ".premium." + plan.rawValue
    }

    init(store: PactStore, demo: Bool) {
        self.store = store
        mode = demo ? .demo : .store
        if demo {
            offers = [Offer(plan: .yearly, price: "$39.99", amount: Decimal(string: "39.99") ?? 40, perMonth: "$3.33", trial: "3 days"),
                      Offer(plan: .monthly, price: "$9.99", amount: Decimal(string: "9.99") ?? 10, perMonth: nil, trial: nil)]
            return
        }
        // Un achat peut arriver à tout moment : un renouvellement, une validation parentale, un remboursement.
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update { await transaction.finish() }
                await self?.refresh()
            }
        }
    }

    deinit { updates?.cancel() }

    func offer(_ plan: Plan) -> Offer? { offers.first { $0.plan == plan } }

    /// Ce que l'année fait économiser par rapport à douze mois, en pour cent.
    var saving: Int? {
        guard let year = offer(.yearly)?.amount, let month = offer(.monthly)?.amount, month > 0 else { return nil }
        let ratio = NSDecimalNumber(decimal: year / (month * 12)).doubleValue
        let percent = Int(((1 - ratio) * 100).rounded(.down))
        return percent > 0 ? percent : nil
    }

    /// Au lancement, et chaque fois que l'appli revient à l'écran.
    @MainActor
    func start() async {
        guard mode == .store else { return }
        await refresh()
        if offers.isEmpty {
            await load()
            await refresh()
        }
    }

    /// Demande les deux formules à l'App Store : leur prix, et l'essai si cette personne y a droit.
    @MainActor
    func load() async {
        guard mode == .store, !loading else { return }
        loading = true
        defer { loading = false }
        do {
            let found = try await Product.products(for: Plan.allCases.map(Self.id))
            var list: [Offer] = [], kept: [Plan: Product] = [:]
            for plan in Plan.allCases {
                guard let product = found.first(where: { $0.id == Self.id(plan) }), let subscription = product.subscription else { continue }
                var trial: String?
                if let intro = subscription.introductoryOffer, intro.paymentMode == .freeTrial, await subscription.isEligibleForIntroOffer {
                    trial = Self.label(intro.period)
                }
                let perMonth = plan == .yearly ? (product.price / 12).formatted(product.priceFormatStyle) : nil
                list.append(Offer(plan: plan, price: product.displayPrice, amount: product.price, perMonth: perMonth, trial: trial))
                kept[plan] = product
            }
            products = kept
            offers = list
            unavailable = list.isEmpty
        } catch {
            unavailable = offers.isEmpty
        }
    }

    /// « 3 days », « 1 week », « 1 month ».
    static func label(_ period: Product.SubscriptionPeriod) -> String {
        let n = period.value
        switch period.unit {
        case .day: return n == 1 ? "1 day" : "\(n) days"
        case .week: return n == 1 ? "1 week" : "\(n) weeks"
        case .month: return n == 1 ? "1 month" : "\(n) months"
        case .year: return n == 1 ? "1 year" : "\(n) years"
        @unknown default: return "\(n)"
        }
    }

    /// Relit auprès de l'App Store ce qui est actif, et le dit au pacte (les écrans et les widgets lisent `plus`).
    @MainActor
    func refresh() async {
        guard mode == .store else { return }
        var found: Status?
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement, transaction.revocationDate == nil,
                  let plan = Plan.allCases.first(where: { Self.id($0) == transaction.productID }) else { continue }
            if let end = transaction.expirationDate, end < Date() { continue }
            if found == nil || plan == .yearly { found = Status(plan: plan, until: transaction.expirationDate) }
        }
        // Le renouvellement a-t-il été coupé ? Alors l'abonnement s'arrête à la date, et il faut le dire.
        if var active = found, let statuses = try? await products[active.plan]?.subscription?.status {
            for item in statuses {
                if case .verified(let renewal) = item.renewalInfo, renewal.currentProductID == Self.id(active.plan) {
                    active.renews = renewal.willAutoRenew
                }
            }
            found = active
        }
        status = found
        let plus = found != nil
        if store.state.plus != plus { store.update { $0.plus = plus } }
    }

    @MainActor
    func buy(_ plan: Plan) async {
        guard mode == .store, !working else { return }
        message = nil
        if products[plan] == nil { await load() }
        guard let product = products[plan] else {
            message = "The App Store isn't responding. Check your connection and try again."
            return
        }
        working = true
        defer { working = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result else {
                    message = "The purchase couldn't be verified. Nothing was unlocked."
                    return
                }
                await transaction.finish()
                await refresh()
                // L'essai n'est plus offert une fois pris : les formules sont relues.
                await load()
                Feel.success()
            case .pending:
                message = "Your purchase is waiting for approval. \(Brand.plus) unlocks as soon as it goes through."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = "The purchase didn't go through. Try again in a moment."
        }
    }

    /// « Restore Purchases » : relit les achats du compte Apple (nouvel iPhone, réinstallation).
    @MainActor
    func restore() async {
        guard mode == .store, !working else { return }
        working = true
        defer { working = false }
        var reached = true
        do { try await AppStore.sync() } catch { reached = false }
        await refresh()
        if status != nil {
            message = "\(Brand.plus) is active on this iPhone."
        } else {
            message = reached ? "No active subscription was found for this Apple Account." : "The App Store couldn't be reached. Try again in a moment."
        }
    }

    /// Pour les captures d'écran : un abonné d'exemple, ou personne.
    func pose(active: Bool) {
        guard mode == .demo else { return }
        status = active ? Status(plan: .yearly, until: Clock.now.addingTimeInterval(352 * 86_400)) : nil
        for i in offers.indices { offers[i].trial = !active && offers[i].plan == .yearly ? "3 days" : nil }
    }
}
