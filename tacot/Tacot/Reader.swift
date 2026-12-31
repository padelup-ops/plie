import Foundation

// Lit une annonce : du texte (reconnu sur une capture d'écran, ou collé) vers des valeurs, chacune avec la phrase d'où elle vient.
// Aucune valeur n'est devinée : ce que l'annonce ne dit pas reste vide.

enum Reader {
    // MARK: Le texte

    /// Minuscules, sans accents ni symboles, espaces simples : la forme sous laquelle tout est comparé.
    static func fold(_ s: String) -> String {
        let plain = s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "fr_FR"))
            .lowercased().replacingOccurrences(of: "œ", with: "oe").replacingOccurrences(of: "’", with: "'")
        var out = ""
        var gap = false
        for u in plain.unicodeScalars {
            let keep = u.isASCII ? (u.value > 32) : u == "€"
            if keep {
                if gap && !out.isEmpty { out.append(" ") }
                gap = false
                out.unicodeScalars.append(u)
            } else {
                gap = true
            }
        }
        return out
    }

    /// Le texte tel qu'il sera montré : sans émojis ni puces, espaces simples.
    static func tidy(_ s: String) -> String {
        var out = ""
        var gap = false
        for u in s.unicodeScalars {
            let v = u.value
            let odd = v < 33 || v == 0xA0 || v == 0x202F || (0x2190...0x2BFF).contains(v) || v >= 0x1F000 || (0xFE00...0xFE0F).contains(v) || v == 0x200D
            if odd { gap = true } else {
                if gap && !out.isEmpty { out.append(" ") }
                gap = false
                out.unicodeScalars.append(u)
            }
        }
        return out.trimmingCharacters(in: CharacterSet(charactersIn: " -–—•·*|"))
    }

    static func matches(_ pattern: String, _ s: String) -> [[String]] {
        guard let re = regex(pattern) else { return [] }
        let ns = s as NSString
        return re.matches(in: s, range: NSRange(location: 0, length: ns.length)).map { m in
            (0..<m.numberOfRanges).map { m.range(at: $0).location == NSNotFound ? "" : ns.substring(with: m.range(at: $0)) }
        }
    }
    static func has(_ pattern: String, _ s: String) -> Bool { !matches(pattern, s).isEmpty }

    nonisolated(unsafe) private static var cache: [String: NSRegularExpression] = [:]
    private static let lock = NSLock()
    private static func regex(_ p: String) -> NSRegularExpression? {
        lock.lock()
        defer { lock.unlock() }
        if let r = cache[p] { return r }
        let r = try? NSRegularExpression(pattern: p)
        assert(r != nil, "expression invalide : \(p)")
        cache[p] = r
        return r
    }

    /// « 158 000 », « 158.000 », « 5400 » → un nombre.
    static func number(_ s: String) -> Int? { Int(s.filter(\.isASCIIDigit)) }

    /// Le mot entier, ni collé à une lettre ni à un chiffre.
    static func word(_ w: String, in s: String) -> Bool {
        has("(?<![a-z0-9])" + NSRegularExpression.escapedPattern(for: w) + "(?![a-z0-9])", s)
    }

    // MARK: L'annonce

    static let amount = "(\\d{1,3}(?:[ .]\\d{3})+|\\d{3,6})"

    static func read(_ lines: [String], today: Date = Date()) -> Listing {
        var ad = Listing()
        var shown = lines.map(tidy).filter { !$0.isEmpty }
        // Sous une annonce, les sites en montrent d'autres : elles ne parlent pas de cette voiture.
        if let end = shown.firstIndex(where: { has("annonces (?:similaires|du vendeur|susceptibles)|vous aimerez aussi|pourraient? vous (?:interesser|plaire)", fold($0)) }), end > 2 {
            shown.removeSubrange(end...)
        }
        ad.text = shown.joined(separator: "\n")
        let thisYear = Calendar(identifier: .gregorian).component(.year, from: today)
        let folded = shown.map(fold)
        let whole = folded.joined(separator: "\n")

        ad.platform = platform(whole)
        (ad.make, ad.model) = car(whole)

        var loneYears: [Mention<Int>] = []
        for (line, f) in zip(shown, folded) {
            let isDeposit = has("acompte|arrhes|reservation|reserver|caution", f)
            // Les montants
            for m in matches(amount + " ?(?:€|euros?\\b|eur\\b|e\\b)", f) {
                guard let n = number(m[1]) else { continue }
                if isDeposit { add(&ad.deposits, n, line) }
                else if has("/ ?mois|par mois|mensualite|frais|cote|neuf|au lieu", f) { continue }
                else if (300...300_000).contains(n) { add(&ad.prices, n, line) }
            }
            if ad.prices.isEmpty, !isDeposit, let m = matches("prix ?:? ?" + amount + "(?! ?km)", f).first, let n = number(m[1]), n >= 300 {
                add(&ad.prices, n, line)
            }
            // Le kilométrage (« 10,7 km » est une distance : elle est écartée par sa virgule et sa taille)
            for m in matches("(?<![\\d,.])" + amount + " ?(?:kms?\\b|kilometres)", f) {
                if let n = number(m[1]), (500...999_999).contains(n) { add(&ad.kms, n, line) }
            }
            if let m = matches("(?<![\\d,.])(\\d{2,3}) ?(?:k|mille) ?kms?\\b", f).first, let n = number(m[1]) { add(&ad.kms, n * 1000, line) }
            if !has("km", f), let m = matches("kilometrage ?:? ?" + amount, f).first, let n = number(m[1]), n >= 500 { add(&ad.kms, n, line) }
            // L'année
            for m in matches("(?:annee|mise en circulation|1ere immat[a-z]*|mec|millesime)[^\\d\\n]{0,12}(?:\\d{1,2}[/.-]){0,2}((?:19|20)\\d\\d)", f) {
                if let n = number(m[1]), (1970...thisYear + 1).contains(n) { add(&ad.years, n, line) }
            }
            for m in matches("(?<![\\d/.,-])((?:19|20)\\d\\d)(?![\\d€]| ?(?:€|km|euro))", f) {
                if let n = number(m[1]), (1985...thisYear + 1).contains(n), String(n) != ad.model.map(fold) { loneYears.append(Mention(value: n, quote: line)) }
            }
            // Le carburant
            for x in fuels(f) { add(&ad.fuels, x, line) }
            // La boîte
            if !has("clim|feux|phare|essuie|frein|parking|allumage|coffre|hayon|portes?\\b", f) {
                if has("(?<![a-z])(?:boite auto|b\\.?v\\.?a\\b|automatique|bva\\d?|eat ?[68]|e-?at8|dsg\\d?|s[- ]?tronic|edc\\b|x-?tronic|cvt\\b|powershift|tiptronic|ddct|dct\\d?)", f) { add(&ad.gearboxes, .automatique, line) }
                if has("(?<![a-z])(?:boite man|manuelle|b\\.?v\\.?m\\b|bvm\\d?|boite mecanique)", f) { add(&ad.gearboxes, .manuelle, line) }
            }
            // La garantie
            for m in matches("garantie[^\\d\\n]{0,14}(\\d{1,2}) ?(mois|ans?\\b)|(\\d{1,2}) ?(mois|ans?) (?:de )?garantie", f) {
                let digits = m[1].isEmpty ? m[3] : m[1], unit = m[2].isEmpty ? m[4] : m[2]
                if let n = number(digits) { add(&ad.warranties, unit.hasPrefix("an") ? n * 12 : n, line) }
            }
            // Les tournures
            for (clue, pattern) in cluePatterns where !ad.clues.contains(where: { $0.clue == clue }) && has(pattern, f) {
                ad.clues.append(ClueHit(clue: clue, quote: line))
            }
            if ad.siren == nil, let m = matches("(?:siret|siren|rcs)[^\\d]{0,20}(\\d{3} ?\\d{3} ?\\d{3})", f).first { ad.siren = m[1].filter(\.isASCIIDigit) }
            if ad.plate == nil { ad.plate = plate(f) }
        }
        // Sans « année : », une année isolée compte seulement si l'annonce n'en donne qu'une.
        if ad.years.isEmpty, Set(loneYears.map(\.value)).count == 1 { ad.years = [loneYears[0]] }
        // « Hybride essence » n'est pas une contradiction.
        if ad.fuels.contains(where: { $0.value == .hybride }) { ad.fuels.removeAll { $0.value != .hybride && $0.value != .electrique } }

        ad.trim = trim(whole)
        ad.seller = seller(shown, folded)
        ad.sellerKind = sellerKind(whole, ad)
        return ad
    }

    /// Une plaque française : AB-123-CD, ou l'ancien format « 1234 AB 75 » s'il suit le mot « immatriculation » ou « plaque ».
    static func plate(_ f: String) -> String? {
        if let m = matches("(?<![a-z0-9])([a-hj-np-tv-z]{2})[- ]?(\\d{3})[- ]?([a-hj-np-tv-z]{2})(?![a-z0-9])", f).first { return "\(m[1])-\(m[2])-\(m[3])".uppercased() }
        if has("immat|plaque", f), let m = matches("(?<![a-z0-9])(\\d{1,4})[- ]?([a-hj-np-tv-z]{2,3})[- ]?(0[1-9]|[1-8]\\d|9[0-5]|2[ab]|97[1-6])(?![a-z0-9])", f).first {
            return "\(m[1]) \(m[2]) \(m[3])".uppercased()
        }
        return nil
    }

    private static func add<V>(_ list: inout [Mention<V>], _ value: V, _ quote: String) {
        if !list.contains(where: { $0.value == value }) { list.append(Mention(value: value, quote: quote)) }
    }

    private static let cluePatterns: [(Clue, String)] = [
        (.installments, "(?:plusieurs|\\d) ?(?:fois|versements|tranches)|en tranches|facilites? de paiement|\\d ?(?:a|-) ?\\d ?fois|paiement echelonne"),
        (.onlyMessages, "message prive|en mp\\b|\\bpar mp\\b|\\binbox\\b|en dm\\b|telegram|uniquement (?:par |sur )?(?:whatsapp|message|sms)"),
        (.urgency, "a saisir|urgent|ne (?:laissez|ratez|manquez) pas|premier arrive|vite vite|depechez|derniere chance|partira vite"),
        (.noInspection, "sans (?:ct\\b|controle technique)|(?:ct|controle technique) (?:a faire|a prevoir|non fourni|a refaire|expire)|pas de (?:ct\\b|controle technique)"),
        (.inspection, "controle technique|(?<![a-z])ct (?:ok|vierge|valide|neuf|recent|du|de|-|moins|\\d)"),
        (.asIs, "vendue? en l'?etat|dans l'etat|pour pieces|non roulant|moteur (?:hs|casse|a refaire)|boite (?:hs|a refaire)|sans garantie"),
        (.paperwork, "sans carte grise|carte grise (?:etrangere|en cours|perdue|bloquee)|certificat de vente seul|plaques? (?:ww|w garage)|procedure ve[ir]|veh?icule gage"),
        (.export, "vendue? (?:a l'|pour l')?export|marchand (?:ou|et) export|export uniquement"),
        (.imported, "(?<![a-z])(?<!peu |qu'|n')import(?:ee?s?|ation)?(?![a-z])|quitus|certificat de conformite|(?:provenance|origine|vient) (?:d'|de |du |des )?(?:allemagne|allemande|belgique|belge|espagne|italie|luxembourg|pays[- ]bas|hollande|suisse|pologne)"),
        (.invoices, "factures?|carnet (?:d'entretien|a jour|complet)|entretien (?:a jour|suivi|complet|regulier|constructeur)|historique (?:complet|limpide|clair)"),
        (.engineReplaced, "(?:moteur|boite|distribution|embrayage|courroie|chaine)[^\\n]{0,24}(?:neuf|neuve|refaite?|changee?|remplacee?|fait(?:e)?)\\b"),
    ]

    static func fuels(_ f: String) -> [Fuel] {
        var out: [Fuel] = []
        if has("hybride|hybrid\\b|phev|hev\\b|e-?tense|tce e-tech|rechargeable", f) { out.append(.hybride) }
        if has("(?<![a-z])(?:diesel|gazole|gasoil|mazout|(?:blue)?hdi|dci|tdi|cdti|cdi|tdci|jtdm?|multijet|crdi|d-4d|bluehdi)(?![a-z])", f) { out.append(.diesel) }
        if has("(?<![a-z])(?:essence|sans plomb|sp ?9[58]|puretech|vti|thp|tce|tsi|tfsi|ecoboost|dig-t|multiair|t-gdi|gdi)(?![a-z])", f) { out.append(.essence) }
        if has("100 ?% ?elec|(?:voiture|vehicule|motorisation|moteur|energie|carburant) ?:? ?electrique|^electrique$", f) { out.append(.electrique) }
        if has("(?<![a-z])(?:gpl|bicarburation)(?![a-z])", f) { out.append(.gpl) }
        return out
    }

    static func platform(_ whole: String) -> String? {
        if has("son original|ajouter un commentaire|tiktok|trouver du contenu associe", whole) { return "TikTok" }
        if has("marketplace|envoyer un message au vendeur|facebook", whole) { return "Facebook" }
        if has("leboncoin|le bon coin", whole) { return "Leboncoin" }
        if has("la centrale|lacentrale", whole) { return "La Centrale" }
        if has("autoscout", whole) { return "AutoScout24" }
        if has("snapchat", whole) { return "Snapchat" }
        if has("instagram", whole) { return "Instagram" }
        return nil
    }

    static func car(_ whole: String) -> (String?, String?) {
        func count(_ alias: String) -> Int { matches("(?<![a-z0-9])" + NSRegularExpression.escapedPattern(for: alias) + "(?![a-z0-9]| ?(?:€|km))", whole).count }
        // Les annonces des réseaux collent parfois les mots : #NissanQashqai.
        let glued = whole.replacingOccurrences(of: " ", with: "")
        var made: [String: Int] = [:]
        for (make, names) in Catalog.makes {
            let n = names.map(count).max() ?? 0
            if n > 0 { made[make] = n }
        }
        var best: (score: Int, model: CarModel)?
        for m in Catalog.models {
            let known = made[m.make] ?? 0
            guard m.loose || known > 0 else { continue }
            var n = m.aliases.map(count).max() ?? 0
            if n == 0, m.loose, glued.contains("#" + fold(m.make) + m.aliases[0]) { n = 1 }
            guard n > 0 else { continue }
            // La marque citée à côté compte double ; à égalité, le nom le plus long gagne (« 500X » avant « 500 »).
            let beside = has(NSRegularExpression.escapedPattern(for: Catalog.makes[m.make]![0]) + "[ :,-]{1,3}(?:" + m.aliases.map(NSRegularExpression.escapedPattern).joined(separator: "|") + ")(?![a-z0-9])", whole)
            let score = n * 100 + (beside ? 1000 : 0) + (known > 0 ? 300 : 0) + m.name.count
            if score > (best?.score ?? 0) { best = (score, m) }
        }
        if let best { return (best.model.make, best.model.name) }
        // Une marque seule, si elle n'est pas un mot courant.
        let sure = made.filter { !["DS", "Mini", "Smart", "MG", "Seat"].contains($0.key) }
        return (sure.max { ($0.value, $1.key) < ($1.value, $0.key) }?.key, nil)
    }

    /// La motorisation telle qu'écrite (« 1.2 puretech 130 »), utile pour savoir de quel moteur on parle.
    static func trim(_ whole: String) -> String? {
        let p = "(?<![\\d.,])(\\d[.,]\\d) ?l? ?((?:puretech|bluehdi|hdi|dci|blue dci|tce|tdi|tsi|tfsi|dig-t|thp|vti|e-?hdi|multijet|multiair|jtdm?|cdti|crdi|ecoboost|tdci|sce|mpi|16v|d-4d|vvt-i|hybrid)[a-z-]*)?(?: ?(\\d{2,3}) ?(?:ch|cv)?(?![\\d.]| ?(?:000|€|km)))?"
        for m in matches(p, whole) where !m[2].isEmpty {
            return m[0].trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        }
        return nil
    }

    static func seller(_ shown: [String], _ folded: [String]) -> String? {
        // Réseaux sociaux : « NOM DU COMPTE · Il y a 3 j »
        for line in shown {
            if let r = line.range(of: "[·•.\\-–] ?(?:il|Il|ll|Il) y a \\d", options: .regularExpression) {
                let name = tidy(String(line[..<r.lowerBound]))
                if name.count > 2 { return name }
            }
        }
        for (line, f) in zip(shown, folded) where line.count <= 42 {
            if has("^(?:vendeur|vendu par|garage|sarl|sas|auto(?:mobiles?)?) ?:? ?[a-z]", f), !has("garantie|automatique|€|\\d{4,}", f) {
                let name = line.replacingOccurrences(of: "^(?:[Vv]endeur|[Vv]endu par) ?:? ?", with: "", options: .regularExpression)
                if name.count > 3, !["particulier", "professionnel", "pro"].contains(fold(name)) { return name }
            }
        }
        return nil
    }

    static func sellerKind(_ whole: String, _ ad: Listing) -> SellerKind {
        if ad.siren != nil { return .pro }
        if has("particulier|(?:je|on) vends?|ma voiture|ma fille|mon fils|mon mari|ma femme|cause (?:double|changement|depart)", whole) { return .particulier }
        let name = ad.seller.map(fold) ?? ""
        if has("(?<![a-z])(?:garage|auto|automobiles?|motors?|cars?|concession|sarl|sasu?)(?![a-z])", name) { return .pro }
        if has("(?<![a-z])(?:automobiles|motors|concession|sarl|sasu|professionnel|achats? et ventes?|mandataire|reprise possible|notre garage)(?![a-z])", whole) { return .pro }
        // Un particulier ne promet ni mois de garantie ni paiement en plusieurs fois.
        return ad.warranties.isEmpty && !ad.hasClue(.installments) ? .inconnu : .pro
    }
}

extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
