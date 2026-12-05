import Observation
import SwiftUI

/// L'aquarium de la pièce, vu depuis l'interface : posé ou non, vif ou calme.
@Observable
final class AquariumDesk {
    static let key = "aquarium"

    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private let shop: Shop
    @ObservationIgnored private let store = UserDefaults.standard
    @ObservationIgnored private var tank: Aquarium?
    /// Pendant une capture, le choix n'est pas enregistré.
    @ObservationIgnored private var unsaved = false

    /// Le bac est-il posé dans la pièce ? Pour l'utilisateur, passer par `toggle()` : il vérifie l'accès Pro.
    var visible: Bool {
        didSet {
            guard oldValue != visible else { return }
            if !unsaved { store.set(visible, forKey: "aquarium.visible") }
            rebuild()
        }
    }

    /// Le mode nuit : les poissons ralentissent, la lueur du bac baisse.
    var calm: Bool = false {
        didSet {
            guard oldValue != calm, let tank else { return }
            let lively: Bool = !calm
            stage.rig.perform { tank.lively = lively }
        }
    }

    /// Faut-il encore acheter « Pro » pour poser l'aquarium ?
    var locked: Bool { !shop.allows(.pro) }

    init(stage: RoomStage, shop: Shop) {
        self.stage = stage
        self.shop = shop
        // Le réglage n'a pu passer à vrai que par `toggle()`, donc avec Pro : on ne revérifie pas ici (au lancement,
        // la boutique n'a pas encore relu les achats).
        visible = store.object(forKey: "aquarium.visible") as? Bool ?? false
        rebuild()
    }

    /// Pose le bac, si l'utilisateur y a droit (sinon, la page d'achat s'ouvre), ou le retire.
    func toggle() {
        if visible {
            visible = false
            return
        }
        guard shop.require(.pro) else { return }
        visible = true
    }

    /// Pour les captures : pose ou retire le bac sans rien vérifier ni enregistrer.
    func force(_ on: Bool) {
        unsaved = true
        visible = on
        unsaved = false
    }

    private func rebuild() {
        guard visible else {
            tank = nil
            stage.set(nil, key: AquariumDesk.key)
            return
        }
        let new = Aquarium()
        new.lively = !calm
        tank = new
        stage.set(new, key: AquariumDesk.key)
    }
}

/// La ligne de l'aquarium dans la page « Décor » : un interrupteur (avec un cadenas tant qu'il faut « Pro ») et, une
/// fois le bac posé, de quoi le déplacer. À mettre dans une `Section` de formulaire.
struct AquariumRow: View {
    let desk: AquariumDesk
    let arranger: Arranger

    var body: some View {
        Toggle(isOn: Binding(get: { desk.visible }, set: { on in if on != desk.visible { desk.toggle() } })) {
            HStack(spacing: 8) {
                Image(systemName: "fish")
                    .foregroundStyle(Ink.glow)
                Text(T("Aquarium", "Aquarium"))
                if desk.locked {
                    Image(systemName: "lock.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Ink.warn)
                }
            }
        }
        .accessibilityLabel(desk.locked ? T("Aquarium, à débloquer", "Aquarium, locked") : T("Aquarium", "Aquarium"))
        if desk.visible {
            Button(T("Déplacer, agrandir, tourner", "Move, resize, turn")) {
                arranger.begin(AquariumDesk.key, title: T("L'aquarium", "The aquarium"))
            }
        }
    }
}
