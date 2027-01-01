import Foundation
import Observation

// Les annonces de l'utilisateur, gardées dans un fichier sur l'iPhone. Pas de compte, pas de serveur.

@MainActor @Observable
final class Garage {
    static let shared = Garage()

    private(set) var ads: [Listing] = []
    /// L'annonce choisie pour l'analyse complète offerte.
    private(set) var freeCar: UUID?
    let knowledge: Knowledge
    @ObservationIgnored private let folder: URL
    @ObservationIgnored private var file: URL { folder.appendingPathComponent("annonces.json") }

    private init() {
        func data(_ name: String) -> Data { Bundle.main.url(forResource: name, withExtension: "json").flatMap { try? Data(contentsOf: $0) } ?? Data() }
        guard let known = try? Knowledge(reliability: data("fiabilite"), faults: data("pannes")) else { fatalError("Données de fiabilité absentes ou illisibles") }
        knowledge = known
        folder = URL.applicationSupportDirectory.appendingPathComponent("Tacot", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        freeCar = UserDefaults.standard.string(forKey: "freeCar").flatMap(UUID.init)
        load()
    }

    /// Faux tant que le fichier existe mais ne s'ouvre pas (iPhone encore verrouillé) : rien n'est alors écrit par-dessus.
    @ObservationIgnored private var loaded = false

    /// Appelé au départ, puis à chaque retour dans l'appli.
    func load() {
        guard !loaded else { return }
        var damaged = false
        if Launch.screen != nil {
            ads = Launch.screen == "vide" ? [] : Samples.listings()
        } else if FileManager.default.fileExists(atPath: file.path) {
            guard let stored = try? Data(contentsOf: file) else { return }
            let read = Archive.ads(from: stored)
            ads += read?.ads ?? []
            // Un fichier abîmé, même en partie, est mis de côté : jamais écrasé.
            damaged = read.map { $0.lost > 0 } ?? true
            if damaged { try? FileManager.default.copyItem(at: file, to: folder.appendingPathComponent("annonces-\(Int(Date().timeIntervalSince1970)).json")) }
        }
        loaded = true
        // Une seule copie : le fichier est réécrit avec ce qui a pu être lu.
        if damaged { save() }
    }

    // MARK: Lire et écrire

    func ad(_ id: UUID) -> Listing? { ads.first { $0.id == id } }
    func report(_ ad: Listing) -> Report { Rules.report(ad, others: ads.filter { $0.sample == ad.sample }, knowledge: knowledge) }

    func add(_ ad: Listing) {
        ads.insert(ad, at: 0)
        save()
    }

    func update(_ id: UUID, _ change: (inout Listing) -> Void) {
        guard let i = ads.firstIndex(where: { $0.id == id }) else { return }
        change(&ads[i])
        save()
    }

    func delete(_ id: UUID) {
        guard let ad = ad(id) else { return }
        for name in ad.images { try? FileManager.default.removeItem(at: imageURL(name)) }
        ads.removeAll { $0.id == id }
        save()
    }

    func deleteAll() {
        for ad in ads { delete(ad.id) }
        // Les copies de fichiers abîmés partent aussi.
        for file in (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? [] where file.lastPathComponent.hasPrefix("annonces-") { try? FileManager.default.removeItem(at: file) }
    }

    func addSamples() {
        for ad in Samples.listings().reversed() { add(ad) }
    }

    private func save() {
        guard loaded, Launch.screen == nil, let data = try? JSONEncoder().encode(ads) else { return }
        try? data.write(to: file, options: [.atomic, .completeFileProtection])
    }

    // MARK: Les captures

    func imageURL(_ name: String) -> URL { folder.appendingPathComponent(name) }

    func keep(_ image: Data) -> String? {
        let name = UUID().uuidString + ".img"
        return (try? image.write(to: imageURL(name), options: [.atomic, .completeFileProtection])) == nil ? nil : name
    }

    /// Ajoute une annonce à partir d'une ou plusieurs captures de la même annonce.
    func add(images: [Data]) async throws -> UUID {
        let ad = try await read(images, into: nil)
        add(ad)
        return ad.id
    }

    /// Complète une annonce avec d'autres captures : le texte est relu en entier, le travail déjà fait est gardé.
    func extend(_ id: UUID, images: [Data]) async throws {
        guard let old = ad(id) else { return }
        let new = try await read(images, into: old)
        update(id) { $0 = new }
    }

    /// Reprend une annonce déjà suivie avec sa capture du jour : ce qui a changé est noté.
    func refresh(_ id: UUID, images: [Data]) async throws {
        guard let old = ad(id) else { return }
        var new = try Follow.refresh(old, with: Reader.read(try await lines(images)))
        new.images += images.compactMap(keep)
        update(id) { $0 = new }
    }

    private func lines(_ images: [Data]) async throws -> [String] {
        let lines = try await Task.detached(priority: .userInitiated) { try images.flatMap { try TextReading.lines(in: $0) } }.value
        guard lines.joined().count > 12 else { throw TextReading.Failure.unreadable }
        return lines
    }

    // MARK: Sauvegarder

    /// Vrai s'il y a autre chose que des exemples à sauvegarder.
    var canBackUp: Bool { ads.contains { !$0.sample } }

    func backup() throws -> Data {
        var images: [String: Data] = [:]
        for name in ads.filter({ !$0.sample }).flatMap(\.images) { images[name] = try? Data(contentsOf: imageURL(name)) }
        return try Archive.pack(ads, images: images)
    }

    /// Remet les annonces d'une sauvegarde. Celles qui sont déjà là ne sont pas touchées.
    func restore(_ data: Data) throws -> (added: Int, known: Int, lost: Int) {
        let read = try Archive.unpack(data)
        let fresh = read.ads.filter { ad($0.id) == nil }
        for ad in fresh { for name in ad.images { if let image = read.images[name] { try image.write(to: imageURL(name), options: [.atomic, .completeFileProtection]) } } }
        ads = (ads + fresh).sorted { $0.added > $1.added }
        save()
        return (fresh.count, read.ads.count - fresh.count, read.lost)
    }

    private func read(_ images: [Data], into old: Listing?) async throws -> Listing {
        let lines = try await lines(images)
        var ad = Reader.read((old?.text.components(separatedBy: "\n") ?? []) + lines)
        if let old { ad.keep(from: old) }
        ad.images = (old?.images ?? []) + images.compactMap(keep)
        return ad
    }

    func add(text: String) -> UUID {
        let ad = Reader.read(text.components(separatedBy: .newlines))
        add(ad)
        return ad.id
    }

    // MARK: Ce qui est ouvert

    /// Vrai si l'analyse complète de cette voiture est ouverte : Pass, exemple, ou voiture offerte.
    func isOpen(_ ad: Listing) -> Bool { PassStore.shared.owned || ad.sample || ad.id == freeCar }
    var freeLeft: Bool { freeCar == nil }
    func useFree(on id: UUID) {
        guard freeCar == nil else { return }
        freeCar = id
        UserDefaults.standard.set(id.uuidString, forKey: "freeCar")
    }
}
