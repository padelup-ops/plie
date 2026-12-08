import SwiftUI
import UIKit

// HOLOFOLD : une vitrine en relief. La caméra avant suit l'œil du spectateur et chaque écran est dessiné comme une
// vraie fenêtre (projection hors axe). Sur un iPhone Duo à moitié plié, les deux moitiés de l'écran sont deux fenêtres
// qui font un angle : l'objet tient debout dans le coin, comme un hologramme.

@main
struct HolofoldApp: App {
    @StateObject private var settings = Settings()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(settings)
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
    var exhibit = "planet"
    var welcomed = false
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

// MARK: - La taille réelle de l'écran

enum Device {
    static let machine: String = {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
    }()

    /// Les points d'image par pouce de l'écran, selon le modèle.
    static func pixelsPerInch(scale: CGFloat) -> Float {
        let pad = UIDevice.current.userInterfaceIdiom == .pad
        if pad {
            let minis = ["iPad11,1", "iPad11,2", "iPad14,1", "iPad14,2", "iPad16,1", "iPad16,2"]
            return minis.contains(machine) ? 326 : 264
        }
        if ["iPhone13,1", "iPhone14,4"].contains(machine) { return 476 }
        return scale < 2.5 ? 326 : 460
    }

    /// Combien de points de l'interface tiennent dans un mètre de cet écran : la résolution native divisée par la
    /// taille physique. Ne dépend pas du zoom d'affichage choisi dans les réglages du téléphone.
    static func pointsPerMeter(screen: UIScreen) -> Float {
        let native = Float(max(screen.nativeBounds.width, screen.nativeBounds.height))
        let points = Float(max(screen.bounds.width, screen.bounds.height))
        guard native > 0, points > 0 else { return 6040 }
        let meters = native / pixelsPerInch(scale: screen.nativeScale) * 0.0254
        return points / meters
    }
}

// MARK: - La charnière de l'iPhone Duo

/// La charnière du Duo : son angle en degrés (180 = à plat), ou `nil` sur un appareil qui n'en a pas.
struct HingeReader: ViewModifier {
    let action: (Double?) -> Void

    @ViewBuilder
    func body(content: Content) -> some View {
        #if DUO_SDK
        if #available(iOS 27.1, *) {
            content.onHingeChange { _, context in
                action(context.hinge?.angle.degrees)
            }
        } else {
            content
        }
        #else
        content
        #endif
    }
}

extension View {
    func onHinge(_ action: @escaping (Double?) -> Void) -> some View { modifier(HingeReader(action: action)) }
}
