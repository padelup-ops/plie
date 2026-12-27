// SAVEGIF : les vues communes à l'app et aux extensions.
// La vidéo en boucle, l'aperçu image par image, le panneau du clavier et la fiche de partage.
import AVFoundation
import SwiftUI
import UIKit

// MARK: - Vidéo en boucle

final class PlayerView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }

    private(set) var url: URL?
    private var player: AVQueuePlayer?
    private var looper: AVPlayerLooper?

    func load(_ url: URL) {
        stop()
        self.url = url
        let queue = AVQueuePlayer()
        queue.isMuted = true
        queue.preventsDisplaySleepDuringVideoPlayback = false
        looper = AVPlayerLooper(player: queue, templateItem: AVPlayerItem(url: url))
        if let layer = layer as? AVPlayerLayer {
            layer.player = queue
            layer.videoGravity = .resizeAspect
        }
        player = queue
    }

    func setPlaying(_ playing: Bool) {
        if playing { player?.play() } else { player?.pause() }
    }

    func stop() {
        player?.pause()
        looper?.disableLooping()
        looper = nil
        (layer as? AVPlayerLayer)?.player = nil
        player = nil
        url = nil
    }
}

/// La vidéo d'origine, muette, qui tourne en boucle comme un GIF.
struct LoopingVideoView: UIViewRepresentable {
    var url: URL
    var playing = true

    func makeUIView(context: Context) -> PlayerView {
        let view = PlayerView()
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ view: PlayerView, context: Context) {
        if view.url != url { view.load(url) }
        view.setPlaying(playing)
    }

    static func dismantleUIView(_ view: PlayerView, coordinator: ()) {
        view.stop()
    }
}

// MARK: - Aperçu image par image

final class FramesView: UIView {
    private let imageView = UIImageView()
    var token = -1

    override init(frame: CGRect) {
        super.init(frame: frame)
        imageView.contentMode = .scaleAspectFit
        imageView.clipsToBounds = true
        addSubview(imageView)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) n'est pas utilisé") }

    override func layoutSubviews() {
        super.layoutSubviews()
        imageView.frame = bounds
    }

    func show(_ frames: [CGImage], delay: Double) {
        imageView.stopAnimating()
        let images = frames.map { UIImage(cgImage: $0) }
        imageView.image = images.first
        guard images.count > 1 else { imageView.animationImages = nil; return }
        imageView.animationImages = images
        imageView.animationDuration = Double(images.count) * delay
        imageView.animationRepeatCount = 0
        imageView.startAnimating()
    }
}

/// Joue des images préparées par le moteur : c'est exactement ce qui sera exporté.
struct AnimatedFramesView: UIViewRepresentable {
    var frames: [CGImage]
    var delay: Double
    /// Change quand les images changent (évite de relancer l'animation à chaque rafraîchissement).
    var token: Int

    func makeUIView(context: Context) -> FramesView { FramesView() }

    func updateUIView(_ view: FramesView, context: Context) {
        guard view.token != token else { return }
        view.token = token
        view.show(frames, delay: delay)
    }
}

// MARK: - Panneau du clavier

/// Le clavier GIF : la bibliothèque de l'utilisateur, à portée de pouce dans n'importe quelle app.
/// Toucher un GIF le copie ; il reste à le coller dans le message.
struct KeyboardPanel: View {
    var items: [LibraryItem]
    var stickers: [URL]
    var fullAccess: Bool
    /// SaveGIF Pro débloqué (le clavier en fait partie).
    var pro: Bool
    var showsGlobe: Bool
    /// Copie le fichier dans le presse-papiers ; renvoie faux si ça n'a pas marché.
    var onCopy: (URL) -> Bool
    var onGlobe: () -> Void
    var onBackspace: () -> Void

    @State private var tab = "all"
    @State private var copied: String?
    @Environment(\.colorScheme) private var scheme

    private let files = LibraryFiles.shared

    private var collections: [String] {
        Array(Set(items.flatMap(\.collections))).sorted()
    }

    private var shown: [LibraryItem] {
        switch tab {
        case "all": return items
        case "fav": return items.filter(\.favorite)
        default: return items.filter { $0.collections.contains(tab) }
        }
    }

    var body: some View {
        VStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    tabChip("all", tr("Recent", "Récents"), "clock")
                    tabChip("fav", tr("Favorites", "Favoris"), "heart.fill")
                    tabChip("stickers", "Stickers", "face.smiling")
                    ForEach(collections, id: \.self) { tabChip($0, $0, nil) }
                }
                .padding(.horizontal, 10)
            }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            HStack(spacing: 10) {
                if showsGlobe { key("globe", tr("Next keyboard", "Clavier suivant"), action: onGlobe) }
                Text(hint)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(copied == nil ? Color.secondary : Color.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                key("delete.left", tr("Delete", "Effacer"), action: onBackspace)
            }
            .padding(.horizontal, 10)
        }
        .padding(.vertical, 8)
    }

    private var hint: String {
        if copied != nil { return tr("Copied. Tap the message field, then Paste.", "Copié. Touche le champ du message, puis Coller.") }
        if fullAccess && !pro { return "SaveGIF Pro" }
        return tr("Tap a GIF to copy it", "Touche un GIF pour le copier")
    }

    @ViewBuilder private var content: some View {
        if !fullAccess {
            notice("lock.open", tr("Turn on “Allow Full Access” for SaveGIF in Settings › Keyboards to copy your GIFs.",
                                   "Active « Autoriser l'accès complet » pour SaveGIF dans Réglages › Claviers pour copier tes GIFs."))
        } else if !pro {
            notice("lock", tr("The GIF keyboard is part of SaveGIF Pro. Open SaveGIF to unlock it.",
                              "Le clavier GIF fait partie de SaveGIF Pro. Ouvre SaveGIF pour le débloquer."))
        } else if tab == "stickers" {
            if stickers.isEmpty {
                notice("face.smiling", tr("No stickers yet. Make one in SaveGIF.", "Pas encore de sticker. Crée-en un dans SaveGIF."))
            } else {
                grid(stickers.map { KeyCell(id: $0.lastPathComponent, url: $0, sticker: true) })
            }
        } else if shown.isEmpty {
            notice("square.and.arrow.down", tr("Nothing here yet. Save a GIF in SaveGIF.", "Rien ici pour l'instant. Enregistre un GIF dans SaveGIF."))
        } else {
            grid(shown.map { KeyCell(id: $0.id, url: files.gifURL($0.id), sticker: false) })
        }
    }

    private struct KeyCell: Identifiable {
        var id: String
        var url: URL
        var sticker: Bool
    }

    private func grid(_ cells: [KeyCell]) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHGrid(rows: [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)], spacing: 6) {
                ForEach(cells) { cell in
                    Button {
                        if onCopy(cell.url) {
                            copied = cell.id
                        }
                    } label: {
                        Color.primary.opacity(0.08)
                            .aspectRatio(1, contentMode: .fit)
                            .overlay {
                                if cell.sticker {
                                    StickerThumb(url: cell.url).padding(4)
                                } else {
                                    ThumbView(id: cell.id)
                                }
                            }
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                        .overlay(alignment: .topTrailing) {
                            if copied == cell.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundStyle(Theme.forest, Theme.lime)
                                    .padding(4)
                            }
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(copied == cell.id ? Theme.lime : Color.clear, lineWidth: 3)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(cell.sticker ? "Sticker" : "GIF")
                }
            }
            .padding(.horizontal, 10)
        }
    }

    private func notice(_ icon: String, _ text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon).font(.system(size: 24, weight: .semibold))
            Text(text)
                .font(.system(size: 13, weight: .semibold))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(Color.secondary)
        .padding(.horizontal, 28)
    }

    private func tabChip(_ id: String, _ title: String, _ icon: String?) -> some View {
        Button {
            tab = id
        } label: {
            HStack(spacing: 4) {
                if let icon { Image(systemName: icon).font(.system(size: 11, weight: .bold)) }
                Text(title)
            }
            .font(.system(size: 13, weight: .bold))
            .padding(.horizontal, 12)
            .frame(height: 32)
            .foregroundStyle(tab == id ? Theme.forest : Color.primary.opacity(0.7))
            .background(tab == id ? Theme.lime : Color.primary.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func key(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 17, weight: .semibold))
                .frame(width: 46, height: 38)
                .foregroundStyle(Color.primary)
                .background(Color.primary.opacity(0.1), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

// MARK: - Fiche de partage

/// Ce que fait l'extension de partage quand on choisit SaveGIF dans le menu Partager de X.
@MainActor
final class ShareFlowModel: ObservableObject {
    enum Phase: Equatable {
        case working(String)
        case done
        case failed(String)
    }

    @Published var phase: Phase = .working(tr("Finding your GIF…", "Recherche du GIF…"))
    @Published var items: [LibraryItem] = []
    @Published var photoNote = ""
    @Published var saving = false

    func run(text: String) async {
        do {
            let post = try await XResolver.resolve(text)
            phase = .working(tr("Downloading…", "Téléchargement…"))
            let added = try await Importer.add(post)
            items = added
            phase = .working(tr("Getting it ready for the keyboard…", "Préparation pour le clavier…"))
            for item in added { await Importer.ensureKeyboardGIF(item) }
            phase = .done
        } catch {
            phase = .failed((error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }

    /// Enregistre aussi les GIFs dans Photos, sans quitter l'app d'où l'on partage.
    func saveToPhotos() async {
        guard !saving else { return }
        saving = true
        defer { saving = false }
        do {
            for item in items {
                let url = LibraryFiles.shared.gifURL(item.id)
                guard LibraryFiles.shared.exists(url) else { continue }
                try await PhotoSaver.save(url, isVideo: false)
            }
            photoNote = tr("Light GIF saved to Photos. For full quality, save it from the app.",
                           "GIF léger enregistré dans Photos. Pour la pleine qualité, enregistre-le depuis l'app.")
        } catch {
            photoNote = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

struct ShareFlowView: View {
    @ObservedObject var model: ShareFlowModel
    var onClose: () -> Void

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.35).ignoresSafeArea().onTapGesture(perform: onClose)
            VStack(spacing: 14) {
                HStack {
                    Logo(size: 20)
                    Spacer()
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.system(size: 13, weight: .bold))
                            .frame(width: 32, height: 32)
                            .foregroundStyle(Theme.gray)
                            .background(Theme.mist, in: Circle())
                    }
                    .accessibilityLabel(tr("Close", "Fermer"))
                }
                switch model.phase {
                case .working(let text):
                    ProgressView().tint(Theme.forest).padding(.top, 8)
                    Text(text).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.gray)
                        .padding(.bottom, 8)
                case .failed(let text):
                    Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 26)).foregroundStyle(Theme.red)
                    Text(text).font(.system(size: 15, weight: .semibold)).foregroundStyle(Theme.red)
                        .multilineTextAlignment(.center)
                    Button(tr("Close", "Fermer"), action: onClose).buttonStyle(PillButtonStyle(kind: .soft))
                case .done:
                    HStack(spacing: 8) {
                        ForEach(model.items.prefix(4)) { item in
                            ThumbView(id: item.id)
                                .frame(width: 76, height: 76)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                    Label(model.items.count > 1
                          ? tr("\(model.items.count) GIFs added to your library", "\(model.items.count) GIFs ajoutés à ta bibliothèque")
                          : tr("Added to your library", "Ajouté à ta bibliothèque"),
                          systemImage: "checkmark.circle.fill")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Theme.forest)
                    Text(model.photoNote.isEmpty
                         ? tr("It is ready in your SaveGIF keyboard.", "Il est prêt dans ton clavier SaveGIF.")
                         : model.photoNote)
                        .font(.system(size: 13))
                        .foregroundStyle(Theme.gray)
                        .multilineTextAlignment(.center)
                    HStack(spacing: 10) {
                        Button {
                            Task { await model.saveToPhotos() }
                        } label: {
                            Label(tr("Save to Photos", "Dans Photos"), systemImage: "photo.on.rectangle")
                        }
                        .buttonStyle(PillButtonStyle(kind: .soft))
                        .disabled(model.saving)
                        Button(tr("Done", "Terminé"), action: onClose).buttonStyle(PillButtonStyle(kind: .dark))
                    }
                }
            }
            .padding(18)
            .frame(maxWidth: 480)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
            .padding(.horizontal, 10)
            .padding(.bottom, 10)
        }
        .preferredColorScheme(.light)
    }
}
