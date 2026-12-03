import SwiftUI
import AVFoundation
import UIKit

// MARK: - Pichenette
//
// Un punching-ball de fête foraine pour le doigt. On frappe l'écran, l'accéléromètre mesure le choc (en g) : la
// poire part en arrière, le compteur monte, les ampoules s'allument jusqu'à la force mesurée ; à 10 g la cloche sonne.
// `Impact.swift` : la mesure. `Scale.swift` : l'échelle et les rangs. `Ambiance.swift` : les décors.
// `World.swift` : la scène 3D. `GameView.swift` : la partie et l'affichage.

@main
struct PichenetteApp: App {
    @State private var game = Game()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(game)
                .preferredColorScheme(.light)
                .statusBarHidden()
                .persistentSystemOverlays(.hidden)
        }
    }
}

// MARK: - Langue

enum Lang {
    static let french: Bool = (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("fr")
    static let locale = Locale(identifier: french ? "fr_FR" : "en_US")
}

func T(_ fr: String, _ en: String) -> String { Lang.french ? fr : en }

// MARK: - Couleurs et lettres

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

extension UIColor {
    /// La même couleur, plus sombre : `factor` de 0 (noir) à 1 (inchangée).
    func scaled(_ factor: CGFloat) -> UIColor {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(red: r * factor, green: g * factor, blue: b * factor, alpha: a)
    }
}

/// Les couleurs du jeu : un jouet au grand air.
enum Ink {
    static let navy = Color(hex: 0x14234B)
    static let cream = Color(hex: 0xFFF7E8)
    static let coral = Color(hex: 0xFF5A4E)
    static let sun = Color(hex: 0xFFC83D)
    static let mint = Color(hex: 0x3DD6A3)
    static let sky = Color(hex: 0x58B4F0)
}

extension Font {
    static func toy(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}

/// Un texte blanc lisible sur le ciel comme sur l'espace : un contour bleu nuit, décalé vers le bas.
struct Outlined: ViewModifier {
    var depth: CGFloat = 3
    func body(content: Content) -> some View {
        content
            .foregroundStyle(.white)
            .shadow(color: Ink.navy, radius: 0, x: 0, y: depth)
            .shadow(color: Ink.navy.opacity(0.55), radius: 6, x: 0, y: 2)
    }
}

extension View {
    func outlined(_ depth: CGFloat = 3) -> some View { modifier(Outlined(depth: depth)) }
}

/// Le bouton du jeu : une couleur pleine, une épaisseur dessous qui s'écrase quand on appuie.
struct ToyButton: ButtonStyle {
    var color: Color = Ink.coral
    var text: Color = .white
    var depth: CGFloat = 6

    func makeBody(configuration: Configuration) -> some View {
        let down = configuration.isPressed
        configuration.label
            .foregroundStyle(text)
            .padding(.horizontal, 18)
            .background(
                ZStack {
                    RoundedRectangle(cornerRadius: 22).fill(color)
                    RoundedRectangle(cornerRadius: 22)
                        .fill(LinearGradient(colors: [.white.opacity(0.3), .clear], startPoint: .top, endPoint: .center))
                    RoundedRectangle(cornerRadius: 22).strokeBorder(Ink.navy, lineWidth: 3)
                }
            )
            .offset(y: down ? depth : 0)
            .background(RoundedRectangle(cornerRadius: 22).fill(Ink.navy).offset(y: depth))
            .animation(.spring(response: 0.2, dampingFraction: 0.6), value: down)
    }
}

// MARK: - Sons et vibrations

enum Sound: String {
    case tap, thump, rise, tick, ding, bell, record, fizz

    private static var players: [Sound: AVAudioPlayer] = [:]

    private static func player(_ s: Sound) -> AVAudioPlayer? {
        if let p = players[s] { return p }
        guard let url = Bundle.main.url(forResource: s.rawValue, withExtension: "wav"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return nil }
        p.prepareToPlay()
        players[s] = p
        return p
    }

    /// Charge tous les sons d'avance : rien ne doit ralentir l'instant du coup.
    static func warmUp() {
        for s in [Sound.tap, .thump, .rise, .tick, .ding, .bell, .record, .fizz] { _ = player(s) }
    }

    static func play(_ s: Sound, volume: Float = 1) {
        guard let p = player(s) else { return }
        p.volume = volume
        p.currentTime = 0
        p.play()
    }

    static func stop(_ s: Sound) { players[s]?.stop() }
}

enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)

    static func tap() { light.impactOccurred() }

    /// Le retour du coup. Jamais pendant la mesure : la vibration fausserait l'accéléromètre.
    static func thump(_ strength: Double) { heavy.impactOccurred(intensity: CGFloat(max(0.4, min(1, strength)))) }

    /// Le compteur passe un rang.
    static func tick() { rigid.impactOccurred(intensity: 0.5) }

    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func failure() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}

// MARK: - Captures d'écran

/// Arguments de lancement pour les captures (compilation Debug) : `-shot menu|armed|flight|result|icon`,
/// `-shotG 5.2` (le choc simulé, en g), `-shotAt 0.6` (où figer le compteur, de 0 à 1) et
/// `-shotAmbiance neon` (le décor).
enum Shot {
    static var route: String? {
        #if DEBUG
        return UserDefaults.standard.string(forKey: "shot")
        #else
        return nil
        #endif
    }

    static var ambiance: String? {
        route == nil ? nil : UserDefaults.standard.string(forKey: "shotAmbiance")
    }

    static var g: Double {
        let wanted = UserDefaults.standard.double(forKey: "shotG")
        return wanted > 0 ? wanted : 5.2
    }

    static var at: Double {
        let wanted = UserDefaults.standard.double(forKey: "shotAt")
        return wanted > 0 ? min(1, wanted) : 0.6
    }
}
