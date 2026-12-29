import PDFKit
import ReserveEngine
import XCTest
@testable import Reserve

final class ReceiptsBookPDFTests: XCTestCase {
    private let today = Day(2026, 12, 28)!

    private func pdf(_ entries: [BookEntry], _ period: String = "2026") throws -> PDFDocument {
        let data = ReceiptsBookPDF(period: period, entries: entries, today: today).data()
        let attachment = XCTAttachment(data: data, uniformTypeIdentifier: "com.adobe.pdf")
        attachment.name = "livre-\(entries.count)"
        attachment.lifetime = .keepAlways
        add(attachment)
        return try XCTUnwrap(PDFDocument(data: data))
    }

    /// Le texte du document, avec des espaces simples.
    private func text(_ document: PDFDocument) -> String {
        (document.string ?? "").replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
    }

    func testUnePage() throws {
        let document = try pdf([
            BookEntry(day: Day(2026, 12, 4)!, label: "Logo, Atelier Nour, facture 2026-14", amount: Money(euros: 1000), payment: "Virement"),
            BookEntry(day: Day(2026, 11, 6)!, label: "", amount: Money(cents: 234_05), payment: ""),
            BookEntry(day: Day(2026, 9, 14)!, label: "Client régulier", amount: Money(euros: 3300), payment: "Carte"),
        ])
        XCTAssertEqual(document.pageCount, 1)
        let text = text(document)
        for expected in ["Livre des recettes", "14/09/2026", "Logo, Atelier Nour, facture 2026-14", "Virement", "234,05 €",
                         "Total du 3e trimestre 2026", "3 300,00 €", "Total du 4e trimestre 2026", "1 234,05 €", "4 534,05 €",
                         "Établi avec Réserve le 28 décembre 2026", "Page 1 sur 1"] {
            XCTAssertTrue(text.contains(expected), "« \(expected) » manque dans : \(text)")
        }
        let september = try XCTUnwrap(text.range(of: "14/09/2026")), december = try XCTUnwrap(text.range(of: "04/12/2026"))
        XCTAssertLessThan(september.lowerBound, december.lowerBound, "du plus ancien au plus récent")
    }

    /// Une année chargée : tout y est, sur plusieurs pages, sans ligne perdue entre deux pages.
    func testPlusieursPages() throws {
        let entries = (0..<200).map { index in
            BookEntry(day: Day(2026, index % 12 + 1, index % 28 + 1)!,
                      label: "Recette n°\(index + 1)." + (index % 9 == 0 ? " Un libellé assez long pour passer à la ligne, avec le nom du client et sa facture." : ""),
                      amount: Money(euros: 10), payment: "Espèces")
        }
        let document = try pdf(entries)
        XCTAssertGreaterThan(document.pageCount, 4)
        let text = text(document)
        for index in 1...200 { XCTAssertTrue(text.contains("Recette n°\(index)."), "recette \(index)") }
        XCTAssertTrue(text.contains("2 000,00 €"))
        XCTAssertTrue(text.contains("Page \(document.pageCount) sur \(document.pageCount)"))
    }

    /// Un libellé démesuré ne bloque pas l'export.
    func testLibelleDemesure() throws {
        let label = String(repeating: "Très long libellé. ", count: 800)
        let document = try pdf([BookEntry(day: today, label: label, amount: Money(euros: 1), payment: "Carte")])
        XCTAssertLessThan(document.pageCount, 4)
        XCTAssertTrue(text(document).contains("Total du 4e trimestre 2026"))
    }
}
