import XCTest
@testable import ReserveEngine

final class RemindersTests: XCTestCase {
    private func days(_ profile: Profile, _ today: String, _ count: Int, declarations: Int = 12) -> [String] {
        Engine(profile: profile).reminders(from: day(today), daysBefore: [7, 1], declarations: declarations)
            .prefix(count).map { "\($0.day.iso) J-\($0.daysBefore)" }
    }

    func testChaqueMois() {
        let profile = Profile(activity: .liberalBNC, frequency: .monthly)
        // Novembre se déclare jusqu'au 31 décembre, décembre jusqu'au 31 janvier, janvier jusqu'au 28 février.
        XCTAssertEqual(days(profile, "2026-12-20", 6),
                       ["2026-12-24 J-7", "2026-12-30 J-1", "2027-01-24 J-7", "2027-01-30 J-1", "2027-02-21 J-7", "2027-02-27 J-1"])
        XCTAssertEqual(days(profile, "2026-12-28", 2), ["2026-12-30 J-1", "2027-01-24 J-7"], "le rappel passé n'est pas reprogrammé")
        XCTAssertEqual(days(profile, "2026-12-24", 1), ["2026-12-24 J-7"], "le jour même compte")
        XCTAssertEqual(days(profile, "2026-12-31", 1), ["2027-01-24 J-7"])
    }

    func testChaqueTrimestre() {
        let profile = Profile(activity: .vente, frequency: .quarterly)
        XCTAssertEqual(days(profile, "2026-12-28", 4), ["2027-01-24 J-7", "2027-01-30 J-1", "2027-04-23 J-7", "2027-04-29 J-1"])
        let first = Engine(profile: profile).reminders(from: day("2026-12-28"), daysBefore: [7, 1]).first
        XCTAssertEqual(first?.period.first, day("2026-10-01"))
    }

    /// iOS garde 64 notifications au plus par app.
    func testNombreDeRappels() {
        let engine = Engine(profile: Profile(activity: .vente, frequency: .monthly))
        XCTAssertEqual(engine.reminders(from: day("2026-12-01"), daysBefore: [7, 1]).count, 24)
        XCTAssertEqual(engine.reminders(from: day("2026-12-01"), daysBefore: [1]).count, 12)
        XCTAssertTrue(engine.reminders(from: day("2026-12-01"), daysBefore: []).isEmpty)
    }

    // MARK: Seuils franchis

    private func crossed(_ before: [Receipt], _ after: [Receipt], _ activity: Activity = .liberalBNC) -> [String] {
        Engine(profile: Profile(activity: activity)).crossedThresholds(from: before, to: after, year: 2026)
            .map { "\($0.kind) \($0.scope) \($0.level)" }
    }

    func testSeuilsFranchis() {
        // Franchise de TVA des services : 37 500 €, seuil majoré 41 250 € ; 80 % = 30 000 €.
        XCTAssertEqual(crossed([receipt(29_999)], [receipt(29_999), receipt(1)]), ["vatExemption services near"])
        XCTAssertEqual(crossed([receipt(30_000)], [receipt(30_000), receipt(500)]), [], "déjà signalé")
        XCTAssertEqual(crossed([receipt(30_000)], [receipt(37_500)]), ["vatExemption services reached"])
        XCTAssertEqual(crossed([receipt(37_500)], [receipt(41_251)]), ["vatExemption services raisedExceeded"])
        XCTAssertEqual(crossed([receipt(37_500)], [receipt(20_000)]), [], "redescendre ne prévient pas")
        XCTAssertEqual(crossed([], [receipt(70_000)]), ["microCeiling services near", "vatExemption services raisedExceeded"])
        XCTAssertEqual(crossed([], [receipt(70_000, "2025-12-28")]), [], "seule l'année demandée compte")
    }

    /// En activité mixte, chaque jauge est comparée à elle-même : ici les services sont déjà à 82 %, et le total passe à 81 %.
    func testSeuilsFranchisEnMixte() {
        let before = [receipt(31_000, "2026-12-28", .artisan), receipt(36_000, "2026-12-28", .vente)]
        XCTAssertEqual(crossed(before, before + [receipt(2_000, "2026-12-28", .vente)], .artisan), ["vatExemption total near"])
    }
}
