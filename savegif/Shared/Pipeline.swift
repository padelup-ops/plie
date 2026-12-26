// SAVEGIF : les grandes étapes. Ranger un post dans la bibliothèque, exporter un GIF ou un MP4
// (avec une taille cible), enregistrer dans Photos. Utilisé par l'app et par l'extension de partage.
import AVFoundation
import Photos
import UIKit

// MARK: - Ajout à la bibliothèque

enum Importer {
    /// Télécharge les vidéos d'un post et crée leurs fiches. Un GIF déjà présent n'est pas retéléchargé.
    static func add(_ post: XPost, files: LibraryFiles = .shared) async throws -> [LibraryItem] {
        var added: [LibraryItem] = []
        for (i, video) in post.videos.enumerated() {
            let id = "\(post.id)-\(i + 1)"
            if let existing = files.item(id), files.exists(files.mediaURL(id)), files.exists(files.thumbURL(id)) {
                added.append(existing)
                continue
            }
            guard let url = URL(string: video.url) else { continue }
            try await XResolver.download(url, to: files.mediaURL(id))
            let item = LibraryItem(id: id, postURL: post.url, author: post.author, text: post.text, videoURL: video.url,
                                   width: video.width, height: video.height, duration: video.duration, createdAt: Date())
            added.append(try await register(item, files: files))
        }
        if added.isEmpty { throw XError.noMedia }
        return added
    }

    /// Mesure la vidéo déjà sur le disque, fait sa vignette et enregistre sa fiche.
    static func register(_ item: LibraryItem, files: LibraryFiles = .shared) async throws -> LibraryItem {
        let media = files.mediaURL(item.id)
        var item = item
        do {
            let info = try await FrameRenderer.info(media)
            item.width = info.width
            item.height = info.height
            item.duration = info.duration
        } catch {
            try? FileManager.default.removeItem(at: media)
            throw error
        }
        if let thumb = await FrameRenderer.thumbnail(url: media) {
            try? Encode.jpeg(thumb, to: files.thumbURL(item.id), quality: 0.8)
        }
        files.save(item)
        return item
    }

    /// Prépare le GIF léger que le clavier copie d'un geste (le clavier a trop peu de mémoire pour le fabriquer).
    static func ensureKeyboardGIF(_ item: LibraryItem, files: LibraryFiles = .shared) async {
        let media = files.mediaURL(item.id)
        guard !files.exists(files.gifURL(item.id)), files.exists(media) else { return }
        guard let result = try? await Exporter.gif(video: media, edit: EditSettings(), width: 320, budget: 3_000_000,
                                                   maxSeconds: 8, name: "kb-" + item.id, files: files) else { return }
        try? FileManager.default.removeItem(at: files.gifURL(item.id))
        try? FileManager.default.moveItem(at: result.url, to: files.gifURL(item.id))
    }
}

// MARK: - Export

struct ExportResult {
    var url: URL
    var bytes: Int
    var width: Int
    var height: Int
    var frames: Int
    /// Vrai si le fichier reste plus lourd que la limite demandée, même au plus petit.
    var overBudget = false
}

enum Exporter {
    /// Nom du fichier, comme sur le site : savegif-<post>[-rang].gif
    static func fileName(for item: LibraryItem) -> String {
        let parts = item.id.split(separator: "-")
        let rank = parts.count > 1 && parts.last != "1" ? "-" + String(parts[parts.count - 1]) : ""
        return "savegif-" + (parts.first.map(String.init) ?? "x") + rank
    }

    static func export(video: URL, edit: EditSettings, options: ExportOptions, name: String,
                       files: LibraryFiles = .shared, progress: (@Sendable (Double) -> Void)? = nil) async throws -> ExportResult {
        switch options.format {
        case .gif:
            return try await gif(video: video, edit: edit, width: options.width, budget: options.budget,
                                 name: name, files: files, progress: progress)
        case .mp4:
            return try await mp4(video: video, edit: edit, name: name, files: files, progress: progress)
        }
    }

    /// Fabrique le GIF, puis le refait plus petit tant qu'il dépasse la limite (quatre essais au plus).
    static func gif(video: URL, edit: EditSettings, width: Int, budget: Int, maxSeconds: Double = FramePlan.maxSeconds,
                    name: String, files: LibraryFiles = .shared, progress: (@Sendable (Double) -> Void)? = nil) async throws -> ExportResult {
        let url = files.tempDir.appendingPathComponent(name + ".gif")
        var nextWidth = width
        var nextFPS: Int? = nil
        var last: ExportResult?
        for attempt in 0..<4 {
            var spec = RenderSpec()
            spec.edit = edit
            spec.maxWidth = nextWidth
            spec.fps = nextFPS
            spec.maxSeconds = maxSeconds
            let frames = try await FrameRenderer.render(url: video, spec: spec) { p in progress?(p * 0.7) }
            try await offMain { try Encode.gif(frames, to: url) }
            progress?(1)
            let bytes = files.size(url)
            let result = ExportResult(url: url, bytes: bytes, width: frames.width, height: frames.height, frames: frames.images.count)
            last = result
            if budget <= 0 || bytes <= budget { return result }
            let fps = Int((1 / frames.delay).rounded())
            let w = SizeFit.nextWidth(current: frames.width, bytes: bytes, budget: budget)
            let f = SizeFit.nextFPS(current: fps, bytes: bytes, budget: budget)
            if (w == frames.width && f == fps) || attempt == 3 { break }
            nextWidth = w
            nextFPS = f
        }
        guard var result = last else { throw EncodeError.cannotWrite }
        result.overBudget = true
        return result
    }

    /// Le MP4 d'origine tel quel, ou refait image par image si le montage l'a changé.
    static func mp4(video: URL, edit: EditSettings, name: String, files: LibraryFiles = .shared,
                    progress: (@Sendable (Double) -> Void)? = nil) async throws -> ExportResult {
        let url = files.tempDir.appendingPathComponent(name + ".mp4")
        try? FileManager.default.removeItem(at: url)
        let info = try await FrameRenderer.info(video)
        if edit.isUntouched {
            try FileManager.default.copyItem(at: video, to: url)
            progress?(1)
            return ExportResult(url: url, bytes: files.size(url), width: info.width, height: info.height, frames: 0)
        }
        var spec = RenderSpec()
        spec.edit = edit
        spec.maxWidth = 1080
        spec.fps = min(30, max(10, Int(info.fps.rounded())))
        spec.maxSeconds = 30
        let frames = try await FrameRenderer.render(url: video, spec: spec) { p in progress?(p * 0.6) }
        try await Encode.movie(frames, to: url)
        progress?(1)
        return ExportResult(url: url, bytes: files.size(url), width: frames.width, height: frames.height, frames: frames.images.count)
    }
}

// MARK: - Photos

enum PhotoError: Error, LocalizedError {
    case denied

    var errorDescription: String? {
        tr("Photos access is off. Allow it in Settings to save.",
           "L'accès à Photos est refusé. Autorise-le dans Réglages pour enregistrer.")
    }
}

enum PhotoSaver {
    static func authorize() async -> Bool {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        return status == .authorized || status == .limited
    }

    /// Enregistre un GIF (il reste animé dans Photos) ou une vidéo.
    static func save(_ url: URL, isVideo: Bool) async throws {
        guard await authorize() else { throw PhotoError.denied }
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: isVideo ? .video : .photo, fileURL: url, options: nil)
        }
    }

    /// Enregistre une Live Photo : une photo et sa vidéo, reliées par le même identifiant.
    static func saveLivePhoto(photo: URL, video: URL) async throws {
        guard await authorize() else { throw PhotoError.denied }
        try await PHPhotoLibrary.shared().performChanges {
            let request = PHAssetCreationRequest.forAsset()
            request.addResource(with: .photo, fileURL: photo, options: nil)
            request.addResource(with: .pairedVideo, fileURL: video, options: nil)
        }
    }
}
