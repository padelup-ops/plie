import Foundation

/// Un trimestre d'indice : « 2e trimestre 2026 ».
public struct Quarter: Hashable, Comparable, Codable, Sendable {
    public let year: Int
    public let number: Int

    public init?(_ year: Int, _ number: Int) {
        guard (1...4).contains(number) else { return nil }
        self.init(unchecked: year, number)
    }

    init(unchecked year: Int, _ number: Int) {
        self.year = year
        self.number = number
    }

    /// Lit « 2026-T2 ».
    init?(code: String) {
        let parts = code.components(separatedBy: "-T")
        guard parts.count == 2, let year = Int(parts[0]), let number = Int(parts[1]) else { return nil }
        self.init(year, number)
    }

    public func adding(years: Int) -> Quarter { Quarter(unchecked: year + years, number) }

    public var text: String { "\(number == 1 ? "1er" : "\(number)e") trimestre \(year)" }

    public static func < (a: Quarter, b: Quarter) -> Bool { (a.year, a.number) < (b.year, b.number) }
}

/// Une valeur de l'IRL, en centièmes : 148,37 = 14 837.
public struct IndexValue: Hashable, Codable, Sendable {
    public let hundredths: Int

    public init?(hundredths: Int) {
        guard hundredths > 0 else { return nil }
        self.hundredths = hundredths
    }

    /// Lit « 148,37 », « 148.37 » ou « 148 », pour la saisie à la main.
    public init?(_ text: String) {
        let parts = text.trimmed.replacingOccurrences(of: ",", with: ".").split(separator: ".", omittingEmptySubsequences: false)
        let digits = parts.allSatisfy { !$0.isEmpty && $0.allSatisfy { $0.isASCII && $0.isNumber } }
        guard digits, parts.count == 1 || parts.count == 2, parts[0].count <= 4, let whole = Int(parts[0]) else { return nil }
        let decimals = parts.count == 2 ? String(parts[1]) : ""
        guard decimals.count <= 2,
              let fraction = Int(decimals.padding(toLength: 2, withPad: "0", startingAt: 0)) else { return nil }
        self.init(hundredths: whole * 100 + fraction)
    }

    public var text: String { String(format: "%d,%02d", hundredths / 100, hundredths % 100) }
}

/// Où se trouve le logement : l'Insee publie trois indices différents, et l'interdiction liée au DPE n'a pas la même date partout.
public enum Zone: String, Codable, CaseIterable, Sendable {
    case metropole, corse, outreMer

    /// La zone d'après le code postal : 20 pour la Corse, 971 à 974 et 976 pour les départements d'outre-mer.
    public init(postalCode: String) {
        let code = postalCode.trimmed
        if code.hasPrefix("20") {
            self = .corse
        } else if ["971", "972", "973", "974", "976"].contains(where: code.hasPrefix) {
            self = .outreMer
        } else {
            self = .metropole
        }
    }
}

/// Le tableau des indices livré avec l'app.
public struct RentIndexTable: Sendable {
    /// Le jour où les valeurs ont été relevées à l'Insee.
    public let updatedOn: Day
    private let values: [Zone: [Quarter: IndexValue]]

    public enum Problem: Error, Equatable { case missingZone(Zone), unreadable(String) }

    public init(json: Data) throws {
        struct File: Decodable {
            let releveLe: Day
            let indices: [String: [String: String]]
        }
        let file = try JSONDecoder().decode(File.self, from: json)
        var values: [Zone: [Quarter: IndexValue]] = [:]
        for zone in Zone.allCases {
            guard let list = file.indices[zone.rawValue], !list.isEmpty else { throw Problem.missingZone(zone) }
            for (code, text) in list {
                guard let quarter = Quarter(code: code), let value = IndexValue(text) else {
                    throw Problem.unreadable("\(zone.rawValue) \(code) \(text)")
                }
                values[zone, default: [:]][quarter] = value
            }
        }
        updatedOn = file.releveLe
        self.values = values
    }

    /// Un fichier illisible arrête l'app tout de suite : les tests le voient avant tout le monde.
    public static let bundled: RentIndexTable = {
        do {
            guard let url = Bundle.module.url(forResource: "irl", withExtension: "json") else { fatalError("irl.json est introuvable") }
            return try RentIndexTable(json: Data(contentsOf: url))
        } catch {
            fatalError("irl.json est illisible : \(error)")
        }
    }()

    /// Nil si l'indice n'est pas dans le tableau : pas encore publié, ou publié depuis la dernière version de l'app.
    public func value(_ quarter: Quarter, in zone: Zone) -> IndexValue? {
        // Avant le début des séries de Corse et d'outre-mer, un seul indice valait partout.
        values[zone]?[quarter] ?? (quarter < firstQuarter(in: zone) ? values[.metropole]?[quarter] : nil)
    }

    public func latestQuarter(in zone: Zone) -> Quarter { values[zone]!.keys.max()! }
    private func firstQuarter(in zone: Zone) -> Quarter { values[zone]!.keys.min()! }
}
