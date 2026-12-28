import XCTest
@testable import ReserveEngine

/// La taxe pour frais de chambre consulaire, en centimes sur 1 000 €.
final class ConsularTaxTests: XCTestCase {
    private func tax(_ activity: Activity, main: Activity? = nil, answer: ConsularTaxAnswer = .yes, created: String? = nil,
                     region: CraftRegion = .france, alsoInCCI: Bool = false, on iso: String = "2026-12-28") -> Int {
        let profile = Profile(activity: main ?? activity, creation: created.map(day), consularTax: answer,
                              craftRegion: region, craftAlsoInCCI: alsoInCCI)
        return Engine(profile: profile).split(receipt(1000, iso, activity)).consularTax.cents
    }

    func testCommercants() {
        XCTAssertEqual(tax(.vente), 15)
        XCTAssertEqual(tax(.servicesBIC), 44)
        XCTAssertEqual(tax(.vente, main: .servicesBIC), 15)
        // Les réglages d'artisan ne changent rien pour un commerçant.
        XCTAssertEqual(tax(.vente, region: .moselle, alsoInCCI: true), 15)
        XCTAssertEqual(tax(.servicesBIC, region: .alsace, alsoInCCI: true), 44)
    }

    func testArtisans() {
        let expected: [(CraftRegion, services: Int, sales: Int)] = [(.france, 480, 220), (.alsace, 650, 290), (.moselle, 830, 370)]
        XCTAssertEqual(Set(expected.map(\.0)), Set(CraftRegion.allCases))
        for (region, services, sales) in expected {
            XCTAssertEqual(tax(.artisan, region: region), services, "\(region)")
            XCTAssertEqual(tax(.vente, main: .artisan, region: region), sales, "achat-vente, \(region)")
            XCTAssertEqual(tax(.artisan, region: region, alsoInCCI: true), services + 7, "double inscription, \(region)")
            XCTAssertEqual(tax(.vente, main: .artisan, region: region, alsoInCCI: true), sales + 7, "\(region)")
        }
    }

    func testLesLiberauxNeLaPaientPas() {
        for activity in [Activity.liberalBNC, .liberalCipav] {
            for answer in ConsularTaxAnswer.allCases { XCTAssertEqual(tax(activity, answer: answer), 0) }
            XCTAssertEqual(tax(activity, main: .artisan, region: .moselle, alsoInCCI: true), 0, "encaissement libéral d'un artisan")
        }
        XCTAssertEqual(tax(.vente, main: .liberalBNC), 15, "vente d'un libéral en mode mixte")
    }

    func testReponseDeLUtilisateur() {
        XCTAssertEqual(tax(.artisan, answer: .yes), 480)
        XCTAssertEqual(tax(.artisan, answer: .no), 0)
        XCTAssertEqual(tax(.artisan, answer: .unknown), 480, "dans le doute, on la compte")
    }

    func testJamaisLAnneeDeCreation() {
        for answer in ConsularTaxAnswer.allCases {
            XCTAssertEqual(tax(.artisan, answer: answer, created: "2026-01-01", on: "2026-12-31"), 0)
        }
        XCTAssertEqual(tax(.artisan, created: "2026-12-31", on: "2027-01-01"), 480)
        XCTAssertEqual(tax(.artisan, created: "2025-06-01", on: "2026-01-01"), 480)
    }

    /// Une ligne à part, comptée dans « à mettre de côté ». Ni l'ACRE ni le versement libératoire ne la changent.
    func testLigneSepareeDansLeTotal() {
        let profile = Profile(activity: .artisan, creation: day("2026-07-01"), hasAcre: true, paysIncomeTaxAtSource: true)
        let split = Engine(profile: profile).split(receipt(1000, "2027-01-15", .artisan))
        XCTAssertEqual(split.contributions, euros(159))
        XCTAssertEqual(split.training, euros(3))
        XCTAssertEqual(split.consularTax, Money(cents: 4_80))
        XCTAssertEqual(split.incomeTax, euros(17))
        XCTAssertEqual(split.setAside, Money(cents: 183_80))
        XCTAssertEqual(split.yours, Money(cents: 816_20))
        XCTAssertEqual((split + split).consularTax, Money(cents: 9_60))
    }

    /// Un artisan garde son taux de CFP sur ce qu'il vend ; un commerçant reste à 0,1 %.
    func testFormationDUnArtisanQuiVend() {
        XCTAssertEqual(Engine(profile: Profile(activity: .artisan)).split(receipt(1000, "2026-12-28", .vente)).training, euros(3))
        XCTAssertEqual(Engine(profile: Profile(activity: .vente)).split(receipt(1000, "2026-12-28", .vente)).training, euros(1))
    }
}
