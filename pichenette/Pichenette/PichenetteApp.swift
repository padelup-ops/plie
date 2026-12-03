import SwiftUI
import AVFoundation
import AudioToolbox
import CoreHaptics
import UIKit

// MARK: - Punching (nom de code : Pichenette)
//
// Une machine à coup de poing pour le doigt. Une partie, c'est trois coups : le bouton fait descendre la poire,
// on frappe l'écran, l'accéléromètre mesure le choc (en g) ; la poire repart s'accrocher, le compteur monte, les
// ampoules s'allument jusqu'au score ; à 999 la cloche sonne. Le meilleur des trois coups est retenu.
// `Impact.swift` : la mesure. `Scale.swift` : l'échelle et les rangs. `Ambiance.swift` : les décors.
// `World.swift` : la scène 3D. `GameView.swift` : la partie et l'affichage.
// `Ads.swift` : la publicité entre deux parties. `Shop.swift` : Punching Pro, l'achat qui la retire.

@main
struct PichenetteApp: App {
    @State private var game = Game()
    @State private var shop = Shop()
    @State private var ads = Ads()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(game)
                .environment(shop)
                .environment(ads)
                .preferredColorScheme(.dark)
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

/// Les couleurs de l'interface : du noir, du blanc, une braise.
enum Ink {
    static let panel = Color(hex: 0x12141A)
    static let line = Color.white.opacity(0.18)
    static let dim = Color.white.opacity(0.66)
    static let ember = Color(hex: 0xFF4A26)
    static let gold = Color(hex: 0xFFC43D)
}

extension Font {
    /// Les gros titres et les chiffres : serrés, gras, penchés, comme sur une affiche de combat.
    static func punch(_ size: CGFloat) -> Font {
        .system(size: size, weight: .black).width(.condensed).italic()
    }
}

/// Un texte blanc posé sur la scène : une ombre noire le détache du décor.
struct OnScene: ViewModifier {
    func body(content: Content) -> some View {
        content
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.85), radius: 6, y: 2)
    }
}

extension View {
    func onScene() -> some View { modifier(OnScene()) }
}

/// Le bouton du jeu : un aplat franc, qui s'enfonce à peine quand on appuie.
struct PunchButton: ButtonStyle {
    var fill: Color = Ink.ember
    var border = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .background(RoundedRectangle(cornerRadius: 14).fill(fill))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Ink.line, lineWidth: border ? 1 : 0))
            .brightness(configuration.isPressed ? -0.12 : 0)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - Sons et vibrations

enum Sound: String {
    case tap, thump, drop, rise, tick, ding, bell, record, fizz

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
        for s in [Sound.tap, .thump, .drop, .rise, .tick, .ding, .bell, .record, .fizz] { _ = player(s) }
    }

    static func play(_ s: Sound, volume: Float = 1) {
        guard let p = player(s) else { return }
        p.volume = volume
        p.currentTime = 0
        p.play()
    }

    static func stop(_ s: Sound) { players[s]?.stop() }
}

/// Les vibrations du jeu, jouées par le moteur haptique de l'iPhone : le loquet et la chute de la poire, le coup,
/// le grondement qui monte avec le score, le claquement de chaque rang, la cloche.
/// Rien ne vibre pendant la mesure : une vibration fausserait l'accéléromètre.
enum Haptics {
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static var engine: CHHapticEngine?
    private static var rumble: CHHapticPatternPlayer?

    /// Prépare le moteur d'avance : rien ne doit ralentir l'instant du coup.
    static func warmUp() {
        guard engine == nil, CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        engine = try? CHHapticEngine()
        engine?.playsHapticsOnly = true
        engine?.isAutoShutdownEnabled = true
        engine?.resetHandler = { try? Haptics.engine?.start() }
        try? engine?.start()
    }

    /// Un choc bref : `strength` de 0 à 1, `sharp` de 0 (sourd) à 1 (sec), à l'instant `at` du motif.
    private static func knock(_ strength: Double, sharp: Double, at time: TimeInterval = 0) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(max(0, min(1, strength)))),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharp)),
        ], relativeTime: time)
    }

    /// Un grondement qui dure.
    private static func hum(_ strength: Double, sharp: Double, at time: TimeInterval = 0, for duration: TimeInterval) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(max(0, min(1, strength)))),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharp)),
        ], relativeTime: time, duration: duration)
    }

    /// Joue un motif. Rend son lecteur, ou rien si l'appareil n'a pas de moteur haptique.
    @discardableResult
    private static func play(_ events: [CHHapticEvent], curves: [CHHapticParameterCurve] = []) -> CHHapticPatternPlayer? {
        guard let engine else { return nil }
        do {
            try engine.start()
            let player = try engine.makePlayer(with: CHHapticPattern(events: events, parameterCurves: curves))
            try player.start(atTime: CHHapticTimeImmediate)
            return player
        } catch {
            return nil
        }
    }

    static func tap() { light.impactOccurred() }

    /// Le bouton de la borne : le loquet claque, puis la poire tombe et se tend au bout de son bras.
    /// Tout est fini bien avant qu'on puisse frapper.
    static func drop() {
        if play([knock(0.6, sharp: 0.9), knock(1, sharp: 0.2, at: 0.28), hum(0.5, sharp: 0.1, at: 0.28, for: 0.12), knock(0.4, sharp: 0.3, at: 0.6)]) == nil {
            heavy.impactOccurred(intensity: 0.7)
        }
    }

    /// Le retour du coup : un choc, puis sa queue. Jamais pendant la mesure.
    static func thump(_ strength: Double) {
        let force = max(0.4, min(1, strength))
        if play([knock(force, sharp: 0.5), hum(force * 0.8, sharp: 0.2, at: 0.02, for: 0.16)]) == nil {
            heavy.impactOccurred(intensity: CGFloat(force))
        }
    }

    /// Le compteur monte : un grondement qui enfle et s'aiguise pendant `duration`, d'autant plus fort que le
    /// score est haut (`strength`, de 0 à 1).
    static func rise(for duration: TimeInterval, strength: Double) {
        let top = Float(max(0.35, min(1, strength)))
        let swell = CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [
            CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: 0.2),
            CHHapticParameterCurve.ControlPoint(relativeTime: duration, value: top),
        ], relativeTime: 0.2)
        let edge = CHHapticParameterCurve(parameterID: .hapticSharpnessControl, controlPoints: [
            CHHapticParameterCurve.ControlPoint(relativeTime: 0, value: -0.3),
            CHHapticParameterCurve.ControlPoint(relativeTime: duration, value: 0.4),
        ], relativeTime: 0.2)
        rumble = play([hum(1, sharp: 0.4, at: 0.2, for: duration)], curves: [swell, edge])
    }

    /// Le compteur s'arrête : le grondement se tait.
    static func settle() {
        try? rumble?.stop(atTime: CHHapticTimeImmediate)
        rumble = nil
    }

    /// Le compteur passe un rang.
    static func tick() {
        if play([knock(0.7, sharp: 0.9)]) == nil { rigid.impactOccurred(intensity: 0.5) }
    }

    /// Le compteur est arrivé : un coup franc, d'autant plus fort que le score est haut.
    static func land(_ strength: Double) {
        if play([knock(max(0.5, strength), sharp: 0.6), hum(0.4, sharp: 0.2, at: 0.02, for: 0.1)]) == nil {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    /// Record battu : trois coups qui montent.
    static func record() {
        if play([knock(0.6, sharp: 0.5), knock(0.8, sharp: 0.7, at: 0.11), knock(1, sharp: 0.9, at: 0.22), hum(0.7, sharp: 0.5, at: 0.24, for: 0.35)]) == nil {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        }
    }

    /// La cloche : le téléphone vibre pour de bon, et le battant cogne huit fois par-dessus.
    static func bell() {
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
        var events = [hum(1, sharp: 0.3, for: 1.4)]
        for k in 0..<8 { events.append(knock(1, sharp: 0.9, at: Double(k) * 0.16)) }
        play(events)
    }

    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
    static func failure() { UINotificationFeedbackGenerator().notificationOccurred(.error) }
}

// MARK: - Captures d'écran

/// Arguments de lancement pour les captures (compilation Debug) : `-shot menu|waiting|armed|flight|result|final|icon`,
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
