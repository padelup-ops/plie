import Foundation

// MARK: - L'échelle de force
//
// Le choc mesuré, en g, se lit sur la tour : deux unités de scène par g, de 0 à 10 g. À 10 g le palet
// touche la cloche. Un coup de doigt ordinaire sur un téléphone tenu en main donne autour de 1 g ; un coup
// très sec approche 10 g. Pour rendre le jeu plus facile ou plus dur, il suffit de changer `top` et les
// seuils des rangs.

enum Scale {
    /// Le choc qui fait sonner la cloche, en g.
    static let top = 10.0
    /// La hauteur de tour, en unités de scène, pour 1 g.
    static let unit = 2.0

    /// La durée de la montée du palet, en secondes : un gros coup fait durer le suspense.
    static func duration(for g: Double) -> Double { 0.5 + 0.13 * min(g, 12) }
}

// MARK: - Les rangs

struct Tier {
    /// Le choc où le rang commence, en g.
    let floor: Double
    let fr: String
    let en: String
    /// La couleur de sa bande sur la tour.
    let color: UInt32
    var name: String { T(fr, en) }

    static let all: [Tier] = [
        Tier(floor: 0, fr: "Caresse", en: "Feather touch", color: 0xA8ECD2),
        Tier(floor: 0.5, fr: "Chatouille", en: "Tickle", color: 0x3DD6A3),
        Tier(floor: 1, fr: "Pichenette", en: "Flick", color: 0x8BDD4E),
        Tier(floor: 2, fr: "Toc-toc", en: "Knock-knock", color: 0xFFD84D),
        Tier(floor: 3, fr: "Pivert", en: "Woodpecker", color: 0xFFB03B),
        Tier(floor: 4.5, fr: "Marteau", en: "Hammer", color: 0xFF8A3D),
        Tier(floor: 6, fr: "Marteau-piqueur", en: "Jackhammer", color: 0xFF5A4E),
        Tier(floor: 7.5, fr: "Bélier", en: "Battering ram", color: 0xE0457B),
        Tier(floor: 9, fr: "Météorite", en: "Meteorite", color: 0x9B5DE5),
        Tier(floor: 10, fr: "Doigt de légende", en: "Legendary finger", color: 0xFFC83D),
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
