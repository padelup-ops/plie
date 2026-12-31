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
func lines(_ name: String) throws -> [String] {
    let out = try TextReading.lines(in: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1] + "/" + name + ".jpg")))
    print("--- \(name)\n" + out.joined(separator: "\n"))
    return out
}

// Quel réglage l'outil d'Apple accepte-t-il sur cette machine ?
do {
    let source = CGImageSourceCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[1] + "/video.jpg") as CFURL, nil)!
    let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
    for way in TextReading.Way.allCases {
        do { print("réglage \(way) : \(try TextReading.found(in: image, .up, way).count) morceaux") } catch { print("réglage \(way) : refusé, \(error)") }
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

print(failures == 0 ? "OK : lecture des 6 images" : "ÉCHEC : \(failures) erreurs de lecture")
exit(failures == 0 ? 0 : 1)
