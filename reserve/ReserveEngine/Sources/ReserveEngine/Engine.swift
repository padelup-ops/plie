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
    /// Versement libératoire de l'impôt. Zéro sans l'option : l'impôt sur le revenu n'est alors PAS compté.
    public var incomeTax: Money

    /// « À mettre de côté ».
    public var setAside: Money { contributions + training + incomeTax }
    /// « Vraiment à toi ».
    public var yours: Money { amount - setAside }

    public static let zero = Split(amount: .zero, contributions: .zero, training: .zero, incomeTax: .zero)

    public static func + (a: Split, b: Split) -> Split {
        Split(amount: a.amount + b.amount, contributions: a.contributions + b.contributions,
              training: a.training + b.training, incomeTax: a.incomeTax + b.incomeTax)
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
        guard let creation = profile.acreSince, isAcreActive(on: day) else { return table.contributions[activity]! }
        let reduced = creation < table.acre.reformDay ? table.acre.ratesBefore : table.acre.ratesSince
        return reduced[activity]!
    }

    /// Le dernier jour de l'ACRE, nil si l'utilisateur ne l'a pas.
    public var acreLastDay: Day? {
        profile.acreSince.map { rates.table(on: $0).acre.lastDay(createdOn: $0) }
    }

    public func isAcreActive(on day: Day) -> Bool {
        guard let first = profile.acreSince, let last = acreLastDay else { return false }
        return first <= day && day <= last
    }

    /// Le partage d'un encaissement. Chaque ligne est arrondie au centime ; le total est la somme des lignes affichées.
    public func split(_ receipt: Receipt) -> Split {
        let table = rates.table(on: receipt.day)
        return Split(
            amount: receipt.amount,
            contributions: contributionRate(for: receipt.activity, on: receipt.day).of(receipt.amount),
            training: table.training[receipt.activity]!.of(receipt.amount),
            incomeTax: profile.paysIncomeTaxAtSource ? table.incomeTax[receipt.activity]!.of(receipt.amount) : .zero)
    }

    public func split(_ receipts: some Sequence<Receipt>) -> Split {
        receipts.reduce(.zero) { $0 + split($1) }
    }

    /// Le chiffre d'affaires d'une période, par type d'activité : l'URSSAF le demande séparément pour chacun.
    public func turnover(_ receipts: some Sequence<Receipt>, in period: Period) -> [Activity: Money] {
        receipts.lazy.filter { period.contains($0.day) }.reduce(into: [:]) { $0[$1.activity, default: .zero] += $1.amount }
    }
}
