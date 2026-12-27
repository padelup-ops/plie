// SAVEGIF : l'extension de partage. Dans X : Partager › SaveGIF. Le GIF du post rejoint la bibliothèque
// et le clavier, sans copier-coller et sans quitter X.
import SwiftUI
import UIKit
import UniformTypeIdentifiers

final class ShareViewController: UIViewController {
    private let model = ShareFlowModel()

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        let host = UIHostingController(rootView: ShareFlowView(model: model, onClose: { [weak self] in self?.close() }))
        host.view.backgroundColor = .clear
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        addChild(host)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        Task { @MainActor in
            let text = await sharedText()
            await model.run(text: text)
        }
    }

    private func close() {
        extensionContext?.completeRequest(returningItems: nil)
    }

    /// Ce que l'app d'origine partage : un lien, ou un texte qui contient le lien.
    private func sharedText() async -> String {
        var found: [String] = []
        for item in (extensionContext?.inputItems as? [NSExtensionItem]) ?? [] {
            for provider in item.attachments ?? [] {
                if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    if let url = (try? await provider.loadItem(forTypeIdentifier: UTType.url.identifier)) as? URL {
                        found.append(url.absoluteString)
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    if let text = (try? await provider.loadItem(forTypeIdentifier: UTType.plainText.identifier)) as? String {
                        found.append(text)
                    }
                }
            }
            if let text = item.attributedContentText?.string, !text.isEmpty { found.append(text) }
        }
        return found.first { XLink.looksValid(XLink.clean($0)) } ?? found.joined(separator: " ")
    }
}
