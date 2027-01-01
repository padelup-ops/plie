import AVFoundation
import UIKit

// Ce que l'on sent et entend : une pièce qui tombe, un billet qui glisse, de l'argent qui ressort.

enum Feel {
    static var sounds = true
    static var silent = false
    private static var players: [String: AVAudioPlayer] = [:]
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)

    static func prepare() {
        soft.prepare()
        rigid.prepare()
        for name in ["pop", "pose"] where players[name] == nil {
            if let url = Bundle.main.url(forResource: name, withExtension: "wav") { players[name] = try? AVAudioPlayer(contentsOf: url) }
            players[name]?.prepareToPlay()
        }
        // « ambient » : respecte le bouton silencieux et laisse la musique jouer.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    static func press(_ strength: Double) { if !silent { soft.impactOccurred(intensity: strength) } }
    /// Une pièce tombe dans le porte-monnaie.
    static func coin() { play("pose", 0.32); if !silent { rigid.impactOccurred(intensity: 0.55) } }
    /// Un billet glisse par la fermeture éclair.
    static func bill() { play("pose", 0.45); if !silent { soft.impactOccurred(intensity: 0.9) } }
    /// De l'argent ressort.
    static func out() { play("pop", 0.30); if !silent { rigid.impactOccurred(intensity: 0.8) } }
    static func success() { if !silent { UINotificationFeedbackGenerator().notificationOccurred(.success) } }

    private static func play(_ name: String, _ volume: Float) {
        guard sounds, !silent, let p = players[name] else { return }
        p.volume = volume
        p.currentTime = 0
        p.play()
    }
}
