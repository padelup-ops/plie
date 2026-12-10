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
                // (Le tutoriel se joue au football : le match se joue avec les mêmes gestes.)
                GameView(sport: teach && scores.sport.versus ? .foot : scores.sport, teach: teach, onExit: { playing = false })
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

// MARK: - Le vestiaire

/// Ce qu'on s'offre avec ses pièces : un ballon, un but, une tenue pour le ballon. Les pièces se gagnent à chaque
/// partie : une pour cent points.
struct Item: Identifiable {
    enum Kind: String { case ball, goal, outfit }

    let kind: Kind
    /// Son nom de code (pour un ballon, celui de ses images).
    let code: String
    let fr: String
    let en: String
    /// Son prix, en pièces (0 : on l'a d'office).
    let price: Int
    /// Avant les pièces, les ballons se débloquaient au total de points : ceux qui l'étaient déjà restent acquis.
    var legacy = 0

    var id: String { kind.rawValue + "." + code }
    var name: String { Lang.text(fr, en) }
}

enum Items {
    static let balls: [Item] = [
        Item(kind: .ball, code: "classic", fr: "Le classique", en: "The classic", price: 0),
        Item(kind: .ball, code: "sunset", fr: "Le coucher de soleil", en: "The sunset", price: 150, legacy: 15_000),
        Item(kind: .ball, code: "mint", fr: "Le menthe", en: "The mint", price: 400, legacy: 50_000),
        Item(kind: .ball, code: "retro", fr: "Le cuir d'époque", en: "The old leather", price: 900, legacy: 120_000),
        Item(kind: .ball, code: "neon", fr: "Le néon", en: "The neon", price: 1_800, legacy: 250_000),
        Item(kind: .ball, code: "gold", fr: "Le ballon d'or", en: "The golden ball", price: 3_500, legacy: 500_000),
    ]
    static let goals: [Item] = [
        Item(kind: .goal, code: "classic", fr: "Le classique", en: "The classic", price: 0),
        Item(kind: .goal, code: "night", fr: "Le but noir", en: "The black goal", price: 300),
        Item(kind: .goal, code: "gold", fr: "Les poteaux d'or", en: "The golden posts", price: 600),
        Item(kind: .goal, code: "neon", fr: "Le néon", en: "The neon", price: 1_200),
        Item(kind: .goal, code: "fire", fr: "Le brasier", en: "The blaze", price: 2_000),
    ]
    static let outfits: [Item] = [
        Item(kind: .outfit, code: "none", fr: "Sans rien", en: "Nothing on", price: 0),
        Item(kind: .outfit, code: "cap", fr: "La casquette", en: "The cap", price: 300),
        Item(kind: .outfit, code: "shades", fr: "Les lunettes noires", en: "The shades", price: 600),
        Item(kind: .outfit, code: "hat", fr: "Le haut-de-forme", en: "The top hat", price: 1_200),
        Item(kind: .outfit, code: "crown", fr: "La couronne", en: "The crown", price: 2_500),
    ]

    /// Les pièces que rapporte une partie : une pour cent points.
    static func coins(for points: Int) -> Int { max(0, points) / 100 }
}

/// « 1 but », « 3 buts ».
func goalsText(_ count: Int, _ sport: Sport = .foot) -> String {
    switch sport {
    case .basket: return count == 1 ? T("1 panier", "1 basket") : T("\(count) paniers", "\(count) baskets")
    case .foot, .match: break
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
    private static let coinsKey = "lucarne.coins"
    private static let ownedKey = "lucarne.owned"
    private static let goalKey = "lucarne.goalStyle"
    private static let outfitKey = "lucarne.outfit"
    private static let overheadKey = "lucarne.overhead"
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
    /// Les pièces à dépenser au vestiaire, ce qu'on y a déjà acheté, puis le but et la tenue choisis.
    private(set) var coins = 0
    private var owned: Set<String> = []
    private(set) var goalStyle = "classic"
    private(set) var outfit = "none"
    /// La caméra choisie : la vue de dessus plutôt que la vue de derrière.
    private(set) var overhead = false
    /// La vitesse du ballon choisie par le joueur (1 = normale).
    private(set) var pace = 1.0
    /// Le tutoriel a été suivi (ou passé) une fois.
    /// Les sports dont le tutoriel a été suivi (ou passé) une fois.
    private var learnt: Set<Sport> = []
    var taught: Bool { learnt.contains(school) }
    /// Le sport dont on suit le tutoriel : le match s'apprend au football (ce sont les mêmes gestes).
    private var school: Sport { sport.versus ? .foot : sport }

    init() {
        if Shot.route != nil {
            // Captures d'écran : une progression d'exemple, jamais enregistrée.
            bests[.foot] = 48_650
            levels[.foot] = 6
            if let wanted = UserDefaults.standard.string(forKey: "shotSport"), let chosen = Sport(rawValue: wanted) { sport = chosen }
            total = 131_200
            runs = UserDefaults.standard.integer(forKey: "shotStadium")
            skin = UserDefaults.standard.string(forKey: "shotSkin") ?? "classic"
            goalStyle = UserDefaults.standard.string(forKey: "shotGoal") ?? "classic"
            outfit = UserDefaults.standard.string(forKey: "shotOutfit") ?? "none"
            overhead = UserDefaults.standard.bool(forKey: "shotOverhead")
            coins = 1_310
            for ball in Items.balls where ball.legacy > 0 && total >= ball.legacy { owned.insert(ball.id) }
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
            owned = Set(saved.stringArray(forKey: Scores.ownedKey) ?? [])
            if saved.object(forKey: Scores.coinsKey) == nil {
                // La première fois avec les pièces : les ballons déjà débloqués restent acquis, et les points marqués
                // au-delà du dernier deviennent des pièces.
                var spent = 0
                for ball in Items.balls where ball.legacy > 0 && total >= ball.legacy {
                    owned.insert(ball.id)
                    spent = max(spent, ball.legacy)
                }
                coins = Items.coins(for: total - spent)
                saved.set(coins, forKey: Scores.coinsKey)
                saved.set(Array(owned), forKey: Scores.ownedKey)
            } else {
                coins = saved.integer(forKey: Scores.coinsKey)
            }
            goalStyle = saved.string(forKey: Scores.goalKey) ?? "classic"
            outfit = saved.string(forKey: Scores.outfitKey) ?? "none"
            overhead = saved.bool(forKey: Scores.overheadKey)
            let wanted = saved.double(forKey: Scores.paceKey)
            if wanted > 0 { pace = min(Scores.paces.upperBound, max(Scores.paces.lowerBound, wanted)) }
            for each in Sport.allCases where saved.bool(forKey: Scores.key(Scores.taughtKey, each)) { learnt.insert(each) }
        }
    }

    /// Enregistre une partie finie. Rend vrai si c'est un record de points.
    @discardableResult
    func record(points: Int, goals: Int, in played: Sport? = nil) -> Bool {
        // (Le sport joué n'est pas toujours celui de l'accueil : le tutoriel du match se joue au football.)
        let sport = played ?? self.sport
        let best = bests[sport] ?? 0, bestGoals = levels[sport] ?? 0
        let beaten = points > best
        bests[sport] = max(best, points)
        levels[sport] = max(bestGoals, goals)
        total += points
        runs += 1
        coins += Items.coins(for: points)
        if Shot.route == nil {
            let saved = UserDefaults.standard
            saved.set(coins, forKey: Scores.coinsKey)
            saved.set(bests[sport] ?? 0, forKey: Scores.key(Scores.bestKey, sport))
            saved.set(levels[sport] ?? 0, forKey: Scores.key(Scores.goalsKey, sport))
            saved.set(total, forKey: Scores.totalKey)
            saved.set(runs, forKey: Scores.runsKey)
        }
        return beaten
    }

    /// A-t-on cet article ? Est-ce celui qu'on porte ?
    func owns(_ item: Item) -> Bool { item.price == 0 || owned.contains(item.id) }

    func wears(_ item: Item) -> Bool {
        switch item.kind {
        case .ball: return skin == item.code
        case .goal: return goalStyle == item.code
        case .outfit: return outfit == item.code
        }
    }

    /// Met un article ; s'il n'est pas encore à soi, l'achète d'abord. Rend faux s'il manque des pièces.
    @discardableResult
    func take(_ item: Item) -> Bool {
        let saved = UserDefaults.standard
        if !owns(item) {
            guard coins >= item.price else { return false }
            coins -= item.price
            owned.insert(item.id)
            if Shot.route == nil {
                saved.set(coins, forKey: Scores.coinsKey)
                saved.set(Array(owned), forKey: Scores.ownedKey)
            }
        }
        switch item.kind {
        case .ball:
            skin = item.code
            if Shot.route == nil { saved.set(item.code, forKey: Scores.skinKey) }
        case .goal:
            goalStyle = item.code
            if Shot.route == nil { saved.set(item.code, forKey: Scores.goalKey) }
        case .outfit:
            outfit = item.code
            if Shot.route == nil { saved.set(item.code, forKey: Scores.outfitKey) }
        }
        return true
    }

    /// Choisit la caméra : vue de dessus ou vue de derrière.
    func look(fromAbove: Bool) {
        overhead = fromAbove
        if Shot.route == nil { UserDefaults.standard.set(fromAbove, forKey: Scores.overheadKey) }
    }

    /// Change de sport (le choix est gardé d'une fois sur l'autre).
    func choose(_ wanted: Sport) {
        sport = wanted
        if Shot.route == nil { UserDefaults.standard.set(wanted.rawValue, forKey: Scores.sportKey) }
    }

    func tune(_ wanted: Double) {
        pace = min(Scores.paces.upperBound, max(Scores.paces.lowerBound, wanted))
        if Shot.route == nil { UserDefaults.standard.set(pace, forKey: Scores.paceKey) }
    }

    func learned() {
        learnt.insert(school)
        if Shot.route == nil { UserDefaults.standard.set(true, forKey: Scores.key(Scores.taughtKey, school)) }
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
