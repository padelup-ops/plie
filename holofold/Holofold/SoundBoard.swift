import AVFoundation

// MARK: - Les sons
//
// Les objets animés ont une voix et un pas. Les sons sont de courts fichiers embarqués, joués au moment où
// l'animation le demande. Tout passe par le fil principal.

final class SoundBoard {
    static let shared = SoundBoard()

    enum Cue: String, CaseIterable {
        case trexRoar = "trex-roar"
        case diplodocusCall = "diplodocus-call"
        case step = "dino-step"
    }

    /// Vrai : plus aucun son n'est joué (le réglage « Sons » est coupé).
    var muted = false {
        didSet { if muted { stop() } }
    }

    private var players: [Cue: AVAudioPlayer] = [:]
    private var sessionReady = false

    /// Le lecteur d'un son, prêt à jouer. Rien si le fichier manque ou ne peut pas être lu.
    func player(_ cue: Cue) -> AVAudioPlayer? {
        if let known = players[cue] { return known }
        guard let url = Bundle.main.url(forResource: cue.rawValue, withExtension: "m4a"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player.prepareToPlay()
        players[cue] = player
        return player
    }

    /// Joue un son depuis son début. `volume` : de 0 à 1.
    func play(_ cue: Cue, volume: Float = 1) {
        guard !muted else { return }
        if !sessionReady {
            // « Ambiance » : le son se mêle à la musique déjà en cours, et le bouton silencieux de l'appareil le
            // coupe, comme pour un jeu.
            try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [])
            sessionReady = true
        }
        guard let player = player(cue) else { return }
        player.volume = max(0, min(1, volume))
        player.currentTime = 0
        player.play()
    }

    /// Coupe tout ce qui joue : l'objet exposé change, ou les sons viennent d'être coupés.
    func stop() {
        for player in players.values where player.isPlaying {
            player.stop()
        }
    }
}
