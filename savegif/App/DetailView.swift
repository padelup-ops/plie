// SAVEGIF : la fiche d'un GIF. L'aperçu en boucle, le format et la taille cible, l'enregistrement,
// et les portes vers l'éditeur, les stickers, la Live Photo et le partage.
import Observation
import SwiftUI
import UIKit

/// Un travail long en cours (export, enregistrement) : son avancement et son message.
@MainActor @Observable
final class Job {
    var busy = false
    var progress = 0.0
    var status = ""
    var isError = false

    /// Lance le travail ; le texte qu'il renvoie devient le message affiché.
    func run(_ start: String, _ work: @escaping @MainActor (@escaping @Sendable (Double) -> Void) async throws -> String) async {
        guard !busy else { return }
        busy = true
        progress = 0
        status = start
        isError = false
        do {
            status = try await work { value in
                Task { @MainActor in self.progress = value }
            }
        } catch is CancellationError {
            status = ""
        } catch {
            status = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            isError = true
        }
        busy = false
    }
}

/// Le format et la taille choisis la dernière fois.
enum ExportPrefs {
    static func load() -> ExportOptions {
        guard let data = UserDefaults.standard.data(forKey: "export"),
              let options = try? JSONDecoder().decode(ExportOptions.self, from: data) else { return ExportOptions() }
        return options
    }

    static func save(_ options: ExportOptions) {
        if let data = try? JSONEncoder().encode(options) { UserDefaults.standard.set(data, forKey: "export") }
    }
}

struct ShareItem: Identifiable {
    var url: URL
    var id: String { url.path }
}

/// La feuille de partage du système.
struct ActivityView: UIViewControllerRepresentable {
    var url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

func savedText(_ result: ExportResult) -> String {
    var text = tr("Saved to Photos · ", "Enregistré dans Photos · ") + sizeText(result.bytes)
    if result.overBudget { text += tr(" (still above the target)", " (encore au-dessus de la cible)") }
    return text
}

struct DetailView: View {
    let ids: [String]
    @State private var index: Int
    @State private var options = ExportPrefs.load()
    @State private var job = Job()
    @State private var share: ShareItem?
    @State private var confirmDelete = false
    @State private var namingCollection = false
    @State private var collectionName = ""
    @Environment(\.dismiss) private var dismiss
    private var library = Library.shared
    private let files = LibraryFiles.shared

    init(ids: [String], index: Int) {
        self.ids = ids
        _index = State(initialValue: index)
    }

    /// Les GIFs de la liste qui existent encore.
    private var live: [String] { ids.filter { library.item($0) != nil } }
    private var current: LibraryItem? {
        let list = live
        guard !list.isEmpty else { return nil }
        return library.item(list[min(max(index, 0), list.count - 1)])
    }

    var body: some View {
        VStack(spacing: 10) {
            pager
            if let item = current {
                info(item)
                controls(item)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 10)
        .background(Color.white)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar { toolbar }
        .sheet(item: $share) { ActivityView(url: $0.url) }
        .onChange(of: options) { _, new in ExportPrefs.save(new) }
        .confirmationDialog(tr("Delete this GIF from your library?", "Supprimer ce GIF de ta bibliothèque ?"),
                            isPresented: $confirmDelete, titleVisibility: .visible) {
            Button(tr("Delete", "Supprimer"), role: .destructive) { deleteCurrent() }
            Button(tr("Cancel", "Annuler"), role: .cancel) {}
        }
        .alert(tr("New collection", "Nouvelle collection"), isPresented: $namingCollection) {
            TextField(tr("Name", "Nom"), text: $collectionName)
            Button(tr("Add", "Ajouter")) {
                let name = collectionName.trimmingCharacters(in: .whitespacesAndNewlines)
                if !name.isEmpty, let item = current {
                    library.addCollection(name)
                    library.toggle(collection: name, on: item.id)
                }
                collectionName = ""
            }
            Button(tr("Cancel", "Annuler"), role: .cancel) { collectionName = "" }
        }
    }

    private var pager: some View {
        let list = live
        return TabView(selection: $index) {
            ForEach(list.indices, id: \.self) { i in
                Group {
                    if files.exists(files.mediaURL(list[i])) {
                        LoopingVideoView(url: files.mediaURL(list[i]), playing: i == index)
                    } else {
                        VStack(spacing: 10) {
                            ProgressView().tint(.white)
                            Text(tr("Downloading from X…", "Téléchargement depuis X…"))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.black)
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(6)
                .background(Theme.mist, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(.horizontal, 2)
                .tag(i)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: list.count > 1 ? .automatic : .never))
        .frame(maxHeight: .infinity)
    }

    private func info(_ item: LibraryItem) -> some View {
        VStack(spacing: 6) {
            Text(infoText(item))
                .font(.system(size: 13))
                .foregroundStyle(Theme.gray)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if !item.tags.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(item.tags.prefix(6), id: \.self) { tag in
                            Text(Search.display(tag))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(Theme.gray)
                                .padding(.horizontal, 10)
                                .frame(height: 26)
                                .background(Theme.mist, in: Capsule())
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
                .accessibilityLabel(tr("Found in this GIF", "Trouvé dans ce GIF"))
            }
        }
    }

    private func infoText(_ item: LibraryItem) -> String {
        var text = "\(item.width)×\(item.height) · " + String(format: "%.1f s", item.duration) + " · @\(item.author)"
        if item.duration > FramePlan.maxSeconds, options.format == .gif {
            text += tr(" · GIF uses first 15s", " · le GIF garde 15 s")
        }
        return text
    }

    private func controls(_ item: LibraryItem) -> some View {
        let mp4 = options.format == .mp4
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                VStack(spacing: 5) {
                    FieldLabel(text: "Format")
                    PillToggle(options: [(value: ExportOptions.Format.gif, label: "GIF"), (value: ExportOptions.Format.mp4, label: "MP4")],
                               selection: $options.format)
                }
                VStack(spacing: 5) {
                    FieldLabel(text: tr("Quality", "Qualité"))
                    PillToggle(options: [(value: 480, label: tr("Mid 480", "Moyen 480")), (value: 720, label: tr("High 720", "Haut 720"))],
                               selection: $options.width)
                }
                .opacity(mp4 ? 0.35 : 1)
                .disabled(mp4)
            }
            VStack(spacing: 5) {
                FieldLabel(text: tr("Target size", "Taille cible") + (ProStore.shared.isPro ? "" : " · Pro"))
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(SizeTarget.all) { target in
                            Chip(title: target.label, selected: options.target == target.id) { options.target = target.id }
                        }
                    }
                }
            }
            .opacity(mp4 ? 0.35 : 1)
            .disabled(mp4)
            Button {
                Task { await save(item) }
            } label: {
                Label(tr("Save to Photos", "Enregistrer dans Photos"), systemImage: "square.and.arrow.down")
            }
            .buttonStyle(PillButtonStyle())
            .disabled(job.busy || !files.exists(files.mediaURL(item.id)))
            HStack(spacing: 8) {
                action("scissors", tr("Edit", "Éditer"), pro: true) { AppModel.shared.open(.editor(id: item.id)) }
                action("face.smiling", "Sticker", pro: true) { AppModel.shared.open(.sticker(id: item.id)) }
                action("livephoto", "Live Photo", pro: true) { Task { await livePhoto(item) } }
                action("square.and.arrow.up", tr("Share", "Partager")) { Task { await shareFile(item) } }
            }
            if job.busy {
                ProgressView(value: job.progress).tint(Theme.forest)
            }
            if !job.status.isEmpty {
                Text(job.status)
                    .font(.system(size: 13, weight: job.isError ? .semibold : .regular))
                    .foregroundStyle(job.isError ? Theme.red : Theme.gray)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func action(_ icon: String, _ title: String, pro: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button(action: run) {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 18, weight: .semibold)).frame(height: 22)
                Text(title)
                    .font(.system(size: 12, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 58)
            .foregroundStyle(Theme.forest)
            .background(Theme.mist, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(alignment: .topTrailing) {
                if pro && !ProStore.shared.isPro { ProBadge().padding(5) }
            }
        }
        .buttonStyle(.plain)
        .disabled(job.busy)
    }

    /// Passer sous une taille cible est un outil Pro (seulement pour un GIF : le MP4 n'a pas de cible).
    private var usesTarget: Bool { options.format == .gif && options.target != "none" }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if let item = current {
                Button {
                    library.toggleFavorite(item.id)
                } label: {
                    Image(systemName: item.favorite ? "heart.fill" : "heart")
                }
                .accessibilityLabel(item.favorite ? tr("Remove from favorites", "Retirer des favoris") : tr("Add to favorites", "Ajouter aux favoris"))
                Menu {
                    Section(tr("Collections", "Collections")) {
                        ForEach(library.collections, id: \.self) { name in
                            Button {
                                library.toggle(collection: name, on: item.id)
                            } label: {
                                Label(name, systemImage: item.collections.contains(name) ? "checkmark" : "folder")
                            }
                        }
                        Button {
                            namingCollection = true
                        } label: {
                            Label(tr("New collection…", "Nouvelle collection…"), systemImage: "plus")
                        }
                    }
                    if let url = URL(string: item.postURL), item.postURL.hasPrefix("http") {
                        Link(destination: url) {
                            Label(tr("Open the post on X", "Ouvrir le post sur X"), systemImage: "arrow.up.right.square")
                        }
                    }
                    Button(role: .destructive) {
                        confirmDelete = true
                    } label: {
                        Label(tr("Delete", "Supprimer"), systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel(tr("More", "Plus"))
            }
        }
    }

    // MARK: Actions

    private func save(_ item: LibraryItem) async {
        let options = options
        let pro = usesTarget
        if pro, !ProStore.shared.allow(.target) { return }
        let start = options.format == .gif ? tr("Making your GIF…", "Création du GIF…") : tr("Getting the video ready…", "Préparation de la vidéo…")
        await job.run(start) { progress in
            let result = try await Exporter.export(video: files.mediaURL(item.id), edit: EditSettings(), options: options,
                                                   name: Exporter.fileName(for: item), progress: progress)
            try await PhotoSaver.save(result.url, isVideo: options.format == .mp4)
            return savedText(result) + (pro ? ProStore.shared.used() : "")
        }
    }

    private func shareFile(_ item: LibraryItem) async {
        let options = options
        let pro = usesTarget
        if pro, !ProStore.shared.allow(.target) { return }
        await job.run(tr("Getting the file ready…", "Préparation du fichier…")) { progress in
            let result = try await Exporter.export(video: files.mediaURL(item.id), edit: EditSettings(), options: options,
                                                   name: Exporter.fileName(for: item), progress: progress)
            share = ShareItem(url: result.url)
            return sizeText(result.bytes) + (pro ? ProStore.shared.used() : "")
        }
    }

    private func livePhoto(_ item: LibraryItem) async {
        guard ProStore.shared.allow(.livePhoto) else { return }
        await job.run(tr("Making the Live Photo…", "Création de la Live Photo…")) { _ in
            let made = try await LivePhoto.make(video: files.mediaURL(item.id), edit: EditSettings(), name: Exporter.fileName(for: item))
            try await PhotoSaver.saveLivePhoto(photo: made.photo, video: made.movie)
            return tr("Live Photo saved. For a wallpaper: Photos › Share › Use as Wallpaper.",
                      "Live Photo enregistrée. Pour un fond d'écran : Photos › Partager › Utiliser en fond d'écran.")
                + ProStore.shared.used()
        }
    }

    private func deleteCurrent() {
        guard let item = current else { return }
        library.delete(item.id)
        if live.isEmpty { dismiss() } else { index = min(index, live.count - 1) }
    }
}
