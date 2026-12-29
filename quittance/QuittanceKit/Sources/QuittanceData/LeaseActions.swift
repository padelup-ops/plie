#if canImport(SwiftData)
import Foundation
import QuittanceEngine

/// Les gestes de l'app : noter un loyer reçu, établir le document, réviser le loyer.
extension Lease {
    public enum Problem: Error, Hashable {
        /// Le logement n'est pas loué ce mois-là.
        case notRented
        /// Le bail n'est rattaché à aucun logement ou à aucun bailleur.
        case incomplete
    }

    /// Le loyer en vigueur un jour donné.
    public func rentStep(on day: Day) -> RentStep? {
        let steps = rentSteps.sorted { ($0.fromISO, $0.addedAt) < ($1.fromISO, $1.addedAt) }
        return steps.last { $0.from <= day } ?? steps.first
    }

    /// Ce qui est dû pour un mois, au prorata si le bail commence ou finit en cours de mois. Nil si le logement n'est pas loué.
    public func due(for month: RentPeriod) -> RentDue? {
        if let record = record(for: month) { return record.due }
        guard let period = month.fullMonth.limited(from: start, to: end), let step = rentStep(on: period.first) else { return nil }
        return RentDue(
            period: period, monthlyRent: step.rent, monthlyCharges: step.charges, chargesKind: chargesKind, monthlyHousingAid: housingAid)
    }

    public func record(for month: RentPeriod) -> MonthRecord? {
        let first = month.fullMonth.first, last = month.fullMonth.last
        return months.first { (first...last).contains($0.period.first) }
    }

    public func settlement(for month: RentPeriod) -> Settlement { record(for: month)?.settlement ?? .unpaid }

    /// Le jour où le loyer du mois est attendu. Le 31 devient le dernier jour des mois plus courts, et rien n'est attendu avant
    /// l'entrée du locataire.
    public func dueDate(for month: RentPeriod) -> Day {
        let day = Day(month.year, month.month, min(max(dueDay, 1), month.daysInMonth))!
        return max(day, due(for: month)?.period.first ?? day)
    }

    /// « Loyer reçu ? » : sans montant, note tout ce que le locataire doit encore, l'aide au logement étant reçue de son côté.
    /// Ne fait rien si le mois est déjà soldé.
    public func receive(_ amount: Money? = nil, on day: Day, for month: RentPeriod) throws {
        let record = try openRecord(for: month)
        let left: Money
        switch record.settlement {
        case .unpaid: left = record.due.tenantShare
        case .partial(_, let remaining): left = remaining
        case .paid: left = .zero
        }
        let received = amount ?? left
        guard received > .zero else { return }
        record.payments.append(PaymentRecord(day: day, amount: received))
    }

    /// L'aide au logement de ce mois seulement, quand elle diffère du montant habituel.
    public func setHousingAid(_ amount: Money, for month: RentPeriod) throws {
        try openRecord(for: month).housingAidCents = max(amount, .zero).cents
    }

    /// Les mois à montrer, du plus récent au plus ancien : ceux suivis dans l'app, et ceux où quelque chose a été noté.
    public func shownMonths(upTo day: Day) -> [RentPeriod] {
        var shown = Set(months.map { $0.period.fullMonth })
        let last = RentPeriod(containing: min(day, end ?? day))
        var month = RentPeriod(containing: max(trackedFrom, start))
        while month <= last {
            shown.insert(month)
            month = month.next
        }
        return shown.sorted(by: >)
    }

    /// Le dernier document établi pour un mois.
    public func latestDocument(for month: RentPeriod) -> IssuedDocument? {
        documents.filter { $0.month == month.fullMonth }.max { $0.createdAt < $1.createdAt }
    }

    /// Efface le dernier versement noté, avec les documents établis depuis : ils attesteraient une somme jamais reçue.
    /// Sans autre versement, le mois redevient comme neuf : il reprend le loyer et l'aide du bail.
    public func cancelLastPayment(for month: RentPeriod) {
        guard let record = record(for: month) else { return }
        let last = record.payments.max { $0.recordedAt < $1.recordedAt }
        for document in documents where document.month == month.fullMonth && document.createdAt >= last?.recordedAt ?? .distantPast {
            remove(document)
        }
        record.payments.removeAll { $0 === last }
        if let last { modelContext?.delete(last) }
        if record.payments.isEmpty {
            months.removeAll { $0 === record }
            modelContext?.delete(record)
        }
    }

    private func remove(_ document: IssuedDocument) {
        documents.removeAll { $0 === document }
        modelContext?.delete(document)
    }

    /// Le loyer et les charges à partir d'un mois, quand on corrige le bail. Les mois déjà commencés ne changent pas.
    public func setRent(_ rent: Money, charges: Money, from month: RentPeriod) {
        let day = max(month.fullMonth.first, start)
        if let step = rentStep(on: day), step.from >= day || rentSteps.count == 1 && months.isEmpty {
            (step.rentCents, step.chargesCents) = (rent.cents, charges.cents)
        } else if let step = rentStep(on: day), step.rent != rent || step.charges != charges {
            rentSteps.append(RentStep(from: day, rent: rent, charges: charges))
        }
    }

    private func openRecord(for month: RentPeriod) throws -> MonthRecord {
        if let existing = record(for: month) { return existing }
        guard let due = due(for: month) else { throw Problem.notRented }
        let record = MonthRecord(due: due)
        months.append(record)
        return record
    }

    /// Établit la quittance ou le reçu du mois. Redemandé sans que rien n'ait changé, rend le document déjà établi.
    public func issueDocument(for month: RentPeriod, on day: Day) throws -> IssuedDocument {
        guard let home, let landlord = home.landlord else { throw Problem.incomplete }
        guard let due = due(for: month) else { throw Problem.notRented }
        func make(on day: Day) throws -> RentDocument {
            try RentDocument(
                landlord: landlord.name, landlordAddress: landlord.address, tenants: tenants, home: home.address, due: due,
                payments: record(for: month)?.orderedPayments.map(\.payment) ?? [], issuedIn: landlord.address.city, issuedOn: day,
                signature: landlord.signature)
        }
        let previous = documents.filter { $0.month == month.fullMonth }
        if let same = previous.first(where: { existing in
            guard let content = existing.rentDocument, let again = try? make(on: content.issuedOn) else { return false }
            return again == content
        }) { return same }

        let content = try make(on: day)
        let document = IssuedDocument(
            kind: content.kind == .quittance ? .quittance : .recu, issuedOn: day, month: month, content: try JSONEncoder().encode(content))
        documents.append(document)
        return document
    }

    // MARK: Révision

    /// Nil si le trimestre de référence du bail n'est pas renseigné.
    public var revisionTerms: RevisionTerms? {
        guard let home, let referenceQuarter else { return nil }
        return RevisionTerms(
            hasClause: hasRevisionClause, anchor: revisionAnchor, referenceQuarter: referenceQuarter, lastRevision: lastRevision,
            zone: home.zone, energyClass: home.energyClass, leaseStart: start, leaseYears: years)
    }

    /// Établit la lettre de révision, et applique le nouveau loyer à partir de sa date d'effet.
    public func revise(_ revision: Revision, dueOn: Day, effectiveOn: Day, issuedOn: Day) throws -> IssuedDocument {
        guard let home, let landlord = home.landlord, let step = rentStep(on: effectiveOn) else { throw Problem.incomplete }
        let letter = try RevisionLetter(
            landlord: landlord.name, landlordAddress: landlord.address, tenants: tenants, home: home.address, leaseStart: start,
            revision: revision, charges: step.charges, chargesKind: chargesKind, dueOn: dueOn, effectiveOn: effectiveOn,
            issuedIn: landlord.address.city, issuedOn: issuedOn, signature: landlord.signature)
        let document = IssuedDocument(kind: .revision, issuedOn: issuedOn, month: nil, content: try JSONEncoder().encode(letter))
        rentSteps.append(RentStep(from: effectiveOn, rent: revision.newRent, charges: step.charges))
        lastRevisionISO = effectiveOn.iso
        documents.append(document)
        return document
    }

    /// Annule la dernière révision : la lettre et le nouveau loyer disparaissent, et la révision redevient possible.
    public func cancelLastRevision() {
        let letters = documents.filter { $0.kind == .revision }.sorted { $0.createdAt < $1.createdAt }
        guard let last = letters.last, let letter = last.revisionLetter else { return }
        for step in rentSteps where step.from == letter.effectiveOn && step.rent == letter.revision.newRent {
            rentSteps.removeAll { $0 === step }
            modelContext?.delete(step)
        }
        lastRevisionISO = letters.dropLast().last?.revisionLetter?.effectiveOn.iso
        remove(last)
    }
}
#endif
