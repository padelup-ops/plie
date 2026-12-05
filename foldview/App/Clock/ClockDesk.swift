import Observation
import SwiftUI

/// L'horloge de la pièce, vue depuis l'interface : son style, ses options.
@Observable
final class ClockDesk {
    static let key = "clock"

    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private let shop: Shop
    @ObservationIgnored private let store = UserDefaults.standard
    @ObservationIgnored private var face: ClockFace?

    /// Le style choisi (un identifiant de `Catalog.clocks`).
    private(set) var styleID: String
    var visible: Bool { didSet { store.set(visible, forKey: "clock.visible"); rebuild() } }
    var options: ClockOptions {
        didSet {
            guard oldValue != options else { return }
            if let data = try? JSONEncoder().encode(options) { store.set(data, forKey: "clock.options") }
            if let face { stage.rig.perform { [options] in face.options = options } }
        }
    }

    init(stage: RoomStage, shop: Shop) {
        self.stage = stage
        self.shop = shop
        styleID = store.string(forKey: "clock.style") ?? Catalog.clocks.first?.id ?? ""
        visible = store.object(forKey: "clock.visible") as? Bool ?? true
        options = store.data(forKey: "clock.options").flatMap { try? JSONDecoder().decode(ClockOptions.self, from: $0) } ?? ClockOptions()
        rebuild()
    }

    /// Change de style, si l'utilisateur y a droit (sinon, la page d'achat s'ouvre).
    func choose(_ entry: ClockEntry) {
        guard shop.require(entry.access) else { return }
        styleID = entry.id
        store.set(styleID, forKey: "clock.style")
        rebuild()
    }

    /// Pour les captures : impose un style sans rien vérifier ni enregistrer.
    func force(_ id: String) {
        styleID = id
        rebuild()
    }

    private func rebuild() {
        guard visible, let entry = Catalog.clock(styleID) else {
            face = nil
            stage.set(nil, key: ClockDesk.key)
            return
        }
        let new = entry.make()
        new.options = options
        face = new
        stage.set(new, key: ClockDesk.key)
    }
}
