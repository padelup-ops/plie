// SAVEGIF : les raccourcis. Ils existent dès l'installation, sans rien configurer : dans l'app Raccourcis,
// dans Siri, dans Spotlight, et on peut les mettre sur le bouton Action ou sur « Toucher le dos ».
import AppIntents
import Photos
import UIKit
import UniformTypeIdentifiers

/// Une erreur dite avec les mots de l'app (Siri et Raccourcis l'affichent telle quelle).
struct IntentFailure: Error, CustomLocalizedStringResourceConvertible {
    var text: String
    var localizedStringResource: LocalizedStringResource { "\(text)" }
}

/// Les raccourcis d'automatisation font partie de SaveGIF Pro. L'achat a pu se faire sur un autre appareil
/// ou avant une réinstallation : on revérifie auprès de l'App Store avant de refuser.
@MainActor
func requirePro() async throws {
    if ProStore.shared.isPro { return }
    await ProStore.shared.refresh()
    guard ProStore.shared.isPro else { throw IntentFailure(text: ProAccess.lockedText) }
}

/// « Enregistrer le GIF copié » : on copie le lien d'un post sur X, on lance le raccourci, le GIF s'ouvre.
struct SaveCopiedGIFIntent: AppIntent {
    static var title: LocalizedStringResource = "Save the copied GIF"
    static var description = IntentDescription("Opens SaveGIF and saves the GIF of the X post link you just copied.")
    static var openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppModel.shared.pasteFromClipboard()
        return .result()
    }
}

/// « Enregistrer un GIF de X » : sans ouvrir l'app. Rend le fichier GIF, pour l'enchaîner dans un raccourci
/// (l'envoyer par message, le poster ailleurs…).
struct SaveGIFIntent: AppIntent {
    static var title: LocalizedStringResource = "Save a GIF from X"
    static var description = IntentDescription("Finds the GIF of an X post, adds it to your SaveGIF library and returns the GIF file.")
    static var openAppWhenRun = false

    @Parameter(title: "X post link")
    var link: String

    @Parameter(title: "Save to Photos", default: true)
    var saveToPhotos: Bool

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> & ProvidesDialog {
        try await requirePro()
        do {
            let post = try await XResolver.resolve(link)
            let items = try await Library.shared.add(post)
            guard let item = items.first else { throw XError.noMedia }
            var options = ExportPrefs.load()
            options.format = .gif
            let files = LibraryFiles.shared
            let result = try await Exporter.export(video: files.mediaURL(item.id), edit: EditSettings(), options: options,
                                                   name: Exporter.fileName(for: item))
            var text = tr("GIF added to your library.", "GIF ajouté à ta bibliothèque.")
            if saveToPhotos {
                // Sans l'app à l'écran, iOS ne peut pas demander l'accès à Photos : il faut l'avoir déjà donné.
                if PHPhotoLibrary.authorizationStatus(for: .addOnly) == .authorized {
                    try await PhotoSaver.save(result.url, isVideo: false)
                    text = tr("GIF saved to Photos and to your library.", "GIF enregistré dans Photos et dans ta bibliothèque.")
                } else {
                    text += " " + tr("To also save to Photos, save one GIF from the app first.",
                                     "Pour l'enregistrer aussi dans Photos, enregistre d'abord un GIF depuis l'app.")
                }
            }
            let file = IntentFile(fileURL: result.url, filename: result.url.lastPathComponent, type: .gif)
            return .result(value: file, dialog: IntentDialog(stringLiteral: text))
        } catch {
            throw IntentFailure(text: (error as? LocalizedError)?.errorDescription ?? error.localizedDescription)
        }
    }
}

/// « Mon dernier GIF » : rend le dernier GIF enregistré, pour l'enchaîner dans un raccourci.
struct LatestGIFIntent: AppIntent {
    static var title: LocalizedStringResource = "Get my latest GIF"
    static var description = IntentDescription("Returns the last GIF you saved in SaveGIF.")
    static var openAppWhenRun = false

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<IntentFile> & ProvidesDialog {
        try await requirePro()
        let files = LibraryFiles.shared
        guard let item = files.loadItems().first else {
            throw IntentFailure(text: tr("Your library is empty. Save a GIF first.", "Ta bibliothèque est vide. Enregistre d'abord un GIF."))
        }
        await Importer.ensureKeyboardGIF(item, files: files)
        let url = files.gifURL(item.id)
        guard files.exists(url) else {
            throw IntentFailure(text: tr("This GIF is not ready yet. Open SaveGIF once.", "Ce GIF n'est pas encore prêt. Ouvre SaveGIF une fois."))
        }
        let file = IntentFile(fileURL: url, filename: Exporter.fileName(for: item) + ".gif", type: .gif)
        return .result(value: file, dialog: IntentDialog(stringLiteral: tr("Your latest GIF, from @\(item.author).", "Ton dernier GIF, de @\(item.author).")))
    }
}

struct SaveGIFShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: SaveCopiedGIFIntent(),
                    phrases: ["Save a GIF with \(.applicationName)", "Save the copied GIF with \(.applicationName)"],
                    shortTitle: "Save the copied GIF",
                    systemImageName: "doc.on.clipboard")
        AppShortcut(intent: SaveGIFIntent(),
                    phrases: ["Save a GIF from a link with \(.applicationName)"],
                    shortTitle: "Save a GIF from X",
                    systemImageName: "link")
        AppShortcut(intent: LatestGIFIntent(),
                    phrases: ["Get my latest GIF from \(.applicationName)"],
                    shortTitle: "Get my latest GIF",
                    systemImageName: "clock.arrow.circlepath")
    }

    static var shortcutTileColor: ShortcutTileColor = .lime
}
