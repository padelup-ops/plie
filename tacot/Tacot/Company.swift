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
            Company(siren: $0.siren, name: $0.nom_complet ?? tr("Nom non diffusé"), open: $0.etat_administratif == "A", activities: [$0.activite_principale, $0.activite_principale_naf25].compactMap { $0 },
                    since: $0.date_creation, address: $0.siege?.adresse ?? tr("Adresse non diffusée"))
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
            return byNumber ? tr("Numéro non trouvé. Certaines entreprises ne sont pas diffusées : demandez au vendeur un extrait d'immatriculation récent.")
                : tr("Aucun résultat à ce nom. Demandez le numéro SIRET au vendeur.")
        }
        if byNumber {
            if !c.open { return tr("L'annuaire indique que cette entreprise est fermée. Demandez une explication avant d'aller plus loin.") }
            if !c.isCarTrade { return tr("Cette entreprise existe, mais son activité déclarée n'est pas l'automobile. Demandez pourquoi.") }
            return tr("Cette entreprise existe et travaille dans l'automobile. Vérifiez que l'adresse est celle où vous irez, et appelez-la sur un numéro trouvé ailleurs que dans l'annonce.")
        }
        return a.total == 1 ? tr("Une entreprise porte ce nom. Vérifiez l'adresse, puis demandez le SIRET au vendeur.")
            : tr("{0} entreprises répondent à ce nom. Seul le numéro SIRET dira laquelle vend la voiture.", Say.number(a.total))
    }
}

/// Le registre officiel d'un pays où Tacot ne cherche pas lui-même : il contrôle la forme du numéro, puis ouvre le site.
struct Register {
    let how: String
    let field: String
    let button: String
    let look: String
    /// La page à ouvrir, avec ce qui a été tapé si le site l'accepte.
    let url: (String) -> URL?
    /// Ce qui ne va pas dans ce numéro ; rien si c'est un nom ou un numéro plausible.
    let wrong: (String) -> String?
    /// Le site ne prend pas le nom dans son adresse : on le copie, et on dit où le coller.
    var paste: String? = nil

    static func of(_ land: Land) -> Register? {
        switch land {
        case .fr: return nil
        case .gb: return britain
        case .be: return belgium
        case .de: return germany
        }
    }

    private static var britain: Register {
        Register(
            how: tr("Cherchez le nom ou le numéro du garage à Companies House, le registre officiel. C'est gratuit."),
            field: tr("Nom ou numéro"), button: tr("Ouvrir Companies House"),
            look: tr("Comparez le nom, l'adresse et le statut (« Active »). Un indépendant n'y figure pas : ce n'est pas un problème en soi."),
            url: { text in
                let number = companiesHouse(text)
                if let number { return URL(string: "https://find-and-update.company-information.service.gov.uk/company/\(number)") }
                var c = URLComponents(string: "https://find-and-update.company-information.service.gov.uk/search/companies")
                c?.queryItems = [URLQueryItem(name: "q", value: text)]
                return c?.url
            },
            wrong: { text in
                let bare = text.filter { !$0.isWhitespace }
                return bare.allSatisfy(\.isASCIIDigit) && bare.count > 8 ? tr("Ce numéro est trop long : un numéro Companies House a 8 caractères.") : nil
            })
    }

    private static var germany: Register {
        Register(
            how: tr("Cherchez le nom du garage dans le registre du commerce allemand. C'est gratuit et sans compte."),
            field: tr("Nom du garage"), button: tr("Copier le nom et ouvrir le registre"),
            look: tr("Comparez le nom et l'adresse à ceux de l'annonce. Un petit commerce peut ne pas y être, et le site est parfois surchargé. Appelez ensuite un numéro trouvé ailleurs que dans l'annonce."),
            url: { _ in URL(string: "https://www.handelsregister.de/rp_web/normalesuche/welcome.xhtml") },
            wrong: { text in
                let digits = text.filter(\.isASCIIDigit)
                return text.uppercased().filter(\.isLetter) == "DE" && digits.count >= 7 && !german(text) ? tr("Ce numéro de TVA est faux : sa clé de contrôle ne correspond pas. Vérifiez la saisie, puis demandez au vendeur.") : nil
            },
            paste: tr("Collez le nom dans « Firma oder Schlagwörter »."))
    }

    private static var belgium: Register {
        let lang = Lang.current == .nl || Lang.current == .de ? Lang.current.rawValue : "fr"
        return Register(
            how: tr("Cherchez le nom ou le numéro du garage à la Banque-Carrefour des Entreprises (BCE), le registre officiel. C'est gratuit."),
            field: tr("Nom ou numéro"), button: tr("Ouvrir la BCE"),
            look: tr("Le statut doit être « Actif ». Comparez le nom et l'adresse à ceux de l'annonce, puis appelez sur un numéro trouvé ailleurs."),
            url: { text in
                let digits = text.filter(\.isASCIIDigit), site = "https://kbopub.economie.fgov.be/kbopub/"
                if belgian(text) { return URL(string: site + "toonondernemingps.html?ondernemingsnummer=\(digits.count == 9 ? "0" + digits : digits)&lang=\(lang)") }
                // Sans tous ces réglages, le site ouvre un formulaire vide.
                var c = URLComponents(string: site + "zoeknaamfonetischform.html")
                c?.queryItems = [("searchWord", text), ("_oudeBenaming", "on"), ("pstcdeNPRP", ""), ("postgemeente1", ""), ("ondNP", "true"), ("_ondNP", "on"), ("ondRP", "true"), ("_ondRP", "on"), ("rechtsvormFonetic", "ALL"),
                                 ("vest", "true"), ("_vest", "on"), ("filterEnkelActieve", "true"), ("_filterEnkelActieve", "on"), ("actionNPRP", "Rechercher"), ("lang", lang)].map { URLQueryItem(name: $0.0, value: $0.1) }
                return c?.url
            },
            wrong: { text in
                let letters = text.uppercased().filter(\.isLetter), digits = text.filter(\.isASCIIDigit)
                return (letters.isEmpty || letters == "BE") && digits.count >= 7 && !belgian(text) ? tr("Ce numéro est faux : un numéro d'entreprise a dix chiffres, et les deux derniers sont une clé de contrôle. Vérifiez la saisie, puis demandez au vendeur.") : nil
            })
    }

    /// Un numéro Companies House, complété à 8 caractères (les zéros du début sont souvent oubliés).
    static func companiesHouse(_ s: String) -> String? {
        let t = s.uppercased().filter { !$0.isWhitespace }
        if (6...8).contains(t.count), t.allSatisfy(\.isASCIIDigit) { return String(repeating: "0", count: 8 - t.count) + t }
        return t.range(of: "^(SC|NI|OC|SO|NC|R0)[0-9]{6}$", options: .regularExpression) != nil ? t : nil
    }

    /// Numéro d'entreprise belge : dix chiffres, les deux derniers sont une clé (97 moins le reste des huit premiers).
    static func belgian(_ s: String) -> Bool {
        let d = s.filter(\.isASCIIDigit), ten = d.count == 9 ? "0" + d : d
        guard ten.count == 10, let body = Int(ten.prefix(8)), let key = Int(ten.suffix(2)) else { return false }
        return 97 - body % 97 == key
    }

    /// Numéro de TVA allemand : DE et neuf chiffres, le dernier est une clé (ISO 7064, modules 11 et 10).
    static func german(_ s: String) -> Bool {
        let d = s.compactMap { $0.isASCIIDigit ? $0.wholeNumberValue : nil }
        guard d.count == 9, d[0] != 0 else { return false }
        var p = 10
        for n in d.prefix(8) {
            let sum = (n + p) % 10
            p = (sum == 0 ? 10 : sum) * 2 % 11
        }
        return (11 - p) % 10 == d[8]
    }
}
