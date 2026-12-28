import XCTest
@testable import ReserveEngine

func day(_ iso: String) -> Day { Day(iso: iso)! }
func euros(_ value: Int) -> Money { Money(euros: value) }

func receipt(_ amount: Int, _ iso: String = "2026-12-28", _ activity: Activity = .liberalBNC) -> Receipt {
    Receipt(amount: euros(amount), day: day(iso), activity: activity)
}
