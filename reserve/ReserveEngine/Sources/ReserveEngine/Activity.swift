/// Les types d'activité proposés à l'accueil. La valeur brute sert de clé dans `baremes.json` et dans les données
/// enregistrées : ne pas la renommer.
public enum Activity: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable {
    case vente          // vente de marchandises, hébergement
    case servicesBIC    // prestations de services commerciales
    case artisan        // prestations de services artisanales
    case liberalBNC     // libéral non réglementé
    case liberalCipav   // libéral relevant de la Cipav

    /// Les seuils (plafond micro, franchise de TVA) ne distinguent que la vente et tout le reste.
    public var isSale: Bool { self == .vente }
}

/// Le rythme de déclaration à l'URSSAF.
public enum Frequency: String, CaseIterable, Codable, Sendable {
    case monthly, quarterly
}

/// Ce que l'utilisateur répond à l'accueil, et peut changer dans les réglages.
public struct Profile: Hashable, Codable, Sendable {
    public var activity: Activity
    /// La date de création de l'activité si l'utilisateur a l'ACRE, nil sinon.
    public var acreSince: Day?
    /// L'option pour le versement libératoire de l'impôt sur le revenu.
    public var paysIncomeTaxAtSource: Bool
    public var frequency: Frequency

    public init(activity: Activity, acreSince: Day? = nil, paysIncomeTaxAtSource: Bool = false, frequency: Frequency = .monthly) {
        self.activity = activity
        self.acreSince = acreSince
        self.paysIncomeTaxAtSource = paysIncomeTaxAtSource
        self.frequency = frequency
    }
}
