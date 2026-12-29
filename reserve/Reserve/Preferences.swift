import Foundation
import Observation
import ReserveEngine

/// Le profil d'activité et les réglages. Gardés sur l'appareil, à côté des encaissements (qui sont dans SwiftData).
@Observable
final class Preferences {
    var profile: Profile { didSet { save() } }
    /// Mode mixte : chaque encaissement choisit son type d'activité.
    var isMixed: Bool { didSet { save() } }
    var isOnboarded: Bool { didSet { save() } }
    /// Un premier encaissement a été noté : l'abonnement n'est jamais proposé avant.
    var hasCalculated: Bool { didSet { save() } }
    /// L'abonnement a été montré une fois : il ne s'ouvre plus tout seul.
    var hasSeenOffer: Bool { didSet { save() } }

    /// Les rappels voulus, une semaine et un jour avant la date limite. Sans Pro ou sans autorisation, rien ne part.
    var remindsWeekBefore: Bool { didSet { save() } }
    var remindsDayBefore: Bool { didSet { save() } }

    @ObservationIgnored private let defaults: UserDefaults?

    private struct Stored: Codable {
        var profile: Profile
        var isMixed: Bool
        var isOnboarded: Bool
        // Ajoutés après coup : absents des réglages déjà enregistrés.
        var hasCalculated: Bool?
        var hasSeenOffer: Bool?
        var remindsWeekBefore: Bool?
        var remindsDayBefore: Bool?
    }

    private static let key = "reglages"

    /// `defaults` nil : rien n'est enregistré (captures d'écran, essais).
    init(defaults: UserDefaults?) {
        self.defaults = defaults
        let stored = defaults?.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Stored.self, from: $0) }
        profile = stored?.profile ?? Profile(activity: .servicesBIC)
        isMixed = stored?.isMixed ?? false
        isOnboarded = stored?.isOnboarded ?? false
        hasCalculated = stored?.hasCalculated ?? false
        hasSeenOffer = stored?.hasSeenOffer ?? false
        remindsWeekBefore = stored?.remindsWeekBefore ?? true
        remindsDayBefore = stored?.remindsDayBefore ?? true
    }

    var engine: Engine { Engine(profile: profile) }

    /// Combien de jours avant la date limite rappeler la déclaration.
    var reminderDays: [Int] { (remindsWeekBefore ? [7] : []) + (remindsDayBefore ? [1] : []) }

    private func save() {
        guard let defaults else { return }
        let stored = Stored(profile: profile, isMixed: isMixed, isOnboarded: isOnboarded,
                            hasCalculated: hasCalculated, hasSeenOffer: hasSeenOffer,
                            remindsWeekBefore: remindsWeekBefore, remindsDayBefore: remindsDayBefore)
        defaults.set(try? JSONEncoder().encode(stored), forKey: Self.key)
    }
}
