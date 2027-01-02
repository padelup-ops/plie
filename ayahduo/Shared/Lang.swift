import Foundation

// La langue de l'appli : anglais ou français, choisie au départ d'après l'iPhone, changeable dans l'espace parent.
// Chaque phrase est écrite dans les deux langues là où elle sert : tr("English", "Français").

enum Lang: String, Codable, CaseIterable {
    case en, fr

    /// La langue en cours, posée au lancement et à chaque changement (Store.swift).
    nonisolated(unsafe) static var app = Lang.en

    static func from(_ code: String?) -> Lang { Lang(rawValue: String((code ?? "").prefix(2)).lowercased()) ?? .en }

    var name: String { self == .fr ? "Français" : "English" }
}

/// La phrase dans la langue de l'appli.
func tr(_ en: String, _ fr: String) -> String { Lang.app == .fr ? fr : en }

/// Le pluriel simple : « 1 day », « 3 days » ; « 1 jour », « 3 jours ».
func count(_ n: Int, _ en: String, _ fr: String, ens: String? = nil, frs: String? = nil) -> String {
    if Lang.app == .fr { return "\(n) " + (n > 1 ? (frs ?? fr + "s") : fr) }
    return "\(n) " + (n == 1 ? en : (ens ?? en + "s"))
}
