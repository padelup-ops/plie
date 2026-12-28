import XCTest
@testable import QuittanceEngine

final class DocumentTests: XCTestCase {
    private func paid(_ iso: String, _ amount: Int) -> Payment { Payment(day: day(iso), amount: euros(amount)) }

    // MARK: Quittance ou reçu

    func testSettlement() {
        let due = december()
        XCTAssertEqual(Settlement(due: due, payments: []), .unpaid)
        XCTAssertEqual(Settlement(due: due, payments: [paid("2026-12-05", 300)]), .partial(paid: euros(300), remaining: euros(480)))
        XCTAssertEqual(
            Settlement(due: due, payments: [Payment(day: day("2026-12-05"), amount: Money(cents: 77_999))]),
            .partial(paid: Money(cents: 77_999), remaining: Money(cents: 1)))
        XCTAssertEqual(Settlement(due: due, payments: [paid("2026-12-05", 780)]), .paid(on: day("2026-12-05"), surplus: .zero))
        XCTAssertEqual(
            Settlement(due: due, payments: [paid("2026-12-20", 480), paid("2026-12-05", 300)]),
            .paid(on: day("2026-12-20"), surplus: .zero))
        XCTAssertEqual(Settlement(due: due, payments: [paid("2026-12-05", 800)]), .paid(on: day("2026-12-05"), surplus: euros(20)))
        XCTAssertEqual(Settlement(due: due, payments: [paid("2026-12-05", 0)]), .unpaid)
    }

    func testFullPaymentGivesAQuittance() throws {
        let quittance = try document(payments: [paid("2026-12-05", 780)])
        XCTAssertEqual(quittance.kind, .quittance)
        XCTAssertEqual(quittance.title, "Quittance de loyer")
        XCTAssertEqual(quittance.subtitle, "Du 1er au 31 décembre 2026")
        XCTAssertEqual(
            plain(quittance.statement),
            "Je soussigné(e) Dominique Bernard, bailleur, reconnais avoir reçu de Camille Martin la somme de 780,00 € "
                + "(sept cent quatre-vingts euros), au titre du loyer et des charges de décembre 2026, et en donne quittance, "
                + "sous réserve de tous mes droits.")
        XCTAssertEqual(quittance.rows.map(\.label), ["Loyer hors charges", "Provision pour charges", "Total payé"])
        XCTAssertEqual(quittance.rows.map { plain($0.value) }, ["700,00 €", "80,00 €", "780,00 €"])
        XCTAssertEqual(quittance.paymentDates, "Date du paiement : 5 décembre 2026")
        XCTAssertTrue(quittance.footer.contains("annule tous les reçus"))
        XCTAssertTrue(quittance.footer.contains("trois ans"))
        XCTAssertEqual(quittance.fileName, "Quittance 2026-12 Camille Martin.pdf")
    }

    func testPartialPaymentGivesAReceiptAndNeverAQuittance() throws {
        let receipt = try document(payments: [paid("2026-12-05", 300)])
        XCTAssertEqual(receipt.kind, .recu)
        XCTAssertEqual(receipt.remaining, euros(480))
        XCTAssertTrue(plain(receipt.statement).contains("la somme de 300,00 € (trois cents euros), à titre de paiement partiel"))
        XCTAssertFalse(receipt.statement.contains("quittance"))
        XCTAssertTrue(receipt.footer.contains("ne représente en aucun cas une quittance"))
        XCTAssertEqual(receipt.paymentDates, "Date du paiement : 5 décembre 2026")
        XCTAssertEqual(receipt.rows.map { plain($0.value) }, ["700,00 €", "80,00 €", "780,00 €", "300,00 €", "480,00 €"])
    }

    func testEachPartialPaymentHasItsOwnReceiptThenAQuittance() throws {
        let second = try document(payments: [paid("2026-12-05", 300), paid("2026-12-12", 200)])
        XCTAssertEqual(second.kind, .recu)
        XCTAssertEqual(second.amount, euros(200))
        XCTAssertEqual(second.paidBefore, euros(300))
        XCTAssertEqual(second.remaining, euros(280))
        XCTAssertTrue(second.rows.contains { $0.label == "Déjà versé" })

        let last = try document(payments: [paid("2026-12-05", 300), paid("2026-12-12", 200), paid("2026-12-20", 280)])
        XCTAssertEqual(last.kind, .quittance)
        XCTAssertEqual(last.amount, euros(780))
        XCTAssertEqual(
            plain(last.paymentDates),
            "Dates des paiements : 5 décembre 2026 (300,00 €), 12 décembre 2026 (200,00 €) et 20 décembre 2026 (280,00 €)")
    }

    func testAQuittanceNeverCertifiesMoreThanTheRent() throws {
        let quittance = try document(payments: [paid("2026-12-05", 300), paid("2026-12-12", 600), paid("2026-12-15", 50)])
        XCTAssertEqual(quittance.amount, euros(780))
        XCTAssertEqual(quittance.payments, [paid("2026-12-05", 300), paid("2026-12-12", 480)])
    }

    func testChargesVariants() throws {
        let flat = try document(due: december(kind: .forfait), payments: [paid("2026-12-05", 780)])
        XCTAssertEqual(flat.rows[1].label, "Forfait de charges")
        let none = try document(due: december(charges: 0), payments: [paid("2026-12-05", 700)])
        XCTAssertTrue(none.statement.contains("au titre du loyer de décembre 2026"))
        XCTAssertEqual(plain(none.rows[1].value), "0,00 €")
    }

    // MARK: Aide au logement versée au bailleur

    /// Loyer 600, charges 50, aide 200.
    private let aided = RentDue(
        period: RentPeriod(year: 2026, month: 12), rent: euros(600), charges: euros(50), chargesKind: .provision, housingAid: euros(200))

    func testAidAndTenantCoverTheRent() throws {
        let quittance = try document(due: aided, payments: [paid("2026-12-05", 450)])
        XCTAssertEqual(quittance.kind, .quittance)
        XCTAssertEqual(quittance.remaining, .zero)
        XCTAssertEqual(quittance.rows.map(\.label), [
            "Loyer hors charges", "Provision pour charges", "Total dû", "Aide au logement versée au bailleur", "Reste à charge du locataire",
        ])
        XCTAssertEqual(quittance.rows.map { plain($0.value) }, ["600,00 €", "50,00 €", "650,00 €", "200,00 €", "450,00 €"])
        XCTAssertEqual(
            plain(quittance.statement),
            "Je soussigné(e) Dominique Bernard, bailleur, reconnais avoir reçu la somme de 650,00 € (six cent cinquante euros) au titre "
                + "du loyer et des charges de décembre 2026, dont 450,00 € versés par Camille Martin et 200,00 € d’aide au logement versée "
                + "directement au bailleur, et en donne quittance, sous réserve de tous mes droits.")
    }

    func testAidAndTenantDoNotCoverTheRent() throws {
        let receipt = try document(due: aided, payments: [paid("2026-12-05", 300)])
        XCTAssertEqual(receipt.kind, .recu)
        XCTAssertEqual(receipt.remaining, euros(150))
        XCTAssertEqual(Settlement(due: aided, payments: [paid("2026-12-05", 300)]), .partial(paid: euros(300), remaining: euros(150)))
        XCTAssertEqual(receipt.rows.map(\.label), [
            "Loyer hors charges", "Provision pour charges", "Total dû", "Aide au logement versée au bailleur", "Reste à charge du locataire",
            "Somme versée par le locataire", "Reste dû",
        ])
        XCTAssertEqual(
            receipt.rows.map { plain($0.value) }, ["600,00 €", "50,00 €", "650,00 €", "200,00 €", "450,00 €", "300,00 €", "150,00 €"])
        XCTAssertTrue(plain(receipt.statement).contains("en plus de l’aide au logement de 200,00 € versée directement au bailleur"))
    }

    func testNoAidLineWithoutAid() throws {
        for payment in [780, 300] {
            let document = try document(payments: [paid("2026-12-05", payment)])
            XCTAssertFalse(document.rows.contains { $0.label.contains("Aide") } || document.statement.contains("aide"))
        }
    }

    /// L'aide seule ne donne pas de document : le locataire n'a rien versé. Sauf si elle paie tout.
    func testAidAlone() throws {
        XCTAssertEqual(Settlement(due: aided, payments: []), .unpaid)
        XCTAssertThrowsError(try document(due: aided, payments: []))
        let full = try document(due: aided.with(housingAid: euros(700)), payments: [])
        XCTAssertEqual(full.kind, .quittance)
        XCTAssertEqual(full.paymentDates, "Loyer réglé en totalité par l’aide au logement.")
        XCTAssertTrue(plain(full.statement).contains("dont 650,00 € d’aide au logement"))
    }

    func testAidIsNotProposedForAPartialMonth() {
        func due(_ start: String) -> RentDue {
            RentDue(
                period: RentPeriod(year: 2026, month: 12).limited(from: day(start), to: nil)!, monthlyRent: euros(600),
                monthlyCharges: euros(50), chargesKind: .provision, monthlyHousingAid: euros(200))
        }
        XCTAssertEqual(due("2026-12-01").housingAid, euros(200))
        XCTAssertEqual(due("2026-12-15").housingAid, .zero)
    }

    // MARK: Ce qui empêche d'établir un document

    func testNothingPaid() {
        XCTAssertThrowsError(try document(payments: [])) { XCTAssertEqual($0 as? RentDocument.Problem, .nothingPaid) }
    }

    func testMissingFields() {
        XCTAssertThrowsError(try document(due: december(rent: 0), payments: [paid("2026-12-05", 80)], tenants: [" "], landlord: "")) {
            XCTAssertEqual($0 as? RentDocument.Problem, .missing([.landlord, .tenants, .rent]))
        }
    }

    func testNeverIssuedBeforeThePayment() {
        XCTAssertThrowsError(try document(payments: [paid("2026-12-29", 780)])) {
            XCTAssertEqual($0 as? RentDocument.Problem, .issuedBeforePayment(day("2026-12-29")))
        }
    }

    // MARK: Conservation

    func testDocumentsSurviveStorage() throws {
        let original = try document(payments: [paid("2026-12-05", 300)], tenants: ["Camille Martin", "Alex Durand", "Lou Petit"])
        let copy = try JSONDecoder().decode(RentDocument.self, from: JSONEncoder().encode(original))
        XCTAssertEqual(copy, original)
        XCTAssertTrue(copy.statement.contains("Camille Martin, Alex Durand et Lou Petit"))
    }

    func testFileNameIsAlwaysValid() throws {
        let name = try document(payments: [paid("2026-12-05", 780)], tenants: ["A/B: C"]).fileName
        XCTAssertFalse(name.contains("/") || name.contains(":"))
    }
}
