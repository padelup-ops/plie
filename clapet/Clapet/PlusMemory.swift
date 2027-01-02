import Foundation

/// Ce que l'App Store répond sur Foldly+.
enum PlusAnswer {
    /// Un achat (ou un abonnement) en cours.
    case owned
    /// La preuve que c'est fini : achat remboursé, ou abonnement terminé.
    case ended
    /// Rien du tout. Pas une preuve : juste après le lancement, hors connexion ou après un redémarrage, StoreKit
    /// répond parfois « aucun achat » à quelqu'un qui a payé.
    case nothing
}

/// Foldly+ gardé en mémoire d'un lancement à l'autre. Sans ça, à chaque lancement, Foldly se croyait sans Foldly+
/// jusqu'à la réponse de l'App Store, et pouvait montrer l'écran d'achat à quelqu'un qui a déjà payé.
struct PlusMemory: Equatable {
    /// Foldly+ était acheté, et rien de sûr ne dit le contraire.
    var active = false
    /// Depuis quand l'App Store ne répond plus rien.
    var nothingSince: Date?

    /// Sans aucune trace de l'achat pendant tout ce temps (compte Apple changé, par exemple), Foldly+ s'arrête.
    static let patience: TimeInterval = 7 * 86_400
    /// Un abonnement à peine terminé a peut-être été renouvelé sans que l'iPhone le sache encore.
    static let renewalMargin: TimeInterval = 2 * 86_400

    /// `sure` : app à l'écran et iPhone déverrouillé ; sinon, seule une bonne nouvelle compte.
    mutating func note(_ answer: PlusAnswer, sure: Bool, now: Date = Date()) {
        switch answer {
        case .owned:
            active = true
            nothingSince = nil
        case .ended:
            guard sure else { return }
            active = false
            nothingSince = nil
        case .nothing:
            guard sure, active else { return }
            // Une date dans le futur (horloge changée) ne doit pas bloquer l'attente.
            guard let since = nothingSince, since <= now else { nothingSince = now; return }
            if now.timeIntervalSince(since) >= Self.patience {
                active = false
                nothingSince = nil
            }
        }
    }

    /// Sans achat en cours : ce que dit la dernière transaction connue de chaque offre.
    static func answer(lifetimeRevoked: Bool?, yearRevoked: Bool?, yearEnds: Date?, now: Date = Date()) -> PlusAnswer {
        // L'achat à vie existe et n'est pas remboursé : il est toujours valable.
        if lifetimeRevoked == false { return .owned }
        if let yearRevoked {
            if yearRevoked { return .ended }
            guard let yearEnds, yearEnds.addingTimeInterval(renewalMargin) < now else { return .nothing }
            return .ended
        }
        return lifetimeRevoked == true ? .ended : .nothing
    }

    private static let sinceKey = "plusNothingSince"

    /// `known` : Foldly+ était actif la dernière fois (réglage « plusActive », ou le coffre partagé).
    static func load(known: Bool, _ d: UserDefaults = .standard) -> PlusMemory {
        let t = d.double(forKey: sinceKey)
        return PlusMemory(active: known, nothingSince: known && t > 0 ? Date(timeIntervalSince1970: t) : nil)
    }

    func save(_ d: UserDefaults = .standard) {
        if let nothingSince { d.set(nothingSince.timeIntervalSince1970, forKey: Self.sinceKey) } else { d.removeObject(forKey: Self.sinceKey) }
    }
}
