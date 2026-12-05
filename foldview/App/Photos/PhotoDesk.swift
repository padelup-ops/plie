import Foundation
import ImageIO
import Observation
import SwiftUI
import UIKit

/// Les photos de la pièce, vues depuis l'interface : les cadres accrochés, leur style, le diaporama.
///
/// Les photos ne quittent jamais l'appareil : chaque photo choisie est réduite puis enregistrée dans
/// `Application Support/Photos/<id>.jpg` (un dossier tenu hors des sauvegardes), et rien d'autre n'est gardé.
/// Tout se passe sur le fil principal, sauf le décodage des images.
@Observable
final class PhotoDesk {
    /// Un cadre accroché.
    struct Item: Identifiable, Codable, Equatable {
        let id: String
        /// Le fichier de sa photo, dans le dossier des photos.
        var file: String
        var style: FrameStyle
    }

    /// Les intervalles du diaporama, en minutes.
    static let intervals: [Int] = [1, 5, 15, 30, 60]
    /// La pièce est petite : au-delà, les murs sont pleins (et la mémoire aussi).
    static let maxFrames = 12
    /// Le nombre de photos que la réserve du diaporama peut contenir.
    static let maxPool = 60
    /// Le grand côté d'une photo gardée, en pixels.
    static let side = 1280
    /// Le grand côté d'une vignette de la page.
    static let thumbnailSide = 200

    @ObservationIgnored private let stage: RoomStage
    @ObservationIgnored private let shop: Shop
    @ObservationIgnored private let store = UserDefaults.standard

    /// Les cadres accrochés, dans l'ordre où ils l'ont été.
    private(set) var items: [Item]
    /// La réserve du diaporama : des photos (leurs fichiers) qui passent dans les cadres sans avoir le leur.
    private(set) var pool: [String]

    /// Le diaporama (Pro) : les cadres changent de photo à intervalle régulier.
    var slideshow: Bool {
        didSet {
            guard slideshow != oldValue else { return }
            if slideshow, !shop.require(.pro) {
                slideshow = false
                return
            }
            store.set(slideshow, forKey: PhotoDesk.slideshowKey)
            if slideshow {
                needsSchedule = true
            } else {
                // Chaque cadre retrouve sa propre photo.
                for item in items { display(item.file, in: item) }
            }
        }
    }

    /// Toutes les combien de minutes un cadre change de photo : une des valeurs de `intervals`.
    var slideshowMinutes: Int {
        didSet {
            guard slideshowMinutes != oldValue else { return }
            store.set(slideshowMinutes, forKey: PhotoDesk.minutesKey)
            needsSchedule = true
        }
    }

    /// Change à chaque vignette prête : c'est ce qui fait redessiner la page (voir `thumbnail`).
    private var revision = 0

    @ObservationIgnored private var thumbnails: [String: UIImage] = [:]
    /// Les cadres dans la pièce, par identifiant.
    @ObservationIgnored private var frames: [String: PhotoFrame] = [:]
    /// Le fichier que chaque cadre montre en ce moment.
    @ObservationIgnored private var showing: [String: String] = [:]
    /// Quand chaque cadre change de photo la prochaine fois.
    @ObservationIgnored private var due: [String: Date] = [:]
    @ObservationIgnored private var needsSchedule = true

    private static let itemsKey = "photos.items"
    private static let poolKey = "photos.pool"
    private static let slideshowKey = "photos.slideshow"
    private static let minutesKey = "photos.minutes"

    init(stage: RoomStage, shop: Shop) {
        self.stage = stage
        self.shop = shop
        let defaults = UserDefaults.standard
        var savedItems: [Item] = []
        if let data = defaults.data(forKey: PhotoDesk.itemsKey), let decoded = try? JSONDecoder().decode([Item].self, from: data) {
            savedItems = decoded
        }
        var savedPool: [String] = []
        if let data = defaults.data(forKey: PhotoDesk.poolKey), let decoded = try? JSONDecoder().decode([String].self, from: data) {
            savedPool = decoded
        }
        items = savedItems
        pool = savedPool
        slideshow = defaults.bool(forKey: PhotoDesk.slideshowKey)
        let minutes: Int = defaults.integer(forKey: PhotoDesk.minutesKey)
        slideshowMinutes = PhotoDesk.intervals.contains(minutes) ? minutes : 5
        restore()
    }

    // MARK: Les cadres

    /// Le nom du cadre dans la scène : c'est sous ce nom qu'on le déplace (`Arranger.begin`).
    func key(_ item: Item) -> String { "photo." + item.id }

    /// Peut-on accrocher une photo de plus sans rien acheter ?
    var canAddFree: Bool { shop.allows(.pro) || items.count < Shop.freePhotos }

    /// Les murs sont pleins.
    var isFull: Bool { items.count >= PhotoDesk.maxFrames }

    /// Accroche une photo choisie par l'utilisateur (les données telles que la photothèque les donne). Au-delà de
    /// `Shop.freePhotos` cadres, il faut « Pro » : sinon la page d'achat s'ouvre et rien n'est accroché.
    /// Répond si le cadre est bien au mur.
    @MainActor
    @discardableResult
    func add(_ data: Data) async -> Bool {
        guard !isFull else { return false }
        if items.count >= Shop.freePhotos, !shop.require(.pro) { return false }
        let id: String = UUID().uuidString
        let file: String = id + ".jpg"
        let url: URL = PhotoDesk.url(file)
        let made: Prepared? = await Task.detached(priority: .userInitiated) { PhotoDesk.prepare(data, to: url) }.value
        guard let made else { return false }
        // Pendant le décodage, une autre photo a pu prendre la dernière place.
        if isFull || !canAddFree {
            PhotoDesk.delete(file)
            return false
        }
        let item = Item(id: id, file: file, style: .wood)
        let place: Placement? = startingPlace()
        items.append(item)
        save()
        thumbnails[file] = made.thumbnail
        revision += 1
        hang(item, image: made.image, at: place)
        needsSchedule = true
        return true
    }

    /// Retire un cadre : il quitte la pièce, sa photo est effacée, sa place est oubliée.
    func remove(_ item: Item) {
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        let gone: Item = items.remove(at: index)
        save()
        let name: String = key(gone)
        stage.set(nil, key: name)
        stage.forget(name)
        frames[gone.id] = nil
        showing[gone.id] = nil
        due[gone.id] = nil
        thumbnails[gone.file] = nil
        revision += 1
        PhotoDesk.delete(gone.file)
        releaseMissing()
        needsSchedule = true
    }

    /// Change le style d'un cadre. Le bois et le fin noir sont offerts ; les autres demandent « Pro ».
    func setStyle(_ style: FrameStyle, for item: Item) {
        guard let index = items.firstIndex(where: { $0.id == item.id }), items[index].style != style else { return }
        guard shop.require(style.access) else { return }
        items[index].style = style
        save()
        if let frame = frames[item.id] {
            stage.change(frame) { $0.style = style }
        }
    }

    /// La vignette d'un cadre, pour la page. `nil` tant qu'elle n'est pas prête.
    func thumbnail(_ item: Item) -> UIImage? { thumbnail(file: item.file) }

    /// La vignette d'une photo de la réserve.
    func thumbnail(file: String) -> UIImage? {
        _ = revision
        return thumbnails[file]
    }

    // MARK: La réserve du diaporama

    /// Ajoute une photo à la réserve (Pro, comme le diaporama).
    @MainActor
    @discardableResult
    func addToPool(_ data: Data) async -> Bool {
        guard pool.count < PhotoDesk.maxPool, shop.require(.pro) else { return false }
        let file: String = UUID().uuidString + ".jpg"
        let url: URL = PhotoDesk.url(file)
        let made: Prepared? = await Task.detached(priority: .userInitiated) { PhotoDesk.prepare(data, to: url) }.value
        guard let made else { return false }
        if pool.count >= PhotoDesk.maxPool {
            PhotoDesk.delete(file)
            return false
        }
        pool.append(file)
        save()
        thumbnails[file] = made.thumbnail
        revision += 1
        return true
    }

    /// Retire une photo de la réserve et l'efface.
    func removeFromPool(_ file: String) {
        guard let index = pool.firstIndex(of: file) else { return }
        pool.remove(at: index)
        save()
        thumbnails[file] = nil
        revision += 1
        PhotoDesk.delete(file)
        releaseMissing()
    }

    // MARK: Le diaporama

    /// Appelé chaque seconde : fait tourner le diaporama.
    ///
    /// Chaque cadre passe, toutes les `slideshowMinutes`, à la photo suivante de l'ensemble (les photos des cadres,
    /// puis la réserve). Les cadres changent l'un après l'autre, le dernier d'abord : il libère sa photo pour celui
    /// d'avant, et deux cadres ne montrent pas la même photo (sauf un instant, s'il n'y a aucune photo en réserve).
    func tick(_ now: Date) {
        guard slideshow, shop.allows(.pro), !frames.isEmpty else { return }
        let ring: [String] = photoRing
        guard ring.count > 1 else { return }
        let period: TimeInterval = TimeInterval(max(1, slideshowMinutes) * 60)
        if needsSchedule { schedule(from: now, period: period) }
        var late = false
        for item in items {
            guard let when = due[item.id] else {
                needsSchedule = true
                continue
            }
            guard now >= when else { continue }
            advance(item, in: ring)
            let next: Date = when.addingTimeInterval(period)
            // L'app a dormi plus d'un tour : on repart d'ici, de nouveau en décalé.
            if next <= now { late = true }
            due[item.id] = next
        }
        if late { schedule(from: now, period: period) }
    }

    /// Toutes les photos du diaporama, dans l'ordre : celles des cadres, puis la réserve.
    private var photoRing: [String] { items.map(\.file) + pool }

    /// Donne à chaque cadre l'heure de son prochain changement, en décalé : le dernier cadre change le premier.
    private func schedule(from now: Date, period: TimeInterval) {
        needsSchedule = false
        due.removeAll()
        let count: Int = items.count
        guard count > 0 else { return }
        for (index, item) in items.enumerated() {
            let share: Double = Double(count - index) / Double(count)
            due[item.id] = now.addingTimeInterval(period * share)
        }
    }

    /// Fait passer un cadre à la photo suivante, en sautant celles que d'autres cadres montrent déjà.
    private func advance(_ item: Item, in ring: [String]) {
        let current: String = showing[item.id] ?? item.file
        guard let at = ring.firstIndex(of: current) else {
            display(item.file, in: item)
            return
        }
        var busy = Set<String>()
        for (id, file) in showing where id != item.id { busy.insert(file) }
        var choice: String = ring[(at + 1) % ring.count]
        for step in 1..<ring.count {
            let candidate: String = ring[(at + step) % ring.count]
            if !busy.contains(candidate) {
                choice = candidate
                break
            }
        }
        display(choice, in: item)
    }

    /// Montre cette photo dans ce cadre : elle est lue hors du fil principal, puis le cadre fait son fondu.
    private func display(_ file: String, in item: Item) {
        let id: String = item.id
        guard let frame = frames[id], showing[id] != file else { return }
        showing[id] = file
        let url: URL = PhotoDesk.url(file)
        Task { @MainActor [weak self] in
            let image: UIImage? = await Task.detached(priority: .utility) { PhotoDesk.load(url, side: PhotoDesk.side) }.value
            // Entre-temps, le cadre a pu être retiré ou recevoir une autre photo.
            guard let self, let image, self.showing[id] == file, self.frames[id] === frame else { return }
            self.stage.change(frame) { $0.image = image }
        }
    }

    /// Une photo a été effacée : les cadres qui la montraient reviennent à la leur.
    private func releaseMissing() {
        let ring: [String] = photoRing
        for item in items {
            guard let file = showing[item.id], file != item.file, !ring.contains(file) else { continue }
            display(item.file, in: item)
        }
    }

    // MARK: Les places

    /// Met un cadre dans la pièce. `place` : sa place de départ (`nil` : celle que l'utilisateur lui a donnée, sinon
    /// celle du décor).
    private func hang(_ item: Item, image: UIImage, at place: Placement?) {
        let frame = PhotoFrame(image: image, style: item.style)
        frames[item.id] = frame
        showing[item.id] = item.file
        let name: String = key(item)
        // La place est donnée avant le cadre : `stage.set` la lui remet en le posant.
        if let place { stage.place(name, at: place) }
        stage.set(frame, key: name)
    }

    /// La place de départ d'un nouveau cadre. Le premier prend celle du décor (`nil`). Les suivants se rangent à côté
    /// sur le même mur, puis sur les deux autres, toujours sous la limite de ce qu'on voit du mur du fond.
    /// L'utilisateur les déplace ensuite au doigt.
    private func startingPlace() -> Placement? {
        let anchors: RoomAnchors? = stage.anchors
        let visible: Float = anchors?.backWallVisible ?? 0.6
        var base: Placement = anchors?.spot(.frames) ?? RoomAnchors.usualSpot(.frames, visible: visible)
        if base.surface == .floor { base = Placement.wall(.backWall, 0.4, visible * 0.5) }

        // Où sont les cadres déjà accrochés
        var taken: [Placement] = []
        for item in items { taken.append(stage.placement(of: key(item)) ?? base) }
        if taken.isEmpty { return nil }

        // La taille d'un cadre et de son voisinage, rapportée à chaque mur
        let unit: Float = anchors?.unit ?? 0.07
        let width: Float = max(0.01, anchors?.width ?? 0.07)
        let depth: Float = max(0.01, anchors?.depth ?? 0.07)
        let height: Float = max(0.01, anchors?.height ?? 0.1)
        func spacing(_ surface: Placement.Surface) -> Float {
            let span: Float = surface == .backWall ? width : depth
            return max(0.2, min(0.46, 0.46 * unit / span))
        }
        // La hauteur : le haut du cadre reste sous la limite de visibilité.
        let half: Float = 0.26 * unit / height
        let level: Float = max(0.12, min(visible * 0.55, visible - half))

        // Les places, par ordre de préférence. La première est celle du décor.
        var seats: [Placement] = [base]
        let near: Float = spacing(base.surface)
        let offsets: [Float] = [1, -1, 2, -2]
        for k in offsets {
            let u: Float = base.u + k * near
            if u >= near * 0.5, u <= 1 - near * 0.5 {
                seats.append(Placement.wall(base.surface, u, base.v))
            }
        }
        let others: [Placement.Surface]
        switch base.surface {
        case .leftWall: others = [.backWall, .rightWall]
        case .rightWall: others = [.backWall, .leftWall]
        default: others = [.leftWall, .rightWall]
        }
        for surface in others {
            // Sur un mur de côté, u va de l'écran (0) vers le fond (1) : le fond d'abord, on l'y voit mieux.
            let spots: [Float] = surface == .backWall ? [0.3, 0.7] : [0.64, 0.3]
            for u in spots { seats.append(Placement.wall(surface, u, level)) }
        }

        func free(_ seat: Placement) -> Bool {
            let reach: Float = spacing(seat.surface) * 0.6
            for other in taken where other.surface == seat.surface {
                if abs(other.u - seat.u) < reach, abs(other.v - seat.v) < 0.3 { return false }
            }
            return true
        }
        for (index, seat) in seats.enumerated() where free(seat) {
            // La place du décor, si elle est libre : le cadre la suivra d'un décor à l'autre.
            return index == 0 ? nil : seat
        }
        // Tout est pris : un peu plus bas et plus petit, pour ne pas recouvrir exactement un autre cadre.
        var spare: Placement = seats.count > 1 ? seats[1 + items.count % (seats.count - 1)] : base
        spare.v = max(0.1, spare.v - 0.12)
        spare.scale = 0.8
        return spare
    }

    // MARK: Garder

    private func save() {
        if let data = try? JSONEncoder().encode(items) { store.set(data, forKey: PhotoDesk.itemsKey) }
        if let data = try? JSONEncoder().encode(pool) { store.set(data, forKey: PhotoDesk.poolKey) }
    }

    /// Au lancement : les cadres gardés retrouvent leur mur, puis les vignettes de la page sont préparées.
    private func restore() {
        let saved: [Item] = items
        let files: [String] = saved.map(\.file) + pool
        Task { @MainActor [weak self] in
            // Les fichiers que plus rien ne désigne (un ajout interrompu) sont effacés.
            let keep = Set(files)
            await Task.detached(priority: .utility) { PhotoDesk.sweep(keeping: keep) }.value
            for item in saved {
                let url: URL = PhotoDesk.url(item.file)
                let image: UIImage? = await Task.detached(priority: .userInitiated) { PhotoDesk.load(url, side: PhotoDesk.side) }.value
                guard let self else { return }
                guard let current = self.items.first(where: { $0.id == item.id }), self.frames[item.id] == nil else { continue }
                if let image {
                    self.hang(current, image: image, at: nil)
                } else if !FileManager.default.fileExists(atPath: url.path) {
                    // La photo n'est plus là (appareil restauré d'une sauvegarde : les photos n'y sont pas).
                    self.remove(current)
                }
            }
            for file in files {
                let url: URL = PhotoDesk.url(file)
                let small: UIImage? = await Task.detached(priority: .utility) { PhotoDesk.load(url, side: PhotoDesk.thumbnailSide) }.value
                guard let self else { return }
                if let small {
                    self.thumbnails[file] = small
                    self.revision += 1
                } else if self.pool.contains(file), !FileManager.default.fileExists(atPath: url.path) {
                    self.removeFromPool(file)
                }
            }
        }
    }

    // MARK: Les fichiers et les images (hors du fil principal)

    /// Une photo prête : l'image du cadre et la vignette de la page.
    private struct Prepared: @unchecked Sendable {
        let image: UIImage
        let thumbnail: UIImage
    }

    /// Le dossier des photos : `Application Support/Photos`.
    private static let folder: URL = {
        let roots: [URL] = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)
        let root: URL = roots.first ?? FileManager.default.temporaryDirectory
        return root.appendingPathComponent("Photos", isDirectory: true)
    }()

    private static func url(_ file: String) -> URL {
        folder.appendingPathComponent(file, isDirectory: false)
    }

    /// Réduit une photo choisie (grand côté 1280 px au plus, orientation appliquée), l'enregistre en JPEG et rend
    /// l'image du cadre avec sa vignette. `nil` si ce n'est pas une image lisible ou si l'écriture échoue.
    private static func prepare(_ data: Data, to url: URL) -> Prepared? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions as CFDictionary),
              let full = downsample(source, side: side) else { return nil }
        let image = UIImage(cgImage: full)
        guard let jpeg = image.jpegData(compressionQuality: 0.86) else { return nil }
        do {
            var directory: URL = folder
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            // Les photos restent sur l'appareil : le dossier ne part pas dans les sauvegardes.
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? directory.setResourceValues(values)
            try jpeg.write(to: url, options: .atomic)
        } catch {
            return nil
        }
        let small: UIImage = downsample(source, side: thumbnailSide).map { UIImage(cgImage: $0) } ?? image
        return Prepared(image: image, thumbnail: small)
    }

    /// Relit une photo gardée, à la taille voulue.
    private static func load(_ url: URL, side: Int) -> UIImage? {
        let sourceOptions: [CFString: Any] = [kCGImageSourceShouldCache: false]
        guard let source = CGImageSourceCreateWithURL(url as CFURL, sourceOptions as CFDictionary),
              let image = downsample(source, side: side) else { return nil }
        return UIImage(cgImage: image)
    }

    /// Décode une image à une taille réduite, tournée dans le bon sens (orientation EXIF appliquée).
    private static func downsample(_ source: CGImageSource, side: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
            kCGImageSourceThumbnailMaxPixelSize: side,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    }

    private static func delete(_ file: String) {
        let url: URL = PhotoDesk.url(file)
        DispatchQueue.global(qos: .utility).async {
            try? FileManager.default.removeItem(at: url)
        }
    }

    /// Efface du dossier tout ce qui n'est pas dans `keeping`.
    private static func sweep(keeping: Set<String>) {
        guard let found = try? FileManager.default.contentsOfDirectory(atPath: folder.path) else { return }
        for name in found where !keeping.contains(name) {
            try? FileManager.default.removeItem(at: PhotoDesk.url(name))
        }
    }
}
