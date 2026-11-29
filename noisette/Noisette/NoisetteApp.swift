import AVFoundation
import SwiftUI
import UIKit

// MARK: - Noisette
// Un jeu d'adresse au gyroscope : on incline le téléphone comme une poêle pour faire glisser
// une noisette de beurre et napper tout le fond, le plus vite possible.

@main
struct NoisetteApp: App {
    @State private var scores = Scores()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(scores)
                .preferredColorScheme(.dark)
                .statusBarHidden()
        }
    }
}

struct RootView: View {
    @State private var playing: Int? = Shot.startLevel

    var body: some View {
        ZStack {
            if let index = playing, index < Levels.all.count {
                GameView(level: Levels.all[index], index: index,
                         onExit: { playing = nil },
                         onNext: index + 1 < Levels.all.count ? { playing = index + 1 } : nil)
                    .id(index)
                    .transition(.opacity)
            } else {
                MenuView(onPlay: { playing = $0 })
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: playing)
    }
}

// MARK: - Langue, couleurs, typo

enum Lang {
    static let french: Bool = (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("fr")
}

func T(_ fr: String, _ en: String) -> String { Lang.french ? fr : en }

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }

    /// Couleur écrite « RRGGBB » dans Levels.json.
    init(code: String, opacity: Double = 1) {
        self.init(hex: UInt32(code, radix: 16) ?? 0x808080, opacity: opacity)
    }
}

/// Les couleurs du jeu : une cuisinière sombre, du beurre doré.
enum Ink {
    static let stove = Color(hex: 0x17181B)
    static let stoveLight = Color(hex: 0x2A2D33)
    static let card = Color(hex: 0x24262B)
    static let line = Color(hex: 0x3A3D44)
    static let cream = Color(hex: 0xFFF6DE)
    static let dim = Color(hex: 0xA9A498)
    static let butter = Color(hex: 0xFFD75E)
    static let butterDeep = Color(hex: 0xE5A823)
    static let flame = Color(hex: 0x4AA8FF)
    static let hint = Color(hex: 0xFF4D7A)
    static let night = Color(hex: 0x2A1E05)
}

extension Font {
    static func round(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

/// Le bouton principal : une plaquette de beurre.
struct ButterButton: ButtonStyle {
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.round(18))
            .foregroundStyle(filled ? Ink.night : Ink.cream)
            .padding(.horizontal, 20)
            .frame(minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(filled ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFFE98A), Ink.butter], startPoint: .top, endPoint: .bottom))
                                 : AnyShapeStyle(Color.white.opacity(0.09)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(filled ? Color.white.opacity(0.35) : Color.white.opacity(0.14), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Un bouton rond avec un symbole (retour, recommencer).
struct RoundIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(Ink.cream)
            .frame(width: 44, height: 44)
            .background(Circle().fill(Color.white.opacity(0.1)))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
    }
}

/// Trois étoiles, pleines ou vides.
struct Stars: View {
    let count: Int
    var size: CGFloat = 14

    var body: some View {
        HStack(spacing: size * 0.18) {
            ForEach(0..<3, id: \.self) { k in
                Image(systemName: k < count ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(k < count ? Ink.butter : Color.white.opacity(0.22))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("\(count) étoiles sur 3", "\(count) of 3 stars"))
    }
}

func clockText(_ seconds: Double) -> String {
    seconds.formatted(.number.precision(.fractionLength(2)))
}

// MARK: - Les records

/// Le meilleur temps de chaque poêle, gardé sur l'appareil.
@Observable
final class Scores {
    private static let key = "noisette.best"
    private(set) var best: [String: Double] = [:]

    init() {
        if Shot.route != nil {
            // Captures d'écran : une progression d'exemple, jamais enregistrée.
            for (k, level) in Levels.all.prefix(7).enumerated() {
                best[level.id] = k % 3 == 0 ? level.gold - 2.4 : (k % 3 == 1 ? level.gold - 0.7 : level.silver - 3.1)
            }
        } else if let saved = UserDefaults.standard.dictionary(forKey: Scores.key) as? [String: Double] {
            best = saved
        }
    }

    func stars(_ level: Level) -> Int {
        guard let time = best[level.id] else { return 0 }
        return level.stars(for: time)
    }

    var totalStars: Int { Levels.all.reduce(0) { $0 + stars($1) } }

    /// Une poêle s'ouvre quand la précédente est terminée.
    func unlocked(_ index: Int) -> Bool {
        index == 0 || (index - 1 < Levels.all.count && best[Levels.all[index - 1].id] != nil)
    }

    func record(_ level: Level, time: Double) {
        if let old = best[level.id], old <= time { return }
        best[level.id] = time
        if Shot.route == nil { UserDefaults.standard.set(best, forKey: Scores.key) }
    }
}

// MARK: - Sons et vibrations

enum Sound: String {
    case tap, tock, win, sizzle

    private static var players: [Sound: AVAudioPlayer] = [:]
    private static var loopPlayer: AVAudioPlayer?

    private static func player(_ s: Sound) -> AVAudioPlayer? {
        if let p = players[s] { return p }
        guard let url = Bundle.main.url(forResource: s.rawValue, withExtension: "wav"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return nil }
        p.prepareToPlay()
        players[s] = p
        return p
    }

    static func play(_ s: Sound, volume: Float = 1) {
        guard let p = player(s) else { return }
        p.volume = volume
        p.currentTime = 0
        p.play()
    }

    /// Le grésillement tourne en boucle ; son volume suit la vitesse du beurre.
    static func startSizzle() {
        guard loopPlayer == nil, let url = Bundle.main.url(forResource: Sound.sizzle.rawValue, withExtension: "wav"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return }
        p.numberOfLoops = -1
        p.volume = 0
        p.play()
        loopPlayer = p
    }

    static func sizzle(_ volume: Float) {
        loopPlayer?.volume = volume
    }

    static func stopSizzle() {
        loopPlayer?.stop()
        loopPlayer = nil
    }
}

enum Haptics {
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)

    static func tap() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func bump(_ strength: Double) {
        if strength > 1.1 { rigid.impactOccurred(intensity: CGFloat(min(1, strength / 2.2))) }
        else { soft.impactOccurred(intensity: CGFloat(min(1, 0.35 + strength / 2))) }
    }
    static func success() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

// MARK: - Captures d'écran

/// Arguments de lancement des captures : `-shot menu|ready|play|win` et `-shotLevel 3` (numéro de la poêle, à partir de 1).
enum Shot {
    static let route: String? = UserDefaults.standard.string(forKey: "shot")

    static var startLevel: Int? {
        guard let route, route != "menu" else { return nil }
        let wanted = UserDefaults.standard.integer(forKey: "shotLevel")
        return max(0, min(Levels.all.count - 1, (wanted == 0 ? 1 : wanted) - 1))
    }
}
