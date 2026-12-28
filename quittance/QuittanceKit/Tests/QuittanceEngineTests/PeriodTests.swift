import XCTest
@testable import QuittanceEngine

final class PeriodTests: XCTestCase {
    private let december = RentPeriod(year: 2026, month: 12)

    func testFullMonthIsNotProrated() {
        for month in 1...12 {
            XCTAssertEqual(RentPeriod(year: 2028, month: month).prorated(Money(cents: 65_037)), Money(cents: 65_037))
        }
    }

    func testMoveInAndMoveOut() {
        let moveIn = december.limited(from: day("2026-12-15"), to: nil)!
        XCTAssertEqual(moveIn.days, 17)
        XCTAssertEqual(moveIn.prorated(euros(700)), Money(cents: 38_387))   // 700 × 17 ÷ 31 = 383,870…
        let moveOut = december.limited(from: day("2020-01-01"), to: day("2026-12-10"))!
        XCTAssertEqual(moveOut.days, 10)
        XCTAssertEqual(moveOut.prorated(euros(700)), Money(cents: 22_581))  // 225,806…
        let february = RentPeriod(year: 2028, month: 2).limited(from: day("2028-02-29"), to: nil)!
        XCTAssertEqual(february.prorated(euros(290)), euros(10))            // un jour sur 29
    }

    func testOutsideTheLease() {
        XCTAssertNil(december.limited(from: day("2027-01-01"), to: nil))
        XCTAssertNil(december.limited(from: day("2020-01-01"), to: day("2026-11-30")))
        XCTAssertEqual(december.limited(from: day("2020-01-01"), to: nil), december)
    }

    func testTotalIsTheSumOfTheTwoLines() {
        for first in 1...31 {
            let period = december.limited(from: Day(2026, 12, first)!, to: nil)!
            let due = RentDue(period: period, monthlyRent: Money(cents: 65_333), monthlyCharges: Money(cents: 4_777), chargesKind: .provision)
            XCTAssertEqual(due.total, due.rent + due.charges)
            XCTAssertEqual(due.rent, period.prorated(Money(cents: 65_333)))
        }
    }

    func testRoundingToTheNearestCent() {
        XCTAssertEqual(Money(cents: 1).scaled(by: 1, over: 2).cents, 1)
        XCTAssertEqual(Money(cents: 10).scaled(by: 1, over: 3).cents, 3)
        XCTAssertEqual(Money(cents: 20).scaled(by: 1, over: 3).cents, 7)
        XCTAssertEqual(Money(cents: -1).scaled(by: 1, over: 2).cents, -1)
    }

    func testTypedAmounts() {
        let expected = ["650": 65_000, "650,5": 65_050, "650.05": 65_005, " 1 234,50 € ": 123_450, "1\u{202F}234": 123_400, "0": 0, "650,": 65_000]
        for (text, cents) in expected { XCTAssertEqual(Money(typed: text)?.cents, cents, text) }
        for text in ["", ",5", "abc", "-5", "1,234", "1,2,3", "99999999", "1000001"] { XCTAssertNil(Money(typed: text), text) }
        XCTAssertEqual([Money(cents: 65_000).typed, Money(cents: 65_005).typed, Money.zero.typed], ["650", "650,05", ""])
    }

    func testStreetNumber() {
        func number(_ street: String) -> String? { Address(street: street, postalCode: "69007", city: "Lyon").streetNumber }
        XCTAssertEqual(number("12 rue des Lilas\n2e étage"), "12")
        XCTAssertEqual(number("12 bis, rue des Lilas"), "12 bis")
        XCTAssertEqual(number("7B avenue Foch"), "7B")
        XCTAssertNil(number("Lieu-dit Les Granges"))
        XCTAssertNil(number(""))
    }

    func testMonthsFollowEachOther() {
        XCTAssertEqual(december.next, RentPeriod(year: 2027, month: 1))
        XCTAssertEqual(december.next.previous, december)
        XCTAssertEqual(RentPeriod(containing: day("2026-12-28")), december)
    }

    func testText() {
        XCTAssertEqual(december.rangeText, "du 1er au 31 décembre 2026")
        XCTAssertEqual(december.complement, "de décembre 2026")
        XCTAssertEqual(RentPeriod(year: 2026, month: 4).complement, "d’avril 2026")
        XCTAssertEqual(RentPeriod(year: 2026, month: 8).complement, "d’août 2026")
        XCTAssertEqual(RentPeriod(year: 2026, month: 10).complement, "d’octobre 2026")
        XCTAssertEqual(december.limited(from: day("2026-12-15"), to: nil)!.complement, "pour la période du 15 au 31 décembre 2026")
        XCTAssertEqual(december.limited(from: day("2026-12-31"), to: nil)!.complement, "pour la journée du 31 décembre 2026")
    }

    func testAnniversaries() {
        XCTAssertEqual(day("2025-07-20").anniversaries(upTo: day("2026-07-19")), 0)
        XCTAssertEqual(day("2025-07-20").anniversaries(upTo: day("2026-07-20")), 1)
        XCTAssertEqual(day("2025-07-20").anniversaries(upTo: day("2025-07-19")), -1)
        XCTAssertEqual(day("2024-02-29").adding(years: 1), day("2025-02-28"))
        XCTAssertEqual(day("2024-02-29").anniversaries(upTo: day("2025-02-28")), 1)
    }
}
