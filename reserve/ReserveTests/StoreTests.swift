import StoreKitTest
import XCTest
@testable import Reserve

/// Les prix, l'achat, la fin et la restauration de l'abonnement, avec un App Store simulé (`Reserve.storekit`).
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

    /// L'App Store simulé applique parfois un changement avec un léger retard.
    private func waitUntil(_ isPro: Bool, _ store: Store, line: UInt = #line) async throws {
        for _ in 0..<50 where store.isPro != isPro {
            try await Task.sleep(for: .milliseconds(100))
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

    func testAchatPuisFinDeLAbonnement() async throws {
        let store = await loadedStore()
        await store.buy(.yearly)
        XCTAssertNil(store.message)
        XCTAssertTrue(store.isPro)
        XCTAssertTrue(Store(defaults: defaults).isPro, "ouvert dès le lancement suivant")
        await store.load()
        XCTAssertNil(store.offers[.yearly]?.trialDays, "l'essai ne sert qu'une fois")

        try session.expireSubscription(productIdentifier: Plan.yearly.rawValue)
        try await waitUntil(false, store)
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

    func testAchatEnAttenteDeValidation() async throws {
        session.askToBuyEnabled = true
        let store = await loadedStore()
        await store.buy(.yearly)
        XCTAssertFalse(store.isPro)
        XCTAssertTrue(store.message?.contains("attend une validation") ?? false, store.message ?? "nil")
    }

    func testAcheterSansPrixCharges() async {
        let store = Store(defaults: defaults)
        await store.buy(.yearly)
        XCTAssertFalse(store.isPro)
        XCTAssertEqual(store.message, Store.unreachable)
    }
}
