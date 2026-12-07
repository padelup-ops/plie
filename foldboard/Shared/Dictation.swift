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

    mutating func merge(_ raw: String) -> String {
        let t = raw.trimmingCharacters(in: .whitespaces)
        let head = String(committed.lowercased().prefix(14))
        // Le moteur a rendu tout le texte depuis le début : il fait foi.
        if !committed.isEmpty, !t.isEmpty, t.lowercased().hasPrefix(head) { committed = ""; lastPartial = t; return t }
        let prev = lastPartial.lowercased()
        let first = t.lowercased().split(separator: " ").first.map(String.init) ?? ""
        let restarted = !prev.isEmpty && (t.isEmpty || (t.count + 3 < prev.count && !prev.hasPrefix(first)))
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
