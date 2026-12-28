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
    /// L'aide au logement que la CAF ou la MSA verse directement au bailleur pour ce mois. Zéro s'il n'y en a pas.
    public let housingAid: Money

    public init(period: RentPeriod, rent: Money, charges: Money, chargesKind: ChargesKind, housingAid: Money = .zero) {
        self.period = period
        self.rent = rent
        self.charges = charges
        self.chargesKind = chargesKind
        self.housingAid = max(housingAid, .zero)
    }

    /// À partir des montants mensuels du bail. Le loyer et les charges sont arrondis chacun de leur côté, puis additionnés :
    /// le total imprimé est toujours la somme des deux lignes. L'aide au logement n'est jamais calculée au prorata : elle n'est
    /// pas due pour un mois d'arrivée ou de départ, donc elle est proposée à zéro ces mois-là.
    public init(period: RentPeriod, monthlyRent: Money, monthlyCharges: Money, chargesKind: ChargesKind, monthlyHousingAid: Money = .zero) {
        self.init(
            period: period, rent: period.prorated(monthlyRent), charges: period.prorated(monthlyCharges), chargesKind: chargesKind,
            housingAid: period.isFullMonth ? monthlyHousingAid : .zero)
    }

    public var total: Money { rent + charges }
    /// Ce que le locataire doit payer lui-même, une fois l'aide déduite.
    public var tenantShare: Money { max(total - housingAid, .zero) }

    public func with(housingAid: Money) -> RentDue {
        RentDue(period: period, rent: rent, charges: charges, chargesKind: chargesKind, housingAid: housingAid)
    }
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
    /// Le locataire n'a rien versé.
    case unpaid
    /// Il reste une somme due : on remet un reçu, jamais une quittance. `paid` est ce que le locataire a versé, sans l'aide.
    case partial(paid: Money, remaining: Money)
    /// L'aide et les versements du locataire couvrent tout. `surplus` est ce que le locataire a versé en trop.
    /// Le jour est nil quand l'aide au logement paie tout à elle seule.
    case paid(on: Day?, surplus: Money)

    public init(due: RentDue, payments: [Payment]) {
        let received = payments.filter { $0.amount > .zero }.sorted { $0.day < $1.day }
        let share = due.tenantShare
        var paid = Money.zero
        var settledOn: Day?
        for payment in received {
            paid = paid + payment.amount
            if paid >= share, share > .zero, settledOn == nil { settledOn = payment.day }
        }
        if paid >= share, due.total > .zero {
            self = .paid(on: settledOn, surplus: paid - share)
        } else if paid > .zero {
            self = .partial(paid: paid, remaining: share - paid)
        } else {
            self = .unpaid
        }
    }
}
