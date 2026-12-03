import Foundation

// MARK: - L'échelle de force
//
// Le choc mesuré, en g, se lit sur les voyants de la borne : de 0 à 10 g. À 10 g la cloche
// sonne. Un coup de doigt ordinaire sur un téléphone tenu en main donne autour de 1 g ; un coup très sec
// approche 10 g. Pour rendre le jeu plus facile ou plus dur, il suffit de changer `top` et les seuils des rangs.

enum Scale {
    /// Le choc qui fait sonner la cloche, en g.
    static let top = 10.0

    /// La durée du compteur, en secondes : un gros coup fait durer le suspense.
    static func duration(for g: Double) -> Double { 0.6 + 0.14 * min(g, 12) }
}

// MARK: - Les rangs

struct Tier {
    /// Le choc où le rang commence, en g.
    let floor: Double
    let fr: String
    let en: String
    /// La couleur de ses voyants sur la borne.
    let color: UInt32
    var name: String { T(fr, en) }

    static let all: [Tier] = [
        Tier(floor: 0, fr: "Poids plume", en: "Featherweight", color: 0x2EE6A6),
        Tier(floor: 0.5, fr: "Échauffement", en: "Warm-up", color: 0x35E05A),
        Tier(floor: 1, fr: "Pichenette", en: "Flick", color: 0x9BE22D),
        Tier(floor: 2, fr: "Jab", en: "Jab", color: 0xE6E02A),
        Tier(floor: 3, fr: "Crochet", en: "Hook", color: 0xFFC21F),
        Tier(floor: 4.5, fr: "Uppercut", en: "Uppercut", color: 0xFF9A1F),
        Tier(floor: 6, fr: "Coup de massue", en: "Sledgehammer", color: 0xFF6A1F),
        Tier(floor: 7.5, fr: "Marteau-pilon", en: "Pile driver", color: 0xFF3B2E),
        Tier(floor: 9, fr: "Bulldozer", en: "Bulldozer", color: 0xFF2E6E),
        Tier(floor: 10, fr: "K.-O.", en: "Knockout", color: 0xFFF1C2),
    ]

    /// Le rang atteint avec ce choc.
    static func index(at g: Double) -> Int {
        var found = 0
        for (i, tier) in all.enumerated() where g >= tier.floor { found = i }
        return found
    }
}

// MARK: - Écrire une force

enum Force {
    /// « 5,20 » : le choc avec deux décimales, dans la langue du joueur.
    static func number(_ g: Double) -> String {
        max(0, g).formatted(.number.precision(.fractionLength(2)).locale(Lang.locale))
    }

    static func text(_ g: Double) -> String { number(g) + " g" }

    /// Un seuil rond : « 4,5 g », « 10 g ».
    static func short(_ g: Double) -> String {
        g.formatted(.number.precision(.fractionLength(0...1)).locale(Lang.locale)) + " g"
    }
}
