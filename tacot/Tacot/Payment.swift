import Foundation

// Avant de payer : lit un RIB, ou des messages qui parlent d'argent. Rien n'est envoyé.
// D'un IBAN, Tacot ne garde que les quatre premiers et les quatre derniers caractères : assez pour voir qu'il a changé.

struct Account: Codable, Hashable {
    /// « FR76 » : le pays, puis la clé de contrôle.
    var start: String
    var end: String
    var country: String { String(start.prefix(2)) }
    var text: String { "\(start) … \(end)" }
}

/// Une façon de payer difficile à récupérer, ou une demande qui doit alerter.
enum MoneyAsk: String, Codable, CaseIterable {
    case coupon, cash, crypto, newAccount, deposit, friends, fees, link
}

struct MoneyHit: Codable, Equatable {
    var ask: MoneyAsk
    var quote: String
}

struct PaymentFacts: Codable, Equatable {
    var accounts: [Account] = []
    /// Un IBAN lu, mais dont la clé de contrôle est fausse.
    var broken = false
    var holder: String?
    var asks: [MoneyHit] = []

    var isEmpty: Bool { accounts.isEmpty && !broken && holder == nil && asks.isEmpty }

    /// Ajoute une nouvelle lecture. Un IBAN différent s'ajoute au premier : c'est ce changement qui compte.
    mutating func add(_ new: PaymentFacts) {
        for a in new.accounts where !accounts.contains(a) { accounts.append(a) }
        for h in new.asks where !asks.contains(where: { $0.ask == h.ask }) { asks.append(h) }
        broken = accounts.isEmpty && (broken || new.broken)
        holder = new.holder ?? holder
    }
}

enum PaymentReader {
    /// La longueur d'un IBAN, fixée pour chaque pays de la zone SEPA.
    static let lengths = ["AD": 24, "AT": 20, "BE": 16, "BG": 22, "CH": 21, "CY": 28, "CZ": 24, "DE": 22, "DK": 18, "EE": 20, "ES": 24, "FI": 18, "FR": 27, "GB": 22,
                          "GI": 23, "GR": 27, "HR": 21, "HU": 28, "IE": 22, "IS": 26, "IT": 27, "LI": 21, "LT": 20, "LU": 20, "LV": 21, "MC": 27, "MT": 31, "NL": 18,
                          "NO": 15, "PL": 28, "PT": 25, "RO": 24, "SE": 24, "SI": 19, "SK": 24, "SM": 27, "VA": 22]
    static let countries = ["AD": "Andorre", "AT": "Autriche", "BE": "Belgique", "BG": "Bulgarie", "CH": "Suisse", "CY": "Chypre", "CZ": "Tchéquie", "DE": "Allemagne",
                            "DK": "Danemark", "EE": "Estonie", "ES": "Espagne", "FI": "Finlande", "FR": "France", "GB": "Royaume-Uni", "GI": "Gibraltar", "GR": "Grèce",
                            "HR": "Croatie", "HU": "Hongrie", "IE": "Irlande", "IS": "Islande", "IT": "Italie", "LI": "Liechtenstein", "LT": "Lituanie", "LU": "Luxembourg",
                            "LV": "Lettonie", "MC": "Monaco", "MT": "Malte", "NL": "Pays-Bas", "NO": "Norvège", "PL": "Pologne", "PT": "Portugal", "RO": "Roumanie",
                            "SE": "Suède", "SI": "Slovénie", "SK": "Slovaquie", "SM": "Saint-Marin", "VA": "Vatican"]

    static func read(_ lines: [String]) -> PaymentFacts {
        var out = PaymentFacts()
        let shown = lines.map(Reader.tidy).filter { !$0.isEmpty }, folded = shown.map(Reader.fold)
        for i in folded.indices {
            // Un IBAN peut continuer sur la ligne suivante.
            let next = i + 1 < folded.count ? folded[i + 1] : ""
            for (iban, sure) in ibans(folded[i], next) {
                if valid(iban) {
                    let a = Account(start: String(iban.prefix(4)), end: String(iban.suffix(4)))
                    if !out.accounts.contains(a) { out.accounts.append(a) }
                } else if sure { out.broken = true }
            }
            if out.holder == nil, let m = Reader.matches("(?:titulaire(?: du compte)?|beneficiaire|nom du compte|compte au nom de|account holder)(?: ?\\(?s?\\)?)? ?[:|-]? ?(.*)$", folded[i]).first {
                let here = tail(shown[i], m[1])
                if name(here) { out.holder = here } else if m[1].isEmpty, i + 1 < shown.count, name(shown[i + 1]) { out.holder = shown[i + 1] }
            }
        }
        // Dans une conversation, une phrase passe souvent à la ligne : les demandes se cherchent dans le texte entier.
        let whole = folded.joined(separator: " ") as NSString
        var starts: [Int] = [], at = 0
        for f in folded { starts.append(at); at += (f as NSString).length + 1 }
        for (ask, pattern) in patterns {
            guard let hit = (try? NSRegularExpression(pattern: pattern))?.firstMatch(in: whole as String, range: NSRange(location: 0, length: whole.length))?.range else { continue }
            let lines = shown.indices.filter { starts[$0] < hit.location + hit.length && starts[$0] + (folded[$0] as NSString).length > hit.location }
            out.asks.append(MoneyHit(ask: ask, quote: lines.map { shown[$0] }.joined(separator: " ")))
        }
        if !out.accounts.isEmpty { out.broken = false }
        return out
    }

    /// Les suites qui ont la forme d'un IBAN. `sure` : la ligne en contient un entier, même si sa clé est fausse.
    private static func ibans(_ line: String, _ next: String) -> [(String, Bool)] {
        let ns = line as NSString
        guard let re = try? NSRegularExpression(pattern: "(?<![a-z0-9])[a-z]{2} ?[0-9oil]{2}(?=[ |.-]{0,3}[a-z0-9])") else { return [] }
        return re.matches(in: line, range: NSRange(location: 0, length: ns.length)).compactMap { m in
            let rest = ns.substring(from: m.range.location)
            let country = rest.prefix(2).uppercased()
            guard let length = lengths[country] else { return nil }
            func pack(_ s: String) -> String { String(s.uppercased().filter { $0.isASCII && ($0.isLetter || $0.isNumber) }) }
            let alone = pack(rest), whole = alone.count >= length ? alone : alone + pack(next)
            guard whole.count >= length else { return nil }
            let iban = String(whole.prefix(length))
            let digits = iban.filter(\.isNumber).count
            let sure = alone.count >= length && (Reader.has("iban", line) || alone.count == length) && digits >= length / 2
            // Un O lu pour un 0, un I pour un 1 : on essaie la lecture la plus probable avant de conclure.
            if !valid(iban) {
                let mended = String(iban.prefix(2)) + iban.dropFirst(2).map { $0 == "O" ? "0" : $0 == "I" || $0 == "L" ? "1" : String($0) }.joined()
                if valid(mended) { return (mended, sure) }
            }
            return (iban, sure)
        }
    }

    /// La clé de contrôle d'un IBAN (norme ISO 13616) : le reste de la division par 97 doit être 1.
    static func valid(_ iban: String) -> Bool {
        guard let length = lengths[String(iban.prefix(2))], iban.count == length, iban.dropFirst(2).prefix(2).allSatisfy(\.isASCIIDigit) else { return false }
        var rest = 0
        for c in iban.dropFirst(4) + iban.prefix(4) {
            guard let n = Int(String(c), radix: 36) else { return false }
            rest = (rest * (n > 9 ? 100 : 10) + n) % 97
        }
        return rest == 1
    }

    /// La fin d'une ligne telle qu'elle est écrite, à partir de sa forme simplifiée.
    private static func tail(_ line: String, _ folded: String) -> String {
        guard !folded.isEmpty else { return "" }
        return Reader.tidy(String(line.suffix(min(folded.count, line.count))))
    }

    private static func name(_ s: String) -> Bool {
        let f = Reader.fold(s)
        return s.count >= 4 && s.count <= 60 && !Reader.has("\\d{3}|iban|bic|banque|compte|code|virement", f) && f.contains(where: \.isLetter)
    }

    /// Le nom du compte et celui du vendeur ont-ils un mot en commun ? `nil` : on ne peut pas comparer.
    static func sameName(_ holder: String, _ seller: String) -> Bool? {
        let common: Set<String> = ["sarl", "sasu", "eurl", "auto", "autos", "automobile", "automobiles", "garage", "monsieur", "madame", "mme", "mlle", "les", "des", "the", "cars", "car", "motors", "vendeur"]
        func words(_ s: String) -> Set<String> { Set(Reader.fold(s).split { !$0.isLetter && !$0.isNumber }.map(String.init).filter { $0.count > 2 && !common.contains($0) }) }
        let a = words(holder), b = words(seller)
        guard !a.isEmpty, !b.isEmpty else { return nil }
        return !a.isDisjoint(with: b)
    }

    private static let patterns: [(MoneyAsk, String)] = [
        (.coupon, "(?<![a-z])(?:pcs|transcash|neosurf|toneo|paysafe ?card)(?![a-z])|(?:coupon|ticket)s? (?:de )?(?:recharge|prepaye|premium)|code de recharge"),
        (.cash, "western ?union|money ?gram|(?<![a-z])ria money|mandat (?:cash|postal|compte)"),
        (.crypto, "(?<![a-z])(?:bitcoins?|btc|usdt|ethereum|crypto(?:monnaies?|s)?)(?![a-z])"),
        (.newAccount, "(?:nouveau|autre|changement (?:de|du)|changer (?:de|le)) (?:rib|iban|compte)|(?:rib|iban|compte) (?:de|du|au nom de) (?:ma |mon |mes )?(?:femme|mari|frere|soeur|mere|pere|cousine?|amie?|comptable|associee?|collegue|patron)|(?:rib|iban)[^\\n]{0,20}(?:bloque|ne (?:marche|fonctionne))"),
        // « Je ne verse pas d'acompte » : c'est l'acheteur qui parle, souvent avec le message de Tacot.
        (.deposit, "(?<!pas d')(?<!plus d')(?<!aucun )(?<!sans )(?<!ni )(?:acompte|arrhes)|(?:verse[zr]?|envoye[zr]?|vire[zr]?|bloque[zr]?)[^\\n]{0,40}pour (?:la |le |vous la |te la )?(?:garder|bloquer|reserver)"),
        (.friends, "paypal[^\\n]{0,30}(?:proches?|amis?|famille)|entre proches"),
        (.fees, "frais (?:de |d')?(?:livraison|transport|dossier|douane|reservation|transitaire|assurance)|transporteur[^\\n]{0,40}(?:payer|regler|virement)"),
        (.link, "(?:clique[zr]?|appuye[zr]?) (?:sur )?(?:le|ce|ici|mon) ?lien|lien (?:de paiement|securise|pour (?:payer|recevoir))"),
    ]
}
