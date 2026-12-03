import AVFoundation
import SwiftUI
import UIKit

// MARK: - Lucarne
// Tu es le ballon. Donne des coups de doigt pour rouler, touche pour sauter, esquive les tacles et va te loger dans le but
// tout seul. À chaque but, l'équipe d'en face se renforce. La partie s'arrête quand le ballon sort du terrain.

@main
struct LucarneApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var scores = Scores()
    @State private var shop = Shop()
    @State private var ads = Ads()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(scores)
                .environment(shop)
                .environment(ads)
                .preferredColorScheme(.dark)
                .statusBarHidden()
        }
    }
}

/// L'iPhone reste debout ; l'iPad tourne librement.
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        UIDevice.current.userInterfaceIdiom == .pad ? .all : .portrait
    }
}

struct RootView: View {
    @Environment(Scores.self) private var scores
    @Environment(Shop.self) private var shop
    @Environment(Ads.self) private var ads
    @State private var playing = ["ready", "play", "aim", "over", "tuto", "film"].contains(Shot.route ?? "")
    /// La partie commence par le tutoriel : la toute première fois, ou quand on le redemande.
    @State private var teach = Shot.route == "tuto"

    var body: some View {
        ZStack {
            if playing {
                GameView(sport: scores.sport, teach: teach, onExit: { playing = false })
                    .transition(.opacity)
            } else {
                MenuView(onPlay: {
                    teach = !scores.taught
                    playing = true
                }, onLearn: {
                    teach = true
                    playing = true
                })
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: playing)
        .task {
            // Au lancement : ce que le joueur possède, puis (sans Lucarne Pro) ses choix de publicité, une fois l'accueil affiché.
            await shop.start()
            try? await Task.sleep(nanoseconds: 800_000_000)
            await ads.prepare(pro: shop.owned)
        }
    }
}

// MARK: - Langue, couleurs, typo

/// La langue du jeu : français ou anglais. Les textes sont écrits dans le code : `T("Rejouer", "Again")`.
enum Lang {
    static let code: String = (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("fr") ? "fr" : "en"

    /// Un texte qui a ses deux versions dans une liste (nom d'une équipe, d'un ballon).
    static func text(_ fr: String, _ en: String) -> String { code == "fr" ? fr : en }
}

/// Le texte dans la langue du jeu.
func T(_ fr: String, _ en: String) -> String { Lang.code == "fr" ? fr : en }

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }

}

/// Les couleurs du jeu : la nuit d'un stade, le vert de la pelouse, le jaune des projecteurs.
enum Ink {
    static let night = Color(hex: 0x0B1410)
    static let deep = Color(hex: 0x10201A)
    static let card = Color(hex: 0x16291F)
    static let line = Color(hex: 0x2C4A3A)
    static let chalk = Color(hex: 0xF5F7F2)
    static let dim = Color(hex: 0xA3B5AA)
    static let grass = Color(hex: 0x3FBF6B)
    static let grassDeep = Color(hex: 0x1F8F4B)
    static let gold = Color(hex: 0xFFD75E)
    static let alert = Color(hex: 0xFF6B5E)
}

extension Font {
    static func round(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

/// Le bouton principal : vert pelouse, ou discret.
struct PitchButton: ButtonStyle {
    var filled = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.round(18))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .foregroundStyle(filled ? Ink.night : Ink.chalk)
            .padding(.horizontal, 14)
            .frame(minHeight: 52)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(filled ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0x7BE495), Ink.grass], startPoint: .top, endPoint: .bottom))
                                 : AnyShapeStyle(Color.white.opacity(0.1)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(filled ? Color.white.opacity(0.35) : Color.white.opacity(0.16), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Le curseur de vitesse du ballon : plus lent à gauche, plus vif à droite.
struct PaceSlider: View {
    @Environment(Scores.self) private var scores
    /// Appelé à chaque changement (pour régler la partie en cours).
    var onChange: ((Double) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Label(T("Vitesse du ballon", "Ball speed"), systemImage: "speedometer")
                Spacer(minLength: 8)
                Text("\(Int((scores.pace * 100).rounded())) %").monospacedDigit()
            }
            .font(.round(15, .heavy))
            .foregroundStyle(Ink.chalk)
            Slider(value: Binding(get: { scores.pace }, set: { value in
                scores.tune(value)
                onChange?(scores.pace)
            }), in: Scores.paces, step: 0.05)
            .tint(Ink.grass)
            .accessibilityLabel(T("Vitesse du ballon", "Ball speed"))
            HStack {
                Text(T("Posé", "Calm"))
                Spacer()
                Text(T("Vif", "Lively"))
            }
            .font(.round(11, .semibold))
            .foregroundStyle(Ink.dim)
        }
    }
}

/// Un bouton rond avec un symbole (pause).
struct RoundIcon: View {
    let symbol: String

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(Ink.chalk)
            .frame(width: 44, height: 44)
            .background(Circle().fill(Color.black.opacity(0.38)))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
    }
}

// MARK: - Les ballons

/// Un ballon à choisir : il se débloque à force de marquer des points, toutes parties confondues.
struct Skin: Identifiable {
    let id: String
    let fr: String
    let en: String
    /// Points à marquer, en tout, pour l'obtenir.
    let cost: Int

    var name: String { Lang.text(fr, en) }
}

enum Skins {
    static let all: [Skin] = [
        Skin(id: "classic", fr: "Le classique", en: "The classic", cost: 0),
        Skin(id: "sunset", fr: "Le coucher de soleil", en: "The sunset", cost: 15_000),
        Skin(id: "mint", fr: "Le menthe", en: "The mint", cost: 50_000),
        Skin(id: "retro", fr: "Le cuir d'époque", en: "The old leather", cost: 120_000),
        Skin(id: "neon", fr: "Le néon", en: "The neon", cost: 250_000),
        Skin(id: "gold", fr: "Le ballon d'or", en: "The golden ball", cost: 500_000),
    ]
}

/// « 1 but », « 3 buts ».
func goalsText(_ count: Int, _ sport: Sport = .foot) -> String {
    switch sport {
    case .basket: return count == 1 ? T("1 panier", "1 basket") : T("\(count) paniers", "\(count) baskets")
    case .gridiron: return count == 1 ? T("1 essai", "1 score") : T("\(count) essais", "\(count) scores")
    case .tennis, .pickle: return count == 1 ? T("1 point", "1 point") : T("\(count) points gagnés", "\(count) points won")
    case .foot: break
    }
    return count == 1 ? T("1 but", "1 goal") : T("\(count) buts", "\(count) goals")
}

/// Le rang d'une partie : six paliers de points, du débutant à la légende. C'est le défi à relever.
struct Rank {
    let fr: String
    let en: String
    /// Points à marquer en une seule partie pour l'atteindre.
    let from: Int

    var name: String { Lang.text(fr, en) }

    static let all: [Rank] = [
        Rank(fr: "Débutant", en: "Rookie", from: 0),
        Rank(fr: "Amateur", en: "Amateur", from: 5_000),
        Rank(fr: "Semi-pro", en: "Semi-pro", from: 20_000),
        Rank(fr: "Professionnel", en: "Professional", from: 50_000),
        Rank(fr: "International", en: "International", from: 120_000),
        Rank(fr: "Légende", en: "Legend", from: 300_000),
    ]

    static func of(_ points: Int) -> Rank { all.last { points >= $0.from } ?? all[0] }

    /// Le rang d'après, s'il y en a un.
    static func after(_ points: Int) -> Rank? { all.first { $0.from > points } }
}

/// Un nombre de points, écrit avec ses espaces ou ses virgules : 12 480.
func pointsText(_ count: Int) -> String { count.formatted(.number) }

// MARK: - Les records

/// Ce qui est gardé sur l'appareil : le record de points et de buts, le total de points de toutes les parties
/// (il débloque les ballons), le nombre de parties jouées (on change de stade à chaque fois) et le ballon choisi.
@Observable
final class Scores {
    private static let bestKey = "lucarne.best"
    private static let goalsKey = "lucarne.goals"
    private static let totalKey = "lucarne.total"
    private static let runsKey = "lucarne.runs"
    private static let skinKey = "lucarne.skin"
    private static let paceKey = "lucarne.pace"
    private static let taughtKey = "lucarne.taught"
    /// Les bornes du réglage de vitesse du ballon.
    static let paces = 0.6...1.6

    /// Le sport choisi sur l'accueil. Chaque sport a son record de points et son meilleur niveau.
    private(set) var sport = Sport.foot
    private var bests: [Sport: Int] = [:]
    private var levels: [Sport: Int] = [:]
    var best: Int { bests[sport] ?? 0 }
    var bestGoals: Int { levels[sport] ?? 0 }
    private static let sportKey = "lucarne.sport"
    /// La clé d'un record : celle d'origine pour le football, suivie du nom du sport pour les autres.
    private static func key(_ base: String, _ sport: Sport) -> String { sport == .foot ? base : base + "." + sport.rawValue }
    private(set) var total = 0
    private(set) var runs = 0
    private(set) var skin = "classic"
    /// La vitesse du ballon choisie par le joueur (1 = normale).
    private(set) var pace = 1.0
    /// Le tutoriel a été suivi (ou passé) une fois.
    /// Les sports dont le tutoriel a été suivi (ou passé) une fois.
    private var learnt: Set<Sport> = []
    var taught: Bool { learnt.contains(sport) }

    init() {
        if Shot.route != nil {
            // Captures d'écran : une progression d'exemple, jamais enregistrée.
            bests[.foot] = 48_650
            levels[.foot] = 6
            if let wanted = UserDefaults.standard.string(forKey: "shotSport"), let chosen = Sport(rawValue: wanted) { sport = chosen }
            total = 131_200
            runs = UserDefaults.standard.integer(forKey: "shotStadium")
            skin = UserDefaults.standard.string(forKey: "shotSkin") ?? "classic"
            learnt = Set(Sport.allCases)
        } else {
            let saved = UserDefaults.standard
            for each in Sport.allCases {
                bests[each] = saved.integer(forKey: Scores.key(Scores.bestKey, each))
                levels[each] = saved.integer(forKey: Scores.key(Scores.goalsKey, each))
            }
            // Un sport qui n'est plus proposé (essayé dans une version d'essai) : on revient au football.
            if let wanted = saved.string(forKey: Scores.sportKey), let chosen = Sport(rawValue: wanted), Sport.offered.contains(chosen) { sport = chosen }
            total = saved.integer(forKey: Scores.totalKey)
            runs = saved.integer(forKey: Scores.runsKey)
            skin = saved.string(forKey: Scores.skinKey) ?? "classic"
            let wanted = saved.double(forKey: Scores.paceKey)
            if wanted > 0 { pace = min(Scores.paces.upperBound, max(Scores.paces.lowerBound, wanted)) }
            for each in Sport.allCases where saved.bool(forKey: Scores.key(Scores.taughtKey, each)) { learnt.insert(each) }
        }
    }

    /// Enregistre une partie finie. Rend vrai si c'est un record de points.
    @discardableResult
    func record(points: Int, goals: Int) -> Bool {
        let beaten = points > best
        bests[sport] = max(best, points)
        levels[sport] = max(bestGoals, goals)
        total += points
        runs += 1
        if Shot.route == nil {
            let saved = UserDefaults.standard
            saved.set(best, forKey: Scores.key(Scores.bestKey, sport))
            saved.set(bestGoals, forKey: Scores.key(Scores.goalsKey, sport))
            saved.set(total, forKey: Scores.totalKey)
            saved.set(runs, forKey: Scores.runsKey)
        }
        return beaten
    }

    func owns(_ wanted: Skin) -> Bool { total >= wanted.cost }

    /// Change de sport (le choix est gardé d'une fois sur l'autre).
    func choose(_ wanted: Sport) {
        sport = wanted
        if Shot.route == nil { UserDefaults.standard.set(wanted.rawValue, forKey: Scores.sportKey) }
    }

    /// Le prochain ballon à débloquer, s'il en reste.
    var nextSkin: Skin? { Skins.all.first { !owns($0) } }

    func tune(_ wanted: Double) {
        pace = min(Scores.paces.upperBound, max(Scores.paces.lowerBound, wanted))
        if Shot.route == nil { UserDefaults.standard.set(pace, forKey: Scores.paceKey) }
    }

    func learned() {
        learnt.insert(sport)
        if Shot.route == nil { UserDefaults.standard.set(true, forKey: Scores.key(Scores.taughtKey, sport)) }
    }

    func pick(_ wanted: Skin) {
        guard owns(wanted) else { return }
        skin = wanted.id
        if Shot.route == nil { UserDefaults.standard.set(wanted.id, forKey: Scores.skinKey) }
    }
}

// MARK: - Sons

enum Sound: String {
    case tap, swoosh, jump, bounce, kick, slide, dodge, post, whistle, cheer, groan
    /// La frappe de feu : les flammes pendant le vol, et le coup sourd quand elle s'écrase dans les filets.
    case fire, boom
    /// L'ambiance du stade, en boucle.
    case crowd

    private static var players: [Sound: AVAudioPlayer] = [:]
    private static var loop: AVAudioPlayer?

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

    /// Coupe un son en cours (les flammes, quand la frappe de feu s'arrête).
    static func stop(_ s: Sound) {
        guard let p = players[s], p.isPlaying else { return }
        p.setVolume(0, fadeDuration: 0.12)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { p.stop() }
    }

    /// Lance (ou relance, après un appel ou un passage par une autre app) le murmure du public.
    static func ambience(_ volume: Float) {
        if loop == nil, let url = Bundle.main.url(forResource: Sound.crowd.rawValue, withExtension: "wav") {
            loop = try? AVAudioPlayer(contentsOf: url)
            loop?.numberOfLoops = -1
        }
        guard let loop else { return }
        if !loop.isPlaying {
            try? AVAudioSession.sharedInstance().setActive(true)
            loop.play()
        }
        if abs(loop.volume - volume) > 0.01 { loop.setVolume(volume, fadeDuration: 0.4) }
    }

    static func silence() {
        loop?.stop()
        loop = nil
    }
}

// MARK: - Captures d'écran

/// Arguments de lancement des captures : `-shot menu|ready|play|aim|over|tuto`, `-shotSeconds 6` (combien de secondes le robot
/// joue avant la capture), `-shotStadium 2` (le stade) et `-shotSkin neon` (le ballon).
enum Shot {
    static let route: String? = UserDefaults.standard.string(forKey: "shot")

    static var seconds: Double {
        let wanted = UserDefaults.standard.double(forKey: "shotSeconds")
        return wanted > 0 ? wanted : 8
    }

    /// Pour le tournage (`-shot film`, le robot joue en vrai devant la caméra) : le niveau où la partie commence
    /// (`-shotLevel 3`) et la jauge de feu au départ (`-shotGauge 0.9`).
    static var level: Int { max(1, UserDefaults.standard.integer(forKey: "shotLevel")) }
    static var gauge: Double { UserDefaults.standard.double(forKey: "shotGauge") }
}
