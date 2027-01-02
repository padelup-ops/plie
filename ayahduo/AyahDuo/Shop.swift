import StoreKit
import SwiftUI

// L'abonnement Famille pour de vrai : deux abonnements de l'App Store, au mois et à l'année, avec leur essai gratuit.
// L'App Store est la seule source : les prix affichés, la durée de l'essai et ce qui est actif viennent de lui
// (StoreKit 2). L'achat est vérifié sur l'appareil ; rien n'est envoyé à un serveur de l'éditeur.
// L'écran d'achat ne s'ouvre que depuis l'espace parent, donc derrière la porte des parents.
//
// Les deux produits se créent sur App Store Connect (tools/iap.py). Leurs identifiants suivent celui de l'appli :
// <identifiant>.family.monthly et <identifiant>.family.yearly.

@Observable
final class Shop {
    enum Plan: String, CaseIterable {
        case yearly, monthly
        var title: String { self == .yearly ? tr("Yearly", "Annuel") : tr("Monthly", "Mensuel") }
        /// « a year », « par mois ».
        var unit: String { self == .yearly ? tr("a year", "par an") : tr("a month", "par mois") }
    }

    /// Une formule, telle que l'App Store la vend à cette personne.
    struct Offer: Equatable {
        var plan: Plan
        /// Le prix dans la monnaie du compte : « $39.99 ».
        var price: String
        var amount: Decimal
        /// Pour l'année : ce que cela fait par mois.
        var perMonth: String?
        /// L'essai gratuit (« 7 days »), si cette personne y a encore droit.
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

    private let store: FamilyStore
    @ObservationIgnored private var products: [Plan: Product] = [:]
    @ObservationIgnored private var updates: Task<Void, Never>?

    static func id(_ plan: Plan) -> String {
        (Bundle.main.bundleIdentifier ?? "com.padelup.ayahduo") + ".family." + plan.rawValue
    }

    private static var demoTrial: String { tr("7 days", "7 jours") }

    init(store: FamilyStore, demo: Bool) {
        self.store = store
        mode = demo ? .demo : .store
        if demo {
            offers = [Offer(plan: .yearly, price: "$39.99", amount: Decimal(string: "39.99") ?? 40, perMonth: "$3.33", trial: nil),
                      Offer(plan: .monthly, price: "$6.99", amount: Decimal(string: "6.99") ?? 7, perMonth: nil, trial: nil)]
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

    /// « 7 days », « 1 semaine », « 1 month ».
    static func label(_ period: Product.SubscriptionPeriod) -> String {
        let n = period.value
        switch period.unit {
        case .day: return count(n, "day", "jour")
        case .week: return n == 1 ? tr("7 days", "7 jours") : count(n, "week", "semaine")
        case .month: return count(n, "month", "mois", frs: "mois")
        case .year: return count(n, "year", "an")
        @unknown default: return "\(n)"
        }
    }

    /// Relit auprès de l'App Store ce qui est actif, et le dit à la famille (les écrans lisent `plus`).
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
            message = tr("The App Store isn't responding. Check your connection and try again.", "L'App Store ne répond pas. Vérifiez la connexion et réessayez.")
            return
        }
        working = true
        defer { working = false }
        do {
            switch try await product.purchase() {
            case .success(let result):
                guard case .verified(let transaction) = result else {
                    message = tr("The purchase couldn't be verified. Nothing was unlocked.", "L'achat n'a pas pu être vérifié. Rien n'a été débloqué.")
                    return
                }
                await transaction.finish()
                await refresh()
                // L'essai n'est plus offert une fois pris : les formules sont relues.
                await load()
                Feel.success()
            case .pending:
                message = tr("Your purchase is waiting for approval. \(Brand.family) unlocks as soon as it goes through.",
                             "Votre achat attend une validation. \(Brand.family) s'ouvrira dès qu'il sera accepté.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = tr("The purchase didn't go through. Try again in a moment.", "L'achat n'a pas abouti. Réessayez dans un instant.")
        }
    }

    /// « Restaurer les achats » : relit les achats du compte Apple (nouvel appareil, réinstallation).
    @MainActor
    func restore() async {
        guard mode == .store, !working else { return }
        working = true
        defer { working = false }
        var reached = true
        do { try await AppStore.sync() } catch { reached = false }
        await refresh()
        if status != nil {
            message = tr("\(Brand.family) is active on this device.", "\(Brand.family) est actif sur cet appareil.")
        } else {
            message = reached ? tr("No active subscription was found for this Apple Account.", "Aucun abonnement actif n'a été trouvé pour ce compte Apple.")
                : tr("The App Store couldn't be reached. Try again in a moment.", "L'App Store n'a pas pu être joint. Réessayez dans un instant.")
        }
    }

    /// Pour les captures d'écran : un abonné d'exemple, ou personne.
    func pose(active: Bool) {
        guard mode == .demo else { return }
        status = active ? Status(plan: .yearly, until: Clock.now.addingTimeInterval(352 * 86_400)) : nil
        for i in offers.indices { offers[i].trial = active ? nil : Self.demoTrial }
    }
}
