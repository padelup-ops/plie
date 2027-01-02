import CloudKit
import Foundation

// La liaison du duo avec iCloud (CloudKit), sans serveur ni compte à créer.
//
// L'hôte crée une zone dans sa base iCloud privée et la partage par un lien (CKShare, « toute personne qui a le lien »).
// L'invité ouvre le lien : la zone apparaît dans sa base « partagée ». Chacun y écrit sa fiche (un enregistrement
// « Member » nommé host ou guest, avec un seul champ texte « state ») et lit celle de l'autre par son nom : aucune
// recherche, donc aucun index à déclarer. Les deux bases sont privées : l'éditeur de l'appli ne peut pas les lire.
//
// À faire une fois côté Apple avant que cela marche sur TestFlight (voir README) : le conteneur iCloud, et le type
// « Member » déployé en production. Tant que ce n'est pas fait, les erreurs d'iCloud ressortent en « notReady ».

/// Ce qui peut empêcher le duo de marcher.
enum DuoFault: Error, Equatable {
    /// Pas de compte iCloud sur l'iPhone.
    case noAccount
    /// Pas de réseau, ou iCloud qui ne répond pas : cela reviendra tout seul.
    case offline
    /// Le duo n'existe plus dans iCloud.
    case gone
    case badInvite
    case ownInvite
    /// Déjà dans un duo.
    case already
    /// iCloud n'est pas en place pour cette version de l'appli (conteneur, schéma).
    case notReady(String)
    case other(String)

    var message: String {
        switch self {
        case .noAccount: return "Sign in to iCloud in the Settings app to use Duo. Your own tracking needs no account."
        case .offline: return "iCloud can't be reached right now. Duo catches up as soon as you're back online."
        case .gone: return "This invite is no longer active. Ask your partner for a new link."
        case .badInvite: return "That doesn't look like an invite link. Paste the whole message your partner sent."
        case .ownInvite: return "That's your own invite. Send it to your partner instead."
        case .already: return "You're already in a duo. Leave it before joining another."
        case .notReady: return "Duo isn't switched on for this version yet."
        case .other: return "Something went wrong with iCloud. Try again in a moment."
        }
    }

    /// Le détail technique : ce qui permet de comprendre, depuis une capture d'écran, ce qui bloque.
    var detail: String? {
        switch self {
        case .notReady(let text), .other(let text): return text
        default: return nil
        }
    }

    init(_ error: Error) {
        if let fault = error as? DuoFault {
            self = fault
            return
        }
        guard let ck = error as? CKError else {
            self = .other(String(String(describing: error).prefix(160)))
            return
        }
        // Une erreur groupée : la première cause compte.
        if ck.code == .partialFailure, let first = ck.partialErrorsByItemID?.values.first {
            self = DuoFault(first)
            return
        }
        let server = ck.userInfo["ServerErrorDescription"] as? String ?? ""
        let text = ck.localizedDescription + (server.isEmpty || ck.localizedDescription.contains(server) ? "" : " " + server)
        let note = "CloudKit \(ck.code.rawValue): " + String(text.prefix(180))
        // Le type d'enregistrement n'existe pas encore en production : le schéma n'a pas été déployé.
        let lower = text.lowercased()
        if lower.contains("production schema") || lower.contains("record type") {
            self = .notReady(note)
            return
        }
        switch ck.code {
        case .notAuthenticated: self = .noAccount
        case .networkUnavailable, .networkFailure, .serviceUnavailable, .requestRateLimited, .zoneBusy, .accountTemporarilyUnavailable:
            self = .offline
        case .zoneNotFound, .userDeletedZone, .unknownItem: self = .gone
        case .badContainer, .missingEntitlement, .badDatabase: self = .notReady(note)
        default: self = .other(note)
        }
    }
}

/// Ce que le nuage sait faire pour le duo. Deux réalisations : iCloud, et un faux en mémoire pour les captures d'écran.
protocol DuoCloud: AnyObject {
    /// L'hôte ouvre un duo : une zone privée et son lien d'invitation.
    func open() async throws -> (seat: DuoSeat, invite: URL)
    /// L'invité accepte le lien.
    func join(_ invite: URL) async throws -> DuoSeat
    /// Écrit ma fiche.
    func put(_ card: DuoCard, as role: DuoRole, in seat: DuoSeat) async throws
    /// Lit les fiches présentes.
    func read(_ seat: DuoSeat) async throws -> [DuoRole: DuoCard]
    /// Quitte : l'hôte efface la zone, l'invité retire sa fiche et son accès.
    func leave(_ seat: DuoSeat, as role: DuoRole) async
    /// Demande à être réveillé quand quelque chose change (notification silencieuse).
    func listen(as role: DuoRole) async throws
}

final class ICloudDuo: DuoCloud {
    static let recordType = "Member"
    static let field = "state"

    private let identifier: String
    /// Créé au premier besoin : tant que personne ne se sert du duo, l'appli ne touche pas à iCloud.
    private lazy var container = CKContainer(identifier: identifier)

    init(identifier: String) { self.identifier = identifier }

    /// La zone est dans ma base privée si elle est à moi, dans la base partagée sinon.
    private func database(_ seat: DuoSeat) -> CKDatabase {
        seat.owner == CKCurrentUserDefaultName ? container.privateCloudDatabase : container.sharedCloudDatabase
    }

    private func zoneID(_ seat: DuoSeat) -> CKRecordZone.ID { CKRecordZone.ID(zoneName: seat.zone, ownerName: seat.owner) }

    private func recordID(_ role: DuoRole, _ seat: DuoSeat) -> CKRecord.ID {
        CKRecord.ID(recordName: role.rawValue, zoneID: zoneID(seat))
    }

    /// Un compte iCloud est nécessaire pour le duo (et seulement pour lui).
    private func ready() async throws {
        let status: CKAccountStatus
        do { status = try await container.accountStatus() } catch { throw DuoFault(error) }
        switch status {
        case .available: return
        case .noAccount, .restricted: throw DuoFault.noAccount
        default: throw DuoFault.offline
        }
    }

    func open() async throws -> (seat: DuoSeat, invite: URL) {
        try await ready()
        let database = container.privateCloudDatabase
        let zone = CKRecordZone.ID(zoneName: "duo-" + UUID().uuidString.lowercased(), ownerName: CKCurrentUserDefaultName)
        do {
            _ = try await database.save(CKRecordZone(zoneID: zone))
            // Toute la zone est partagée : qui a le lien peut y lire et y écrire sa fiche.
            let share = CKShare(recordZoneID: zone)
            share.publicPermission = .readWrite
            share.setObject("\(Brand.name) duo" as NSString, forKey: CKShare.SystemFieldKey.title)
            let result = try await database.modifyRecords(saving: [share], deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: false)
            guard let saved = try result.saveResults[share.recordID]?.get() as? CKShare, let url = saved.url else {
                throw DuoFault.other("iCloud returned no invite link")
            }
            return (DuoSeat(zone: zone.zoneName, owner: zone.ownerName), url)
        } catch {
            _ = try? await database.deleteRecordZone(withID: zone)
            throw DuoFault(error)
        }
    }

    func join(_ invite: URL) async throws -> DuoSeat {
        try await ready()
        do {
            let metadata = try await self.metadata(for: invite)
            if metadata.participantRole == .owner { throw DuoFault.ownInvite }
            if metadata.participantStatus != .accepted { try await accept(metadata) }
            let zone = metadata.share.recordID.zoneID
            return DuoSeat(zone: zone.zoneName, owner: zone.ownerName)
        } catch {
            throw DuoFault(error)
        }
    }

    func put(_ card: DuoCard, as role: DuoRole, in seat: DuoSeat) async throws {
        guard let text = card.text else { return }
        let id = recordID(role, seat)
        let record = CKRecord(recordType: Self.recordType, recordID: id)
        record.setObject(text as NSString, forKey: Self.field)
        do {
            // « allKeys » : la fiche est créée si elle n'existe pas, remplacée sinon, sans lecture préalable.
            let result = try await database(seat).modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys, atomically: false)
            _ = try result.saveResults[id]?.get()
        } catch {
            throw DuoFault(error)
        }
    }

    func read(_ seat: DuoSeat) async throws -> [DuoRole: DuoCard] {
        let ids = DuoRole.allCases.map { recordID($0, seat) }
        do {
            let found = try await database(seat).records(for: ids)
            var cards: [DuoRole: DuoCard] = [:]
            for (id, result) in found {
                switch result {
                case .success(let record):
                    if let role = DuoRole(rawValue: id.recordName), let text = record.object(forKey: Self.field) as? String, let card = DuoCard(text: text) {
                        cards[role] = card
                    }
                case .failure(let error):
                    // Une fiche pas encore écrite n'est pas une erreur ; une zone disparue en est une.
                    if (error as? CKError)?.code == .unknownItem { continue }
                    throw error
                }
            }
            return cards
        } catch {
            throw DuoFault(error)
        }
    }

    func leave(_ seat: DuoSeat, as role: DuoRole) async {
        let zone = zoneID(seat)
        if role == .host {
            _ = try? await container.privateCloudDatabase.deleteRecordZone(withID: zone)
        } else {
            let database = container.sharedCloudDatabase
            _ = try? await database.modifyRecords(saving: [], deleting: [recordID(.guest, seat)], savePolicy: .allKeys, atomically: false)
            // Effacer la zone de ma base partagée retire mon accès : le duo disparaît de mon iCloud, pas de celui de l'hôte.
            _ = try? await database.deleteRecordZone(withID: zone)
        }
    }

    func listen(as role: DuoRole) async throws {
        let database = role == .host ? container.privateCloudDatabase : container.sharedCloudDatabase
        let subscription = CKDatabaseSubscription(subscriptionID: role == .host ? "duo-private" : "duo-shared")
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        subscription.notificationInfo = info
        do { _ = try await database.save(subscription) } catch { throw DuoFault(error) }
    }

    // MARK: Le lien de partage

    /// Une valeur qu'une opération CloudKit remplit depuis son fil.
    private final class Box<T>: @unchecked Sendable {
        var value: T?
    }

    private func metadata(for url: URL) async throws -> CKShare.Metadata {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<CKShare.Metadata, Error>) in
            let found = Box<Result<CKShare.Metadata, Error>>()
            let operation = CKFetchShareMetadataOperation(shareURLs: [url])
            operation.perShareMetadataResultBlock = { _, result in found.value = result }
            operation.fetchShareMetadataResultBlock = { result in
                switch found.value {
                case .success(let metadata)?: done.resume(returning: metadata)
                case .failure(let error)?: done.resume(throwing: error)
                case nil:
                    if case .failure(let error) = result { done.resume(throwing: error) } else { done.resume(throwing: DuoFault.badInvite) }
                }
            }
            operation.qualityOfService = .userInitiated
            container.add(operation)
        }
    }

    private func accept(_ metadata: CKShare.Metadata) async throws {
        try await withCheckedThrowingContinuation { (done: CheckedContinuation<Void, Error>) in
            let failure = Box<Error>()
            let operation = CKAcceptSharesOperation(shareMetadatas: [metadata])
            operation.perShareResultBlock = { _, result in
                if case .failure(let error) = result { failure.value = error }
            }
            operation.acceptSharesResultBlock = { result in
                if let error = failure.value {
                    done.resume(throwing: error)
                } else if case .failure(let error) = result {
                    done.resume(throwing: error)
                } else {
                    done.resume()
                }
            }
            operation.qualityOfService = .userInitiated
            container.add(operation)
        }
    }
}

/// Un faux nuage, en mémoire, pour les captures d'écran : un partenaire d'exemple tient la place d'iCloud.
final class DemoDuo: DuoCloud {
    private var cards: [DuoRole: DuoCard] = [:]
    /// La fiche du partenaire d'exemple, et la place qu'il occupe.
    var partner: DuoCard?
    var partnerRole = DuoRole.guest

    func open() async throws -> (seat: DuoSeat, invite: URL) {
        (DuoSeat(zone: "demo", owner: "demo"), URL(string: Demo.invite) ?? URL(fileURLWithPath: "/"))
    }

    func join(_ invite: URL) async throws -> DuoSeat {
        partnerRole = .host
        return DuoSeat(zone: "demo", owner: "demo-host")
    }

    func put(_ card: DuoCard, as role: DuoRole, in seat: DuoSeat) async throws { cards[role] = card }

    func read(_ seat: DuoSeat) async throws -> [DuoRole: DuoCard] {
        var all = cards
        all[partnerRole] = partner
        return all
    }

    func leave(_ seat: DuoSeat, as role: DuoRole) async { cards = [:] }

    func listen(as role: DuoRole) async throws {}
}
