import Observation
import SwiftUI

/// Le compagnon de la pièce, vu depuis l'interface : est-il là, que fait-il.
@Observable
final class CompanionDesk {
    static let key = "companion"

    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private let shop: Shop
    @ObservationIgnored private let store = UserDefaults.standard
    @ObservationIgnored private var companion: Companion?
    /// Pour les captures : l'état imposé au personnage, et ne rien enregistrer.
    @ObservationIgnored private var forcedState: String?
    @ObservationIgnored private var saving = true

    /// Le personnage est-il dans la pièce ? Gardé d'un lancement à l'autre.
    var visible: Bool {
        didSet {
            guard oldValue != visible else { return }
            if saving { store.set(visible, forKey: "companion.visible") }
            rebuild()
        }
    }

    /// Ce que le mode concentration lui demande : rien, travailler à son bureau, faire la pause.
    var activity: Companion.Activity = .free {
        didSet { if oldValue != activity { push() } }
    }

    /// Le mode nuit : il dort.
    var night = false {
        didSet { if oldValue != night { push() } }
    }

    /// Ce que l'assistant lui demande : écouter, chercher sa réponse, parler.
    var talk: Companion.Talk = .none {
        didSet { if oldValue != talk { push() } }
    }

    /// Faut-il « Pro » pour l'avoir ? (Pour afficher le cadenas.)
    var locked: Bool { !shop.allows(.pro) }

    init(stage: RoomStage, shop: Shop) {
        self.stage = stage
        self.shop = shop
        visible = store.bool(forKey: "companion.visible")
        rebuild()
    }

    /// L'interrupteur. Faire venir le compagnon demande « Pro » (sinon, la page d'achat s'ouvre).
    func toggle() {
        if visible {
            visible = false
            return
        }
        guard shop.require(.pro) else { return }
        visible = true
    }

    /// Pour les captures : le montre ou le cache sans rien vérifier ni enregistrer, dans un état imposé
    /// (« wave », « sleep », « work », « stretch » ; `nil` : il vit sa vie).
    func force(_ on: Bool, state: String?) {
        forcedState = state
        saving = false
        visible = on
        saving = true
        rebuild()
    }

    private func rebuild() {
        guard visible else {
            if companion != nil {
                companion = nil
                stage.set(nil, key: CompanionDesk.key)
            }
            return
        }
        guard companion == nil else {
            push()
            return
        }
        // Tant qu'il n'est pas confié à la scène, on le règle directement.
        let new = Companion()
        new.activity = activity
        new.nightMode = night
        new.talk = talk
        #if DEBUG
        new.forcedState = forcedState
        #endif
        companion = new
        stage.set(new, key: CompanionDesk.key)
    }

    /// Transmet les réglages au personnage, sur le fil du rendu.
    private func push() {
        guard let companion else { return }
        let activity: Companion.Activity = self.activity
        let night: Bool = self.night
        let talk: Companion.Talk = self.talk
        #if DEBUG
        let state: String? = forcedState
        #endif
        stage.rig.perform {
            companion.activity = activity
            companion.nightMode = night
            companion.talk = talk
            #if DEBUG
            companion.forcedState = state
            #endif
        }
    }
}

/// La ligne du compagnon dans le panneau : l'interrupteur (avec un cadenas sans « Pro »), ce qu'il fait, et le bouton
/// pour le déplacer quand il est là.
struct CompanionRow: View {
    let desk: CompanionDesk
    let arranger: Arranger

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle(isOn: Binding(get: { desk.visible }, set: { _ in desk.toggle() })) {
                HStack(spacing: 6) {
                    Image(systemName: "figure.wave")
                    Text(T("Compagnon", "Companion"))
                    if desk.locked {
                        Image(systemName: "lock.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Ink.warn)
                            .accessibilityLabel(T("À débloquer avec Pro", "Unlock with Pro"))
                    }
                }
            }
            Text(T("Il te regarde, te salue, et s'endort quand tu t'éloignes. La caméra ne sert qu'à savoir si un visage est là : rien n'est enregistré.",
                   "It watches you, waves hello, and falls asleep when you walk away. The camera is only used to tell whether a face is there: nothing is recorded."))
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if desk.visible {
                Button {
                    arranger.begin(CompanionDesk.key, title: T("Le compagnon", "The companion"))
                } label: {
                    Label(T("Déplacer", "Move"), systemImage: "arrow.up.and.down.and.arrow.left.and.right")
                }
                .buttonStyle(.borderless)
            }
        }
    }
}
