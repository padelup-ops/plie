import AVFoundation
import Foundation

/// Un son du catalogue : une sonnerie ou une ambiance.
struct SoundEntry: Identifiable, Equatable {
    /// Le nom du fichier, sans « .wav ».
    let id: String
    let name: String
    let symbol: String
}

/// Les sons de l'app : sonneries du minuteur et de l'alarme, ambiances pour dormir.
///
/// Les fichiers sont fabriqués par `tools/sounds.py` et rangés dans le paquet de l'app (`<id>.wav`). Les sonneries
/// servent aussi de son aux notifications. Tout se joue sur le fil principal.
final class SoundBox {
    static let shared = SoundBox()

    static let alarms: [SoundEntry] = [
        SoundEntry(id: "chime", name: T("Carillon", "Chime"), symbol: "bell"),
        SoundEntry(id: "bells", name: T("Clochettes", "Bells"), symbol: "bell.and.waves.left.and.right"),
        SoundEntry(id: "kalimba", name: T("Kalimba", "Kalimba"), symbol: "pianokeys"),
        SoundEntry(id: "pulse", name: T("Bips", "Beeps"), symbol: "waveform"),
        SoundEntry(id: "birds", name: T("Oiseaux", "Birds"), symbol: "bird"),
    ]

    static let ambiences: [SoundEntry] = [
        SoundEntry(id: "rain", name: T("Pluie", "Rain"), symbol: "cloud.rain"),
        SoundEntry(id: "waves", name: T("Vagues", "Waves"), symbol: "water.waves"),
        SoundEntry(id: "noise", name: T("Bruit blanc", "White noise"), symbol: "waveform.path"),
    ]

    private var players: [String: AVAudioPlayer] = [:]
    private var sessionReady = false

    private init() {}

    /// Joue un son. `loops` : -1 pour boucler jusqu'à `stop`, sinon le nombre de reprises après la première lecture.
    func play(_ id: String, loops: Int = 0, volume: Float = 1) {
        guard let player = player(id) else { return }
        prepareSession()
        player.numberOfLoops = loops
        player.currentTime = 0
        player.volume = volume
        player.play()
    }

    /// Joue un son en boucle en le faisant monter doucement (ambiances, réveil progressif).
    func fadeIn(_ id: String, to volume: Float, over seconds: TimeInterval) {
        guard let player = player(id) else { return }
        prepareSession()
        player.numberOfLoops = -1
        if !player.isPlaying {
            player.volume = 0
            player.currentTime = 0
            player.play()
        }
        player.setVolume(volume, fadeDuration: seconds)
    }

    /// Change le volume d'un son en cours.
    func setVolume(_ id: String, _ volume: Float, over seconds: TimeInterval = 0.3) {
        players[id]?.setVolume(volume, fadeDuration: seconds)
    }

    /// Arrête un son, tout de suite ou en fondu.
    func stop(_ id: String, fade: TimeInterval = 0) {
        guard let player = players[id], player.isPlaying else { return }
        guard fade > 0 else {
            player.stop()
            return
        }
        player.setVolume(0, fadeDuration: fade)
        DispatchQueue.main.asyncAfter(deadline: .now() + fade + 0.05) { [weak player] in
            // Relancé entre-temps (le volume est remonté) : on le laisse.
            if let player, player.volume < 0.01 { player.stop() }
        }
    }

    func isPlaying(_ id: String) -> Bool { players[id]?.isPlaying ?? false }

    private func player(_ id: String) -> AVAudioPlayer? {
        if let ready = players[id] { return ready }
        guard let url = Bundle.main.url(forResource: id, withExtension: "wav"),
              let made = try? AVAudioPlayer(contentsOf: url) else { return nil }
        made.prepareToPlay()
        players[id] = made
        return made
    }

    /// Les sons passent même quand le bouton « silencieux » est mis (c'est un réveil), sans couper la musique en cours.
    private func prepareSession() {
        guard !sessionReady else { return }
        sessionReady = true
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.mixWithOthers])
        try? session.setActive(true)
    }
}
