// SAVEGIF : transforme un GIF en Live Photo (une photo et sa courte vidéo), utilisable en fond d'écran animé.
import AVFoundation

enum LivePhoto {
    /// Fabrique les deux moitiés de la Live Photo : trois secondes au plus, reliées par le même identifiant.
    static func make(video: URL, edit: EditSettings, name: String,
                     files: LibraryFiles = .shared) async throws -> (photo: URL, movie: URL, frames: Int) {
        var spec = RenderSpec()
        spec.edit = edit
        spec.maxWidth = 1080
        spec.fps = 24
        spec.maxSeconds = 3
        let frames = try await FrameRenderer.render(url: video, spec: spec)
        guard !frames.images.isEmpty else { throw RenderError.unreadable }
        let id = UUID().uuidString
        let photo = files.tempDir.appendingPathComponent(name + "-live.jpg")
        let movie = files.tempDir.appendingPathComponent(name + "-live.mov")
        try Encode.jpeg(frames.images[frames.images.count / 2], to: photo, quality: 0.9, livePhotoID: id)
        try await Encode.movie(frames, to: movie, fileType: .mov, livePhotoID: id)
        return (photo, movie, frames.images.count)
    }
}
