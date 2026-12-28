import XCTest
@testable import ReserveEngine

final class AmountInputTests: XCTestCase {
    /// Tape une suite de touches (« < » efface) et rend ce qui s'affiche.
    @discardableResult
    private func press(_ keys: String, _ input: inout AmountInput) -> [Bool] {
        keys.map { key in
            switch key {
            case ",": return input.typeComma()
            case "<": return input.erase()
            default: return input.type(digit: key.wholeNumberValue!)
            }
        }
    }

    private func display(_ keys: String) -> String {
        var input = AmountInput()
        press(keys, &input)
        return input.display.replacingOccurrences(of: "\u{202F}", with: " ")
    }

    func testAffichage() {
        for (keys, shown) in [("", "0"), ("0", "0"), ("1", "1"), ("1000", "1 000"), ("1234567", "1 234 567"), ("005", "5"),
                              (",5", "0,5"), ("12,", "12,"), ("1234,50", "1 234,50"), ("0,05", "0,05"), ("100<<", "1"), ("1<<<", "0")] {
            XCTAssertEqual(display(keys), shown, keys)
        }
    }

    func testTouchesRefusees() {
        var input = AmountInput()
        XCTAssertEqual(press("19,999", &input), [true, true, true, true, true, false])
        XCTAssertEqual(input.amount, Money(cents: 19_99))
        XCTAssertEqual(press(",", &input), [false], "une seule virgule")

        input = AmountInput()
        XCTAssertEqual(press("5<<", &input), [true, true, false], "plus rien à effacer")

        input = AmountInput()
        XCTAssertEqual(press("99999999", &input).last, false, "dix millions")
        XCTAssertEqual(input.amount, euros(9_999_999))
    }

    func testMontantDejaEnregistre() {
        var input = AmountInput(amount: Money(cents: 1234_05))
        XCTAssertEqual(input.text, "1234,05")
        XCTAssertEqual(input.amount, Money(cents: 1234_05))
        press("7", &input)
        XCTAssertEqual(input.amount, euros(7), "la première touche remplace")
        press("5", &input)
        XCTAssertEqual(input.amount, euros(75))

        input = AmountInput(amount: euros(1000))
        press("<", &input)
        XCTAssertEqual(input.amount, euros(100), "effacer retire un chiffre")
        press("2", &input)
        XCTAssertEqual(input.amount, euros(1002))

        input = AmountInput(amount: euros(1000))
        press(",5", &input)
        XCTAssertEqual(input.amount, Money(cents: 50))
    }
}
