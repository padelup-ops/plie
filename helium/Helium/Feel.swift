import AVFoundation
import UIKit

// Ce que l'on sent et entend : la capsule qui cède, le sachet, la prise notée.

enum Feel {
    static var sounds = true
    static var silent = false
    private static var players: [String: AVAudioPlayer] = [:]
    private static let soft = UIImpactFeedbackGenerator(style: .soft)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)

    static func prepare() {
        soft.prepare()
        rigid.prepare()
        for name in ["pop", "pose", "billes", "casse", "craque1", "craque2", "craque3"] where players[name] == nil {
            if let url = Bundle.main.url(forResource: name, withExtension: "wav") { players[name] = try? AVAudioPlayer(contentsOf: url) }
            players[name]?.prepareToPlay()
        }
        // « ambient » : respecte le bouton silencieux et laisse la musique jouer.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
    }

    static func press(_ strength: Double) { if !silent { soft.impactOccurred(intensity: strength) } }
    static func pop() { play("pop", 0.55); if !silent { rigid.impactOccurred(intensity: 1) } }
    static func land() { play("pose", 0.4); if !silent { soft.impactOccurred(intensity: 0.8) } }
    /// Le film se tend : de petits craquements, de plus en plus francs.
    static func strain(_ k: Double) {
        play("craque\(Int(k * 100) % 3 + 1)", 0.08 + 0.34 * Float(k))
        if !silent { rigid.impactOccurred(intensity: 0.2 + 0.55 * k) }
    }
    /// La pilule se brise sur l'anneau.
    static func shatter() { play("casse", 0.5); if !silent { rigid.impactOccurred(intensity: 0.9) } }
    static func pour() { play("billes", 0.22) }
    static func success() { if !silent { UINotificationFeedbackGenerator().notificationOccurred(.success) } }

    private static func play(_ name: String, _ volume: Float) {
        guard sounds, !silent, let p = players[name] else { return }
        p.volume = volume
        p.currentTime = 0
        p.play()
    }
}
