import Foundation

// Lit un document photographié (procès-verbal de contrôle technique, rapport HistoVec, facture, carte grise)
// et le compare à l'annonce. Tacot dit ce qu'il a lu : il ne certifie pas qu'un document est authentique.

/// Un jour du calendrier, sans heure ni fuseau.
struct Day: Codable, Hashable, Comparable {
    var y: Int, m: Int, d: Int
    static func < (a: Day, b: Day) -> Bool { (a.y, a.m, a.d) < (b.y, b.m, b.d) }

    init(_ y: Int, _ m: Int, _ d: Int) { self.y = y; self.m = m; self.d = d }
    init(_ date: Date) {
        let c = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        self.init(c.year ?? 2000, c.month ?? 1, c.day ?? 1)
    }
    var text: String { String(format: "%02d/%02d/%04d", d, m, y) }
    func adding(months: Int) -> Day {
        let t = y * 12 + (m - 1) + months
        return Day(t / 12, t % 12 + 1, min(d, 28))
    }
}

enum DocumentKind: String, Codable {
    case inspection, histovec, invoice, registration, other
    var name: String {
        switch self {
        case .inspection: return "Contrôle technique"
        case .histovec: return "Rapport HistoVec"
        case .invoice: return "Facture"
        case .registration: return "Carte grise"
        case .other: return "Document"
        }
    }
}

struct Reading: Codable, Equatable {
    var day: Day?
    var km: Int
}

struct DocumentFacts: Codable, Equatable {
    var kind: DocumentKind = .other
    var days: [Day] = []
    var readings: [Reading] = []
    var plate: String?
    var vin: String?
    var major = false
    var critical = false
    var works: [String] = []

    var latest: Day? { days.max() }
    var topKm: Int? { readings.map(\.km).max() }
}

enum DocumentReader {
    static func read(_ lines: [String], today: Date = Date()) -> DocumentFacts {
        var out = DocumentFacts()
        let folded = lines.map { Reader.fold(Reader.tidy($0)) }.filter { !$0.isEmpty }
        let whole = folded.joined(separator: "\n")
        let limit = Day(today).adding(months: 1)

        if Reader.has("histovec|historique du vehicule|situation administrative", whole) { out.kind = .histovec }
        else if Reader.has("controle technique|proces[- ]verbal|contre[- ]visite|defaillances?", whole) { out.kind = .inspection }
        else if Reader.has("facture|total ttc|t\\.?v\\.?a|main d'oeuvre", whole) { out.kind = .invoice }
        else if Reader.has("certificat d'immatriculation|carte grise", whole) { out.kind = .registration }

        for f in folded {
            var here: [Day] = []
            for m in Reader.matches("(?<!\\d)(\\d{1,2})[/.-](\\d{1,2})[/.-]((?:19|20)\\d\\d)(?!\\d)", f) {
                guard let d = Int(m[1]), let mo = Int(m[2]), let y = Int(m[3]), (1...31).contains(d), (1...12).contains(mo) else { continue }
                let day = Day(y, mo, d)
                if day <= limit { here.append(day) }
            }
            for day in here where !out.days.contains(day) { out.days.append(day) }
            for m in Reader.matches("(?<![\\d,.])" + Reader.amount + " ?(?:kms?\\b|kilometres)", f) {
                if let n = Reader.number(m[1]), (500...999_999).contains(n) { note(&out, Reading(day: here.first, km: n)) }
            }
            if !Reader.has("km", f), let m = Reader.matches("(?:kilometrage|compteur)[^\\d\\n]{0,20}" + Reader.amount, f).first, let n = Reader.number(m[1]), n >= 500 {
                note(&out, Reading(day: here.first, km: n))
            }
            if out.plate == nil, let m = Reader.matches("(?<![a-z0-9])([a-hj-np-tv-z]{2})[- ]?(\\d{3})[- ]?([a-hj-np-tv-z]{2})(?![a-z0-9])", f).first {
                out.plate = "\(m[1])-\(m[2])-\(m[3])".uppercased()
            }
            if out.vin == nil, let m = Reader.matches("(?<![a-z0-9])([a-hj-npr-z0-9]{17})(?![a-z0-9])", f).first, m[1].contains(where: \.isLetter), m[1].contains(where: \.isASCIIDigit) {
                out.vin = m[1].uppercased()
            }
            if Reader.has("defaillances? critiques?", f), !Reader.has("(?:aucune|sans|0|neant)[^\\n]{0,12}defaillances? critiques?|critiques? ?:? ?(?:0|neant|aucune)", f) { out.critical = true }
            if Reader.has("defaillances? majeures?", f), !Reader.has("(?:aucune|sans|0|neant)[^\\n]{0,12}defaillances? majeures?|majeures? ?:? ?(?:0|neant|aucune)", f) { out.major = true }
            for (name, pattern) in works where !out.works.contains(name) && Reader.has(pattern, f) { out.works.append(name) }
        }
        // Un document à une seule date donne cette date à son kilométrage.
        if out.kind != .histovec, let day = out.latest {
            for i in out.readings.indices where out.readings[i].day == nil { out.readings[i].day = day }
        }
        return out
    }

    private static func note(_ out: inout DocumentFacts, _ r: Reading) {
        if !out.readings.contains(r) { out.readings.append(r) }
    }

    private static let works: [(String, String)] = [
        ("courroie ou kit de distribution", "(?:courroie|kit|chaine)[^\\n]{0,16}distribution"), ("pompe à eau", "pompe a eau"),
        ("vidange du moteur", "vidange(?![^\\n]{0,20}boite)|huile moteur"), ("vidange de la boîte", "vidange[^\\n]{0,20}boite|huile[^\\n]{0,8}boite"),
        ("embrayage", "embrayage|volant (?:moteur|bi)"), ("freins", "plaquettes|disques? de frein"), ("pneus", "pneus?\\b|pneumatiques?"),
        ("amortisseurs", "amortisseurs?"), ("batterie", "batterie"), ("turbo", "turbo"), ("injecteurs", "injecteurs?"), ("rotules", "rotules?|biellettes?"),
    ]
}
