/// Un encaissement, réduit à ce dont le calcul a besoin.
public struct Receipt: Hashable, Sendable {
    public var amount: Money
    public var day: Day
    public var activity: Activity

    public init(amount: Money, day: Day, activity: Activity) {
        self.amount = amount
        self.day = day
        self.activity = activity
    }
}

/// Le partage d'un encaissement, ou d'un total : ce qui part, ce qui reste.
public struct Split: Hashable, Sendable {
    public var amount: Money
    /// Cotisations sociales.
    public var contributions: Money
    /// Contribution à la formation professionnelle (CFP).
    public var training: Money
    /// Taxe pour frais de chambre consulaire (CCI ou CMA).
    public var consularTax: Money
    /// Versement libératoire de l'impôt. Zéro sans l'option : l'impôt sur le revenu n'est alors PAS compté.
    public var incomeTax: Money

    /// « À mettre de côté ».
    public var setAside: Money { contributions + training + consularTax + incomeTax }
    /// « Vraiment à toi ».
    public var yours: Money { amount - setAside }

    public static let zero = Split(amount: .zero, contributions: .zero, training: .zero, consularTax: .zero, incomeTax: .zero)

    public static func + (a: Split, b: Split) -> Split {
        Split(amount: a.amount + b.amount, contributions: a.contributions + b.contributions,
              training: a.training + b.training, consularTax: a.consularTax + b.consularTax,
              incomeTax: a.incomeTax + b.incomeTax)
    }
}

/// Le calcul de Réserve. Aucune interface, aucun stockage, aucune horloge : tout arrive en paramètre.
public struct Engine: Sendable {
    public let rates: RateBook
    public var profile: Profile

    public init(profile: Profile, rates: RateBook = .bundled) {
        self.profile = profile
        self.rates = rates
    }

    // MARK: Partage

    /// Le taux de cotisations un jour donné, ACRE comprise si elle court encore ce jour-là.
    public func contributionRate(for activity: Activity, on day: Day) -> Rate {
        let table = rates.table(on: day)
        guard let creation = profile.creation, isAcreActive(on: day) else { return table.contributions[activity]! }
        let reduced = creation < table.acre.reformDay ? table.acre.ratesBefore : table.acre.ratesSince
        return reduced[activity]!
    }

    /// Le dernier jour de l'ACRE. Nil si l'utilisateur ne l'a pas, ou si sa date de création n'est pas connue.
    public var acreLastDay: Day? {
        guard profile.hasAcre, let creation = profile.creation else { return nil }
        return rates.table(on: creation).acre.lastDay(createdOn: creation)
    }

    public func isAcreActive(on day: Day) -> Bool {
        guard let first = profile.creation, let last = acreLastDay else { return false }
        return first <= day && day <= last
    }

    /// Le taux de CFP. Un artisan cotise au taux des artisans sur tout ce qu'il encaisse, même quand il vend.
    public func trainingRate(for activity: Activity, on day: Day) -> Rate {
        let craftSale = profile.activity == .artisan && activity == .vente
        return rates.table(on: day).training[craftSale ? .artisan : activity]!
    }

    /// La taxe consulaire n'est jamais due l'année de la création. Ensuite, c'est la réponse de l'utilisateur qui compte.
    public func isConsularTaxCounted(inYear year: Int) -> Bool {
        if let creation = profile.creation, year <= creation.year { return false }
        return profile.consularTax != .no
    }

    /// Le taux de la taxe consulaire, nil si elle ne s'applique pas (libéral, année de création, réponse « non »).
    public func consularRate(for activity: Activity, on day: Day) -> Rate? {
        guard !activity.isLiberal, isConsularTaxCounted(inYear: day.year) else { return nil }
        let tax = rates.table(on: day).consularTax
        guard profile.activity == .artisan || activity == .artisan else {
            return activity.isSale ? tax.commerce.sales : tax.commerce.services
        }
        let craft = tax.craft[profile.craftRegion]!
        let rate = activity.isSale ? craft.sales : craft.services
        return profile.craftAlsoInCCI ? rate + tax.craftAlsoInCCI : rate
    }

    /// Le taux du versement libératoire, que l'option soit prise ou non.
    public func incomeTaxRate(for activity: Activity, on day: Day) -> Rate { rates.table(on: day).incomeTax[activity]! }

    /// Le partage d'un encaissement. Chaque ligne est arrondie au centime ; le total est la somme des lignes affichées.
    public func split(_ receipt: Receipt) -> Split {
        Split(
            amount: receipt.amount,
            contributions: contributionRate(for: receipt.activity, on: receipt.day).of(receipt.amount),
            training: trainingRate(for: receipt.activity, on: receipt.day).of(receipt.amount),
            consularTax: consularRate(for: receipt.activity, on: receipt.day)?.of(receipt.amount) ?? .zero,
            incomeTax: profile.paysIncomeTaxAtSource ? incomeTaxRate(for: receipt.activity, on: receipt.day).of(receipt.amount) : .zero)
    }

    public func split(_ receipts: some Sequence<Receipt>) -> Split {
        receipts.reduce(.zero) { $0 + split($1) }
    }

    /// Le chiffre d'affaires d'une période, par type d'activité : l'URSSAF le demande séparément pour chacun.
    public func turnover(_ receipts: some Sequence<Receipt>, in period: Period) -> [Activity: Money] {
        receipts.lazy.filter { period.contains($0.day) }.reduce(into: [:]) { $0[$1.activity, default: .zero] += $1.amount }
    }
}
