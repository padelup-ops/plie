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

    @ObservationIgnored private let defaults: UserDefaults?

    private struct Stored: Codable {
        var profile: Profile
        var isMixed: Bool
        var isOnboarded: Bool
    }

    private static let key = "reglages"

    /// `defaults` nil : rien n'est enregistré (captures d'écran, essais).
    init(defaults: UserDefaults?) {
        self.defaults = defaults
        let stored = defaults?.data(forKey: Self.key).flatMap { try? JSONDecoder().decode(Stored.self, from: $0) }
        profile = stored?.profile ?? Profile(activity: .servicesBIC)
        isMixed = stored?.isMixed ?? false
        isOnboarded = stored?.isOnboarded ?? false
    }

    var engine: Engine { Engine(profile: profile) }

    private func save() {
        guard let defaults else { return }
        let stored = Stored(profile: profile, isMixed: isMixed, isOnboarded: isOnboarded)
        defaults.set(try? JSONEncoder().encode(stored), forKey: Self.key)
    }
}
