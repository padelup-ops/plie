// SAVEGIF : envoie les stickers à WhatsApp, par le passage que WhatsApp prévoit pour les apps de stickers
// (le paquet est déposé dans le presse-papiers, puis WhatsApp est ouvert sur « whatsapp://stickerPack »).
// WhatsApp demande entre 3 et 30 stickers par paquet, tous animés ou tous fixes, en WebP 512 × 512.
import UIKit

enum WhatsApp {
    static let minimum = 3
    static let maximum = 30
    /// Poids maximal d'un sticker : 500 Ko animé, 100 Ko fixe.
    static func maxBytes(animated: Bool) -> Int { animated ? 500_000 : 100_000 }

    @MainActor static var installed: Bool {
        guard let url = URL(string: "whatsapp://") else { return false }
        return UIApplication.shared.canOpenURL(url)
    }

    /// Renvoie faux si le paquet n'a pas pu être préparé.
    @MainActor static func send(stickers: [Data], tray: Data, animated: Bool) -> Bool {
        guard stickers.count >= minimum, let url = URL(string: "whatsapp://stickerPack") else { return false }
        let kept = Array(stickers.prefix(maximum))
        var pack: [String: Any] = [
            "identifier": "savegif-\(animated ? "a" : "s")-\(kept.count)-\(kept.reduce(0) { $0 + $1.count })",
            "name": animated ? "SaveGIF" : "SaveGIF (fixes)",
            "publisher": "SaveGIF",
            "tray_image": tray.base64EncodedString(),
            "stickers": kept.map { ["image_data": $0.base64EncodedString(), "emojis": ["😀"]] as [String: Any] },
        ]
        if animated { pack["animated_sticker_pack"] = true }
        guard let data = try? JSONSerialization.data(withJSONObject: pack) else { return false }
        UIPasteboard.general.setItems([["net.whatsapp.third-party.sticker-pack": data]],
                                      options: [.localOnly: true, .expirationDate: Date(timeIntervalSinceNow: 60)])
        UIApplication.shared.open(url)
        return true
    }
}
