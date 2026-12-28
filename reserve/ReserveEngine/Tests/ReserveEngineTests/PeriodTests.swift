import XCTest
@testable import ReserveEngine

final class PeriodTests: XCTestCase {
    func testMensuelleFinDuMoisSuivant() {
        let dues = ["2026-02-28", "2026-03-31", "2026-04-30", "2026-05-31", "2026-06-30", "2026-07-31",
                    "2026-08-31", "2026-09-30", "2026-10-31", "2026-11-30", "2026-12-31", "2027-01-31"]
        for (index, due) in dues.enumerated() {
            let period = Period(containing: Day(2026, index + 1, 15)!, frequency: .monthly)
            XCTAssertEqual(period.first, Day(2026, index + 1, 1))
            XCTAssertEqual(period.due, day(due))
        }
        XCTAssertEqual(Period(containing: day("2028-01-10"), frequency: .monthly).due, day("2028-02-29"), "année bissextile")
    }

    func testTrimestrielleAvrilJuilletOctobreJanvier() {
        let quarters = [
            ("2026-01-01", "2026-03-31", "2026-04-30"), ("2026-04-01", "2026-06-30", "2026-07-31"),
            ("2026-07-01", "2026-09-30", "2026-10-31"), ("2026-10-01", "2026-12-31", "2027-01-31"),
        ]
        for (first, last, due) in quarters {
            for inside in [first, last] {
                let period = Period(containing: day(inside), frequency: .quarterly)
                XCTAssertEqual([period.first, period.last, period.due], [day(first), day(last), day(due)])
            }
        }
    }

    func testProchaineEcheance() {
        // Le 28 décembre, il reste novembre à déclarer avant le 31 ; en trimestriel, octobre-décembre avant fin janvier.
        let monthly = Period.nextDue(from: day("2026-12-28"), frequency: .monthly)
        XCTAssertEqual(monthly.first, day("2026-11-01"))
        XCTAssertEqual(day("2026-12-28").days(until: monthly.due), 3)
        XCTAssertEqual(Period.nextDue(from: day("2026-12-28"), frequency: .quarterly).due, day("2027-01-31"))

        // Le jour même compte encore, le lendemain on passe à la suivante.
        XCTAssertEqual(Period.nextDue(from: day("2026-10-31"), frequency: .quarterly).first, day("2026-07-01"))
        XCTAssertEqual(Period.nextDue(from: day("2026-11-01"), frequency: .quarterly).first, day("2026-10-01"))
        XCTAssertEqual(Period.nextDue(from: day("2027-01-05"), frequency: .monthly).first, day("2026-12-01"), "passage d'année")
    }

    func testPasDeDeclarationAvantLaCreation() {
        func engine(_ created: String?) -> Engine { Engine(profile: Profile(activity: .liberalBNC, creation: created.map(day))) }
        let today = day("2026-12-28")
        XCTAssertEqual(engine(nil).nextDeclaration(from: today).first, day("2026-11-01"))
        XCTAssertEqual(engine("2026-11-30").nextDeclaration(from: today).first, day("2026-11-01"))
        XCTAssertEqual(engine("2026-12-01").nextDeclaration(from: today).first, day("2026-12-01"))

        let november = Period(containing: day("2026-11-15"), frequency: .monthly)
        XCTAssertTrue(engine("2026-10-01").isFirstDeadlineUncertain(for: november))
        XCTAssertFalse(engine("2026-08-01").isFirstDeadlineUncertain(for: november))
        XCTAssertFalse(engine(nil).isFirstDeadlineUncertain(for: november))
    }

    func testChiffreDAffairesADeclarer() {
        let engine = Engine(profile: Profile(activity: .liberalBNC, frequency: .quarterly))
        let receipts = [receipt(999, "2026-09-30"), receipt(100, "2026-10-01"), receipt(20, "2026-12-31"),
                        receipt(3, "2026-11-11", .vente), receipt(999, "2027-01-01")]
        let quarter = Period(containing: day("2026-12-28"), frequency: .quarterly)
        XCTAssertEqual(engine.turnover(receipts, in: quarter), [.liberalBNC: euros(120), .vente: euros(3)])
    }

    func testJours() {
        XCTAssertNil(Day(2026, 2, 29))
        XCTAssertNotNil(Day(2028, 2, 29))
        XCTAssertNil(Day(2026, 13, 1))
        XCTAssertNil(Day(iso: "2026-7-1"))
        XCTAssertEqual(day("2026-07-01").key, 20_260_701)
        XCTAssertEqual(Day(key: 20_260_701), day("2026-07-01"))
        XCTAssertNil(Day(key: 20_260_231))
        XCTAssertEqual(day("2026-12-31").days(until: day("2027-01-01")), 1)
        XCTAssertEqual(day("2028-02-28").days(until: day("2028-03-01")), 2)
        XCTAssertEqual(day("2026-01-01").days(until: day("2027-01-01")), 365)
        XCTAssertEqual(day("2027-01-01").days(until: day("2026-12-31")), -1)
        // Aller-retour avec Date, y compris les jours de changement d'heure et loin de Paris.
        for zone in ["Europe/Paris", "America/Martinique", "Indian/Reunion", "Pacific/Noumea"].map({ TimeZone(identifier: $0)! }) {
            for iso in ["2026-03-29", "2026-10-25", "2026-12-31"] {
                XCTAssertEqual(Day(day(iso).date(timeZone: zone), timeZone: zone), day(iso))
            }
        }
    }
}
