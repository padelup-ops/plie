import SwiftUI
import AVFoundation
import simd

// MARK: - Peekaclaw

@main
struct PinceApp: App {
    @State private var game = Game()
    @Environment(\.scenePhase) private var scenePhase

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
                .onChange(of: scenePhase) { _, phase in game.setActive(phase == .active) }
                .onChange(of: game.shop.owned) { _, _ in game.passChanged() }
                .task { await game.shop.start() }
                // Les mises en page sont calées sur la machine (la trappe est à gauche) : on ne les retourne pas
                // pour les langues qui s'écrivent de droite à gauche. Le texte, lui, s'écrit dans son sens.
                .environment(\.layoutDirection, .leftToRight)
        }
    }
}

/// La langue du jeu. Le français et l'anglais sont écrits dans le code ; les autres langues sont dans Strings.json,
/// rangées par phrase anglaise.
enum Lang {
    /// Les langues traduites, en plus du français et de l'anglais.
    static let others = ["es", "de", "it", "pt", "ja", "ko", "zh-Hans", "zh-Hant", "ru", "ar", "hi", "id", "tr"]

    static let code: String = {
        let first = (Locale.preferredLanguages.first ?? "en").lowercased()
        if first.hasPrefix("zh") {
            return first.contains("hant") || first.contains("-tw") || first.contains("-hk") || first.contains("-mo") ? "zh-Hant" : "zh-Hans"
        }
        let two = String(first.prefix(2))
        return two == "fr" || two == "en" || others.contains(two) ? two : "en"
    }()

    static let french = code == "fr"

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

/// Les couleurs du jeu (les mêmes pour la machine en 3D et pour les boutons).
enum Tint {
    static let cream: UInt32 = 0xFFF6EA
    static let paper: UInt32 = 0xFFFDF8
    static let coral: UInt32 = 0xFF8FA3
    static let rose: UInt32 = 0xF2647E
    static let plum: UInt32 = 0x6A3B5C
    static let mint: UInt32 = 0xA8E6CF
    static let butter: UInt32 = 0xFFE08A
    static let sky: UInt32 = 0x9AD4F5
    static let lilac: UInt32 = 0xC9B6F2
    static let floor: UInt32 = 0xBDB4F0
    static let gold: UInt32 = 0xFFC93C
}

extension Font {
    static func toon(_ size: CGFloat, _ weight: Font.Weight = .heavy) -> Font { .system(size: size, weight: weight, design: .rounded) }
}

// MARK: - Sons et vibrations

enum Sound: String {
    case pop, coin, clack, win, aww, plop, motor, winch, insert, music

    private static var players: [Sound: AVAudioPlayer] = [:]

    private static func player(_ s: Sound) -> AVAudioPlayer? {
        if let p = players[s] { return p }
        guard let url = Bundle.main.url(forResource: s.rawValue, withExtension: "wav"),
              let p = try? AVAudioPlayer(contentsOf: url) else { return nil }
        p.enableRate = true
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

    /// Lance ou arrête un son qui tourne en boucle (les moteurs de la pince, la musique).
    /// `rate` : plus ou moins vite, donc plus ou moins aigu (le treuil remonte plus vite qu'il ne descend).
    static func loop(_ s: Sound, on: Bool, volume: Float = 1, rate: Float = 1) {
        guard let p = player(s) else { return }
        if on {
            p.rate = rate
            p.volume = volume
            guard !p.isPlaying else { return }
            p.numberOfLoops = -1
            p.play()
        } else if p.isPlaying {
            p.pause()
        }
    }

    /// Coupe les moteurs.
    static func stopMotors() {
        loop(.motor, on: false)
        loop(.winch, on: false)
    }
}

/// Les vibrations. Chaque moment de la partie a la sienne : on sent la pince travailler sans regarder.
enum Haptics {
    static var enabled = true

    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let notice = UINotificationFeedbackGenerator()
    private static let select = UISelectionFeedbackGenerator()

    private static func hit(_ generator: UIImpactFeedbackGenerator, _ strength: CGFloat, after delay: Double = 0) {
        guard enabled else { return }
        if delay == 0 {
            generator.impactOccurred(intensity: strength)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
                if enabled { generator.impactOccurred(intensity: strength) }
            }
        }
    }

    /// Un bouton de l'interface.
    static func tap() { hit(light, 0.7) }
    /// Le gros bouton rouge : la pince part.
    static func press() { hit(medium, 1); heavy.prepare(); rigid.prepare() }
    /// Le manche passe d'une direction à une autre : un cran, comme sur un vrai manche à huit positions.
    static func detent() {
        guard enabled else { return }
        select.selectionChanged()
        select.prepare()
    }
    /// Le manche arrive en bout de course.
    static func stop() { hit(rigid, 0.55) }
    /// Le manche relâché revient au centre.
    static func spring() { hit(light, 0.5); hit(soft, 0.3, after: 0.07) }
    /// Une secousse de la pince ou d'un doudou, plus ou moins forte (0 à 1).
    static func shake(_ strength: CGFloat) {
        hit(strength > 0.6 ? medium : soft, 0.3 + 0.7 * strength)
    }
    /// Le chariot tape le bord de la machine.
    static func bump() { hit(rigid, 0.9); hit(medium, 0.5, after: 0.06) }
    /// Le treuil qui tourne : un petit cran, répété tant que la pince bouge.
    static func tick(_ strength: CGFloat) { hit(soft, strength) }
    /// Les griffes se referment : un claquement sec.
    static func clack() { hit(rigid, 0.9) }
    /// Un doudou est pris : un choc franc, puis son poids au bout du câble.
    static func grab() { hit(heavy, 1); hit(soft, 0.8, after: 0.13) }
    /// Les griffes se referment sur rien : deux petits coups dans le vide.
    static func miss() { hit(light, 0.6, after: 0.05); hit(soft, 0.4, after: 0.17) }
    /// Le doudou glisse et retombe.
    static func slip() {
        guard enabled else { return }
        notice.notificationOccurred(.warning)
        hit(medium, 0.7, after: 0.42)
    }
    /// La pince s'ouvre au-dessus de la trappe.
    static func release() { hit(light, 0.8) }
    /// Le doudou tombe dans le bac.
    static func plop() { hit(heavy, 0.85); hit(soft, 0.5, after: 0.1) }
    /// Gagné.
    static func success() { if enabled { notice.notificationOccurred(.success) } }
    /// De nouveaux doudous tombent dans la machine.
    static func rain() {
        for i in 0..<5 { hit(soft, 0.55, after: 0.35 + Double(i) * 0.09) }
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

// MARK: - La partie

// MARK: - Le calendrier de l'Avent

/// Ce que cache une case du calendrier.
enum AdventGift: Equatable {
    case coins(Int)
    case plush(Species)
}

enum Advent {
    private static func monthDay(_ date: Date) -> (month: Int, day: Int, year: Int) {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return (c.month ?? 1, c.day ?? 1, c.year ?? 2026)
    }

    /// L'année du calendrier en cours : début janvier appartient encore au Noël d'avant.
    static func year(_ date: Date = Date()) -> Int {
        let now = monthDay(date)
        return now.month == 1 ? now.year - 1 : now.year
    }

    /// La dernière case qu'on peut ouvrir aujourd'hui : 0 avant le 1er décembre, 24 à partir du 24 et jusqu'au
    /// 6 janvier, pour rattraper les cases manquées.
    static func day(_ date: Date = Date()) -> Int {
        #if DEBUG
        let forced = UserDefaults.standard.integer(forKey: "adventDay")
        if forced > 0 { return min(24, forced) }
        #endif
        let now = monthDay(date)
        if now.month == 12 { return min(24, now.day) }
        if now.month == 1, now.day <= 6 { return 24 }
        // Fin novembre, les testeurs (TestFlight) peuvent déjà essayer les trois premières cases.
        if now.month == 11, now.day >= 25, Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt" { return 3 }
        return 0
    }

    /// Le calendrier et la machine de Noël sont là du 25 novembre au 6 janvier.
    static func visible(_ date: Date = Date()) -> Bool {
        #if DEBUG
        if UserDefaults.standard.integer(forKey: "adventDay") > 0 { return true }
        #endif
        let now = monthDay(date)
        return now.month == 12 || (now.month == 11 && now.day >= 25) || (now.month == 1 && now.day <= 6)
    }

    static func gift(_ day: Int) -> AdventGift {
        switch day {
        case 6: return .plush(.gingerbread)
        case 12: return .plush(.pinetree)
        case 18: return .plush(.gift)
        case 24: return .plush(.santa)
        case 10, 20: return .coins(50)
        default: return .coins(15 + ((day * 7) % 4) * 5)
        }
    }
}

struct Prize: Equatable {
    let species: Species
    let isNew: Bool
    let reward: Int
}

/// Tout ce qui dure : les pièces, la collection, les réglages. Relie la machine, le suivi de la tête et l'écran.
@Observable
final class Game {
    static let cost = 10
    /// Le nombre d'essais qu'achète une pièce.
    static let triesPerCoin = 3
    /// Où sont rangés les réglages du relief faits à la main. Le nom a changé quand la mesure a changé de repère :
    /// les anciens réglages ne valaient plus.
    static let tuningKey = "tuning3"
    /// Le cadeau du jour, pour ceux qui n'ont pas le Pass : de quoi jouer trois pièces.
    static let gift = 30
    /// Ce que le Pass remet dans la bourse dès qu'elle est vide, autant de fois qu'on veut.
    static let refill = 100

    var coins: Int
    var owned: [String: Int]
    var busy = false
    var prize: Prize?
    var lastPrize: Species?
    var delta: Int?
    var deltaTick = 0
    var soundOn: Bool
    var musicOn: Bool
    var hapticsOn: Bool
    /// Le jour où le dernier cadeau a été pris (année-mois-jour).
    var lastGiftDay: String
    /// Le mode facile : les prises tiennent même quand la pince est moins bien centrée.
    var easy: Bool
    /// 0 : à plat, 1 : relief normal, 2 : relief accentué.
    var depth: Int
    var introSeen: Bool
    var tracking: HeadTracker.Mode = .none
    /// Le visage est-il vu par la caméra, et à combien de centimètres ?
    var faceSeen = false
    var faceDistance = 0
    /// Où est la tête par rapport au point « bien en face », en centimètres : vers la droite, vers le haut.
    var faceRight = 0
    var faceUp = 0
    /// Quand le film de présentation a commencé, s'il tourne : les légendes s'affichent d'après lui.
    var filmStart: Date?
    /// L'affiche : la machine seule, sans commandes, pour les vidéos de la fiche App Store.
    var poster = false
    /// Le réglage du relief en cours : 0 « mets-toi en face », 1 « va à droite », 2 « monte ». `nil` : pas de réglage.
    var tuningStep: Int?
    var tuningHint: String?
    /// La charnière de l'iPhone Duo est-elle à moitié pliée ? (Pose « ordinateur portable » ou « livre ».)
    var halfFolded = false
    /// Vrai : suivre le visage avec la caméra ordinaire, sans passer par le capteur 3D.
    var simpleCamera: Bool
    var showCollection = false
    var showSettings = false

    let machine = Machine()
    let tracker = HeadTracker()
    private var active = true
    private var winchTimer: Timer?
    /// De combien le manche est poussé, de 0 à 1.
    @ObservationIgnored private var push: CGFloat = 0
    /// Vrai pendant une mise en scène pour les captures : le point de vue est imposé, rien n'est enregistré.
    private var staged = false
    private let store = UserDefaults.standard

    init() {
        coins = store.object(forKey: "coins") as? Int ?? 60
        owned = store.dictionary(forKey: "owned") as? [String: Int] ?? [:]
        soundOn = store.object(forKey: "soundOn") as? Bool ?? true
        musicOn = store.object(forKey: "musicOn") as? Bool ?? true
        simpleCamera = store.bool(forKey: "simpleCamera")
        easy = store.bool(forKey: "easy")
        lastGiftDay = store.string(forKey: "lastGiftDay") ?? ""
        adventOpened = Set(store.array(forKey: "advent-\(Advent.year())") as? [Int] ?? [])
        // Pendant les fêtes, on arrive sur la machine de Noël ; le reste de l'année, elle est rangée.
        let chosen = store.string(forKey: "theme").flatMap { Theme(rawValue: $0) }
        theme = Advent.visible() ? (chosen ?? .christmas) : .classic
        // Avant, une pièce valait un seul essai et se notait par un oui ou un non.
        tries = store.object(forKey: "tries") as? Int ?? (store.bool(forKey: "credit") ? 1 : 0)
        let haptics = store.object(forKey: "hapticsOn") as? Bool ?? true
        hapticsOn = haptics
        Haptics.enabled = haptics
        depth = store.object(forKey: "depth") as? Int ?? 1
        introSeen = store.bool(forKey: "introSeen")
        if let last = store.string(forKey: "lastPrize") { lastPrize = Species(rawValue: last) }

        machine.onEvent = { [weak self] event in self?.handle(event) }
        tracker.onEye = { [weak self] eye in
            guard let self else { return }
            self.machine.setEye(eye)
            if self.guide == 1, let eye {
                DispatchQueue.main.async { self.guideHead(eye.x) }
            }
        }
        tracker.onMode = { [weak self] mode in self?.tracking = mode }
        tracker.onSeen = { [weak self] seen, head in
            guard let self else { return }
            self.faceSeen = seen
            self.faceRight = Int((head.x * 100).rounded())
            self.faceUp = Int((head.y * 100).rounded())
            self.faceDistance = Int((head.z * 100).rounded())
        }
        tracker.prefersCamera = simpleCamera
        machine.setGain(gain)
        machine.setEasy(easy)
        machine.setGolden(shop.owned)

        #if DEBUG
        if let shot = store.string(forKey: "shot"), !shot.isEmpty { stage(shot); return }
        #endif
        machine.setTheme(theme)
        if introSeen { begin() }
    }

    private var gain: Float { depth == 0 ? 0 : (depth == 1 ? 1 : 1.7) }

    var collected: Int { Species.allCases.filter { (owned[$0.rawValue] ?? 0) > 0 }.count }
    /// Les essais qu'il reste. Une pièce glissée dans la fente en donne trois, comme sur une vraie machine.
    var tries: Int
    /// Reste-t-il au moins un essai ? Il en faut un pour bouger la pince et la faire descendre.
    var credit: Bool { tries > 0 }
    /// Avance d'un cran quand on appuie sur le bouton sans avoir mis de pièce : la pièce s'agite pour le rappeler.
    var nudge = 0

    var canInsert: Bool { !credit && coins >= Game.cost && prize == nil }
    var canDrop: Bool { !busy && prize == nil && credit }
    var broke: Bool { !busy && !credit && coins < Game.cost }

    /// Après l'écran d'accueil : la musique et le suivi de la tête démarrent.
    func begin() {
        if !introSeen {
            introSeen = true
            store.set(true, forKey: "introSeen")
            // La toute première partie est guidée par les doudous.
            if !staged, !store.bool(forKey: "guideSeen") { startGuide() }
        }
        if depth > 0, !staged { tracker.start() }
        Sound.loop(.music, on: musicOn && active, volume: 0.35)
    }

    func setActive(_ on: Bool) {
        active = on
        machine.setStick(.zero)
        guard introSeen else { return }
        if on {
            if depth > 0, !staged { tracker.start() }
        } else {
            tracker.stop()
            Sound.stopMotors()
            winch(false)
        }
        Sound.loop(.music, on: on && musicOn, volume: 0.35)
    }

    /// Le manche. Tant qu'aucune pièce n'est dans la fente, la pince ne bouge pas.
    func stick(_ v: CGSize) {
        push = credit ? min(1, hypot(v.width, v.height)) : 0
        if guide == 3, credit, !guidePushed, hypot(v.width, v.height) > 0.5 {
            // Le manche a bougé : on laisse le temps de viser, puis on montre le bouton.
            guidePushed = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in self?.guideReached(4) }
        }
        machine.setStick(credit ? SIMD2<Float>(Float(v.width), Float(v.height)) : SIMD2<Float>(0, 0))
    }

    /// On a touché une commande sans avoir payé : la pièce s'agite pour le rappeler.
    func refuse() {
        guard !busy, prize == nil, !credit else { return }
        nudge += 1
        Haptics.miss()
    }

    /// Le joueur glisse une pièce dans la fente : la partie est payée.
    func insertCoin() {
        guard canInsert else { return }
        coins -= Game.cost
        tries = Game.triesPerCoin
        flash(-Game.cost)
        save()
        say(.insert)
        Haptics.clack()
        guideReached(3)
    }

    func drop() {
        guard canDrop else {
            // Pas de pièce dans la fente : on le rappelle.
            refuse()
            return
        }
        tries -= 1
        machine.setStick(SIMD2<Float>(0, 0))
        save()
        Haptics.press()
        busy = true
        machine.drop()
        guideReached(5)
    }

    // MARK: iPhone Duo à moitié plié

    /// L'angle de la pliure, en degrés, quand l'appareil sait le dire.
    @ObservationIgnored var hingeAngle: Double? {
        didSet { updateFold() }
    }
    /// La vue est en mode « portable » : la machine sur la moitié relevée, le pupitre sur la moitié posée à plat.
    @ObservationIgnored var deckPose = false {
        didSet { if oldValue != deckPose { updateFold() } }
    }

    /// Dit au suivi de la tête de combien la moitié relevée est redressée : la caméra, elle, est sur la moitié à plat.
    private func updateFold() {
        guard deckPose else {
            if tracker.fold != nil { tracker.fold = nil }
            return
        }
        let angle = min(150, max(60, hingeAngle ?? 95))
        tracker.fold = Float((180 - angle) * .pi / 180)
    }

    // MARK: La première partie, guidée par les doudous

    /// L'étape du guide : 1 bouger la tête, 2 mettre la pièce, 3 déplacer la pince, 4 appuyer sur le bouton,
    /// 5 bravo. `nil` : pas de guide.
    var guide: Int?
    @ObservationIgnored private var guideSwing: (low: Float, high: Float)?
    @ObservationIgnored private var guideArmed = Date()
    @ObservationIgnored private var guidePushed = false

    func startGuide() {
        guideSwing = nil
        guidePushed = false
        // Le temps de lire la bulle avant de compter les mouvements de tête.
        guideArmed = Date().addingTimeInterval(1.2)
        guide = 1
        // Sans caméra ni inclinaison, rien ne bougera : on n'attend pas indéfiniment.
        DispatchQueue.main.asyncAfter(deadline: .now() + 15) { [weak self] in
            if self?.guide == 1 { self?.guideReached(2) }
        }
    }

    /// Le joueur a fait ce qu'on lui demandait : on passe à la suite, jamais en arrière.
    func guideReached(_ step: Int) {
        guard let now = guide, now < step, now < 5 else { return }
        // La pièce est déjà dans la fente : on ne la redemande pas.
        guide = step == 2 && credit ? 3 : step
        if step < 5 {
            say(.pop)
            Haptics.tap()
        } else {
            store.set(true, forKey: "guideSeen")
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.2) { [weak self] in
                if self?.guide == 5 { self?.guide = nil }
            }
        }
    }

    /// Depuis les réglages : l'accueil et la partie guidée recommencent.
    func replayIntro() {
        guard !busy else { return }
        showSettings = false
        guide = nil
        store.set(false, forKey: "guideSeen")
        introSeen = false
        say(.pop)
        Haptics.tap()
    }

    func endGuide() {
        guide = nil
        store.set(true, forKey: "guideSeen")
    }

    /// La tête est allée d'un côté puis de l'autre : le joueur a vu le relief.
    private func guideHead(_ x: Float) {
        guard guide == 1, Date() > guideArmed else { return }
        var swing = guideSwing ?? (low: x, high: x)
        swing.low = min(swing.low, x)
        swing.high = max(swing.high, x)
        guideSwing = swing
        if swing.high - swing.low > 0.07 { guideReached(2) }
    }

    // MARK: Les pièces offertes et le Pass

    let shop = Shop()
    var showPass = false
    /// Passe à vrai quand le jeu voudrait une note sur l'App Store ; la vue la demande puis le remet à faux.
    var askReview = false

    private static func today() -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    /// Le cadeau du jour est-il encore à prendre ?
    var giftReady: Bool { shop.owned || lastGiftDay != Game.today() }

    /// La bourse est vide : avec le Pass elle se remplit ; sinon c'est le cadeau du jour, une fois par jour.
    func takeGift() {
        guard broke else { return }
        guard giftReady else {
            showPass = true
            Haptics.tap()
            return
        }
        let amount = shop.owned ? Game.refill : Game.gift
        coins += amount
        if !shop.owned {
            lastGiftDay = Game.today()
            store.set(lastGiftDay, forKey: "lastGiftDay")
        }
        flash(amount)
        save()
        say(.coin)
        Haptics.success()
    }

    /// Au lancement, et quand le Pass arrive : la pince prend sa couleur.
    func passChanged() {
        machine.setGolden(shop.owned)
    }

    // MARK: Noël : la machine et le calendrier de l'Avent

    /// Le décor de la machine. La machine de Noël n'existe que pendant les fêtes.
    var theme: Theme
    var showAdvent = false
    /// Les cases déjà ouvertes cette année.
    var adventOpened: Set<Int>

    /// Une case attend-elle d'être ouverte ?
    var adventReady: Bool {
        let today = Advent.day()
        guard today > 0 else { return false }
        return (1...today).contains { !adventOpened.contains($0) }
    }

    func setTheme(_ t: Theme) {
        guard !busy, t != theme else { return }
        theme = t
        store.set(t.rawValue, forKey: "theme")
        machine.setTheme(t)
        say(.pop)
        Haptics.tap()
    }

    /// Ouvre une case du calendrier : des pièces (doublées avec le Pass), ou un doudou de Noël.
    func openDoor(_ day: Int) {
        guard day >= 1, day <= Advent.day(), !adventOpened.contains(day) else { return }
        adventOpened.insert(day)
        if !staged { store.set(Array(adventOpened), forKey: "advent-\(Advent.year())") }
        switch Advent.gift(day) {
        case .coins(let base):
            let amount = shop.owned ? base * 2 : base
            coins += amount
            flash(amount)
            say(.coin)
        case .plush(let species):
            let isNew = (owned[species.rawValue] ?? 0) == 0
            owned[species.rawValue, default: 0] += 1
            lastPrize = species
            showAdvent = false
            prize = Prize(species: species, isNew: isNew, reward: 0)
            say(.win)
        }
        Haptics.success()
        save()
    }

    func closePrize() {
        prize = nil
        say(.pop)
        Haptics.tap()
        // Après quelques doudous différents, une seule fois par version : le moment de demander une note.
        // Pas dans les versions d'essai, où la demande s'afficherait à chaque fois (captures, films).
        #if !DEBUG
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
        if guide == nil, collected >= 4, store.string(forKey: "reviewAsked") != version {
            store.set(version, forKey: "reviewAsked")
            askReview = true
        }
        #endif
    }

    func setEasy(_ on: Bool) {
        easy = on
        machine.setEasy(on)
        Haptics.tap()
        save()
    }

    func setHaptics(_ on: Bool) {
        hapticsOn = on
        Haptics.enabled = on
        if on { Haptics.grab() } else { winch(false) }
        save()
    }

    /// Le treuil : de petits crans tant que la pince se déplace, plus marqués quand elle descend ou remonte.
    private func winch(_ on: Bool) {
        winchTimer?.invalidate()
        winchTimer = nil
        guard on, hapticsOn, active else { return }
        winchTimer = Timer.scheduledTimer(withTimeInterval: 0.13, repeats: true) { [weak self] _ in
            guard let self else { return }
            // Plus on pousse le manche, plus on sent le chariot rouler.
            Haptics.tick(self.busy ? 0.42 : 0.16 + 0.3 * self.push)
        }
    }

    func setSound(_ on: Bool) {
        soundOn = on
        if !on { Sound.stopMotors() }
        save()
    }

    func setMusic(_ on: Bool) {
        musicOn = on
        Sound.loop(.music, on: on, volume: 0.35)
        save()
    }

    func setDepth(_ d: Int) {
        depth = d
        machine.setGain(gain)
        if d == 0 {
            tracker.stop()
            machine.setEye(nil)
        } else if !staged {
            tracker.start()
        }
        save()
    }

    // MARK: Le réglage du relief
    //
    // Chaque écran a le sien (l'écran extérieur et l'écran intérieur de l'iPhone Duo n'ont pas la même caméra,
    // et chaque sens de l'écran compte) : il est rangé sous une clé « largeur x hauteur / orientation ».

    private var screenKey = ""
    private var tuningPoints: [SIMD2<Float>] = []

    /// L'écran a changé (taille, sens, Duo ouvert ou fermé) : on reprend le réglage qui lui correspond.
    /// `inner` : c'est l'écran intérieur de l'iPhone Duo.
    func setScreen(_ key: String, inner: Bool) {
        guard key != screenKey else { return }
        screenKey = key
        // Le suivi se redresse tout seul d'après le visage : par défaut il n'y a rien à tourner, quel que soit l'écran.
        // Un réglage fait à la main (« Régler le relief ») garde la priorité.
        let saved = (store.dictionary(forKey: Game.tuningKey) as? [String: [Int]])?[key]
        if let saved, saved.count == 3 {
            tracker.mapping = HeadTracker.Mapping(swapped: saved[0] == 1, signX: Float(saved[1]), signY: Float(saved[2]))
        } else {
            tracker.mapping = HeadTracker.Mapping()
        }
    }

    func startTuning() {
        showSettings = false
        tuningPoints = []
        tuningHint = nil
        tuningStep = 0
        Haptics.tap()
    }

    func cancelTuning() {
        tuningStep = nil
        tuningHint = nil
    }

    /// Le joueur a pris la pose demandée : on note où est sa tête et on passe à la suite.
    func tuningNext() {
        guard let step = tuningStep else { return }
        guard faceSeen, let raw = tracker.lastRaw else {
            tuningHint = T("Je ne vois pas ton visage. Place-toi face à l'écran, dans la lumière.",
                           "I can't see your face. Sit in front of the screen, in good light.")
            return
        }
        tuningHint = nil
        Haptics.tap()
        tuningPoints.append(raw)
        if step < 2 {
            if step == 1, simd_distance(tuningPoints[1], tuningPoints[0]) < 0.025 {
                tuningPoints.removeLast()
                tuningHint = T("Décale-toi un peu plus vers la droite.", "Move a bit further to the right.")
                return
            }
            tuningStep = step + 1
            return
        }
        guard let mapping = HeadTracker.Mapping.from(right: tuningPoints[1] - tuningPoints[0], up: tuningPoints[2] - tuningPoints[0]) else {
            tuningPoints.removeLast()
            tuningHint = T("Je n'ai pas vu ta tête monter. Lève-la un peu plus, ou baisse l'appareil.",
                           "I didn't see your head go up. Raise it a bit more, or lower the device.")
            return
        }
        tracker.mapping = mapping
        tracker.recenter(onRaw: tuningPoints[0])
        var all = store.dictionary(forKey: Game.tuningKey) as? [String: [Int]] ?? [:]
        all[screenKey] = [mapping.swapped ? 1 : 0, Int(mapping.signX), Int(mapping.signY)]
        store.set(all, forKey: Game.tuningKey)
        tuningStep = nil
        say(.win, volume: 0.6)
        Haptics.success()
    }

    func setSimpleCamera(_ on: Bool) {
        simpleCamera = on
        tracker.prefersCamera = on
        if depth > 0, !staged {
            tracker.stop()
            tracker.start()
        }
        save()
    }

    func recenter() {
        tracker.recenter()
        say(.pop)
        Haptics.tap()
    }

    func say(_ s: Sound, volume: Float = 1) {
        if soundOn { Sound.play(s, volume: volume) }
    }

    private func flash(_ amount: Int) {
        delta = amount
        deltaTick += 1
        let tick = deltaTick
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.3) { [weak self] in
            if self?.deltaTick == tick { self?.delta = nil }
        }
    }

    private func handle(_ event: Machine.Event) {
        switch event {
        case .busy(let on):
            busy = on
            // Dans le film, c'est le pilote automatique qui lâche la pince : l'essai est compté ici.
            if on, filmStart != nil, tries > 0 { tries -= 1 }
        case .motor(let motion):
            let audible = soundOn && active
            Sound.loop(.motor, on: motion == .travel && audible, volume: 0.45)
            Sound.loop(.winch, on: (motion == .down || motion == .up) && audible, volume: 0.55, rate: motion == .up ? 1.22 : 0.92)
            winch(motion != .still)
        case .clack:
            say(.clack)
            Haptics.clack()
        case .grabbed:
            Haptics.grab()
        case .missed:
            Haptics.miss()
        case .slipped:
            say(.aww, volume: 0.8)
            Haptics.slip()
        case .released:
            Haptics.release()
        case .bumped:
            say(.clack, volume: 0.3)
            Haptics.bump()
        case .shake(let strength):
            Haptics.shake(CGFloat(strength))
        case .restocked:
            say(.pop, volume: 0.6)
            Haptics.rain()
        case .plop:
            say(.plop)
            Haptics.plop()
        case .won(let species):
            let isNew = (owned[species.rawValue] ?? 0) == 0
            owned[species.rawValue, default: 0] += 1
            coins += species.rarity.reward
            lastPrize = species
            save()
            // Le doudou tombe dans la trappe, puis la carte arrive.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                guard let self else { return }
                self.prize = Prize(species: species, isNew: isNew, reward: species.rarity.reward)
                self.flash(species.rarity.reward)
                self.say(.win)
                Haptics.success()
            }
        }
    }

    private func save() {
        guard !staged else { return }
        store.set(coins, forKey: "coins")
        store.set(owned, forKey: "owned")
        store.set(soundOn, forKey: "soundOn")
        store.set(musicOn, forKey: "musicOn")
        store.set(hapticsOn, forKey: "hapticsOn")
        store.set(easy, forKey: "easy")
        store.set(simpleCamera, forKey: "simpleCamera")
        store.set(tries, forKey: "tries")
        store.set(depth, forKey: "depth")
        store.set(lastPrize?.rawValue, forKey: "lastPrize")
    }

    #if DEBUG
    /// Mises en scène pour les captures d'écran (`-shot side`, `-shot grab`…). Rien n'est enregistré.
    private func stage(_ shot: String) {
        staged = true
        // La pince de démonstration vise juste, mais le hasard du tissu ne doit pas faire rater la capture.
        machine.setEasy(true)
        introSeen = shot != "intro"
        coins = 240
        soundOn = false
        musicOn = false
        owned = ["frog": 3, "bunny": 1, "whale": 2, "mushroom": 1, "strawberry": 1, "panda": 1, "star": 1]
        lastPrize = .bunny
        tracking = .face
        faceSeen = true
        faceDistance = 38
        faceRight = 4
        faceUp = 2
        if shot.hasPrefix("guide") { guide = Int(shot.dropFirst(5)) ?? 1 }
        // Les captures montrent la machine de toujours, sauf celles de Noël.
        theme = shot == "noel" || shot == "advent" ? .christmas : .classic
        if theme == .christmas { machine.setTheme(.christmas) }
        adventOpened = []
        switch shot {
        case "left": machine.setEye(SIMD3<Float>(-0.17, 0.05, 0.36))
        case "right": machine.setEye(SIMD3<Float>(0.17, 0.02, 0.36))
        case "high": machine.setEye(SIMD3<Float>(0.03, 0.2, 0.34))
        case "plain": machine.usePlainCamera()
        case "tuning": tuningStep = 1
        case "pass": showPass = true
        case "advent":
            UserDefaults.standard.set(9, forKey: "adventDay")
            adventOpened = [1, 2, 3, 4, 5, 6, 7]
            showAdvent = true
        case "noel": UserDefaults.standard.set(9, forKey: "adventDay")
        case "broke": coins = 0; lastGiftDay = Game.today()
        case "tries": tries = 2
        case "poster":
            poster = true
            let zoom = store.double(forKey: "posterZoom")
            machine.poster(zoom: zoom > 0 ? Float(zoom) : 2.2)
        case "film":
            // Le film de présentation : la vue tourne, une pièce entre dans la fente, la pince attrape le nuage.
            coins = 120
            tries = 0
            filmStart = Date()
            machine.film()
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.8) { [weak self] in
                guard let self else { return }
                self.coins -= Game.cost
                self.tries = Game.triesPerCoin
                self.flash(-Game.cost)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 4.0) { [weak self] in self?.machine.fetchStar() }
        case "laptop": halfFolded = true
        case "grab":
            machine.setEye(SIMD3<Float>(-0.1, 0.07, 0.36))
            machine.demo(freezeOnLift: true)
            busy = true
        case "win":
            machine.demo(freezeOnLift: false)
            busy = true
        case "collection": showCollection = true
        case "settings": showSettings = true
        case "all": owned = Dictionary(uniqueKeysWithValues: Species.allCases.map { ($0.rawValue, 1) }); showCollection = true
        default: break
        }
    }
    #endif
}
