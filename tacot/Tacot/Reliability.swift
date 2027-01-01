import Foundation

// La fiabilité, d'après deux sources seulement :
// 1. Donnees/fiabilite.json : les contrôles techniques britanniques de 2024 (données publiques de la DVSA), ramenés aux voitures
//    de même âge et de même kilométrage. Fabriqué par tools/fiabilite.py.
// 2. Donnees/pannes.json : les pannes connues par moteur et par boîte, chacune avec ses sources.

struct WeakPoint: Equatable {
    let id: String
    /// Pour mille voitures contrôlées.
    let perMille: Int
    /// Dixièmes de fois la moyenne : 32 = 3,2 fois plus que les autres.
    let times: Int

    var name: String { WeakPoint.texts[id]?.0 ?? id }
    var look: String { WeakPoint.texts[id]?.1 ?? "" }

    static var texts: [String: (String, String)] { [
        "feux_position": (tr("Feux de position en panne"), tr("Allumez les feux de position et faites le tour de la voiture.")),
        "phares": (tr("Phares en panne"), tr("Allumez codes et pleins phares, face à un mur.")),
        "plaquettes": (tr("Plaquettes de frein usées"), tr("Demandez la date du dernier changement et la facture.")),
        "disques": (tr("Disques de frein usés"), tr("Regardez le disque à travers la jante : un gros rebord sur le bord trahit l'usure.")),
        "frein_main": (tr("Frein de stationnement faible"), tr("Serrez-le dans une pente : la voiture ne doit pas bouger.")),
        "freinage": (tr("Freinage insuffisant ou déséquilibré"), tr("Freinez franchement en ligne droite, sur une route vide : la voiture ne doit pas tirer d'un côté.")),
        "tuyaux_frein": (tr("Tuyaux de frein abîmés"), tr("Faites contrôler le dessous de la voiture sur un pont.")),
        "ressorts": (tr("Ressorts de suspension cassés"), tr("Garez la voiture à plat : elle doit être à la même hauteur des deux côtés.")),
        "amortisseurs": (tr("Amortisseurs usés ou qui fuient"), tr("Appuyez fort sur chaque aile : la voiture doit remonter une fois, sans rebondir.")),
        "rotules_direction": (tr("Rotules de direction abîmées"), tr("Braquez à fond et éclairez derrière les roues avant : les capuchons de caoutchouc ne doivent être ni fendus ni gras.")),
        "rotules_suspension": (tr("Rotules de suspension usées"), tr("Roulez doucement sur un dos d'âne, vitres ouvertes : aucun claquement à l'avant.")),
        "silentblocs": (tr("Silentblocs de suspension fatigués"), tr("Sur route pavée ou abîmée, écoutez les cognements sourds à l'avant.")),
        "barre_stab": (tr("Biellettes de barre stabilisatrice usées"), tr("Passez un dos d'âne une roue après l'autre : pas de petit « cloc ».")),
        "cardans": (tr("Soufflets de cardan percés"), tr("Roues braquées, cherchez de la graisse projetée à l'intérieur des roues avant.")),
        "roulements": (tr("Roulements de roue bruyants"), tr("Vers 80 km/h, radio coupée : pas de ronronnement qui change en virage.")),
        "voyant_moteur": (tr("Voyant moteur allumé"), tr("Mettez le contact : le voyant doit s'allumer, puis s'éteindre moteur en marche.")),
        "pollution": (tr("Pollution au-dessus de la limite"), tr("Lisez la mesure de pollution sur le contrôle technique.")),
        "echappement": (tr("Échappement percé ou qui fuit"), tr("Au ralenti, moteur froid, écoutez un souffle sous la voiture.")),
        "voyant_airbag": (tr("Voyant airbag allumé"), tr("Mettez le contact : le voyant airbag doit s'allumer, puis s'éteindre.")),
        "abs_esp": (tr("Voyant ABS ou ESP allumé"), tr("Mettez le contact : les voyants ABS et ESP doivent s'allumer, puis s'éteindre.")),
        "corrosion": (tr("Rouille sur la structure"), tr("Regardez les bas de caisse et le dessous : la rouille ne doit pas s'effriter.")),
        "fuite_huile": (tr("Fuites d'huile"), tr("Regardez le sol à l'endroit où la voiture dort.")),
    ] }
}

struct ReliabilityRow: Equatable {
    let fuel: Fuel
    let tests: Int
    /// Échecs au premier passage, pour mille.
    let failPerMille: Int
    /// 100 = la moyenne des voitures de même âge et de même kilométrage. Plus bas, c'est mieux.
    let index: Int
    let from: Int
    let to: Int
    let weak: [WeakPoint]

    enum Level { case better, average, worse }
    var level: Level { index <= 88 ? .better : index >= 113 ? .worse : .average }
    var sentence: String {
        let gap = abs(index - 100)
        switch level {
        case .better: return tr("{0} % d'échecs en moins que les voitures du même âge et du même kilométrage", gap)
        case .average: return tr("Dans la moyenne des voitures du même âge et du même kilométrage")
        case .worse: return tr("{0} % d'échecs en plus que les voitures du même âge et du même kilométrage", gap)
        }
    }
}

struct FaultUse: Decodable {
    let marque: String
    let modeles: [String]
    let annees: [Int]
    let carburant: String?
    let boite: String?
    let motifs: [String]
    let note: String?
}

struct Source: Decodable, Equatable {
    let titre: String
    let url: String
    let date: String?
}

struct Fault: Decodable, Identifiable {
    let id: String
    let type: String
    let gravite: String
    let applications: [FaultUse]
    let sources: [Source]
    // Les phrases sont en français dans le fichier : elles se lisent traduites.
    private let name, summary, problem: String
    private let asks, looks: [String]
    private let help: String?

    private enum CodingKeys: String, CodingKey {
        case id, type, gravite, applications, sources, name = "nom", summary = "resume", problem = "probleme", asks = "a_demander", looks = "a_verifier_sur_place", help = "prise_en_charge"
    }

    var nom: String { tr(name) }
    var resume: String { tr(summary) }
    var probleme: String { tr(problem) }
    var a_demander: [String] { asks.map { tr($0) } }
    var a_verifier_sur_place: [String] { looks.map { tr($0) } }
    /// Ce que le constructeur a pris à sa charge. Ces accords valent pour la France : ailleurs, il faut demander.
    func prise_en_charge(in land: Land) -> String? {
        guard help != nil else { return nil }
        return land == .fr ? help.map { tr($0) } : tr("Le constructeur a parfois payé cette réparation. Cela dépend du pays : demandez à un concessionnaire de la marque, avec le numéro de série.")
    }
}

/// Une panne connue qui concerne, ou peut concerner, cette voiture.
struct FaultMatch: Identifiable {
    let fault: Fault
    /// Vrai si l'annonce nomme ce moteur ou cette boîte ; sinon la version reste à confirmer.
    let named: Bool
    let note: String?
    var id: String { fault.id }
    var serious: Bool { fault.gravite == "elevee" }
}

final class Knowledge {
    private struct ModelRow: Decodable {
        let marque: String
        let modele: String
        let carburant: String
        let annees: [String: Row]
    }
    /// [nombre, échecs pour mille, indice, demi-fenêtre, [[défaut, pour mille, dixièmes]…]]
    private struct Row: Decodable {
        var n = 0, fail = 0, index = 0, window = 0
        var weak: [WeakPoint] = []
        init(from decoder: Decoder) throws {
            var c = try decoder.unkeyedContainer()
            n = try c.decode(Int.self)
            fail = try c.decode(Int.self)
            index = try c.decode(Int.self)
            window = try c.decode(Int.self)
            var list = try c.nestedUnkeyedContainer()
            while !list.isAtEnd {
                var w = try list.nestedUnkeyedContainer()
                weak.append(WeakPoint(id: try w.decode(String.self), perMille: try w.decode(Int.self), times: try w.decode(Int.self)))
            }
        }
    }
    private struct File: Decodable {
        let tests: Int
        let modeles: [ModelRow]
    }

    let tests: Int
    let modelCount: Int
    let faults: [Fault]
    private let rows: [String: [ModelRow]]

    init(reliability: Data, faults: Data) throws {
        let file = try JSONDecoder().decode(File.self, from: reliability)
        tests = file.tests
        rows = Dictionary(grouping: file.modeles) { $0.marque + "|" + $0.modele }
        modelCount = rows.count
        self.faults = try JSONDecoder().decode([Fault].self, from: faults)
    }

    /// Une ligne par carburant possible : une seule si l'annonce est claire.
    func reliability(_ ad: Listing) -> [ReliabilityRow] {
        guard let make = ad.make, let model = ad.model, let year = ad.year else { return [] }
        return (rows[make + "|" + model] ?? []).compactMap { row in
            guard let fuel = Fuel(rawValue: row.carburant), let r = row.annees[String(year)] else { return nil }
            if let known = ad.fuel, known != fuel { return nil }
            if ad.fuel == nil, !ad.fuels.isEmpty, !ad.fuels.contains(where: { $0.value == fuel }) { return nil }
            return ReliabilityRow(fuel: fuel, tests: r.n, failPerMille: r.fail, index: r.index, from: year - r.window, to: year + r.window, weak: r.weak)
        }.sorted { $0.tests > $1.tests }
    }

    func faults(_ ad: Listing) -> [FaultMatch] {
        guard let make = ad.make, let model = ad.model else { return [] }
        let text = Reader.fold(ad.text.replacingOccurrences(of: "\n", with: " "))
        let named = { (u: FaultUse) in u.motifs.contains { !Self.vague($0) && Reader.word(Reader.fold($0), in: text) } }
        let size = ad.trim.flatMap { Reader.matches("^\\d\\.\\d", $0).first?[0] }
        var out: [FaultMatch] = []
        for f in faults {
            let uses = f.applications.filter { u in
                guard u.marque == make, u.modeles.contains(where: { Reader.fold($0) == Reader.fold(model) }) else { return false }
                if let y = ad.year, u.annees.count == 2, !(u.annees[0]...max(u.annees[0], u.annees[1])).contains(y) { return false }
                if let fuel = u.carburant, !ad.fuels.isEmpty || ad.fixedFuel != nil {
                    let known = ad.fixedFuel.map { [$0.rawValue] } ?? ad.fuels.map(\.value.rawValue)
                    if !known.contains(fuel) { return false }
                }
                if let box = u.boite {
                    let known = ad.fixedGearbox.map { [$0.rawValue] } ?? ad.gearboxes.map(\.value.rawValue)
                    if !known.isEmpty, !known.contains(box) { return false }
                }
                // L'annonce dit « 1.6 » : une panne propre au 1.2 ne la concerne pas.
                let sizes = u.motifs.compactMap { Reader.matches("\\d\\.\\d", $0).first?[0] }
                if let size, !sizes.isEmpty, !sizes.contains(size) { return false }
                return true
            }
            guard let use = uses.first(where: named) ?? uses.first else { continue }
            out.append(FaultMatch(fault: f, named: named(use), note: use.note.map { tr($0) }))
        }
        // Le moteur est écrit dans l'annonce : les autres moteurs possibles n'ont plus à être montrés.
        if out.contains(where: { $0.named && $0.fault.type == "moteur" }) { out.removeAll { !$0.named && $0.fault.type == "moteur" } }
        return out.sorted { ($0.named ? 0 : 1, $0.serious ? 0 : 1) < ($1.named ? 0 : 1, $1.serious ? 0 : 1) }
    }

    /// Un motif trop court ou purement chiffré (« 1.2 ») ne suffit pas à nommer un moteur.
    private static func vague(_ s: String) -> Bool { !s.contains(where: \.isLetter) || s.count < 3 }
}
