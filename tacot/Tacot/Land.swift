import Foundation

// Le pays de la voiture. Il décide de la monnaie, de l'unité de distance, des papiers, des règles de droit et des registres.
// Il vient de l'annonce elle-même ; à défaut, du pays choisi dans Réglages.

enum Land: String, Codable, CaseIterable, Identifiable {
    case fr, gb, de, be
    var id: String { rawValue }

    /// Le pays où l'utilisateur cherche sa voiture.
    nonisolated(unsafe) static var home = Land.fr

    /// Au premier lancement : la région de l'iPhone, sinon sa langue.
    static func guess(region: String?, lang: Lang) -> Land {
        if let r = region?.lowercased(), let land = Land(rawValue: r == "uk" ? "gb" : r) { return land }
        switch lang {
        case .fr: return .fr
        case .en: return .gb
        case .de: return .de
        case .nl: return .be
        }
    }

    var name: String {
        switch self {
        case .fr: return tr("France")
        case .gb: return tr("Royaume-Uni")
        case .de: return tr("Allemagne")
        case .be: return tr("Belgique")
        }
    }
    /// « une voiture en France »
    var place: String {
        switch self {
        case .fr: return tr("en France")
        case .gb: return tr("au Royaume-Uni")
        case .de: return tr("en Allemagne")
        case .be: return tr("en Belgique")
        }
    }

    /// Les langues dans lesquelles les annonces y sont écrites, la plus courante d'abord.
    var tongues: [Lang] {
        switch self {
        case .fr: return [.fr]
        case .gb: return [.en]
        case .de: return [.de]
        case .be: return [.nl, .fr]
        }
    }
    /// Le site d'annonces le plus connu du pays, cité en exemple.
    var site: String {
        switch self {
        case .fr: return "Leboncoin"
        case .gb: return "Auto Trader"
        case .de: return "mobile.de"
        case .be: return Lang.current == .fr ? "2ememain" : "2dehands"
        }
    }
    var currency: String { self == .gb ? "£" : "€" }
    var miles: Bool { self == .gb }
    /// L'écart de compteur en dessous duquel deux chiffres disent la même chose.
    var slack: Int { miles ? 300 : 500 }
    /// Le code du pays dans un IBAN.
    var bank: String { self == .gb ? "GB" : rawValue.uppercased() }
}
