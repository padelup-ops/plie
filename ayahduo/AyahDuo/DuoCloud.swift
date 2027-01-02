import CloudKit
import Foundation

// Le lien familial avec iCloud (CloudKit), sans serveur ni compte à créer.
//
// L'appareil qui invite crée une zone dans sa base iCloud privée et la partage par un lien (CKShare, « toute personne
// qui a le lien »). Chez les autres appareils de la famille, la zone apparaît dans la base « partagée ». Chacun y
// écrit sa copie de la famille (un enregistrement « Member », un seul champ texte « state ») et y dépose les
// récitations de l'enfant qui attendent un parent (« Clip » : un champ texte « state », un fichier « audio »).
// La zone est relue par ses changements : aucune recherche, donc aucun index à déclarer.
// Les deux bases sont privées : l'éditeur de l'appli ne peut pas les lire, et rien ne va ailleurs.
//
// À faire une fois côté Apple avant que cela marche sur TestFlight (voir README) : le conteneur iCloud, et les types
// « Member » et « Clip » déployés en production. Tant que ce n'est pas fait, iCloud répond « notReady ».

/// Ce qui peut empêcher le lien familial de marcher.
enum DuoFault: Error, Equatable {
    /// Pas de compte iCloud sur l'appareil.
    case noAccount
    /// Pas de réseau, ou iCloud qui ne répond pas : cela reviendra tout seul.
    case offline
    /// La famille n'existe plus dans iCloud.
    case gone
    case badInvite
    /// Déjà relié à une famille.
    case already
    /// iCloud n'est pas en place pour cette version de l'appli (conteneur, schéma).
    case notReady(String)
    case other(String)

    var message: String {
        switch self {
        case .noAccount: return tr("Sign in to iCloud in the Settings app to link two devices. Learning on one device needs no account.",
                                   "Connectez-vous à iCloud dans l'app Réglages pour relier deux appareils. Apprendre sur un seul appareil ne demande aucun compte.")
        case .offline: return tr("iCloud can't be reached right now. The family catches up as soon as you're back online.",
                                 "iCloud ne répond pas pour l'instant. La famille se remettra à jour dès le retour du réseau.")
        case .gone: return tr("This family link is no longer active. Ask for a new link from the first device.",
                              "Ce lien de famille n'est plus actif. Demandez un nouveau lien depuis le premier appareil.")
        case .badInvite: return tr("That doesn't look like a family link. Paste the whole message you received.",
                                   "Cela ne ressemble pas à un lien de famille. Collez le message reçu en entier.")
        case .already: return tr("This device is already linked to a family. Leave it before joining another.",
                                 "Cet appareil est déjà relié à une famille. Quittez-la avant d'en rejoindre une autre.")
        case .notReady: return tr("The family link isn't switched on for this version yet.", "Le lien familial n'est pas encore activé pour cette version.")
        case .other: return tr("Something went wrong with iCloud. Try again in a moment.", "Un souci avec iCloud. Réessayez dans un instant.")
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

/// Ce que la famille a dans le nuage à un instant : la copie de chaque appareil, et les récitations qui attendent.
struct CloudFamily {
    var members: [Snapshot] = []
    var clips: [Clip] = []
}

/// Ce que le nuage sait faire pour la famille. Deux réalisations : iCloud, et un faux en mémoire pour les captures.
protocol FamilyCloud: AnyObject {
    /// Le premier appareil ouvre la famille : une zone privée et son lien d'invitation.
    func open() async throws -> (seat: DuoSeat, invite: URL)
    /// Un autre appareil accepte le lien.
    func join(_ invite: URL) async throws -> DuoSeat
    /// Écrit la copie de cet appareil.
    func put(_ snapshot: Snapshot, in seat: DuoSeat) async throws
    /// Lit ce que la famille a dans le nuage.
    func read(_ seat: DuoSeat) async throws -> CloudFamily
    /// Dépose une récitation qui attend un parent, avec son fichier s'il existe.
    func send(_ clip: Clip, audio: URL?, in seat: DuoSeat) async throws
    /// Rapporte le fichier d'une récitation déposée par un autre appareil. Faux si elle n'a pas de fichier.
    func audio(_ clip: Clip, in seat: DuoSeat, to file: URL) async throws -> Bool
    /// Retire des récitations réglées (étoile donnée, ou « encore une fois »).
    func remove(_ clips: [String], in seat: DuoSeat) async
    /// Quitte : l'appareil qui a invité efface la zone, les autres retirent leur copie et leur accès.
    func leave(_ seat: DuoSeat, host: Bool, device: String) async
    /// Demande à être réveillé quand quelque chose change (notification silencieuse).
    func listen(host: Bool) async throws
}

final class ICloudFamily: FamilyCloud {
    static let memberType = "Member"
    static let clipType = "Clip"
    static let field = "state"
    static let audioField = "audio"

    private let identifier: String
    /// Créé au premier besoin : tant que personne ne relie deux appareils, l'appli ne touche pas à iCloud.
    private lazy var container = CKContainer(identifier: identifier)

    // Ce qui a déjà été lu de la zone : seuls les changements sont redemandés ensuite.
    private var zone: String?
    private var token: CKServerChangeToken?
    private var members: [String: Snapshot] = [:]
    private var clips: [String: Clip] = [:]

    init(identifier: String) { self.identifier = identifier }

    /// La zone est dans ma base privée si elle est à moi, dans la base partagée sinon.
    private func database(_ seat: DuoSeat) -> CKDatabase {
        seat.mine ? container.privateCloudDatabase : container.sharedCloudDatabase
    }

    private func zoneID(_ seat: DuoSeat) -> CKRecordZone.ID { CKRecordZone.ID(zoneName: seat.zone, ownerName: seat.owner) }
    private func memberID(_ device: String, _ seat: DuoSeat) -> CKRecord.ID { CKRecord.ID(recordName: "m-" + device, zoneID: zoneID(seat)) }
    private func clipID(_ clip: String, _ seat: DuoSeat) -> CKRecord.ID { CKRecord.ID(recordName: "c-" + clip, zoneID: zoneID(seat)) }

    private func forget() {
        zone = nil
        token = nil
        members = [:]
        clips = [:]
    }

    /// Un compte iCloud est nécessaire pour relier deux appareils (et seulement pour cela).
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
            // Toute la zone est partagée : qui a le lien peut y lire et y écrire.
            let share = CKShare(recordZoneID: zone)
            share.publicPermission = .readWrite
            share.setObject(Brand.name as NSString, forKey: CKShare.SystemFieldKey.title)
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
            let zone = metadata.share.recordID.zoneID
            // Le même compte iCloud que l'appareil qui invite (la tablette de la famille, par exemple) : la zone est
            // déjà dans ma base privée, il n'y a rien à accepter.
            if metadata.participantRole == .owner { return DuoSeat(zone: zone.zoneName, owner: CKCurrentUserDefaultName) }
            if metadata.participantStatus != .accepted { try await accept(metadata) }
            return DuoSeat(zone: zone.zoneName, owner: zone.ownerName)
        } catch {
            throw DuoFault(error)
        }
    }

    func put(_ snapshot: Snapshot, in seat: DuoSeat) async throws {
        guard let text = snapshot.text else { return }
        let id = memberID(snapshot.device, seat)
        let record = CKRecord(recordType: Self.memberType, recordID: id)
        record.setObject(text as NSString, forKey: Self.field)
        do {
            // « allKeys » : la copie est créée si elle n'existe pas, remplacée sinon, sans lecture préalable.
            let result = try await database(seat).modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys, atomically: false)
            _ = try result.saveResults[id]?.get()
        } catch {
            throw DuoFault(error)
        }
    }

    func read(_ seat: DuoSeat) async throws -> CloudFamily {
        if zone != seat.zone {
            forget()
            zone = seat.zone
        }
        do {
            try await changes(seat)
        } catch let error as CKError where error.code == .changeTokenExpired {
            // Le repère est trop ancien : tout est relu.
            forget()
            zone = seat.zone
            do { try await changes(seat) } catch { throw DuoFault(error) }
        } catch {
            throw DuoFault(error)
        }
        return CloudFamily(members: Array(members.values), clips: Array(clips.values))
    }

    /// Demande ce qui a changé dans la zone depuis la dernière lecture. Les fichiers audio ne sont pas rapportés ici.
    private func changes(_ seat: DuoSeat) async throws {
        let database = database(seat), id = zoneID(seat)
        var more = true
        while more {
            let found = try await database.recordZoneChanges(inZoneWith: id, since: token, desiredKeys: [Self.field])
            for (recordID, result) in found.modificationResultsByID {
                guard case .success(let change) = result, let text = change.record.object(forKey: Self.field) as? String else { continue }
                let name = recordID.recordName
                if change.record.recordType == Self.memberType, let snapshot = Snapshot(text: text) {
                    members[name] = snapshot
                } else if change.record.recordType == Self.clipType, let clip = Wire.read(Clip.self, text), !clip.id.isEmpty {
                    clips[name] = clip
                }
            }
            for gone in found.deletions {
                members[gone.recordID.recordName] = nil
                clips[gone.recordID.recordName] = nil
            }
            token = found.changeToken
            more = found.moreComing
        }
    }

    func send(_ clip: Clip, audio: URL?, in seat: DuoSeat) async throws {
        guard let text = Wire.text(clip) else { return }
        let id = clipID(clip.id, seat)
        let record = CKRecord(recordType: Self.clipType, recordID: id)
        record.setObject(text as NSString, forKey: Self.field)
        if let audio, FileManager.default.fileExists(atPath: audio.path) { record.setObject(CKAsset(fileURL: audio), forKey: Self.audioField) }
        do {
            let result = try await database(seat).modifyRecords(saving: [record], deleting: [], savePolicy: .allKeys, atomically: false)
            _ = try result.saveResults[id]?.get()
        } catch {
            throw DuoFault(error)
        }
    }

    func audio(_ clip: Clip, in seat: DuoSeat, to file: URL) async throws -> Bool {
        do {
            let record = try await database(seat).record(for: clipID(clip.id, seat))
            guard let asset = record.object(forKey: Self.audioField) as? CKAsset, let source = asset.fileURL else { return false }
            try? FileManager.default.removeItem(at: file)
            try FileManager.default.copyItem(at: source, to: file)
            return true
        } catch {
            throw DuoFault(error)
        }
    }

    func remove(_ clips: [String], in seat: DuoSeat) async {
        guard !clips.isEmpty else { return }
        let ids = clips.map { clipID($0, seat) }
        _ = try? await database(seat).modifyRecords(saving: [], deleting: ids, savePolicy: .allKeys, atomically: false)
        for id in ids { self.clips[id.recordName] = nil }
    }

    func leave(_ seat: DuoSeat, host: Bool, device: String) async {
        let zone = zoneID(seat)
        forget()
        if host {
            _ = try? await container.privateCloudDatabase.deleteRecordZone(withID: zone)
        } else if seat.mine {
            // Même compte iCloud que l'appareil qui a ouvert le lien : je ne retire que ma copie, la famille reste.
            _ = try? await container.privateCloudDatabase.modifyRecords(saving: [], deleting: [memberID(device, seat)], savePolicy: .allKeys, atomically: false)
        } else {
            let database = container.sharedCloudDatabase
            _ = try? await database.modifyRecords(saving: [], deleting: [memberID(device, seat)], savePolicy: .allKeys, atomically: false)
            // Effacer la zone de ma base partagée retire mon accès : la famille disparaît de mon iCloud, pas de celui de l'hôte.
            _ = try? await database.deleteRecordZone(withID: zone)
        }
    }

    func listen(host: Bool) async throws {
        let database = host ? container.privateCloudDatabase : container.sharedCloudDatabase
        let subscription = CKDatabaseSubscription(subscriptionID: host ? "family-private" : "family-shared")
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

extension DuoSeat {
    /// La zone est dans ma propre base iCloud : j'ai ouvert le lien, ou cet appareil a le même compte iCloud que
    /// celui qui l'a ouvert.
    var mine: Bool { owner == CKCurrentUserDefaultName }
}

/// Un faux nuage, en mémoire, pour les captures d'écran : un deuxième appareil d'exemple tient la place d'iCloud.
final class DemoCloud: FamilyCloud {
    private var mine: [String: Snapshot] = [:]
    private var clips: [String: Clip] = [:]
    /// Les copies des autres appareils d'exemple.
    var others: [Snapshot] = []

    func open() async throws -> (seat: DuoSeat, invite: URL) {
        (DuoSeat(zone: "demo", owner: "demo"), URL(string: Demo.invite) ?? URL(fileURLWithPath: "/"))
    }

    func join(_ invite: URL) async throws -> DuoSeat { DuoSeat(zone: "demo", owner: "demo-host") }

    func put(_ snapshot: Snapshot, in seat: DuoSeat) async throws { mine[snapshot.device] = snapshot }

    func read(_ seat: DuoSeat) async throws -> CloudFamily {
        CloudFamily(members: Array(mine.values) + others, clips: Array(clips.values))
    }

    func send(_ clip: Clip, audio: URL?, in seat: DuoSeat) async throws { clips[clip.id] = clip }

    func audio(_ clip: Clip, in seat: DuoSeat, to file: URL) async throws -> Bool { false }

    func remove(_ clips: [String], in seat: DuoSeat) async {
        for id in clips { self.clips[id] = nil }
    }

    func leave(_ seat: DuoSeat, host: Bool, device: String) async {
        mine = [:]
        clips = [:]
    }

    func listen(host: Bool) async throws {}
}
