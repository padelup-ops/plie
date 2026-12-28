import Foundation
import XCTest
@testable import ReserveEngine

/// Le fichier `baremes.json` : lisible, complet, et refusé clairement s'il est mal rempli.
final class RateBookTests: XCTestCase {
    private func bundledJSON() throws -> [String: Any] {
        let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
            .appendingPathComponent("../../Sources/ReserveEngine/Resources/baremes.json")
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(contentsOf: source)) as? [String: Any])
    }

    private func book(_ change: (inout [[String: Any]]) -> Void) throws -> RateBook {
        var file = try bundledJSON()
        var tables = try XCTUnwrap(file["baremes"] as? [[String: Any]])
        change(&tables)
        file["baremes"] = tables
        return try RateBook(json: JSONSerialization.data(withJSONObject: file))
    }

    func testFichierLivre() {
        let table = RateBook.bundled.table(on: day("2026-06-15"))
        XCTAssertEqual(table.validFrom, day("2026-01-01"))
        XCTAssertEqual(table.consularTax.exemptUpTo, 5000)
        XCTAssertEqual(RateBook.bundled.firstYear, 2026)
        for table in RateBook.bundled.tables {
            XCTAssertGreaterThan(table.microCeiling.sales, table.microCeiling.services)
            for threshold in [table.vatExemption.sales, table.vatExemption.services] {
                XCTAssertGreaterThan(threshold.raised, threshold.base)
            }
            for activity in Activity.allCases {
                XCTAssertLessThan(table.acre.ratesBefore[activity]!, table.acre.ratesSince[activity]!)
                XCTAssertLessThan(table.acre.ratesSince[activity]!, table.contributions[activity]!)
            }
        }
    }

    /// La mise à jour annuelle : un bloc de plus suffit, et l'année passée garde ses taux.
    func testUneNouvelleAnneeNeChangePasLAncienne() throws {
        let rates = try book { tables in
            var next = tables[tables.count - 1]
            next["valableDu"] = "2030-01-01"
            var contributions = next["cotisations"] as! [String: String]
            contributions["liberalBNC"] = "30"
            next["cotisations"] = contributions
            next["plafondMicro"] = ["vente": 300_000, "services": 100_000]
            tables.append(next)
        }
        let engine = Engine(profile: Profile(activity: .liberalBNC), rates: rates)
        XCTAssertEqual(engine.split(receipt(1000, "2026-12-31")).contributions, euros(256))
        XCTAssertEqual(engine.split(receipt(1000, "2030-01-01")).contributions, euros(300))
        XCTAssertEqual(engine.gauges(.microCeiling, receipts: [], year: 2026)[0].limit, euros(83_600))
        XCTAssertEqual(engine.gauges(.microCeiling, receipts: [], year: 2030)[0].limit, euros(100_000))
    }

    func testSansMiseAJourLeDernierBaremeContinue() throws {
        let engine = try Engine(profile: Profile(activity: .liberalBNC), rates: book { $0 = [$0[0]] })
        XCTAssertEqual(engine.split(receipt(1000, "2027-01-01")).contributions, euros(256))
        XCTAssertEqual(engine.split(receipt(1000, "2025-12-31")).contributions, euros(256))
    }

    func testFichierMalRempli() {
        XCTAssertThrowsError(try book { $0 = [] }) { XCTAssertEqual($0 as? RateBook.Problem, .empty) }
        XCTAssertThrowsError(try book { $0.append($0[0]) }) {
            XCTAssertEqual($0 as? RateBook.Problem, .notInOrder(day("2026-01-01")))
        }
        XCTAssertThrowsError(try book { tables in
            var rates = tables[0]["cotisations"] as! [String: String]
            rates["artisan"] = nil
            tables[0]["cotisations"] = rates
        }) {
            XCTAssertEqual($0 as? RateBook.Problem, .missingRate(list: "cotisations", activity: .artisan, table: day("2026-01-01")))
        }
        XCTAssertThrowsError(try book { tables in
            var rates = tables[0]["cotisations"] as! [String: String]
            rates["artisan"] = "21,2 %"
            tables[0]["cotisations"] = rates
        })
        XCTAssertThrowsError(try book { tables in
            var tax = tables[0]["taxeConsulaire"] as! [String: Any]
            var craft = tax["cma"] as! [String: Any]
            craft["moselle"] = nil
            tax["cma"] = craft
            tables[0]["taxeConsulaire"] = tax
        }) { XCTAssertEqual($0 as? RateBook.Problem, .missingRegion(.moselle, table: day("2026-01-01"))) }
        XCTAssertThrowsError(try book { $0[0]["valableDu"] = "2026-02-30" })
    }

    func testPourcentages() {
        XCTAssertEqual(Rate(percent: "25.6")?.millionths, 256_000)
        XCTAssertEqual(Rate(percent: "25,6")?.millionths, 256_000)
        XCTAssertEqual(Rate(percent: "0.1")?.millionths, 1_000)
        XCTAssertEqual(Rate(percent: "0.044")?.millionths, 440)
        XCTAssertEqual(Rate(percent: "1")?.millionths, 10_000)
        XCTAssertEqual(Rate(percent: "25.6")?.percent, Decimal(string: "25.6"))
        for wrong in ["", ".", "25.", ".5", "-1", "+1", "101", "100.1", "1.2.3", "25.6 %", "0.00001", "vingt"] {
            XCTAssertNil(Rate(percent: wrong), wrong)
        }
    }

    func testMontantTape() {
        for (text, cents) in [("1000", 1000_00), ("1 234,5", 1234_50), ("1234.56", 1234_56), ("12,", 12_00), (",5", 50),
                              ("0", 0), ("9999999,99", 9_999_999_99), ("1\u{202F}000 €", 1000_00)] {
            XCTAssertEqual(Money(typed: text), Money(cents: cents), text)
        }
        for wrong in ["", " ", ",", "-5", "1,234", "1,2,3", "10000000", "abc", "1e3"] {
            XCTAssertNil(Money(typed: wrong), wrong)
        }
    }
}
