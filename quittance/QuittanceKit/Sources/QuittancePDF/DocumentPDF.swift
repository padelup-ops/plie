#if canImport(CoreText)
import CoreGraphics
import Foundation
import QuittanceEngine

/// Met un document en page : une seule feuille A4, en noir, lisible une fois imprimée.
public enum DocumentPDF {
    public static func data(for document: RentDocument) -> Data {
        render(title: document.title, author: document.landlord) { draw(document, on: $0) }
    }

    public static func data(for letter: RevisionLetter) -> Data {
        render(title: letter.title, author: letter.landlord) { draw(letter, on: $0) }
    }

    // MARK: La page

    /// Réduit un peu le texte quand il y en a beaucoup, au lieu de déborder sur une deuxième page.
    static func scale(for draw: (PageCanvas) -> Bool) -> CGFloat {
        var scale: CGFloat = 1
        while scale > 0.5, !draw(PageCanvas(scale: scale, context: nil)) { scale -= 0.04 }
        return scale
    }

    /// `draw` dit si tout tient dans la page.
    private static func render(title: String, author: String, draw: (PageCanvas) -> Bool) -> Data {
        let data = NSMutableData()
        var page = CGRect(origin: .zero, size: PageCanvas.size)
        let info = [kCGPDFContextTitle: title, kCGPDFContextAuthor: author] as CFDictionary
        guard let consumer = CGDataConsumer(data: data), let context = CGContext(consumer: consumer, mediaBox: &page, info) else {
            fatalError("impossible de créer un PDF en mémoire")
        }
        context.beginPDFPage(nil)
        _ = draw(PageCanvas(scale: scale(for: draw), context: context))
        context.endPDFPage()
        context.closePDF()
        return data as Data
    }

    // MARK: Quittance et reçu

    static func draw(_ document: RentDocument, on page: PageCanvas) -> Bool {
        page.text(document.title, .title)
        page.space(2)
        page.text(document.subtitle, .subtitle)
        page.space(16)
        page.rule(thickness: 1, gray: 0)
        page.space(16)

        columns(
            on: page,
            ("Bailleur", [document.landlord], document.landlordAddress.lines),
            (document.tenants.count > 1 ? "Locataires" : "Locataire", document.tenants, document.home.lines))
        page.space(16)
        page.text("Logement loué", .label)
        page.space(2)
        page.text(document.home.oneLine, .body)
        page.space(18)
        page.text(document.statement, .body)
        page.space(16)
        table(document.rows, on: page)
        page.space(14)
        page.text(document.paymentDates, .body)
        page.space(20)
        sign(document.placeAndDate, document.signature, on: page)
        return footer(document.footer, on: page)
    }

    // MARK: Lettre de révision

    static func draw(_ letter: RevisionLetter, on page: PageCanvas) -> Bool {
        columns(on: page, ("Bailleur", [letter.landlord], letter.landlordAddress.lines),
                (letter.tenants.count > 1 ? "Locataires" : "Locataire", letter.tenants, letter.home.lines))
        page.space(30)
        page.text(letter.placeAndDate, .body)
        page.space(20)
        page.text("Objet : \(letter.title.prefix(1).lowercased() + letter.title.dropFirst())", .strong)
        page.space(16)
        page.text(letter.greeting, .body)
        for paragraph in letter.introduction {
            page.space(10)
            page.text(paragraph, .body)
        }
        page.space(16)
        table(letter.rows, on: page)
        page.space(8)
        page.text(letter.formula, .label)
        page.space(16)
        for paragraph in letter.conclusion {
            page.text(paragraph, .body)
            page.space(10)
        }
        page.space(14)
        sign(nil, letter.signature, on: page)
        return page.y <= PageCanvas.size.height - PageCanvas.margin
    }

    // MARK: Les morceaux communs

    private typealias Party = (label: String, names: [String], address: [String])

    private static func columns(on page: PageCanvas, _ left: Party, _ right: Party) {
        let gap: CGFloat = 28
        let width = (PageCanvas.contentWidth - gap) / 2
        let top = page.y
        var bottom = top
        for (party, x) in [(left, PageCanvas.margin), (right, PageCanvas.margin + width + gap)] {
            page.y = top
            page.text(party.label, .label, x: x, width: width)
            page.space(2)
            for name in party.names { page.text(name, .name, x: x, width: width) }
            for line in party.address { page.text(line, .body, x: x, width: width) }
            bottom = max(bottom, page.y)
        }
        page.y = bottom
    }

    private static func table(_ rows: [RentDocument.Row], on page: PageCanvas) {
        let valueWidth: CGFloat = 130
        let valueX = PageCanvas.margin + PageCanvas.contentWidth - valueWidth
        for (index, row) in rows.enumerated() {
            let startsTotals = row.isTotal && (index == 0 || !rows[index - 1].isTotal)
            page.rule(thickness: startsTotals ? 1 : 0.5, gray: startsTotals ? 0 : 0.7)
            page.space(5)
            let style: PageCanvas.Style = row.isTotal ? .strong : .body
            page.write(row.value, style.aligned(.right), x: valueX, top: page.y, width: valueWidth)
            page.text(row.label, style, width: PageCanvas.contentWidth - valueWidth - 12)
            page.space(5)
        }
        page.rule()
    }

    private static func sign(_ placeAndDate: String?, _ signature: Signature?, on page: PageCanvas) {
        let x = PageCanvas.margin + PageCanvas.contentWidth / 2 + 14
        let width = PageCanvas.contentWidth / 2 - 14
        if let placeAndDate {
            page.text(placeAndDate, .body, x: x, width: width)
            page.space(8)
        }
        page.text("Signature du bailleur", .label, x: x, width: width)
        page.space(6)
        page.signature(signature ?? Signature(strokes: []), x: x, width: min(width, 170), height: 62)
    }

    /// La mention de bas de page, posée sur la marge du bas. Rend faux si le reste de la page descend jusqu'à elle.
    private static func footer(_ text: String, on page: PageCanvas) -> Bool {
        let bottom = page.y
        let height = PageCanvas(scale: page.scale, context: nil)
            .write(text, .note, x: PageCanvas.margin, top: 0, width: PageCanvas.contentWidth)
        let top = PageCanvas.size.height - PageCanvas.margin - height
        page.y = top - 10
        page.rule()
        page.write(text, .note, x: PageCanvas.margin, top: top, width: PageCanvas.contentWidth)
        return bottom + 12 <= top - 10
    }
}
#endif
