#if canImport(PDFKit)
import Foundation
import QuittanceEngine

/// Des personnes et des adresses inventées.
enum Samples {
    static let december = RentPeriod(year: 2026, month: 12)
    static let home = Address(street: "12 rue des Lilas\n2e étage, porte gauche", postalCode: "69007", city: "Lyon")

    static let quittance = make(payments: [(5, 780)])
    static let receipt = make(payments: [(5, 300), (12, 200)])
    static let moveIn = make(
        due: RentDue(
            period: december.limited(from: Day(2026, 12, 15)!, to: nil)!, monthlyRent: Money(euros: 700), monthlyCharges: Money(euros: 80),
            chargesKind: .forfait),
        payments: [(15, 500)])
    private static let aided = RentDue(
        period: december, rent: Money(euros: 600), charges: Money(euros: 50), chargesKind: .provision, housingAid: Money(euros: 200))
    static let aidQuittance = make(due: aided, payments: [(5, 450)])
    static let aidReceipt = make(due: aided, payments: [(5, 300)])
    static let crowded = make(
        landlord: "Société civile immobilière familiale des Trois Tilleuls de la Croix-Rousse",
        tenants: [
            "Marie-Christine Vandenbroucke-Delacroix", "Jean-Baptiste de La Rochefoucauld-Montbel", "Anne-Sophie Lefebvre-Desrousseaux",
            "Maximilien Charpentier-Villeneuve", "Alexandrine Saint-Germain-Beauregard",
        ],
        payments: [(2, 100), (5, 200), (9, 150), (14, 130), (20, 200)])

    static let letter = try! RevisionLetter(
        landlord: "Dominique Bernard", landlordAddress: Address(street: "4 place des Tilleuls", postalCode: "69003", city: "Lyon"),
        tenants: ["Camille Martin", "Alex Durand"], home: home, leaseStart: Day(2025, 7, 20)!,
        revision: Revision(currentRent: Money(euros: 600), quarter: Quarter(2026, 2)!, zone: .metropole)!, charges: Money(euros: 80),
        chargesKind: .provision, dueOn: Day(2026, 7, 20)!, effectiveOn: Day(2027, 1, 1)!, issuedIn: "Lyon", issuedOn: Day(2026, 12, 28)!,
        signature: signature)

    static func make(
        landlord: String = "Dominique Bernard", tenants: [String] = ["Camille Martin", "Alex Durand"], due: RentDue? = nil,
        payments: [(day: Int, euros: Int)], signature: Signature? = Samples.signature
    ) -> RentDocument {
        try! RentDocument(
            landlord: landlord, landlordAddress: Address(street: "4 place des Tilleuls", postalCode: "69003", city: "Lyon"),
            tenants: tenants, home: home,
            due: due ?? RentDue(period: december, rent: Money(euros: 700), charges: Money(euros: 80), chargesKind: .provision),
            payments: payments.map { Payment(day: Day(2026, 12, $0.day)!, amount: Money(euros: $0.euros)) },
            issuedIn: "Lyon", issuedOn: Day(2026, 12, 28)!, signature: signature)
    }

    /// Un paraphe inventé : une boucle, une vague, puis un trait dessous.
    static let signature: Signature = {
        let loop = (0...40).map { i -> Signature.Point in
            let t = Double(i) / 40 * 2 * .pi
            return .init(x: 40 + 26 * sin(t) + Double(i) * 0.6, y: 45 - 34 * cos(t))
        }
        let wave = (0...60).map { i -> Signature.Point in
            let t = Double(i) / 60
            return .init(x: 64 + 130 * t, y: 45 + (1 - t) * 20 * sin(t * 8 * .pi))
        }
        let line = (0...20).map { i -> Signature.Point in
            let t = Double(i) / 20
            return .init(x: 30 + 175 * t, y: 86 - 12 * t + 4 * sin(t * .pi))
        }
        return Signature(strokes: [loop, wave, line])
    }()
}
#endif
