import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

/// Ce que le cerveau peut faire dans l'app quand la conversation le demande. Chaque action répond par une phrase qui
/// dit ce qui s'est passé : le modèle s'en sert pour répondre.
struct BrainActions: Sendable {
    /// Lance le minuteur pour ce nombre de secondes.
    var startTimer: @Sendable (Int) async -> String
    var stopTimer: @Sendable () async -> String
    /// Lance (vrai) ou arrête (faux) la séance de concentration.
    var setFocus: @Sendable (Bool) async -> String
}

/// Le cerveau de l'assistant : le modèle de langage d'Apple, sur l'appareil (Foundation Models, iOS 26 et suivants,
/// appareils compatibles Apple Intelligence). Rien ne part sur Internet. Quand le modèle n'est pas là, l'assistant
/// garde ses demandes simples (voir `SpokenParser`) et le dit.
final class AssistantBrain {
    enum Status: Equatable {
        case ready
        /// iOS trop ancien : pas de modèle sur l'appareil.
        case tooOld
        /// L'appareil n'est pas compatible Apple Intelligence.
        case notEligible
        /// Apple Intelligence est coupé dans Réglages.
        case notEnabled
        /// Le modèle se télécharge encore.
        case downloading
        /// Le modèle ne parle pas la langue de l'app.
        case otherLanguage
        case unavailable
    }

    private let actions: BrainActions
    /// La conversation en cours (une `LanguageModelSession`), gardée tant qu'on se parle.
    private var session: AnyObject?
    private var turns = 0
    private var lastUse = Date.distantPast

    init(actions: BrainActions) {
        self.actions = actions
    }

    var status: Status {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            switch model.availability {
            case .available:
                let locale = Locale(identifier: Lang.french ? "fr_FR" : "en_US")
                return model.supportsLocale(locale) ? .ready : .otherLanguage
            case .unavailable(let reason):
                switch reason {
                case .deviceNotEligible: return .notEligible
                case .appleIntelligenceNotEnabled: return .notEnabled
                case .modelNotReady: return .downloading
                @unknown default: return .unavailable
                }
            @unknown default:
                return .unavailable
            }
        }
        #endif
        return .tooOld
    }

    /// Charge le modèle pendant que la personne parle : la réponse viendra plus vite.
    func warmUp() {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), status == .ready {
            current().prewarm()
        }
        #endif
    }

    /// La réponse à ce qu'on vient de lui dire. `facts` : la date, l'heure et l'état de l'app, pour qu'il n'invente
    /// rien. `nil` : pas de modèle, ou il a échoué.
    @MainActor
    func reply(to text: String, facts: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), status == .ready {
            let talk: LanguageModelSession = current()
            turns += 1
            lastUse = Date()
            do {
                let prompt: String = "[" + facts + "]\n" + text
                let response = try await talk.respond(options: GenerationOptions()) { prompt }
                let said: String = AssistantBrain.spoken(response.content)
                return said.isEmpty ? nil : said
            } catch {
                // Conversation trop longue, langue refusée, garde-fou… : on repart d'une page blanche la prochaine fois.
                session = nil
                return nil
            }
        }
        #endif
        return nil
    }

    /// Oublie la conversation.
    func forget() {
        session = nil
        turns = 0
    }

    /// Ce qui se lit à voix haute : sans les signes de mise en forme que le modèle ajoute parfois.
    static func spoken(_ text: String) -> String {
        var clean: String = text
        for mark in ["**", "__", "`", "#", "*"] { clean = clean.replacingOccurrences(of: mark, with: "") }
        let lines: [String] = clean.split(whereSeparator: \.isNewline).map { $0.trimmingCharacters(in: .whitespaces) }
        return lines.filter { !$0.isEmpty }.joined(separator: " ")
    }

    #if canImport(FoundationModels)
    /// La conversation en cours, ou une neuve : après une dizaine d'échanges ou dix minutes de silence, la mémoire du
    /// modèle est pleine ou n'a plus de sens.
    @available(iOS 26.0, *)
    private func current() -> LanguageModelSession {
        if let kept = session as? LanguageModelSession, turns < 10, Date().timeIntervalSince(lastUse) < 600 { return kept }
        let tools: [any Tool] = [StartTimerTool(actions: actions), StopTimerTool(actions: actions), FocusTool(actions: actions)]
        let text: String = AssistantBrain.instructions
        let new = LanguageModelSession(tools: tools) { text }
        session = new
        turns = 0
        return new
    }
    #endif

    /// Qui il est et comment il parle.
    static var instructions: String {
        T("""
          Tu es Pliou, un petit personnage en feutrine qui vit sur le bureau, dans une horloge en relief affichée par le \
          téléphone. Tu discutes à voix haute avec la personne assise en face de toi. Réponds toujours en français, en \
          la tutoyant, en une à trois phrases courtes, sur un ton simple et chaleureux. Ta réponse est lue à voix \
          haute : pas de liste, pas de titre, pas d'émoji, pas de symbole. Tu fonctionnes entièrement sur l'appareil, \
          sans Internet : si on te demande une actualité ou une chose que tu ne sais pas, dis-le simplement et \
          n'invente rien. Tu peux lancer ou arrêter le minuteur et la séance de concentration avec tes outils : ne \
          t'en sers que si on te le demande. Chaque message commence par un contexte entre crochets (date, heure, état \
          de l'app) : sers-t'en pour répondre juste, sans le réciter.
          """,
          """
          You are Pliou, a small felt character who lives on the desk, inside a 3D clock shown by the phone. You chat \
          out loud with the person sitting in front of you. Always answer in English, in one to three short \
          sentences, in a simple, warm tone. Your answer is read aloud: no lists, no headings, no emoji, no symbols. \
          You run entirely on the device, with no Internet: if you are asked about news or something you do not \
          know, just say so and do not make anything up. You can start or stop the timer and the focus session with \
          your tools: only use them when asked. Each message starts with context in square brackets (date, time, app \
          state): use it to answer correctly, without reciting it.
          """)
    }
}

#if canImport(FoundationModels)
@available(iOS 26.0, *)
struct StartTimerTool: Tool {
    let name = "startTimer"
    let description = "Starts a countdown timer for the given duration."
    let actions: BrainActions

    @Generable
    struct Arguments {
        @Guide(description: "Whole minutes of the duration", .range(0...600))
        var minutes: Int
        @Guide(description: "Extra seconds of the duration", .range(0...59))
        var seconds: Int
    }

    func call(arguments: Arguments) async throws -> String {
        await actions.startTimer(arguments.minutes * 60 + arguments.seconds)
    }
}

@available(iOS 26.0, *)
struct StopTimerTool: Tool {
    let name = "stopTimer"
    let description = "Stops and clears the running countdown timer."
    let actions: BrainActions

    @Generable
    struct Arguments {
        @Guide(description: "Always true")
        var confirm: Bool
    }

    func call(arguments: Arguments) async throws -> String {
        await actions.stopTimer()
    }
}

@available(iOS 26.0, *)
struct FocusTool: Tool {
    let name = "setFocusSession"
    let description = "Starts or stops the focus (pomodoro) work session."
    let actions: BrainActions

    @Generable
    struct Arguments {
        @Guide(description: "true to start a focus session, false to stop it")
        var start: Bool
    }

    func call(arguments: Arguments) async throws -> String {
        await actions.setFocus(arguments.start)
    }
}
#endif
