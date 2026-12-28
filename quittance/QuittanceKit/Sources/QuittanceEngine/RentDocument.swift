import Foundation

/// Une quittance ou un reçu, figé au moment où il est établi : changer le bail ensuite ne change pas les anciens documents.
public struct RentDocument: Hashable, Codable, Sendable {
    public enum Kind: String, Codable, Sendable {
        case quittance
        /// Paiement partiel.
        case recu
    }

    public let kind: Kind
    public let landlord: String
    public let landlordAddress: Address
    public let tenants: [String]
    public let home: Address
    public let due: RentDue
    /// Les versements du locataire. Quittance : ceux qui ont soldé le mois. Reçu : le seul versement concerné.
    public let payments: [Payment]
    /// Reçu seulement : ce qui avait été versé avant.
    public let paidBefore: Money
    public let issuedIn: String
    public let issuedOn: Day
    public private(set) var signature: Signature?

    /// Le même document sans signature : l'app le montre un instant avant que la signature se trace.
    public var unsigned: RentDocument {
        var copy = self
        copy.signature = nil
        return copy
    }

    public enum Field: Hashable, Sendable { case landlord, landlordAddress, tenants, home, rent, issuedIn }

    public enum Problem: Error, Hashable, Sendable {
        /// Rien n'a été reçu : ni quittance ni reçu.
        case nothingPaid
        /// Il manque une information que le document doit porter.
        case missing([Field])
        /// Un document ne peut pas être daté d'avant le paiement qu'il atteste.
        case issuedBeforePayment(Day)
    }

    /// Établit le bon document pour ce mois : une quittance si tout est payé, un reçu pour le dernier versement sinon.
    public init(
        landlord: String, landlordAddress: Address, tenants: [String], home: Address, due: RentDue, payments: [Payment],
        issuedIn: String, issuedOn: Day, signature: Signature?
    ) throws {
        let tenants = tenants.map(\.trimmed).filter { !$0.isEmpty }
        var missing: [Field] = []
        if landlord.trimmed.isEmpty { missing.append(.landlord) }
        if !landlordAddress.isComplete { missing.append(.landlordAddress) }
        if tenants.isEmpty { missing.append(.tenants) }
        if !home.isComplete { missing.append(.home) }
        if due.rent <= .zero || due.charges < .zero { missing.append(.rent) }
        if issuedIn.trimmed.isEmpty { missing.append(.issuedIn) }
        guard missing.isEmpty else { throw Problem.missing(missing) }

        let received = payments.filter { $0.amount > .zero }.sorted { $0.day < $1.day }
        switch Settlement(due: due, payments: received) {
        case .unpaid:
            throw Problem.nothingPaid
        case .partial(let paid, _):
            kind = .recu
            self.payments = [received.last!]
            paidBefore = paid - received.last!.amount
        case .paid:
            kind = .quittance
            self.payments = RentDocument.settling(received, total: due.tenantShare)
            paidBefore = .zero
        }
        if let lastPayment = self.payments.last?.day, issuedOn < lastPayment { throw Problem.issuedBeforePayment(lastPayment) }

        self.landlord = landlord.trimmed
        self.landlordAddress = landlordAddress
        self.tenants = tenants
        self.home = home
        self.due = due
        self.issuedIn = issuedIn.trimmed
        self.issuedOn = issuedOn
        self.signature = signature
    }

    /// Les versements jusqu'au total dû. Un trop-perçu n'est pas du loyer de ce mois : la quittance ne l'atteste pas.
    private static func settling(_ payments: [Payment], total: Money) -> [Payment] {
        var left = total
        var result: [Payment] = []
        for payment in payments where left > .zero {
            let amount = min(payment.amount, left)
            result.append(Payment(day: payment.day, amount: amount))
            left = left - amount
        }
        return result
    }

    /// La somme versée par le locataire que le document atteste avoir reçue, sans l'aide au logement.
    public var amount: Money { payments.map(\.amount).reduce(.zero, +) }

    public var remaining: Money { due.tenantShare - paidBefore - amount }
}
