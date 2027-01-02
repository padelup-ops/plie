import AVFoundation
import SwiftUI

// Le son : la récitation d'un verset, un mot seul, l'enregistrement de l'enfant, les consignes dites à voix haute
// pour que l'enfant n'ait rien à lire, et les bruitages. Les récitations viennent telles quelles de leur source
// (Recitations.swift, SOURCES.md) ; la voix enregistrée ne dit que des consignes (« Écoute bien », « À toi ! »),
// jamais le Coran.

@Observable
final class Sound: NSObject, AVAudioPlayerDelegate {
    /// Ce qui joue en ce moment (le nom donné par l'écran), ou rien.
    private(set) var playing: String?
    /// Une récitation ou un enregistrement se fait entendre : aucun bruitage ne joue par-dessus.
    static private(set) var reciting = false
    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var done: CheckedContinuation<Bool, Never>?

    override init() { super.init() }

    /// La durée d'un audio, en secondes.
    static func length(_ url: URL?) -> Double {
        guard let url, let p = try? AVAudioPlayer(contentsOf: url) else { return 0 }
        return p.duration
    }

    /// Pour écouter : le son sort même si le bouton silencieux est mis (le son est le cœur de l'appli).
    static func listenMode() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)
    }

    /// Pour s'enregistrer, puis se réécouter par le haut-parleur.
    static func recordMode() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
        try? session.setActive(true)
    }

    /// Joue un fichier jusqu'au bout. Rend faux s'il a été interrompu, ou s'il manque.
    @MainActor
    func play(_ url: URL?, tag: String) async -> Bool {
        stop()
        // Pendant les captures d'écran, rien ne joue.
        guard !Feel.silent, let url, let p = try? AVAudioPlayer(contentsOf: url) else { return false }
        // Un bruitage finit d'abord : rien ne se mêle à une récitation.
        if Fx.busy {
            await Fx.quiet()
            if Task.isCancelled { return false }
            stop()
        }
        Self.listenMode()
        p.delegate = self
        player = p
        playing = tag
        Sound.reciting = true
        return await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            done = c
            if !p.play() { finish(false) }
        }
    }

    func stop() {
        player?.stop()
        finish(false)
    }

    private func finish(_ ok: Bool) {
        player = nil
        playing = nil
        Sound.reciting = false
        let c = done
        done = nil
        c?.resume(returning: ok)
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async {
            if player === self.player { self.finish(flag) }
        }
    }
}

/// Le micro : l'enfant s'enregistre. Le fichier reste sur l'appareil.
@Observable
final class Recorder: NSObject, AVAudioRecorderDelegate {
    enum Access { case unknown, granted, denied }

    private(set) var access = Access.unknown
    private(set) var recording = false
    /// Le niveau de la voix, de 0 à 1.
    private(set) var level = 0.0
    private(set) var seconds = 0.0
    @ObservationIgnored private var recorder: AVAudioRecorder?
    @ObservationIgnored private var meter: Timer?

    /// Un enregistrement s'arrête tout seul après deux minutes.
    static let limit = 120.0

    override init() {
        super.init()
        access = Self.current()
    }

    static func current() -> Access {
        switch AVAudioApplication.shared.recordPermission {
        case .granted: return .granted
        case .denied: return .denied
        default: return .unknown
        }
    }

    func ask(_ then: @escaping (Bool) -> Void) {
        AVAudioApplication.requestRecordPermission { ok in
            DispatchQueue.main.async {
                self.access = ok ? .granted : .denied
                then(ok)
            }
        }
    }

    func start(to url: URL) -> Bool {
        Sound.recordMode()
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 22_050,
            AVNumberOfChannelsKey: 1,
            AVEncoderBitRateKey: 32_000,
            AVEncoderAudioQualityKey: AVAudioQuality.medium.rawValue,
        ]
        try? FileManager.default.removeItem(at: url)
        guard let r = try? AVAudioRecorder(url: url, settings: settings) else { return false }
        r.isMeteringEnabled = true
        r.delegate = self
        guard r.record(forDuration: Self.limit) else { return false }
        recorder = r
        recording = true
        seconds = 0
        meter = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in self?.tick() }
        return true
    }

    private func tick() {
        guard let r = recorder else { return }
        r.updateMeters()
        let db = Double(r.averagePower(forChannel: 0))
        level = max(0, min(1, (db + 50) / 50))
        seconds = r.currentTime
    }

    /// Arrête et rend la durée enregistrée.
    @discardableResult
    func stop() -> Double {
        let length = recorder?.currentTime ?? seconds
        recorder?.stop()
        end()
        if length > 0 { seconds = length }
        return seconds
    }

    private func end() {
        meter?.invalidate()
        meter = nil
        recorder = nil
        recording = false
        level = 0
    }

    /// La limite est atteinte : l'enregistrement s'est arrêté tout seul.
    func audioRecorderDidFinishRecording(_ recorder: AVAudioRecorder, successfully flag: Bool) {
        DispatchQueue.main.async {
            guard self.recording, recorder === self.recorder else { return }
            self.seconds = Self.limit
            self.end()
        }
    }
}

/// Les consignes dites à voix haute.
enum Prompt: String, CaseIterable {
    case listen, words, turn, record, parent, bravo, lantern, tomorrow, again, review

    var text: String {
        switch self {
        case .listen: return tr("Listen carefully.", "Écoute bien.")
        case .words: return tr("Repeat each word.", "Répète chaque mot.")
        case .turn: return tr("Your turn!", "À toi !")
        case .record: return tr("Press the microphone and recite.", "Appuie sur le micro et récite.")
        case .parent: return tr("Now show a grown-up!", "Maintenant, montre à un parent !")
        case .bravo: return tr("Well done!", "Bravo !")
        case .lantern: return tr("Your lantern is lit!", "Ta lanterne est allumée !")
        case .tomorrow: return tr("See you tomorrow!", "À demain !")
        case .again: return tr("Let's try once more, together.", "On réessaie ensemble.")
        case .review: return tr("Let's recite it all together.", "On récite tout ensemble.")
        }
    }
}

/// Les bruitages : un appui, une étape franchie, l'étoile, la lanterne. Ils sont faits par tools/sounds.py (un tambour
/// sur cadre, des mains, des souffles, des étincelles : aucune mélodie) et rangés dans Content/sounds. Aucun ne joue
/// pendant une récitation. Le parent peut les couper.
enum Fx: String, CaseIterable {
    case tap, step, mic, star, lantern, again, cheer, badge

    static var enabled = true
    private static var players: [Fx: AVAudioPlayer] = [:]

    /// Charge les bruitages, pour qu'ils partent sans retard.
    static func prepare() {
        for fx in allCases where players[fx] == nil {
            guard let url = Bundle.main.url(forResource: fx.rawValue, withExtension: "wav", subdirectory: "Content/sounds"),
                  let p = try? AVAudioPlayer(contentsOf: url) else { continue }
            p.prepareToPlay()
            players[fx] = p
        }
    }

    /// Un bruitage se fait entendre en ce moment.
    static var busy: Bool { players.values.contains { $0.isPlaying } }

    /// Attend la fin des bruitages en cours : une récitation ou une consigne ne part jamais par-dessus.
    @MainActor
    static func quiet() async {
        var waited = 0.0
        while busy, waited < 3 {
            try? await Task.sleep(for: .milliseconds(40))
            waited += 0.04
        }
    }

    /// Joue le bruitage, sauf par-dessus une récitation. Pendant les captures d'écran, rien ne joue.
    func play() {
        guard Fx.enabled, !Feel.silent, !Sound.reciting else { return }
        if Fx.players[self] == nil { Fx.prepare() }
        guard let p = Fx.players[self] else { return }
        p.currentTime = 0
        p.play()
    }
}

/// La voix des consignes : une voix enregistrée une fois pour toutes (tools/voice.py, Content/prompts/<langue>).
/// S'il manquait un fichier, la voix de l'iPhone le dirait : tools/voice.py --check veille à ce qu'il n'en manque pas.
final class Voice: NSObject, AVAudioPlayerDelegate, AVSpeechSynthesizerDelegate {
    static let shared = Voice()
    /// Le parent peut couper les consignes parlées.
    var enabled = true
    private let synth = AVSpeechSynthesizer()
    private var player: AVAudioPlayer?
    private var done: CheckedContinuation<Void, Never>?

    override init() {
        super.init()
        synth.delegate = self
    }

    /// Dit la consigne et attend qu'elle soit finie.
    @MainActor
    func say(_ prompt: Prompt) async {
        stop()
        guard enabled, !Feel.silent else { return }
        // Un bruitage finit d'abord : la voix vient après lui.
        if Fx.busy {
            await Fx.quiet()
            if Task.isCancelled { return }
            stop()
        }
        Sound.listenMode()
        if let url = Bundle.main.url(forResource: prompt.rawValue, withExtension: "m4a", subdirectory: "Content/prompts/\(Lang.app.rawValue)"),
           let p = try? AVAudioPlayer(contentsOf: url) {
            p.delegate = self
            player = p
            await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
                done = c
                if !p.play() { finish() }
            }
            return
        }
        let words = AVSpeechUtterance(string: prompt.text)
        words.voice = AVSpeechSynthesisVoice(language: Lang.app == .fr ? "fr-FR" : "en-US")
        words.rate = 0.46
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            done = c
            synth.speak(words)
        }
    }

    func stop() {
        player?.stop()
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        finish()
    }

    private func finish() {
        player = nil
        let c = done
        done = nil
        c?.resume()
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        DispatchQueue.main.async { if player === self.player { self.finish() } }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.finish() }
    }

    func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        DispatchQueue.main.async { self.finish() }
    }
}
