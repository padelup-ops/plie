import Foundation
import Observation
import SceneKit
import SwiftUI
import UIKit

/// Les objets 3D de la pièce, vus depuis l'interface : les modèles que l'utilisateur a importés, posés sur le sol.
///
/// Les modèles ne quittent jamais l'appareil : chaque fichier choisi est copié dans
/// `Application Support/Models/<id>.<extension>` (un dossier tenu hors des sauvegardes), et rien d'autre n'est gardé.
/// Tout se passe sur le fil principal, sauf la copie et la lecture des fichiers.
@Observable
final class ModelDesk {
    /// Un objet importé.
    struct Item: Identifiable, Codable, Equatable {
        let id: String
        /// Son fichier, dans le dossier des modèles. Vide pour l'objet d'exemple des captures, qui n'en a pas.
        var file: String
        /// Son nom dans la liste : celui du fichier choisi.
        var name: String
        /// Est-il posé dans la pièce ?
        var visible: Bool
        /// Tourne-t-il lentement sur lui-même ?
        var spins: Bool
        /// Un modèle très détaillé (voir `ImportedModel.heavyTriangles`) : la pièce peut ralentir.
        var heavy: Bool
    }

    /// La version gratuite pose un seul objet.
    static let freeModels = 1
    /// La pièce est petite : au-delà, le sol est plein (et la mémoire aussi).
    static let maxModels = 6
    /// Le poids d'un fichier à ne pas dépasser : 60 Mo.
    static let maxBytes = 60 * 1024 * 1024

    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private let shop: Shop
    @ObservationIgnored private let store = UserDefaults.standard

    /// Les objets importés, dans l'ordre où ils l'ont été.
    private(set) var items: [Item]
    /// Pourquoi le dernier import n'a rien donné, dans la langue de l'utilisateur. `nil` : tout va bien.
    var lastError: String?
    /// Un import est en cours.
    private(set) var importing = false

    /// Les objets dans la pièce, par identifiant.
    @ObservationIgnored private var objects: [String: ImportedModel] = [:]
    /// Ceux dont le fichier est en train d'être lu.
    @ObservationIgnored private var pending: Set<String> = []

    private static let itemsKey = "models.items"

    init(stage: RoomStage, shop: Shop) {
        self.stage = stage
        self.shop = shop
        var saved: [Item] = []
        if let data = UserDefaults.standard.data(forKey: ModelDesk.itemsKey),
           let decoded = try? JSONDecoder().decode([Item].self, from: data) {
            saved = decoded
        }
        items = saved
        restore()
    }

    // MARK: Les objets

    /// Le nom de l'objet dans la scène : c'est sous ce nom qu'on le déplace (`Arranger.begin`).
    func key(_ item: Item) -> String { "model." + item.id }

    /// Peut-on importer un objet de plus sans rien acheter ?
    var canAddFree: Bool { shop.allows(.pro) || items.count < ModelDesk.freeModels }

    /// Le sol est plein.
    var isFull: Bool { items.count >= ModelDesk.maxModels }

    /// Importe un modèle choisi par l'utilisateur dans le sélecteur de fichiers : il est copié sur l'appareil, lu,
    /// puis posé sur le sol. Au-delà de `freeModels` objets, il faut « Pro » : sinon la page d'achat s'ouvre et rien
    /// n'est importé. Répond si l'objet est bien dans la pièce ; sinon, `lastError` dit pourquoi.
    @MainActor
    @discardableResult
    func add(from url: URL) async -> Bool {
        guard !importing else { return false }
        lastError = nil
        guard !isFull else {
            lastError = T("Le sol est plein : supprime un objet avant d'en importer un autre.",
                          "The floor is full: delete an object before importing another.")
            return false
        }
        if items.count >= ModelDesk.freeModels, !shop.require(.pro) { return false }
        let kind: String = url.pathExtension.lowercased()
        guard ImportedModel.extensions.contains(kind) else {
            lastError = T("Ce format n'est pas pris en charge. Choisis un fichier USDZ, USD, SCN, OBJ ou DAE.",
                          "This format is not supported. Pick a USDZ, USD, SCN, OBJ or DAE file.")
            return false
        }
        importing = true
        defer { importing = false }

        let id: String = UUID().uuidString
        let file: String = id + "." + kind
        let target: URL = ModelDesk.url(file)
        let copied: Copied = await Task.detached(priority: .userInitiated) { ModelDesk.copy(url, to: target) }.value
        switch copied {
        case .done:
            break
        case .tooBig:
            lastError = T("Ce fichier dépasse 60 Mo : il est trop lourd pour la pièce.",
                          "This file is over 60 MB: too heavy for the room.")
            return false
        case .failed:
            lastError = T("Ce fichier n'a pas pu être copié sur l'appareil.", "This file could not be copied to the device.")
            return false
        }

        let result: Result<ImportedModel.Loaded, ImportedModel.Failure> = await ImportedModel.load(target)
        let loaded: ImportedModel.Loaded
        switch result {
        case .success(let made):
            loaded = made
        case .failure(let failure):
            ModelDesk.delete(file)
            lastError = ModelDesk.message(failure)
            return false
        }
        // Pendant la lecture, les droits ou la liste ont pu changer.
        if isFull || !canAddFree {
            ModelDesk.delete(file)
            return false
        }
        let model = ImportedModel(loaded, spins: false)
        let item = Item(id: id, file: file, name: ModelDesk.displayName(url), visible: true, spins: false, heavy: model.heavy)
        let place: Placement = startingPlace()
        items.append(item)
        save()
        pose(item, model, at: place)
        return true
    }

    /// Supprime un objet : il quitte la pièce, son fichier est effacé, sa place est oubliée.
    func remove(_ item: Item) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        let gone: Item = items.remove(at: index)
        save()
        let name: String = key(gone)
        stage.set(nil, key: name)
        stage.forget(name)
        objects[gone.id] = nil
        pending.remove(gone.id)
        ModelDesk.delete(gone.file)
    }

    /// Montre ou cache un objet. Caché, il garde sa place et son fichier, mais ne pèse plus sur la mémoire : il est
    /// relu quand on le montre de nouveau.
    func setVisible(_ visible: Bool, for item: Item) {
        guard let index = items.firstIndex(where: { $0.id == item.id }), items[index].visible != visible else { return }
        items[index].visible = visible
        save()
        if visible {
            let current: Item = items[index]
            Task { @MainActor [weak self] in
                await self?.bring(current)
            }
        } else {
            objects[item.id] = nil
            stage.set(nil, key: key(item))
        }
    }

    /// Met un objet sur son présentoir (il tourne lentement sur lui-même) ou l'arrête.
    func setSpins(_ spins: Bool, for item: Item) {
        guard let index = items.firstIndex(where: { $0.id == item.id }), items[index].spins != spins else { return }
        items[index].spins = spins
        save()
        if let model = objects[item.id] {
            stage.change(model) { $0.spins = spins }
        }
    }

    #if DEBUG
    /// Pour les captures : pose un objet d'exemple fait en code (une petite fusée), sans fichier, sans rien vérifier.
    /// Il apparaît dans la liste mais n'est pas gardé d'un lancement à l'autre.
    func forceSample(tries: Int = 25) {
        // La place se choisit d'après la pièce : on attend qu'elle soit mesurée (le présentoir de la scène vide, la pliure).
        if stage.anchors == nil, tries > 0 {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { [weak self] in self?.forceSample(tries: tries - 1) }
            return
        }
        guard !items.contains(where: { $0.file.isEmpty }), let model = ImportedModel.sample(spins: true) else { return }
        let item = Item(id: "sample", file: "", name: T("Fusée", "Rocket"), visible: true, spins: true, heavy: false)
        let place: Placement = startingPlace()
        items.append(item)
        pose(item, model, at: place)
    }
    #endif

    // MARK: Les places

    /// Met un objet dans la pièce. `place` : sa place de départ (`nil` : celle que l'utilisateur lui a donnée).
    private func pose(_ item: Item, _ model: ImportedModel, at place: Placement?) {
        objects[item.id] = model
        let name: String = key(item)
        // La place est donnée avant l'objet : `stage.set` la lui remet en le posant.
        if let place { stage.place(name, at: place) }
        stage.set(model, key: name)
    }

    /// Lit le fichier d'un objet de la liste et le pose à la place dont on se souvient.
    @MainActor
    private func bring(_ item: Item) async {
        let id: String = item.id
        guard objects[id] == nil, !pending.contains(id) else { return }
        if item.file.isEmpty {
            #if DEBUG
            // L'objet d'exemple n'a pas de fichier : il est refait.
            if let model = ImportedModel.sample(spins: item.spins) { pose(item, model, at: nil) }
            #endif
            return
        }
        pending.insert(id)
        let url: URL = ModelDesk.url(item.file)
        let result: Result<ImportedModel.Loaded, ImportedModel.Failure> = await ImportedModel.load(url)
        pending.remove(id)
        // Entre-temps, l'objet a pu être supprimé ou caché.
        guard let current = items.first(where: { $0.id == id }), current.visible, objects[id] == nil else { return }
        switch result {
        case .success(let loaded):
            pose(current, ImportedModel(loaded, spins: current.spins), at: nil)
        case .failure:
            if FileManager.default.fileExists(atPath: url.path) {
                // Le fichier est là mais ne se lit plus : l'objet reste dans la liste, caché.
                if let index = items.firstIndex(where: { $0.id == id }) {
                    items[index].visible = false
                    save()
                }
                lastError = T("« \(current.name) » n'a pas pu être relu.", "“\(current.name)” could not be read again.")
            } else {
                // Le fichier n'est plus là (appareil restauré d'une sauvegarde : les modèles n'y sont pas).
                remove(current)
            }
        }
    }

    /// La place de départ d'un nouvel objet : sur le sol, là où il reste le plus de place entre les autres objets
    /// importés et les places que le décor réserve (horloge, aquarium, personnage…). À dégagement égal, la plus
    /// proche de l'écran : c'est là qu'on voit le mieux. L'utilisateur le déplace ensuite au doigt.
    private func startingPlace() -> Placement {
        let anchors: RoomAnchors? = stage.anchors
        let unit: Float = max(0.01, anchors?.unit ?? 0.07)
        let width: Float = max(0.01, anchors?.width ?? 0.07)
        let depth: Float = max(0.01, anchors?.depth ?? 0.07)
        let visible: Float = anchors?.backWallVisible ?? 0.6

        // Ce qui occupe le sol
        var taken: [Placement] = []
        for item in items {
            if let place = stage.placement(of: key(item)), place.surface == .floor { taken.append(place) }
        }
        let slots: [Slot] = [.clock, .countdown, .focus, .aquarium, .character, .speaker]
        for slot in slots {
            let place: Placement = anchors?.spot(slot) ?? RoomAnchors.usualSpot(slot, visible: visible)
            if place.surface == .floor { taken.append(place) }
        }

        /// La distance entre deux places du sol, en unités (1 = le petit côté de la pièce).
        func apart(_ a: Placement, _ b: Placement) -> Float {
            let dx: Float = (a.u - b.u) * width
            let dz: Float = (a.v - b.v) * depth
            return (dx * dx + dz * dz).squareRoot() / unit
        }

        // Une grille de places possibles, à l'écart des murs et de la vitre. Sur l'iPhone Duo plié, on préfère la
        // pliure : c'est là qu'un objet sort de l'écran, le pied sur une moitié et le haut devant l'autre. Dans la
        // scène vide, on préfère le présentoir.
        let folded: Bool = anchors?.folded ?? false
        var heart: Float? = folded ? 0.46 : nil
        if let anchors, anchors.showcase > 1 { heart = StudioDecor.seat(anchors) }
        let columns: [Float] = [0.5, 0.3, 0.7, 0.22, 0.78]
        var rows: [Float] = [0.22, 0.38, 0.7, 0.84]
        if let heart { rows = [heart, heart - 0.1, heart + 0.14, heart - 0.2] }
        var best: Placement = Placement.floor(0.5, rows[0])
        var bestScore: Float = -1
        for v in rows {
            for u in columns {
                let seat: Placement = Placement.floor(u, v)
                // Au-delà d'une demi-unité de dégagement, toutes les places se valent.
                var clear: Float = 0.5
                for other in taken { clear = min(clear, apart(seat, other)) }
                // Derrière l'horloge, un objet ne se voit pas : on préfère nettement le devant de la pièce.
                var score: Float = clear - 0.08 * v - (v > 0.6 ? 0.25 : 0)
                if let heart { score = clear - 0.3 * abs(v - heart) - 0.05 * abs(u - 0.5) }
                if score > bestScore {
                    bestScore = score
                    best = seat
                }
            }
        }
        return best
    }

    // MARK: Garder

    private func save() {
        // L'objet d'exemple des captures n'a pas de fichier : il n'est pas gardé.
        let kept: [Item] = items.filter { !$0.file.isEmpty }
        if let data = try? JSONEncoder().encode(kept) { store.set(data, forKey: ModelDesk.itemsKey) }
    }

    /// Au lancement : les objets gardés retrouvent leur place, l'un après l'autre.
    private func restore() {
        let saved: [Item] = items
        Task { @MainActor [weak self] in
            // Les fichiers que plus rien ne désigne (un import interrompu) sont effacés.
            let keep = Set(saved.map(\.file))
            await Task.detached(priority: .utility) { ModelDesk.sweep(keeping: keep) }.value
            for item in saved where item.visible {
                guard let self else { return }
                await self.bring(item)
            }
        }
    }

    // MARK: Les fichiers (hors du fil principal)

    /// Comment la copie d'un fichier choisi s'est passée.
    private enum Copied {
        case done, tooBig, failed
    }

    /// Le dossier des modèles : `Application Support/Models`.
    private static let folder: URL = {
        let roots: [URL] = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
        let root: URL = roots.first ?? FileManager.default.temporaryDirectory
        return root.appendingPathComponent("Models", isDirectory: true)
    }()

    private static func url(_ file: String) -> URL {
        folder.appendingPathComponent(file, isDirectory: false)
    }

    /// Copie un fichier choisi dans le dossier des modèles, s'il ne dépasse pas `maxBytes`.
    private static func copy(_ source: URL, to target: URL) -> Copied {
        // Un fichier venu du sélecteur n'est lisible qu'entre ces deux appels.
        let scoped: Bool = source.startAccessingSecurityScopedResource()
        defer { if scoped { source.stopAccessingSecurityScopedResource() } }
        var outcome: Copied = .failed
        var problem: NSError?
        // La lecture coordonnée attend, s'il le faut, que le fichier soit descendu d'iCloud.
        NSFileCoordinator().coordinate(readingItemAt: source, options: [], error: &problem) { readable in
            if let size = ModelDesk.size(of: readable), size > ModelDesk.maxBytes {
                outcome = .tooBig
                return
            }
            do {
                var directory: URL = ModelDesk.folder
                try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
                // Les modèles restent sur l'appareil : le dossier ne part pas dans les sauvegardes.
                var values = URLResourceValues()
                values.isExcludedFromBackup = true
                try? directory.setResourceValues(values)
                try FileManager.default.copyItem(at: readable, to: target)
            } catch {
                outcome = .failed
                return
            }
            // Le poids n'était pas toujours connu avant la copie.
            if let size = ModelDesk.size(of: target), size > ModelDesk.maxBytes {
                try? FileManager.default.removeItem(at: target)
                outcome = .tooBig
                return
            }
            outcome = .done
        }
        return outcome
    }

    /// Le poids d'un fichier, en octets. `nil` si on ne peut pas le savoir.
    private static func size(of url: URL) -> Int? {
        let keys: Set<URLResourceKey> = [.fileSizeKey]
        let values: URLResourceValues? = try? url.resourceValues(forKeys: keys)
        return values?.fileSize
    }

    private static func delete(_ file: String) {
        // Sans nom de fichier, c'est le dossier entier qui serait visé.
        guard !file.isEmpty else { return }
        let url: URL = ModelDesk.url(file)
        DispatchQueue.global(qos: .utility).async {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Efface du dossier tout ce qui n'est pas dans `keeping`.
    private static func sweep(keeping: Set<String>) {
        guard let found = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        for name in found where !keeping.contains(name) {
            try? FileManager.default.removeItem(at: ModelDesk.url(name))
        }
    }

    // MARK: Les textes

    /// Le nom affiché d'un objet : celui de son fichier, sans l'extension.
    private static func displayName(_ url: URL) -> String {
        let base: String = url.deletingPathExtension().lastPathComponent.trimmingCharacters(in: .whitespacesAndNewlines)
        if base.isEmpty { return T("Objet", "Object") }
        return String(base.prefix(40))
    }

    private static func message(_ failure: ImportedModel.Failure) -> String {
        switch failure {
        case .unreadable:
            return T("Ce modèle n'a pas pu être lu. Le format USDZ est celui qui marche le mieux.",
                     "This model could not be read. USDZ is the format that works best.")
        case .empty:
            return T("Ce fichier ne contient aucun objet à montrer.", "This file has no object to show.")
        }
    }
}
