import AVFoundation
import Speech

/// L'oreille de l'assistant : le micro et la reconnaissance vocale.
///
/// Tout se passe sur l'appareil : la reconnaissance est demandée « sur l'appareil seulement », et si le système ne
/// sait pas la faire ainsi dans cette langue, on n'écoute pas du tout plutôt que d'envoyer la voix ailleurs.
/// Le micro n'est ouvert que le temps d'une phrase : il se referme dès que la personne se tait.
/// Toutes les méthodes s'appellent sur le fil principal, et les retours y arrivent aussi.
final class SpeechEar {
    enum Failure {
        /// Le micro est refusé dans Réglages.
        case microphoneDenied
        /// La reconnaissance vocale est refusée dans Réglages.
        case speechDenied
        /// Le système ne sait pas reconnaître cette langue sans réseau.
        case notOnDevice
        /// Pas de micro, ou la reconnaissance est indisponible pour l'instant.
        case unavailable
    }

    /// Ce qui a été compris jusqu'ici, à chaque mot.
    var onPartial: ((String) -> Void)?
    /// La personne s'est tue : la phrase entière (vide si elle n'a rien dit).
    var onFinal: ((String) -> Void)?
    var onFailure: ((Failure) -> Void)?

    /// Le silence qui clôt la phrase, une fois qu'on a commencé à parler.
    static let pauseAfterSpeech: TimeInterval = 1.3

    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var heard = ""
    private var quiet: Timer?
    private var tapped = false
    private(set) var isListening = false
    /// Chaque écoute a son numéro : une réponse arrivée après coup ne compte plus.
    private var round = 0

    /// Ouvre le micro. `patience` : combien de temps on attend le premier mot avant de renoncer.
    func start(patience: TimeInterval = 7) {
        guard !isListening else { return }
        round += 1
        let mine: Int = round
        SFSpeechRecognizer.requestAuthorization { [weak self] status in
            DispatchQueue.main.async {
                guard let self, self.round == mine else { return }
                guard status == .authorized else {
                    self.onFailure?(.speechDenied)
                    return
                }
                AVAudioApplication.requestRecordPermission { [weak self] granted in
                    DispatchQueue.main.async {
                        guard let self, self.round == mine else { return }
                        guard granted else {
                            self.onFailure?(.microphoneDenied)
                            return
                        }
                        self.begin(patience: patience)
                    }
                }
            }
        }
    }

    /// La personne a fini (elle a retouché l'écran) : on prend ce qu'on a.
    func stop() {
        finish()
    }

    /// Ferme le micro sans rien rapporter.
    func cancel() {
        round += 1
        teardown()
    }

    private func begin(patience: TimeInterval) {
        guard !isListening else { return }
        let locale = Locale(identifier: Lang.french ? "fr-FR" : "en-US")
        guard let recognizer = SFSpeechRecognizer(locale: locale), recognizer.isAvailable else {
            onFailure?(.unavailable)
            return
        }
        guard recognizer.supportsOnDeviceRecognition else {
            onFailure?(.notOnDevice)
            return
        }
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker, .mixWithOthers])
            try session.setActive(true)
        } catch {
            onFailure?(.unavailable)
            return
        }
        let input: AVAudioInputNode = engine.inputNode
        let format: AVAudioFormat = input.outputFormat(forBus: 0)
        // Sans micro (le simulateur, parfois), le format est vide et poser l'écoute ferait planter l'app.
        guard format.sampleRate > 0, format.channelCount > 0 else {
            onFailure?(.unavailable)
            return
        }
        let new = SFSpeechAudioBufferRecognitionRequest()
        new.shouldReportPartialResults = true
        new.requiresOnDeviceRecognition = true
        if tapped { input.removeTap(onBus: 0) }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak new] buffer, _ in
            new?.append(buffer)
        }
        tapped = true
        engine.prepare()
        do {
            try engine.start()
        } catch {
            teardown()
            onFailure?(.unavailable)
            return
        }
        request = new
        heard = ""
        isListening = true
        let mine: Int = round
        task = recognizer.recognitionTask(with: new) { [weak self] result, error in
            let text: String? = result?.bestTranscription.formattedString
            let done: Bool = result?.isFinal ?? false
            let failed: Bool = error != nil
            DispatchQueue.main.async {
                guard let self, self.isListening, self.round == mine else { return }
                if let text, text != self.heard {
                    self.heard = text
                    self.onPartial?(text)
                    self.wait(SpeechEar.pauseAfterSpeech)
                }
                if done || failed { self.finish() }
            }
        }
        wait(patience)
    }

    /// Arme le silence : s'il dure `delay`, la phrase est finie.
    private func wait(_ delay: TimeInterval) {
        quiet?.invalidate()
        quiet = Timer.scheduledTimer(withTimeInterval: delay, repeats: false) { [weak self] _ in
            self?.finish()
        }
    }

    private func finish() {
        guard isListening else { return }
        let text: String = heard.trimmingCharacters(in: .whitespacesAndNewlines)
        teardown()
        onFinal?(text)
    }

    private func teardown() {
        isListening = false
        quiet?.invalidate()
        quiet = nil
        request?.endAudio()
        task?.cancel()
        task = nil
        request = nil
        if engine.isRunning { engine.stop() }
        if tapped {
            engine.inputNode.removeTap(onBus: 0)
            tapped = false
        }
    }
}
