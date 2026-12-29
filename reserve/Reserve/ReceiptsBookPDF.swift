import ReserveEngine
import UIKit

/// Le livre des recettes en PDF : des pages A4 à imprimer ou à envoyer, avec un total par trimestre.
struct ReceiptsBookPDF {
    /// « 2026 », ou « De 2025 à 2026 ».
    let period: String
    let entries: [BookEntry]
    let today: Day

    private enum Line {
        case entry(BookEntry)
        case total(String, Money)
    }

    private static let page = CGRect(x: 0, y: 0, width: 595, height: 842)
    private static let margin: CGFloat = 48
    private static let bottom = page.height - 64
    private static let padding: CGFloat = 6
    /// Date, libellé, paiement, montant : où commence chaque colonne, et sa largeur.
    private static let columns: [(x: CGFloat, width: CGFloat)] = [(48, 70), (124, 228), (368, 76), (450, 97)]

    private static let regular = UIFont.monospacedDigitSystemFont(ofSize: 10, weight: .regular)
    private static let bold = UIFont.monospacedDigitSystemFont(ofSize: 10, weight: .semibold)
    private static let ink = UIColor(white: 0.1, alpha: 1)
    private static let gray = UIColor(white: 0.42, alpha: 1)

    func data() -> Data {
        let pages = self.pages()
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: "Livre des recettes, \(period)", kCGPDFContextCreator as String: "Réserve"]
        return UIGraphicsPDFRenderer(bounds: Self.page, format: format).pdfData { context in
            for (index, lines) in pages.enumerated() {
                context.beginPage()
                var y = header(isFirst: index == 0)
                for line in lines { y = draw(line, at: y) }
                footer("Page \(index + 1) sur \(pages.count)")
            }
        }
    }

    // MARK: Mise en page

    private func lines() -> [Line] {
        let sorted = entries.sorted { $0.day < $1.day }
        var lines: [Line] = []
        var quarter = Money.zero
        for (index, entry) in sorted.enumerated() {
            lines.append(.entry(entry))
            quarter += entry.amount
            let next = index + 1 < sorted.count ? sorted[index + 1].day : nil
            if next?.quarter != entry.day.quarter || next?.year != entry.day.year {
                lines.append(.total("Total du \(Fmt.quarter(entry.day))", quarter))
                quarter = .zero
            }
        }
        lines.append(.total("Total", entries.map(\.amount).reduce(.zero, +)))
        return lines
    }

    private func pages() -> [[Line]] {
        var pages: [[Line]] = [[]]
        var y = Self.top(isFirst: true)
        for line in lines() {
            let height = height(line)
            if y + height > Self.bottom, !pages[pages.count - 1].isEmpty {
                pages.append([])
                y = Self.top(isFirst: false)
            }
            pages[pages.count - 1].append(line)
            y += height
        }
        return pages
    }

    /// Où commence la première ligne : sous le titre et l'en-tête des colonnes.
    private static func top(isFirst: Bool) -> CGFloat { isFirst ? 142 : 72 }

    private func height(_ line: Line) -> CGFloat {
        guard case .entry(let entry) = line else { return 28 }
        let text = NSAttributedString(string: entry.label, attributes: [.font: Self.regular])
        let box = text.boundingRect(with: CGSize(width: Self.columns[1].width, height: .greatestFiniteMagnitude),
                                    options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
        // Un libellé plus long qu'une page est coupé à la page.
        return min(max(ceil(box.height), 13) + Self.padding * 2, Self.bottom - Self.top(isFirst: true))
    }

    // MARK: Dessin

    private func header(isFirst: Bool) -> CGFloat {
        let top = Self.top(isFirst: isFirst)
        if isFirst {
            text("Livre des recettes", CGRect(x: Self.margin, y: 48, width: 400, height: 30), .systemFont(ofSize: 22, weight: .bold))
            text(period, CGRect(x: Self.margin, y: 78, width: 400, height: 18), .systemFont(ofSize: 12), Self.gray)
        }
        for (column, title) in zip(Self.columns.indices, ["Date", "Libellé", "Paiement", "Montant"]) {
            text(title, box(column, y: top - 24, height: 16), Self.bold, Self.gray, column == 3 ? .right : .left)
        }
        rule(at: top - 4, Self.ink)
        return top
    }

    private func draw(_ line: Line, at y: CGFloat) -> CGFloat {
        let height = height(line)
        let inner = height - Self.padding * 2
        switch line {
        case .entry(let entry):
            text("\(two(entry.day.day))/\(two(entry.day.month))/\(entry.day.year)", box(0, y: y + Self.padding, height: inner), Self.regular)
            text(entry.label, box(1, y: y + Self.padding, height: inner), Self.regular)
            text(entry.payment, box(2, y: y + Self.padding, height: inner), Self.regular)
            text(amount(entry.amount), box(3, y: y + Self.padding, height: inner), Self.regular, Self.ink, .right)
            rule(at: y + height, UIColor(white: 0.88, alpha: 1))
        case .total(let title, let total):
            text(title, CGRect(x: Self.margin, y: y + 8, width: 390, height: 16), Self.bold)
            text(amount(total), box(3, y: y + 8, height: 16), Self.bold, Self.ink, .right)
            rule(at: y + height, Self.gray)
        }
        return y + height
    }

    private func footer(_ page: String) {
        let y = Self.page.height - 44
        text("Établi avec Réserve le \(Fmt.fullDay(today))", CGRect(x: Self.margin, y: y, width: 350, height: 14), .systemFont(ofSize: 9), Self.gray)
        text(page, CGRect(x: Self.page.width - Self.margin - 120, y: y, width: 120, height: 14), .systemFont(ofSize: 9), Self.gray, .right)
    }

    private func box(_ column: Int, y: CGFloat, height: CGFloat) -> CGRect {
        CGRect(x: Self.columns[column].x, y: y, width: Self.columns[column].width, height: height)
    }

    private func text(_ string: String, _ box: CGRect, _ font: UIFont, _ color: UIColor = ReceiptsBookPDF.ink, _ alignment: NSTextAlignment = .left) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = alignment
        NSAttributedString(string: string, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: paragraph])
            .draw(with: box, options: [.usesLineFragmentOrigin, .usesFontLeading, .truncatesLastVisibleLine], context: nil)
    }

    private func rule(at y: CGFloat, _ color: UIColor) {
        color.setFill()
        UIRectFill(CGRect(x: Self.margin, y: y, width: Self.page.width - Self.margin * 2, height: 0.5))
    }

    /// Toujours deux décimales : les montants s'alignent dans la colonne.
    private func amount(_ amount: Money) -> String {
        amount.decimal.formatted(.currency(code: "EUR").locale(Fmt.locale).precision(.fractionLength(2)))
    }

    private func two(_ number: Int) -> String { number < 10 ? "0\(number)" : "\(number)" }
}
