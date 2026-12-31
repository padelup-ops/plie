import Foundation

// Ne jamais perdre une annonce : ni après une mise à jour, ni en changeant de téléphone.

/// Le fichier de sauvegarde, écrit seulement quand l'utilisateur le demande, là où il le demande.
struct Backup: Codable {
    var app = "Tacot"
    var version = 1
    var made: Date
    var ads: [Listing]
    /// Les captures, par nom de fichier.
    var images: [String: Data]
}

enum Archive {
    enum Failure: Error { case notABackup }

    /// Relit des annonces écrites par n'importe quelle version de Tacot : une information qui n'existait pas encore prend sa valeur de départ,
    /// et une annonce illisible n'emporte pas les autres.
    static func ads(from data: Data) -> (ads: [Listing], lost: Int)? {
        guard let list = try? JSONSerialization.jsonObject(with: data) as? [Any] else { return nil }
        return ads(from: list)
    }

    private static func ads(from list: [Any]) -> (ads: [Listing], lost: Int) {
        guard let blank = try? JSONSerialization.jsonObject(with: JSONEncoder().encode(Listing())) as? [String: Any] else { return ([], list.count) }
        var out: [Listing] = [], lost = 0
        for item in list {
            guard let known = item as? [String: Any], known["id"] != nil,
                  let whole = try? JSONSerialization.data(withJSONObject: blank.merging(known) { $1 }),
                  let ad = try? JSONDecoder().decode(Listing.self, from: whole) else { lost += 1; continue }
            out.append(ad)
        }
        return (out, lost)
    }

    static func pack(_ ads: [Listing], images: [String: Data], now: Date = Date()) throws -> Data {
        try JSONEncoder().encode(Backup(made: now, ads: ads.filter { !$0.sample }, images: images))
    }

    /// Un fichier de sauvegarde vient de l'extérieur : seuls des noms d'images écrits par Tacot sont acceptés.
    static func unpack(_ data: Data) throws -> (ads: [Listing], lost: Int, images: [String: Data]) {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any], root["app"] as? String == "Tacot", let list = root["ads"] as? [Any] else { throw Failure.notABackup }
        let read = ads(from: list)
        let images = (root["images"] as? [String: String] ?? [:]).filter { safe($0.key) }.compactMapValues { Data(base64Encoded: $0) }
        let ads = read.ads.map { ad in
            var ad = ad
            ad.sample = false
            ad.images = ad.images.filter { images[$0] != nil }
            return ad
        }
        return (ads, read.lost, images)
    }

    static func safe(_ name: String) -> Bool { Reader.has("^[A-Za-z0-9-]{8,64}\\.img$", name) }
}
