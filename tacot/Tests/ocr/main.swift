import CoreGraphics
import Foundation
import ImageIO
import Vision

// Lit pour de vrai les images d'essai avec l'outil d'Apple (Vision), sur le Mac de GitHub ou dans un iPhone simulé. Images inventées : tools/images.js.
// Usage : ocr <dossier des images>. Dernière ligne : « OK » ou « ÉCHEC ».

setvbuf(stdout, nil, _IONBF, 0) // rien ne se perd si le programme s'arrête
var failures = 0
func same<T: Equatable>(_ a: T, _ b: T, _ what: String) {
    if a != b { failures += 1; print("ÉCHEC : \(what) : \(a) au lieu de \(b)") }
}
let today = ISO8601DateFormatter().date(from: "2026-12-31T12:00:00Z")!
func lines(_ name: String, _ land: Land = .fr) throws -> [String] {
    let out = try TextReading.lines(in: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1] + "/" + name + ".jpg")), land)
    print("--- \(name)\n" + out.joined(separator: "\n"))
    return out
}

// Quel réglage l'outil d'Apple accepte-t-il sur cette machine ?
do {
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1] + "/video.jpg") as CFURL, nil)!
    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    for way in TextReading.Way.allCases {
        do { print("réglage \(way) : \(try TextReading.found(in: image, .up, way, .fr).count) morceaux") } catch { print("réglage \(way) : refusé, \(error)") }
    }
}

let video = Reader.read(try lines("video"), today: today)
same(video.carName, "Renault Captur", "vidéo : voiture")
same(video.year, 2018, "vidéo : année")
same(Set(video.fuels.map(\.value)), [.essence, .diesel], "vidéo : les deux carburants")
same(Set(video.kms.map(\.value)), [82_000, 79_000], "vidéo : les deux kilométrages")
same(Set(video.warranties.map(\.value)), [12, 6], "vidéo : les deux garanties")
same(video.price, 5_200, "vidéo : prix")
same(video.deposits.first?.value, 600, "vidéo : acompte")
same(video.gearbox, .automatique, "vidéo : boîte")
same(video.seller, "AUTO EXEMPLE 75", "vidéo : vendeur")
check(.installments, video)
check(.onlyMessages, video)
func check(_ clue: Clue, _ ad: Listing) { if !ad.hasClue(clue) { failures += 1; print("ÉCHEC : tournure \(clue.rawValue)") } }

let page = Reader.read(try lines("fiche"), today: today)
same(page.carName, "Peugeot 208", "fiche : voiture")
same(page.year, 2018, "fiche : année")
same(page.km, 71_300, "fiche : kilométrage")
same(page.price, 9_490, "fiche : prix")
same(page.fuel, .essence, "fiche : carburant")
same(page.gearbox, .manuelle, "fiche : boîte")
same(page.trim, "1.2 puretech 82 ch", "fiche : version")
same(page.sellerKind, .particulier, "fiche : vendeur")

same(PriceReader.read(try lines("prix")).sorted(), [11_500, 11_900, 12_490, 12_990], "prix relevés")

let ct = DocumentReader.read(try lines("ct"), today: today)
same(ct.kind, .inspection, "contrôle : type")
same(ct.topKm, 131_450, "contrôle : kilométrage")
same(ct.latest, Day(2026, 2, 14), "contrôle : date")
same(ct.plate, "AB-123-CD", "contrôle : plaque")
same(ct.vin, "VF15RABCD12345678", "contrôle : numéro de série")
same(ct.major || ct.critical, false, "contrôle : pas de défaillance grave")

// L'argent : un RIB, puis une conversation qui propose un autre compte
let rib = PaymentReader.read(try lines("rib"))
same(rib.accounts, [Account(start: "FR76", end: "0189")], "RIB : compte")
same(rib.holder.map(Reader.fold), "m. paul modele", "RIB : titulaire")
same(rib.asks.count, 0, "RIB : rien d'inhabituel")
let chat = PaymentReader.read(try lines("message"))
same(chat.accounts, [Account(start: "LT12", end: "1000")], "message : compte")
same(Set(chat.asks.map(\.ask)), [.newAccount, .deposit, .fees], "message : demandes")

// Les mêmes pièges dans les autres langues
for (lang, land, kms, price, deposit, seller) in [("en", Land.gb, [51_000, 47_000], 4_300, 500, "EXAMPLE MOTORS LONDON"), ("de", .de, [82_000, 79_000], 5_200, 600, "AUTO BEISPIEL BERLIN"), ("nl", .be, [82_000, 79_000], 5_200, 600, "AUTO VOORBEELD GENT")] {
    Land.home = land
    let ad = Reader.read(try lines(lang + "-video", land), today: today)
    same(ad.land, land, "\(lang) vidéo : pays")
    same(ad.tongue.rawValue, lang, "\(lang) vidéo : langue")
    same(ad.carName, "Renault Captur", "\(lang) vidéo : voiture")
    same(ad.year, 2018, "\(lang) vidéo : année")
    same(Set(ad.fuels.map(\.value)), [.essence, .diesel], "\(lang) vidéo : les deux carburants")
    same(Set(ad.kms.map(\.value)), Set(kms), "\(lang) vidéo : les deux kilométrages")
    same(Set(ad.warranties.map(\.value)), [12, 6], "\(lang) vidéo : les deux garanties")
    same(ad.price, price, "\(lang) vidéo : prix")
    same(ad.deposits.first?.value, deposit, "\(lang) vidéo : acompte")
    same(ad.gearbox, .automatique, "\(lang) vidéo : boîte")
    same(ad.seller, seller, "\(lang) vidéo : vendeur")
    check(.installments, ad)
    let page = Reader.read(try lines(lang + "-fiche", land), today: today)
    same(page.land, land, "\(lang) fiche : pays")
    same(page.carName, "Peugeot 208", "\(lang) fiche : voiture")
    same(page.year, 2018, "\(lang) fiche : année")
    same(page.km, land == .gb ? 44_300 : 71_300, "\(lang) fiche : compteur")
    same(page.price, land == .gb ? 7_490 : 9_490, "\(lang) fiche : prix")
    same(page.fuel, .essence, "\(lang) fiche : carburant")
    same(page.gearbox, .manuelle, "\(lang) fiche : boîte")
    same(page.sellerKind, .particulier, "\(lang) fiche : vendeur")
}
let mot = DocumentReader.read(try lines("mot", .gb), land: .gb, today: today)
same(mot.kind, .inspection, "MOT : type")
same(mot.plate, "AB18 CDE", "MOT : plaque")
same(mot.latest, Day(2026, 11, 13), "MOT : jour du contrôle")
same(mot.readings.map(\.km), [44_120, 49_300, 38_200], "MOT : compteurs")
let hu = DocumentReader.read(try lines("hu", .de), land: .de, today: today)
same(hu.kind, .inspection, "HU : type")
same(hu.plate, "B-XY 123", "HU : plaque")
same(hu.latest, Day(2026, 10, 14), "HU : jour du contrôle")
same(hu.readings.map(\.km), [131_450], "HU : compteur")
same([hu.major, hu.critical, hu.counterDoubt == true], [false, false, false], "HU : petits défauts seulement")
let pass = DocumentReader.read(try lines("carpass", .be), land: .be, today: today)
same(pass.kind, .histovec, "Car-Pass : type")
same(pass.readings.map(\.km), [71_250, 58_400, 31_020], "Car-Pass : compteurs")
same(pass.until, Day(2027, 2, 10), "Car-Pass : validité")
same(pass.accidentCheck, false, "Car-Pass : contrôle après accident")

print(failures == 0 ? "OK : lecture des images" : "ÉCHEC : \(failures) erreurs de lecture")
exit(failures == 0 ? 0 : 1)
