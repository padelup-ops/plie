import AVFoundation

// MARK: - Les sons
//
// Les objets animés ont une voix et un pas, et l'anneau a deux sons : l'objet qui apparaît, l'objet qui repart.
// Les sons sont de courts fichiers embarqués, joués au moment où l'animation le demande. Tout passe par le fil
// principal.

final class SoundBoard {
    static let shared = SoundBoard()

    enum Cue: String, CaseIterable {
        case trexRoar = "trex-roar"
        case diplodocusCall = "diplodocus-call"
        case step = "dino-step"
        /// L'objet appelé depuis l'anneau : une mise sous tension, un souffle qui monte, une note claire.
        case holoRise = "holo-rise"
        /// L'objet renvoyé : le même souffle, qui retombe.
        case holoFall = "holo-fall"
        /// La surprise des fêtes : des grelots, puis quelques clochettes.
        case festive = "holo-fete"
        /// La bataille spatiale : un tir, une explosion, le vaisseau touché (sons synthétisés pour l'app).
        case spaceShot = "space-shot"
        case spaceBoom = "space-boom"
        case spaceHurt = "space-hurt"
    }

    /// Vrai : plus aucun son n'est joué (le réglage « Sons » est coupé).
    var muted = false {
        didSet { if muted { stop() } }
    }

    private var players: [Cue: AVAudioPlayer] = [:]
    private var opening: Set<Cue> = []
    private var sessionReady = false

    private static func open(_ cue: Cue) -> AVAudioPlayer? {
        guard let url = Bundle.main.url(forResource: cue.rawValue, withExtension: "m4a"),
              let player = try? AVAudioPlayer(contentsOf: url) else { return nil }
        player.prepareToPlay()
        return player
    }

    /// « Ambiance » : le son se mêle à la musique déjà en cours, et le bouton silencieux de l'appareil le coupe,
    /// comme pour un jeu.
    private func readySession() {
        guard !sessionReady else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default, options: [])
        sessionReady = true
    }

    /// Le lecteur d'un son, prêt à jouer. Rien si le fichier manque ou ne peut pas être lu.
    func player(_ cue: Cue) -> AVAudioPlayer? {
        if let known = players[cue] { return known }
        guard let player = SoundBoard.open(cue) else { return nil }
        players[cue] = player
        return player
    }

    /// Ouvre des sons à l'avance, hors du fil principal : la première ouverture d'un fichier son prend du temps,
    /// et la voix de l'animal doit partir avec son geste, pas après.
    func prepare(_ cues: [Cue]) {
        guard !muted else { return }
        let missing = cues.filter { players[$0] == nil && !opening.contains($0) }
        guard !missing.isEmpty else { return }
        readySession()
        opening.formUnion(missing)
        DispatchQueue.global(qos: .userInitiated).async {
            var opened: [(Cue, AVAudioPlayer)] = []
            for cue in missing {
                if let player = SoundBoard.open(cue) { opened.append((cue, player)) }
            }
            let ready = opened
            DispatchQueue.main.async {
                for (cue, player) in ready where self.players[cue] == nil {
                    self.players[cue] = player
                }
                self.opening.subtract(missing)
            }
        }
    }

    /// Joue un son depuis son début. `volume` : de 0 à 1.
    func play(_ cue: Cue, volume: Float = 1) {
        guard !muted else { return }
        readySession()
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
