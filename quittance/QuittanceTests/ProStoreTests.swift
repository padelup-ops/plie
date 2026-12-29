import QuittanceEngine
import StoreKitTest
import XCTest
@testable import Quittance

/// Les achats, avec la boutique de test d'Apple : les prix de `Quittance.storekit`, sans App Store ni argent.
@MainActor
final class ProStoreTests: XCTestCase {
    private var session: SKTestSession!
    private var defaults: UserDefaults!

    override func setUp() async throws {
        session = try SKTestSession(configurationFileNamed: "Quittance")
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        session.locale = Locale(identifier: "fr_FR")
        session.storefront = "FRA"
        defaults = UserDefaults(suiteName: "tests")
        defaults.removePersistentDomain(forName: "tests")
    }

    private struct NoTestStore: Error { let price: String? }

    private func makeStore() async throws -> ProStore {
        let store = ProStore(defaults: defaults)
        store.start()
        // Au démarrage, la boutique lit les prix de son côté : on attend qu'elle ait fini.
        for _ in 0..<50 where store.plans.isEmpty { try? await Task.sleep(for: .seconds(0.2)) }
        // Sans elle, l'app reçoit les vrais produits de l'App Store, et l'achat attend un mot de passe sans fin.
        guard store.plans.first?.price.hasPrefix("24,99") == true else { throw NoTestStore(price: store.plans.first?.price) }
        return store
    }

    private func plan(_ id: String, in store: ProStore) throws -> Plan { try XCTUnwrap(store.plans.first { $0.id == id }) }

    func testYearlyComesFirstWithItsTrial() async throws {
        let store = try await makeStore()
        XCTAssertEqual(store.plans.map(\.id), [ProStore.yearlyID, ProStore.monthlyID])
        let yearly = try plan(ProStore.yearlyID, in: store), monthly = try plan(ProStore.monthlyID, in: store)
        XCTAssertEqual([yearly.trialDays, monthly.trialDays], [7, 0])
        XCTAssertTrue(yearly.price.hasPrefix("24,99"), yearly.price)
        XCTAssertTrue(yearly.monthlyPrice?.hasPrefix("2,08") == true, yearly.monthlyPrice ?? "aucun")
        XCTAssertTrue(monthly.price.hasPrefix("2,99"), monthly.price)
        XCTAssertFalse(store.isPro)
    }

    func testBuyingUnlocksUntilItExpires() async throws {
        let store = try await makeStore()
        await store.buy(try plan(ProStore.yearlyID, in: store))
        XCTAssertTrue(store.isPro, store.message ?? "")
        XCTAssertTrue(ProStore(defaults: defaults).isPro, "le prochain lancement ne montre pas de verrou")
        try session.expireSubscription(productIdentifier: ProStore.yearlyID)
        for _ in 0..<50 where store.isPro {
            try? await Task.sleep(for: .seconds(0.2))
            await store.refresh()
        }
        XCTAssertFalse(store.isPro)
        // L'essai gratuit ne sert qu'une fois.
        await store.load()
        XCTAssertEqual(try plan(ProStore.yearlyID, in: store).trialDays, 0)
    }

    func testMonthlyUnlocksToo() async throws {
        let store = try await makeStore()
        await store.buy(try plan(ProStore.monthlyID, in: store))
        XCTAssertTrue(store.isPro, store.message ?? "")
    }

    func testTheCounterSurvivesARelaunch() {
        let store = ProStore(defaults: defaults)
        XCTAssertTrue(store.countQuittance("a/2026-10-01"))
        XCTAssertFalse(store.countQuittance("a/2026-11-01"))
        XCTAssertFalse(store.countQuittance("a/2026-12-01"))
        let relaunched = ProStore(defaults: defaults)
        XCTAssertEqual(relaunched.quota.left, 0)
        XCTAssertFalse(relaunched.allowsQuittance("a/2027-01-01"))
        XCTAssertTrue(relaunched.allowsQuittance("a/2026-12-01"))
    }
}
