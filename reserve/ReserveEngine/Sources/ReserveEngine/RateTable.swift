import Foundation

/// Un barème daté : un bloc de `baremes.json`.
public struct RateTable: Decodable, Sendable {
    public let validFrom: Day
    /// Le jour où les chiffres ont été relus sur les sources officielles.
    public let checkedOn: Day
    public let contributions: [Activity: Rate]
    public let training: [Activity: Rate]
    public let incomeTax: [Activity: Rate]
    public let acre: Acre
    public let microCeiling: MicroCeiling
    public let vatExemption: VATExemption

    public struct Acre: Decodable, Sendable {
        /// L'aide court jusqu'à la fin de ce nombre de trimestres civils après celui de la création.
        public let fullQuarters: Int
        public let reformDay: Day
        public let ratesBefore: [Activity: Rate]
        public let ratesSince: [Activity: Rate]

        /// Le dernier jour où le taux réduit s'applique.
        public func lastDay(createdOn creation: Day) -> Day {
            Day.lastDay(ofMonth: (creation.quarter + fullQuarters) * 3, year: creation.year)
        }

        enum CodingKeys: String, CodingKey {
            case fullQuarters = "trimestresPleins"
            case reformDay = "activiteCreeeAvant"
            case ratesBefore = "cotisationsAvant"
            case ratesSince = "cotisationsDepuis"
        }
    }

    public struct MicroCeiling: Decodable, Sendable {
        public let sales: Int
        public let services: Int
        enum CodingKeys: String, CodingKey { case sales = "vente", services }
    }

    public struct VATExemption: Decodable, Sendable {
        public let sales: Threshold
        public let services: Threshold
        enum CodingKeys: String, CodingKey { case sales = "vente", services }

        public struct Threshold: Decodable, Sendable {
            public let base: Int
            public let raised: Int
            enum CodingKeys: String, CodingKey { case base = "seuil", raised = "seuilMajore" }
        }
    }

    enum CodingKeys: String, CodingKey {
        case validFrom = "valableDu"
        case checkedOn = "verifieLe"
        case contributions = "cotisations"
        case training = "formationProfessionnelle"
        case incomeTax = "versementLiberatoire"
        case acre
        case microCeiling = "plafondMicro"
        case vatExemption = "franchiseTVA"
    }
}

/// Tous les barèmes connus, du plus ancien au plus récent.
public struct RateBook: Sendable {
    public let tables: [RateTable]

    public enum Problem: Error, Equatable {
        case empty
        case notInOrder(Day)
        case missingRate(list: String, activity: Activity, table: Day)
    }

    public init(json: Data) throws {
        struct File: Decodable { let baremes: [RateTable] }
        tables = try JSONDecoder().decode(File.self, from: json).baremes
        guard !tables.isEmpty else { throw Problem.empty }
        for (previous, next) in zip(tables, tables.dropFirst()) where next.validFrom <= previous.validFrom {
            throw Problem.notInOrder(next.validFrom)
        }
        for table in tables {
            let lists = [
                ("cotisations", table.contributions), ("formationProfessionnelle", table.training),
                ("versementLiberatoire", table.incomeTax), ("acre.cotisationsAvant", table.acre.ratesBefore),
                ("acre.cotisationsDepuis", table.acre.ratesSince),
            ]
            for (name, rates) in lists {
                for activity in Activity.allCases where rates[activity] == nil {
                    throw Problem.missingRate(list: name, activity: activity, table: table.validFrom)
                }
            }
        }
    }

    /// Les barèmes livrés avec l'app. Un fichier illisible arrête l'app tout de suite : les tests le voient avant tout le monde.
    public static let bundled: RateBook = {
        do {
            guard let url = Bundle.module.url(forResource: "baremes", withExtension: "json") else {
                fatalError("baremes.json est introuvable")
            }
            return try RateBook(json: Data(contentsOf: url))
        } catch {
            fatalError("baremes.json est illisible : \(error)")
        }
    }()

    /// Le barème en vigueur un jour donné. Après la dernière mise à jour, le plus récent continue de servir ;
    /// avant le premier barème connu, c'est lui qui sert.
    public func table(on day: Day) -> RateTable {
        tables.last { $0.validFrom <= day } ?? tables[0]
    }
}
