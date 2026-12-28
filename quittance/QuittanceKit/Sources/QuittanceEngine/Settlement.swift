import Foundation

/// Provision (régularisée chaque année) ou forfait (fixe, sans régularisation).
public enum ChargesKind: String, Codable, CaseIterable, Sendable {
    case provision, forfait

    /// Le nom de la ligne sur le document.
    public var label: String {
        switch self {
        case .provision: return "Provision pour charges"
        case .forfait: return "Forfait de charges"
        }
    }
}

/// Ce que le locataire doit pour une période : le loyer et les charges, toujours séparés (article 21 de la loi du 6 juillet 1989).
public struct RentDue: Hashable, Codable, Sendable {
    public let period: RentPeriod
    public let rent: Money
    public let charges: Money
    public let chargesKind: ChargesKind

    public init(period: RentPeriod, rent: Money, charges: Money, chargesKind: ChargesKind) {
        self.period = period
        self.rent = rent
        self.charges = charges
        self.chargesKind = chargesKind
    }

    /// À partir des montants mensuels du bail. Le loyer et les charges sont arrondis chacun de leur côté, puis additionnés :
    /// le total imprimé est toujours la somme des deux lignes.
    public init(period: RentPeriod, monthlyRent: Money, monthlyCharges: Money, chargesKind: ChargesKind) {
        self.init(period: period, rent: period.prorated(monthlyRent), charges: period.prorated(monthlyCharges), chargesKind: chargesKind)
    }

    public var total: Money { rent + charges }
}

/// Une somme reçue du locataire.
public struct Payment: Hashable, Codable, Sendable {
    public let day: Day
    public let amount: Money

    public init(day: Day, amount: Money) {
        self.day = day
        self.amount = amount
    }
}

/// Où en est un mois : c'est ce qui décide entre quittance et reçu.
public enum Settlement: Hashable, Sendable {
    case unpaid
    /// Il reste une somme due : on remet un reçu, jamais une quittance.
    case partial(paid: Money, remaining: Money)
    /// Tout est payé depuis ce jour-là. `surplus` est ce que le locataire a versé en trop.
    case paid(on: Day, surplus: Money)

    public init(due: RentDue, payments: [Payment]) {
        let received = payments.filter { $0.amount > .zero }.sorted { $0.day < $1.day }
        var paid = Money.zero
        var settledOn: Day?
        for payment in received {
            paid = paid + payment.amount
            if paid >= due.total, settledOn == nil { settledOn = payment.day }
        }
        if let settledOn {
            self = .paid(on: settledOn, surplus: paid - due.total)
        } else if paid > .zero {
            self = .partial(paid: paid, remaining: due.total - paid)
        } else {
            self = .unpaid
        }
    }
}
