/// Une jauge annuelle : le chiffre d'affaires de l'année face à un seuil.
public struct ThresholdGauge: Hashable, Sendable {
    public enum Kind: Hashable, Sendable { case microCeiling, vatExemption }

    /// Ce que la jauge compte : les services seuls, ou tout le chiffre d'affaires (dès qu'il y a de la vente).
    public enum Scope: Hashable, Sendable { case services, total }

    public enum Level: Int, Comparable, Sendable {
        case calm           // moins de 80 %
        case near           // 80 % ou plus
        case reached        // 100 % ou plus
        case raisedExceeded // au-delà du seuil majoré de TVA

        public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }

    public let kind: Kind
    public let scope: Scope
    public let used: Money
    public let limit: Money
    /// Le seuil majoré de la franchise de TVA. Nil pour le plafond micro.
    public let raisedLimit: Money?
    /// L'année de création, les seuils sont réduits au nombre de jours d'activité. Nil les autres années.
    public let proratedDays: Int?

    /// La part utilisée : 0,8 pour 80 %. Peut dépasser 1.
    public var ratio: Double { Double(used.cents) / Double(limit.cents) }

    /// Ce qu'il reste avant le seuil, jamais négatif.
    public var remaining: Money { max(limit - used, .zero) }

    public var level: Level {
        if let raisedLimit, used > raisedLimit { return .raisedExceeded }
        if used >= limit { return .reached }
        return used.cents * 100 >= limit.cents * 80 ? .near : .calm
    }
}

extension Engine {
    /// Les jauges d'une année civile, la plus remplie d'abord.
    ///
    /// Services seuls : une jauge, au seuil des services. Vente seule : une jauge, au seuil de la vente. Les deux : deux
    /// jauges, car le total ne doit pas dépasser le seuil de la vente ET les services leur propre seuil.
    /// L'année de création, chaque seuil est multiplié par les jours d'activité (création et 31 décembre compris) sur
    /// les jours de l'année, et arrondi à l'euro.
    public func gauges(_ kind: ThresholdGauge.Kind, receipts: some Sequence<Receipt>, year: Int) -> [ThresholdGauge] {
        var services = Money.zero
        var sales = Money.zero
        for receipt in receipts where receipt.day.year == year {
            if receipt.activity.isSale { sales += receipt.amount } else { services += receipt.amount }
        }
        let lastDay = Day.lastDay(ofMonth: 12, year: year)
        let table = rates.table(on: lastDay)
        let daysInYear = Day.firstDay(ofMonth: 1, year: year).days(until: lastDay) + 1
        let activeDays = profile.creation.map { $0.year == year ? $0.days(until: lastDay) + 1 : daysInYear } ?? daysInYear
        let proratedDays = activeDays < daysInYear ? activeDays : nil

        func prorated(_ euros: Int) -> Money { Money(euros: (euros * activeDays * 2 + daysInYear) / (daysInYear * 2)) }

        func gauge(_ scope: ThresholdGauge.Scope, _ used: Money) -> ThresholdGauge {
            switch kind {
            case .microCeiling:
                let limit = scope == .total ? table.microCeiling.sales : table.microCeiling.services
                return ThresholdGauge(kind: kind, scope: scope, used: used, limit: prorated(limit), raisedLimit: nil,
                             proratedDays: proratedDays)
            case .vatExemption:
                let threshold = scope == .total ? table.vatExemption.sales : table.vatExemption.services
                return ThresholdGauge(kind: kind, scope: scope, used: used, limit: prorated(threshold.base),
                             raisedLimit: prorated(threshold.raised), proratedDays: proratedDays)
            }
        }

        var result: [ThresholdGauge] = []
        if services > .zero || (sales == .zero && !profile.activity.isSale) { result.append(gauge(.services, services)) }
        if sales > .zero || (services == .zero && profile.activity.isSale) { result.append(gauge(.total, services + sales)) }
        return result.sorted { $0.ratio > $1.ratio }
    }
}
