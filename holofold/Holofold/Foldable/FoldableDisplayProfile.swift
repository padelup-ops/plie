import CoreGraphics
import Foundation
import simd

// MARK: - Les écrans d'un appareil pliable
//
// Un iPhone Duo a deux écrans : un écran extérieur, visible appareil fermé, et un écran intérieur que la charnière
// traverse. Ce sont deux dalles différentes : ni la même taille, ni la même caméra en face. Rien de ce qui est
// réglé pour l'une n'est repris pour l'autre.
//
// Trois unités ne doivent jamais être confondues : les points de l'interface (SwiftUI), les points d'image de la
// dalle, et les mètres. On ne passe de l'une à l'autre que par les valeurs d'un `DisplayPanel`.

/// Sur quel écran l'app dessine.
enum DisplayRole: String, Codable, CaseIterable, Identifiable {
    /// Un appareil sans charnière : un seul écran.
    case single
    /// L'écran intérieur d'un appareil pliable, celui que la charnière traverse.
    case inner
    /// L'écran extérieur d'un appareil pliable, visible appareil fermé.
    case outer

    var id: String { rawValue }

    var name: String {
        switch self {
        case .single: return T("Écran de l'appareil", "Device display")
        case .inner: return T("Écran intérieur", "Inner display")
        case .outer: return T("Écran extérieur", "Outer display")
        }
    }
}

/// Ce que le système dit de la charnière. `absent` : l'appareil n'en a pas (ou le système n'en parle pas).
enum HingeStatus: Int, Equatable {
    case absent, unknown, closed, partiallyOpen, fullyOpen
}

/// La charnière à un instant : son état, et son angle en degrés (180 : à plat). Le système ne garantit ni la
/// cadence ni la précision de l'angle : l'état est la seule information sûre.
struct HingeReading: Equatable {
    var status = HingeStatus.absent
    var degrees: Double = 180

    static let none = HingeReading()

    var present: Bool { status != .absent }
}

/// Comment l'appareil est tenu.
enum FoldPosture: String, Equatable {
    /// Pas de charnière.
    case single
    /// Fermé : seul l'écran extérieur est visible.
    case closed
    /// Ouvert à plat.
    case open
    /// À moitié plié, le pli à l'horizontale : une moitié relevée, l'autre vers le spectateur (petit ordinateur).
    case laptop
    /// À moitié plié, le pli à la verticale : une moitié à gauche, l'autre à droite (livre).
    case book

    var name: String {
        switch self {
        case .single: return T("un seul écran", "single display")
        case .closed: return T("fermé", "closed")
        case .open: return T("ouvert à plat", "open flat")
        case .laptop: return T("à moitié plié, pli horizontal", "half folded, horizontal fold")
        case .book: return T("à moitié plié, pli vertical", "half folded, vertical fold")
        }
    }
}

/// D'où vient un chiffre. Une estimation n'est jamais présentée comme une mesure.
enum PanelSource: String, Equatable {
    /// Lu dans le profil du simulateur livré avec Xcode pour ce modèle. Pas vérifié sur un appareil réel.
    case simulatorProfile
    /// Une valeur connue pour ce modèle précis.
    case modelTable
    /// La densité habituelle de la famille d'appareils : à vérifier avec la barre de 5 cm.
    case family

    var name: String {
        switch self {
        case .simulatorProfile: return T("profil du simulateur Xcode, à vérifier sur l'appareil", "Xcode simulator profile, to be checked on the device")
        case .modelTable: return T("valeur du modèle", "model value")
        case .family: return T("densité de la famille d'appareils, à vérifier", "device family density, to be checked")
        }
    }
}

/// Une dalle : ce que l'on sait de sa taille, et d'où on le sait.
struct DisplayPanel: Equatable {
    var role: DisplayRole
    /// Les points d'image de la dalle : petit côté, grand côté.
    var pixels: SIMD2<Float>
    /// Points d'image par point d'interface, sans zoom d'affichage.
    var scale: Float
    var pixelsPerInch: Float
    var source: PanelSource

    /// La dalle en points d'interface (petit côté, grand côté), sans zoom d'affichage.
    var points: SIMD2<Float> { pixels / scale }

    /// La dalle en mètres (petit côté, grand côté).
    var meters: SIMD2<Float> { pixels / pixelsPerInch * 0.0254 }

    /// Cette zone de l'interface a-t-elle la taille de la dalle entière, tenue dans un sens ou dans l'autre ?
    func fits(_ size: CGSize, tolerance: Float = 2) -> Bool {
        let short = Float(min(size.width, size.height)), long = Float(max(size.width, size.height))
        return abs(short - points.x) <= tolerance && abs(long - points.y) <= tolerance
    }
}

/// Les dalles connues des appareils pliables.
enum FoldableCatalog {
    /// iPhone Duo. Ces valeurs sont celles du profil « iPhone Duo » du simulateur de Xcode 27.1 (identifiant de
    /// modèle iPhone19,4, densité 460 points d'image par pouce pour les deux dalles). Elles n'ont pas été
    /// vérifiées sur un appareil réel : la barre de 5 cm du réglage « taille réelle » reste le juge.
    private static let duo: [DisplayPanel] = [
        DisplayPanel(role: .outer, pixels: SIMD2<Float>(1398, 2034), scale: 3, pixelsPerInch: 460, source: .simulatorProfile),
        DisplayPanel(role: .inner, pixels: SIMD2<Float>(2007, 2853), scale: 3, pixelsPerInch: 460, source: .simulatorProfile),
    ]

    private static let known: [String: [DisplayPanel]] = ["iPhone19,4": duo]

    /// Où est le boîtier de l'objectif sur l'écran intérieur, en fractions de la fenêtre tenue en portrait (origine
    /// en haut à gauche). Relevé sur trois captures d'écran d'un iPhone Duo réel (iPhone19,4, iOS 27.2.1,
    /// 8 décembre 2026) : contre le bord gauche, dans la moitié du haut. Ce n'est pas une donnée d'Apple, et elle
    /// ne sert que si le système ne signale pas lui-même de zone masquée de ce côté ou de l'autre du pli.
    private static let lenses: [String: CGPoint] = ["iPhone19,4": CGPoint(x: 0.064, y: 0.275)]

    static func innerLens(machine: String) -> CGPoint? { lenses[machine] }

    static func panels(machine: String) -> [DisplayPanel] { known[machine] ?? [] }

    static func panel(machine: String, role: DisplayRole) -> DisplayPanel? {
        panels(machine: machine).first { $0.role == role }
    }
}

// MARK: - La calibration propre à un écran

/// Les corrections que le spectateur a faites pour UN écran. Chaque écran a les siennes ; celles de l'écran
/// intérieur ne sont jamais reprises pour l'écran extérieur, ni l'inverse.
struct DisplayCalibration: Equatable, Codable {
    /// Correction de la taille réelle (1 : la table des dalles est juste).
    var scale: Float = 1
    var flipX = false
    var flipY = false
    var swapAxes = false
    /// Correction de l'angle de la charnière, en degrés.
    var hingeTrim: Float = 0
    /// Correction de la hauteur du regard dans le coin, en degrés.
    var tiltTrim: Float = 0
    /// Pli horizontal : la caméra est-elle sur la moitié relevée (et non sur celle posée à plat) ?
    var cameraOnWall = false
    /// Pli vertical : la caméra est-elle sur l'autre moitié que celle qui montre la scène ?
    var cameraAcross = false
    /// Vrai : la place de la caméra est celle que le système signale, ou celle relevée sur ce modèle ; les deux
    /// réglages ci-dessus ne servent que si l'on ne sait rien. Faux : ils décident.
    var cameraAuto = true
    /// La distance des yeux à l'écran quand on ne la mesure pas, en mètres.
    var viewDistance: Float = 0.4

    init() {}

    /// Une calibration enregistrée par une version plus ancienne n'a pas tous les champs.
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func take<V: Decodable>(_ key: CodingKeys, _ path: WritableKeyPath<DisplayCalibration, V>) {
            if let value = try? c.decodeIfPresent(V.self, forKey: key) { self[keyPath: path] = value }
        }
        take(.scale, \.scale)
        take(.flipX, \.flipX)
        take(.flipY, \.flipY)
        take(.swapAxes, \.swapAxes)
        take(.hingeTrim, \.hingeTrim)
        take(.tiltTrim, \.tiltTrim)
        take(.cameraOnWall, \.cameraOnWall)
        take(.cameraAcross, \.cameraAcross)
        take(.cameraAuto, \.cameraAuto)
        take(.viewDistance, \.viewDistance)
    }
}

// MARK: - Les profils

/// Tout ce qui décrit l'écran en service à un instant : la dalle, la zone réellement dessinée, la projection, le
/// point de vue de repos et la calibration propre à cet écran.
protocol FoldableDisplayProfile {
    var role: DisplayRole { get }
    var posture: FoldPosture { get }
    var setup: DisplaySetup { get }
}

/// La partie commune des profils.
struct DisplaySetup: Equatable {
    /// La dalle, si elle est connue pour ce modèle.
    var panel: DisplayPanel?
    /// La zone qui montre la scène : ses points, ses points d'image, ses mètres, son orientation.
    var geometry = ScreenGeometry()
    /// La même zone dans la fenêtre, en points : ce qu'il reste une fois écartées les zones réservées et le panneau.
    var usable = CGRect.zero
    /// Les paramètres de projection : les écrans tels que la scène les voit, en mètres.
    var projection = Layout()
    /// Où se tient la caméra virtuelle quand personne n'est suivi.
    var rest = Viewpoint(turn: 0, rise: 0, distance: 0.4)
    /// Les corrections du spectateur pour cet écran.
    var calibration = DisplayCalibration()
    /// D'où vient la densité utilisée.
    var source = PanelSource.family
}

extension FoldableDisplayProfile {
    var panel: DisplayPanel? { setup.panel }
    var geometry: ScreenGeometry { setup.geometry }
    var usable: CGRect { setup.usable }
    var projection: Layout { setup.projection }
    var rest: Viewpoint { setup.rest }
    var calibration: DisplayCalibration { setup.calibration }

    /// Une ligne pour l'interface : quel écran, quelle taille, et d'où vient le chiffre.
    var summary: String {
        let g = setup.geometry
        let size = String(format: "%.1f × %.1f mm", g.size.x * 1000, g.size.y * 1000)
        return "\(role.name) · \(size) · \(setup.source.name)"
    }
}

/// Un appareil sans charnière.
struct SingleDisplayProfile: FoldableDisplayProfile, Equatable {
    let role = DisplayRole.single
    let posture = FoldPosture.single
    var setup: DisplaySetup
}

/// L'écran intérieur, ouvert à plat : une seule grande fenêtre.
struct InnerDisplayProfile: FoldableDisplayProfile, Equatable {
    let role = DisplayRole.inner
    let posture = FoldPosture.open
    var setup: DisplaySetup
}

/// L'écran extérieur, appareil fermé.
struct OuterDisplayProfile: FoldableDisplayProfile, Equatable {
    let role = DisplayRole.outer
    var posture = FoldPosture.closed
    var setup: DisplaySetup
}

/// L'écran intérieur à moitié plié : deux moitiés qui font un angle. Le pli est une limite de mise en page, pas
/// une optique : il ne sépare pas les images destinées à l'œil gauche et à l'œil droit.
struct FoldedDisplayProfile: FoldableDisplayProfile, Equatable {
    let role = DisplayRole.inner
    var posture: FoldPosture
    var setup: DisplaySetup
    /// Le pli dans la fenêtre.
    var fold: FoldLine
    /// L'angle de la charnière qui a servi au calcul, en degrés, correction du spectateur comprise.
    var hinge: Float
    /// Vrai : la scène s'étend sur les deux moitiés (l'objet tient dans le coin). Faux : elle n'en occupe qu'une.
    var spansFold: Bool
}
