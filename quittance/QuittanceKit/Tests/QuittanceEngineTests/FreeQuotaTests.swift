import XCTest
@testable import QuittanceEngine

final class FreeQuotaTests: XCTestCase {
    func testThreeMonthsAreFree() {
        var quota = FreeQuota()
        for month in ["a/2026-10", "a/2026-11", "a/2026-12"] {
            XCTAssertTrue(quota.allows(month))
            quota.use(month)
        }
        XCTAssertEqual(quota.left, 0)
        XCTAssertFalse(quota.allows("a/2027-01"))
        XCTAssertFalse(quota.allows("b/2026-12"), "un autre bail compte à part")
    }

    func testRedoingAMonthIsFree() {
        var quota = FreeQuota(used: ["a/2026-10", "a/2026-11", "a/2026-12"])
        XCTAssertTrue(quota.allows("a/2026-11"))
        quota.use("a/2026-11")
        XCTAssertEqual(quota.used.count, 3)
        // Un abonné en établit davantage : le reste ne devient jamais négatif.
        quota.use("a/2027-01")
        XCTAssertEqual(quota.left, 0)
    }
}
