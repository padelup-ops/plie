import StoreKitTest
import XCTest
@testable import Reserve

/// Les prix, l'achat, la fin et la restauration de l'abonnement, avec un App Store simulé (`Reserve.storekit`).
///
/// Juste après l'installation de l'app, le simulateur envoie le premier achat au vrai App Store, et l'essai reste bloqué.
/// Il suffit d'avoir lancé `testPrixEtEssai` une fois avant ; la vérification GitHub le fait.
@MainActor
final class StoreTests: XCTestCase {
    private var session: SKTestSession!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        let configuration = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Reserve.storekit")
        session = try SKTestSession(contentsOf: configuration)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        defaults = UserDefaults(suiteName: "essai-abonnement")
        defaults.removePersistentDomain(forName: "essai-abonnement")
    }

    override func tearDown() async throws {
        session.clearTransactions()
        session = nil
    }

    private func loadedStore() async -> Store {
        let store = Store(defaults: defaults)
        await store.load()
        await store.refresh()
        return store
    }

    /// L'App Store simulé applique un changement avec un peu de retard.
    private func waitUntil(_ isPro: Bool, _ store: Store, seconds: Double = 15, line: UInt = #line) async throws {
        let limit = Date(timeIntervalSinceNow: seconds)
        while store.isPro != isPro, Date() < limit {
            try await Task.sleep(for: .milliseconds(200))
            await store.refresh()
        }
        XCTAssertEqual(store.isPro, isPro, line: line)
    }

    func testPrixEtEssai() async throws {
        let store = await loadedStore()
        XCTAssertFalse(store.isPro)
        XCTAssertFalse(store.isUnreachable)
        let yearly = try XCTUnwrap(store.offers[.yearly]), monthly = try XCTUnwrap(store.offers[.monthly])
        XCTAssertTrue(yearly.price.contains("24,99"), yearly.price)
        XCTAssertTrue(yearly.perMonth?.contains("2,08") ?? false, yearly.perMonth ?? "nil")
        XCTAssertEqual(yearly.trialDays, 7)
        XCTAssertTrue(monthly.price.contains("3,99"), monthly.price)
        XCTAssertNil(monthly.perMonth)
        XCTAssertNil(monthly.trialDays, "pas d'essai sur le mensuel")
    }

    /// Un essai arrêté avant la fin reste ouvert jusqu'au bout, puis Pro se referme. Une période dure ici dix secondes.
    /// (`expireSubscription` n'est pas utilisé : dans le simulateur, l'ancienne date reste parfois en mémoire.)
    func testAchatPuisFinDeLAbonnement() async throws {
        session.timeRate = .oneRenewalEveryTenSeconds
        let store = await loadedStore()
        await store.buy(.yearly)
        XCTAssertNil(store.message)
        XCTAssertTrue(store.isPro)
        XCTAssertTrue(Store(defaults: defaults).isPro, "ouvert dès le lancement suivant")
        await store.load()
        XCTAssertNil(store.offers[.yearly]?.trialDays, "l'essai ne sert qu'une fois")

        let transaction = try XCTUnwrap(session.allTransactions().last)
        try session.disableAutoRenewForTransaction(identifier: transaction.identifier)
        await store.refresh()
        XCTAssertTrue(store.isPro, "arrêter le renouvellement ne coupe pas l'essai")
        try await waitUntil(false, store, seconds: 30)
        XCTAssertFalse(Store(defaults: defaults).isPro)
    }

    func testRestaurerSurUnNouvelIPhone() async throws {
        let first = await loadedStore()
        await first.restore()
        XCTAssertEqual(first.message, "Aucun abonnement en cours sur ce compte Apple.")
        await first.buy(.monthly)
        XCTAssertTrue(first.isPro)

        defaults.removePersistentDomain(forName: "essai-abonnement")
        let second = Store(defaults: defaults)
        XCTAssertFalse(second.isPro)
        await second.restore()
        XCTAssertTrue(second.isPro)
        XCTAssertNil(second.message)
    }

    func testRemboursement() async throws {
        let store = await loadedStore()
        await store.buy(.monthly)
        XCTAssertTrue(store.isPro)
        let transaction = try XCTUnwrap(session.allTransactions().last)
        try session.refundTransaction(identifier: transaction.identifier)
        try await waitUntil(false, store)
    }

    /// « Demander l'autorisation d'achat » : rien ne s'ouvre avant l'accord du parent.
    func testValidationParUnParent() async throws {
        session.askToBuyEnabled = true
        let store = await loadedStore()
        await store.buy(.yearly)
        XCTAssertFalse(store.isPro)
        XCTAssertTrue(store.message?.contains("attend une validation") ?? false, store.message ?? "nil")
        let transaction = try XCTUnwrap(session.allTransactions().last)
        try session.approveAskToBuyTransaction(identifier: transaction.identifier)
        try await waitUntil(true, store)
    }

    func testAcheterSansPrixCharges() async {
        let store = Store(defaults: defaults)
        await store.buy(.yearly)
        XCTAssertFalse(store.isPro)
        XCTAssertEqual(store.message, Store.unreachable)
    }
}
