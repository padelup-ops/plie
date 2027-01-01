import Foundation

// Lit un document photographié (contrôle technique, historique officiel, facture, carte grise), dans les quatre langues,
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
    /// « 03/12/2026 », ou « 03.12.2026 » en allemand.
    var text: String { String(format: Lang.current == .de ? "%02d.%02d.%04d" : "%02d/%02d/%04d", d, m, y) }
    func adding(months: Int) -> Day {
        let t = y * 12 + (m - 1) + months
        return Day(t / 12, t % 12 + 1, min(d, 28))
    }
}

enum DocumentKind: String, Codable {
    case inspection, histovec, invoice, registration, other
    /// Le nom du document, dans le pays de la voiture.
    func name(in land: Land) -> String {
        switch self {
        case .inspection: return Law.of(land).inspectionName
        case .histovec: return Law.of(land).historyName ?? tr("Historique du véhicule")
        case .invoice: return tr("Facture")
        case .registration: return Law.of(land).registrationName
        case .other: return tr("Document")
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
    /// Le jour du contrôle, quand le document le nomme.
    var tested: Day?
    /// Valable jusqu'à ce jour, quand le document le dit.
    var until: Day?
    /// Le Car-Pass belge dit si un contrôle après accident reste à faire, et si la voiture a été importée d'occasion.
    var accidentCheck: Bool?
    var imported: Bool?
    /// Le rapport allemand note un compteur « nicht plausibel ».
    var counterDoubt: Bool?

    var latest: Day? { tested ?? days.max() }
    var topKm: Int? { readings.map(\.km).max() }
}

enum DocumentReader {
    static func read(_ lines: [String], land: Land = .fr, today: Date = Date()) -> DocumentFacts {
        var out = DocumentFacts()
        let folded = lines.map { Reader.fold(Reader.tidy($0)) }.filter { !$0.isEmpty }
        let whole = folded.joined(separator: "\n")
        let limit = Day(today).adding(months: 1)

        for (kind, pattern) in kinds where Reader.has(pattern, whole) { out.kind = kind; break }

        var current: Day?
        /// Un historique garde les échecs passés : seul le dernier contrôle dit l'état de la voiture, et un nouveau passage réussi l'efface.
        var passed: Set<Day> = []
        // « Mileage » et « Kilometerstand » sont parfois seuls sur leur ligne : le nombre est sur la suivante.
        for (i, f) in folded.enumerated() {
            let here = days(f).filter { $0 <= limit }
            // Les certificats écrivent souvent l'intitulé, puis la valeur sur la ligne suivante.
            let above = i > 0 && days(folded[i - 1]).isEmpty ? folded[i - 1] : "", below = i + 1 < folded.count ? folded[i + 1] : ""
            if let day = here.first, Reader.has(testDate, f) || Reader.has(testDate, above) {
                current = day
                out.tested = max(out.tested ?? day, day)
                if !out.days.contains(day) { out.days.append(day) }
            } else if !Reader.has(dueDate, f), !Reader.has(dueDate, above) {
                for day in here where !out.days.contains(day) { out.days.append(day) }
            }
            if Reader.has(validity, f) || Reader.has(validity, above), let day = days(f).last { out.until = max(out.until ?? day, day) }
            let before = out.readings.count
            for m in Reader.matches("(?<![\\d,.])" + Reader.amount(land) + " ?" + Reader.distanceUnit(land), f) {
                if let n = Reader.number(m[1]), (500...999_999).contains(n) { note(&out, Reading(day: here.first ?? current, km: n)) }
            }
            // Le tableau « Km / Date » du Car-Pass : un nombre et une date, sans unité.
            if land == .be, out.kind == .histovec, let day = here.first, let n = Reader.matches("^" + Reader.amount(land) + "(?: km)? ?\\|? ?\\d{1,2}[/.-]", f).first.flatMap({ Reader.number($0[1]) }), (500...999_999).contains(n) {
                note(&out, Reading(day: day, km: n))
            }
            if land == .be, let m = Reader.matches("(?:controle apres accident|keuring na ongeval)[^\\n:]*:? ?\\|? ?(oui|ja|non|nee|neen)(?![a-z])", f + " " + below).first { out.accidentCheck = ["oui", "ja"].contains(m[1]) }
            if land == .be, Reader.has("importe d'occasion|(?:als )?tweedehands(?:voertuig)? ingevoerd|tweedehands geimporteerd", f) { out.imported = true }
            if land == .de, Reader.has("nicht plausibel|unplausibel", f) { out.counterDoubt = true }
            // Une voiture britannique importée compte parfois en kilomètres.
            if land.miles {
                for m in Reader.matches("(?<![\\d,.])" + Reader.amount(land) + " ?" + Reader.distanceUnit(.fr), f) {
                    if let n = Reader.number(m[1]), (500...999_999).contains(n) { note(&out, Reading(day: here.first ?? current, km: Int((Double(n) / 1.609).rounded()))) }
                }
            }
            if out.readings.count == before, Reader.has(counter, f) {
                let found = Reader.matches("(?:" + counter + ")[^\\d\\n]{0,24}" + Reader.amount(land) + "(?![\\d/.-])", f).first ?? Reader.matches("^" + Reader.amount(land) + "$", below).first
                if let n = found.flatMap({ Reader.number($0[1]) }), (500...999_999).contains(n) { note(&out, Reading(day: here.first ?? current, km: n)) }
            }
            if out.plate == nil { out.plate = Reader.plate(f, land) ?? (Reader.has(plateLabel, f) ? Reader.plate("plate kennzeichen immat " + below, land) : nil) }
            if out.vin == nil, let m = Reader.matches("(?<![a-z0-9])([a-hj-npr-z0-9]{17})(?![a-z0-9])", f).first, m[1].contains(where: \.isLetter), m[1].contains(where: \.isASCIIDigit) {
                out.vin = m[1].uppercased()
            }
            if out.kind == .histovec, let day = current, Reader.has("^pass(?:ed| with defects)?$", f) { passed.insert(day) }
            let old = out.kind == .histovec && current.map { $0 != out.tested || passed.contains($0) } ?? false
            let nothing = old || Reader.has("^(?:neant|aucune?|none|nil|keine?|ohne|geen|/|-)\\b", below)
            if Reader.has(critical, f), !nothing, !Reader.has(none(critical), f) { out.critical = true }
            if Reader.has(major, f), !nothing, !Reader.has(none(major), f) { out.major = true }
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

    private static let kinds: [(DocumentKind, String)] = [
        (.histovec, "histovec|historique du vehicule|situation administrative|car-?pass|mot history|check the mot history|mot test history"),
        (.inspection, "controle technique|proces[- ]verbal|contre[- ]visite|defaillances?|mot test (?:certificate|number)|refusal of an mot|prufbericht|untersuchungsbericht|erhebliche mangel|technische keuring|keuringsbewijs|keuringsattest|autokeuring|certificat de visite"),
        (.invoice, "facture|factuur|total ttc|t\\.?v\\.?a|main d'oeuvre|(?<![a-z])(?:invoice|vat|labour|rechnung|mwst|arbeitslohn|btw|werkuren)(?![a-z])"),
        (.registration, "certificat d'immatriculation|carte grise|v5c|registration certificate|registered keeper|zulassungsbescheinigung|fahrzeugbrief|fahrzeugschein|kentekenbewijs|inschrijvingsbewijs"),
        // Une facture de garage cite souvent le contrôle : ces mots seuls passent après les autres.
        (.inspection, "hauptuntersuchung|(?<![a-z])(?:hu|tuv)(?![a-z])|mot (?:expiry|expires|valid|pass)"),
    ]
    private static let testDate = "date (?:du controle|de la visite|of (?:the )?test|tested)|test date|datum der (?:haupt)?untersuchung|prufdatum|untersucht am|(?:datum|tag) der hu|datum van de (?:keuring|controle)|keuringsdatum"
    /// Une échéance n'est pas le jour du contrôle.
    private static let dueDate = "expir|valable|validite|limite|prochaine?|gultig|geldig|verval|(?<![a-z])(?:next|due|until)(?![a-z])|nachste|volgende"
    private static let validity = "expiry date|valid until|mot expires|valable jusqu|limite de validite|gultig bis|geldig tot|nachste hauptuntersuchung|nachste hu"
    private static let plateLabel = "immatriculation|registration number|kennzeichen|nummerplaat|kenteken|plaque"
    private static let counter = "kilometrage|compteur|mileage|odometer|kilometerstand|km-?stand|laufleistung|tellerstand"
    /// Les défauts les plus graves : « critique », « dangerous », « gefährlicher Mangel », « code 2 ».
    private static let critical = "defaillances? critiques?|dangerous defects?|do not drive until|gefahrliche[rn]? mangel|verkehrsgefahrdende?[rn]? mangel|verkehrsunsicher|gevaarlijke gebreken"
    private static let major = "defaillances? majeures?|major defects?|repair immediately \\(major|erhebliche[rn]? mangel|(?:grote|ernstige) gebreken"
    private static func none(_ what: String) -> String {
        "(?:aucune?|sans|0|neant|no|none|nil|keine?|ohne|geen|zonder)[^\\n]{0,12}(?:" + what + ")|(?:" + what + ")(?: \\([a-z ]+\\))? ?:? ?(?:0|neant|aucune?|none|nil|no|keine?|geen)(?![a-z])"
    }

    private static let months: [[String]] = [["jan"], ["feb", "fev"], ["mar", "mrt", "maa"], ["apr", "avr"], ["may", "mai", "mei"], ["jun", "juin"], ["jul", "juil"], ["aug", "aou"], ["sep"], ["oct", "okt"], ["nov"], ["dec", "dez"]]

    /// Les dates d'une ligne : « 14/02/2026 », « 14.02.2026 », « 14 February 2026 », « 2026-02-14 ».
    static func days(_ f: String) -> [Day] {
        var out: [Day] = []
        func add(_ y: Int?, _ m: Int?, _ d: Int?) {
            guard let y, let m, let d, (1...12).contains(m), (1...31).contains(d) else { return }
            out.append(Day(y, m, d))
        }
        for m in Reader.matches("(?<!\\d)(\\d{1,2})[/.-](\\d{1,2})[/.-]((?:19|20)\\d\\d)(?!\\d)", f) { add(Int(m[3]), Int(m[2]), Int(m[1])) }
        for m in Reader.matches("(?<!\\d)((?:19|20)\\d\\d)-(\\d\\d)-(\\d\\d)(?!\\d)", f) { add(Int(m[1]), Int(m[2]), Int(m[3])) }
        for m in Reader.matches("(?<!\\d)(\\d{1,2})(?:er|st|nd|rd|th)?\\.? ([a-z]{3,9})\\.? ((?:19|20)\\d\\d)(?!\\d)", f) { add(Int(m[3]), months.firstIndex { $0.contains { m[2].hasPrefix($0) } }.map { $0 + 1 }, Int(m[1])) }
        return out
    }

    private static let works: [(String, String)] = [
        ("courroie ou kit de distribution", "(?:courroie|kit|chaine)[^\\n]{0,16}distribution|(?:timing|cam) ?(?:belt|chain)|wet belt|zahnriemen|steuerkette|distributie"),
        ("pompe à eau", "pompe a eau|water ?pump|wasserpumpe|waterpomp"),
        ("vidange du moteur", "vidange(?![^\\n]{0,20}boite)|huile moteur|engine oil|oil (?:change|filter|service|and filter)|olwechsel|motorol|motorolie|olieverversing|oliefilter|olfilter"),
        ("vidange de la boîte", "vidange[^\\n]{0,20}boite|huile[^\\n]{0,8}boite|(?:gearbox|transmission) (?:oil|fluid|service)|getriebeol|(?:versnellings)?bakolie"),
        ("embrayage", "embrayage|volant (?:moteur|bi)|clutch|flywheel|kupplung|schwungrad|koppeling|vliegwiel"),
        ("freins", "plaquettes|disques? de frein|brake (?:pads?|discs?)|bremsbelage|bremsscheiben?|remblokken|remschijven"),
        ("pneus", "pneus?\\b|pneumatiques?|tyres?(?![a-z])|reifen|banden"),
        ("amortisseurs", "amortisseurs?|shock absorbers?|stossdampfer|schokdempers?|schokbrekers?"),
        ("batterie", "batterie|(?<![a-z])battery|accu(?![a-z])"), ("turbo", "turbo"),
        ("injecteurs", "injecteurs?|injectors?|einspritzdusen?|injektor(?:en)?|verstuivers?"),
        ("rotules", "rotules?|biellettes?|ball joints?|drop links?|traggelenke?|koppelstangen?|spurstangen?|fuseekogels?|draagarm"),
    ]
    /// Le nom des travaux, dans la langue courante. Les noms français sont gardés avec l'annonce.
    static func work(_ name: String) -> String {
        [works[0].0: tr("courroie ou kit de distribution"), works[1].0: tr("pompe à eau"), works[2].0: tr("vidange du moteur"), works[3].0: tr("vidange de la boîte"), works[4].0: tr("embrayage"), works[5].0: tr("freins"),
         works[6].0: tr("pneus"), works[7].0: tr("amortisseurs"), works[8].0: tr("batterie"), works[9].0: tr("turbo"), works[10].0: tr("injecteurs"), works[11].0: tr("rotules")][name] ?? name
    }
}
