#if canImport(CoreText)
import CoreGraphics
import CoreText
import Foundation
import QuittanceEngine

/// Une page A4 remplie de haut en bas. Sans contexte, elle mesure seulement : c'est ainsi qu'on vérifie que tout tient.
final class PageCanvas {
    static let size = CGSize(width: 595.28, height: 841.89)
    static let margin: CGFloat = 56
    static var contentWidth: CGFloat { size.width - 2 * margin }

    enum Weight: String { case regular = "HelveticaNeue", bold = "HelveticaNeue-Bold" }
    enum Alignment { case left, right }

    struct Style {
        var size: CGFloat
        var weight = Weight.regular
        /// 0 pour le noir, 1 pour le blanc.
        var gray: CGFloat = 0
        var alignment = Alignment.left

        static let title = Style(size: 25, weight: .bold)
        static let subtitle = Style(size: 12.5, gray: 0.3)
        static let label = Style(size: 9.5, gray: 0.35)
        static let name = Style(size: 11.5, weight: .bold)
        static let body = Style(size: 11)
        static let strong = Style(size: 11, weight: .bold)
        static let note = Style(size: 8.5, gray: 0.3)

        func aligned(_ alignment: Alignment) -> Style {
            var copy = self
            copy.alignment = alignment
            return copy
        }
    }

    /// La hauteur déjà occupée, depuis le haut de la page.
    var y: CGFloat = PageCanvas.margin
    let scale: CGFloat
    private let context: CGContext?

    init(scale: CGFloat, context: CGContext?) {
        self.scale = scale
        self.context = context
    }

    func space(_ height: CGFloat) { y += height * scale }

    /// Écrit un paragraphe et descend d'autant.
    func text(_ string: String, _ style: Style, x: CGFloat = PageCanvas.margin, width: CGFloat = PageCanvas.contentWidth) {
        y += write(string, style, x: x, top: y, width: width)
    }

    /// Écrit sans descendre, et rend la hauteur occupée.
    @discardableResult
    func write(_ string: String, _ style: Style, x: CGFloat, top: CGFloat, width: CGFloat) -> CGFloat {
        let size = style.size * scale
        let lineHeight = (size * 1.42).rounded(.up)
        let font = CTFontCreateWithName(style.weight.rawValue as CFString, size, nil)
        let attributes: [CFString: Any] = [
            kCTFontAttributeName: font, kCTForegroundColorAttributeName: CGColor(gray: style.gray, alpha: 1),
        ]
        let text = CFAttributedStringCreate(nil, string as CFString, attributes as CFDictionary)!
        let typesetter = CTTypesetterCreateWithAttributedString(text)
        let length = CFAttributedStringGetLength(text)
        var start = 0
        var height: CGFloat = 0
        while start < length {
            let count = max(CTTypesetterSuggestLineBreak(typesetter, start, Double(width)), 1)
            if let context {
                let line = CTTypesetterCreateLine(typesetter, CFRange(location: start, length: count))
                let lineWidth = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil) - CTLineGetTrailingWhitespaceWidth(line))
                let baseline = top + height + (lineHeight + CTFontGetAscent(font) - CTFontGetDescent(font)) / 2
                context.textPosition = CGPoint(
                    x: style.alignment == .right ? x + width - lineWidth : x, y: PageCanvas.size.height - baseline)
                CTLineDraw(line, context)
            }
            height += lineHeight
            start += count
        }
        return height
    }

    func rule(thickness: CGFloat = 0.5, gray: CGFloat = 0.7) {
        if let context {
            context.setFillColor(gray: gray, alpha: 1)
            context.fill(CGRect(x: PageCanvas.margin, y: PageCanvas.size.height - y - thickness, width: PageCanvas.contentWidth, height: thickness))
        }
        y += thickness
    }

    /// Dessine la signature dans un cadre, à la plus grande taille qui tient, sans la déformer.
    func signature(_ signature: Signature, x: CGFloat, width: CGFloat, height: CGFloat) {
        defer { y += height * scale }
        let points = signature.strokes.flatMap { $0 }
        guard let context, let first = points.first else { return }
        var ink = CGRect(x: first.x, y: first.y, width: 0, height: 0)
        for point in points { ink = ink.union(CGRect(x: point.x, y: point.y, width: 0, height: 0)) }
        let line: CGFloat = 1.3
        let box = CGSize(width: width - line, height: height * scale - line)
        // Un simple point ou un trait droit n'a pas de surface : on évite d'agrandir à l'infini.
        let zoom = min(box.width / max(ink.width, 1), box.height / max(ink.height, 1), 3)
        func place(_ point: Signature.Point) -> CGPoint {
            CGPoint(
                x: x + line / 2 + (CGFloat(point.x) - ink.minX) * zoom,
                y: PageCanvas.size.height - (y + line / 2 + (CGFloat(point.y) - ink.minY) * zoom))
        }
        context.saveGState()
        context.setStrokeColor(gray: 0, alpha: 1)
        context.setLineWidth(line)
        context.setLineCap(.round)
        context.setLineJoin(.round)
        for stroke in signature.strokes {
            guard let start = stroke.first.map(place) else { continue }
            context.move(to: start)
            if stroke.count == 1 { context.addLine(to: start) }
            // Une courbe passe par le milieu de chaque segment : le trait est lisse, pas en escalier.
            for (current, next) in zip(stroke.dropFirst(), stroke.dropFirst(2)) {
                let a = place(current), b = place(next)
                context.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
            }
            if stroke.count > 1 { context.addLine(to: place(stroke[stroke.count - 1])) }
        }
        context.strokePath()
        context.restoreGState()
    }
}
#endif
