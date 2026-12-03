import Foundation
import CoreGraphics

// MARK: - Les ambiances
//
// Le jeu est le même partout : seule la scène change. Une ambiance, c'est un ciel, un sol, des arbres, des
// lumières, et la couleur de la mailloche. `World.build()` lit ces réglages pour monter le décor.

struct Ambiance: Identifiable, Equatable {
    enum Trees: Equatable { case pine, snowyPine, palm, none }
    enum Extra: Equatable { case none, sunset, bigMoon, snow, earth }

    let id: String
    let fr: String
    let en: String
    var name: String { T(fr, en) }

    /// Le ciel, du haut de l'écran (0) au bas (1) : la ligne d'horizon tombe vers le milieu.
    let sky: [(CGFloat, UInt32)]
    let stars: Bool
    /// La couleur des nuages bas sur l'horizon, ou rien.
    let clouds: UInt32?

    let ground: UInt32
    let shore: UInt32
    let sea: UInt32
    let hill: UInt32
    let trees: Trees
    let leaf: UInt32
    let leafDark: UInt32
    /// Les chapiteaux (toit, toile), ou rien.
    let tents: [(UInt32, UInt32)]
    /// Des ballons de baudruche près de la mailloche.
    let balloons: Bool
    let extra: Extra

    /// La mailloche : son socle, sa planche, ses montants, ses ampoules, ses inscriptions.
    let wood: UInt32
    let board: UInt32
    let rail: UInt32
    let bulb: UInt32
    let label: UInt32
    /// Les bandes de couleur brillent toutes seules (la nuit).
    let glow: Bool

    let ambient: (UInt32, CGFloat)
    let sun: (UInt32, CGFloat)

    /// Deux couleurs pour la pastille du menu.
    let swatch: (UInt32, UInt32)

    static func == (a: Ambiance, b: Ambiance) -> Bool { a.id == b.id }

    static let all: [Ambiance] = [fair, neon, beach, winter, moon]

    static func named(_ id: String?) -> Ambiance { all.first { $0.id == id } ?? fair }

    /// La fête foraine, en plein jour.
    static let fair = Ambiance(
        id: "fair", fr: "Fête foraine", en: "Funfair",
        sky: [(0, 0x3B8FE0), (0.3, 0x6DBBF2), (0.5, 0xC9ECFF), (1, 0xC9ECFF)], stars: false, clouds: 0xFFFFFF,
        ground: 0x6FCB5F, shore: 0xF3DDA4, sea: 0x2A95D8, hill: 0x58B74F,
        trees: .pine, leaf: 0x45B866, leafDark: 0x2F9E58,
        tents: [(0xFF5A4E, 0xFFF7E8), (0x3DD6A3, 0xFFF7E8)], balloons: true, extra: .none,
        wood: 0xC98A4E, board: 0xFFF7E8, rail: 0x14234B, bulb: 0xFFE27A, label: 0xFFFFFF, glow: false,
        ambient: (0xEAF2FF, 620), sun: (0xFFF4DC, 950),
        swatch: (0x58B4F0, 0x6FCB5F))

    /// La nuit : la mailloche brille comme une enseigne.
    static let neon = Ambiance(
        id: "neon", fr: "Nuit néon", en: "Neon night",
        sky: [(0, 0x05061A), (0.3, 0x141048), (0.5, 0x4A1E7A), (1, 0x4A1E7A)], stars: true, clouds: nil,
        ground: 0x1D1B52, shore: 0x2B2470, sea: 0x0B0D2E, hill: 0x18164A,
        trees: .pine, leaf: 0x1F3A6E, leafDark: 0x172C5A,
        tents: [(0xFF3DAA, 0x2B2470), (0x4DF3FF, 0x2B2470)], balloons: false, extra: .bigMoon,
        wood: 0x2A1F5C, board: 0x120E33, rail: 0xFF3DAA, bulb: 0x4DF3FF, label: 0xFFFFFF, glow: true,
        ambient: (0x8E8BFF, 420), sun: (0xC9B8FF, 520),
        swatch: (0x141048, 0xFF3DAA))

    /// La plage, au coucher du soleil.
    static let beach = Ambiance(
        id: "beach", fr: "Plage au couchant", en: "Sunset beach",
        sky: [(0, 0x4B2A7B), (0.25, 0xD9507A), (0.42, 0xFF9A56), (0.5, 0xFFD08A), (1, 0xFFD08A)], stars: false, clouds: 0xFFC9B5,
        ground: 0xF0C98A, shore: 0xF7DDA8, sea: 0x2C7A9B, hill: 0xD9A866,
        trees: .palm, leaf: 0x3F9E63, leafDark: 0x2E8556,
        tents: [(0xFF8A3D, 0xFFF1D6), (0xE0457B, 0xFFF1D6)], balloons: true, extra: .sunset,
        wood: 0xB5713F, board: 0xFFF1D6, rail: 0x4B2A7B, bulb: 0xFFF1B8, label: 0xFFFFFF, glow: false,
        ambient: (0xFFD9C2, 560), sun: (0xFFB37A, 900),
        swatch: (0xFF9A56, 0x4B2A7B))

    /// L'hiver, sous la neige.
    static let winter = Ambiance(
        id: "winter", fr: "Marché d'hiver", en: "Winter market",
        sky: [(0, 0x6F9CCB), (0.3, 0xA9C9E6), (0.5, 0xE4EFF9), (1, 0xE4EFF9)], stars: false, clouds: 0xFFFFFF,
        ground: 0xF4F8FF, shore: 0xDCE9F7, sea: 0x7FBBDD, hill: 0xE3ECF8,
        trees: .snowyPine, leaf: 0x2F7D5B, leafDark: 0x256B4D,
        tents: [(0xC8372F, 0xFFF7E8), (0x2F7D5B, 0xFFF7E8)], balloons: false, extra: .snow,
        wood: 0x8A5A3C, board: 0xFFF7E8, rail: 0xC8372F, bulb: 0xFFE27A, label: 0x14234B, glow: false,
        ambient: (0xE6F0FF, 700), sun: (0xFFFFFF, 760),
        swatch: (0xE4EFF9, 0xC8372F))

    /// La Lune : pas un arbre, la Terre dans le ciel.
    static let moon = Ambiance(
        id: "moon", fr: "Sur la Lune", en: "On the Moon",
        sky: [(0, 0x010207), (0.5, 0x05070F), (1, 0x05070F)], stars: true, clouds: nil,
        ground: 0xB9BDC7, shore: 0xB9BDC7, sea: 0xA9ADB8, hill: 0xA4A8B3,
        trees: .none, leaf: 0, leafDark: 0,
        tents: [], balloons: false, extra: .earth,
        wood: 0xDADDE4, board: 0xF2F4F8, rail: 0x3A4460, bulb: 0xFFFFFF, label: 0xFFFFFF, glow: false,
        ambient: (0xBFC8E0, 380), sun: (0xFFFFFF, 1250),
        swatch: (0x05070F, 0xB9BDC7))
}
