import Foundation
import ReserveEngine

/// Les montants, les taux et les dates, toujours à la française, quelle que soit la langue de l'iPhone.
enum Fmt {
    static let locale = Locale(identifier: "fr_FR")

    /// « 258 € », « 184,80 € » : les centimes seulement quand il y en a.
    static func euros(_ amount: Money) -> String {
        amount.decimal.formatted(.currency(code: "EUR").locale(locale).precision(.fractionLength(amount.cents % 100 == 0 ? 0 : 2)))
    }

    /// Le total à déclarer. Sans encaissement, on ne dit pas « 0 € » : l'utilisateur a pu encaisser sans le noter ici.
    static func turnover(_ amounts: [Activity: Money]) -> String {
        amounts.isEmpty ? "Rien de noté" : euros(amounts.values.reduce(.zero, +))
    }

    static func percent(_ rate: Rate) -> String {
        rate.percent.formatted(.number.locale(locale).precision(.fractionLength(0...3))) + " %"
    }

    /// 0,463 devient « 46 % ». Arrondi vers le bas : 99,9 % ne s'affiche pas 100 %.
    static func percent(_ ratio: Double) -> String {
        Int((ratio * 100).rounded(.down)).formatted(.number.locale(locale)) + " %"
    }

    /// « jeudi 31 décembre »
    static func longDay(_ day: Day) -> String { text(day, .dateTime.weekday(.wide).day().month(.wide)) }
    /// « 31 décembre 2026 »
    static func fullDay(_ day: Day) -> String { text(day, .dateTime.day().month(.wide).year()) }
    /// « 4 janvier »
    static func dayAndMonth(_ day: Day) -> String { text(day, .dateTime.day().month(.wide)) }
    /// « 28 déc. »
    static func shortDay(_ day: Day) -> String { text(day, .dateTime.day().month(.abbreviated)) }
    /// « décembre »
    static func month(_ day: Day) -> String { text(day, .dateTime.month(.wide)) }
    /// « décembre 2026 »
    static func monthAndYear(_ day: Day) -> String { text(day, .dateTime.month(.wide).year()) }

    /// « 4e trimestre 2026 »
    static func quarter(_ day: Day) -> String { "\(day.quarter)\(day.quarter == 1 ? "er" : "e") trimestre \(day.year)" }

    /// « novembre 2026 » ou « 4e trimestre 2026 »
    static func period(_ period: Period, _ frequency: Frequency) -> String {
        frequency == .monthly ? monthAndYear(period.first) : quarter(period.first)
    }

    /// « de novembre » ou « du 4e trimestre 2026 »
    static func ofPeriod(_ period: Period, _ frequency: Frequency) -> String {
        frequency == .monthly ? of(month(period.first)) : "du \(quarter(period.first))"
    }

    /// « de novembre », « d'octobre »
    static func of(_ word: String) -> String {
        guard let first = word.first, "aeiouyéèàh".contains(first.lowercased()) else { return "de \(word)" }
        return "d'\(word)"
    }

    static func countdown(_ days: Int) -> String {
        switch days {
        case ..<0: return "Échéance passée"
        case 0: return "Aujourd'hui"
        case 1: return "Demain"
        default: return "Dans \(days) jours"
        }
    }

    private static func text(_ day: Day, _ style: Date.FormatStyle) -> String {
        var style = style.locale(locale)
        style.calendar = Calendar(identifier: .gregorian)
        return day.date().formatted(style)
    }
}

extension String {
    /// « décembre 2026 » devient « Décembre 2026 ».
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}

extension Activity {
    var name: String {
        switch self {
        case .vente: return "Vente"
        case .servicesBIC: return "Services commerciaux"
        case .artisan: return "Artisanat"
        case .liberalBNC: return "Profession libérale"
        case .liberalCipav: return "Profession libérale Cipav"
        }
    }

    var examples: String {
        switch self {
        case .vente: return "Marchandises, restauration, hébergement"
        case .servicesBIC: return "Transport, livraison, location de matériel"
        case .artisan: return "Bâtiment, réparation, coiffure, nettoyage"
        case .liberalBNC: return "Conseil, design, développement, formation"
        case .liberalCipav: return "Architecte, ostéopathe, psychologue, géomètre"
        }
    }

    var symbol: String {
        switch self {
        case .vente: return "bag"
        case .servicesBIC: return "shippingbox"
        case .artisan: return "hammer"
        case .liberalBNC: return "laptopcomputer"
        case .liberalCipav: return "ruler"
        }
    }
}

extension Frequency {
    var name: String { self == .monthly ? "Chaque mois" : "Chaque trimestre" }
}

extension CraftRegion {
    var name: String {
        switch self {
        case .france: return "Hors Alsace-Moselle"
        case .alsace: return "Alsace (67, 68)"
        case .moselle: return "Moselle (57)"
        }
    }
}

extension ConsularTaxAnswer {
    var name: String {
        switch self {
        case .yes: return "Oui"
        case .no: return "Non"
        case .unknown: return "Je ne sais pas"
        }
    }
}

/// Les textes repris à plusieurs endroits.
enum Copy {
    static let disclaimer = "Estimation indicative. Réserve ne remplace pas l'URSSAF ni un comptable. Vérifie tes taux sur autoentrepreneur.urssaf.fr."
    static let urssaf = URL(string: "https://www.autoentrepreneur.urssaf.fr")!

    /// Les conditions d'utilisation : le contrat standard d'Apple, valable pour toute app sans contrat à elle.
    static let terms = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!
    static let privacy = URL(string: "https://reserve-autoentrepreneur.netlify.app/confidentialite.html")!

    static let consularHelp = "C'est la ligne « taxe CCI » ou « taxe CMA » de ta déclaration URSSAF. Elle arrive à partir de la deuxième année, sauf si ton chiffre d'affaires d'il y a deux ans ne dépassait pas \(exemption)."
    static let consularUnknown = "Si tu ne sais pas, Réserve la compte par prudence."

    static var exemption: String { Fmt.euros(Money(euros: RateBook.bundled.tables.last!.consularTax.exemptUpTo)) }
    static var firstYear: Int { RateBook.bundled.firstYear }
}
