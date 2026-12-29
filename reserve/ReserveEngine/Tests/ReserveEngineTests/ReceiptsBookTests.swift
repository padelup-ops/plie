import XCTest
@testable import ReserveEngine

final class ReceiptsBookTests: XCTestCase {
    private func lines(_ entries: [BookEntry]) -> [String] {
        ReceiptsBook.csv(entries).components(separatedBy: "\r\n")
    }

    func testOrdreEtFormats() {
        let csv = lines([BookEntry(day: day("2026-12-04"), label: "Logo", amount: euros(1000), payment: "Virement"),
                         BookEntry(day: day("2026-01-09"), label: "", amount: Money(cents: 1234_05), payment: "")])
        XCTAssertEqual(csv, ["\u{FEFF}Date;Libellé;Montant encaissé (EUR);Mode de paiement",
                             "09/01/2026;;1234,05;", "04/12/2026;Logo;1000,00;Virement", ""])
        XCTAssertEqual(lines([]).count, 2, "l'en-tête seul")
    }

    func testTextesPiegeux() {
        for (label, written) in [("Site ; logo", "\"Site ; logo\""), ("Affiche \"Noël\"", "\"Affiche \"\"Noël\"\"\""),
                                 ("Deux\nlignes", "\"Deux\nlignes\""), ("-10 % remise", "'-10 % remise"), ("=1+1;", "\"'=1+1;\""),
                                 ("L'atelier, Lyon", "L'atelier, Lyon")] {
            let csv = ReceiptsBook.csv([BookEntry(day: day("2026-12-04"), label: label, amount: euros(1), payment: "Carte")])
            XCTAssertTrue(csv.hasSuffix("\r\n04/12/2026;\(written);1,00;Carte\r\n"), csv)
        }
    }
}
