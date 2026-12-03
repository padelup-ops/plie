import Foundation

// MARK: - Du choc à l'altitude
//
// Le choc mesuré (en g) devient une altitude (en mètres). La courbe est douce en bas (un petit coup fait un
// petit saut) puis exponentielle : chaque g de plus multiplie l'altitude par presque quatre. C'est ce qui
// donne des paliers qui se méritent : les nuages à 1 g, l'espace vers 4 g, la Lune à 10 g.
//
// Tout le réglage du jeu est ici : `base` et `growth`. Un coup de doigt ordinaire sur un téléphone tenu en
// main donne autour de 1 g, un coup très sec approche 10 g.

enum Flight {
    /// L'altitude atteinte avec un choc de 1 g, en mètres.
    static let base = 2000.0
    /// Combien de puissances de dix on gagne par g au-dessus de 1 g.
    static let growth = 0.58

    static func altitude(for g: Double) -> Double {
        let p = max(0, g)
        if p < 1 { return base * p * p * p }
        return base * pow(10, growth * (p - 1))
    }

    /// Le choc qu'il faut pour atteindre une altitude (l'inverse de `altitude(for:)`).
    static func g(for altitude: Double) -> Double {
        let a = max(0, altitude)
        if a < base { return cbrt(a / base) }
        return 1 + log10(a / base) / growth
    }

    // La scène 3D ne peut pas montrer des millions de kilomètres à l'échelle : la hauteur dans la scène est
    // le logarithme de l'altitude. Dix fois plus haut, c'est toujours `scale` unités de plus.
    static let scale = 40.0

    static func height(for altitude: Double) -> Double { scale * log10(1 + max(0, altitude) / 10) }

    static func altitude(atHeight y: Double) -> Double { 10 * (pow(10, max(0, y) / scale) - 1) }

    /// La durée de la montée, en secondes : plus c'est haut, plus on fait durer le suspense.
    static func duration(height: Double) -> Double { 1.5 + 0.013 * height }

    /// En dessous de cette hauteur de scène, la fusée ne fait qu'un petit saut et retombe sur sa plaque.
    static let hopHeight = 2.5
}

// MARK: - Les paliers

struct Zone {
    /// L'altitude où le palier commence, en mètres.
    let floor: Double
    let fr: String
    let en: String
    var name: String { T(fr, en) }

    static let all: [Zone] = [
        Zone(floor: 0, fr: "Pétard mouillé", en: "Damp squib"),
        Zone(floor: 2, fr: "Saut de puce", en: "Flea hop"),
        Zone(floor: 30, fr: "Cime des arbres", en: "Treetops"),
        Zone(floor: 300, fr: "Montgolfières", en: "Balloon country"),
        Zone(floor: 2_000, fr: "Dans les nuages", en: "In the clouds"),
        Zone(floor: 10_000, fr: "Avions de ligne", en: "Airliner lane"),
        Zone(floor: 30_000, fr: "Stratosphère", en: "Stratosphere"),
        Zone(floor: 100_000, fr: "L'espace", en: "Outer space"),
        Zone(floor: 400_000, fr: "En orbite", en: "In orbit"),
        Zone(floor: 36_000_000, fr: "Orbite haute", en: "High orbit"),
        Zone(floor: 384_400_000, fr: "La Lune", en: "The Moon"),
        Zone(floor: 55_000_000_000, fr: "Mars", en: "Mars"),
        Zone(floor: 630_000_000_000, fr: "Jupiter", en: "Jupiter"),
    ]

    /// Le palier atteint à cette altitude.
    static func index(at altitude: Double) -> Int {
        var found = 0
        for (i, zone) in all.enumerated() where altitude >= zone.floor { found = i }
        return found
    }
}

// MARK: - Écrire une altitude

enum Altitude {
    /// « 418 » et « km » : le nombre et son unité, séparés pour les afficher en deux tailles.
    static func parts(_ meters: Double) -> (value: String, unit: String) {
        let m = max(0, meters)
        if m < 10 { return (number(m, 1), "m") }
        if m < 1000 { return (number(m, 0), "m") }
        let km = m / 1000
        if km < 100 { return (number(km, 1), "km") }
        if km < 1_000_000 { return (number(km, 0), "km") }
        let millions = km / 1_000_000
        return (number(millions, millions < 100 ? 1 : 0), T("millions de km", "million km"))
    }

    static func text(_ meters: Double) -> String {
        let p = parts(meters)
        return p.value + " " + p.unit
    }

    /// Une altitude ronde et courte, pour les repères de la scène : « 30 m », « 2 km », « 55 M km ».
    static func short(_ meters: Double) -> String {
        if meters < 1000 { return number(meters, 0) + " m" }
        let km = meters / 1000
        if km < 1_000_000 { return number(km, 0) + " km" }
        return number(km / 1_000_000, 0) + " M km"
    }

    static func number(_ value: Double, _ digits: Int) -> String {
        value.formatted(.number.precision(.fractionLength(digits)).locale(Lang.locale))
    }

    static func g(_ value: Double) -> String { number(value, 2) + " g" }
}
