import Foundation

// TACOT : ce que l'on sait d'une annonce, et d'où on le sait.
// Rien ici ne dépend de l'écran : ces fichiers se testent sur un Mac comme sous Linux (Tests/main.swift).

enum Fuel: String, Codable, CaseIterable {
    case essence, diesel, hybride, electrique, gpl

    var name: String {
        switch self {
        case .essence: return tr("Essence")
        case .diesel: return tr("Diesel")
        case .hybride: return tr("Hybride")
        case .electrique: return tr("Électrique")
        case .gpl: return tr("GPL")
        }
    }
}

enum Gearbox: String, Codable, CaseIterable {
    case automatique, manuelle
    var name: String { self == .automatique ? tr("Automatique") : tr("Manuelle") }
}

enum SellerKind: String, Codable, CaseIterable {
    case pro, particulier, inconnu
    var name: String {
        switch self {
        case .pro: return tr("Professionnel")
        case .particulier: return tr("Particulier")
        case .inconnu: return tr("Non précisé")
        }
    }
}

/// Une valeur lue dans l'annonce, avec la phrase exacte où elle a été lue.
struct Mention<Value: Codable & Equatable>: Codable, Equatable {
    var value: Value
    var quote: String
}

/// Ce que l'annonce dit sans chiffre : une tournure repérée, avec sa phrase.
enum Clue: String, Codable, CaseIterable {
    case installments, onlyMessages, urgency, inspection, noInspection, asIs, paperwork, export, invoices, engineReplaced, imported, damaged, onBehalf, noWarranty, finance, deposit
}

struct ClueHit: Codable, Equatable {
    var clue: Clue
    var quote: String
}

enum ProofState: String, Codable { case asked, received, refused }

/// Une preuve demandée au vendeur. `facts` : ce que Tacot a lu dans le document photographié.
struct ProofRecord: Codable, Equatable {
    var state: ProofState = .asked
    var facts: DocumentFacts?
}

enum VisitAnswer: String, Codable { case ok, problem }

struct Listing: Codable, Identifiable, Equatable {
    var id = UUID()
    var added = Date()
    var text = ""
    /// Le pays de la voiture, et la langue dans laquelle l'annonce est écrite. Les distances sont dans l'unité de ce pays.
    var land = Land.fr
    var tongue = Lang.fr
    var platform: String?
    var make: String?
    var model: String?
    var trim: String?
    var years: [Mention<Int>] = []
    var kms: [Mention<Int>] = []
    var prices: [Mention<Int>] = []
    var fuels: [Mention<Fuel>] = []
    var gearboxes: [Mention<Gearbox>] = []
    var warranties: [Mention<Int>] = []
    var deposits: [Mention<Int>] = []
    var clues: [ClueHit] = []
    var seller: String?
    var sellerKind: SellerKind = .inconnu
    /// Le numéro officiel de l'entreprise : SIREN, Companies House, numéro BCE, HRB ou numéro de TVA.
    var siren: String?
    var plate: String?
    /// Les valeurs corrigées à la main passent avant celles lues dans l'annonce.
    var fixedYear: Int?
    var fixedKm: Int?
    var fixedPrice: Int?
    var fixedFuel: Fuel?
    var fixedGearbox: Gearbox?
    /// Prix demandés pour des voitures comparables, relevés par l'utilisateur.
    var comparables: [Int] = []
    var proofs: [String: ProofRecord] = [:]
    /// Ce qui a été lu sur un RIB ou dans des messages qui parlent d'argent.
    var payment: PaymentFacts?
    /// Ce que l'annonce affichait à chaque capture, de la plus ancienne à la plus récente. Vide tant qu'elle n'a pas été reprise.
    var history: [Snapshot] = []
    var visit: [String: VisitAnswer] = [:]
    /// Les captures d'écran gardées avec l'annonce (noms de fichiers).
    var images: [String] = []
    /// Une annonce d'exemple : inventée, ouverte en entier, jamais comptée.
    var sample = false

    var year: Int? { fixedYear ?? years.first?.value }
    var km: Int? { fixedKm ?? kms.first?.value }
    var price: Int? { fixedPrice ?? prices.first?.value }
    /// Le carburant n'est connu que si l'annonce n'en donne qu'un.
    var fuel: Fuel? { fixedFuel ?? (Set(fuels.map(\.value)).count == 1 ? fuels.first?.value : nil) }
    var gearbox: Gearbox? { fixedGearbox ?? (Set(gearboxes.map(\.value)).count == 1 ? gearboxes.first?.value : nil) }

    var carName: String {
        let name = [make.map { Catalog.shown(make: $0, in: land) }, model.map(Catalog.shown)].compactMap { $0 }.joined(separator: " ")
        return name.isEmpty ? tr("Voiture à identifier") : name
    }
    var hasClue: (Clue) -> Bool { { c in clues.contains { $0.clue == c } } }
    func quote(_ clue: Clue) -> String? { clues.first { $0.clue == clue }?.quote }
}

// MARK: - Écriture des nombres

enum Say {
    static func months(_ n: Int) -> String { n == 1 ? tr("1 mois") : tr("{0} mois", n) }
    /// 158000 → « 158 000 » en français (espace insécable fine), « 158,000 » en anglais, « 158.000 » en allemand et en néerlandais.
    static func number(_ n: Int) -> String {
        let gap = [Lang.fr: "\u{202F}", .en: ","][Lang.current] ?? "."
        var out = "", digits = String(abs(n))
        while digits.count > 3 {
            out = gap + digits.suffix(3) + out
            digits.removeLast(3)
        }
        return (n < 0 ? "−" : "") + digits + out
    }
    /// Le montant, dans la monnaie du pays de l'annonce et avec l'usage de la langue courante : « 5 200 € », « £5,200 », « € 5.200 ».
    static func money(_ n: Int, _ land: Land) -> String {
        switch Lang.current {
        case .en: return land.currency + number(n)
        case .nl: return land.currency + "\u{00A0}" + number(n)
        case .fr, .de: return number(n) + "\u{00A0}" + land.currency
        }
    }
    static func distance(_ n: Int, _ land: Land) -> String { number(n) + "\u{00A0}" + unit(land) }
    static func unit(_ land: Land) -> String { land.miles ? tr("miles") : "km" }
    /// Zéro est au singulier en français, au pluriel ailleurs.
    static func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \((Lang.current == .fr ? n < 2 : n == 1) ? one : many)" }
    /// « a, b et c »
    static func list(_ items: [String], _ last: String? = nil) -> String {
        guard items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " \(last ?? tr("et")) " + items[items.count - 1]
    }
    /// 32 → « 3,2 », ou « 3.2 » en anglais
    static func tenth(_ n: Int) -> String { n % 10 == 0 ? "\(n / 10)" : "\(n / 10)\(Lang.current == .en ? "." : ",")\(n % 10)" }
    /// « texte » en français, “text” ailleurs.
    static func quote(_ s: String) -> String {
        switch Lang.current {
        case .fr: return "« \(s) »"
        case .en, .nl: return "“\(s)”"
        case .de: return "„\(s)“"
        }
    }
}
