import AVFoundation
import StoreKit
import SwiftUI
import UIKit

// MARK: - Lucarne
// Tu es le ballon. Glisse le doigt pour rouler, touche pour sauter, et va te loger dans le but tout seul :
// en match contre une équipe entière qui te court après, ou sur des parcours d'obstacles.

@main
struct LucarneApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @State private var scores = Scores()
    @State private var store = Store()

    init() {
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(scores)
                .environment(store)
                .task { await store.start() }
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
    @Environment(Store.self) private var store
    @Environment(Scores.self) private var scores
    @State private var playing: Level? = Shot.startLevel
    @State private var paywall = Shot.route == "paywall"

    var body: some View {
        ZStack {
            if let level = playing {
                GameView(level: level, onExit: { playing = nil }, onNext: next(after: level))
                    .id(level.id)
                    .transition(.opacity)
            } else {
                MenuView(onPlay: open, onPass: { paywall = true })
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: playing?.id)
        .sheet(isPresented: $paywall) { PaywallView() }
        .onChange(of: store.purchased) { _, owned in
            if owned { paywall = false }
        }
    }

    /// Ouvre un terrain, ou la boutique s'il fait partie du Pass.
    private func open(_ level: Level) {
        if store.allows(level) {
            playing = level
        } else {
            playing = nil
            paywall = true
        }
    }

    /// Le terrain d'après dans la même liste, s'il y en a un.
    private func next(after level: Level) -> (() -> Void)? {
        let list = level.duel ? Levels.cup : Levels.drills
        guard let index = list.firstIndex(where: { $0.id == level.id }), index + 1 < list.count else { return nil }
        return { open(list[index + 1]) }
    }
}

// MARK: - Langue, couleurs, typo

/// La langue du jeu : français ou anglais. Les textes sont écrits dans le code : `T("Rejouer", "Again")`.
enum Lang {
    static let code: String = (Locale.preferredLanguages.first ?? "en").lowercased().hasPrefix("fr") ? "fr" : "en"

    /// Un texte venu d'un fichier de données (nom d'une équipe, conseil).
    static func text(_ fr: String, _ en: String) -> String { code == "fr" ? fr : en }
}

/// Le texte dans la langue du jeu.
func T(_ fr: String, _ en: String) -> String { Lang.code == "fr" ? fr : en }

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }

    /// Couleur écrite « RRGGBB » dans Levels.json.
    init(code: String?, opacity: Double = 1) {
        self.init(hex: UInt32(code ?? "", radix: 16) ?? 0x808080, opacity: opacity)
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
            .foregroundStyle(filled ? Ink.night : Ink.chalk)
            .padding(.horizontal, 20)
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

/// Un bouton rond avec un symbole (pause, recommencer).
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

/// Trois étoiles, pleines ou vides.
struct Stars: View {
    let count: Int
    var size: CGFloat = 14

    var body: some View {
        HStack(spacing: size * 0.18) {
            ForEach(0..<3, id: \.self) { k in
                Image(systemName: k < count ? "star.fill" : "star")
                    .font(.system(size: size, weight: .bold))
                    .foregroundStyle(k < count ? Ink.gold : Color.white.opacity(0.25))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(T("\(count) étoiles sur 3", "\(count) of 3 stars"))
    }
}

func clockText(_ seconds: Double) -> String {
    seconds.formatted(.number.precision(.fractionLength(2)))
}

// MARK: - Les ballons

/// Un ballon à choisir : il se débloque avec les étoiles.
struct Skin: Identifiable {
    let id: String
    let fr: String
    let en: String
    /// Étoiles à réunir pour l'obtenir.
    let stars: Int

    var name: String { Lang.text(fr, en) }
}

enum Skins {
    static let all: [Skin] = [
        Skin(id: "classic", fr: "Le classique", en: "The classic", stars: 0),
        Skin(id: "sunset", fr: "Le coucher de soleil", en: "The sunset", stars: 6),
        Skin(id: "mint", fr: "Le menthe", en: "The mint", stars: 15),
        Skin(id: "retro", fr: "Le cuir d'époque", en: "The old leather", stars: 27),
        Skin(id: "neon", fr: "Le néon", en: "The neon", stars: 42),
        Skin(id: "gold", fr: "Le ballon d'or", en: "The golden ball", stars: 60),
    ]
}

// MARK: - Les records

/// Les résultats gardés sur l'appareil : le meilleur écart de chaque match de coupe, le meilleur temps de chaque défi.
@Observable
final class Scores {
    private static let cupKey = "lucarne.cup"
    private static let cupScoreKey = "lucarne.cupScore"
    private static let drillKey = "lucarne.drills"
    private static let skinKey = "lucarne.skin"

    /// Le meilleur écart de buts contre chaque équipe (victoire : au moins 1).
    private(set) var margins: [String: Int] = [:]
    /// Le score de ce meilleur match, écrit « 3 - 1 ».
    private(set) var results: [String: String] = [:]
    private(set) var times: [String: Double] = [:]
    private(set) var skin = "classic"

    init() {
        if Shot.route != nil {
            // Captures d'écran : une progression d'exemple, jamais enregistrée.
            for (k, team) in Levels.cup.prefix(5).enumerated() {
                margins[team.id] = [3, 2, 3, 1, 2][k]
                results[team.id] = ["4 - 1", "3 - 1", "5 - 2", "2 - 1", "3 - 1"][k]
            }
            for (k, drill) in Levels.drills.prefix(8).enumerated() {
                times[drill.id] = k % 3 == 1 ? (drill.silver ?? 20) - 0.6 : (drill.gold ?? 10) - 0.8
            }
            skin = UserDefaults.standard.string(forKey: "shotSkin") ?? "classic"
        } else {
            if let saved = UserDefaults.standard.dictionary(forKey: Scores.cupKey) as? [String: Int] { margins = saved }
            if let saved = UserDefaults.standard.dictionary(forKey: Scores.cupScoreKey) as? [String: String] { results = saved }
            if let saved = UserDefaults.standard.dictionary(forKey: Scores.drillKey) as? [String: Double] { times = saved }
            skin = UserDefaults.standard.string(forKey: Scores.skinKey) ?? "classic"
        }
    }

    func stars(_ level: Level) -> Int {
        if level.duel { return Level.stars(margin: margins[level.id] ?? 0) }
        guard let time = times[level.id] else { return 0 }
        return level.stars(time: time)
    }

    var totalStars: Int { (Levels.cup + Levels.drills).reduce(0) { $0 + stars($1) } }

    /// Un match s'ouvre quand l'équipe d'avant est battue ; un défi, quand le précédent est terminé.
    func reached(_ level: Level) -> Bool {
        let list = level.duel ? Levels.cup : Levels.drills
        guard let index = list.firstIndex(where: { $0.id == level.id }), index > 0 else { return true }
        return stars(list[index - 1]) > 0
    }

    /// Enregistre un match. Rend vrai si c'est le meilleur résultat contre cette équipe.
    @discardableResult
    func record(match level: Level, mine: Int, theirs: Int) -> Bool {
        let margin = mine - theirs
        if let old = margins[level.id], old >= margin { return false }
        margins[level.id] = margin
        results[level.id] = "\(mine) - \(theirs)"
        if Shot.route == nil {
            UserDefaults.standard.set(margins, forKey: Scores.cupKey)
            UserDefaults.standard.set(results, forKey: Scores.cupScoreKey)
        }
        return true
    }

    /// Enregistre le temps d'un défi. Rend vrai si c'est un record.
    @discardableResult
    func record(drill level: Level, time: Double) -> Bool {
        if let old = times[level.id], old <= time { return false }
        times[level.id] = time
        if Shot.route == nil { UserDefaults.standard.set(times, forKey: Scores.drillKey) }
        return true
    }

    func owns(_ wanted: Skin) -> Bool { totalStars >= wanted.stars }

    func pick(_ wanted: Skin) {
        guard owns(wanted) else { return }
        skin = wanted.id
        if Shot.route == nil { UserDefaults.standard.set(wanted.id, forKey: Scores.skinKey) }
    }
}

// MARK: - Le Pass (un seul achat, non consommable)

/// Gratuit : les quatre premiers matchs de coupe et les deux premiers stades de défis.
/// Le Pass ouvre toute la coupe et tous les défis, pour toujours.
@MainActor
@Observable
final class Store {
    static let fullID = "com.padelup.lucarne.full"

    private(set) var product: Product?
    private(set) var purchased = UserDefaults.standard.bool(forKey: "lucarne.owned")
    private(set) var busy = false
    var message: String?
    private var updates: Task<Void, Never>?

    /// Captures d'écran et essais : `-unlockAll YES` au lancement (versions de développement seulement).
    private static var forced: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "unlockAll")
        #else
        return false
        #endif
    }

    func allows(_ level: Level) -> Bool {
        if purchased { return true }
        if level.duel { return (Levels.cup.firstIndex { $0.id == level.id } ?? 0) < Levels.freeCup }
        return (Levels.drills.firstIndex { $0.id == level.id } ?? 0) < Levels.freeDrills
    }

    func start() async {
        if Store.forced { purchased = true }
        updates?.cancel()
        updates = Task { [weak self] in
            for await result in Transaction.updates {
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await self?.refresh()
                }
            }
        }
        await refresh()
        if product == nil { product = try? await Product.products(for: [Store.fullID]).first }
    }

    func refresh() async {
        var owned = Store.forced
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result, transaction.productID == Store.fullID, transaction.revocationDate == nil { owned = true }
        }
        purchased = owned
        UserDefaults.standard.set(owned, forKey: "lucarne.owned")
    }

    /// Le prix dans la monnaie du joueur, quand l'App Store l'a donné (on n'en invente pas d'autre).
    var price: String? { product?.displayPrice }

    func buy() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        if product == nil { product = try? await Product.products(for: [Store.fullID]).first }
        guard let product else {
            message = T("L'App Store ne répond pas. Réessaie dans un moment.", "The App Store isn't answering. Try again in a moment.")
            return
        }
        do {
            switch try await product.purchase() {
            case .success(let result):
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    purchased = true
                    UserDefaults.standard.set(true, forKey: "lucarne.owned")
                }
            case .pending:
                message = T("Achat en attente d'accord.", "Purchase waiting for approval.")
            default:
                break
            }
        } catch {
            message = error.localizedDescription
        }
    }

    func restore() async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        try? await AppStore.sync()
        await refresh()
        if !purchased { message = T("Aucun achat à restaurer.", "No purchase to restore.") }
    }
}

// MARK: - Sons

enum Sound: String {
    case tap, swoosh, jump, bounce, kick, slide, dodge, post, boost, whistle, cheer, groan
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

/// Arguments de lancement des captures : `-shot menu|drills|paywall|ready|play|win`, `-shotLevel c03` (le terrain),
/// `-shotSeconds 6` (combien de secondes le robot joue avant la capture), `-shotSkin neon` et `-unlockAll YES`.
enum Shot {
    static let route: String? = UserDefaults.standard.string(forKey: "shot")

    static var startLevel: Level? {
        guard let route, route == "ready" || route == "play" || route == "win" else { return nil }
        return Levels.named(UserDefaults.standard.string(forKey: "shotLevel") ?? "") ?? Levels.cup.first
    }

    static var seconds: Double {
        let wanted = UserDefaults.standard.double(forKey: "shotSeconds")
        return wanted > 0 ? wanted : 8
    }
}
