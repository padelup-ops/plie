import AVFoundation

/// La voix de l'assistant : la synthèse vocale du système, sur l'appareil.
/// Les méthodes s'appellent sur le fil principal ; `onFinish` y arrive aussi.
final class SpeechVoice: NSObject, AVSpeechSynthesizerDelegate {
    /// Il a fini sa phrase (pas appelé si on lui coupe la parole).
    var onFinish: (() -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private var current: AVSpeechUtterance?

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    var isSpeaking: Bool { current != nil }

    func say(_ text: String) {
        stop()
        let utterance = AVSpeechUtterance(string: text)
        utterance.voice = SpeechVoice.best(Lang.french ? "fr-FR" : "en-US")
        // Une petite voix : un peu plus haute que celle du système.
        utterance.pitchMultiplier = 1.18
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate
        current = utterance
        synthesizer.speak(utterance)
    }

    /// Lui coupe la parole.
    func stop() {
        current = nil
        if synthesizer.isSpeaking { synthesizer.stopSpeaking(at: .immediate) }
    }

    /// La meilleure voix installée pour cette langue : celles qu'on télécharge dans Réglages (« premium », « améliorée »)
    /// passent avant la voix de base.
    static func best(_ language: String) -> AVSpeechSynthesisVoice? {
        let voices: [AVSpeechSynthesisVoice] = AVSpeechSynthesisVoice.speechVoices().filter { $0.language == language }
        let finest: AVSpeechSynthesisVoice? = voices.max { $0.quality.rawValue < $1.quality.rawValue }
        return finest ?? AVSpeechSynthesisVoice(language: language)
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { [weak self] in
            guard let self, self.current === utterance else { return }
            self.current = nil
            self.onFinish?()
        }
    }
}
