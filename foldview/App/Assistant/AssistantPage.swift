import SwiftUI

/// La ligne de l'assistant posée sur la pièce : ce qu'il entend, puis ce qu'il répond. Du texte, rien d'autre.
struct AssistantCaption: View {
    let desk: AssistantDesk

    var body: some View {
        let line: (text: String, dim: Bool)? = current
        VStack {
            if let line {
                Text(line.text)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(line.dim ? Ink.dim : Ink.text)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .padding(.horizontal, 13)
                    .padding(.vertical, 9)
                    .background(Ink.scrim, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    .frame(maxWidth: 420)
                    .transition(.opacity)
                    .id(line.dim)
            }
        }
        .animation(.easeOut(duration: 0.2), value: line?.text)
        .allowsHitTesting(false)
        .accessibilityElement(children: .combine)
    }

    /// La ligne à montrer : un problème, sa réponse, ou ce qu'il est en train d'entendre.
    private var current: (text: String, dim: Bool)? {
        if let notice = desk.notice { return (notice, false) }
        switch desk.phase {
        case .listening:
            if !desk.heard.isEmpty { return (desk.heard, true) }
            if !desk.said.isEmpty { return (desk.said, false) }
            return (T("Je t'écoute…", "I'm listening…"), true)
        case .thinking:
            return (desk.heard, true)
        case .speaking, .idle:
            if !desk.said.isEmpty { return (desk.said, false) }
            return desk.heard.isEmpty ? nil : (desk.heard, true)
        }
    }
}

/// Le bouton du micro, à côté des autres commandes posées sur la pièce.
struct AssistantButton: View {
    let desk: AssistantDesk

    var body: some View {
        RoundButton(symbol: symbol, label: T("Parler à l'assistant", "Talk to the assistant"), active: desk.phase != .idle) {
            desk.poke()
        }
    }

    private var symbol: String {
        switch desk.phase {
        case .idle: return "mic"
        case .listening: return "mic.fill"
        case .thinking: return "ellipsis"
        case .speaking: return "waveform"
        }
    }
}

/// La page « Assistant » du panneau.
struct AssistantPage: View {
    @Bindable var desk: AssistantDesk

    var body: some View {
        Form {
            Section {
                Button {
                    desk.poke()
                } label: {
                    Label(desk.phase == .idle ? T("Lui parler", "Talk to it") : T("Il t'écoute", "It is listening"),
                          systemImage: desk.phase == .idle ? "mic" : "mic.fill")
                }
                Toggle(T("Répond à voix haute", "Answers out loud"), isOn: $desk.speaksAloud)
                Toggle(T("Écoute encore après sa réponse", "Keeps listening after it answers"), isOn: $desk.keepsListening)
                    .disabled(!desk.speaksAloud)
            } footer: {
                VStack(alignment: .leading, spacing: 6) {
                    Text(T("Touche le personnage dans la pièce, ou le micro, puis parle. Il donne l'heure et la date, lance le minuteur, la concentration et le mode nuit.",
                           "Touch the character in the room, or the microphone, then speak. It tells the time and date, and starts the timer, focus and night mode."))
                    Label(T("Ta voix et tes phrases restent sur cet appareil. Le micro ne s'ouvre que le temps d'une phrase.",
                            "Your voice and your words stay on this device. The microphone only opens for one sentence at a time."),
                          systemImage: "lock.shield")
                    Text(T("Sa voix est celle du système. Pour une voix plus naturelle, télécharge une voix française « améliorée » ou « premium » dans Réglages > Accessibilité, à la rubrique des voix.",
                           "Its voice is the system's. For a more natural one, download an “enhanced” or “premium” voice in Settings > Accessibility, under voices."))
                }
            }
            Section {
                HStack {
                    Text(T("Conversation", "Conversation"))
                    Spacer(minLength: 12)
                    Text(brainLine)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.trailing)
                }
            } footer: {
                Text(brainNote)
            }
            if let notice = desk.notice {
                Section {
                    Text(notice)
                        .font(.footnote)
                        .foregroundStyle(Ink.warn)
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private var brainLine: String {
        switch desk.brainStatus {
        case .ready: return T("Disponible", "Available")
        case .downloading: return T("En préparation", "Getting ready")
        default: return T("Indisponible", "Unavailable")
        }
    }

    private var brainNote: String {
        switch desk.brainStatus {
        case .ready:
            return T("Au-delà des demandes simples, il discute grâce au modèle de langage d'Apple, sur l'appareil. Il n'a pas Internet : il peut se tromper et ne connaît pas l'actualité.",
                     "Beyond simple requests, it chats using Apple's on-device language model. It has no Internet: it can be wrong and does not know the news.")
        case .tooOld:
            return T("La conversation demande iOS 26 ou plus récent. Les demandes simples marchent quand même.",
                     "Conversation needs iOS 26 or later. Simple requests still work.")
        case .notEligible:
            return T("La conversation demande un appareil compatible Apple Intelligence. Les demandes simples marchent quand même.",
                     "Conversation needs a device that supports Apple Intelligence. Simple requests still work.")
        case .notEnabled:
            return T("Active Apple Intelligence dans Réglages pour discuter avec lui. Les demandes simples marchent déjà.",
                     "Turn on Apple Intelligence in Settings to chat with it. Simple requests already work.")
        case .downloading:
            return T("Le modèle de langage d'Apple se télécharge encore. Les demandes simples marchent déjà.",
                     "Apple's language model is still downloading. Simple requests already work.")
        case .otherLanguage:
            return T("Le modèle de langage d'Apple ne parle pas encore cette langue. Les demandes simples marchent quand même.",
                     "Apple's language model does not support this language yet. Simple requests still work.")
        case .unavailable:
            return T("Le modèle de langage d'Apple n'est pas disponible pour l'instant. Les demandes simples marchent quand même.",
                     "Apple's language model is not available right now. Simple requests still work.")
        }
    }
}
