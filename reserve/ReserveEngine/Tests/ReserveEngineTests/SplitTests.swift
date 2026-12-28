import XCTest
@testable import ReserveEngine

/// Le partage de 1 000 €, sans taxe consulaire (voir `ConsularTaxTests`), pour chaque type d'activité, avec et sans ACRE, avec et sans versement libératoire.
/// Les montants attendus sont écrits à la main : ils ne sont jamais relus dans `baremes.json`.
final class SplitTests: XCTestCase {
    private struct Expected {
        let activity: Activity
        let full, acreBeforeJuly, acreSinceJuly: Int   // cotisations sur 1 000 €, aux taux publiés
        let training, incomeTax: Int
    }

    private let expected = [
        Expected(activity: .vente, full: 123, acreBeforeJuly: 62, acreSinceJuly: 93, training: 1, incomeTax: 10),
        Expected(activity: .servicesBIC, full: 212, acreBeforeJuly: 106, acreSinceJuly: 159, training: 1, incomeTax: 17),
        Expected(activity: .artisan, full: 212, acreBeforeJuly: 106, acreSinceJuly: 159, training: 3, incomeTax: 17),
        Expected(activity: .liberalBNC, full: 256, acreBeforeJuly: 128, acreSinceJuly: 192, training: 2, incomeTax: 22),
        Expected(activity: .liberalCipav, full: 232, acreBeforeJuly: 134, acreSinceJuly: 174, training: 2, incomeTax: 22),
    ]

    private func verify(acreSince: String?, contributions: (Expected) -> Int) {
        XCTAssertEqual(Set(expected.map(\.activity)), Set(Activity.allCases), "tous les types sont essayés")
        for line in expected {
            for withTax in [false, true] {
                let engine = Engine(profile: Profile(
                    activity: line.activity, creation: acreSince.map(day), hasAcre: acreSince != nil,
                    paysIncomeTaxAtSource: withTax, consularTax: .no))
                let split = engine.split(receipt(1000, "2026-12-28", line.activity))
                let label = "\(line.activity), versement libératoire : \(withTax)"
                let tax = withTax ? line.incomeTax : 0
                XCTAssertEqual(split.contributions, euros(contributions(line)), label)
                XCTAssertEqual(split.training, euros(line.training), label)
                XCTAssertEqual(split.incomeTax, euros(tax), label)
                XCTAssertEqual(split.setAside, euros(contributions(line) + line.training + tax), label)
                XCTAssertEqual(split.yours, euros(1000 - contributions(line) - line.training - tax), label)
            }
        }
    }

    func testSansAcre() { verify(acreSince: nil) { $0.full } }
    func testAcreActiviteCreeeAvantJuillet2026() { verify(acreSince: "2026-06-30") { $0.acreBeforeJuly } }
    func testAcreActiviteCreeeDepuisJuillet2026() { verify(acreSince: "2026-07-01") { $0.acreSinceJuly } }

    /// La phrase du produit : « Sur ces 1 000 €, mets 258 € de côté, il te reste 742 € vraiment à toi. »
    func testExempleDeLaPromesse() {
        let split = Engine(profile: Profile(activity: .liberalBNC)).split(receipt(1000))
        XCTAssertEqual(split.setAside, euros(258))
        XCTAssertEqual(split.yours, euros(742))
    }

    // MARK: Fin de l'ACRE

    func testAcreDernierJour() {
        // Fin du 3e trimestre civil qui suit celui de la création.
        let cases = [
            ("2026-01-01", "2026-12-31"), ("2026-03-31", "2026-12-31"), ("2026-04-01", "2027-03-31"),
            ("2026-06-30", "2027-03-31"), ("2026-07-01", "2027-06-30"), ("2026-12-28", "2027-09-30"),
        ]
        for (creation, last) in cases {
            let engine = Engine(profile: Profile(activity: .vente, creation: day(creation), hasAcre: true))
            XCTAssertEqual(engine.acreLastDay, day(last), "création le \(creation)")
        }
        XCTAssertNil(Engine(profile: Profile(activity: .vente, creation: day("2026-02-01"))).acreLastDay, "sans ACRE")
        XCTAssertNil(Engine(profile: Profile(activity: .vente, hasAcre: true)).acreLastDay, "créée « avant 2026 », sans date")
    }

    func testLeTauxPleinRevientLeLendemainDeLAcre() {
        let engine = Engine(profile: Profile(activity: .liberalBNC, creation: day("2026-07-01"), hasAcre: true))
        XCTAssertEqual(engine.split(receipt(1000, "2027-06-30")).contributions, euros(192))
        XCTAssertEqual(engine.split(receipt(1000, "2027-07-01")).contributions, euros(256))
        XCTAssertEqual(engine.split(receipt(1000, "2026-06-30")).contributions, euros(256), "avant la création : taux plein")
    }

    // MARK: Arrondis et totaux

    func testArrondiAuCentimeEtTotalJuste() {
        let engine = Engine(profile: Profile(activity: .liberalBNC, paysIncomeTaxAtSource: true))
        let split = engine.split(Receipt(amount: Money(cents: 1999), day: day("2026-12-28"), activity: .liberalBNC))
        XCTAssertEqual(split.contributions, Money(cents: 512))   // 5,11744
        XCTAssertEqual(split.training, Money(cents: 4))          // 0,03998
        XCTAssertEqual(split.incomeTax, Money(cents: 44))        // 0,43978
        for cents in [0, 1, 2, 33, 999, 12_345, 8_360_001, 100_000_000_000] {
            let split = engine.split(Receipt(amount: Money(cents: cents), day: day("2026-12-28"), activity: .liberalBNC))
            XCTAssertEqual(split.setAside + split.yours, Money(cents: cents))
            XCTAssertGreaterThanOrEqual(split.yours, .zero)
        }
    }

    func testTotalDUnMoisMixte() {
        let engine = Engine(profile: Profile(activity: .liberalBNC))
        let total = engine.split([receipt(1000), receipt(500, "2026-12-02", .vente)])
        XCTAssertEqual(total.amount, euros(1500))
        XCTAssertEqual(total.contributions, Money(cents: 256_00 + 61_50))
        XCTAssertEqual(total.training, Money(cents: 2_00 + 50))
        XCTAssertEqual(engine.split([]), .zero)
    }
}
