import XCTest
@testable import ReserveEngine

final class FreePlanTests: XCTestCase {
    func testCinqEncaissementsParMois() {
        let december = [1, 4, 9, 28].map { Day(2026, 12, $0)! }
        let others = [Day(2026, 11, 30)!, Day(2025, 12, 5)!, Day(2027, 1, 1)!]
        XCTAssertEqual(FreePlan.remaining(inMonthOf: Day(2026, 12, 31)!, noted: []), 5)
        XCTAssertEqual(FreePlan.remaining(inMonthOf: Day(2026, 12, 31)!, noted: december + others), 1)
        XCTAssertEqual(FreePlan.remaining(inMonthOf: Day(2026, 12, 1)!, noted: december + [Day(2026, 12, 2)!]), 0)
        XCTAssertEqual(FreePlan.remaining(inMonthOf: Day(2026, 12, 1)!, noted: december + december), 0, "jamais négatif")
    }

    func testHistoriqueGratuit() {
        for (today, start) in [(Day(2026, 12, 28)!, Day(2026, 7, 1)!), (Day(2027, 1, 1)!, Day(2026, 10, 1)!),
                               (Day(2027, 3, 31)!, Day(2026, 10, 1)!), (Day(2027, 4, 1)!, Day(2027, 1, 1)!)] {
            XCTAssertEqual(FreePlan.historyStart(today: today), start, today.iso)
        }
    }

    /// Ce qu'il reste à déclarer n'est jamais caché.
    func testLaPeriodeADeclarerResteVisible() {
        var today = Day(2026, 7, 1)!
        while today < Day(2028, 7, 1)! {
            for frequency in Frequency.allCases {
                let period = Period.nextDue(from: today, frequency: frequency)
                XCTAssertGreaterThanOrEqual(period.first, FreePlan.historyStart(today: today), "\(today.iso) \(frequency)")
            }
            today = today.adding(days: 1)
        }
    }

    func testAjouterDesJours() {
        for (day, count, expected) in [("2026-12-28", 7, "2027-01-04"), ("2028-02-28", 1, "2028-02-29"), ("2026-03-28", 2, "2026-03-30"),
                                       ("2027-01-31", -7, "2027-01-24"), ("2027-01-01", -1, "2026-12-31"), ("2026-10-24", 2, "2026-10-26")] {
            XCTAssertEqual(Day(iso: day)!.adding(days: count).iso, expected)
        }
    }
}
