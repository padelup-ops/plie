import StoreKit
import StoreKitTest
import UIKit
import XCTest
@testable import Rosace

// Le Pass Rosace acheté pour de vrai, dans la boutique d'essai d'Apple (Rosace.storekit) : aucun compte, aucun paiement.

private struct Stuck: Error, CustomStringConvertible {
    let name: String
    var description: String { "« \(name) » n'a pas répondu en 25 secondes" }
}

@MainActor
private final class Flag { var up = false }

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

    /// Une étape qui ne répond pas est nommée, au lieu de bloquer l'essai sans rien dire.
    private func step(_ name: String, _ work: @escaping @MainActor () async -> Void) async throws {
        let end = Flag()
        let start = Date()
        let scene = UIApplication.shared.connectedScenes.contains { $0.activationState == .foregroundActive }
        print("ETAPE \(name) | appli à l'écran : \(scene)")
        let task = Task { @MainActor in
            await work()
            end.up = true
        }
        while !end.up, Date().timeIntervalSince(start) < 25 { try await Task.sleep(nanoseconds: 50_000_000) }
        print("ETAPE \(name) | \(end.up ? "faite" : "BLOQUÉE") en \(String(format: "%.2f", Date().timeIntervalSince(start))) s")
        if !end.up {
            task.cancel()
            throw Stuck(name: name)
        }
    }

    private func buyThenFind() async throws {
        let pass = Pass(memory: memory)
        try await step("lire le prix") { await pass.load() }
        try await step("acheter") { _ = await pass.buy() }
        XCTAssertTrue(pass.owned, pass.note ?? "")
        XCTAssertNil(pass.note)

        // L'appli rouverte le sait tout de suite, avant même d'interroger l'App Store.
        XCTAssertTrue(Pass(memory: memory).owned)

        // Sur un appareil neuf, l'App Store le rappelle.
        memory.removePersistentDomain(forName: "essai-achat")
        let other = Pass(memory: memory)
        XCTAssertFalse(other.owned)
        try await step("retrouver") { await other.refresh() }
        XCTAssertTrue(other.owned)
    }

    /// Le premier à tourner (ordre alphabétique) : l'appli et la boutique viennent de démarrer.
    func testAcheterPuisRetrouver() async throws { try await buyThenFind() }

    /// Le même, plus tard, quand tout est réveillé.
    func testEncoreAcheterPuisRetrouver() async throws { try await buyThenFind() }

    /// Le même achat, demandé à Apple en lui donnant l'écran où poser sa feuille de paiement.
    func testAcheterDepuisUnEcran() async throws {
        guard #available(iOS 18.2, *) else { return }
        let scene = try XCTUnwrap(UIApplication.shared.connectedScenes.first { $0.activationState == .foregroundActive })
        let found = try await Product.products(for: [Pass.product]).first
        let item = try XCTUnwrap(found)
        try await step("acheter depuis l'écran") {
            do {
                let answer = try await item.purchase(confirmIn: scene)
                print("ETAPE réponse : " + String(describing: answer).prefix(60))
            } catch {
                print("ETAPE erreur : \(error)")
            }
        }
    }

    /// Acheté ailleurs, sans passer par l'écran de Rosace : seul « retrouver » est essayé.
    func testRetrouverSeul() async throws {
        _ = try await session.buyProduct(identifier: Pass.product)
        let pass = Pass(memory: memory)
        XCTAssertFalse(pass.owned)
        try await step("retrouver un achat fait ailleurs") { await pass.refresh() }
        XCTAssertTrue(pass.owned)
    }

    func testRembourser() async throws {
        let pass = Pass(memory: memory)
        try await step("acheter, pour rembourser") { _ = await pass.buy() }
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
