import Foundation

// MARK: - L'échelle de force
//
// La borne note le coup de 0 à 999, comme une vraie machine à coup de poing : cent points par g de choc
// mesuré. À 999 (presque 10 g) la cloche sonne. Un coup de doigt ordinaire sur un téléphone tenu en main donne
// autour de 100 ; un coup très sec approche 999. Pour rendre le jeu plus facile ou plus dur, il suffit de
// changer `perG` et les seuils des rangs.

enum Scale {
    /// Les points par g de choc.
    static let perG = 100.0
    /// Le score le plus haut de l'afficheur.
    static let best = 999
    /// Le choc qui donne ce score et fait sonner la cloche, en g.
    static let top = Double(best) / perG

    /// Le score d'un choc de `g` : de 0 à 999.
    static func score(_ g: Double) -> Int { min(best, max(0, Int((g * perG).rounded()))) }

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
        Tier(floor: Scale.top, fr: "K.-O.", en: "Knockout", color: 0xFFF1C2),
    ]

    /// Le rang atteint avec ce choc. Il se décide sur le score affiché : 999 à l'afficheur, c'est le K.-O.
    static func index(at g: Double) -> Int {
        var found = 0
        for (i, tier) in all.enumerated() where Scale.score(g) >= Scale.score(tier.floor) { found = i }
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

    /// Le score d'un choc, tel que la borne l'affiche : « 520 ».
    static func points(_ g: Double) -> String { String(Scale.score(g)) }
}
