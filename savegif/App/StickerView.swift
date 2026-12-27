// SAVEGIF : les stickers. Le sujet du GIF est détouré sur l'iPhone, le sticker rejoint le tiroir iMessage
// de l'app et le clavier SaveGIF, et un paquet peut partir vers WhatsApp.
import SwiftUI
import UIKit

enum StickerError: Error, LocalizedError {
    case tooHeavy

    var errorDescription: String? {
        tr("This sticker is too heavy even at the smallest size. Try the still version.",
           "Ce sticker reste trop lourd, même au plus petit. Essaie la version fixe.")
    }
}

enum StickerMaker {
    /// Côté demandé par WhatsApp ; iMessage accepte plus petit.
    static let side = 512
    /// Poids maximal d'un sticker pour iMessage.
    static let maxBytes = 500_000

    /// Les images du sticker : le GIF dans un carré transparent, sujet détouré si demandé.
    static func render(video: URL, animated: Bool, cutout: Bool,
                       progress: (@Sendable (Double) -> Void)? = nil) async throws -> RenderedFrames {
        var spec = RenderSpec()
        spec.maxWidth = side
        spec.square = side
        spec.fps = 10
        spec.maxSeconds = animated ? 3 : 0.1
        if cutout { spec.filter = Cutout.apply }
        return try await FrameRenderer.render(url: video, spec: spec, progress: progress)
    }

    /// Enregistre le sticker : un fichier pour iMessage et le clavier (500 Ko au plus), et un WebP pour WhatsApp.
    static func save(_ frames: RenderedFrames, files: LibraryFiles = .shared) async throws -> URL {
        try await offMain {
            guard !frames.images.isEmpty else { throw RenderError.unreadable }
            let animated = frames.images.count > 1
            let url = files.newStickerURL(animated ? "gif" : "png")
            // Du plus beau au plus léger. Un sticker s'affiche petit : on préfère garder le mouvement
            // (une image sur deux au pire) plutôt que les pixels. (côté en pixels, une image sur combien)
            let ladder = [(408, 1), (320, 1), (300, 1), (300, 2), (240, 1), (240, 2), (200, 1), (200, 2), (160, 2), (160, 4)]
            let half = frames.thinned(), quarter = half.thinned()
            var fits = false
            for (side, step) in ladder where !fits {
                let candidate = (step == 1 ? frames : step == 2 ? half : quarter).scaled(toSquare: side)
                if animated { try Encode.gif(candidate, to: url) } else { try Encode.png(candidate.images[0], to: url) }
                fits = files.size(url) <= maxBytes
            }
            guard fits else {
                try? FileManager.default.removeItem(at: url)
                throw StickerError.tooHeavy
            }
            if let webp = try? WebP.sticker(frames, maxBytes: WhatsApp.maxBytes(animated: animated)) {
                try? webp.write(to: files.webpURL(forSticker: url))
            }
            return url
        }
    }

    /// L'icône du paquet pour WhatsApp : 96 × 96, en PNG.
    static func tray(from sticker: URL) -> Data? {
        guard let image = UIImage(contentsOfFile: sticker.path) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = false
        let size = CGSize(width: 96, height: 96)
        return UIGraphicsImageRenderer(size: size, format: format).pngData { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

struct StickerView: View {
    let id: String
    @State private var animated = true
    @State private var cutout = true
    @State private var frames: RenderedFrames?
    @State private var token = 0
    @State private var note = ""
    @State private var progress = 0.0
    @State private var rendering: Task<Void, Never>?
    @State private var job = Job()
    @State private var share: ShareItem?
    private var library = Library.shared
    private let files = LibraryFiles.shared

    init(id: String) {
        self.id = id
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 12) {
                ZStack {
                    Checkerboard()
                    if let frames {
                        AnimatedFramesView(frames: frames.images, delay: frames.delay, token: token)
                            .accessibilityLabel(tr("Sticker preview", "Aperçu du sticker"))
                    } else {
                        VStack(spacing: 8) {
                            ProgressView().tint(Theme.forest)
                            Text((cutout ? tr("Cutting out… ", "Détourage… ") : tr("Getting ready… ", "Préparation… ")) + "\(Int(progress * 100)) %")
                                .font(.system(size: 13, weight: .semibold))
                                .monospacedDigit()
                                .foregroundStyle(Theme.forest)
                        }
                        .padding(14)
                        .background(Color.white.opacity(0.9), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                }
                .aspectRatio(1, contentMode: .fit)
                .frame(maxHeight: 300)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                HStack(spacing: 8) {
                    Chip(title: tr("Cut out the subject", "Détourer le sujet"), icon: "wand.and.stars", selected: cutout) { cutout.toggle() }
                    Chip(title: tr("Animated", "Animé"), icon: "play.fill", selected: animated) { animated.toggle() }
                }
                if !note.isEmpty {
                    Text(note)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.gray)
                        .multilineTextAlignment(.center)
                }
                Button {
                    Task { await add() }
                } label: {
                    Label(tr("Add to my stickers", "Ajouter à mes stickers"), systemImage: "plus")
                }
                .buttonStyle(PillButtonStyle())
                .disabled(job.busy || frames == nil)
                if !job.status.isEmpty {
                    Text(job.status)
                        .font(.system(size: 13, weight: job.isError ? .semibold : .regular))
                        .foregroundStyle(job.isError ? Theme.red : Theme.gray)
                        .multilineTextAlignment(.center)
                }
                mine
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 16)
        }
        .background(Color.white)
        .navigationTitle("Sticker")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $share) { ActivityView(url: $0.url) }
        .onChange(of: animated) { _, _ in render() }
        .onChange(of: cutout) { _, _ in render() }
        .task { render() }
        .onDisappear { rendering?.cancel() }
    }

    /// Les stickers déjà créés, et où les retrouver.
    @ViewBuilder private var mine: some View {
        if !library.stickers.isEmpty {
            VStack(spacing: 10) {
                HStack {
                    Text(tr("My stickers", "Mes stickers") + " (\(library.stickers.count))")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(Theme.forest)
                    Spacer()
                    Button {
                        sendToWhatsApp()
                    } label: {
                        Label("WhatsApp", systemImage: "paperplane.fill")
                    }
                    .buttonStyle(PillButtonStyle(kind: .lime, compact: true))
                }
                StickerGrid(stickers: library.stickers, share: $share)
                Text(tr("In Messages: open the app drawer and pick SaveGIF. In any app: SaveGIF keyboard › Stickers.",
                        "Dans Messages : ouvre le tiroir d'apps et choisis SaveGIF. Dans toute app : clavier SaveGIF › Stickers."))
                    .font(.system(size: 12))
                    .foregroundStyle(Theme.pale)
                    .multilineTextAlignment(.center)
            }
            .padding(.top, 10)
        }
    }

    private func render() {
        rendering?.cancel()
        frames = nil
        progress = 0
        let animated = animated, wantsCutout = cutout
        let report: @Sendable (Double) -> Void = { value in
            Task { @MainActor in progress = value }
        }
        rendering = Task {
            var made = try? await StickerMaker.render(video: files.mediaURL(id), animated: animated, cutout: wantsCutout, progress: report)
            guard !Task.isCancelled else { return }
            if wantsCutout, let result = made, result.filterFailures >= result.images.count {
                // Aucun sujet trouvé (ou détourage indisponible) : on montre l'image entière.
                note = tr("No subject could be cut out here: the whole image is kept.",
                          "Aucun sujet à détourer ici : l'image entière est gardée.")
                made = try? await StickerMaker.render(video: files.mediaURL(id), animated: animated, cutout: false)
                guard !Task.isCancelled else { return }
            } else {
                note = ""
            }
            frames = made
            token += 1
        }
    }

    private func add() async {
        guard let frames, ProStore.shared.allow(.sticker) else { return }
        await job.run(tr("Making the sticker…", "Création du sticker…")) { _ in
            let url = try await StickerMaker.save(frames)
            library.reload()
            return tr("Sticker added · ", "Sticker ajouté · ") + sizeText(files.size(url)) + ProStore.shared.used()
        }
    }

    private func sendToWhatsApp() {
        let ready = library.stickers.filter { files.exists(files.webpURL(forSticker: $0)) }
        let moving = ready.filter { $0.pathExtension == "gif" }
        let still = ready.filter { $0.pathExtension == "png" }
        let animatedPack = moving.count >= WhatsApp.minimum
        let chosen = animatedPack ? moving : still
        job.isError = true
        guard chosen.count >= WhatsApp.minimum else {
            job.status = tr("WhatsApp needs at least 3 stickers of the same kind. You have \(moving.count) animated and \(still.count) still.",
                            "WhatsApp demande au moins 3 stickers du même type. Tu en as \(moving.count) animés et \(still.count) fixes.")
            return
        }
        guard WhatsApp.installed else {
            job.status = tr("WhatsApp is not installed on this iPhone.", "WhatsApp n'est pas installé sur cet iPhone.")
            return
        }
        let data = chosen.compactMap { try? Data(contentsOf: files.webpURL(forSticker: $0)) }
        guard let tray = StickerMaker.tray(from: chosen[0]), WhatsApp.send(stickers: data, tray: tray, animated: animatedPack) else {
            job.status = tr("The pack could not be prepared.", "Le paquet n'a pas pu être préparé.")
            return
        }
        job.isError = false
        job.status = ""
    }
}

/// La grille des stickers créés. Appui long : partager ou supprimer.
struct StickerGrid: View {
    var stickers: [URL]
    @Binding var share: ShareItem?

    var body: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(stickers, id: \.self) { url in
                ZStack {
                    Checkerboard(cell: 7)
                    StickerThumb(url: url).padding(4)
                }
                .aspectRatio(1, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    if url.pathExtension == "gif" {
                        Image(systemName: "play.fill")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(Theme.forest)
                            .padding(4)
                            .background(Theme.lime, in: Circle())
                            .padding(4)
                    }
                }
                .contextMenu {
                    Button {
                        share = ShareItem(url: url)
                    } label: {
                        Label(tr("Share", "Partager"), systemImage: "square.and.arrow.up")
                    }
                    Button(role: .destructive) {
                        Library.shared.deleteSticker(url)
                    } label: {
                        Label(tr("Delete", "Supprimer"), systemImage: "trash")
                    }
                }
                .accessibilityLabel(url.pathExtension == "gif" ? tr("Animated sticker", "Sticker animé") : tr("Still sticker", "Sticker fixe"))
            }
        }
    }
}
