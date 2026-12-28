/// Une jauge annuelle : le chiffre d'affaires de l'année face à un seuil.
public struct Gauge: Hashable, Sendable {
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
    /// Les seuils sont ceux d'une année pleine : pas de prorata la première année.
    public func gauges(_ kind: Gauge.Kind, receipts: some Sequence<Receipt>, year: Int) -> [Gauge] {
        var services = Money.zero
        var sales = Money.zero
        for receipt in receipts where receipt.day.year == year {
            if receipt.activity.isSale { sales += receipt.amount } else { services += receipt.amount }
        }
        let table = rates.table(on: Day.lastDay(ofMonth: 12, year: year))

        func gauge(_ scope: Gauge.Scope, _ used: Money) -> Gauge {
            switch kind {
            case .microCeiling:
                let limit = scope == .total ? table.microCeiling.sales : table.microCeiling.services
                return Gauge(kind: kind, scope: scope, used: used, limit: Money(euros: limit), raisedLimit: nil)
            case .vatExemption:
                let threshold = scope == .total ? table.vatExemption.sales : table.vatExemption.services
                return Gauge(kind: kind, scope: scope, used: used, limit: Money(euros: threshold.base),
                             raisedLimit: Money(euros: threshold.raised))
            }
        }

        var result: [Gauge] = []
        if services > .zero || (sales == .zero && !profile.activity.isSale) { result.append(gauge(.services, services)) }
        if sales > .zero || (services == .zero && profile.activity.isSale) { result.append(gauge(.total, services + sales)) }
        return result.sorted { $0.ratio > $1.ratio }
    }
}
