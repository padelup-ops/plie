import SwiftUI
import UIKit

// HOLOFOLD : une vitrine en relief. La caméra avant suit l'œil du spectateur et chaque écran est dessiné comme une
// vraie fenêtre (projection hors axe). Sur un iPhone Duo à moitié plié, les deux moitiés de l'écran sont deux fenêtres
// qui font un angle : l'objet tient debout dans le coin, comme un hologramme.

@main
struct HolofoldApp: App {
    @StateObject private var settings = Settings()
    /// Le chef d'orchestre appartient à l'app, pas à une fenêtre : si le système remplace la fenêtre en passant
    /// d'un écran à l'autre, la scène, l'objet exposé et sa rotation restent ce qu'ils étaient.
    @StateObject private var show = Showcase()
    @StateObject private var shop = Shop()

    var body: some Scene {
        WindowGroup {
            RootView(show: show)
                .environmentObject(settings)
                .environmentObject(shop)
                .task { await shop.start() }
                .preferredColorScheme(.dark)
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        }
    }
}

// MARK: - Les langues

/// Le français et l'anglais sont écrits dans le code ; les autres langues viennent de Strings.json (clé : la phrase anglaise).
enum Lang {
    static let others = ["es", "de", "it", "pt", "ja", "ko", "zh-Hans", "zh-Hant", "ru", "ar", "hi", "id", "tr"]

    static let code: String = {
        let first = (Locale.preferredLanguages.first ?? "en").lowercased()
        if first.hasPrefix("zh") {
            return first.contains("hant") || first.contains("-tw") || first.contains("-hk") || first.contains("-mo") ? "zh-Hant" : "zh-Hans"
        }
        let two = String(first.prefix(2))
        return two == "fr" || two == "en" || others.contains(two) ? two : "en"
    }()

    private static let table: [String: String] = {
        guard code != "fr", code != "en",
              let url = Bundle.main.url(forResource: "Strings", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let all = try? JSONDecoder().decode([String: [String: String]].self, from: data) else { return [:] }
        return all[code] ?? [:]
    }()

    static func other(_ english: String) -> String { table[english] ?? english }
}

func T(_ fr: String, _ en: String) -> String {
    switch Lang.code {
    case "fr": return fr
    case "en": return en
    default: return Lang.other(en)
    }
}

/// Une phrase à trous : chaque `%@` est remplacé, dans l'ordre, par un des mots donnés.
func TF(_ fr: String, _ en: String, _ words: String...) -> String {
    var text = T(fr, en)
    for word in words {
        guard let hole = text.range(of: "%@") else { break }
        text.replaceSubrange(hole, with: word)
    }
    return text
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }
}

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

// MARK: - Les réglages

/// Tout ce que le spectateur peut régler. Gardé d'un lancement à l'autre.
struct Tuning: Equatable, Codable {
    /// 1 : la perspective suit la tête exactement. Moins : effet plus doux. Plus : effet exagéré.
    var sensitivity: Float = 1
    /// De 0 (vif, un peu tremblant) à 1 (très calme, un peu en retard).
    var smoothing: Float = 0.5
    /// La profondeur de la pièce derrière la vitre, en mètres.
    var roomDepth: Float = 0.22
    /// La largeur du cadre noir, en mètres.
    var frame: Float = 0.003
    /// L'œil suivi : 0 les deux (le milieu), 1 le gauche, 2 le droit.
    var eye = 0
    /// L'écran reste allumé : 0 pendant la charge, 1 toujours, 2 jamais.
    var awake = 0
    /// Correction de l'angle de la charnière, en degrés.
    var hingeTrim: Float = 0
    /// Correction de la hauteur du regard dans le coin, en degrés.
    var tiltTrim: Float = 0
    /// Correction de la taille réelle de l'écran (1 : la table des appareils est juste).
    var scale: Float = 1
    var flipX = false
    var flipY = false
    var swapAxes = false
    /// Sur l'iPhone Duo plié : la caméra avant est-elle sur la moitié relevée (et non sur celle posée à plat) ?
    var cameraOnWall = false
    /// Sur l'iPhone Duo plié comme un livre : la caméra est-elle sur l'autre moitié que celle qui montre la scène ?
    var cameraAcross = false
    /// Vrai (par défaut) : la place de la caméra est celle que le système signale, ou celle relevée sur ce modèle ;
    /// les deux réglages ci-dessus ne servent que si l'on ne sait rien. Faux : ils décident.
    var cameraAuto = true
    /// Les corrections ci-dessus (taille réelle, pli, axes, caméra, distance de vue) sont celles de l'écran en
    /// service, dont voici le nom (`DisplayRole`). Celles des autres écrans de l'appareil attendent dans
    /// `displays` : chaque écran a les siennes, aucun n'hérite de celles d'un autre.
    var calibrationRole = DisplayRole.single.rawValue
    var displays: [String: DisplayCalibration] = [:]
    /// Sur l'écran intérieur d'un appareil pliable : le panneau de commandes est-il montré à côté de la scène ?
    var studioPanel = true
    /// Plié comme un livre : de quel côté va la scène (0 automatique, 1 à gauche, 2 à droite).
    var bookSide = 0
    var exhibit = Gallery.first
    var welcomed = false
    /// Le tutoriel des gestes a-t-il déjà été montré ?
    var tutored = false
    /// Les sons des objets animés (le rugissement, les pas). Le bouton silencieux de l'appareil les coupe aussi.
    var sound = true
    /// Le décor de l'écran plié en équerre : 0 un semis de points posé sur les deux moitiés, 1 la pièce en retrait.
    var cornerDecor = 0
    /// Dans le coin à points : le grossissement de l'objet (1 : il remplit le coin).
    var cornerZoom: Float = 1
    /// L'objet tourne tout seul sur lui-même. Le tourner du doigt sur le demi-cercle l'arrête.
    var autoSpin = true
    /// Les gestes de la main devant l'écran, vus par la caméra avant : un balayage change d'hologramme, un
    /// mouvement lent le fait tourner.
    var hands = true
    /// Qui cherche la main dans l'image : 0 Vision (Apple), 1 les modèles de MediaPipe passés par Core ML, à
    /// l'essai. Dans les deux cas, tout se calcule sur l'appareil.
    var handEngine = 0

    // Le relief
    /// Faux : la caméra n'est pas utilisée, la vue reste au point de vue par défaut.
    var tracking = true
    /// Faux : la tête est suivie, mais la perspective ne la suit pas.
    var dynamic = true
    /// Le mode de rendu (`RenderMode`) : 0 perspective dynamique, 1 côte à côte, 2 anaglyphe, 3 film lenticulaire.
    var mode = 0
    /// La profondeur de la scène le long de l'axe de l'écran (1 : grandeur nature).
    var depthIntensity: Float = 1
    /// L'écart des deux caméras par rapport à l'écart des yeux (1 : relief naturel).
    var interocular: Float = 1
    /// De combien l'objet est avancé vers le spectateur, en mètres.
    var convergence: Float = 0
    /// La distance des yeux à l'écran quand on ne la mesure pas, en mètres.
    var viewDistance: Float = 0.4
    /// La disparité la plus grande tolérée, en degrés.
    var maxParallax: Float = 2
    /// L'écart des yeux du spectateur, en mètres.
    var ipd: Float = 0.063
    /// Vrai : on se fie à la position nominale de l'objectif plutôt qu'au recentrage d'un toucher.
    var anchored = false
    var swapEyes = false
    /// Côte à côte : 0 deux fenêtres (visionneuse, vision libre), 1 image comprimée (téléviseur 3D).
    var sbsFormat = 0
    /// Côte à côte : l'écart ajouté entre les centres des deux images, en mètres.
    var sbsSeparation: Float = 0
    /// Anaglyphe : 0 couleurs, 1 gris.
    var anaglyph = 0
    /// Film lenticulaire : lentilles par pouce, distance des lentilles aux points de l'écran (mètres), décalage de pose.
    var lensLPI: Float = 60
    var lensGap: Float = 0.0005
    var lensPhase: Float = 0
    /// Le panneau de diagnostic par-dessus la scène.
    var diagnostics = false
    /// Un scénario de visage simulé (voir `SimulatedFaceProvider.Script`), ou rien pour suivre le vrai visage.
    var simulation = ""
}

extension Tuning {
    /// Les réglages enregistrés par une version plus ancienne n'ont pas tous les champs : ceux qui manquent
    /// prennent leur valeur par défaut, les autres sont conservés.
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func take<V: Decodable>(_ key: CodingKeys, _ path: WritableKeyPath<Tuning, V>) {
            if let value = try? c.decodeIfPresent(V.self, forKey: key) { self[keyPath: path] = value }
        }
        take(.sensitivity, \.sensitivity)
        take(.smoothing, \.smoothing)
        take(.roomDepth, \.roomDepth)
        take(.frame, \.frame)
        take(.eye, \.eye)
        take(.awake, \.awake)
        take(.hingeTrim, \.hingeTrim)
        take(.tiltTrim, \.tiltTrim)
        take(.scale, \.scale)
        take(.flipX, \.flipX)
        take(.flipY, \.flipY)
        take(.swapAxes, \.swapAxes)
        take(.cameraOnWall, \.cameraOnWall)
        take(.cameraAcross, \.cameraAcross)
        take(.cameraAuto, \.cameraAuto)
        take(.calibrationRole, \.calibrationRole)
        take(.displays, \.displays)
        take(.studioPanel, \.studioPanel)
        take(.bookSide, \.bookSide)
        take(.exhibit, \.exhibit)
        take(.welcomed, \.welcomed)
        take(.tutored, \.tutored)
        take(.sound, \.sound)
        take(.cornerDecor, \.cornerDecor)
        take(.cornerZoom, \.cornerZoom)
        take(.autoSpin, \.autoSpin)
        take(.hands, \.hands)
        take(.handEngine, \.handEngine)
        take(.tracking, \.tracking)
        take(.dynamic, \.dynamic)
        take(.mode, \.mode)
        take(.depthIntensity, \.depthIntensity)
        take(.interocular, \.interocular)
        take(.convergence, \.convergence)
        take(.viewDistance, \.viewDistance)
        take(.maxParallax, \.maxParallax)
        take(.ipd, \.ipd)
        take(.anchored, \.anchored)
        take(.swapEyes, \.swapEyes)
        take(.sbsFormat, \.sbsFormat)
        take(.sbsSeparation, \.sbsSeparation)
        take(.anaglyph, \.anaglyph)
        take(.lensLPI, \.lensLPI)
        take(.lensGap, \.lensGap)
        take(.lensPhase, \.lensPhase)
        take(.diagnostics, \.diagnostics)
        take(.simulation, \.simulation)
    }
}

final class Settings: ObservableObject {
    private static let key = "holofold.tuning"

    @Published var tuning: Tuning {
        didSet {
            guard tuning != oldValue, let data = try? JSONEncoder().encode(tuning) else { return }
            UserDefaults.standard.set(data, forKey: Settings.key)
        }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: Settings.key),
           let saved = try? JSONDecoder().decode(Tuning.self, from: data) {
            tuning = saved
        } else {
            tuning = Tuning()
        }
    }
}

// MARK: - La charnière de l'iPhone Duo

/// La charnière du Duo, telle que le système la décrit (`onHingeChange`, iOS 27.1) : son état (fermée, à moitié
/// ouverte, ouverte à fond) et son angle en degrés (180 = à plat). Sur un appareil qui n'en a pas, ou sur un
/// système plus ancien, rien n'est signalé et l'app se comporte comme sur un écran ordinaire.
struct HingeReader: ViewModifier {
    let action: (HingeReading) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, context in
                action(HingeReader.reading(context.hinge))
            }
        } else {
            content
        }
        #else
        content
        #endif
    }

    #if DUO_SDK
    @available(iOS 27.1, *)
    static func reading(_ hinge: DeviceHinge?) -> HingeReading {
        guard let hinge else { return .none }
        let status: HingeStatus
        if hinge.status == .closed {
            status = .closed
        } else if hinge.status == .partiallyOpen {
            status = .partiallyOpen
        } else if hinge.status == .fullyOpen {
            status = .fullyOpen
        } else {
            status = .unknown
        }
        return HingeReading(status: status, degrees: hinge.angle.degrees)
    }
    #endif
}

extension View {
    func onHinge(_ action: @escaping (HingeReading) -> Void) -> some View { modifier(HingeReader(action: action)) }
}

// MARK: - La fenêtre et ses zones réservées

/// Lit ce que le système dit de la fenêtre : sa taille, ses marges, et les zones qu'il réserve (le pli, les
/// éléments qui masquent l'écran). Les zones viennent de `GeometryProxy.reservedRegions` (iOS 27.1) ; avant, ou
/// sur un appareil sans pli, il n'y en a pas.
enum FoldSurfaceReader {
    static func surface(_ proxy: GeometryProxy, rightToLeft: Bool) -> FoldSurface {
        var surface = FoldSurface()
        surface.size = proxy.size
        let insets = proxy.safeAreaInsets
        surface.safeArea = UIEdgeInsets(top: insets.top, left: rightToLeft ? insets.trailing : insets.leading,
                                        bottom: insets.bottom, right: rightToLeft ? insets.leading : insets.trailing)
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            // Les zones inactives sont demandées aussi : appareil à plat, le pli ne sépare rien, mais on sait où il est.
            let divisions = proxy.reservedRegions(kind: .division, options: [.includeInactive], layoutDirectionBehavior: .fixed)
            surface.division = divisions.first.map(zone)
            surface.occlusions = proxy.reservedRegions(kind: .occlusion, options: [], layoutDirectionBehavior: .fixed).map(zone)
        }
        #endif
        return surface
    }

    #if DUO_SDK
    @available(iOS 27.1, *)
    private static func zone(_ region: ReservedRegion) -> ReservedZone {
        let m = region.margins
        return ReservedZone(frame: region.frame,
                            margins: UIEdgeInsets(top: m.top, left: m.leading, bottom: m.bottom, right: m.trailing),
                            active: region.isActive)
    }
    #endif
}
