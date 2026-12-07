import AVFoundation
import Dialogue
import Observation
import SwiftUI

/// L'assistant : le personnage de la pièce à qui on parle et qui répond à voix haute.
///
/// On le touche (ou on touche le micro) : il écoute une phrase, cherche sa réponse, la dit, puis écoute encore pour
/// qu'on enchaîne. Les demandes simples (l'heure, le minuteur, la concentration, la nuit) sont comprises et faites
/// sur-le-champ, sans modèle (`SpokenParser`) ; le reste est une conversation avec le modèle de langage de
/// l'appareil (`AssistantBrain`), quand il y en a un. La voix, le texte et les réponses ne quittent jamais l'appareil.
/// Tout se passe sur le fil principal.
@Observable
final class AssistantDesk {
    enum Phase: Equatable { case idle, listening, thinking, speaking }

    @ObservationIgnored private let companion: CompanionDesk
    @ObservationIgnored private let timer: TimerDesk
    @ObservationIgnored private let focus: FocusDesk
    @ObservationIgnored private let night: NightDesk
    @ObservationIgnored private let store = UserDefaults.standard
    @ObservationIgnored private let ear = SpeechEar()
    @ObservationIgnored private let voice = SpeechVoice()
    @ObservationIgnored private var brain: AssistantBrain!
    /// Chaque échange a son numéro : une réponse arrivée après coup ne compte plus.
    @ObservationIgnored private var turn = 0
    /// Combien de fois de suite il a rouvert le micro sans rien entendre de neuf.
    @ObservationIgnored private var followUps = 0
    @ObservationIgnored private var linger: Timer?
    /// Pour les captures : rien n'est enregistré, rien n'est dit à voix haute.
    @ObservationIgnored private var staged = false

    /// Répond-il à voix haute ? Sinon, seulement par écrit.
    var speaksAloud: Bool { didSet { if !staged { store.set(speaksAloud, forKey: "assistant.aloud") } } }
    /// Après sa réponse, il écoute encore : on enchaîne sans retoucher l'écran.
    var keepsListening: Bool { didSet { if !staged { store.set(keepsListening, forKey: "assistant.follow") } } }

    private(set) var phase: Phase = .idle
    /// Ce qu'il entend, puis ce qu'il répond : les lignes affichées sur la pièce.
    private(set) var heard = ""
    private(set) var said = ""
    /// Ce qui l'empêche d'écouter (micro refusé…), dans la langue de l'utilisateur.
    private(set) var notice: String?

    /// Il vient de changer d'état : l'app garde la pièce éveillée tant qu'on se parle.
    @ObservationIgnored var onPhase: ((Phase) -> Void)?

    init(companion: CompanionDesk, timer: TimerDesk, focus: FocusDesk, night: NightDesk) {
        self.companion = companion
        self.timer = timer
        self.focus = focus
        self.night = night
        speaksAloud = store.object(forKey: "assistant.aloud") as? Bool ?? true
        keepsListening = store.object(forKey: "assistant.follow") as? Bool ?? true
        brain = AssistantBrain(actions: BrainActions(
            startTimer: { [weak self] seconds in
                await MainActor.run { self?.startTimer(seconds) ?? "" }
            },
            stopTimer: { [weak self] in
                await MainActor.run { self?.stopTimer() ?? "" }
            },
            setFocus: { [weak self] on in
                await MainActor.run { (on ? self?.startFocus() : self?.stopFocus()) ?? "" }
            }))
        ear.onPartial = { [weak self] text in
            guard let self, self.phase == .listening else { return }
            self.heard = text
            self.said = ""
        }
        ear.onFinal = { [weak self] text in self?.finishedListening(text) }
        ear.onFailure = { [weak self] failure in self?.failed(failure) }
        voice.onFinish = { [weak self] in self?.finishedSpeaking() }
    }

    /// L'état du cerveau, pour la page de réglages.
    var brainStatus: AssistantBrain.Status { brain.status }

    /// Le personnage est-il là pour répondre ?
    var hasBody: Bool { companion.visible }

    // MARK: Les gestes

    /// Le doigt sur le personnage ou sur le micro : il écoute ; pendant qu'il écoute, c'est « j'ai fini » ; pendant
    /// qu'il parle, on lui coupe la parole pour dire autre chose.
    func poke() {
        if !companion.visible {
            // Pas de personnage, pas d'assistant : on le fait venir (ou la page d'achat s'ouvre).
            companion.toggle()
            guard companion.visible else { return }
        }
        switch phase {
        case .idle:
            followUps = 0
            listen(patience: 7)
        case .listening:
            ear.stop()
        case .thinking:
            break
        case .speaking:
            voice.stop()
            followUps = 0
            listen(patience: 7)
        }
    }

    /// Fait taire l'assistant et referme le micro.
    func hush() {
        turn += 1
        ear.cancel()
        voice.stop()
        rest()
    }

    // MARK: Écouter

    private func listen(patience: TimeInterval) {
        linger?.invalidate()
        notice = nil
        heard = ""
        set(.listening)
        brain.warmUp()
        ear.start(patience: patience)
    }

    private func finishedListening(_ text: String) {
        guard phase == .listening else { return }
        guard !text.isEmpty else {
            // Rien entendu : il se remet à sa vie.
            rest()
            return
        }
        followUps = 0
        handle(text)
    }

    private func failed(_ failure: SpeechEar.Failure) {
        switch failure {
        case .microphoneDenied:
            notice = T("Le micro est refusé. Autorise-le dans Réglages > FoldHolo.",
                       "The microphone is denied. Allow it in Settings > FoldHolo.")
        case .speechDenied:
            notice = T("La reconnaissance vocale est refusée. Autorise-la dans Réglages > FoldHolo.",
                       "Speech recognition is denied. Allow it in Settings > FoldHolo.")
        case .notOnDevice:
            notice = T("Cet appareil ne sait pas reconnaître le français sans Internet : je n'écoute pas.",
                       "This device cannot recognise English offline, so I am not listening.")
        case .unavailable:
            notice = T("Le micro n'est pas disponible pour l'instant.", "The microphone is not available right now.")
        }
        rest()
    }

    // MARK: Comprendre et répondre

    /// Ce qu'on vient de lui dire.
    func handle(_ text: String) {
        linger?.invalidate()
        heard = text
        said = ""
        set(.thinking)
        turn += 1
        let mine: Int = turn
        let command: SpokenCommand? = SpokenParser.command(in: text)
        if command == .dismiss {
            if timer.ringing != nil { timer.stopRinging() }
            rest()
            return
        }
        if let command, let reply = perform(command) {
            // « Merci », « bonne nuit » : la conversation s'arrête là.
            answer(reply, thenListen: command != .thanks && command != .nightOn)
            return
        }
        guard brain.status == .ready else {
            answer(T("Sur cet appareil, je réponds aux demandes simples : l'heure, le minuteur, la concentration, le mode nuit.",
                     "On this device I answer simple requests: the time, the timer, focus, night mode."), thenListen: true)
            return
        }
        let facts: String = self.facts()
        Task { @MainActor [weak self] in
            guard let brain = self?.brain else { return }
            let reply: String? = await brain.reply(to: text, facts: facts)
            guard let self, self.turn == mine, self.phase == .thinking else { return }
            self.answer(reply ?? T("Je n'ai pas réussi à répondre. Tu peux le redire autrement ?",
                                   "I could not answer that. Could you say it another way?"), thenListen: true)
        }
    }

    @ObservationIgnored private var listensAfter = false

    private func answer(_ text: String, thenListen: Bool) {
        said = text
        listensAfter = thenListen
        set(.speaking)
        if staged {
            // Pour les captures : la réponse reste à l'écran.
            return
        }
        if speaksAloud {
            voice.say(text)
        } else {
            // Sans la voix : le temps de lire.
            let time: TimeInterval = max(2.5, Double(text.count) * 0.065)
            linger?.invalidate()
            linger = Timer.scheduledTimer(withTimeInterval: time, repeats: false) { [weak self] _ in self?.finishedSpeaking() }
        }
    }

    private func finishedSpeaking() {
        guard phase == .speaking else { return }
        if listensAfter, keepsListening, speaksAloud, !staged, followUps < 1 {
            // Il tend l'oreille quelques secondes : on peut enchaîner sans toucher l'écran.
            followUps += 1
            listen(patience: 5)
        } else {
            rest()
        }
    }

    /// Retour au calme. Ce qu'il a dit reste lisible un instant.
    private func rest() {
        set(.idle)
        linger?.invalidate()
        guard !staged else { return }
        linger = Timer.scheduledTimer(withTimeInterval: notice == nil ? 4 : 9, repeats: false) { [weak self] _ in
            guard let self, self.phase == .idle else { return }
            self.heard = ""
            self.said = ""
            self.notice = nil
        }
        // Le micro est refermé : les sons de l'app retrouvent leur réglage ordinaire.
        try? AVAudioSession.sharedInstance().setCategory(.playback, options: [.mixWithOthers])
    }

    private func set(_ new: Phase) {
        guard new != phase else { return }
        phase = new
        switch new {
        case .idle: companion.talk = .none
        case .listening: companion.talk = .listening
        case .thinking: companion.talk = .thinking
        case .speaking: companion.talk = .speaking
        }
        onPhase?(new)
    }

    // MARK: Les demandes simples

    /// Fait ce qui est demandé et donne la réponse à dire. `nil` : c'est de la conversation, le modèle répondra mieux.
    private func perform(_ command: SpokenCommand) -> String? {
        let chatty: Bool = brain.status == .ready
        switch command {
        case .time:
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: Lang.french ? "fr_FR" : "en_US")
            formatter.dateStyle = .none
            formatter.timeStyle = .short
            let now: String = formatter.string(from: ClockSource.now().date)
            return T("Il est \(now).", "It's \(now).")
        case .date:
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: Lang.french ? "fr_FR" : "en_US")
            formatter.dateStyle = .full
            formatter.timeStyle = .none
            let today: String = formatter.string(from: ClockSource.now().date)
            return T("Nous sommes \(today).", "It's \(today).")
        case .startTimer(let seconds):
            return startTimer(seconds ?? Int(timer.duration))
        case .stopTimer:
            return stopTimer()
        case .pauseTimer:
            guard timer.isRunning else { return T("Aucun minuteur ne tourne.", "No timer is running.") }
            timer.pause()
            return T("Minuteur en pause.", "Timer paused.")
        case .resumeTimer:
            guard timer.isPaused else { return T("Aucun minuteur n'est en pause.", "No timer is paused.") }
            timer.resume()
            return T("Le minuteur reprend.", "The timer is running again.")
        case .timerStatus:
            guard timer.isRunning || timer.isPaused else { return T("Aucun minuteur n'est lancé.", "No timer is set.") }
            let left: String = SpokenParser.phrase(seconds: Int(timer.remaining.rounded()), french: Lang.french)
            return timer.isPaused ? T("Il est en pause, il reste \(left).", "It is paused with \(left) left.")
                : T("Il reste \(left).", "\(left) left.")
        case .stopRinging:
            guard timer.ringing != nil else { return T("Rien ne sonne.", "Nothing is ringing.") }
            timer.stopRinging()
            return T("C'est arrêté.", "Stopped.")
        case .startFocus:
            return startFocus()
        case .stopFocus:
            return stopFocus()
        case .nightOn:
            if !night.active { night.toggle() }
            guard night.active else { return T("Le mode nuit fait partie de Pro.", "Night mode is part of Pro.") }
            return T("Bonne nuit.", "Good night.")
        case .nightOff:
            guard night.active else { return T("Le mode nuit n'est pas allumé.", "Night mode is not on.") }
            night.toggle()
            return T("Mode nuit coupé.", "Night mode is off.")
        case .thanks:
            return T("Avec plaisir.", "You're welcome.")
        case .greeting:
            return chatty ? nil : T("Bonjour ! Je t'écoute.", "Hello! I'm listening.")
        case .identity:
            return chatty ? nil : T("Je suis Pliou. J'habite sur ton bureau et je m'occupe de l'heure.",
                                    "I'm Pliou. I live on your desk and I look after the time.")
        case .help:
            return T("Je donne l'heure et la date, je lance le minuteur, la concentration et le mode nuit."
                     + (chatty ? " Et on peut discuter." : ""),
                     "I tell the time and date, and I start the timer, focus and night mode."
                     + (chatty ? " And we can chat." : ""))
        case .dismiss:
            return nil
        }
    }

    private func startTimer(_ seconds: Int) -> String {
        guard seconds >= 1, seconds <= 24 * 3600 else {
            return T("Je ne peux pas régler cette durée.", "I cannot set that duration.")
        }
        timer.duration = TimeInterval(seconds)
        timer.start()
        guard timer.isRunning else { return T("Le minuteur fait partie de Pro.", "The timer is part of Pro.") }
        let length: String = SpokenParser.phrase(seconds: seconds, french: Lang.french)
        return T("C'est parti pour \(length).", "\(length), starting now.")
    }

    private func stopTimer() -> String {
        guard timer.isRunning || timer.isPaused || timer.ringing == .timer else {
            return T("Aucun minuteur n'est lancé.", "No timer is set.")
        }
        timer.cancel()
        return T("Minuteur arrêté.", "Timer stopped.")
    }

    private func startFocus() -> String {
        if focus.phase != .idle, !focus.isPaused {
            return T("Une séance est déjà en cours.", "A session is already running.")
        }
        focus.start()
        let minutes: Int = Int(focus.workLength / 60)
        return T("Séance de concentration lancée : \(minutes) minutes. Je m'y mets aussi.",
                 "Focus session started: \(minutes) minutes. I'll get to work too.")
    }

    private func stopFocus() -> String {
        guard focus.phase != .idle else { return T("Aucune séance n'est en cours.", "No session is running.") }
        focus.stop()
        return T("Séance arrêtée.", "Session stopped.")
    }

    /// Ce que le modèle doit savoir pour répondre juste : la date, l'heure, l'état de l'app.
    private func facts() -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: Lang.french ? "fr_FR" : "en_US")
        formatter.dateStyle = .full
        formatter.timeStyle = .short
        var lines: [String] = [formatter.string(from: ClockSource.now().date)]
        if timer.isRunning || timer.isPaused {
            let left: String = SpokenParser.phrase(seconds: Int(timer.remaining.rounded()), french: Lang.french)
            lines.append(T("minuteur : il reste \(left)", "timer: \(left) left"))
        } else {
            lines.append(T("minuteur : aucun", "timer: none"))
        }
        switch focus.phase {
        case .idle:
            lines.append(T("concentration : aucune séance", "focus: no session"))
        case .work:
            lines.append(T("concentration : travail, reste \(Int(focus.remaining / 60)) minutes", "focus: working, \(Int(focus.remaining / 60)) minutes left"))
        case .rest:
            lines.append(T("concentration : pause, reste \(Int(focus.remaining / 60)) minutes", "focus: on a break, \(Int(focus.remaining / 60)) minutes left"))
        }
        lines.append(night.active ? T("mode nuit : allumé", "night mode: on") : T("mode nuit : éteint", "night mode: off"))
        return lines.joined(separator: " ; ")
    }

    // MARK: Les captures

    /// Pour les captures : montre l'assistant dans un état imposé (« listen », « think », « talk »), ou lui fait
    /// traiter une phrase comme s'il l'avait entendue (« ask:Quelle heure est-il ? »). Sans micro ni voix.
    func force(_ state: String) {
        staged = true
        if !companion.visible { companion.force(true, state: nil) }
        let sample: String = T("Mets un minuteur de dix minutes", "Set a timer for ten minutes")
        switch state {
        case "listen":
            heard = sample
            set(.listening)
        case "think":
            heard = sample
            set(.thinking)
        case "talk":
            heard = sample
            said = T("C'est parti pour 10 minutes.", "10 minutes, starting now.")
            set(.speaking)
        default:
            guard state.hasPrefix("ask:") else { return }
            // Dans un argument de lancement, les espaces sont écrits « _ ».
            let question: String = String(state.dropFirst(4)).replacingOccurrences(of: "_", with: " ")
            // Le temps que la pièce soit en place.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in self?.handle(question) }
        }
    }
}
