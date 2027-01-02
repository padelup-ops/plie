import StoreKit
import Observation
import UIKit

/// Foldly+ : à vie (un achat, une fois pour toutes) ou pour 1 an (abonnement qui se renouvelle).
/// Les deux débloquent exactement la même chose.
@Observable
final class ClapetStore {
    static let plusID = "com.padelup.clapet.plus"
    /// Foldly+ pour 1 an (abonnement). Tant qu'Apple ne le sert pas, l'écran d'achat ne propose que « à vie ».
    static let yearID = "com.padelup.clapet.plus.year"

    var product: Product?
    var yearProduct: Product?
    /// Foldly+ vraiment acheté (à vie).
    private(set) var owned = false
    /// Foldly+ pour 1 an, en cours.
    private(set) var ownedYear = false
    /// Fin de la période en cours de l'abonnement (il se renouvelle ce jour-là, sauf s'il est arrêté).
    private(set) var yearEnds: Date?
    var isPurchasing = false
    /// Vient d'acheter (ou d'utiliser un code) : on demande une note juste après.
    var justBought = false
    var message: String?

    /// Version de test (TestFlight ou Xcode) : on peut simuler l'achat pour voir les deux modes.
    let isTestBuild: Bool = {
        #if DEBUG
        return true
        #else
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }()

    private(set) var simulatePlus = UserDefaults.standard.bool(forKey: "tester.simulatePlus")

    /// Foldly+ : acheté, ou simulé dans une version de test.
    /// A acheté la 1.0, quand Foldly était payante : garde tout, sans repayer.
    private(set) var earlyBuyer = UserDefaults.standard.bool(forKey: "earlyBuyer")

    /// Foldly+ acheté la dernière fois qu'on a su : valable dès le lancement, avant la réponse de l'App Store.
    private(set) var memory = PlusMemory()

    var hasPlus: Bool { DuoFolds.paidApp || owned || ownedYear || memory.active || earlyBuyer || (isTestBuild && simulatePlus) || Demo.plus }

    /// Appelé quand `hasPlus` change (pour prévenir les widgets).
    @ObservationIgnored var onChange: ((Bool) -> Void)?
    @ObservationIgnored private var updatesTask: Task<Void, Never>?
    @ObservationIgnored private var intentsTask: Task<Void, Never>?

    init() {
        recall()
        updatesTask = Task { @MainActor [weak self] in
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    // Code d'offre ou achat terminé hors de l'app : un achat de moins de 10 min.
                    if transaction.productID == Self.plusID || transaction.productID == Self.yearID, transaction.revocationDate == nil,
                       Date().timeIntervalSince(transaction.purchaseDate) < 600 {
                        self?.justBought = true
                    }
                    await transaction.finish()
                }
                await self?.refresh()
            }
        }
        // Achat lancé depuis la fiche App Store (achat mis en avant) : on le termine dans l'app.
        intentsTask = Task { @MainActor [weak self] in
            for await intent in PurchaseIntent.intents {
                guard let self else { continue }
                if intent.product.id == Self.plusID {
                    self.product = intent.product
                    await self.buy()
                } else if intent.product.id == Self.yearID {
                    self.yearProduct = intent.product
                    await self.buy(year: true)
                }
            }
        }
    }

    /// Relit ce qu'on savait de Foldly+. L'achat simulé d'une version de test n'est pas un achat.
    /// Aussi à chaque vérification : lancée par l'automatisation avant le premier déverrouillage, l'app ne pouvait
    /// encore rien relire.
    private func recall() {
        guard !memory.active, !simulatePlus, !Demo.seeded else { return }
        let d = UserDefaults.standard
        // Réglage absent (réglages pas encore lisibles) : le coffre partagé le sait aussi.
        let known = d.object(forKey: "plusActive") == nil ? ClapetVault.load().plus : d.bool(forKey: "plusActive")
        if known { memory = PlusMemory.load(known: true) }
    }

    /// App à l'écran et iPhone déverrouillé : sinon StoreKit peut répondre « aucun achat » à tort.
    @MainActor static var canJudge: Bool {
        UIApplication.shared.isProtectedDataAvailable && UIApplication.shared.applicationState == .active
    }

    func setSimulatePlus(_ on: Bool) {
        simulatePlus = on
        UserDefaults.standard.set(on, forKey: "tester.simulatePlus")
        onChange?(hasPlus)
    }

    /// Le prix affiché par l'App Store, dans la monnaie du pays.
    var price: String? { Demo.offers ? "9,99 €" : product?.displayPrice }
    var yearPrice: String? { Demo.offers ? "3,99 €" : yearProduct?.displayPrice }
    /// Les deux offres côte à côte : seulement quand l'App Store sert les deux.
    var hasTwoOffers: Bool { price != nil && yearPrice != nil }

    @MainActor
    func load() async {
        if product == nil || yearProduct == nil {
            let found = (try? await Product.products(for: [Self.plusID, Self.yearID])) ?? []
            if let p = found.first(where: { $0.id == Self.plusID }) { product = p }
            if let y = found.first(where: { $0.id == Self.yearID }) { yearProduct = y }
        }
        await refresh()
    }

    @MainActor
    func refresh() async {
        recall()
        var has = false
        var year = false
        var ends: Date?
        for await entitlement in Transaction.currentEntitlements {
            guard case .verified(let transaction) = entitlement, transaction.revocationDate == nil else { continue }
            if transaction.productID == Self.plusID {
                has = true
            } else if transaction.productID == Self.yearID {
                year = true
                ends = transaction.expirationDate
            }
        }
        // Aucun achat en cours : on ne retire Foldly+ que sur une preuve (voir PlusMemory).
        let answer: PlusAnswer = has || year ? .owned : await lastAnswer()
        memory.note(answer, sure: Self.canJudge)
        memory.save()
        owned = has
        ownedYear = year
        yearEnds = year ? ends : nil
        await checkEarlyBuyer()
        onChange?(hasPlus)
        // L'achat simulé ne sert que dans une version de test : une fois sur l'App Store, on l'oublie.
        if !isTestBuild, simulatePlus, Self.canJudge {
            simulatePlus = false
            UserDefaults.standard.removeObject(forKey: "tester.simulatePlus")
        }
    }

    /// Ce que dit la dernière transaction de chaque offre, quand aucune n'est en cours.
    @MainActor
    private func lastAnswer() async -> PlusAnswer {
        var life: Transaction?
        var year: Transaction?
        if case .verified(let t)? = await Transaction.latest(for: Self.plusID) { life = t }
        if case .verified(let t)? = await Transaction.latest(for: Self.yearID) { year = t }
        return PlusMemory.answer(lifetimeRevoked: life.map { $0.revocationDate != nil },
                                 yearRevoked: year.map { $0.revocationDate != nil }, yearEnds: year?.expirationDate)
    }

    /// Le premier téléchargement de l'app (son numéro de build) dit si la personne a payé la 1.0.
    @MainActor
    private func checkEarlyBuyer() async {
        guard !earlyBuyer, !isTestBuild else { return }
        guard let result = try? await AppTransaction.shared, case .verified(let app) = result else { return }
        if let build = Int(app.originalAppVersion), build < DuoFolds.firstFreeBuild {
            earlyBuyer = true
            UserDefaults.standard.set(true, forKey: "earlyBuyer")
        }
    }

    /// `year` : l'abonnement d'1 an au lieu de l'achat à vie.
    @MainActor
    func buy(year: Bool = false) async {
        if (year ? yearProduct : product) == nil { await load() }
        guard let product = year ? yearProduct : product else {
            message = String(localized: "The App Store isn't answering right now. Try again in a moment.")
            return
        }
        isPurchasing = true
        defer { isPurchasing = false }
        do {
            switch try await product.purchase() {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    await refresh()
                    justBought = true
                } else {
                    message = String(localized: "The purchase couldn't be verified.")
                }
            case .pending:
                message = String(localized: "Your purchase is waiting for approval.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            message = String(localized: "The purchase didn't go through. Try again in a moment.")
        }
    }

    @MainActor
    func restore() async {
        do {
            try await AppStore.sync()
        } catch {
            message = String(localized: "Purchases can't be restored right now.")
        }
        await refresh()
        if !owned && !ownedYear && !earlyBuyer && message == nil {
            message = String(localized: "No purchase to restore on this Apple Account.")
        }
    }
}
