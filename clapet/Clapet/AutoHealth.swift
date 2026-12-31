// AutoHealth.swift — Foldly
//
// L'automatisation Raccourcis répond-elle encore ? Foldly ne peut pas le demander à iOS. Mais quand l'app est à
// l'écran, elle voit les vrais plis par la charnière : si l'automatisation ne suit pas, plusieurs fois de suite,
// c'est qu'elle est désactivée, supprimée ou vidée. Foldly le dit alors sur l'accueil, au lieu de laisser le compteur
// rater des plis en silence.
//
// Rien n'est affiché tant que tout marche. Rien ne quitte l'iPhone.
// Fichier sans interface (Foundation seulement) : il est essayé seul sur le Mac de compilation (tools/stats-test).

import Foundation

struct AutoHealth: Codable, Equatable {
    /// Dernier appel de l'automatisation « iPhone fermé » / « iPhone ouvert ».
    var closeLast: Date?
    var openLast: Date?
    /// Un pli (une ouverture) vu par la charnière, dont on attend encore l'appel.
    var pendingClose: Date?
    var pendingOpen: Date?
    /// Plis (ouvertures) vus par la charnière sans appel de l'automatisation, de suite.
    var closeMisses = 0
    var openMisses = 0
    /// « Ne plus me le dire » : jusqu'au prochain appel reçu.
    var muted = false
    /// Plus grand côté de l'écran actif au moment de l'appel (builds de test : pour savoir si l'écran dit
    /// « fermé » ou « ouvert » quand l'automatisation tourne).
    var closeScreen: Double?
    var openScreen: Double?
    /// Les derniers appels : fermé (true) ou ouvert, quand, et s'ils sont arrivés collés à un appel contraire.
    /// Une automatisation réglée sur « ouvert ou fermé » (ou les deux réglées ainsi) envoie les deux à chaque
    /// mouvement : chez Rubén (7/12), toujours par paires à 1 ou 2 s, et le temps ouvert ou fermé ne voulait rien dire.
    var prevClose: Bool?
    var prevAt: Date?
    var paired: [Bool] = []

    /// Délai laissé à l'automatisation pour suivre un pli vu par la charnière (elle arrive en 1 à 3 s d'habitude).
    static let window: TimeInterval = 20
    /// Nombre de plis sans réponse, de suite, avant de le signaler.
    static let alarm = 3
    /// Un « fermé » et un « ouvert » à moins de 4 s : le même mouvement, envoyé deux fois.
    static let pairGap: TimeInterval = 4

    init() {}

    enum CodingKeys: String, CodingKey {
        case closeLast, openLast, pendingClose, pendingOpen, closeMisses, openMisses, muted, closeScreen, openScreen, prevClose, prevAt, paired
    }

    /// Chaque champ est facultatif : une ancienne sauvegarde se relit toujours.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        closeLast = try c.decodeIfPresent(Date.self, forKey: .closeLast)
        openLast = try c.decodeIfPresent(Date.self, forKey: .openLast)
        pendingClose = try c.decodeIfPresent(Date.self, forKey: .pendingClose)
        pendingOpen = try c.decodeIfPresent(Date.self, forKey: .pendingOpen)
        closeMisses = try c.decodeIfPresent(Int.self, forKey: .closeMisses) ?? 0
        openMisses = try c.decodeIfPresent(Int.self, forKey: .openMisses) ?? 0
        muted = try c.decodeIfPresent(Bool.self, forKey: .muted) ?? false
        closeScreen = try c.decodeIfPresent(Double.self, forKey: .closeScreen)
        openScreen = try c.decodeIfPresent(Double.self, forKey: .openScreen)
        prevClose = try c.decodeIfPresent(Bool.self, forKey: .prevClose)
        prevAt = try c.decodeIfPresent(Date.self, forKey: .prevAt)
        paired = try c.decodeIfPresent([Bool].self, forKey: .paired) ?? []
    }

    // MARK: Ce que voit la charnière (app à l'écran)

    /// La charnière vient de voir le Duo se fermer.
    mutating func hingeClose(_ at: Date = Date()) {
        settle(at)
        // On n'attend rien d'une automatisation qui n'a jamais répondu : elle n'est pas installée.
        guard let last = closeLast else { return }
        if abs(at.timeIntervalSince(last)) <= Self.window {
            closeMisses = 0   // l'appel est arrivé juste avant
        } else {
            pendingClose = at
        }
    }

    /// La charnière vient de voir le Duo s'ouvrir.
    mutating func hingeOpen(_ at: Date = Date()) {
        settle(at)
        // L'automatisation « ouvert » est facultative : on ne l'attend que si elle a déjà répondu.
        guard let last = openLast else { return }
        if abs(at.timeIntervalSince(last)) <= Self.window {
            openMisses = 0
        } else {
            pendingOpen = at
        }
    }

    // MARK: Ce que dit l'automatisation

    mutating func autoClose(_ at: Date = Date(), screen: Double? = nil) {
        closeLast = at
        signal(close: true, at)
        pendingClose = nil
        closeMisses = 0
        muted = false
        if let screen { closeScreen = screen }
    }

    mutating func autoOpen(_ at: Date = Date(), screen: Double? = nil) {
        openLast = at
        signal(close: false, at)
        pendingOpen = nil
        openMisses = 0
        if let screen { openScreen = screen }
    }

    /// Note un appel, et s'il arrive collé à un appel contraire (les deux font alors partie de la même paire).
    private mutating func signal(close: Bool, _ at: Date) {
        var pair = false
        if let p = prevClose, let t = prevAt, p != close, abs(at.timeIntervalSince(t)) < Self.pairGap {
            pair = true
            if !paired.isEmpty { paired[paired.count - 1] = true }
        }
        paired.append(pair)
        if paired.count > 10 { paired.removeFirst(paired.count - 10) }
        prevClose = close
        prevAt = at
    }

    /// Les plis attendus depuis trop longtemps deviennent des plis sans réponse.
    mutating func settle(_ now: Date = Date()) {
        if let p = pendingClose, now.timeIntervalSince(p) > Self.window {
            closeMisses += 1
            pendingClose = nil
        }
        if let p = pendingOpen, now.timeIntervalSince(p) > Self.window {
            openMisses += 1
            pendingOpen = nil
        }
    }

    // MARK: Le verdict

    /// L'automatisation « fermé » ne répond plus : les plis ne sont plus comptés quand Foldly n'est pas à l'écran.
    var closeSilent: Bool { closeMisses >= Self.alarm }
    /// L'automatisation « ouvert » ne répond plus : le temps ouvert n'est plus mesuré.
    var openSilent: Bool { openMisses >= Self.alarm }
    /// À signaler sur l'accueil.
    var silent: Bool { !muted && (closeSilent || openSilent) }
    /// Presque tous les appels récents arrivent par paires « fermé + ouvert » : les automatisations sont mal réglées.
    var together: Bool {
        paired.count >= 4 && Double(paired.filter { $0 }.count) / Double(paired.count) >= 0.75
    }

    /// L'alerte « plus de nouvelles de l'automatisation » (AutoQuietAlert) : deux jours après le dernier appel, repoussée
    /// à 10 h si elle tombe la nuit (22 h – 9 h). (Un jour, au début : elle partait à tort chez qui laisse son Duo fermé
    /// plus de 24 h, un week-end ou un deuxième téléphone.)
    static let quietDelay: TimeInterval = 48 * 3600
    static func quietAlertDate(after last: Date, calendar cal: Calendar = .current) -> Date {
        let at = last.addingTimeInterval(quietDelay)
        let h = cal.component(.hour, from: at)
        guard h >= 22 || h < 9 else { return at }
        let day = h >= 22 ? (cal.date(byAdding: .day, value: 1, to: at) ?? at) : at
        return cal.date(bySettingHour: 10, minute: 0, second: 0, of: day) ?? at
    }

    // MARK: Sauvegarde (réglages de l'app)

    private static let key = "autoHealth"

    /// `seed` : la date du dernier comptage automatique connu avant cette version (l'automatisation « fermé » a
    /// donc déjà marché), pour suivre aussi les installations faites avant la mise à jour.
    static func load(seed: Date? = nil, _ defaults: UserDefaults = .standard) -> AutoHealth {
        if let data = defaults.data(forKey: key), let h = try? JSONDecoder().decode(AutoHealth.self, from: data) {
            return h
        }
        var h = AutoHealth()
        h.closeLast = seed
        return h
    }

    func save(_ defaults: UserDefaults = .standard) {
        if let data = try? JSONEncoder().encode(self) { defaults.set(data, forKey: Self.key) }
    }

    /// Pour les actions Raccourcis qui tournent sans le compteur de l'app.
    static func record(seed: Date? = nil, _ defaults: UserDefaults = .standard, _ change: (inout AutoHealth) -> Void) {
        var h = load(seed: seed, defaults)
        change(&h)
        h.save(defaults)
    }
}

// MARK: - Jamais mis en place

/// Le comptage automatique n'a encore jamais répondu. C'est la première cause des avis « ça ne compte pas » : l'accueil
/// ne montrait qu'une proposition discrète, même à qui avait installé l'automatisation sans qu'elle marche (iOS l'ajoute
/// souvent éteinte). Au bout de quelques plis, ou après une installation restée sans réponse, Foldly le dit clairement.
enum AutoSetup {
    static let installedKey = "autoSetupInstalledAt"
    static let guidedKey = "autoSetupGuided"
    static let remindedKey = "autoSetupReminded"

    /// Plis vus à l'écran avant de passer de la proposition à l'alerte.
    static let folds = 5
    /// Temps laissé entre « Installer » et le premier appel.
    static let patience: TimeInterval = 120
    /// Un seul rappel, un jour après le premier lancement (repoussé à 10 h s'il tombe la nuit).
    static let reminderDelay: TimeInterval = 24 * 3600

    static func needsHelp(autoLast: Date?, installed: Date?, folds: Int, now: Date = Date()) -> Bool {
        guard autoLast == nil else { return false }
        if let installed, now.timeIntervalSince(installed) > patience { return true }
        return folds >= Self.folds
    }

    static func reminderDate(from now: Date, calendar: Calendar = .current) -> Date {
        AutoHealth.quietAlertDate(after: now.addingTimeInterval(reminderDelay - AutoHealth.quietDelay), calendar: calendar)
    }
}

// MARK: - Les plis fantômes de la nuit

/// La nuit, Duo ouvert, en charge et verrouillé, iOS envoie parfois une rafale : « ouvert », « fermé » dans la même
/// seconde, puis « ouvert » trois secondes après, sans que personne ne touche au téléphone (journal d'un client, 28/12 :
/// un pli compté chaque nuit vers 1 h). Ne pas déduire de pli de l'ouverture ne suffisait pas : le « fermé » est un vrai
/// appel. Ce qui trahit la rafale, c'est une ouverture alors que le Duo est déjà ouvert.
/// Une fermeture seule reste comptée, même la nuit : c'est quelqu'un qui referme son Duo.
struct NightGhost: Codable, Equatable {
    /// La dernière ouverture reçue alors que le Duo était déjà ouvert.
    var strayOpen: Date?
    /// Une fermeture comptée dans ces conditions, et les chiffres d'avant : les deux automatisations partent en même
    /// temps, la fermeture peut donc arriver juste avant l'ouverture qui la trahit.
    var closedAt: Date?
    var before: ClapetStats?

    /// Après une fausse ouverture, la fermeture ignorée doit suivre de près.
    static let burst: TimeInterval = 10
    /// Fermeture puis ouverture : personne ne replie et rouvre un téléphone verrouillé aussi vite.
    static let flip: TimeInterval = 2

    enum Verdict: Equatable {
        case real
        /// À ne pas compter.
        case stray
        /// À ne pas compter, et la fermeture d'avant non plus : reprendre ces chiffres.
        case undo(ClapetStats)
    }

    static func isOpen(_ stats: ClapetStats) -> Bool {
        guard let opened = stats.lastOpen else { return false }
        return opened > (stats.lastClose ?? .distantPast)
    }

    /// `idle` : la nuit, en charge et verrouillé (FoldJournal.idleNight).
    mutating func open(_ stats: ClapetStats, idle: Bool, at now: Date = Date()) -> Verdict {
        defer { closedAt = nil; before = nil }
        guard idle else { strayOpen = nil; return .real }
        if Self.isOpen(stats) {
            strayOpen = now
            return .stray
        }
        if let closedAt, let before, now.timeIntervalSince(closedAt) >= 0, now.timeIntervalSince(closedAt) < Self.flip {
            strayOpen = now
            return .undo(before)
        }
        return .real
    }

    mutating func close(_ stats: ClapetStats, idle: Bool, at now: Date = Date()) -> Verdict {
        closedAt = nil
        before = nil
        guard idle else { strayOpen = nil; return .real }
        if let strayOpen, now.timeIntervalSince(strayOpen) >= 0, now.timeIntervalSince(strayOpen) < Self.burst { return .stray }
        if Self.isOpen(stats) {
            closedAt = now
            before = stats
        }
        return .real
    }

    // MARK: Sauvegarde (iOS peut relancer l'app entre deux signaux)

    private static let key = "nightGhost"

    static func judge(in defaults: UserDefaults = .standard, _ ask: (inout NightGhost) -> Verdict) -> Verdict {
        let saved = defaults.data(forKey: key).flatMap { try? JSONDecoder().decode(NightGhost.self, from: $0) } ?? NightGhost()
        var ghost = saved
        let verdict = ask(&ghost)
        if ghost != saved, let data = try? JSONEncoder().encode(ghost) { defaults.set(data, forKey: key) }
        return verdict
    }
}

// MARK: - Le test en direct (écran « Comptage automatique »)

/// « Ferme ton téléphone, puis rouvre-le » : Foldly voit le geste par la charnière et regarde si chaque
/// automatisation a suivi.
struct AutoTest: Equatable {
    var started: Date
    /// Ce que la charnière a vu depuis le début du test.
    var hingeClosed: Date?
    var hingeOpened: Date?

    /// Temps laissé à l'automatisation « ouvert » après la réouverture.
    static let grace: TimeInterval = 6
    /// Sans geste, le test s'arrête.
    static let timeout: TimeInterval = 90

    enum Phase: Equatable {
        /// En attente du geste. `closed` : le Duo est déjà refermé, il reste à le rouvrir.
        case waiting(closed: Bool)
        /// Rouvert : on laisse quelques secondes à l'automatisation.
        case checking
        case done(Result)
    }

    enum Result: Equatable {
        /// Les deux automatisations ont répondu.
        case both
        /// Les plis sont comptés ; l'automatisation « ouvert » (facultative) n'a pas répondu.
        case closeOnly
        /// Seule l'automatisation « ouvert » a répondu : les plis ne sont pas comptés.
        case openOnly
        /// Aucune n'a répondu.
        case none
        /// Foldly n'a pas vu le téléphone se fermer.
        case noGesture
        /// « Fermé » et « ouvert » sont arrivés ensemble (moins de 2 s), avant la réouverture : une automatisation
        /// réglée sur « ouvert ou fermé ». (On demande d'attendre deux secondes avant de rouvrir.)
        case together
    }

    func phase(_ health: AutoHealth, now: Date = Date()) -> Phase {
        let closeOK = health.closeLast.map { $0 >= started } ?? false
        let openOK = health.openLast.map { $0 >= started } ?? false
        if closeOK && openOK, let c = health.closeLast, let o = health.openLast,
           abs(c.timeIntervalSince(o)) < 2, hingeOpened.map({ o < $0 }) ?? true {
            return .done(.together)
        }
        if closeOK && openOK { return .done(.both) }
        if let reopened = hingeOpened {
            if now.timeIntervalSince(reopened) < Self.grace { return .checking }
            return .done(closeOK ? .closeOnly : openOK ? .openOnly : .none)
        }
        if now.timeIntervalSince(started) > Self.timeout {
            if closeOK { return .done(.closeOnly) }
            if openOK { return .done(.openOnly) }
            return .done(hingeClosed == nil ? .noGesture : .none)
        }
        return .waiting(closed: hingeClosed != nil || closeOK)
    }
}
