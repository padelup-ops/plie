import AVFoundation
import UIKit

// Le son et les vibrations. Les sons sont de courts fichiers fabriqués par tools/sons.py (une lyre, des pierres) ;
// rien n'est enregistré ni téléchargé. Le jeu se mêle à la musique que l'on écoute déjà et respecte le bouton silencieux.

final class Feel {
    var soundOn = true
    var hapticsOn = true
    /// Pendant les captures automatiques, le jeu se tait.
    var mute = false

    private var voices: [String: [AVAudioPlayer]] = [:]
    private var turn: [String: Int] = [:]
    private var music: AVAudioPlayer?
    private var rumble: AVAudioPlayer?
    private var rumbleLevel: Float = 0
    private let soft = UIImpactFeedbackGenerator(style: .soft)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let notice = UINotificationFeedbackGenerator()
    private var lastTick = 0.0

    static let names = ["pas", "chute", "choc", "etoiles", "points", "bonus", "sommet", "grogne", "clic", "effort", "debout"]

    func prepare() {
        guard !mute else { return }
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        for name in Feel.names {
            guard let url = Bundle.main.url(forResource: name, withExtension: "wav") else { continue }
            // Trois voix par son : un pas peut en recouvrir un autre.
            var set: [AVAudioPlayer] = []
            for _ in 0..<(name == "pas" ? 3 : 2) {
                if let p = try? AVAudioPlayer(contentsOf: url) {
                    p.prepareToPlay()
                    set.append(p)
                }
            }
            voices[name] = set
        }
        if let url = Bundle.main.url(forResource: "roule", withExtension: "wav"), let p = try? AVAudioPlayer(contentsOf: url) {
            p.numberOfLoops = -1
            p.volume = 0
            p.prepareToPlay()
            rumble = p
        }
        if let url = Bundle.main.url(forResource: "lyre", withExtension: "wav"), let p = try? AVAudioPlayer(contentsOf: url) {
            p.numberOfLoops = -1
            p.volume = 0.5
            p.prepareToPlay()
            music = p
        }
        soft.prepare()
        medium.prepare()
        heavy.prepare()
    }

    func play(_ name: String, volume: Float = 1) {
        guard soundOn, !mute, let set = voices[name], !set.isEmpty else { return }
        let i = (turn[name] ?? 0) % set.count
        turn[name] = i + 1
        let p = set[i]
        p.volume = volume
        p.currentTime = 0
        p.play()
    }

    /// Le grondement du rocher qui roule : `level` de 0 (arrêté) à 1 (il dévale).
    func roll(_ level: Double) {
        guard let rumble else { return }
        let wanted = soundOn && !mute ? Float(clamp(level, 0, 1)) : 0
        rumbleLevel += (wanted - rumbleLevel) * 0.2
        if rumbleLevel > 0.02 {
            if !rumble.isPlaying { rumble.play() }
            rumble.volume = rumbleLevel
        } else if rumble.isPlaying {
            rumble.pause()
        }
    }

    func music(_ on: Bool) {
        guard let music, !mute else { return }
        if on {
            if !music.isPlaying { music.play() }
        } else if music.isPlaying {
            music.pause()
        }
    }

    /// Tout se tait (l'app passe à l'arrière-plan, la partie est en pause).
    func hush() {
        rumble?.pause()
        rumbleLevel = 0
        music?.pause()
    }

    enum Tap { case light, medium, heavy, win, lose }

    func tap(_ kind: Tap, strength: Double = 1) {
        guard hapticsOn, !mute else { return }
        switch kind {
        case .light: soft.impactOccurred(intensity: CGFloat(clamp(strength, 0.2, 1)))
        case .medium: medium.impactOccurred(intensity: CGFloat(clamp(strength, 0.2, 1)))
        case .heavy: heavy.impactOccurred(intensity: CGFloat(clamp(strength, 0.3, 1)))
        case .win: notice.notificationOccurred(.success)
        case .lose: notice.notificationOccurred(.warning)
        }
    }

    /// De petits coups répétés tant que Sisyphe résiste à la pente : on sent la colline forcer.
    func strain(_ effort: Double, at time: Double) {
        guard abs(time - lastTick) > 0.11 else { return }
        lastTick = time
        tap(.light, strength: 0.3 + 0.7 * effort)
    }
}
