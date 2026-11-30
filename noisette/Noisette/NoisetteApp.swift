import AVFoundation
import StoreKit
import SwiftUI
import UIKit

// MARK: - Noisette
// Un jeu d'adresse au gyroscope : on incline le téléphone comme une poêle pour faire glisser
// une noisette de beurre et napper tout le fond, le plus vite possible.

@main
struct NoisetteApp: App {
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
                .onAppear { if Shot.route == nil { GameCenter.shared.start() } }
                .preferredColorScheme(.dark)
                .statusBarHidden()
        }
    }
}

/// Garde l'écran dans le sens où il est pendant une partie : incliner l'appareil ne doit pas faire pivoter l'image.
/// Au menu, l'iPad tourne librement ; l'iPhone reste debout.
final class AppDelegate: NSObject, UIApplicationDelegate {
    private static var held: UIInterfaceOrientationMask?

    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        AppDelegate.held ?? (UIDevice.current.userInterfaceIdiom == .pad ? .all : .portrait)
    }

    static func hold(_ orientation: UIInterfaceOrientation) {
        switch orientation {
        case .landscapeLeft: held = .landscapeLeft
        case .landscapeRight: held = .landscapeRight
        case .portraitUpsideDown: held = .portraitUpsideDown
        default: held = .portrait
        }
        refresh()
    }

    static func release() {
        held = nil
        refresh()
    }

    private static func refresh() {
        for scene in UIApplication.shared.connectedScenes {
            guard let window = (scene as? UIWindowScene)?.windows.first(where: \.isKeyWindow) ?? (scene as? UIWindowScene)?.windows.first else { continue }
            window.rootViewController?.setNeedsUpdateOfSupportedInterfaceOrientations()
        }
    }
}

struct RootView: View {
    @Environment(Store.self) private var store
    @State private var playing: Int? = Shot.startLevel
    @State private var ingredient: Ingredient = Shot.ingredient ?? Ingredients.named(UserDefaults.standard.string(forKey: "noisette.ingredient"))
    @State private var paywall = Shot.route == "paywall"
    @State private var run: Course? = Shot.course
    @State private var bonus = Shot.route == "crepe"

    var body: some View {
        ZStack {
            if bonus {
                CrepeView(onExit: { bonus = false })
                    .transition(.opacity)
            } else if let course = run, let start = course.levels.first {
                GameView(level: start, index: 0, ingredient: Ingredients.butter, run: course,
                         onExit: { run = nil }, onNext: nil)
                    .id("run-" + course.id)
                    .transition(.opacity)
            } else if let index = playing, index < Levels.all.count {
                GameView(level: Levels.all[index], index: index, ingredient: ingredient,
                         onExit: { playing = nil },
                         onNext: index + 1 < Levels.all.count ? { open(index + 1) } : nil)
                    .id("\(index)-\(ingredient.id)")
                    .transition(.opacity)
            } else {
                MenuView(ingredient: ingredient, onPlay: open, onPick: pick, onRun: race, onBonus: { bonus = true })
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: playing)
        .animation(.easeInOut(duration: 0.25), value: run?.id)
        .animation(.easeInOut(duration: 0.25), value: bonus)
        .sheet(isPresented: $paywall) { PaywallView() }
        .onChange(of: store.purchased) { _, owned in
            if owned { paywall = false }
        }
    }

    /// Ouvre une poêle, ou la boutique si elle fait partie du Pass.
    private func open(_ index: Int) {
        if store.allows(pan: index, ingredient) {
            playing = index
        } else {
            playing = nil
            paywall = true
        }
    }

    /// Lance un contre-la-montre, ou ouvre la boutique s'il fait partie du Pass.
    private func race(_ course: Course) {
        if course.free || store.purchased {
            run = course
        } else {
            paywall = true
        }
    }

    /// Choisit l'ingrédient, ou ouvre la boutique s'il fait partie du Pass.
    private func pick(_ wanted: Ingredient) {
        guard wanted.free || store.purchased else {
            paywall = true
            return
        }
        ingredient = wanted
        UserDefaults.standard.set(wanted.id, forKey: "noisette.ingredient")
    }
}

// MARK: - Langue, couleurs, typo

/// La langue du jeu : français, anglais, japonais, chinois simplifié ou chinois traditionnel.
///
/// Le français et l'anglais sont écrits dans le code : `T("Rejouer", "Again")`. Les autres langues sont dans
/// Strings.json, rangées sous le texte anglais (tools/translations.py les écrit, tools/strings.py vérifie qu'il n'en manque pas).
enum Lang {
    static let code: String = {
        let first = (Locale.preferredLanguages.first ?? "en").lowercased()
        if first.hasPrefix("fr") { return "fr" }
        if first.hasPrefix("ja") { return "ja" }
        if first.hasPrefix("zh") {
            let traditional = first.contains("hant") || first.hasSuffix("-tw") || first.hasSuffix("-hk") || first.hasSuffix("-mo")
            return traditional ? "zh-Hant" : "zh-Hans"
        }
        return "en"
    }()

    private static let table: [String: [String: String]] = {
        guard let url = Bundle.main.url(forResource: "Strings", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let all = try? JSONDecoder().decode([String: [String: String]].self, from: data) else { return [:] }
        return all
    }()

    /// La traduction d'un texte anglais dans la langue du jeu, s'il y en a une.
    static func translation(of english: String) -> String? { table[english]?[code] }

    /// Un texte venu d'un fichier de données (nom d'une poêle, conseil) : il n'a que son français et son anglais.
    static func text(_ fr: String, _ en: String) -> String {
        switch code {
        case "fr": return fr
        case "en": return en
        default: return translation(of: en) ?? en
        }
    }
}

/// Un texte du jeu tel qu'il est écrit dans le code : ses mots, et les valeurs glissées dedans (`"\(score) points"`).
/// Garder les deux séparés permet de retrouver la traduction (rangée sous « %@ points ») puis d'y remettre les valeurs.
struct Phrase: ExpressibleByStringInterpolation {
    let template: String
    let values: [String]

    init(stringLiteral value: String) {
        template = value
        values = []
    }

    init(stringInterpolation: Parts) {
        template = stringInterpolation.template
        values = stringInterpolation.values
    }

    struct Parts: StringInterpolationProtocol {
        var template = ""
        var values: [String] = []

        init(literalCapacity: Int, interpolationCount: Int) {}

        mutating func appendLiteral(_ literal: String) { template += literal }

        mutating func appendInterpolation<Value>(_ value: Value) {
            template += "%@"
            values.append(String(describing: value))
        }
    }

    /// Remet les valeurs dans un modèle : `%@` les prend dans l'ordre, `%2$@` prend la deuxième.
    func filled(_ model: String) -> String {
        var out = ""
        var next = 0
        var rest = Substring(model)
        while let mark = rest.firstIndex(of: "%") {
            out += rest[rest.startIndex..<mark]
            let tail = rest[mark...]
            if tail.hasPrefix("%@") {
                if next < values.count { out += values[next] }
                next += 1
                rest = tail.dropFirst(2)
                continue
            }
            let digits = tail.dropFirst().prefix { $0.isNumber }
            if !digits.isEmpty, tail.dropFirst(1 + digits.count).hasPrefix("$@"), let place = Int(digits) {
                if place >= 1, place <= values.count { out += values[place - 1] }
                rest = tail.dropFirst(3 + digits.count)
                continue
            }
            out += "%"
            rest = tail.dropFirst()
        }
        out += rest
        return out
    }
}

/// Le texte dans la langue du jeu.
func T(_ fr: Phrase, _ en: Phrase) -> String {
    switch Lang.code {
    case "fr": return fr.filled(fr.template)
    case "en": return en.filled(en.template)
    default: return en.filled(Lang.translation(of: en.template) ?? en.template)
    }
}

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

/// Le meilleur temps de chaque poêle avec chaque ingrédient, gardé sur l'appareil.
@Observable
final class Scores {
    private static let key = "noisette.best"
    private static let runsKey = "noisette.runs"
    private static let crepesKey = "noisette.crepes"
    /// Le record du bonus des crêpes sautées, en points.
    private(set) var crepes = 0
    private(set) var best: [String: Double] = [:]
    /// Le meilleur temps total de chaque contre-la-montre.
    private(set) var runs: [String: Double] = [:]

    init() {
        if Shot.route != nil {
            // Captures d'écran : une progression d'exemple, jamais enregistrée.
            for ingredient in Ingredients.all {
                for (k, level) in Levels.all.prefix(ingredient.id == "butter" ? 7 : 3).enumerated() {
                    let gold = level.gold(ingredient), silver = level.silver(ingredient)
                    best[Scores.slot(level, ingredient)] = k % 3 == 0 ? gold - 2.4 : (k % 3 == 1 ? gold - 0.7 : silver - 3.1)
                }
            }
            runs["sprint"] = 84.62
            crepes = 17
        } else {
            crepes = UserDefaults.standard.integer(forKey: Scores.crepesKey)
            if let saved = UserDefaults.standard.dictionary(forKey: Scores.key) as? [String: Double] { best = saved }
            if let saved = UserDefaults.standard.dictionary(forKey: Scores.runsKey) as? [String: Double] { runs = saved }
        }
    }

    func runBest(_ course: Course) -> Double? { runs[course.id] }

    func recordCrepes(_ points: Int) {
        guard points > crepes else { return }
        crepes = points
        if Shot.route == nil { UserDefaults.standard.set(points, forKey: Scores.crepesKey) }
    }

    func recordRun(_ course: Course, time: Double) {
        if let old = runs[course.id], old <= time { return }
        runs[course.id] = time
        if Shot.route == nil { UserDefaults.standard.set(runs, forKey: Scores.runsKey) }
    }

    /// La case d'un record : le beurre garde le nom de la poêle seul (c'était le seul ingrédient au début).
    static func slot(_ level: Level, _ ingredient: Ingredient) -> String {
        ingredient.id == "butter" ? level.id : level.id + "." + ingredient.id
    }

    func time(_ level: Level, _ ingredient: Ingredient) -> Double? { best[Scores.slot(level, ingredient)] }

    func stars(_ level: Level, _ ingredient: Ingredient) -> Int {
        guard let time = time(level, ingredient) else { return 0 }
        return level.stars(for: time, with: ingredient)
    }

    func totalStars(_ ingredient: Ingredient) -> Int { Levels.all.reduce(0) { $0 + stars($1, ingredient) } }

    /// Une poêle s'ouvre quand la précédente est terminée avec le même ingrédient.
    func reached(_ index: Int, _ ingredient: Ingredient) -> Bool {
        index == 0 || (index - 1 < Levels.all.count && time(Levels.all[index - 1], ingredient) != nil)
    }

    func record(_ level: Level, _ ingredient: Ingredient, time: Double) {
        let slot = Scores.slot(level, ingredient)
        if let old = best[slot], old <= time { return }
        best[slot] = time
        if Shot.route == nil { UserDefaults.standard.set(best, forKey: Scores.key) }
    }
}

// MARK: - Le Pass (un seul achat, non consommable)

/// Gratuit : les quatre premières poêles, au beurre. Le Pass ouvre toutes les poêles et tous les ingrédients, pour toujours.
@MainActor
@Observable
final class Store {
    static let fullID = "com.padelup.noisette.full"
    /// Nombre de poêles jouables sans le Pass.
    static let freePans = Levels.freeCount

    private(set) var product: Product?
    private(set) var purchased = UserDefaults.standard.bool(forKey: "noisette.owned")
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

    func allows(pan index: Int, _ ingredient: Ingredient) -> Bool {
        purchased || (ingredient.free && index < Store.freePans)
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
        UserDefaults.standard.set(owned, forKey: "noisette.owned")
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
                    UserDefaults.standard.set(true, forKey: "noisette.owned")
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
    case tap, tock, win, tick, crack, whoosh
    /// Les deux ambiances en boucle : le beurre qui grésille et le feu du brûleur.
    case sizzle, fire

    private static var players: [Sound: AVAudioPlayer] = [:]
    private static var loops: [Sound: AVAudioPlayer] = [:]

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

    /// Lance les ambiances, muettes : leur volume suit ensuite le jeu.
    static func startLoops() {
        try? AVAudioSession.sharedInstance().setActive(true)
        for s in [Sound.sizzle, Sound.fire] where loops[s] == nil {
            guard let url = Bundle.main.url(forResource: s.rawValue, withExtension: "wav"),
                  let p = try? AVAudioPlayer(contentsOf: url) else { continue }
            p.numberOfLoops = -1
            p.volume = 0
            p.play()
            loops[s] = p
        }
    }

    static func level(_ s: Sound, _ volume: Float) {
        guard let p = loops[s] else { return }
        // Après un appel, une alarme ou un passage par une autre app, la boucle s'est arrêtée : on la relance.
        if !p.isPlaying {
            try? AVAudioSession.sharedInstance().setActive(true)
            p.play()
        }
        if abs(p.volume - volume) > 0.01 { p.volume = volume }
    }

    static func stopLoops() {
        for p in loops.values { p.stop() }
        loops = [:]
    }
}

// MARK: - Captures d'écran

/// Arguments de lancement des captures : `-shot menu|collection|ready|play|win|paywall|run|runwin|crepe`, `-shotLevel 3` (numéro de la poêle,
/// à partir de 1), `-shotIngredient honey` et `-unlockAll YES` (le Pass est considéré comme acheté).
/// `run` et `runwin` montrent le contre-la-montre « sprint » (en cours, puis à l'arrivée).
enum Shot {
    static let route: String? = UserDefaults.standard.string(forKey: "shot")

    static var startLevel: Int? {
        guard let route, route != "menu", route != "collection", route != "paywall", route != "run", route != "runwin", route != "crepe" else { return nil }
        let wanted = UserDefaults.standard.integer(forKey: "shotLevel")
        return max(0, min(Levels.all.count - 1, (wanted == 0 ? 1 : wanted) - 1))
    }

    /// `-shotSeconds 6` : combien de secondes le robot joue avant la capture (10 par défaut).
    static var seconds: Double {
        let wanted = UserDefaults.standard.double(forKey: "shotSeconds")
        return wanted > 0 ? wanted : 10
    }

    /// `-shotWide YES` : la mise en page des écrans larges (iPad couché), même sur un écran debout. Le simulateur
    /// refuse de se coucher depuis l'app : c'est le seul moyen de vérifier cette mise en page en capture.
    static var wide: Bool { route != nil && UserDefaults.standard.bool(forKey: "shotWide") }

    static var course: Course? {
        route == "run" || route == "runwin" ? Courses.named("sprint") : nil
    }

    static var ingredient: Ingredient? {
        guard route != nil, let wanted = UserDefaults.standard.string(forKey: "shotIngredient") else { return nil }
        return Ingredients.named(wanted)
    }
}
