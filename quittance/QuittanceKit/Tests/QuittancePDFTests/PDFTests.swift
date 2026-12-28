#if canImport(PDFKit)
import PDFKit
import QuittanceEngine
@testable import QuittancePDF
import XCTest

/// Relit chaque PDF comme le ferait le locataire : une page, et tout ce que la loi demande dessus.
final class PDFTests: XCTestCase {
    private func text(_ data: Data, file: StaticString = #filePath, line: UInt = #line) throws -> String {
        let pdf = try XCTUnwrap(PDFDocument(data: data), file: file, line: line)
        XCTAssertEqual(pdf.pageCount, 1, file: file, line: line)
        let size = try XCTUnwrap(pdf.page(at: 0)).bounds(for: .mediaBox).size
        XCTAssertEqual(size.width, 595.28, accuracy: 0.1, file: file, line: line)
        XCTAssertEqual(size.height, 841.89, accuracy: 0.1, file: file, line: line)
        return (pdf.string ?? "").components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }.joined(separator: " ")
    }

    private func assert(_ text: String, contains parts: [String], file: StaticString = #filePath, line: UInt = #line) {
        for part in parts { XCTAssertTrue(text.contains(part), "« \(part) » manque dans : \(text)", file: file, line: line) }
    }

    func testQuittance() throws {
        let text = try text(DocumentPDF.data(for: Samples.quittance))
        assert(text, contains: [
            "Quittance de loyer", "Du 1er au 31 décembre 2026", "Dominique Bernard", "4 place des Tilleuls", "Camille Martin", "Alex Durand",
            "12 rue des Lilas", "69007 Lyon", "Loyer hors charges", "700,00 €", "Provision pour charges", "80,00 €", "Total payé", "780,00 €",
            "sept cent quatre-vingts euros", "Date du paiement : 5 décembre 2026", "Fait à Lyon, le 28 décembre 2026",
            "sous réserve de tous mes droits", "annule tous les reçus", "trois ans",
        ])
    }

    func testReceipt() throws {
        let text = try text(DocumentPDF.data(for: Samples.receipt))
        assert(text, contains: ["Reçu de paiement partiel", "Déjà versé", "Reste dû", "280,00 €", "ne représente en aucun cas une quittance"])
        XCTAssertFalse(text.contains("donne quittance"))
    }

    func testHousingAid() throws {
        let quittance = try text(DocumentPDF.data(for: Samples.aidQuittance))
        assert(quittance, contains: ["Aide au logement versée au bailleur", "200,00 €", "Reste à charge du locataire", "450,00 €", "650,00 €"])
        let receipt = try text(DocumentPDF.data(for: Samples.aidReceipt))
        assert(receipt, contains: ["Reçu de paiement partiel", "Somme versée par le locataire", "300,00 €", "Reste dû", "150,00 €"])
    }

    func testLetter() throws {
        let text = try text(DocumentPDF.data(for: Samples.letter))
        assert(text, contains: ["Objet : révision annuelle du loyer", "148,37", "146,68", "606,91 €", "1er janvier 2027"])
    }

    /// Des noms à rallonge et cinq versements : le texte rétrécit, rien ne déborde et rien ne disparaît.
    func testCrowdedPageStillFits() throws {
        let document = Samples.crowded
        let scale = DocumentPDF.scale { DocumentPDF.draw(document, on: $0) }
        XCTAssertTrue(DocumentPDF.draw(document, on: PageCanvas(scale: scale, context: nil)), "déborde à l'échelle \(scale)")
        XCTAssertGreaterThan(scale, 0.7, "le texte devient trop petit pour être lu")
        let text = try text(DocumentPDF.data(for: document))
        assert(text, contains: document.tenants + ["annule tous les reçus"])
    }

    func testUsualPagesAreNotShrunk() {
        for document in [Samples.quittance, Samples.receipt, Samples.aidQuittance, Samples.aidReceipt] {
            XCTAssertEqual(DocumentPDF.scale { DocumentPDF.draw(document, on: $0) }, 1)
        }
        XCTAssertEqual(DocumentPDF.scale { DocumentPDF.draw(Samples.letter, on: $0) }, 1)
    }

    /// Une signature vide, un simple point ou un trait plat ne font rien planter.
    func testOddSignatures() throws {
        for strokes in [[], [[]], [[.init(x: 3, y: 3)]], [[.init(x: 0, y: 5), .init(x: 80, y: 5)]]] as [[[Signature.Point]]] {
            XCTAssertNoThrow(try text(DocumentPDF.data(for: Samples.make(payments: [(5, 780)], signature: Signature(strokes: strokes)))))
        }
    }

    /// Écrit les exemples dans le dossier QUITTANCE_EXEMPLES, pour les regarder.
    func testWriteSamples() throws {
        guard let folder = ProcessInfo.processInfo.environment["QUITTANCE_EXEMPLES"] else { throw XCTSkip("aucun dossier demandé") }
        let url = URL(fileURLWithPath: folder, isDirectory: true)
        try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        let files = [
            ("1-quittance", DocumentPDF.data(for: Samples.quittance)), ("2-recu", DocumentPDF.data(for: Samples.receipt)),
            ("3-prorata", DocumentPDF.data(for: Samples.moveIn)), ("4-revision", DocumentPDF.data(for: Samples.letter)),
            ("5-page-chargee", DocumentPDF.data(for: Samples.crowded)),
            ("6-quittance-avec-aide", DocumentPDF.data(for: Samples.aidQuittance)),
            ("7-recu-avec-aide", DocumentPDF.data(for: Samples.aidReceipt)),
        ]
        for (name, data) in files { try data.write(to: url.appendingPathComponent("\(name).pdf")) }
    }
}
#endif
