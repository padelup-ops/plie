import Foundation

/// Les textes de l'app sont écrits en français et en anglais, côte à côte dans le code : `T("Bonjour", "Hello")`.
/// Le français s'affiche sur un appareil réglé en français, l'anglais partout ailleurs.
enum Lang {
    static let french: Bool = {
        #if DEBUG
        if let forced = UserDefaults.standard.string(forKey: "lang") { return forced == "fr" }
        #endif
        let first = Bundle.main.preferredLocalizations.first ?? Locale.preferredLanguages.first ?? "en"
        return first.hasPrefix("fr")
    }()
}

func T(_ fr: String, _ en: String) -> String { Lang.french ? fr : en }
