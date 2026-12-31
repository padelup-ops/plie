import Foundation

// Les textes du jeu, en français et en anglais : `T("Rejouer", "Play again")`.
// La langue est celle que le système a choisie pour l'app parmi ses deux langues.

enum Lang {
    static let french: Bool = (Bundle.main.preferredLocalizations.first ?? "en").hasPrefix("fr")
}

func T(_ fr: String, _ en: String) -> String {
    Lang.french ? fr : en
}

/// Un nombre avec son séparateur de milliers : 12 340.
func grouped(_ n: Int) -> String {
    let f = NumberFormatter()
    f.numberStyle = .decimal
    f.groupingSeparator = Lang.french ? "\u{202F}" : ","
    f.usesGroupingSeparator = true
    return f.string(from: NSNumber(value: n)) ?? "\(n)"
}
