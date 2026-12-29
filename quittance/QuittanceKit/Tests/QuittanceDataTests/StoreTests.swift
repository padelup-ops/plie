#if canImport(SwiftData)
@testable import QuittanceData
import QuittanceEngine
import SwiftData
import XCTest

@MainActor
final class StoreTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext { container.mainContext }
    private let november = RentPeriod(year: 2026, month: 11)
    private let december = RentPeriod(year: 2026, month: 12)

    override func setUp() async throws { container = try QuittanceStore.container(inMemory: true) }

    private func day(_ iso: String) -> Day { Day(iso: iso)! }

    private func makeLease(start: String = "2025-07-20") throws -> Lease {
        let landlord = Landlord(name: "Dominique Bernard", address: Address(street: "4 place des Tilleuls", postalCode: "69003", city: "Lyon"))
        let home = Home(address: Address(street: "12 rue des Lilas", postalCode: "69007", city: "Lyon"), energyClass: .c)
        let lease = Lease(
            tenants: ["Camille Martin", "Alex Durand"], start: day(start), trackedFrom: day("2026-10-01"), rent: Money(euros: 600), charges: Money(euros: 80),
            chargesKind: .provision, dueDay: 5, hasRevisionClause: true, referenceQuarter: Quarter(2025, 2))
        context.insert(landlord)
        landlord.homes.append(home)
        home.leases.append(lease)
        landlord.signature = Signature(strokes: [[.init(x: 0, y: 0), .init(x: 10, y: 5)]])
        try context.save()
        return lease
    }

    /// Relit depuis le stockage, comme après un redémarrage de l'app.
    private func reloaded() throws -> Lease {
        try context.save()
        return try XCTUnwrap(ModelContext(container).fetch(FetchDescriptor<Lease>()).first)
    }

    func testOneTapThenTheQuittance() throws {
        let lease = try makeLease()
        XCTAssertEqual(lease.settlement(for: december), .unpaid)
        try lease.receive(on: day("2026-12-05"), for: december)
        XCTAssertEqual(lease.settlement(for: december), .paid(on: day("2026-12-05"), surplus: .zero))
        let issued = try lease.issueDocument(for: december, on: day("2026-12-28"))
        XCTAssertEqual(issued.kind, .quittance)

        let copy = try reloaded()
        let document = try XCTUnwrap(copy.documents.first?.rentDocument)
        XCTAssertEqual(document.tenants, ["Camille Martin", "Alex Durand"])
        XCTAssertEqual(document.amount, Money(euros: 680))
        XCTAssertNotNil(document.signature)
        XCTAssertEqual(copy.documents.first?.month, december)

        // Un deuxième appui ne compte pas le loyer deux fois, et ne refait pas la quittance.
        try lease.receive(on: day("2026-12-06"), for: december)
        XCTAssertEqual(lease.record(for: december)?.payments.count, 1)
        XCTAssertEqual(try lease.issueDocument(for: december, on: day("2026-12-30")), issued)
        XCTAssertEqual(lease.documents.count, 1)
    }

    /// Le compteur gratuit reconnaît un mois de bail, même relu plus tard, et ne le confond avec aucun autre.
    func testQuotaKeyNamesOneMonthOfOneLease() throws {
        let lease = try makeLease()
        let key = lease.quotaKey(for: december)
        XCTAssertEqual(try reloaded().quotaKey(for: december), key)
        XCTAssertNotEqual(lease.quotaKey(for: november), key)
        XCTAssertEqual(lease.quotaKey(for: try XCTUnwrap(december.limited(from: day("2026-12-10"), to: nil))), key, "un mois entamé reste le même mois")
        let other = Lease(
            tenants: ["Camille Martin"], start: day("2025-07-20"), trackedFrom: day("2026-10-01"), rent: Money(euros: 600), charges: .zero,
            chargesKind: .provision, dueDay: 5)
        XCTAssertNotEqual(other.quotaKey(for: december), key)
    }

    func testRemindersFollowTheLease() throws {
        let lease = try makeLease()
        let january = RentPeriod(year: 2027, month: 1)
        var reminders = lease.reminders(from: day("2026-12-28"))
        XCTAssertEqual(reminders.count, 11, "décembre est passé : restent janvier à novembre")
        XCTAssertEqual(reminders.first?.day, day("2027-01-05"))
        XCTAssertEqual(reminders.first?.title, "Loyer de janvier 2027")
        // L'espace insécable garde le montant et son « € » sur la même ligne.
        XCTAssertEqual(reminders.first?.text, "12 rue des Lilas : 680,00\u{A0}€ attendus aujourd’hui.")
        XCTAssertEqual(lease.month(ofReminder: try XCTUnwrap(reminders.first?.id)), january)
        XCTAssertNil(try makeLease().month(ofReminder: try XCTUnwrap(reminders.first?.id)), "le rappel d'un autre bail")
        XCTAssertEqual(lease.reminders(from: day("2026-12-05")).first?.day, day("2026-12-05"), "le jour même compte encore")

        // Un versement partiel change le texte, un mois soldé se tait.
        try lease.receive(Money(euros: 500), on: day("2027-01-02"), for: january)
        XCTAssertEqual(lease.reminders(from: day("2027-01-03")).first?.text, "12 rue des Lilas : il reste 180,00\u{A0}€ à recevoir.")
        try lease.receive(on: day("2027-01-03"), for: january)
        XCTAssertEqual(lease.reminders(from: day("2027-01-03")).first?.day, day("2027-02-05"))

        // Plus rien après le départ du locataire, et le 31 devient le dernier jour des mois courts.
        lease.dueDay = 31
        lease.end = day("2027-03-31")
        reminders = lease.reminders(from: day("2027-02-01"))
        XCTAssertEqual(reminders.map(\.day), [day("2027-02-28"), day("2027-03-31")])

        // L'aide au logement couvre tout : le locataire ne doit rien, l'app ne réclame rien.
        lease.housingAid = Money(euros: 680)
        XCTAssertTrue(lease.reminders(from: day("2027-02-01")).isEmpty)
    }

    func testPartialThenPaid() throws {
        let lease = try makeLease()
        try lease.receive(Money(euros: 300), on: day("2026-12-05"), for: december)
        XCTAssertEqual(try lease.issueDocument(for: december, on: day("2026-12-05")).kind, .recu)
        try lease.receive(on: day("2026-12-20"), for: december)
        XCTAssertEqual(try lease.issueDocument(for: december, on: day("2026-12-20")).kind, .quittance)
        XCTAssertEqual(try reloaded().documents.count, 2)
    }

    /// Loyer 600, charges 80, aide 200 : un appui note les 480 € du locataire. L'aide d'un mois se corrige sans toucher aux autres.
    func testHousingAid() throws {
        let lease = try makeLease()
        lease.housingAid = Money(euros: 200)
        try lease.receive(on: day("2026-12-05"), for: december)
        let quittance = try XCTUnwrap(lease.issueDocument(for: december, on: day("2026-12-05")).rentDocument)
        XCTAssertEqual(quittance.kind, .quittance)
        XCTAssertEqual(quittance.amount, Money(euros: 480))

        try lease.setHousingAid(Money(euros: 150), for: november)
        XCTAssertEqual(lease.settlement(for: november), .unpaid)
        try lease.receive(Money(euros: 480), on: day("2026-11-05"), for: november)
        let copy = try reloaded()
        XCTAssertEqual(copy.settlement(for: november), .partial(paid: Money(euros: 480), remaining: Money(euros: 50)))
        XCTAssertEqual(copy.settlement(for: december), .paid(on: day("2026-12-05"), surplus: .zero))
        XCTAssertEqual(copy.due(for: december.next)?.housingAid, Money(euros: 200))
    }

    /// Corriger le bail refait une quittance juste, sans toucher à celle déjà remise.
    func testOldDocumentsNeverChange() throws {
        let lease = try makeLease()
        try lease.receive(on: day("2026-12-05"), for: december)
        let first = try lease.issueDocument(for: december, on: day("2026-12-05"))
        lease.tenants = ["Camille Martin-Durand"]
        let second = try lease.issueDocument(for: december, on: day("2026-12-28"))
        XCTAssertNotEqual(first, second)
        XCTAssertEqual(first.rentDocument?.tenants, ["Camille Martin", "Alex Durand"])
        XCTAssertEqual(second.rentDocument?.tenants, ["Camille Martin-Durand"])
    }

    func testMoveInMonthIsProrated() throws {
        let lease = try makeLease(start: "2026-12-15")
        let due = try XCTUnwrap(lease.due(for: december))
        XCTAssertEqual(due.rent, Money(cents: 32_903))    // 600 × 17 ÷ 31
        XCTAssertEqual(due.charges, Money(cents: 4_387))  // 80 × 17 ÷ 31
        XCTAssertNil(lease.due(for: november))
        XCTAssertThrowsError(try lease.receive(on: day("2026-11-05"), for: november))
        lease.end = day("2027-01-10")
        XCTAssertEqual(lease.due(for: december.next)?.period.days, 10)
        XCTAssertNil(lease.due(for: december.next.next))
    }

    func testRevisionOnlyChangesTheFollowingMonths() throws {
        let lease = try makeLease()
        try lease.receive(on: day("2026-12-05"), for: december)
        let outlook = RevisionOutlook(terms: try XCTUnwrap(lease.revisionTerms), on: day("2026-12-28"))
        XCTAssertTrue(outlook.isAllowed)
        let revision = try XCTUnwrap(Revision(currentRent: Money(euros: 600), quarter: outlook.newQuarter, zone: .metropole))
        let letter = try lease.revise(revision, dueOn: outlook.dueOn, effectiveOn: day("2027-01-01"), issuedOn: day("2026-12-28"))
        XCTAssertEqual(letter.revisionLetter?.revision.newRent, Money(cents: 60_691))

        let copy = try reloaded()
        XCTAssertEqual(copy.due(for: november)?.rent, Money(euros: 600))
        XCTAssertEqual(copy.due(for: december)?.rent, Money(euros: 600))
        XCTAssertEqual(copy.due(for: december.next)?.rent, Money(cents: 60_691))
        XCTAssertEqual(copy.due(for: december.next)?.charges, Money(euros: 80))
        let after = RevisionOutlook(terms: try XCTUnwrap(copy.revisionTerms), on: day("2026-12-29"))
        XCTAssertEqual(after.obstacles, [.alreadyRevised(until: day("2027-07-20"))])
    }

    func testACancelledRevisionCanBeRedone() throws {
        let lease = try makeLease()
        let revision = try XCTUnwrap(Revision(currentRent: Money(euros: 600), quarter: Quarter(2026, 2)!, zone: .metropole))
        _ = try lease.revise(revision, dueOn: day("2026-07-20"), effectiveOn: day("2027-01-01"), issuedOn: day("2026-12-28"))
        try context.save()
        lease.cancelLastRevision()
        let copy = try reloaded()
        XCTAssertEqual(copy.due(for: december.next)?.rent, Money(euros: 600))
        XCTAssertNil(copy.lastRevision)
        XCTAssertTrue(copy.documents.isEmpty)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RentStep>()), 1)
    }

    /// Annuler le solde efface la quittance, et laisse le premier versement et son reçu.
    func testCancellingAPaymentRemovesItsDocument() throws {
        let lease = try makeLease()
        try lease.receive(Money(euros: 300), on: day("2026-12-05"), for: december)
        _ = try lease.issueDocument(for: december, on: day("2026-12-05"))
        try lease.receive(on: day("2026-12-05"), for: december)
        XCTAssertEqual(try lease.issueDocument(for: december, on: day("2026-12-05")).kind, .quittance)
        XCTAssertEqual(lease.latestDocument(for: december)?.kind, .quittance)
        try context.save()
        lease.cancelLastPayment(for: december)
        let copy = try reloaded()
        XCTAssertEqual(copy.settlement(for: december), .partial(paid: Money(euros: 300), remaining: Money(euros: 380)))
        XCTAssertEqual(copy.latestDocument(for: december)?.kind, .recu)
        XCTAssertEqual(copy.documents.count, 1)
    }

    /// Le loyer était faux : on annule, on corrige, et le mois prend le bon montant.
    func testACancelledMonthTakesTheCorrectedRent() throws {
        let lease = try makeLease()
        try lease.receive(on: day("2026-12-05"), for: december)
        _ = try lease.issueDocument(for: december, on: day("2026-12-05"))
        try context.save()
        lease.cancelLastPayment(for: december)
        lease.setRent(Money(euros: 610), charges: Money(euros: 80), from: december)
        let copy = try reloaded()
        XCTAssertEqual(copy.settlement(for: december), .unpaid)
        XCTAssertEqual(copy.due(for: december)?.total, Money(euros: 690))
        XCTAssertTrue(copy.documents.isEmpty)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MonthRecord>()), 0)
    }

    func testShownMonths() throws {
        let lease = try makeLease()
        XCTAssertEqual(lease.shownMonths(upTo: day("2026-12-28")).map(\.month), [12, 11, 10])
        try lease.receive(on: day("2026-03-05"), for: RentPeriod(year: 2026, month: 3))
        XCTAssertEqual(lease.shownMonths(upTo: day("2026-12-28")).map(\.month), [12, 11, 10, 3])
        lease.end = day("2026-11-10")
        XCTAssertEqual(lease.shownMonths(upTo: day("2026-12-28")).map(\.month), [11, 10, 3])
    }

    func testCorrectingTheRent() throws {
        let lease = try makeLease()
        lease.setRent(Money(euros: 610), charges: Money(euros: 80), from: december)
        XCTAssertEqual(lease.rentSteps.count, 1)
        XCTAssertEqual(lease.due(for: november)?.rent, Money(euros: 610))
        try lease.receive(on: day("2026-11-05"), for: november)
        lease.setRent(Money(euros: 620), charges: Money(euros: 90), from: december)
        XCTAssertEqual(lease.due(for: november)?.rent, Money(euros: 610))
        XCTAssertEqual(lease.due(for: december)?.total, Money(euros: 710))
        lease.setRent(Money(euros: 630), charges: Money(euros: 90), from: december)
        XCTAssertEqual(lease.rentSteps.count, 2)
    }

    func testDueDateInShortMonths() throws {
        let lease = try makeLease()
        lease.dueDay = 31
        XCTAssertEqual(lease.dueDate(for: RentPeriod(year: 2027, month: 2)), day("2027-02-28"))
        XCTAssertEqual(lease.dueDate(for: december), day("2026-12-31"))
    }

    /// Un locataire entré le 20 n'est pas en retard depuis le 5.
    func testNothingIsDueBeforeTheTenantMovesIn() throws {
        let lease = try makeLease(start: "2026-11-20")
        XCTAssertEqual(lease.dueDate(for: november), day("2026-11-20"))
        XCTAssertEqual(lease.dueDate(for: december), day("2026-12-05"))
    }

    func testDeletingAHomeDeletesEverythingAttached() throws {
        let lease = try makeLease()
        try lease.receive(on: day("2026-12-05"), for: december)
        _ = try lease.issueDocument(for: december, on: day("2026-12-28"))
        try context.save()
        context.delete(try XCTUnwrap(lease.home))
        try context.save()
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Lease>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<RentStep>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<MonthRecord>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<PaymentRecord>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<IssuedDocument>()), 0)
        XCTAssertEqual(try context.fetchCount(FetchDescriptor<Landlord>()), 1)
    }
}
#endif
