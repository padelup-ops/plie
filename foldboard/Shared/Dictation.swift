import Foundation

/// La dictée. iOS n'ouvre jamais le micro à un clavier : c'est l'app Foldboard qui l'ouvre (une fois, quelques
/// secondes au premier usage), puis reste prête en arrière-plan (12 heures après la dernière dictée), micro fermé tant qu'on
/// ne dicte pas. Le clavier lui parle par
/// des notifications du système (sans contenu), et le texte passe par le trousseau partagé.
/// La voix est transcrite sur l'iPhone (reconnaissance d'Apple, sans internet) : rien n'est envoyé ni gardé.
enum KBDictation {
    /// La langue de la dictée : celle de la disposition du clavier.
    static func localeID() -> String {
        switch KBVault.loadSettings().layout {
        case .azerty: return "fr-FR"
        case .qwertz: return "de-DE"
        case .spanish: return "es-ES"
        case .swedish: return "sv-SE"
        case .qwerty: return Locale.current.language.languageCode?.identifier == "en" ? Locale.current.identifier : "en-US"
        }
    }

    static let ping = "com.padelup.foldboard.dict.ping"
    static let pong = "com.padelup.foldboard.dict.pong"
    static let start = "com.padelup.foldboard.dict.start"
    static let stop = "com.padelup.foldboard.dict.stop"
    static let update = "com.padelup.foldboard.dict.update"
    /// L'app n'a pas pu ouvrir le micro en arrière-plan : le clavier la ramène au premier plan une fois.
    static let needApp = "com.padelup.foldboard.dict.needapp"
    static let url = URL(string: "foldboard://dictate")!
    /// Combien de temps l'app reste prête sans dictée (micro fermé : pas de point orange). Pendant ce temps, elle
    /// reste éveillée en arrière-plan avec un son muet, ce qui use la batterie : 12 heures, c'était l'app éveillée
    /// toute la journée (Joshua, 15 h en arrière-plan). 20 minutes après la dernière dictée, puis elle s'endort ;
    /// la dictée suivante passe par celle du clavier, ou rouvre l'app une fois.
    static let sessionMinutes: Double = 20

    /// Ce que l'app a entendu : le texte (partiel ou final) et un numéro de dictée.
    struct State: Codable, Equatable {
        var text = ""
        var final = false
        var seq = 0
        /// Le niveau de la voix (0 à 1), pour les barres du panneau.
        var level: Float? = nil
    }

    static func post(_ name: String) {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(),
                                             CFNotificationName(name as CFString), nil, nil, true)
    }

    private static var handlers: [String: () -> Void] = [:]
    private static var registered = Set<String>()
    private static let lock = NSLock()

    /// Écoute une notification (une seule fonction par nom ; la dernière remplace la précédente).
    static func observe(_ name: String, _ handler: @escaping () -> Void) {
        lock.lock()
        handlers[name] = handler
        let first = registered.insert(name).inserted
        lock.unlock()
        guard first else { return }
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), nil, { _, _, name, _, _ in
            guard let n = name?.rawValue as String? else { return }
            KBDictation.fire(n)
        }, name as CFString, nil, .deliverImmediately)
    }

    static func stopObserving(_ name: String) {
        lock.lock()
        handlers[name] = nil
        lock.unlock()
    }

    fileprivate static func fire(_ name: String) {
        lock.lock()
        let h = handlers[name]
        lock.unlock()
        guard let h else { return }
        DispatchQueue.main.async { h() }
    }
}

/// La dictée d'Apple (et Parakeet) repartent parfois de zéro après un silence de quelques secondes : le texte partiel
/// redevient court. On garde alors ce qui avait été dit, pour que toute la dictée reste jusqu'à ce qu'on la ferme.
struct KBTranscriptMerger {
    private var committed = ""
    private var lastPartial = ""
    private var lastAt: Date?

    /// Les mots, sans majuscules ni ponctuation (le moteur ajoute un point ou une majuscule en reprenant la phrase).
    static func words(_ s: String) -> [String] {
        s.lowercased().split(whereSeparator: { $0.isWhitespace })
            .map { String($0.filter { $0.isLetter || $0.isNumber }) }.filter { !$0.isEmpty }
    }

    static func commonPrefix(_ a: [String], _ b: [String]) -> Int {
        var n = 0
        while n < a.count, n < b.count, a[n] == b[n] { n += 1 }
        return n
    }

    /// `now` : l'heure du résultat. Après un silence (plus d'une seconde sans résultat), un texte qui ne reprend pas
    /// l'essentiel du précédent est une nouvelle phrase : la précédente est gardée. Avant (Brett, 12/12), il fallait
    /// en plus que le nouveau texte soit nettement plus court et commence par un autre mot : en reprenant après une
    /// pause par une phrase plus longue, tout ce qui avait été dit avant disparaissait.
    mutating func merge(_ raw: String, at now: Date = Date()) -> String {
        let t = raw.trimmingCharacters(in: .whitespaces)
        let gap = lastAt.map { now.timeIntervalSince($0) } ?? 0
        lastAt = now
        let cw = Self.words(committed), tw = Self.words(t)
        // Le moteur a rendu tout le texte depuis le début : il fait foi.
        if !cw.isEmpty, Self.commonPrefix(cw, tw) >= min(3, cw.count) {
            committed = ""
            lastPartial = t
            return t
        }
        let pw = Self.words(lastPartial)
        let common = Self.commonPrefix(pw, tw)
        let restarted: Bool
        if pw.isEmpty {
            restarted = false
        } else if tw.isEmpty {
            restarted = true
        } else if gap >= 1.0 {
            restarted = common * 2 < pw.count
        } else {
            // Sans pause, le moteur corrige les derniers mots : seul un texte bien plus court, sans rien en commun,
            // est une reprise à zéro.
            restarted = common == 0 && tw.count + 1 < pw.count
        }
        if restarted { committed = Self.join(committed, lastPartial) }
        lastPartial = t
        return Self.join(committed, t)
    }
    static func join(_ a: String, _ b: String) -> String {
        let a = a.trimmingCharacters(in: .whitespaces), b = b.trimmingCharacters(in: .whitespaces)
        if a.isEmpty { return b }
        if b.isEmpty { return a }
        return a + " " + b
    }
}
