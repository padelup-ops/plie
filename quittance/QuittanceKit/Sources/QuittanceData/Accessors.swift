#if canImport(SwiftData)
import Foundation
import QuittanceEngine

// Les vrais types du moteur, par-dessus les types simples qui sont enregistrés.

/// Relit un jour écrit par l'app elle-même : il est toujours valable.
private func stored(_ iso: String) -> Day {
    guard let day = Day(iso: iso) else { preconditionFailure("jour enregistré illisible : \(iso)") }
    return day
}

extension Landlord {
    public var address: Address {
        get { Address(street: street, postalCode: postalCode, city: city) }
        set { (street, postalCode, city) = (newValue.street, newValue.postalCode, newValue.city) }
    }

    public var signature: Signature? {
        get { signatureData.flatMap { try? JSONDecoder().decode(Signature.self, from: $0) } }
        set { signatureData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }
}

extension Home {
    public var address: Address {
        get { Address(street: street, postalCode: postalCode, city: city) }
        set { (street, postalCode, city) = (newValue.street, newValue.postalCode, newValue.city) }
    }

    public var energyClass: EnergyClass? {
        get { energyClassCode.flatMap(EnergyClass.init) }
        set { energyClassCode = newValue?.rawValue }
    }

    public var zone: Zone { Zone(postalCode: postalCode) }
}

extension Lease {
    public var start: Day {
        get { stored(startISO) }
        set { startISO = newValue.iso }
    }

    public var end: Day? {
        get { endISO.map(stored) }
        set { endISO = newValue?.iso }
    }

    /// Le nom d'un mois de ce bail dans le compteur de quittances gratuites.
    public func quotaKey(for month: RentPeriod) -> String { "\(key)/\(month.fullMonth.first.iso)" }

    public var trackedFrom: Day {
        get { stored(trackedFromISO) }
        set { trackedFromISO = newValue.iso }
    }

    public var chargesKind: ChargesKind {
        get { ChargesKind(rawValue: chargesKindCode) ?? .provision }
        set { chargesKindCode = newValue.rawValue }
    }

    public var housingAid: Money {
        get { Money(cents: housingAidCents) }
        set { housingAidCents = newValue.cents }
    }

    public var revisionAnchor: Day {
        get { revisionAnchorISO.map(stored) ?? start }
        set { revisionAnchorISO = newValue.iso }
    }

    public var referenceQuarter: Quarter? {
        get {
            guard let referenceYear, let referenceQuarterNumber else { return nil }
            return Quarter(referenceYear, referenceQuarterNumber)
        }
        set { (referenceYear, referenceQuarterNumber) = (newValue?.year, newValue?.number) }
    }

    public var lastRevision: Day? { lastRevisionISO.map(stored) }
}

extension RentStep {
    public var from: Day { stored(fromISO) }
    public var rent: Money { Money(cents: rentCents) }
    public var charges: Money { Money(cents: chargesCents) }
}

extension MonthRecord {
    public var period: RentPeriod {
        let first = stored(firstISO)
        return RentPeriod(containing: first).limited(from: first, to: stored(lastISO))!
    }

    public var due: RentDue {
        RentDue(
            period: period, rent: Money(cents: rentCents), charges: Money(cents: chargesCents),
            chargesKind: ChargesKind(rawValue: chargesKindCode) ?? .provision, housingAid: Money(cents: housingAidCents))
    }

    /// Dans l'ordre des jours, puis de la saisie. SwiftData, lui, ne garde aucun ordre.
    var orderedPayments: [PaymentRecord] {
        payments.sorted { ($0.dayISO, $0.recordedAt) < ($1.dayISO, $1.recordedAt) }
    }

    public var settlement: Settlement { Settlement(due: due, payments: orderedPayments.map(\.payment)) }
}

extension PaymentRecord {
    public var payment: Payment { Payment(day: stored(dayISO), amount: Money(cents: amountCents)) }
}

extension IssuedDocument {
    public var kind: Kind { Kind(rawValue: kindCode) ?? .quittance }
    public var issuedOn: Day { stored(issuedISO) }
    public var month: RentPeriod? { monthISO.map { RentPeriod(containing: stored($0)) } }

    /// Nil pour une lettre de révision.
    public var rentDocument: RentDocument? { try? JSONDecoder().decode(RentDocument.self, from: content) }
    /// Nil pour une quittance ou un reçu.
    public var revisionLetter: RevisionLetter? { try? JSONDecoder().decode(RevisionLetter.self, from: content) }
}
#endif
