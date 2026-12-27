// SAVEGIF : les fichiers de la bibliothèque, dans le dossier partagé entre l'app, le clavier,
// l'extension de partage et l'extension iMessage (groupe d'app group.com.padelup.savegif).
// Une fiche par GIF (items/<id>.json) : deux programmes peuvent en ajouter en même temps sans s'écraser.
// Ce fichier n'utilise que Foundation : il se teste aussi hors d'un iPhone.
import Foundation

enum AppGroup {
    static let id = "group.com.padelup.savegif"
}

final class LibraryFiles {
    static let shared = LibraryFiles()

    let root: URL
    private let fm = FileManager.default

    init(root: URL? = nil) {
        if let root {
            self.root = root
        } else {
            var base: URL?
            #if canImport(Darwin)
            base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id)
            #endif
            // Sans le groupe d'app (build non signé), l'app garde sa bibliothèque pour elle.
            let fallback = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
                ?? URL(fileURLWithPath: NSTemporaryDirectory())
            self.root = (base ?? fallback).appendingPathComponent("SaveGIF", isDirectory: true)
        }
        for dir in [itemsDir, mediaDir, thumbsDir, gifsDir, stickersDir, tempDir] {
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    /// Vrai quand le dossier est bien celui du groupe d'app (donc visible par le clavier et les extensions).
    var isShared: Bool {
        #if canImport(Darwin)
        return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: AppGroup.id) != nil
        #else
        return false
        #endif
    }

    var itemsDir: URL { root.appendingPathComponent("items", isDirectory: true) }
    var mediaDir: URL { root.appendingPathComponent("media", isDirectory: true) }
    var thumbsDir: URL { root.appendingPathComponent("thumbs", isDirectory: true) }
    var gifsDir: URL { root.appendingPathComponent("gifs", isDirectory: true) }
    var stickersDir: URL { root.appendingPathComponent("stickers", isDirectory: true) }
    var tempDir: URL { root.appendingPathComponent("tmp", isDirectory: true) }

    func mediaURL(_ id: String) -> URL { mediaDir.appendingPathComponent(id + ".mp4") }
    func thumbURL(_ id: String) -> URL { thumbsDir.appendingPathComponent(id + ".jpg") }
    /// Le GIF léger, prêt à être copié depuis le clavier.
    func gifURL(_ id: String) -> URL { gifsDir.appendingPathComponent(id + ".gif") }
    private func itemURL(_ id: String) -> URL { itemsDir.appendingPathComponent(id + ".json") }

    func exists(_ url: URL) -> Bool { fm.fileExists(atPath: url.path) }

    func size(_ url: URL) -> Int {
        ((try? fm.attributesOfItem(atPath: url.path))?[.size] as? NSNumber)?.intValue ?? 0
    }

    func tempURL(_ ext: String) -> URL {
        tempDir.appendingPathComponent(UUID().uuidString + "." + ext)
    }

    func clearTemp() {
        for url in (try? fm.contentsOfDirectory(at: tempDir, includingPropertiesForKeys: nil)) ?? [] {
            try? fm.removeItem(at: url)
        }
    }

    // MARK: Fiches

    func loadItems() -> [LibraryItem] {
        let urls = (try? fm.contentsOfDirectory(at: itemsDir, includingPropertiesForKeys: nil)) ?? []
        let decoder = JSONDecoder()
        var items: [LibraryItem] = []
        for url in urls where url.pathExtension == "json" {
            if let data = try? Data(contentsOf: url), let item = try? decoder.decode(LibraryItem.self, from: data) {
                items.append(item)
            }
        }
        return items.sorted { $0.createdAt > $1.createdAt }
    }

    func item(_ id: String) -> LibraryItem? {
        guard let data = try? Data(contentsOf: itemURL(id)) else { return nil }
        return try? JSONDecoder().decode(LibraryItem.self, from: data)
    }

    func save(_ item: LibraryItem) {
        guard let data = try? JSONEncoder().encode(item) else { return }
        try? data.write(to: itemURL(item.id), options: .atomic)
    }

    func delete(_ id: String) {
        for url in [itemURL(id), mediaURL(id), thumbURL(id), gifURL(id)] { try? fm.removeItem(at: url) }
        var gone = deletedIDs
        if !gone.contains(id) { gone.append(id); deletedIDs = gone }
    }

    /// Les GIFs supprimés ici : la synchro iCloud les supprime aussi sur les autres appareils.
    var deletedIDs: [String] {
        get {
            guard let data = try? Data(contentsOf: root.appendingPathComponent("deleted.json")) else { return [] }
            return (try? JSONDecoder().decode([String].self, from: data)) ?? []
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                try? data.write(to: root.appendingPathComponent("deleted.json"), options: .atomic)
            }
        }
    }

    // MARK: Stickers

    /// Les stickers pour iMessage (GIF ou PNG de 500 Ko au plus), du plus récent au plus ancien.
    func stickerFiles() -> [URL] {
        let urls = (try? fm.contentsOfDirectory(at: stickersDir, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        let kept = urls.filter { ["gif", "png"].contains($0.pathExtension.lowercased()) }
        func date(_ u: URL) -> Date {
            (try? u.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
        }
        return kept.sorted { date($0) > date($1) }
    }

    /// Le même sticker au format demandé par WhatsApp (WebP 512 × 512), s'il existe.
    func webpURL(forSticker url: URL) -> URL {
        url.deletingPathExtension().appendingPathExtension("webp")
    }

    func newStickerURL(_ ext: String) -> URL {
        stickersDir.appendingPathComponent("s-" + String(Int(Date().timeIntervalSince1970 * 1000)) + "." + ext)
    }

    func deleteSticker(_ url: URL) {
        try? fm.removeItem(at: url)
        try? fm.removeItem(at: webpURL(forSticker: url))
    }
}
