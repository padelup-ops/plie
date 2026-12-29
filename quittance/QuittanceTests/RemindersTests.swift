import QuittanceData
import QuittanceEngine
import UserNotifications
import XCTest
@testable import Quittance

/// Un centre de notifications qui retient tout, sans demander d'autorisation.
private final class FakeCenter: NotificationCenterClient, @unchecked Sendable {
    var grants = true
    var requests: [String: UNNotificationRequest] = [:]
    /// Les ajouts qu'iOS refuse avant d'accepter.
    var refusals = 0
    var wasTouched = false

    func authorize() async -> Bool { grants }
    func isRefused() async -> Bool { !grants }
    func pendingIDs() async -> [String] {
        wasTouched = true
        return Array(requests.keys)
    }
    func remove(_ ids: [String]) {
        wasTouched = true
        ids.forEach { requests[$0] = nil }
    }
    func add(_ request: UNNotificationRequest) async throws {
        wasTouched = true
        if refusals > 0 {
            refusals -= 1
            throw UNError(.notificationsNotAllowed)
        }
        requests[request.identifier] = request
    }
}

@MainActor
final class RemindersTests: XCTestCase {
    private var center: FakeCenter!
    private var defaults: UserDefaults!
    private var reminders: Reminders!

    override func setUp() async throws {
        center = FakeCenter()
        defaults = UserDefaults(suiteName: "tests.rappels")
        defaults.removePersistentDomain(forName: "tests.rappels")
        reminders = Reminders(defaults: defaults, center: center)
    }

    private func date(_ year: Int, _ month: Int, _ day: Int, _ hour: Int, _ minute: Int = 0) -> Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day, hour: hour, minute: minute))!
    }

    private func reminder(_ id: String, _ year: Int, _ month: Int, _ day: Int) -> RentReminder {
        RentReminder(id: id, day: Day(year, month, day)!, title: "Loyer", text: "Texte \(id)")
    }

    func testOffUntilAskedThenRemembered() async {
        XCTAssertFalse(reminders.isOn)
        await reminders.turn(true)
        XCTAssertTrue(reminders.isOn)
        reminders.time = date(2027, 1, 1, 18, 30)
        let relaunched = Reminders(defaults: defaults, center: center)
        XCTAssertTrue(relaunched.isOn)
        XCTAssertEqual(relaunched.minutes, 18 * 60 + 30)
    }

    func testRefusalTurnsThemBackOff() async {
        center.grants = false
        await reminders.turn(true)
        XCTAssertFalse(reminders.isOn)
        XCTAssertTrue(reminders.isRefused)
        center.grants = true
        await reminders.check()
        XCTAssertFalse(reminders.isRefused)
    }

    func testFiresOnTheDayAtTheChosenHour() async throws {
        await reminders.turn(true)
        await reminders.schedule([reminder("a", 2027, 1, 5)], now: date(2026, 12, 29, 10))
        let request = try XCTUnwrap(center.requests["a"])
        XCTAssertEqual(request.content.body, "Texte a")
        let trigger = try XCTUnwrap(request.trigger as? UNCalendarNotificationTrigger)
        XCTAssertFalse(trigger.repeats)
        XCTAssertEqual(Calendar.current.date(from: trigger.dateComponents), date(2027, 1, 5, 9))
    }

    /// Le loyer noté entre-temps ne doit plus être rappelé, et l'heure passée ne sonne pas en retard.
    func testReplacesWhatWasPlanned() async {
        await reminders.turn(true)
        let now = date(2027, 1, 5, 9, 30)
        await reminders.schedule([reminder("janvier", 2027, 1, 5), reminder("fevrier", 2027, 2, 5), reminder("mars", 2027, 3, 5)], now: date(2027, 1, 1, 8))
        XCTAssertEqual(Set(center.requests.keys), ["janvier", "fevrier", "mars"])
        await reminders.schedule([reminder("janvier", 2027, 1, 5), reminder("mars", 2027, 3, 5)], now: now)
        XCTAssertEqual(Set(center.requests.keys), ["mars"])
        XCTAssertEqual(reminders.next(in: [reminder("mars", 2027, 3, 5), reminder("janvier", 2027, 1, 5)], after: now)?.id, "mars")
        await reminders.schedule([], now: now)
        XCTAssertTrue(center.requests.isEmpty)
    }

    /// Avant l'autorisation, l'app ne touche pas aux notifications : iOS 27 refuserait ensuite les rappels.
    func testLeavesNotificationsAloneUntilAsked() async {
        let now = date(2026, 12, 29, 10)
        await reminders.schedule([], now: now)
        await reminders.schedule([reminder("a", 2027, 1, 5)], now: now)
        XCTAssertFalse(center.wasTouched)
        await reminders.turn(true)
        await reminders.schedule([reminder("a", 2027, 1, 5)], now: now)
        XCTAssertEqual(Set(center.requests.keys), ["a"])
    }

    /// Un rappel refusé au premier essai ne manque pas pour autant, et un refus définitif ne tourne pas sans fin.
    func testInsistsWhenIOSRefuses() async {
        await reminders.turn(true)
        let now = date(2026, 12, 29, 10), both = [reminder("a", 2027, 1, 5), reminder("b", 2027, 2, 5)]
        center.refusals = 1
        await reminders.schedule(both, now: now)
        XCTAssertEqual(Set(center.requests.keys), ["a", "b"])
        XCTAssertFalse(reminders.isBlocked)
        center.requests = [:]
        center.refusals = .max
        await reminders.schedule(both, now: now)
        XCTAssertTrue(center.requests.isEmpty)
        XCTAssertTrue(reminders.isBlocked)
    }

    /// iOS oublie les notifications au-delà de 64 : on garde les plus proches.
    func testKeepsTheNearestOnes() async {
        await reminders.turn(true)
        let many = (0..<100).map { reminder("r\($0)", 2027 + $0 / 12, $0 % 12 + 1, 5) }
        await reminders.schedule(many.reversed(), now: date(2026, 12, 29, 10))
        XCTAssertEqual(Set(center.requests.keys), Set((0..<Reminders.limit).map { "r\($0)" }))
    }
}
