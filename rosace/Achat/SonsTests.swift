import AudioToolbox
import XCTest
@testable import Rosace

/// Chaque bruitage est dans l'appli, et le système sait le lire.
final class SonsTests: XCTestCase {
    func testChaqueSonSeCharge() {
        for sound in Sound.allCases {
            guard let id = sound.load() else { XCTFail("son absent ou illisible : " + sound.rawValue); continue }
            AudioServicesDisposeSystemSoundID(id)
        }
    }

    /// Une sauvegarde d'avant ce réglage garde les sons ; un réglage coupé le reste.
    func testReglageDesSons() throws {
        XCTAssertTrue(try JSONDecoder().decode(Settings.self, from: Data("{}".utf8)).sounds)
        var settings = Settings()
        settings.sounds = false
        XCTAssertFalse(try JSONDecoder().decode(Settings.self, from: JSONEncoder().encode(settings)).sounds)
    }
}
