#if canImport(SwiftData)
import Foundation
import QuittanceEngine
import SwiftData

public typealias Landlord = QuittanceSchemaV1.Landlord
public typealias Home = QuittanceSchemaV1.Home
public typealias Lease = QuittanceSchemaV1.Lease
public typealias RentStep = QuittanceSchemaV1.RentStep
public typealias MonthRecord = QuittanceSchemaV1.MonthRecord
public typealias PaymentRecord = QuittanceSchemaV1.PaymentRecord
public typealias IssuedDocument = QuittanceSchemaV1.IssuedDocument

/// Ce qui est enregistré sur l'appareil. Une fois l'app publiée, cette version ne change plus : une évolution s'écrit dans
/// une version 2, avec sa migration.
///
/// Les jours sont gardés en texte « 2026-12-05 » et les montants en centimes : des types simples, que SwiftData trie et
/// migre sans surprise. Les propriétés calculées de `Accessors.swift` rendent les vrais types du moteur.
public enum QuittanceSchemaV1: VersionedSchema {
    public static let versionIdentifier = Schema.Version(1, 0, 0)

    public static var models: [any PersistentModel.Type] {
        [Landlord.self, Home.self, Lease.self, RentStep.self, MonthRecord.self, PaymentRecord.self, IssuedDocument.self]
    }

    @Model public final class Landlord {
        public var name: String
        var street: String
        var postalCode: String
        var city: String
        var signatureData: Data?
        @Relationship(deleteRule: .cascade, inverse: \Home.landlord) public var homes: [Home] = []

        public init(name: String, address: Address) {
            self.name = name
            street = address.street
            postalCode = address.postalCode
            city = address.city
        }
    }

    @Model public final class Home {
        var street: String
        var postalCode: String
        var city: String
        /// La classe du DPE, de « A » à « G ». Nil si elle n'est pas connue.
        var energyClassCode: String?
        public var addedAt: Date
        public var landlord: Landlord?
        @Relationship(deleteRule: .cascade, inverse: \Lease.home) public var leases: [Lease] = []

        public init(address: Address, energyClass: EnergyClass? = nil) {
            street = address.street
            postalCode = address.postalCode
            city = address.city
            energyClassCode = energyClass?.rawValue
            addedAt = Date()
        }
    }

    @Model public final class Lease {
        public var tenants: [String]
        /// Distingue ce bail des autres, même après sa suppression.
        var key: String
        var startISO: String
        var endISO: String?
        /// Le premier mois suivi dans l'app : ceux d'avant ne sont pas affichés comme en attente.
        var trackedFromISO: String
        /// Le jour du mois où le loyer est attendu, de 1 à 31.
        public var dueDay: Int
        var chargesKindCode: String
        /// L'aide au logement versée chaque mois au bailleur. Zéro si le locataire la reçoit lui-même, ou n'en a pas.
        var housingAidCents: Int
        /// 3 ans pour un logement vide, 1 an pour un meublé, 6 ans si le bailleur est une société.
        public var years: Int
        public var hasRevisionClause: Bool
        /// Nil : la révision se compte depuis le début du bail.
        var revisionAnchorISO: String?
        var referenceYear: Int?
        var referenceQuarterNumber: Int?
        var lastRevisionISO: String?
        public var home: Home?
        @Relationship(deleteRule: .cascade, inverse: \RentStep.lease) public var rentSteps: [RentStep] = []
        @Relationship(deleteRule: .cascade, inverse: \MonthRecord.lease) public var months: [MonthRecord] = []
        @Relationship(deleteRule: .cascade, inverse: \IssuedDocument.lease) public var documents: [IssuedDocument] = []

        public init(
            tenants: [String], start: Day, trackedFrom: Day, rent: Money, charges: Money, chargesKind: ChargesKind, housingAid: Money = .zero, dueDay: Int, years: Int = 3,
            hasRevisionClause: Bool = false, referenceQuarter: Quarter? = nil
        ) {
            self.tenants = tenants
            key = UUID().uuidString
            startISO = start.iso
            trackedFromISO = max(start, trackedFrom).iso
            self.dueDay = dueDay
            chargesKindCode = chargesKind.rawValue
            housingAidCents = housingAid.cents
            self.years = years
            self.hasRevisionClause = hasRevisionClause
            referenceYear = referenceQuarter?.year
            referenceQuarterNumber = referenceQuarter?.number
            rentSteps = [RentStep(from: start, rent: rent, charges: charges)]
        }
    }

    /// Le loyer et les charges à partir d'un jour. Une révision ajoute une étape ; les anciens mois gardent leur montant.
    @Model public final class RentStep {
        var fromISO: String
        var rentCents: Int
        var chargesCents: Int
        /// De deux loyers qui commencent le même jour, le dernier saisi compte.
        var addedAt: Date
        public var lease: Lease?

        public init(from day: Day, rent: Money, charges: Money) {
            fromISO = day.iso
            rentCents = rent.cents
            chargesCents = charges.cents
            addedAt = Date()
        }
    }

    /// Un mois commencé : un versement reçu, ou une aide au logement corrigée. Les montants dus y sont copiés, et ne suivent
    /// plus le bail ensuite.
    @Model public final class MonthRecord {
        var firstISO: String
        var lastISO: String
        var rentCents: Int
        var chargesCents: Int
        var chargesKindCode: String
        var housingAidCents: Int
        public var lease: Lease?
        @Relationship(deleteRule: .cascade, inverse: \PaymentRecord.month) public var payments: [PaymentRecord] = []

        init(due: RentDue) {
            firstISO = due.period.first.iso
            lastISO = due.period.last.iso
            rentCents = due.rent.cents
            chargesCents = due.charges.cents
            chargesKindCode = due.chargesKind.rawValue
            housingAidCents = due.housingAid.cents
        }
    }

    @Model public final class PaymentRecord {
        var dayISO: String
        var amountCents: Int
        /// L'ordre de saisie, pour départager deux versements du même jour et savoir quels documents en dépendent.
        var recordedAt: Date
        public var month: MonthRecord?

        init(day: Day, amount: Money) {
            dayISO = day.iso
            amountCents = amount.cents
            recordedAt = Date()
        }
    }

    /// Un document remis au locataire, avec tout son contenu : on peut le réimprimer à l'identique des années après.
    @Model public final class IssuedDocument {
        var kindCode: String
        var issuedISO: String
        /// Le premier jour du mois concerné. Nil pour une lettre de révision.
        var monthISO: String?
        var content: Data
        public var createdAt: Date
        public var lease: Lease?

        init(kind: Kind, issuedOn: Day, month: RentPeriod?, content: Data) {
            kindCode = kind.rawValue
            issuedISO = issuedOn.iso
            monthISO = month?.fullMonth.first.iso
            self.content = content
            createdAt = Date()
        }

        public enum Kind: String, Sendable { case quittance, recu, revision }
    }
}

enum QuittanceMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [QuittanceSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

public enum QuittanceStore {
    /// `inMemory` sert aux tests et aux aperçus.
    public static func container(inMemory: Bool = false) throws -> ModelContainer {
        let schema = Schema(versionedSchema: QuittanceSchemaV1.self)
        // Aucune synchronisation : tout reste sur l'appareil.
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory, cloudKitDatabase: .none)
        return try ModelContainer(for: schema, migrationPlan: QuittanceMigrationPlan.self, configurations: configuration)
    }
}
#endif
