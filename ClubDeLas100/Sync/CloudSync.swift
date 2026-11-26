import CloudKit
import Foundation

/// Sincronización por iCloud (CloudKit).
/// El que crea el equipo tiene una zona en su base privada y la comparte entera con un link.
/// El invitado la ve en su base compartida. Cada uno escribe solo sus registros.
@MainActor
final class CloudSync {
    enum SyncError: LocalizedError {
        case noShareURL, notConfigured
        var errorDescription: String? {
            switch self {
            case .noShareURL: return "No se pudo generar el link de invitación."
            case .notConfigured: return "El equipo todavía no está configurado."
            }
        }
    }

    /// Se crea recién cuando hace falta: así la app abre aunque iCloud no esté configurado (por ejemplo, en los tests).
    lazy var container = CKContainer.default()
    private(set) var zoneID: CKRecordZone.ID?
    private(set) var isOwner = true

    private var db: CKDatabase { isOwner ? container.privateCloudDatabase : container.sharedCloudDatabase }

    func configure(zoneName: String, ownerName: String, isOwner: Bool) {
        zoneID = CKRecordZone.ID(zoneName: zoneName, ownerName: ownerName)
        self.isOwner = isOwner
    }

    // MARK: Equipo e invitación

    func createTeamZone() async throws -> (CKRecordZone.ID, URL) {
        let zone = CKRecordZone(zoneName: "Equipo-\(UUID().uuidString.prefix(8))")
        _ = try await container.privateCloudDatabase.modifyRecordZones(saving: [zone], deleting: [])
        let share = CKShare(recordZoneID: zone.zoneID)
        share[CKShare.SystemFieldKey.title] = "Club de las 100" as CKRecordValue
        share.publicPermission = .readWrite
        let (results, _) = try await container.privateCloudDatabase.modifyRecords(saving: [share], deleting: [])
        guard case .success(let saved)? = results[share.recordID], let s = saved as? CKShare, let url = s.url else {
            throw SyncError.noShareURL
        }
        zoneID = zone.zoneID
        isOwner = true
        return (zone.zoneID, url)
    }

    func fetchShareURL() async throws -> URL {
        guard let zoneID else { throw SyncError.notConfigured }
        let id = CKRecord.ID(recordName: CKRecordNameZoneWideShare, zoneID: zoneID)
        let rec = try await db.record(for: id)
        guard let share = rec as? CKShare, let url = share.url else { throw SyncError.noShareURL }
        return url
    }

    func accept(_ metadata: CKShare.Metadata) async throws -> CKRecordZone.ID {
        _ = try await container.accept(metadata)
        let id = metadata.share.recordID.zoneID
        zoneID = id
        isOwner = false
        return id
    }

    // MARK: Lectura

    func fetchChanges(since token: CKServerChangeToken?) async throws -> (changed: [CKRecord], deleted: [CKRecord.ID], token: CKServerChangeToken?) {
        guard let zoneID else { throw SyncError.notConfigured }
        var changed: [CKRecord] = []
        var deleted: [CKRecord.ID] = []
        var current = token
        var more = true
        while more {
            let r = try await db.recordZoneChanges(inZoneWith: zoneID, since: current)
            for (_, result) in r.modificationResultsByID {
                if case .success(let mod) = result { changed.append(mod.record) }
            }
            deleted.append(contentsOf: r.deletions.map { $0.recordID })
            current = r.changeToken
            more = r.moreComing
        }
        return (changed, deleted, current)
    }

    // MARK: Escritura

    func recordID(_ name: String) -> CKRecord.ID? {
        guard let zoneID else { return nil }
        return CKRecord.ID(recordName: name, zoneID: zoneID)
    }

    func save(_ records: [CKRecord], policy: CKModifyRecordsOperation.RecordSavePolicy = .changedKeys) async throws {
        guard !records.isEmpty else { return }
        let (results, _) = try await db.modifyRecords(saving: records, deleting: [], savePolicy: policy, atomically: false)
        for (_, r) in results {
            if case .failure(let e) = r { throw e }
        }
    }

    func delete(_ names: [String]) async throws {
        let ids = names.compactMap { recordID($0) }
        guard !ids.isEmpty else { return }
        let (_, results) = try await db.modifyRecords(saving: [], deleting: ids, savePolicy: .changedKeys, atomically: false)
        for (_, r) in results {
            if case .failure(let e) = r, (e as? CKError)?.code != .unknownItem { throw e }
        }
    }

    /// Avisos silenciosos cuando el otro carga algo, para actualizar y notificar.
    func subscribe() async {
        let sub = CKDatabaseSubscription(subscriptionID: "cambios-equipo")
        let info = CKSubscription.NotificationInfo()
        info.shouldSendContentAvailable = true
        sub.notificationInfo = info
        _ = try? await db.modifySubscriptions(saving: [sub], deleting: [])
    }

    // MARK: Registros

    func record(_ type: String, _ name: String) -> CKRecord? {
        guard let id = recordID(name) else { return nil }
        return CKRecord(recordType: type, recordID: id)
    }

    func teamRecord(_ t: TeamConfig) -> CKRecord? {
        guard let r = record("Team", "team") else { return nil }
        r["club"] = t.club as CKRecordValue
        r["startDate"] = t.startDate as CKRecordValue
        return r
    }

    func memberRecord(_ m: Member) -> CKRecord? {
        guard let r = record("Member", "member-\(m.role.rawValue)") else { return nil }
        r["role"] = m.role.rawValue as CKRecordValue
        r["name"] = m.name as CKRecordValue
        r["targets"] = m.targetsString as CKRecordValue
        return r
    }

    func entryRecord(_ e: Entry) -> CKRecord? {
        guard let r = record("Entry", e.id) else { return nil }
        r["role"] = e.role.rawValue as CKRecordValue
        r["day"] = e.day as CKRecordValue
        r["count"] = e.count as CKRecordValue
        r["createdAt"] = e.createdAt as CKRecordValue
        return r
    }

    func comodinRecord(_ c: Comodin) -> CKRecord? {
        guard let r = record("Comodin", "comodin-\(c.day)") else { return nil }
        r["day"] = c.day as CKRecordValue
        r["role"] = c.role.rawValue as CKRecordValue
        return r
    }

    func actaRecord(day: Int, acta: [String: SimResult]) -> CKRecord? {
        guard let r = record("Acta", "acta-\(day)"),
              let data = try? JSONEncoder().encode(acta),
              let json = String(data: data, encoding: .utf8) else { return nil }
        r["day"] = day as CKRecordValue
        r["payload"] = json as CKRecordValue
        return r
    }

    static func encode(_ token: CKServerChangeToken?) -> Data? {
        guard let token else { return nil }
        return try? NSKeyedArchiver.archivedData(withRootObject: token, requiringSecureCoding: true)
    }

    static func decode(_ data: Data?) -> CKServerChangeToken? {
        guard let data else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: CKServerChangeToken.self, from: data)
    }
}
