import Foundation

/// Les textes imprimés, d'après le modèle de quittance de l'ANIL et le modèle de reçu partiel des ADIL.
extension RentDocument {
    public struct Row: Hashable, Sendable {
        public let label: String
        public let value: String
        /// Une ligne de total, imprimée en gras.
        public let isTotal: Bool
    }

    public var title: String {
        switch kind {
        case .quittance: return "Quittance de loyer"
        case .recu: return "Reçu de paiement partiel"
        }
    }

    /// « Du 1er au 31 décembre 2026 »
    public var subtitle: String { due.period.rangeText.prefix(1).uppercased() + due.period.rangeText.dropFirst() }

    private var hasAid: Bool { due.housingAid > .zero }

    public var statement: String {
        let start = "Je soussigné(e) \(landlord), bailleur, reconnais avoir reçu "
        let end = "sous réserve de tous mes droits."
        let subject = (due.charges > .zero ? "du loyer et des charges " : "du loyer ") + due.period.complement
        switch kind {
        case .quittance where hasAid:
            // La somme reçue est le total ; la phrase dit qui en a payé quoi.
            let share = amount > .zero ? "\(amount.text) versés par \(tenants.frenchList) et " : ""
            return start + "la somme de \(due.total.text) (\(due.total.inWords)) au titre \(subject), dont \(share)"
                + "\(min(due.housingAid, due.total).text) d’aide au logement versée directement au bailleur, et en donne quittance, \(end)"
        case .quittance:
            return start + "de \(tenants.frenchList) la somme de \(amount.text) (\(amount.inWords)), au titre \(subject), "
                + "et en donne quittance, \(end)"
        case .recu:
            let aid = hasAid ? "en plus de l’aide au logement de \(due.housingAid.text) versée directement au bailleur, " : ""
            return start + "de \(tenants.frenchList) la somme de \(amount.text) (\(amount.inWords)), à titre de paiement partiel "
                + "\(subject), \(aid)\(end)"
        }
    }

    public var rows: [Row] {
        var rows = [
            Row(label: "Loyer hors charges", value: due.rent.text, isTotal: false),
            Row(label: due.chargesKind.label, value: due.charges.text, isTotal: false),
        ]
        if kind == .quittance, !hasAid { return rows + [Row(label: "Total payé", value: due.total.text, isTotal: true)] }

        rows.append(Row(label: hasAid ? "Total dû" : "Total dû pour la période", value: due.total.text, isTotal: false))
        if hasAid {
            rows.append(Row(label: "Aide au logement versée au bailleur", value: due.housingAid.text, isTotal: false))
            rows.append(Row(label: "Reste à charge du locataire", value: due.tenantShare.text, isTotal: kind == .quittance))
        }
        if kind == .recu {
            let payer = hasAid ? " par le locataire" : ""
            if paidBefore > .zero { rows.append(Row(label: "Déjà versé\(payer)", value: paidBefore.text, isTotal: false)) }
            rows.append(Row(label: "Somme versée\(payer)", value: amount.text, isTotal: true))
            rows.append(Row(label: "Reste dû", value: remaining.text, isTotal: true))
        }
        return rows
    }

    /// « Date du paiement : 5 décembre 2026 », ou le détail quand le mois a été payé en plusieurs fois.
    public var paymentDates: String {
        guard let first = payments.first else { return "Loyer réglé en totalité par l’aide au logement." }
        let whose = hasAid ? " du locataire" : ""
        guard payments.count > 1 else { return "Date du paiement\(whose) : \(first.day.text)" }
        return "Dates des paiements\(whose) : " + payments.map { "\($0.day.text) (\($0.amount.text))" }.frenchList
    }

    public var placeAndDate: String { "Fait à \(issuedIn), le \(issuedOn.text)" }

    public var footer: String {
        switch kind {
        case .quittance:
            return "Cette quittance annule tous les reçus qui auraient pu être établis précédemment en cas de paiement partiel "
                + "du montant du présent terme. Elle est à conserver pendant trois ans par le locataire "
                + "(loi n° 89-462 du 6 juillet 1989 : art. 7-1)."
        case .recu:
            return "Ce reçu ne représente en aucun cas une quittance de loyer. Une quittance sera remise au locataire qui en fait "
                + "la demande une fois la totalité du loyer et des charges payée (loi n° 89-462 du 6 juillet 1989 : art. 21)."
        }
    }

    /// Le nom du fichier partagé : « Quittance 2026-12 Camille Martin.pdf ».
    public var fileName: String {
        let name = tenants[0].components(separatedBy: CharacterSet(charactersIn: "/\\:?%*|\"<>").union(.controlCharacters)).joined(separator: " ")
        let month = String(format: "%04d-%02d", due.period.year, due.period.month)
        return "\(kind == .quittance ? "Quittance" : "Reçu") \(month) \(name).pdf"
    }
}
