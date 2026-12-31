import Foundation

// TACOT : ce que l'on sait d'une annonce, et d'où on le sait.
// Rien ici ne dépend de l'écran : ces fichiers se testent sur un Mac comme sous Linux (Tests/main.swift).

enum Fuel: String, Codable, CaseIterable {
    case essence, diesel, hybride, electrique, gpl

    var name: String {
        switch self {
        case .essence: return "Essence"
        case .diesel: return "Diesel"
        case .hybride: return "Hybride"
        case .electrique: return "Électrique"
        case .gpl: return "GPL"
        }
    }
}

enum Gearbox: String, Codable, CaseIterable {
    case automatique, manuelle
    var name: String { self == .automatique ? "Automatique" : "Manuelle" }
}

enum SellerKind: String, Codable, CaseIterable {
    case pro, particulier, inconnu
    var name: String {
        switch self {
        case .pro: return "Professionnel"
        case .particulier: return "Particulier"
        case .inconnu: return "Non précisé"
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
    case installments, onlyMessages, urgency, inspection, noInspection, asIs, paperwork, export, invoices, engineReplaced, imported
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
        let name = [make, model].compactMap { $0 }.joined(separator: " ")
        return name.isEmpty ? "Voiture à identifier" : name
    }
    var hasClue: (Clue) -> Bool { { c in clues.contains { $0.clue == c } } }
    func quote(_ clue: Clue) -> String? { clues.first { $0.clue == clue }?.quote }
}

// MARK: - Écriture des nombres

enum Say {
    /// 158000 → « 158 000 » (espace insécable fine).
    static func number(_ n: Int) -> String {
        var out = "", digits = String(abs(n))
        while digits.count > 3 {
            out = "\u{202F}" + digits.suffix(3) + out
            digits.removeLast(3)
        }
        return (n < 0 ? "−" : "") + digits + out
    }
    static func euros(_ n: Int) -> String { number(n) + "\u{00A0}€" }
    static func km(_ n: Int) -> String { number(n) + "\u{00A0}km" }
    static func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n) \(n > 1 ? many : one)" }
    /// « a, b et c »
    static func list(_ items: [String], _ last: String = "et") -> String {
        guard items.count > 1 else { return items.first ?? "" }
        return items.dropLast().joined(separator: ", ") + " \(last) " + items[items.count - 1]
    }
    /// 32 → « 3,2 »
    static func tenth(_ n: Int) -> String { n % 10 == 0 ? "\(n / 10)" : "\(n / 10),\(n % 10)" }
}
