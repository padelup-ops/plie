import Foundation

// Ce que l'iPhone envoie (public/js/watch.js, fonction packet). Tous les champs sauf « s » sont facultatifs :
// une version plus récente du jeu peut en ajouter sans casser une montre pas encore mise à jour.
struct RadarState: Decodable, Equatable {
    var s: String = "idle"     // game | idle
    var m: String = ""         // solo | rush | coop | versus
    var hp: Int = 0            // vie, de 0 à 100
    var sc: String = ""        // score ou éliminations
    var t: Int = -1            // secondes restantes, -1 = pas de chrono
    var l: String = ""         // vague en cours
    var a: Int = 1             // 1 = en jeu, 0 = hors combat
    var b: [[Int]] = []        // points : [angle en degrés (0 = devant, + = droite), distance 0-100, type, charge]

    static let idle = RadarState()

    enum CodingKeys: String, CodingKey { case s, m, hp, sc, t, l, a, b }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        s = (try? c.decode(String.self, forKey: .s)) ?? "idle"
        m = (try? c.decode(String.self, forKey: .m)) ?? ""
        hp = (try? c.decode(Int.self, forKey: .hp)) ?? 0
        sc = (try? c.decode(String.self, forKey: .sc)) ?? ""
        t = (try? c.decode(Int.self, forKey: .t)) ?? -1
        l = (try? c.decode(String.self, forKey: .l)) ?? ""
        a = (try? c.decode(Int.self, forKey: .a)) ?? 1
        b = (try? c.decode([[Int]].self, forKey: .b)) ?? []
    }

    var playing: Bool { s == "game" }

    // Une menace hors du champ de vision : un ennemi qui charge, ou tout proche, sur les côtés ou derrière.
    var dangerBehind: Bool {
        b.contains { p in
            p.count >= 4 && abs(p[0]) > 60 && (p[3] == 1 || p[1] < 22) && p[2] != 5
        }
    }
}
