import Foundation
import CoreGraphics

// MARK: - Les ambiances
//
// Le jeu est le même partout : seul le lieu change. Une ambiance, c'est un lieu sombre (ses murs ou son ciel,
// son sol, ce qui traîne autour), trois lumières et les couleurs de la borne. `World.build()` lit ces réglages.

struct Ambiance: Identifiable, Equatable {
    enum Place: Equatable { case gym, arcade, fair, roof, depot }

    let id: String
    let fr: String
    let en: String
    var name: String { T(fr, en) }

    let place: Place
    /// Le ciel, du haut de l'écran (0) au bas (1), pour les lieux en plein air ; sinon le noir derrière les murs.
    let sky: [(CGFloat, UInt32)]
    let stars: Bool
    /// La teinte du mur du fond (les lieux fermés).
    let wall: UInt32
    let floor: UInt32
    /// Le sol : de 0 (un miroir) à 1 (mat).
    let rough: CGFloat

    /// La borne : sa laque, le cuir de la poire, la couleur de son afficheur et de ses étincelles.
    let cabinet: UInt32
    let leather: UInt32
    let accent: UInt32
    /// Les néons qui cerclent la borne : à la couleur de l'afficheur, sauf sur la borne rouge de la salle de
    /// boxe, où un néon rouge ne se verrait pas : là ils sont d'un blanc chaud.
    var neon: UInt32 { place == .gym ? 0xFFE2B0 : accent }
    /// Le nom du jeu sur l'enseigne du fronton, et le cœur de ses flammes : un jaune de fête foraine là où
    /// l'afficheur est rouge, sinon la couleur de l'afficheur.
    var sign: UInt32 { place == .gym || place == .fair ? 0xFFE23A : accent }

    /// Le projecteur au-dessus de la borne, puis les deux lumières de côté.
    let key: (UInt32, CGFloat)
    let left: (UInt32, CGFloat)
    let right: (UInt32, CGFloat)
    let ambient: (UInt32, CGFloat)

    /// Deux couleurs pour la pastille du menu.
    let swatch: (UInt32, UInt32)

    static func == (a: Ambiance, b: Ambiance) -> Bool { a.id == b.id }

    static let all: [Ambiance] = [gym, arcade, fair, roof, depot]

    static func named(_ id: String?) -> Ambiance { all.first { $0.id == id } ?? gym }

    /// Une salle de boxe : un mur de briques, des sacs de frappe, des lampes d'atelier.
    static let gym = Ambiance(
        id: "gym", fr: "Salle de boxe", en: "Boxing gym", place: .gym,
        sky: [(0, 0x0B0907), (1, 0x0B0907)], stars: false,
        wall: 0x6E3626, floor: 0x2A2622, rough: 0.7,
        cabinet: 0xB3161B, leather: 0xB01E1E, accent: 0xFF2A1A,
        key: (0xFFE2B8, 2000), left: (0xFF8A3D, 500), right: (0x3D8BFF, 350), ambient: (0xFFE8D0, 160),
        swatch: (0x6E3626, 0xFF2A1A))

    /// Une salle d'arcade : des tubes de néon et des bornes allumées.
    static let arcade = Ambiance(
        id: "arcade", fr: "Salle d'arcade", en: "Arcade", place: .arcade,
        sky: [(0, 0x05040D), (1, 0x05040D)], stars: false,
        wall: 0x14102E, floor: 0x0D0C18, rough: 0.28,
        cabinet: 0x2A1B6B, leather: 0xD01A3A, accent: 0x29E7FF,
        key: (0xE8E4FF, 1500), left: (0xFF2E93, 900), right: (0x29E7FF, 800), ambient: (0x8E8BFF, 140),
        swatch: (0x29E7FF, 0xFF2E93))

    /// La fête foraine, la nuit : la grande roue et les guirlandes.
    static let fair = Ambiance(
        id: "fair", fr: "Fête foraine, la nuit", en: "Funfair by night", place: .fair,
        sky: [(0, 0x04051A), (0.35, 0x131040), (0.5, 0x3A1D55), (1, 0x3A1D55)], stars: true,
        wall: 0, floor: 0x1B1C22, rough: 0.6,
        cabinet: 0xC98A12, leather: 0xB01E1E, accent: 0xFF3B2E,
        key: (0xFFE9C2, 1800), left: (0xFFB347, 700), right: (0xFF4F9A, 500), ambient: (0xB9B5FF, 170),
        swatch: (0x131040, 0xFFC43D))

    /// Un toit, la ville derrière.
    static let roof = Ambiance(
        id: "roof", fr: "Toit de la ville", en: "City rooftop", place: .roof,
        sky: [(0, 0x02040C), (0.38, 0x0A1630), (0.5, 0x22335C), (1, 0x22335C)], stars: true,
        wall: 0x3A3F4A, floor: 0x1A1D24, rough: 0.55,
        cabinet: 0x1F232C, leather: 0xB01E24, accent: 0xFF8A1F,
        key: (0xDCE8FF, 1700), left: (0x4F8CFF, 700), right: (0xFF8A1F, 600), ambient: (0x9DB6FF, 180),
        swatch: (0x0A1630, 0xFF8A1F))

    /// Un entrepôt : du béton, des caisses, des tubes au plafond.
    static let depot = Ambiance(
        id: "depot", fr: "Entrepôt", en: "Warehouse", place: .depot,
        sky: [(0, 0x08090A), (1, 0x08090A)], stars: false,
        wall: 0x4A4E55, floor: 0x25272B, rough: 0.65,
        cabinet: 0x1E4D36, leather: 0xA81C1C, accent: 0xB6FF3D,
        key: (0xEAF6FF, 2000), left: (0xB6FF3D, 350), right: (0xFFFFFF, 400), ambient: (0xDDEBFF, 170),
        swatch: (0x4A4E55, 0xB6FF3D))
}
