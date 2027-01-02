import SwiftUI
import UIKit

// Les images jointes aux éléments (billets, plans, documents scannés) : des fichiers JPEG dans Documents/images.

enum ImageStore {
    private static let cache = NSCache<NSString, UIImage>()

    static func url(_ name: String) -> URL { Store.imagesDir.appendingPathComponent(name) }

    private static func prepare() {
        try? FileManager.default.createDirectory(at: Store.imagesDir, withIntermediateDirectories: true)
    }

    /// Enregistre une image (réduite à 1800 points de côté au plus) et rend le nom de son fichier.
    static func save(_ image: UIImage) -> String? {
        prepare()
        let longest = max(image.size.width, image.size.height)
        var output = image
        if longest > 1800 {
            let ratio = 1800 / longest
            let size = CGSize(width: image.size.width * ratio, height: image.size.height * ratio)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            output = UIGraphicsImageRenderer(size: size, format: format).image { _ in
                image.draw(in: CGRect(origin: .zero, size: size))
            }
        }
        guard let data = output.jpegData(compressionQuality: 0.82) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try data.write(to: url(name), options: [.atomic])
            return name
        } catch {
            return nil
        }
    }

    static func save(_ data: Data) -> String? {
        guard let image = UIImage(data: data) else { return nil }
        return save(image)
    }

    /// Un second fichier de la même image, pour un élément dupliqué.
    static func copy(_ name: String) -> String? {
        guard !name.hasPrefix("sample-") else { return name }
        let fresh = UUID().uuidString + ".jpg"
        do {
            try FileManager.default.copyItem(at: url(name), to: url(fresh))
            return fresh
        } catch {
            return nil
        }
    }

    /// Efface le fichier d'une image (jamais celles des exemples, qui sont dessinées).
    static func remove(_ name: String) {
        guard !name.hasPrefix("sample-") else { return }
        cache.removeObject(forKey: name as NSString)
        try? FileManager.default.removeItem(at: url(name))
    }

    static func image(_ name: String) -> UIImage? {
        if name.hasPrefix("sample-") { return sample(name) }
        return UIImage(contentsOfFile: url(name).path)
    }

    /// Une vignette, gardée en mémoire.
    static func thumb(_ name: String) -> UIImage? {
        if let hit = cache.object(forKey: name as NSString) { return hit }
        guard let full = image(name) else { return nil }
        let side: CGFloat = 220
        let ratio = side / max(1, min(full.size.width, full.size.height))
        let size = CGSize(width: full.size.width * ratio, height: full.size.height * ratio)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            full.draw(in: CGRect(origin: .zero, size: size))
        }
        cache.setObject(small, forKey: name as NSString)
        return small
    }

    // MARK: Les deux images des exemples, dessinées ici (un faux billet et un faux plan)

    private static var samples: [String: UIImage] = [:]

    private static func sample(_ name: String) -> UIImage? {
        if let hit = samples[name] { return hit }
        let image = name.contains("ticket") ? drawTicket() : drawPlan()
        samples[name] = image
        return image
    }

    private static func drawTicket() -> UIImage {
        let size = CGSize(width: 600, height: 800)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let g = context.cgContext
            UIColor.white.setFill()
            g.fill(CGRect(origin: .zero, size: size))
            UIColor(hex: 0x3AA6B9).setFill()
            g.fill(CGRect(x: 60, y: 40, width: 480, height: 8))
            let center = NSMutableParagraphStyle()
            center.alignment = .center
            func text(_ string: String, _ y: CGFloat, _ font: UIFont, _ color: UIColor) {
                (string as NSString).draw(in: CGRect(x: 30, y: y, width: 540, height: 60),
                                          withAttributes: [.font: font, .foregroundColor: color, .paragraphStyle: center])
            }
            text(L("Entrée à 9 h 30"), 78, .systemFont(ofSize: 34, weight: .bold), UIColor(hex: 0x1B2130))
            text(L("2 adultes · 2 enfants"), 128, .systemFont(ofSize: 26, weight: .medium), UIColor(hex: 0x62666F))
            // Un damier qui a l'air d'un code QR, sans en être un.
            let cells = 25, cell: CGFloat = 14
            let origin = CGPoint(x: (size.width - CGFloat(cells) * cell) / 2, y: 210)
            var seed: UInt64 = 0x9E3779B97F4A7C15
            func random() -> Bool {
                seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
                return seed % 100 < 48
            }
            UIColor.black.setFill()
            func finder(_ cx: Int, _ cy: Int) -> Bool { cx < 7 && cy < 7 }
            for y in 0..<cells {
                for x in 0..<cells {
                    let corner = finder(x, y) || finder(cells - 1 - x, y) || finder(x, cells - 1 - y)
                    var on = random()
                    if corner {
                        let fx = x < 7 ? x : cells - 1 - x, fy = y < 7 ? y : cells - 1 - y
                        let ring = max(abs(fx - 3), abs(fy - 3))
                        on = ring != 2 && ring <= 3
                    }
                    if on { g.fill(CGRect(x: origin.x + CGFloat(x) * cell, y: origin.y + CGFloat(y) * cell, width: cell, height: cell)) }
                }
            }
            text(L("Présentez cet écran à l’entrée"), 600, .systemFont(ofSize: 22, weight: .regular), UIColor(hex: 0x62666F))
            text(L("Réservation DEMO-0001"), 650, .systemFont(ofSize: 22, weight: .semibold), UIColor(hex: 0x1B2130))
        }
    }

    private static func drawPlan() -> UIImage {
        let size = CGSize(width: 800, height: 600)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let g = context.cgContext
            UIColor(hex: 0xEAF3EE).setFill()
            g.fill(CGRect(origin: .zero, size: size))
            UIColor(hex: 0xBFDDF2).setFill()
            g.fillEllipse(in: CGRect(x: -80, y: 330, width: 620, height: 420))
            UIColor.white.setStroke()
            g.setLineWidth(26)
            g.setLineCap(.round)
            for line in [[CGPoint(x: 40, y: 120), CGPoint(x: 760, y: 220)], [CGPoint(x: 520, y: 20), CGPoint(x: 600, y: 580)],
                         [CGPoint(x: 100, y: 300), CGPoint(x: 560, y: 290)]] {
                g.move(to: line[0]); g.addLine(to: line[1]); g.strokePath()
            }
            UIColor(hex: 0x3661E3).setFill()
            g.fillEllipse(in: CGRect(x: 568, y: 268, width: 44, height: 44))
            UIColor.white.setFill()
            g.fillEllipse(in: CGRect(x: 582, y: 282, width: 16, height: 16))
            (L("Aquarium") as NSString).draw(at: CGPoint(x: 624, y: 272),
                                               withAttributes: [.font: UIFont.systemFont(ofSize: 26, weight: .bold),
                                                                .foregroundColor: UIColor(hex: 0x1B2130)])
            (L("Gare") as NSString).draw(at: CGPoint(x: 70, y: 70),
                                           withAttributes: [.font: UIFont.systemFont(ofSize: 24, weight: .semibold),
                                                            .foregroundColor: UIColor(hex: 0x62666F)])
        }
    }
}

/// La vignette d'une image, avec le nombre d'images s'il y en a plusieurs.
struct Thumb: View {
    let name: String
    var count = 1
    var side: CGFloat = 56

    var body: some View {
        Group {
            if let image = ImageStore.thumb(name) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                Theme.seg.overlay(Image(systemName: "photo").foregroundStyle(Theme.ink3))
            }
        }
        .frame(width: side, height: side)
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
        .overlay(alignment: .topTrailing) {
            if count > 1 {
                Text(String(count))
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(minWidth: 17, minHeight: 17)
                    .background(Circle().fill(Color.black.opacity(0.55)))
                    .padding(3)
            }
        }
    }
}
