import ReserveEngine
import UserNotifications
import XCTest
@testable import Reserve

final class RemindersTests: XCTestCase {
    private func requests(_ frequency: Frequency, today: Day, now: Date) -> [UNNotificationRequest] {
        let engine = Engine(profile: Profile(activity: .liberalBNC, frequency: frequency))
        return Reminders.requests(engine.reminders(from: today, daysBefore: [7, 1]), frequency: frequency, now: now)
    }

    func testTexteEtMoment() throws {
        let today = Day(2026, 12, 20)!
        let monthly = requests(.monthly, today: today, now: today.date())
        XCTAssertEqual(monthly.count, 24)
        XCTAssertEqual(Set(monthly.map(\.identifier)).count, 24, "aucun rappel n'en remplace un autre")
        XCTAssertEqual(monthly[0].content.title, "Déclaration URSSAF dans 7 jours")
        XCTAssertEqual(monthly[0].content.body, "Déclare ton chiffre d'affaires de novembre au plus tard le jeudi 31 décembre.")
        XCTAssertEqual(monthly[1].content.title, "Déclaration URSSAF : c'est demain")
        let trigger = try XCTUnwrap(monthly[0].trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual([trigger.dateComponents.year, trigger.dateComponents.month, trigger.dateComponents.day, trigger.dateComponents.hour],
                       [2026, 12, 24, 9])

        let quarterly = requests(.quarterly, today: today, now: today.date())
        XCTAssertEqual(quarterly[0].content.body, "Déclare ton chiffre d'affaires du 4e trimestre 2026 au plus tard le dimanche 31 janvier.")
    }

    /// Le jour même : programmé avant 9 h, plus après.
    func testHeurePassee() {
        let today = Day(2026, 12, 24)!
        let noon = today.date()
        XCTAssertEqual(requests(.monthly, today: today, now: noon.addingTimeInterval(-4 * 3600)).count, 24)
        XCTAssertEqual(requests(.monthly, today: today, now: noon).count, 23)
    }
}
