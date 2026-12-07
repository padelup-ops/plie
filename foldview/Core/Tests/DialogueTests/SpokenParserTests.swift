import XCTest
@testable import Dialogue

final class SpokenParserTests: XCTestCase {
    private func duration(_ text: String) -> Int? {
        SpokenParser.duration(in: SpokenParser.words(text))
    }

    func testWords() {
        XCTAssertEqual(SpokenParser.words("Quelle heure est-il ?"), ["quelle", "heure", "est", "il"])
        XCTAssertEqual(SpokenParser.words("Minuteur 1h30, s'il te plaît"), ["minuteur", "1", "h", "30", "s", "il", "te", "plait"])
        XCTAssertEqual(SpokenParser.words("  "), [])
    }

    func testNumbers() {
        func value(_ text: String) -> Int? { SpokenParser.number(SpokenParser.words(text), at: 0)?.value }
        XCTAssertEqual(value("12"), 12)
        XCTAssertEqual(value("vingt-cinq"), 25)
        XCTAssertEqual(value("vingt et un"), 21)
        XCTAssertEqual(value("dix-sept"), 17)
        XCTAssertEqual(value("soixante-dix"), 70)
        XCTAssertEqual(value("soixante-quinze"), 75)
        XCTAssertEqual(value("quatre-vingts"), 80)
        XCTAssertEqual(value("quatre-vingt-dix"), 90)
        XCTAssertEqual(value("quatre-vingt-dix-sept"), 97)
        XCTAssertEqual(value("quatre"), 4)
        XCTAssertEqual(value("forty five"), 45)
        XCTAssertEqual(value("nineteen"), 19)
        XCTAssertNil(value("bonjour"))
    }

    func testDurations() {
        XCTAssertEqual(duration("dix minutes"), 600)
        XCTAssertEqual(duration("10 minutes"), 600)
        XCTAssertEqual(duration("un minuteur de 10 minutes"), 600)
        XCTAssertEqual(duration("1h30"), 5400)
        XCTAssertEqual(duration("une heure et demie"), 5400)
        XCTAssertEqual(duration("1 heure 30"), 5400)
        XCTAssertEqual(duration("une demi-heure"), 1800)
        XCTAssertEqual(duration("un quart d'heure"), 900)
        XCTAssertEqual(duration("trois quarts d'heure"), 2700)
        XCTAssertEqual(duration("2 minutes 30"), 150)
        XCTAssertEqual(duration("deux minutes et trente secondes"), 150)
        XCTAssertEqual(duration("45 secondes"), 45)
        XCTAssertEqual(duration("vingt-cinq minutes"), 1500)
        XCTAssertEqual(duration("half an hour"), 1800)
        XCTAssertEqual(duration("an hour and a half"), 5400)
        XCTAssertEqual(duration("twenty five minutes"), 1500)
        XCTAssertEqual(duration("a quarter of an hour"), 900)
        XCTAssertNil(duration("lance un minuteur"))
        XCTAssertNil(duration("quelle heure est-il"))
    }

    func testTimer() {
        XCTAssertEqual(SpokenParser.command(in: "Mets un minuteur de dix minutes"), .startTimer(seconds: 600))
        XCTAssertEqual(SpokenParser.command(in: "Minuteur 3 minutes"), .startTimer(seconds: 180))
        XCTAssertEqual(SpokenParser.command(in: "Lance le minuteur"), .startTimer(seconds: nil))
        XCTAssertEqual(SpokenParser.command(in: "Préviens-moi dans 20 minutes"), .startTimer(seconds: 1200))
        XCTAssertEqual(SpokenParser.command(in: "Dix minutes"), .startTimer(seconds: 600))
        XCTAssertEqual(SpokenParser.command(in: "Arrête le minuteur"), .stopTimer)
        XCTAssertEqual(SpokenParser.command(in: "Annule le timer"), .stopTimer)
        XCTAssertEqual(SpokenParser.command(in: "Mets le minuteur en pause"), .pauseTimer)
        XCTAssertEqual(SpokenParser.command(in: "Reprends le minuteur"), .resumeTimer)
        XCTAssertEqual(SpokenParser.command(in: "Il reste combien sur le minuteur ?"), .timerStatus)
        XCTAssertEqual(SpokenParser.command(in: "Set a timer for five minutes"), .startTimer(seconds: 300))
        XCTAssertEqual(SpokenParser.command(in: "Cancel the timer"), .stopTimer)
        XCTAssertEqual(SpokenParser.command(in: "How long is left on the timer?"), .timerStatus)
        XCTAssertEqual(SpokenParser.command(in: "Arrête la sonnerie"), .stopRinging)
        XCTAssertEqual(SpokenParser.command(in: "Stop the alarm"), .stopRinging)
    }

    func testFocusAndNight() {
        XCTAssertEqual(SpokenParser.command(in: "Lance une session de concentration"), .startFocus)
        XCTAssertEqual(SpokenParser.command(in: "Je veux me concentrer"), .startFocus)
        XCTAssertEqual(SpokenParser.command(in: "Arrête la concentration"), .stopFocus)
        XCTAssertEqual(SpokenParser.command(in: "Start a focus session"), .startFocus)
        XCTAssertEqual(SpokenParser.command(in: "Stop focus"), .stopFocus)
        XCTAssertEqual(SpokenParser.command(in: "Bonne nuit"), .nightOn)
        XCTAssertEqual(SpokenParser.command(in: "Coupe le mode nuit"), .nightOff)
        XCTAssertNil(SpokenParser.command(in: "C'est quoi le mode concentration ?"))
    }

    func testTimeAndTalk() {
        XCTAssertEqual(SpokenParser.command(in: "Quelle heure est-il ?"), .time)
        XCTAssertEqual(SpokenParser.command(in: "Il est quelle heure"), .time)
        XCTAssertEqual(SpokenParser.command(in: "What time is it?"), .time)
        XCTAssertEqual(SpokenParser.command(in: "On est quel jour ?"), .date)
        XCTAssertEqual(SpokenParser.command(in: "What's the date today?"), .date)
        XCTAssertEqual(SpokenParser.command(in: "Bonjour"), .greeting)
        XCTAssertEqual(SpokenParser.command(in: "Salut toi"), .greeting)
        XCTAssertEqual(SpokenParser.command(in: "Merci beaucoup"), .thanks)
        XCTAssertEqual(SpokenParser.command(in: "Qui es-tu ?"), .identity)
        XCTAssertEqual(SpokenParser.command(in: "Que sais-tu faire ?"), .help)
        XCTAssertEqual(SpokenParser.command(in: "Stop"), .dismiss)
        XCTAssertEqual(SpokenParser.command(in: "Laisse tomber"), .dismiss)
        XCTAssertNil(SpokenParser.command(in: "Raconte-moi une histoire de pirates"))
        XCTAssertNil(SpokenParser.command(in: "Je me suis levé il y a une heure"))
        XCTAssertNil(SpokenParser.command(in: ""))
    }

    func testPhrases() {
        XCTAssertEqual(SpokenParser.phrase(seconds: 600, french: true), "10 minutes")
        XCTAssertEqual(SpokenParser.phrase(seconds: 60, french: true), "1 minute")
        XCTAssertEqual(SpokenParser.phrase(seconds: 5400, french: true), "1 heure et 30 minutes")
        XCTAssertEqual(SpokenParser.phrase(seconds: 125, french: false), "2 minutes and 5 seconds")
        XCTAssertEqual(SpokenParser.phrase(seconds: 0, french: true), "0 seconde")
    }
}
