import Foundation

// Lit une annonce : du texte (reconnu sur une capture d'écran, ou collé) vers des valeurs, chacune avec la phrase d'où elle vient.
// Aucune valeur n'est devinée : ce que l'annonce ne dit pas reste vide.

enum Reader {
    // MARK: Le texte

    /// Minuscules, sans accents ni symboles, espaces simples : la forme sous laquelle tout est comparé.
    static func fold(_ s: String) -> String {
        let plain = s.folding(options: [.diacriticInsensitive, .caseInsensitive, .widthInsensitive], locale: Locale(identifier: "fr_FR"))
            .lowercased().replacingOccurrences(of: "œ", with: "oe").replacingOccurrences(of: "ß", with: "ss").replacingOccurrences(of: "’", with: "'")
        var out = ""
        var gap = false
        for u in plain.unicodeScalars {
            let keep = u.isASCII ? (u.value > 32) : u == "€" || u == "£"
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

    /// Un nombre à trois chiffres ou plus, séparé comme on l'écrit sur place.
    static func amount(_ land: Land) -> String { land == .gb ? "(\\d{1,3}(?:,\\d{3})+|\\d{3,6})" : "(\\d{1,3}(?:[ .']\\d{3})+|\\d{3,6})" }
    static func distanceUnit(_ land: Land) -> String { land.miles ? "(?:miles?\\b|mi\\b|mls\\b)" : "(?:kms?\\b|kilomet(?:re|er)s?)" }

    /// Les montants d'une ligne : « 5 200 € », « £5,200 », « € 5.200 », « EUR 5.200 ».
    static func sums(_ f: String, _ land: Land) -> [Int] {
        let n = amount(land)
        if land == .gb { return matches("(?<![a-z])(?:£|gbp) ?" + n + "(?![\\d,])|(?<![\\d,.£])" + n + " ?(?:pounds|gbp|quid)", f).compactMap { number($0[1].isEmpty ? $0[2] : $0[1]) } }
        let after = matches(n + " ?(?:€|euros?\\b|eur\\b|e\\b|,-)", f)
        let found = after.isEmpty ? matches("(?<![a-z])(?:€|eur) ?" + n + "(?!\\d| ?km)", f) : after
        return found.compactMap { number($0[1]) }
    }

    /// Lit une annonce. `land` : le pays, s'il est déjà connu ; sinon il est cherché dans l'annonce, et à défaut c'est `home`.
    static func read(_ lines: [String], land known: Land? = nil, home: Land = .home, today: Date = Date()) -> Listing {
        var ad = Listing()
        var shown = lines.map(tidy).filter { !$0.isEmpty }
        let all = shown.map(fold).joined(separator: "\n")
        let heard = tongues(all, home)
        ad.tongue = heard[0]
        ad.platform = platform(all)?.name
        ad.land = known ?? self.land(all, tongue: heard[0], home: home)
        let land = ad.land, words = heard.map(Words.of)
        func any(_ part: (Words) -> String, _ f: String) -> Bool { words.contains { has(part($0), f) } }
        // Sous une annonce, les sites en montrent d'autres : elles ne parlent pas de cette voiture.
        if let end = shown.firstIndex(where: { any(\.others, fold($0)) }), end > 2 { shown.removeSubrange(end...) }
        ad.text = shown.joined(separator: "\n")
        let thisYear = Calendar(identifier: .gregorian).component(.year, from: today)
        let folded = shown.map(fold)
        let whole = folded.joined(separator: "\n")

        (ad.make, ad.model) = car(whole)

        var loneYears: [Mention<Int>] = [], oldKms: [Mention<Int>] = [], plateYear: Mention<Int>?
        let amount = amount(land), unit = distanceUnit(land)
        func cells(_ f: String) -> [String] { f.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) } }
        for (i, (line, f)) in zip(shown, folded).enumerated() {
            let isDeposit = any(\.deposit, f), aside = any(\.notPrice, f)
            // Les montants
            for n in sums(f, land) {
                if isDeposit { if !(aside && heard[0] != .fr) { add(&ad.deposits, n, line) } }
                else if aside { continue }
                else if (300...300_000).contains(n) { add(&ad.prices, n, line) }
            }
            if ad.prices.isEmpty, !isDeposit, !aside {
                for w in words {
                    if let m = matches("(?<![a-z])" + w.priceLabel + " ?:? ?" + amount + "(?! ?(?:km|mi))", f).first, let n = number(m[1]), n >= 300 { add(&ad.prices, n, line); break }
                }
            }
            // La distance (« 10,7 km » est un trajet : il est écarté par sa virgule et sa taille)
            for m in matches("(?<![\\d,.])" + amount + " ?" + unit, f) {
                guard let n = number(m[1]), (500...999_999).contains(n) else { continue }
                // « Distribution faite à 90 000 km » : ce n'est pas le compteur.
                if words.contains(where: { has($0.past + " (?:env(?:iron|\\.)? |about |ca\\.? |ongeveer )?" + NSRegularExpression.escapedPattern(for: m[1]), f) }) { add(&oldKms, n, line) } else { add(&ad.kms, n, line) }
            }
            if let m = matches("(?<![\\d,.£€])(\\d{2,3}) ?(?:k|mille|tkm|tsd\\.?|duizend) ?" + unit, f).first ?? matches("(?<![\\d,.£€])(\\d{2,3}) ?tkm", f).first, let n = number(m[1]) { add(&ad.kms, n * 1000, line) }
            if !has(unit, f) || land.miles {
                for w in words {
                    if let m = matches("(?:" + w.distanceLabel + ") ?[:|]? ?" + amount + "(?! ?(?:€|£))", f).first, let n = number(m[1]), n >= 500, ad.kms.isEmpty { add(&ad.kms, n, line); break }
                }
            }
            // L'année
            for w in words {
                for m in matches(w.yearLabel + "[^\\d\\n]{0,12}(?:\\d{1,2}[/.-]){0,2}((?:19|20)\\d\\d)(?!\\d)", f) {
                    if let n = number(m[1]), (1970...thisYear + 1).contains(n) { add(&ad.years, n, line) }
                }
                // « EZ 03/18 »
                if ad.years.isEmpty, let m = matches(w.yearLabel + " ?:? ?(?:0?[1-9]|1[0-2])[/.](\\d\\d)(?![\\d/.])", f).first, let n = number(m[1]), 2000 + n <= thisYear + 1 { add(&ad.years, 2000 + n, line) }
            }
            // En colonnes : « Kilometerstand | Erstzulassung », et dessous « 71.300 km | 03/2018 ».
            let titles = i > 0 ? cells(folded[i - 1]) : []
            for (k, cell) in cells(f).enumerated() {
                guard let m = matches("^(?:(?:0?[1-9]|1[0-2])[/.])?((?:19|20)\\d\\d)$", cell).first, let n = number(m[1]), (1970...thisYear + 1).contains(n) else { continue }
                if titles.indices.contains(k), words.contains(where: { has("^" + $0.yearLabel + " ?:?$", titles[k]) }) { add(&ad.years, n, line) }
                // « 06/2019 » seul : la première immatriculation, sauf sous « MOT » ou « HU ».
                else if cell.contains(where: { "/.".contains($0) }), n <= thisYear, !(titles.indices.contains(k) && words.contains { w in w.clues.contains { $0.0 == .inspection && has($0.1, titles[k]) } }) { loneYears.append(Mention(value: n, quote: line)) }
            }
            let inspected = words.contains { w in w.clues.contains { $0.0 == .inspection && has($0.1, f) } }
            for m in matches("(?<![\\d/.,£€-])((?:19|20)\\d\\d)(?![\\d€,]| ?(?:€|km|miles|euro))", f) {
                guard let n = number(m[1]), (1985...thisYear + 1).contains(n), String(n) != ad.model.map(fold) else { continue }
                // « MOT until March 2027 » : c'est la date du prochain contrôle.
                if inspected, n >= thisYear { continue }
                loneYears.append(Mention(value: n, quote: line))
            }
            // « 68 plate » : les plaques britanniques disent le semestre.
            if land == .gb, plateYear == nil, let m = matches("(?<![\\d£])(\\d\\d)[ -]?(?:reg\\b|plate\\b)", f).first, let n = number(m[1]), let y = n > 50 ? 1950 + n : n > 1 ? 2000 + n : nil, y <= thisYear + 1 { plateYear = Mention(value: y, quote: line) }
            // Le carburant
            for x in fuels(f, words) { add(&ad.fuels, x, line) }
            // La boîte
            if !any(\.notBox, f) {
                if any(\.automatic, f) { add(&ad.gearboxes, .automatique, line) }
                if any(\.manual, f) { add(&ad.gearboxes, .manuelle, line) }
            }
            // La garantie
            for w in words {
                for m in matches(w.warranty, f) {
                    let digits = m[1].isEmpty ? m[3] : m[1], length = m[2].isEmpty ? m[4] : m[2]
                    if let n = number(digits) { add(&ad.warranties, "ayj".contains(length.prefix(1)) ? n * 12 : n, line) }
                }
                // Les tournures
                for (clue, pattern) in w.clues where !ad.clues.contains(where: { $0.clue == clue }) && has(pattern, f) {
                    ad.clues.append(ClueHit(clue: clue, quote: line))
                }
            }
            if ad.siren == nil { ad.siren = register(f, land) }
            if ad.plate == nil { ad.plate = plate(f, land) }
        }
        if ad.kms.isEmpty, Set(oldKms.map(\.value)).count == 1 { ad.kms = oldKms }
        // Sans « année : », une année isolée compte seulement si l'annonce n'en donne qu'une.
        if ad.years.isEmpty, Set(loneYears.map(\.value)).count == 1 { ad.years = [loneYears[0]] }
        if ad.years.isEmpty, let plateYear { ad.years = [plateYear] }
        // « Hybride essence » n'est pas une contradiction.
        // « Hybride (essence/électrique) » est une seule motorisation, et une voiture au GPL roule aussi à l'essence.
        if let hybrid = ad.fuels.first(where: { $0.value == .hybride }) { ad.fuels.removeAll { $0.value != .hybride && ($0.value != .electrique || $0.quote == hybrid.quote) } }
        if ad.fuels.contains(where: { $0.value == .gpl }) { ad.fuels.removeAll { $0.value == .essence } }

        ad.trim = trim(whole)
        ad.seller = seller(shown, folded, words)
        ad.sellerKind = sellerKind(whole, ad, words)
        return ad
    }

    // MARK: La langue et le pays

    /// La langue de l'annonce, puis une deuxième si elle y est assez présente : un site belge mélange souvent le français et le néerlandais.
    static func tongues(_ whole: String, _ home: Land) -> [Lang] {
        let score = Dictionary(uniqueKeysWithValues: Lang.allCases.map { ($0, matches("(?<![a-z])(?:" + Words.of($0).marks + ")(?![a-z])", whole).count) })
        let usual = home.tongues.contains(Lang.app) ? Lang.app : home.tongues[0]
        // À égalité, la langue du pays où l'on cherche.
        let order = Lang.allCases.sorted { (score[$0]!, $0 == usual ? 1 : 0, home.tongues.contains($0) ? 1 : 0) > (score[$1]!, $1 == usual ? 1 : 0, home.tongues.contains($1) ? 1 : 0) }
        let first = score[order[0]]! < 2 && score[order[0]]! == score[usual]! ? usual : order[0]
        let second = order.first { $0 != first && score[$0]! >= 3 && score[$0]! * 4 >= score[first]! }
        return [first] + (second.map { [$0] } ?? [])
    }

    static func land(_ whole: String, tongue: Lang, home: Land) -> Land {
        if let site = platform(whole)?.land { return site }
        if has("£|(?<![a-z])(?:dvla|v5c?|gbp)(?![a-z])", whole) { return .gb }
        if has("car-?pass|(?:gekeurd|keuring) voor (?:de )?verkoop|controlee? pour la vente|(?<![a-z])(?:belgie|belgique)(?![a-z])", whole), tongue == .fr || tongue == .nl { return .be }
        if home.tongues.contains(tongue) { return home }
        switch tongue {
        case .fr: return .fr
        case .en: return .gb
        case .de: return .de
        case .nl: return .be
        }
    }

    private static let sites: [(name: String, land: Land?, pattern: String)] = [
        ("TikTok", nil, "son original|ajouter un commentaire|tiktok|trouver du contenu associe|original sound|add comment|originalton|kommentar hinzufugen|origineel geluid|opmerking toevoegen"),
        ("Leboncoin", .fr, "leboncoin|le bon coin"), ("La Centrale", .fr, "la centrale|lacentrale"),
        ("Auto Trader", .gb, "auto ?trader"), ("Gumtree", .gb, "gumtree"), ("Motors", .gb, "motors\\.co\\.uk"), ("PistonHeads", .gb, "pistonheads"),
        ("mobile.de", .de, "(?<![a-z])mobile\\.de"), ("Kleinanzeigen", .de, "kleinanzeigen"),
        ("2ememain", .be, "2 ?(?:eme|e) ?main|2dehands|2ehands"), ("Gocar", .be, "(?<![a-z])gocar"),
        ("Facebook", nil, "marketplace|envoyer un message au vendeur|facebook"), ("AutoScout24", nil, "autoscout"),
        ("Snapchat", nil, "snapchat"), ("Instagram", nil, "instagram"),
    ]
    static func platform(_ whole: String) -> (name: String, land: Land?)? { sites.first { has($0.pattern, whole) }.map { ($0.name, $0.land) } }

    // MARK: Les numéros

    /// Une plaque du pays. Les formats qui ressemblent à des mots courants ne sont lus qu'à côté de « immatriculation », « reg » ou « Kennzeichen ».
    static func plate(_ f: String, _ land: Land = .fr) -> String? {
        switch land {
        case .fr:
            if let m = matches("(?<![a-z0-9])([a-hj-np-tv-z]{2})[- ]?(\\d{3})[- ]?([a-hj-np-tv-z]{2})(?![a-z0-9])", f).first { return "\(m[1])-\(m[2])-\(m[3])".uppercased() }
            if has("immat|plaque", f), let m = matches("(?<![a-z0-9])(\\d{1,4})[- ]?([a-hj-np-tv-z]{2,3})[- ]?(0[1-9]|[1-8]\\d|9[0-5]|2[ab]|97[1-6])(?![a-z0-9])", f).first {
                return "\(m[1]) \(m[2]) \(m[3])".uppercased()
            }
        case .gb:
            let near = has("(?<![a-z])(?:reg(?:istration)?|plate|vrm|vrn)(?![a-z])", f)
            if let m = matches(near ? "(?<![a-z0-9])([a-hj-pr-y][a-hj-pr-y]\\d\\d) ?([a-hj-pr-z]{3})(?![a-z0-9])" : "^([a-hj-pr-y][a-hj-pr-y]\\d\\d) ?([a-hj-pr-z]{3})$", f).first { return "\(m[1]) \(m[2])".uppercased() }
            if near, let m = matches("(?<![a-z0-9])([a-hj-np-tv-y]\\d{1,3}) ?([a-hj-pr-y]{3})(?![a-z0-9])", f).first { return "\(m[1]) \(m[2])".uppercased() }
        case .de:
            if has("kennzeichen", f), let m = matches("(?<![a-z0-9])([a-z]{1,3})[- ]([a-z]{1,2})[- ]?(\\d{1,4}[eh]?)(?![a-z0-9])", f).first { return "\(m[1])-\(m[2]) \(m[3])".uppercased() }
        case .be:
            if let m = matches("(?<![a-z0-9-])([1-9])-([a-z]{3})-(\\d{3})(?![a-z0-9])", f).first { return "\(m[1])-\(m[2])-\(m[3])".uppercased() }
            if has("immat|plaque|nummerplaat|kenteken", f), let m = matches("(?<![a-z0-9])([1-9])[- ]?([a-z]{3})[- ]?(\\d{3})(?![a-z0-9])", f).first { return "\(m[1])-\(m[2])-\(m[3])".uppercased() }
        }
        return nil
    }

    /// Le numéro officiel de l'entreprise, s'il est écrit dans l'annonce.
    static func register(_ f: String, _ land: Land) -> String? {
        switch land {
        case .fr: return matches("(?:siret|siren|rcs)[^\\d]{0,20}(\\d{3} ?\\d{3} ?\\d{3})", f).first.map { $0[1].filter(\.isASCIIDigit) }
        case .gb: return matches("compan(?:y|ies)(?: house)?(?: reg(?:istration|istered)?)?(?: no\\.?| number| in england)?[^\\d\\n]{0,12}((?:sc|ni|oc)?\\d{6,8})(?!\\d)", f).first.map { $0[1].uppercased() }
        case .de:
            if let m = matches("(?<![a-z])(hr ?[ab]) ?:?(?: nr\\.?)? ?(\\d{2,6})(?!\\d)", f).first { return m[1].replacingOccurrences(of: " ", with: "").uppercased() + " " + m[2] }
            return matches("(?<![a-z])de ?(\\d{3} ?\\d{3} ?\\d{3})(?!\\d)", f).first.map { "DE" + $0[1].filter(\.isASCIIDigit) }
        case .be: return matches("(?:(?<![a-z])be ?|(?:btw|tva|kbo|bce|rpr|rpm|ondernemings?nummer|numero d'entreprise)[^\\d\\n]{0,12})([01]?\\d{3}[. ]?\\d{3}[. ]?\\d{3})(?!\\d)", f).first.map {
            let n = $0[1].filter(\.isASCIIDigit)
            return n.count == 9 ? "0" + n : n
        }
        }
    }

    private static func add<V>(_ list: inout [Mention<V>], _ value: V, _ quote: String) {
        if !list.contains(where: { $0.value == value }) { list.append(Mention(value: value, quote: quote)) }
    }

    static func fuels(_ f: String, _ words: [Words]) -> [Fuel] {
        var out: [Fuel] = []
        for w in words { for (fuel, pattern) in w.fuels where !out.contains(fuel) && has(pattern, f) { out.append(fuel) } }
        return out
    }

    static func car(_ whole: String) -> (String?, String?) {
        func count(_ alias: String) -> Int { matches("(?<![a-z0-9£€])(?<![£€] )" + NSRegularExpression.escapedPattern(for: alias) + "(?![a-z0-9]| ?(?:€|£|km|miles))", whole).count }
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
            func near(_ before: [String]) -> Bool { has("(?<![a-z])(?:" + before.map(NSRegularExpression.escapedPattern).joined(separator: "|") + ")[ :|,-]{1,3}(?:" + m.aliases.map(NSRegularExpression.escapedPattern).joined(separator: "|") + ")(?![a-z0-9])", whole) }
            let beside = near(Catalog.makes[m.make]!)
            if Catalog.ordinary.contains(m.name), !beside, !near(["modele", "model", "modell"]) { continue }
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
        let p = "(?<![\\d.,])(\\d[.,]\\d)(?: ?[lt](?![a-z]))? ?((?:puretech|bluehdi|hdi|dci|blue dci|tce|tdi|tsi|tfsi|dig-t|thp|vti|e-?hdi|multijet|multiair|jtdm?|cdti|crdi|ecoboost|tdci|sce|mpi|16v|d-4d|vvt-i|hybrid)[a-z-]*)?(?: ?(\\d{2,3}) ?(?:ch|cv|b?hp|ps|pk)?(?![\\d.,]| ?(?:000|€|£|km|miles)))?"
        for m in matches(p, whole) where !m[2].isEmpty {
            return m[0].trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: ",", with: ".")
        }
        return nil
    }

    static func seller(_ shown: [String], _ folded: [String], _ words: [Words]) -> String? {
        // Réseaux sociaux : « NOM DU COMPTE · Il y a 3 j », « NAME · 3d », « NAME · vor 2 Tagen »
        let ago = "[·•.\\-–] ?(?:(?:il|Il|ll|Il) y a \\d|[Vv]or \\d|\\d+ ?(?:min|h|d|w|Std\\.?|days?|hours?|weeks?|dagen|dag|uur|weken)\\b)"
        for line in shown {
            if let r = line.range(of: ago, options: .regularExpression) {
                let name = tidy(String(line[..<r.lowerBound]))
                if name.count > 2 { return name }
            }
        }
        for (line, f) in zip(shown, folded) where line.count <= 42 {
            for w in words where has("^(?:" + w.sellerLabel + ") ?:? ?[a-z]", f) && !has("garantie|warranty|automati|€|£|\\d{4,}", f) {
                let name = line.replacingOccurrences(of: "^(?:[Vv]endeur|[Vv]endu par|[Ss]eller|[Ss]old by|[Aa]nbieter|[Vv]erkäufer|[Vv]erkauft von|[Vv]erkoper|[Vv]erkocht door|[Aa]angeboden door) ?:? ?", with: "", options: .regularExpression)
                let plain = fold(name)
                if name.count > 3, !["particulier", "professionnel", "pro", "private", "trade", "privat", "privatanbieter", "handler", "handelaar", "garage"].contains(plain), !has("^(?:type|notes|details|info|seit|sinds|kind)", plain) { return name }
            }
        }
        return nil
    }

    static func sellerKind(_ whole: String, _ ad: Listing, _ words: [Words]) -> SellerKind {
        if ad.siren != nil { return .pro }
        if words.contains(where: { has($0.privately, whole) }) { return .particulier }
        let name = ad.seller.map(fold) ?? ""
        if words.contains(where: { has("(?<![a-z])(?:" + $0.tradeName + ")(?![a-z])", name) || has("(?<![a-z])(?:" + $0.trade + ")(?![a-z])", whole) }) { return .pro }
        // Un particulier ne promet ni mois de garantie ni paiement en plusieurs fois.
        return ad.warranties.isEmpty && !ad.hasClue(.installments) ? .inconnu : .pro
    }
}

extension Character {
    var isASCIIDigit: Bool { isASCII && isNumber }
}
