import Foundation

/// Un décor du catalogue.
struct DecorEntry: Identifiable {
    let id: String
    let name: String
    /// Un symbole SF pour le représenter dans les listes.
    let symbol: String
    let access: Access
    /// L'ambiance lumineuse du décor, que l'utilisateur règle ensuite.
    let mood: RoomLight
    let make: () -> Decor
}

/// Une horloge du catalogue.
struct ClockEntry: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let access: Access
    let make: () -> ClockFace
}

/// Un effet qui fête la fin d'un minuteur : pétales, étoiles…
struct EffectEntry: Identifiable {
    let id: String
    let name: String
    let symbol: String
    let access: Access
}

/// Un pack saisonnier : ce qu'on obtient en l'achetant.
///
/// Pour ajouter un pack : écrire son décor (et, si l'on veut, son effet de fin de minuteur) dans un fichier de
/// `App/Packs/`, y déclarer un `Pack`, puis l'ajouter à `Catalog.packs`. Son produit App Store s'appelle
/// `com.padelup.foldview.pack.<id>`. Rien d'autre à toucher : les listes, la boutique et les droits suivent.
struct Pack: Identifiable {
    let id: String
    let name: String
    /// Une phrase qui donne envie.
    let blurb: String
    let symbol: String
    let decors: [DecorEntry]
    var effects: [EffectEntry] = []

    var access: Access { .pack(id) }
    var productID: String { Shop.packID(id) }
}

/// Tout ce que l'app propose.
enum Catalog {
    /// Les décors de base. Les trois premiers sont offerts.
    static let baseDecors: [DecorEntry] = [
        DecorEntry(id: "zen", name: T("Bureau zen", "Zen desk"), symbol: "leaf", access: .free,
                   mood: RoomLight(brightness: 1, warmth: 0.7, azimuth: -0.7, height: 0.9), make: { ZenDecor() }),
        DecorEntry(id: "night", name: T("Chambre de nuit", "Night bedroom"), symbol: "moon.stars", access: .free,
                   mood: RoomLight(brightness: 0.5, warmth: 0.22, azimuth: 0.55, height: 0.8), make: { NightDecor() }),
        DecorEntry(id: "studio", name: T("Scène vide", "Empty stage"), symbol: "cube", access: .free,
                   mood: RoomLight(brightness: 0.75, warmth: 0.5, azimuth: -0.55, height: 1.1), make: { StudioDecor() }),
        DecorEntry(id: "neon", name: T("Néon rétro", "Retro neon"), symbol: "bolt", access: .pro,
                   mood: RoomLight(brightness: 0.5, warmth: 0.12, azimuth: -0.35, height: 1.05), make: { NeonDecor() }),
        DecorEntry(id: "greenhouse", name: T("Serre au clair de lune", "Moonlit greenhouse"), symbol: "tree", access: .pro,
                   mood: RoomLight(brightness: 0.6, warmth: 0.08, azimuth: 1.25, height: 0.85), make: { GreenhouseDecor() }),
    ]

    /// La pièce quadrillée du prototype : elle sert à régler et à juger l'effet.
    static let grid = DecorEntry(id: "grid", name: T("Quadrillage", "Grid"), symbol: "grid", access: .free,
                                 mood: RoomLight(brightness: 1, warmth: 0.3, azimuth: 0, height: 1.2), make: { GridRoom() })

    static let packs: [Pack] = [.christmas, .halloween, .valentine]

    static var decors: [DecorEntry] { baseDecors + packs.flatMap(\.decors) + [grid] }

    static func decor(_ id: String) -> DecorEntry {
        decors.first { $0.id == id } ?? baseDecors[0]
    }

    /// Les horloges. Les deux premières sont offertes.
    static let clocks: [ClockEntry] = [
        ClockEntry(id: "flip", name: T("À volets", "Flip clock"), symbol: "rectangle.split.2x1", access: .free, make: { FlipClock() }),
        ClockEntry(id: "analog", name: T("À aiguilles", "Analog"), symbol: "clock", access: .free, make: { AnalogClock() }),
        ClockEntry(id: "neon", name: T("Néon", "Neon"), symbol: "bolt", access: .pro, make: { NeonClock() }),
        ClockEntry(id: "blocks", name: T("Chiffres en volume", "Block digits"), symbol: "cube", access: .pro, make: { BlockClock() }),
    ]

    static func clock(_ id: String) -> ClockEntry? {
        clocks.first { $0.id == id } ?? clocks.first
    }

    /// Les effets de fin de minuteur.
    static let baseEffects: [EffectEntry] = [
        EffectEntry(id: "petals", name: T("Pétales", "Petals"), symbol: "camera.macro", access: .free),
        EffectEntry(id: "stars", name: T("Étoiles", "Stars"), symbol: "sparkles", access: .free),
        EffectEntry(id: "confetti", name: T("Confettis", "Confetti"), symbol: "party.popper", access: .free),
    ]

    static var effects: [EffectEntry] { baseEffects + packs.flatMap(\.effects) }
}
