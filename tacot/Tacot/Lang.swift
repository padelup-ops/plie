import Foundation

// La langue de l'appli. Le français est écrit dans le code ; les autres langues sont dans Donnees/textes.<langue>.json,
// avec la phrase française comme clé. tools/textes.py vérifie qu'il ne manque rien.
// La langue de l'appli n'est pas celle de l'annonce : on peut lire en français une annonce allemande (voir Land.swift).

enum Lang: String, Codable, CaseIterable {
    case fr, en, de, nl

    /// La langue choisie dans l'iPhone, posée au lancement (TacotApp.swift).
    nonisolated(unsafe) static var app = Lang.fr
    /// Une autre langue, le temps d'un calcul : le message au vendeur s'écrit dans la langue de l'annonce.
    @TaskLocal static var scoped: Lang?
    static var current: Lang { scoped ?? app }

    static func from(_ code: String?) -> Lang { Lang(rawValue: String((code ?? "").prefix(2)).lowercased()) ?? .en }

    /// Le nom de la langue, dans la langue courante : « allemand ».
    var name: String {
        switch self {
        case .fr: return tr("français")
        case .en: return tr("anglais")
        case .de: return tr("allemand")
        case .nl: return tr("néerlandais")
        }
    }
}

enum Texts {
    /// Où lire les traductions. Les essais, qui tournent sans appli, remplacent cette fonction.
    nonisolated(unsafe) static var load: (Lang) -> Data? = { lang in
        Bundle.main.url(forResource: "textes.\(lang.rawValue)", withExtension: "json").flatMap { try? Data(contentsOf: $0) }
    }
    nonisolated(unsafe) private static var tables: [Lang: [String: String]] = [:]
    private static let lock = NSLock()

    static func table(_ lang: Lang) -> [String: String] {
        lock.lock()
        defer { lock.unlock() }
        if let t = tables[lang] { return t }
        let t = load(lang).flatMap { try? JSONDecoder().decode([String: String].self, from: $0) } ?? [:]
        tables[lang] = t
        return t
    }
}

/// La phrase dans la langue courante. {0}, {1}… sont remplacés par les valeurs. Une phrase sans traduction reste en français.
func tr(_ french: String, _ values: Any...) -> String {
    let lang = Lang.current
    var out = lang == .fr ? french : Texts.table(lang)[french] ?? french
    for (i, v) in values.enumerated() { out = out.replacingOccurrences(of: "{\(i)}", with: "\(v)") }
    return out
}

extension String {
    /// La même chose au milieu d'une phrase : sans majuscule, sauf en allemand et pour un sigle (« MOT », « V5C »).
    var mid: String {
        guard Lang.current != .de, let second = dropFirst().first, !second.isUppercase, !second.isNumber else { return self }
        return prefix(1).lowercased() + dropFirst()
    }
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
