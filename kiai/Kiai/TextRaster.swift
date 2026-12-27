import CoreGraphics
import CoreText
import Foundation
import Metal

// Les textes dessinés dans l'image : onomatopées, sceaux, nom de la technique. Chacun est tracé une fois avec
// Core Text, gardé comme texture, puis posé (tourné, agrandi) par le rendu.

/// La police des titres et des onomatopées. Elle couvre les kana et les kanji ; ce qui lui manquerait vient du système.
enum KiaiFont {
    static let name = "DelaGothicOne-Regular"
    static func ct(_ size: Double) -> CTFont { CTFontCreateWithName(name as CFString, CGFloat(size), nil) }
}

final class TextRaster {
    private unowned let renderer: Renderer
    private var cache: [String: TextImage] = [:]
    private var order: [String] = []

    init(renderer: Renderer) { self.renderer = renderer }

    /// Le texte tracé à `size` pixels : rempli de `fill`, cerné d'encre sur `outline` pixels (0 : pas de cerne).
    /// L'image fait la largeur du texte et la hauteur de la ligne, plus `pad` de chaque côté : son centre est donc
    /// le milieu du texte, là où on veut le poser.
    func image(_ s: String, size: Double, fill: RGB, outline: Double) -> TextImage? {
        let key = "\(s)|\(Int(size.rounded()))|\(fill.x),\(fill.y),\(fill.z)|\(Int((outline * 4).rounded()))"
        if let hit = cache[key] { return hit }
        guard size >= 4, !s.isEmpty else { return nil }

        let font = KiaiFont.ct(size)
        let attributed = NSAttributedString(string: s, attributes: [NSAttributedString.Key(kCTFontAttributeName as String): font])
        let line = CTLineCreateWithAttributedString(attributed)
        var ascent: CGFloat = 0, descent: CGFloat = 0, leading: CGFloat = 0
        let advance = CGFloat(CTLineGetTypographicBounds(line, &ascent, &descent, &leading))

        // Le contour de chaque signe, dans la police qui le dessine vraiment (celle de secours comprise).
        let path = CGMutablePath()
        for run in (CTLineGetGlyphRuns(line) as NSArray) {
            let run = run as! CTRun
            let count = CTRunGetGlyphCount(run)
            guard count > 0 else { continue }
            let attrs = CTRunGetAttributes(run) as NSDictionary
            let runFont = attrs[kCTFontAttributeName as String].map { $0 as! CTFont } ?? font
            var glyphs = [CGGlyph](repeating: 0, count: count)
            var places = [CGPoint](repeating: .zero, count: count)
            CTRunGetGlyphs(run, CFRange(location: 0, length: count), &glyphs)
            CTRunGetPositions(run, CFRange(location: 0, length: count), &places)
            for i in 0..<count {
                var move = CGAffineTransform(translationX: places[i].x, y: places[i].y)
                if let outline = CTFontCreatePathForGlyph(runFont, glyphs[i], &move) { path.addPath(outline) }
            }
        }

        let pad = (outline / 2 + size * 0.14 + 2).rounded(.up)
        let w = Int((Double(advance) + 2 * pad).rounded(.up)), h = Int((Double(ascent + descent) + 2 * pad).rounded(.up))
        guard w > 0, h > 0, w <= 4096, h <= 4096,
              let space = CGColorSpace(name: CGColorSpace.sRGB),
              let g = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
              let bytes = g.data else { return nil }
        g.clear(CGRect(x: 0, y: 0, width: w, height: h))
        // Les contours ont leur ligne de base en y = 0, y vers le haut : c'est le repère d'origine d'un bitmap.
        g.translateBy(x: CGFloat(pad), y: CGFloat(pad) + descent)
        if outline > 0 {
            g.setLineJoin(.round)
            g.setLineWidth(CGFloat(outline))
            g.setStrokeColor(CGColor(srgbRed: 10 / 255, green: 11 / 255, blue: 16 / 255, alpha: 1))
            g.addPath(path)
            g.strokePath()
        }
        g.setFillColor(CGColor(srgbRed: CGFloat(fill.x), green: CGFloat(fill.y), blue: CGFloat(fill.z), alpha: 1))
        g.addPath(path)
        g.fillPath()

        guard let texture = renderer.texture(bgra: bytes, width: w, height: h, bytesPerRow: g.bytesPerRow) else { return nil }
        let made = TextImage(texture: texture, w: Double(w), h: Double(h), pad: pad)
        cache[key] = made
        order.append(key)
        if order.count > 48 { cache.removeValue(forKey: order.removeFirst()) }
        return made
    }
}

extension Renderer: Stage {
    func text(_ s: String, size: Double, fill: RGB, outline: Double) -> TextImage? {
        texts.image(s, size: size, fill: fill, outline: outline)
    }
}
