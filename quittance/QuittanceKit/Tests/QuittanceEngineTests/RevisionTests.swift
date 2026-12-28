import XCTest
@testable import QuittanceEngine

final class RevisionTests: XCTestCase {
    private func terms(
        clause: Bool = true, anchor: String = "2025-07-20", quarter: Quarter = Quarter(2025, 2)!, last: String? = nil,
        zone: Zone = .metropole, energy: EnergyClass? = .c, start: String? = nil, years: Int = 3
    ) -> RevisionTerms {
        RevisionTerms(
            hasClause: clause, anchor: day(anchor), referenceQuarter: quarter, lastRevision: last.map(day), zone: zone,
            energyClass: energy, leaseStart: day(start ?? anchor), leaseYears: years)
    }

    // MARK: Le calcul

    /// L'exemple de service-public.gouv.fr (fiche F13723) : bail du 20 juillet 2025, 600 €, indice du 2e trimestre.
    func testOfficialExample() throws {
        let outlook = RevisionOutlook(terms: terms(), on: day("2026-07-20"))
        XCTAssertTrue(outlook.isAllowed)
        XCTAssertEqual(outlook.dueOn, day("2026-07-20"))
        XCTAssertEqual(outlook.newQuarter, Quarter(2026, 2))
        XCTAssertEqual(outlook.oldQuarter, Quarter(2025, 2))
        let revision = try XCTUnwrap(Revision(currentRent: euros(600), quarter: outlook.newQuarter, zone: .metropole))
        XCTAssertEqual([revision.newIndex.text, revision.oldIndex.text], ["148,37", "146,68"])
        XCTAssertEqual(revision.newRent, Money(cents: 60_691))
        XCTAssertEqual(revision.increase, Money(cents: 691))
    }

    func testEachZoneHasItsOwnIndex() throws {
        let q = Quarter(2026, 2)!
        let rents = try Zone.allCases.map { try XCTUnwrap(Revision(currentRent: euros(600), quarter: q, zone: $0)).newRent.cents }
        XCTAssertEqual(rents, [60_691, 60_689, 60_690])
    }

    func testManualIndices() {
        let revision = Revision(currentRent: euros(1000), quarter: Quarter(2027, 1)!, newIndex: IndexValue("150")!, oldIndex: IndexValue("146,6")!)
        XCTAssertEqual(revision.newRent, Money(cents: 102_319))
        for text in ["", "0", "abc", "146,612", "-3", "1,2,3", "14660000"] { XCTAssertNil(IndexValue(text), text) }
    }

    // MARK: Le tableau livré avec l'app

    func testTable() {
        let table = RentIndexTable.bundled
        XCTAssertEqual(table.value(Quarter(2026, 3)!, in: .metropole)?.text, "148,06")
        XCTAssertEqual(table.value(Quarter(2026, 3)!, in: .corse)?.text, "143,80")
        XCTAssertEqual(table.value(Quarter(2026, 3)!, in: .outreMer)?.text, "145,21")
        XCTAssertEqual(table.value(Quarter(2015, 1)!, in: .corse), table.value(Quarter(2015, 1)!, in: .metropole))
        XCTAssertNil(table.value(table.latestQuarter(in: .corse).adding(years: 1), in: .corse))
        XCTAssertGreaterThanOrEqual(table.updatedOn, day("2026-12-28"))
    }

    /// Un trou ou une faute de frappe dans le tableau se verrait ici.
    func testTableHasNoGapAndNoJump() {
        for zone in Zone.allCases {
            var quarter = Quarter(2008, 1)!
            let latest = RentIndexTable.bundled.latestQuarter(in: zone)
            while quarter <= latest {
                guard let value = RentIndexTable.bundled.value(quarter, in: zone) else { return XCTFail("\(zone) \(quarter.text)") }
                if let before = RentIndexTable.bundled.value(quarter.adding(years: -1), in: zone) {
                    let ratio = Double(value.hundredths) / Double(before.hundredths)
                    XCTAssertTrue((0.99...1.04).contains(ratio), "\(zone) \(quarter.text) : \(ratio)")
                }
                quarter = quarter.number == 4 ? Quarter(quarter.year + 1, 1)! : Quarter(quarter.year, quarter.number + 1)!
            }
        }
    }

    func testZoneFromPostalCode() {
        XCTAssertEqual(Zone(postalCode: "69007"), .metropole)
        XCTAssertEqual(Zone(postalCode: "20200"), .corse)
        XCTAssertEqual(Zone(postalCode: "97410"), .outreMer)
        XCTAssertEqual(Zone(postalCode: "97600"), .outreMer)
        XCTAssertEqual(Zone(postalCode: ""), .metropole)
    }

    // MARK: Les conditions

    func testNoClause() {
        XCTAssertEqual(RevisionOutlook(terms: terms(clause: false), on: day("2026-08-01")).obstacles, [.noClause])
    }

    func testOnceAYear() {
        XCTAssertEqual(RevisionOutlook(terms: terms(), on: day("2026-07-19")).obstacles, [.tooEarly(until: day("2026-07-20"))])
        XCTAssertEqual(
            RevisionOutlook(terms: terms(last: "2026-08-01"), on: day("2026-12-28")).obstacles, [.alreadyRevised(until: day("2027-07-20"))])
        XCTAssertTrue(RevisionOutlook(terms: terms(last: "2026-08-01"), on: day("2027-07-20")).isAllowed)
    }

    /// Une révision oubliée ne se rattrape pas : on ne compare que deux indices séparés d'un an.
    func testAMissedYearIsLost() {
        let outlook = RevisionOutlook(terms: terms(anchor: "2023-07-20", quarter: Quarter(2023, 2)!), on: day("2026-08-01"))
        XCTAssertEqual(outlook.oldQuarter, Quarter(2025, 2))
        XCTAssertEqual(outlook.newQuarter, Quarter(2026, 2))
    }

    /// Demandée en retard, la révision garde les indices de sa date, même si un indice plus récent est sorti.
    func testALateRequestKeepsItsIndices() {
        let outlook = RevisionOutlook(terms: terms(anchor: "2024-11-01", quarter: Quarter(2024, 2)!), on: day("2026-08-01"))
        XCTAssertEqual(outlook.dueOn, day("2025-11-01"))
        XCTAssertEqual(outlook.newQuarter, Quarter(2025, 2))
    }

    func testEnergyClass() {
        func obstacles(_ start: String, _ energy: EnergyClass?, _ zone: Zone, years: Int = 3, on: String) -> [RevisionOutlook.Obstacle] {
            RevisionOutlook(terms: terms(anchor: start, zone: zone, energy: energy, years: years), on: day(on)).obstacles
        }
        XCTAssertEqual(obstacles("2023-01-01", .f, .metropole, on: "2026-12-28"), [.energyClass(.f)])
        XCTAssertEqual(obstacles("2023-01-01", .g, .corse, on: "2026-12-28"), [.energyClass(.g)])
        XCTAssertEqual(obstacles("2023-01-01", .e, .metropole, on: "2026-12-28"), [])
        // Bail de 2021 : encore révisable début 2023, plus après sa reconduction de 2024.
        XCTAssertEqual(obstacles("2021-01-01", .g, .metropole, on: "2023-02-01"), [])
        XCTAssertEqual(obstacles("2021-01-01", .g, .metropole, on: "2024-01-01"), [.energyClass(.g)])
        // Outre-mer : l'interdiction date du 1er juillet 2024.
        XCTAssertEqual(obstacles("2023-01-01", .g, .outreMer, on: "2025-02-01"), [])
        XCTAssertEqual(obstacles("2023-01-01", .g, .outreMer, years: 1, on: "2025-02-01"), [.energyClass(.g)])
        // Classe inconnue : on ne bloque pas, on prévient.
        XCTAssertTrue(RevisionOutlook(terms: terms(energy: nil), on: day("2026-08-01")).energyClassUnknown)
    }

    // MARK: La lettre

    private func letter(effectiveOn: String, issuedOn: String = "2026-12-28") throws -> RevisionLetter {
        let home = Address(street: "12 rue des Lilas", postalCode: "69007", city: "Lyon")
        return try RevisionLetter(
            landlord: "Dominique Bernard", landlordAddress: home, tenants: ["Camille Martin"], home: home, leaseStart: day("2025-07-20"),
            revision: Revision(currentRent: euros(600), quarter: Quarter(2026, 2)!, zone: .metropole)!, charges: euros(80),
            chargesKind: .provision, dueOn: day("2026-07-20"), effectiveOn: day(effectiveOn), issuedIn: "Lyon", issuedOn: day(issuedOn),
            signature: nil)
    }

    func testLetter() throws {
        let letter = try letter(effectiveOn: "2027-01-01")
        XCTAssertEqual(plain(letter.formula), "Calcul : 600,00 € × 148,37 ÷ 146,68 = 606,91 €")
        XCTAssertEqual(
            plain(letter.conclusion[0]),
            "À compter du 1er janvier 2027, votre loyer mensuel hors charges sera donc de 606,91 € (six cent six euros et "
                + "quatre-vingt-onze centimes). Avec la provision pour charges de 80,00 €, le total à régler chaque mois sera de 686,91 €.")
        XCTAssertEqual(letter.rows.map(\.label)[1...2], ["IRL du 2e trimestre 2025", "IRL du 2e trimestre 2026"])
    }

    func testLetterIsNeverRetroactive() {
        XCTAssertThrowsError(try letter(effectiveOn: "2026-12-01")) {
            XCTAssertEqual($0 as? RevisionLetter.Problem, .retroactive(earliest: day("2026-12-28")))
        }
        XCTAssertThrowsError(try letter(effectiveOn: "2026-07-01", issuedOn: "2026-06-20")) {
            XCTAssertEqual($0 as? RevisionLetter.Problem, .retroactive(earliest: day("2026-07-20")))
        }
    }
}
