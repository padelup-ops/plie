// SAVEGIF : le clavier GIF. Il montre la bibliothèque de l'utilisateur dans n'importe quelle app ;
// toucher un GIF le copie, il reste à le coller dans le message. Aucune lettre, aucun réseau.
import SwiftUI
import UIKit
import UniformTypeIdentifiers

final class KeyboardViewController: UIInputViewController {
    private var host: UIHostingController<KeyboardPanel>?
    private let files = LibraryFiles.shared

    override func viewDidLoad() {
        super.viewDidLoad()
        let height = view.heightAnchor.constraint(equalToConstant: 290)
        height.priority = UILayoutPriority(999)
        height.isActive = true
        show()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        // À chaque apparition : ce que l'app ou le partage ont ajouté depuis.
        show()
    }

    private func show() {
        let ready = files.loadItems().filter { files.exists(files.gifURL($0.id)) }
        let panel = KeyboardPanel(
            items: ready, stickers: files.stickerFiles(), fullAccess: hasFullAccess, pro: ProAccess.unlocked, showsGlobe: needsInputModeSwitchKey,
            onCopy: { [weak self] url in self?.copy(url) ?? false },
            onGlobe: { [weak self] in self?.advanceToNextInputMode() },
            onBackspace: { [weak self] in self?.textDocumentProxy.deleteBackward() })
        if let host {
            host.rootView = panel
            return
        }
        let made = UIHostingController(rootView: panel)
        made.view.backgroundColor = .clear
        made.view.translatesAutoresizingMaskIntoConstraints = false
        addChild(made)
        view.addSubview(made.view)
        NSLayoutConstraint.activate([
            made.view.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            made.view.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            made.view.topAnchor.constraint(equalTo: view.topAnchor),
            made.view.bottomAnchor.constraint(equalTo: view.bottomAnchor),
        ])
        made.didMove(toParent: self)
        host = made
    }

    /// Met le GIF (ou le sticker) dans le presse-papiers. Sans l'accès complet, iOS l'interdit au clavier.
    private func copy(_ url: URL) -> Bool {
        guard hasFullAccess, let data = try? Data(contentsOf: url) else { return false }
        let type = url.pathExtension.lowercased() == "png" ? UTType.png : UTType.gif
        UIPasteboard.general.setData(data, forPasteboardType: type.identifier)
        return true
    }
}
