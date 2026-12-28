import XCTest
@testable import ReserveEngine

final class GaugeTests: XCTestCase {
    private let services = Engine(profile: Profile(activity: .liberalBNC))
    private let sales = Engine(profile: Profile(activity: .vente))

    private func level(_ kind: ThresholdGauge.Kind, _ activity: Activity, cents: Int) -> ThresholdGauge.Level {
        let engine = Engine(profile: Profile(activity: activity))
        let one = Receipt(amount: Money(cents: cents), day: day("2026-05-01"), activity: activity)
        let gauges = engine.gauges(kind, receipts: [one], year: 2026)
        XCTAssertEqual(gauges.count, 1)
        return gauges[0].level
    }

    func testPlafondMicro() {
        for activity in Activity.allCases {
            let limit = activity == .vente ? 203_100_00 : 83_600_00
            XCTAssertEqual(level(.microCeiling, activity, cents: limit * 8 / 10 - 1), .calm, "\(activity)")
            XCTAssertEqual(level(.microCeiling, activity, cents: limit * 8 / 10), .near, "\(activity)")
            XCTAssertEqual(level(.microCeiling, activity, cents: limit - 1), .near, "\(activity)")
            XCTAssertEqual(level(.microCeiling, activity, cents: limit), .reached, "\(activity)")
            XCTAssertEqual(level(.microCeiling, activity, cents: limit * 2), .reached, "\(activity)")
        }
    }

    func testFranchiseDeTVA() {
        for activity in Activity.allCases {
            let limit = activity == .vente ? 85_000_00 : 37_500_00
            let raised = activity == .vente ? 93_500_00 : 41_250_00
            XCTAssertEqual(level(.vatExemption, activity, cents: limit * 8 / 10 - 1), .calm, "\(activity)")
            XCTAssertEqual(level(.vatExemption, activity, cents: limit * 8 / 10), .near, "\(activity)")
            XCTAssertEqual(level(.vatExemption, activity, cents: limit - 1), .near, "\(activity)")
            XCTAssertEqual(level(.vatExemption, activity, cents: limit), .reached, "\(activity)")
            XCTAssertEqual(level(.vatExemption, activity, cents: raised), .reached, "\(activity)")
            XCTAssertEqual(level(.vatExemption, activity, cents: raised + 1), .raisedExceeded, "\(activity)")
        }
    }

    func testPremierLancementSansEncaissement() {
        XCTAssertEqual(services.gauges(.microCeiling, receipts: [], year: 2026).map(\.limit), [euros(83_600)])
        XCTAssertEqual(sales.gauges(.microCeiling, receipts: [], year: 2026).map(\.limit), [euros(203_100)])
        XCTAssertEqual(services.gauges(.vatExemption, receipts: [], year: 2026).map(\.limit), [euros(37_500)])
        XCTAssertEqual(sales.gauges(.vatExemption, receipts: [], year: 2026).map(\.limit), [euros(85_000)])
        XCTAssertEqual(services.gauges(.microCeiling, receipts: [], year: 2026)[0].ratio, 0)
    }

    func testSeuleLAnneeCivileCompte() {
        let receipts = [receipt(1000, "2025-12-31"), receipt(200, "2026-01-01"), receipt(30, "2026-12-31"), receipt(4, "2027-01-01")]
        XCTAssertEqual(services.gauges(.microCeiling, receipts: receipts, year: 2026)[0].used, euros(230))
    }

    func testActiviteMixte() {
        // 80 000 € de services tiennent sous 83 600 € ; avec 130 000 € de vente, c'est le total qui dépasse 203 100 €.
        let receipts = [receipt(80_000, "2026-03-01", .servicesBIC), receipt(130_000, "2026-04-01", .vente)]
        let gauges = sales.gauges(.microCeiling, receipts: receipts, year: 2026)
        XCTAssertEqual(gauges.map(\.scope), [.total, .services], "la plus remplie d'abord")
        XCTAssertEqual(gauges.map(\.used), [euros(210_000), euros(80_000)])
        XCTAssertEqual(gauges.map(\.level), [.reached, .near])

        // L'inverse : peu de vente, mais les services seuls dépassent déjà leur seuil de TVA.
        let other = [receipt(38_000, "2026-03-01", .artisan), receipt(2_000, "2026-04-01", .vente)]
        let vat = services.gauges(.vatExemption, receipts: other, year: 2026)
        XCTAssertEqual(vat.map(\.scope), [.services, .total])
        XCTAssertEqual(vat.map(\.level), [.reached, .calm])
    }

    func testResteAvantLeSeuil() {
        XCTAssertEqual(services.gauges(.vatExemption, receipts: [receipt(30_000)], year: 2026)[0].remaining, euros(7_500))
        XCTAssertEqual(services.gauges(.vatExemption, receipts: [receipt(50_000)], year: 2026)[0].remaining, .zero)
    }

    // MARK: Prorata de l'année de création

    private func gauge(_ kind: ThresholdGauge.Kind, _ activity: Activity, created: String?, year: Int) -> ThresholdGauge {
        Engine(profile: Profile(activity: activity, creation: created.map(day))).gauges(kind, receipts: [], year: year)[0]
    }

    func testProrataLAnneeDeCreation() {
        // Création le 1er avril 2026 : 275 jours jusqu'au 31 décembre, les deux compris. Seuil x 275 / 365.
        let cases: [(Activity, micro: Int, vat: Int, raised: Int)] = [
            (.vente, 153_021, 64_041, 70_445), (.servicesBIC, 62_986, 28_253, 31_079), (.artisan, 62_986, 28_253, 31_079),
            (.liberalBNC, 62_986, 28_253, 31_079), (.liberalCipav, 62_986, 28_253, 31_079),
        ]
        for (activity, micro, vat, raised) in cases {
            let ceiling = gauge(.microCeiling, activity, created: "2026-04-01", year: 2026)
            XCTAssertEqual(ceiling.limit, euros(micro), "\(activity)")
            XCTAssertEqual(ceiling.proratedDays, 275)
            let exemption = gauge(.vatExemption, activity, created: "2026-04-01", year: 2026)
            XCTAssertEqual(exemption.limit, euros(vat), "\(activity)")
            XCTAssertEqual(exemption.raisedLimit, euros(raised), "\(activity)")
        }
    }

    func testPasDeProrataLesAutresAnnees() {
        for (created, year) in [(nil, 2026), ("2025-04-01", 2026), ("2026-04-01", 2027), ("2026-01-01", 2026)] as [(String?, Int)] {
            let ceiling = gauge(.microCeiling, .liberalBNC, created: created, year: year)
            XCTAssertEqual(ceiling.limit, euros(83_600), "création \(created ?? "avant 2026"), année \(year)")
            XCTAssertNil(ceiling.proratedDays)
            XCTAssertEqual(gauge(.vatExemption, .liberalBNC, created: created, year: year).raisedLimit, euros(41_250))
        }
    }

    func testProrataBornesEtAnneeBissextile() {
        let lastDay = gauge(.microCeiling, .liberalBNC, created: "2026-12-31", year: 2026)
        XCTAssertEqual(lastDay.proratedDays, 1)
        XCTAssertEqual(lastDay.limit, euros(229))   // 83 600 / 365 = 229,04
        let leap = gauge(.microCeiling, .liberalBNC, created: "2028-07-01", year: 2028)
        XCTAssertEqual(leap.limit, euros(42_028))   // 184 jours sur 366
    }

    func testLesAlertesSuiventLeSeuilReduit() {
        let engine = Engine(profile: Profile(activity: .liberalBNC, creation: day("2026-04-01")))
        func level(_ amount: Int) -> ThresholdGauge.Level {
            engine.gauges(.vatExemption, receipts: [receipt(amount, "2026-06-01")], year: 2026)[0].level
        }
        XCTAssertEqual([22_602, 22_603, 28_253, 31_079, 31_080].map(level), [.calm, .near, .reached, .reached, .raisedExceeded])
    }

    func testProrataEnActiviteMixte() {
        let engine = Engine(profile: Profile(activity: .servicesBIC, creation: day("2026-04-01")))
        let gauges = engine.gauges(.microCeiling, receipts: [receipt(100, "2026-05-01", .servicesBIC), receipt(1, "2026-05-01", .vente)], year: 2026)
        XCTAssertEqual(gauges.map(\.limit), [euros(62_986), euros(153_021)])
    }
}
