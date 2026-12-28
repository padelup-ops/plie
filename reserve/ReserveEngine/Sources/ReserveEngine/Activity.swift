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
    public var isLiberal: Bool { self == .liberalBNC || self == .liberalCipav }
}

/// Le rythme de déclaration à l'URSSAF.
public enum Frequency: String, CaseIterable, Codable, Sendable {
    case monthly, quarterly
}

/// « Paies-tu déjà la taxe de chambre consulaire ? »
public enum ConsularTaxAnswer: String, CaseIterable, Codable, Sendable {
    /// `unknown` compte la taxe, par prudence : mieux vaut mettre quelques euros de trop de côté.
    case yes, no, unknown
}

/// Le département de l'artisan : la taxe de chambre de métiers est plus élevée en Alsace et en Moselle.
public enum CraftRegion: String, CaseIterable, Codable, CodingKeyRepresentable, Sendable {
    case france, alsace, moselle
}

/// Ce que l'utilisateur répond à l'accueil, et peut changer dans les réglages.
public struct Profile: Hashable, Codable, Sendable {
    /// L'activité principale. En mode mixte, chaque encaissement porte la sienne.
    public var activity: Activity
    /// La date de création de l'activité. Nil pour « avant 2026 » (avant le premier barème connu) : plus rien n'en dépend.
    public var creation: Day?
    public var hasAcre: Bool
    /// L'option pour le versement libératoire de l'impôt sur le revenu.
    public var paysIncomeTaxAtSource: Bool
    public var frequency: Frequency
    public var consularTax: ConsularTaxAnswer
    public var craftRegion: CraftRegion
    /// Artisan inscrit à la fois à la chambre de métiers et à la chambre de commerce.
    public var craftAlsoInCCI: Bool

    public init(activity: Activity, creation: Day? = nil, hasAcre: Bool = false, paysIncomeTaxAtSource: Bool = false,
                frequency: Frequency = .monthly, consularTax: ConsularTaxAnswer = .unknown,
                craftRegion: CraftRegion = .france, craftAlsoInCCI: Bool = false) {
        self.activity = activity
        self.creation = creation
        self.hasAcre = hasAcre
        self.paysIncomeTaxAtSource = paysIncomeTaxAtSource
        self.frequency = frequency
        self.consularTax = consularTax
        self.craftRegion = craftRegion
        self.craftAlsoInCCI = craftAlsoInCCI
    }
}
