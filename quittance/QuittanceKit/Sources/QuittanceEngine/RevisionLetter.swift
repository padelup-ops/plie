import Foundation

/// La lettre par laquelle le bailleur demande la révision annuelle du loyer.
public struct RevisionLetter: Hashable, Codable, Sendable {
    public let landlord: String
    public let landlordAddress: Address
    public let tenants: [String]
    public let home: Address
    public let leaseStart: Day
    public let revision: Revision
    public let charges: Money
    public let chargesKind: ChargesKind
    /// Le premier jour au nouveau loyer.
    public let effectiveOn: Day
    public let issuedIn: String
    public let issuedOn: Day
    public let signature: Signature?

    public enum Problem: Error, Hashable, Sendable {
        /// La révision ne vaut qu'à partir de la demande, et jamais avant la date prévue au bail.
        case retroactive(earliest: Day)
    }

    public init(
        landlord: String, landlordAddress: Address, tenants: [String], home: Address, leaseStart: Day, revision: Revision,
        charges: Money, chargesKind: ChargesKind, dueOn: Day, effectiveOn: Day, issuedIn: String, issuedOn: Day, signature: Signature?
    ) throws {
        let earliest = max(dueOn, issuedOn)
        guard effectiveOn >= earliest else { throw Problem.retroactive(earliest: earliest) }
        self.landlord = landlord.trimmed
        self.landlordAddress = landlordAddress
        self.tenants = tenants.map(\.trimmed).filter { !$0.isEmpty }
        self.home = home
        self.leaseStart = leaseStart
        self.revision = revision
        self.charges = charges
        self.chargesKind = chargesKind
        self.effectiveOn = effectiveOn
        self.issuedIn = issuedIn.trimmed
        self.issuedOn = issuedOn
        self.signature = signature
    }

    // MARK: Textes

    public var title: String { "Révision annuelle du loyer" }
    public var greeting: String { "Madame, Monsieur," }

    public var introduction: [String] {
        [
            "Vous êtes locataire du logement situé \(home.oneLine), selon un bail ayant pris effet le \(leaseStart.text).",
            "Ce bail prévoit la révision du loyer chaque année. En application de cette clause et de l’article 17-1 de la loi "
                + "n° 89-462 du 6 juillet 1989, je vous demande de prendre en compte la révision suivante, calculée avec l’indice de "
                + "référence des loyers (IRL) publié par l’Insee.",
        ]
    }

    public var rows: [RentDocument.Row] {
        [
            .init(label: "Loyer actuel hors charges", value: revision.currentRent.text, isTotal: false),
            .init(label: "IRL du \(revision.quarter.adding(years: -1).text)", value: revision.oldIndex.text, isTotal: false),
            .init(label: "IRL du \(revision.quarter.text)", value: revision.newIndex.text, isTotal: false),
            .init(label: "Nouveau loyer hors charges", value: revision.newRent.text, isTotal: true),
        ]
    }

    public var formula: String {
        "Calcul : \(revision.currentRent.text) × \(revision.newIndex.text) ÷ \(revision.oldIndex.text) = \(revision.newRent.text)"
    }

    public var conclusion: [String] {
        var amount = "À compter du \(effectiveOn.text), votre loyer mensuel hors charges sera donc de \(revision.newRent.text) "
            + "(\(revision.newRent.inWords))"
        if charges > .zero {
            let kind = chargesKind == .provision ? "la provision pour charges" : "le forfait de charges"
            amount += ". Avec \(kind) de \(charges.text), le total à régler chaque mois sera de \((revision.newRent + charges).text)"
        }
        return [amount + ".", "Je vous prie d’agréer, Madame, Monsieur, l’expression de mes salutations distinguées."]
    }

    public var placeAndDate: String { "Fait à \(issuedIn), le \(issuedOn.text)" }
    public var fileName: String { "Révision du loyer \(effectiveOn.iso).pdf" }
}
