// SAVEGIF : la bibliothèque vue par l'app (liste, favoris, collections), ce qui se prépare en arrière-plan
// après un ajout (GIF du clavier, analyse du contenu), et la synchro iCloud.
import Foundation
import Observation
import UIKit

@MainActor @Observable
final class Library {
    static let shared = Library()

    private(set) var items: [LibraryItem] = []
    private(set) var stickers: [URL] = []
    /// Collections créées mais encore vides.
    private(set) var extraCollections: [String] = UserDefaults.standard.stringArray(forKey: "collections") ?? []
    /// GIFs en cours de préparation.
    private(set) var pending: Set<String> = []

    let files = LibraryFiles.shared

    private init() {
        reload()
    }

    func reload() {
        items = files.loadItems()
        stickers = files.stickerFiles()
    }

    func item(_ id: String) -> LibraryItem? {
        items.first { $0.id == id }
    }

    var collections: [String] {
        Array(Set(items.flatMap(\.collections) + extraCollections)).sorted {
            $0.localizedCaseInsensitiveCompare($1) == .orderedAscending
        }
    }

    // MARK: Ajout

    func add(_ post: XPost) async throws -> [LibraryItem] {
        let added = try await Importer.add(post, files: files)
        reload()
        for item in added { finish(item.id) }
        return added
    }

    /// Après l'ajout : la vidéo si elle manque (fiche venue d'iCloud), le GIF du clavier, puis l'analyse du contenu.
    func finish(_ id: String) {
        guard !pending.contains(id) else { return }
        pending.insert(id)
        Task {
            defer { pending.remove(id) }
            guard var item = files.item(id) else { return }
            if !files.exists(files.mediaURL(id)) {
                guard await restore(item) else { return }
                item = files.item(id) ?? item
                reload()
            }
            await Importer.ensureKeyboardGIF(item, files: files)
            if !item.analyzed {
                let found = await Analysis.analyze(files.mediaURL(id))
                if var fresh = files.item(id) {
                    fresh.tags = found.tags
                    fresh.ocr = found.ocr
                    fresh.analyzed = true
                    files.save(fresh)
                }
            }
            reload()
            CloudSync.push()
        }
    }

    /// Reprend ce qui n'est pas fini : GIFs ajoutés par le partage, fiches venues d'un autre appareil.
    func catchUp() {
        for item in items {
            let ready = files.exists(files.mediaURL(item.id)) && files.exists(files.gifURL(item.id)) && item.analyzed
            if !ready { finish(item.id) }
        }
    }

    private func restore(_ item: LibraryItem) async -> Bool {
        if let url = URL(string: item.videoURL),
           (try? await XResolver.download(url, to: files.mediaURL(item.id))) != nil,
           (try? await Importer.register(item, files: files)) != nil {
            return true
        }
        // L'adresse de la vidéo a pu changer : on redemande le post.
        guard let post = try? await XResolver.resolve(item.postURL) else { return false }
        let rank = (Int(item.id.split(separator: "-").last ?? "1") ?? 1) - 1
        guard post.videos.indices.contains(rank), let url = URL(string: post.videos[rank].url),
              (try? await XResolver.download(url, to: files.mediaURL(item.id))) != nil else { return false }
        var updated = item
        updated.videoURL = post.videos[rank].url
        return (try? await Importer.register(updated, files: files)) != nil
    }

    // MARK: Réglages d'un GIF

    func update(_ item: LibraryItem) {
        files.save(item)
        reload()
        CloudSync.push()
    }

    func toggleFavorite(_ id: String) {
        guard var item = item(id) else { return }
        item.favorite.toggle()
        update(item)
    }

    func toggle(collection: String, on id: String) {
        guard var item = item(id) else { return }
        if let i = item.collections.firstIndex(of: collection) { item.collections.remove(at: i) } else { item.collections.append(collection) }
        update(item)
    }

    func addCollection(_ name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, !collections.contains(clean) else { return }
        extraCollections.append(clean)
        UserDefaults.standard.set(extraCollections, forKey: "collections")
    }

    func delete(_ id: String) {
        files.delete(id)
        ThumbCache.drop(id)
        reload()
        CloudSync.push()
    }

    func deleteSticker(_ url: URL) {
        files.deleteSticker(url)
        reload()
    }

    /// Les GIFs qui correspondent à la recherche et au filtre choisi.
    func filtered(query: String, favoritesOnly: Bool, collection: String?) -> [LibraryItem] {
        items.filter { item in
            if favoritesOnly, !item.favorite { return false }
            if let collection, !item.collections.contains(collection) { return false }
            return Search.matches(item, query: query)
        }
    }
}

/// La bibliothèque suit l'utilisateur d'un appareil à l'autre : iCloud transporte les fiches (lien du post,
/// favoris, collections), chaque appareil retélécharge les vidéos chez X.
@MainActor
enum CloudSync {
    private static let key = "library.v1"
    private static var started = false

    static var enabled: Bool {
        get { UserDefaults.standard.object(forKey: "icloud") as? Bool ?? true }
        set {
            UserDefaults.standard.set(newValue, forKey: "icloud")
            if newValue { pull() }
        }
    }

    /// Vrai si l'iPhone est connecté à un compte iCloud.
    static var available: Bool {
        FileManager.default.ubiquityIdentityToken != nil
    }

    static func start() {
        guard !started else { return }
        started = true
        NotificationCenter.default.addObserver(forName: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
                                               object: NSUbiquitousKeyValueStore.default, queue: .main) { _ in
            Task { @MainActor in pull() }
        }
        NSUbiquitousKeyValueStore.default.synchronize()
        pull()
    }

    /// Applique ici ce qui a changé ailleurs, puis renvoie l'état réuni.
    static func pull() {
        guard enabled else { return }
        let library = Library.shared
        let remote = Sync.decode(NSUbiquitousKeyValueStore.default.data(forKey: key))
        let merged = Sync.merge(local: library.items, localDeleted: library.files.deletedIDs, remote: remote)
        for id in merged.toRemove {
            library.files.delete(id)
            ThumbCache.drop(id)
        }
        for record in merged.toAdd { library.files.save(Sync.item(from: record)) }
        if !merged.toRemove.isEmpty || !merged.toAdd.isEmpty {
            library.reload()
            library.catchUp()
        }
        write(merged.state)
    }

    static func push() {
        guard enabled else { return }
        let library = Library.shared
        let remote = Sync.decode(NSUbiquitousKeyValueStore.default.data(forKey: key))
        write(Sync.merge(local: library.items, localDeleted: library.files.deletedIDs, remote: remote).state)
    }

    private static func write(_ state: SyncState) {
        let data = Sync.encode(state)
        if NSUbiquitousKeyValueStore.default.data(forKey: key) != data {
            NSUbiquitousKeyValueStore.default.set(data, forKey: key)
        }
    }
}
