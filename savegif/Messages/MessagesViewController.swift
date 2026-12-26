// SAVEGIF : le tiroir de stickers dans Messages. Il montre les stickers créés dans l'app.
import Messages
import UIKit

final class MessagesViewController: MSMessagesAppViewController, MSStickerBrowserViewDataSource {
    private var stickers: [MSSticker] = []
    private let browser = MSStickerBrowserViewController(stickerSize: .regular)
    private let empty = UILabel()

    override func viewDidLoad() {
        super.viewDidLoad()
        addChild(browser)
        browser.view.frame = view.bounds
        browser.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(browser.view)
        browser.didMove(toParent: self)
        browser.stickerBrowserView.dataSource = self

        empty.text = tr("No stickers yet. Open SaveGIF, pick a GIF and tap Sticker.",
                        "Pas encore de sticker. Ouvre SaveGIF, choisis un GIF et touche Sticker.")
        empty.font = .systemFont(ofSize: 15, weight: .semibold)
        empty.textColor = .secondaryLabel
        empty.numberOfLines = 0
        empty.textAlignment = .center
        empty.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(empty)
        NSLayoutConstraint.activate([
            empty.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            empty.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 28),
            empty.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -28),
        ])
        reload()
    }

    override func willBecomeActive(with conversation: MSConversation) {
        super.willBecomeActive(with: conversation)
        reload()
    }

    private func reload() {
        stickers = LibraryFiles.shared.stickerFiles().compactMap {
            try? MSSticker(contentsOfFileURL: $0, localizedDescription: "Sticker")
        }
        browser.stickerBrowserView.reloadData()
        empty.isHidden = !stickers.isEmpty
    }

    func numberOfStickers(in stickerBrowserView: MSStickerBrowserView) -> Int {
        stickers.count
    }

    func stickerBrowserView(_ stickerBrowserView: MSStickerBrowserView, stickerAt index: Int) -> MSSticker {
        stickers[index]
    }
}
