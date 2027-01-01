import StoreKit
import StoreKitTest
import XCTest
@testable import Rosace

// Le Pass Rosace acheté pour de vrai, dans la boutique d'essai d'Apple (Rosace.storekit) : aucun compte, aucun paiement.

@MainActor
final class AchatTests: XCTestCase {
    private var session: SKTestSession!
    private var memory: UserDefaults!

    override func setUp() async throws {
        let shop = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("Rosace.storekit")
        session = try SKTestSession(contentsOf: shop)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        memory = UserDefaults(suiteName: "essai-achat")
        memory.removePersistentDomain(forName: "essai-achat")
    }

    override func tearDown() async throws {
        session.clearTransactions()
        session = nil
    }

    func testSansAchat() async {
        let pass = Pass(memory: memory)
        await pass.refresh()
        XCTAssertFalse(pass.owned)
        await pass.load()
        XCTAssertEqual(pass.price?.filter(\.isNumber), "199", "prix affiché : \(pass.price ?? "aucun")")
    }

    func testAcheterPuisRetrouver() async {
        let pass = Pass(memory: memory)
        let done = await pass.buy()
        XCTAssertTrue(done, pass.note ?? "")
        XCTAssertTrue(pass.owned)
        XCTAssertNil(pass.note)

        // L'appli rouverte le sait tout de suite, avant même d'interroger l'App Store.
        XCTAssertTrue(Pass(memory: memory).owned)

        // Sur un appareil neuf, l'App Store le rappelle.
        memory.removePersistentDomain(forName: "essai-achat")
        let other = Pass(memory: memory)
        XCTAssertFalse(other.owned)
        await other.refresh()
        XCTAssertTrue(other.owned)
    }

    func testRembourser() async throws {
        let pass = Pass(memory: memory)
        _ = await pass.buy()
        XCTAssertTrue(pass.owned)
        let sale = try XCTUnwrap(session.allTransactions().first)
        try session.refundTransaction(identifier: sale.identifier)
        for _ in 0..<20 where pass.owned {
            try await Task.sleep(nanoseconds: 250_000_000)
            await pass.refresh()
        }
        XCTAssertFalse(pass.owned, "un achat remboursé ne débloque plus rien")
        XCTAssertFalse(Pass(memory: memory).owned)
    }

    /// Ceux qui ont payé l'appli au téléchargement gardent tout ; ceux qui l'ont prise gratuitement, non.
    func testAncienAcheteur() {
        let paying = Date(timeIntervalSince1970: 1_798_830_000)          // 1er janvier 2027, 19 h UTC
        let later = Date(timeIntervalSince1970: 1_799_000_000)           // 3 janvier 2027
        XCTAssertTrue(Pass.paid(on: paying, store: true))
        XCTAssertFalse(Pass.paid(on: later, store: true))
        XCTAssertFalse(Pass.paid(on: Date(timeIntervalSince1970: 1_375_340_400), store: false), "TestFlight donne une date de 2013")
    }
}
