import AudioToolbox
import Foundation

// Les bruitages : cartes à jouer, papier, feutre et petits chocs du doigt, les mêmes prises que dans les films
// (fabriqués par tools/sons.py). Ils passent par les sons du système : l'iPhone en silencieux les tait, et la musique
// que l'on écoute continue. Réglages › Sons les coupe.

enum Sound: String, CaseIterable {
    case wheelOpen = "rosace-ouvre", wheelClose = "rosace-ferme", chosen = "secteur-choisi"
    case sector1 = "secteur-1", sector2 = "secteur-2", sector3 = "secteur-3"
    case padOpen = "pave-ouvre", padClose = "pave-ferme", padClick = "pave-clic"
    case done = "fait", noted = "note", page = "page", flat = "pose"

    static var on = true

    /// Le doigt passe d'un secteur à l'autre : trois frôlements en alternance, pour ne pas entendre deux fois le même.
    static func sector(_ rank: Int) -> Sound { [.sector1, .sector2, .sector3][abs(rank) % 3] }

    /// Tout se passe à part : charger ou lancer un son ne doit jamais retenir un geste.
    private static let queue = DispatchQueue(label: "rosace.sons", qos: .userInteractive)
    private static var ids: [Sound: SystemSoundID] = [:]

    /// Charge les sons d'avance : le premier arriverait en retard sur la rosace.
    static func prepare() {
        queue.async {
            for sound in allCases where ids[sound] == nil { ids[sound] = sound.load() }
        }
    }

    func load() -> SystemSoundID? {
        guard let url = Bundle.main.url(forResource: rawValue, withExtension: "wav") else { return nil }
        var id: SystemSoundID = 0
        return AudioServicesCreateSystemSoundID(url as CFURL, &id) == kAudioServicesNoError ? id : nil
    }

    func play() {
        guard Sound.on else { return }
        Sound.queue.async {
            if let id = Sound.ids[self] { AudioServicesPlaySystemSound(id) }
        }
    }
}
