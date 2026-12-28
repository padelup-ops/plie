import XCTest
@testable import QuittanceEngine

func day(_ iso: String) -> Day { Day(iso: iso)! }
func euros(_ value: Int) -> Money { Money(euros: value) }

/// Les espaces fines et insécables des montants, remplacées par des espaces ordinaires pour comparer.
func plain(_ text: String) -> String {
    text.replacingOccurrences(of: "\u{202F}", with: " ").replacingOccurrences(of: "\u{00A0}", with: " ")
}

func december(rent: Int = 700, charges: Int = 80, kind: ChargesKind = .provision) -> RentDue {
    RentDue(period: RentPeriod(year: 2026, month: 12), rent: euros(rent), charges: euros(charges), chargesKind: kind)
}

func document(
    due: RentDue = december(), payments: [Payment], tenants: [String] = ["Camille Martin"], landlord: String = "Dominique Bernard",
    issuedOn: Day = day("2026-12-28")
) throws -> RentDocument {
    try RentDocument(
        landlord: landlord, landlordAddress: Address(street: "4 place des Tilleuls", postalCode: "69003", city: "Lyon"),
        tenants: tenants, home: Address(street: "12 rue des Lilas\n2e étage", postalCode: "69007", city: "Lyon"),
        due: due, payments: payments, issuedIn: "Lyon", issuedOn: issuedOn, signature: nil
    )
}
