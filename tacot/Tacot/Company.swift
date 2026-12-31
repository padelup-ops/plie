import Foundation

// « Ce garage existe-t-il ? » : l'Annuaire des Entreprises (données publiques de l'État, sans compte ni clé).
// C'est la seule information qui sort de l'iPhone, et seulement quand on appuie sur le bouton : le texte cherché, rien d'autre.

struct Company: Identifiable, Equatable {
    let siren: String
    let name: String
    let open: Bool
    /// Codes d'activité, ancien et nouveau : l'annuaire passe à la nomenclature 2025 le 6 janvier 2027.
    let activities: [String]
    let since: String?
    let address: String
    var id: String { siren }

    /// Commerce et réparation automobiles : 45.xx dans l'ancienne nomenclature ; 46.71, 46.72, 47.81, 47.82, 95.31 et 95.32 dans la
    /// nouvelle, dont les codes ne finissent pas par Z (47.81Z était l'alimentation sur les marchés).
    var isCarTrade: Bool {
        activities.contains { a in a.hasPrefix("45.") || (!a.hasSuffix("Z") && ["46.71", "46.72", "47.81", "47.82", "47.92G", "95.31", "95.32"].contains { a.hasPrefix($0) }) }
    }
}

struct CompanyAnswer: Equatable {
    let total: Int
    let companies: [Company]
}

enum CompanySearch {
    static func url(_ query: String) -> URL? {
        var c = URLComponents(string: "https://recherche-entreprises.api.gouv.fr/search")
        c?.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "per_page", value: "10")]
        return c?.url
    }

    static func parse(_ data: Data) throws -> CompanyAnswer {
        struct Seat: Decodable { let adresse: String? }
        struct Row: Decodable {
            let siren: String
            let nom_complet: String?
            let etat_administratif: String?
            let activite_principale: String?
            let activite_principale_naf25: String?
            let date_creation: String?
            let siege: Seat?
        }
        struct Page: Decodable { let total_results: Int; let results: [Row] }
        let page = try JSONDecoder().decode(Page.self, from: data)
        return CompanyAnswer(total: page.total_results, companies: page.results.map {
            Company(siren: $0.siren, name: $0.nom_complet ?? "Nom non diffusé", open: $0.etat_administratif == "A", activities: [$0.activite_principale, $0.activite_principale_naf25].compactMap { $0 },
                    since: $0.date_creation, address: $0.siege?.adresse ?? "Adresse non diffusée")
        })
    }

    /// Neuf chiffres (SIREN) ou quatorze (SIRET) dont la clé de contrôle est juste.
    static func validNumber(_ s: String) -> Bool {
        let digits = s.compactMap { $0.isASCIIDigit ? $0.wholeNumberValue : nil }
        guard digits.count == 9 || digits.count == 14 else { return false }
        let luhn = digits.reversed().enumerated().reduce(0) { sum, x in
            let v = x.offset % 2 == 1 ? x.element * 2 : x.element
            return sum + (v > 9 ? v - 9 : v)
        }
        // Les établissements de La Poste suivent une autre règle ; ils ne vendent pas de voitures.
        return luhn % 10 == 0
    }

    /// Ce que l'on peut dire, sans plus, d'une recherche par nom ou par numéro.
    static func sentence(_ a: CompanyAnswer, byNumber: Bool) -> String {
        guard let c = a.companies.first else {
            return byNumber ? "Numéro non trouvé. Certaines entreprises ne sont pas diffusées : demandez au vendeur un extrait d'immatriculation récent."
                : "Aucun résultat à ce nom. Demandez le numéro SIRET au vendeur."
        }
        if byNumber {
            if !c.open { return "L'annuaire indique que cette entreprise est fermée. Demandez une explication avant d'aller plus loin." }
            if !c.isCarTrade { return "Cette entreprise existe, mais son activité déclarée n'est pas l'automobile. Demandez pourquoi." }
            return "Cette entreprise existe et travaille dans l'automobile. Vérifiez que l'adresse est celle où vous irez, et appelez-la sur un numéro trouvé ailleurs que dans l'annonce."
        }
        return a.total == 1 ? "Une entreprise porte ce nom. Vérifiez l'adresse, puis demandez le SIRET au vendeur."
            : "\(Say.number(a.total)) entreprises répondent à ce nom. Seul le numéro SIRET dira laquelle vend la voiture."
    }
}
