import XCTest
@testable import QuittanceEngine

final class WordsTests: XCTestCase {
    func testNumbers() {
        let expected: [Int: String] = [
            0: "zéro", 1: "un", 16: "seize", 17: "dix-sept", 20: "vingt", 21: "vingt et un", 22: "vingt-deux", 31: "trente et un",
            61: "soixante et un", 70: "soixante-dix", 71: "soixante et onze", 72: "soixante-douze", 77: "soixante-dix-sept",
            79: "soixante-dix-neuf", 80: "quatre-vingts", 81: "quatre-vingt-un", 90: "quatre-vingt-dix", 91: "quatre-vingt-onze",
            99: "quatre-vingt-dix-neuf", 100: "cent", 101: "cent un", 180: "cent quatre-vingts", 200: "deux cents",
            201: "deux cent un", 280: "deux cent quatre-vingts", 999: "neuf cent quatre-vingt-dix-neuf", 1000: "mille",
            1001: "mille un", 1100: "mille cent", 1200: "mille deux cents", 2000: "deux mille", 21_000: "vingt et un mille",
            80_000: "quatre-vingt mille", 80_080: "quatre-vingt mille quatre-vingts", 200_000: "deux cent mille",
            1_000_000: "un million", 2_000_200: "deux millions deux cents", 80_000_000: "quatre-vingts millions",
            200_000_000: "deux cents millions", 1_000_000_000: "un milliard",
        ]
        for (number, words) in expected { XCTAssertEqual(FrenchNumber.words(number), words, "\(number)") }
    }

    func testAmounts() {
        let expected: [Int: String] = [
            0: "zéro euro", 1: "un centime", 50: "cinquante centimes", 100: "un euro", 101: "un euro et un centime",
            200: "deux euros", 78_000: "sept cent quatre-vingts euros", 78_050: "sept cent quatre-vingts euros et cinquante centimes",
            60_691: "six cent six euros et quatre-vingt-onze centimes", 123_456: "mille deux cent trente-quatre euros et cinquante-six centimes",
            100_000_000: "un million d'euros", 100_020_000: "un million deux cents euros", 200_000_000: "deux millions d'euros",
        ]
        for (cents, words) in expected { XCTAssertEqual(Money(cents: cents).inWords, words, "\(cents)") }
    }
}
