import CoreTransferable
import UIKit
import UniformTypeIdentifiers

/// Dessine le dossier sur des pages A4, avec du vrai texte : il se cherche, se copie et s'imprime.
enum DossierPDF {
    static func data(_ blocks: [Dossier.Block], title: String) -> Data {
        let paper = CGRect(x: 0, y: 0, width: 595, height: 842), margin: CGFloat = 48, bottom = paper.height - 56, width = paper.width - margin * 2
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [kCGPDFContextTitle as String: title, kCGPDFContextCreator as String: "Tacot"]
        return UIGraphicsPDFRenderer(bounds: paper, format: format).pdfData { context in
            var y: CGFloat = 0, page = 0
            func turn() {
                context.beginPage()
                page += 1
                UIColor(hex: 0x1B4F9C).setFill()
                UIRectFill(CGRect(x: 0, y: 0, width: paper.width, height: 10))
                NSAttributedString(string: tr("Tacot · page {0}", page), attributes: [.font: UIFont.systemFont(ofSize: 8.5), .foregroundColor: UIColor(hex: 0x5B6672)])
                    .draw(at: CGPoint(x: margin, y: paper.height - 36))
                y = margin
            }
            turn()
            for (i, block) in blocks.enumerated() {
                let text = styled(block), tall = height(text, width)
                // Un titre reste avec ce qu'il annonce : la place se compte jusqu'au premier texte qui suit.
                var needed = tall, next = i
                while [.heading, .strong].contains(blocks[next].kind), next + 1 < blocks.count {
                    next += 1
                    needed += look(blocks[next].kind).2 + height(styled(blocks[next]), width)
                }
                if y > margin { y += look(block.kind).2 }
                if y + needed > bottom, y > margin { turn() }
                text.draw(with: CGRect(x: margin, y: y, width: width, height: tall), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil)
                y += tall
            }
        }
    }

    private static func styled(_ block: Dossier.Block) -> NSAttributedString {
        let (font, color, _) = look(block.kind), style = NSMutableParagraphStyle()
        style.lineSpacing = 2
        return NSAttributedString(string: block.text, attributes: [.font: font, .foregroundColor: color, .paragraphStyle: style])
    }

    private static func height(_ text: NSAttributedString, _ width: CGFloat) -> CGFloat {
        ceil(text.boundingRect(with: CGSize(width: width, height: .greatestFiniteMagnitude), options: [.usesLineFragmentOrigin, .usesFontLeading], context: nil).height)
    }

    private static func look(_ kind: Dossier.Kind) -> (UIFont, UIColor, CGFloat) {
        let ink = UIColor(hex: 0x12181F), soft = UIColor(hex: 0x5B6672), blue = UIColor(hex: 0x1B4F9C)
        switch kind {
        case .title: return (.systemFont(ofSize: 24, weight: .heavy, width: .condensed), ink, 0)
        case .verdict: return (.systemFont(ofSize: 17, weight: .heavy, width: .condensed), blue, 6)
        case .heading: return (.systemFont(ofSize: 15, weight: .heavy, width: .condensed), blue, 18)
        case .strong: return (.systemFont(ofSize: 11, weight: .bold), ink, 10)
        case .body: return (.systemFont(ofSize: 10.5), ink, 3)
        case .quote: return (.italicSystemFont(ofSize: 10), soft, 3)
        case .note: return (.systemFont(ofSize: 9), soft, 22)
        }
    }
}

/// Le dossier à partager : le PDF n'est fabriqué qu'au moment de l'envoi.
struct DossierFile: Transferable, Sendable {
    let name: String
    let blocks: [Dossier.Block]

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .pdf) { DossierPDF.data($0.blocks, title: $0.name) }.suggestedFileName { $0.name + ".pdf" }
    }
}
