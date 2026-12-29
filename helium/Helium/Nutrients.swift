import Foundation

// Les apports de référence imprimés sur les étiquettes, pour calculer un pourcentage à partir de la quantité recopiée
// par la personne. Ce sont des valeurs publiques d'étiquetage, pas des conseils :
//   « eu » : règlement (UE) n° 1169/2011, annexe XIII ;
//   « us » : FDA, Daily Values, 21 CFR 101.9 (adultes et enfants de 4 ans et plus).

enum Reference: String, Codable, CaseIterable, Identifiable {
    case eu, us
    var id: String { rawValue }
    static var preferred: Reference { Locale.current.region?.identifier == "US" ? .us : .eu }
    var label: String { self == .eu ? L("Union européenne") : L("États-Unis") }
}

struct Nutrient {
    var fr: String
    var en: String
    /// D'autres façons de l'écrire, en minuscules et sans accent.
    var also: [String]
    /// En microgrammes.
    var eu: Double?
    var us: Double?
    var name: String { Lang.current == .fr ? fr : en }

    static let all: [Nutrient] = [
        Nutrient(fr: "Vitamine A", en: "Vitamin A", also: ["retinol"], eu: 800, us: 900),
        Nutrient(fr: "Vitamine B1", en: "Vitamin B1", also: ["thiamine"], eu: 1_100, us: 1_200),
        Nutrient(fr: "Vitamine B2", en: "Vitamin B2", also: ["riboflavine", "riboflavin"], eu: 1_400, us: 1_300),
        Nutrient(fr: "Vitamine B3", en: "Vitamin B3", also: ["niacine", "niacin"], eu: 16_000, us: 16_000),
        Nutrient(fr: "Vitamine B5", en: "Vitamin B5", also: ["acide pantothenique", "pantothenic acid"], eu: 6_000, us: 5_000),
        Nutrient(fr: "Vitamine B6", en: "Vitamin B6", also: ["pyridoxine"], eu: 1_400, us: 1_700),
        Nutrient(fr: "Vitamine B8", en: "Biotin", also: ["biotine", "vitamin b7", "vitamin b8", "vitamine b7"], eu: 50, us: 30),
        Nutrient(fr: "Vitamine B9", en: "Folate", also: ["acide folique", "folic acid", "folates", "vitamin b9"], eu: 200, us: 400),
        Nutrient(fr: "Vitamine B12", en: "Vitamin B12", also: ["cobalamine", "cobalamin"], eu: 2.5, us: 2.4),
        Nutrient(fr: "Vitamine C", en: "Vitamin C", also: ["acide ascorbique", "ascorbic acid"], eu: 80_000, us: 90_000),
        Nutrient(fr: "Vitamine D", en: "Vitamin D", also: ["vitamine d3", "vitamin d3", "cholecalciferol", "vitamine d2", "vitamin d2"], eu: 5, us: 20),
        Nutrient(fr: "Vitamine E", en: "Vitamin E", also: ["tocopherol"], eu: 12_000, us: 15_000),
        Nutrient(fr: "Vitamine K", en: "Vitamin K", also: ["vitamine k1", "vitamine k2", "vitamin k1", "vitamin k2"], eu: 75, us: 120),
        Nutrient(fr: "Calcium", en: "Calcium", also: [], eu: 800_000, us: 1_300_000),
        Nutrient(fr: "Chrome", en: "Chromium", also: [], eu: 40, us: 35),
        Nutrient(fr: "Cuivre", en: "Copper", also: [], eu: 1_000, us: 900),
        Nutrient(fr: "Fer", en: "Iron", also: [], eu: 14_000, us: 18_000),
        Nutrient(fr: "Iode", en: "Iodine", also: [], eu: 150, us: 150),
        Nutrient(fr: "Magnésium", en: "Magnesium", also: [], eu: 375_000, us: 420_000),
        Nutrient(fr: "Manganèse", en: "Manganese", also: [], eu: 2_000, us: 2_300),
        Nutrient(fr: "Molybdène", en: "Molybdenum", also: [], eu: 50, us: 45),
        Nutrient(fr: "Phosphore", en: "Phosphorus", also: [], eu: 700_000, us: 1_250_000),
        Nutrient(fr: "Potassium", en: "Potassium", also: [], eu: 2_000_000, us: 4_700_000),
        Nutrient(fr: "Sélénium", en: "Selenium", also: [], eu: 55, us: 55),
        Nutrient(fr: "Zinc", en: "Zinc", also: [], eu: 10_000, us: 11_000),
    ]

    static func plain(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).lowercased().trimmingCharacters(in: .whitespaces)
    }

    static func find(_ name: String) -> Nutrient? {
        let q = plain(name)
        guard !q.isEmpty else { return nil }
        return all.first { plain($0.fr) == q || plain($0.en) == q || $0.also.contains(q) }
    }

    static func suggestions(_ text: String) -> [String] {
        let q = plain(text)
        guard q.count >= 2, find(text) == nil else { return [] }
        return all.filter { plain($0.name).contains(q) || $0.also.contains { $0.hasPrefix(q) } }.prefix(4).map(\.name)
    }
}

/// La composition telle que l'écran la montre : une part par composant, et ce que veut dire le trait des sachets.
struct Composition {
    struct Part { var name: String; var amount: String; var percent: Double? }
    var parts: [Part]
    /// Ce que vaut 100 % : les apports de référence, ou le total de la pilule.
    var line: String
    var usesReference: Bool

    init(_ components: [Component], _ reference: Reference) {
        let list = Array(components.filter { !$0.name.isEmpty && $0.amount > 0 }.prefix(4))
        let shares: [Double?] = list.map { c in
            guard let n = Nutrient.find(c.name), let ref = reference == .eu ? n.eu : n.us else { return nil }
            // La vitamine D s'écrit souvent en unités internationales : 40 UI font 1 µg.
            if c.unit == .iu { return n.fr == "Vitamine D" ? c.amount / 40 / ref * 100 : nil }
            guard let k = c.unit.micrograms else { return nil }
            return c.amount * k / ref * 100
        }
        if !list.isEmpty && shares.allSatisfy({ $0 != nil }) {
            parts = zip(list, shares).map { Part(name: $0.name, amount: Show.amount($0), percent: $1) }
            line = L("Apport du jour")
            usesReference = true
            return
        }
        usesReference = false
        // Sinon, la part de chaque composant dans la pilule, quand les quantités se comparent.
        let weights = list.map { $0.unit.micrograms.map { k in k } }
        var total = 0.0
        var amounts: [Double]?
        if weights.allSatisfy({ $0 != nil }) {
            amounts = zip(list, weights).map { $0.amount * ($1 ?? 0) }
        } else if Set(list.map(\.unit)).count == 1 {
            amounts = list.map(\.amount)
        }
        if let amounts { total = amounts.reduce(0, +) }
        if let amounts, total > 0 {
            parts = zip(list, amounts).map { Part(name: $0.name, amount: Show.amount($0), percent: $1 / total * 100) }
            let units = Set(list.map(\.unit))
            if units.count == 1, let unit = units.first {
                line = Show.number(list.map(\.amount).reduce(0, +)) + " " + unit.label
            } else {
                line = Show.number(total / 1_000) + " mg"
            }
        } else {
            parts = list.map { Part(name: $0.name, amount: Show.amount($0), percent: nil) }
            line = ""
        }
    }
}
