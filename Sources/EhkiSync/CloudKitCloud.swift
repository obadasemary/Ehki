import CloudKit
import Foundation

public actor CloudKitCloud: Cloud {
    public struct Unfinished: Error {}

    private static let type = "Item"
    private static let field = "content"
    private static let fileField = "file"
    static let largestField = 200_000

    private let container: CKContainer
    private var engine: CKSyncEngine?
    private var listener: (any CloudListener)?
    private var zones: Set<CloudZone> = []
    private var tags: [CKRecord.ID: Data] = [:]
    private var sending: [CKRecord.ID: Data] = [:]
    private var broken: Set<CloudZone> = []
    private var failed = false
    private var missedFile = false
    private let folder = URL.temporaryDirectory.appending(path: "ehki-icloud-\(UUID().uuidString)", directoryHint: .isDirectory)
    private var watching: Task<Void, Never>?

    public init(container: String) { self.container = CKContainer(identifier: container) }

    private var database: CKDatabase { container.privateCloudDatabase }

    public func account() async -> CloudAccount {
        switch try? await container.accountStatus() {
        case .available: (try? await container.userRecordID()).map { .ready($0.recordName) } ?? .notReady
        case .noAccount, .restricted: .signedOut
        default: .notReady
        }
    }

    public func start(from state: Data?, zones: Set<CloudZone>, listener: any CloudListener) async {
        await stop()
        self.zones = zones
        self.listener = listener
        tags = [:]
        missedFile = false
        let saved = state.flatMap { try? JSONDecoder().decode(CKSyncEngine.State.Serialization.self, from: $0) }
        var choices = CKSyncEngine.Configuration(database: database, stateSerialization: saved, delegate: self)
        choices.automaticallySync = false
        engine = CKSyncEngine(choices)
        watching = Task { [weak listener] in
            for await _ in NotificationCenter.default.notifications(named: .CKAccountChanged).map({ _ in () }) {
                await listener?.handle(.accountChanged)
            }
        }
    }

    public func stop() async {
        watching?.cancel()
        let old = engine
        engine = nil
        listener = nil
        await old?.cancelOperations()
        if engine == nil { try? FileManager.default.removeItem(at: folder) }
    }

    public func make(_ zones: Set<CloudZone>) async throws {
        for zone in zones.intersection(broken) { try await erase(zone) }
        broken.subtract(zones)
        let wanted = zones.map { CKRecordZone(zoneID: Self.zoneID($0)) }
        let results = try await database.modifyRecordZones(saving: wanted, deleting: []).saveResults
        for result in results.values { _ = try result.get() }
    }

    public func want(saves: [CloudID], removals: [CloudID]) {
        guard let state = engine?.state else { return }
        let waiting = Set(state.pendingRecordZoneChanges)
        let changes = saves.map { CKSyncEngine.PendingRecordZoneChange.saveRecord(Self.recordID($0)) }
            + removals.map { .deleteRecord(Self.recordID($0)) }
        state.add(pendingRecordZoneChanges: changes.filter { !waiting.contains($0) })
    }

    public func fetch() async throws {
        guard let engine else { throw Unfinished() }
        failed = false
        try await engine.fetchChanges()
        guard !failed, !missedFile, self.engine === engine else { throw Unfinished() }
    }

    public func send() async throws {
        guard let engine else { throw Unfinished() }
        do {
            try await engine.sendChanges()
        } catch let error as CKError where Self.wereOnlyRefused(error) {
            try await engine.sendChanges()
        }
    }

    static func wereOnlyRefused(_ error: CKError) -> Bool {
        guard error.code == .partialFailure, let parts = error.partialErrorsByItemID?.values, !parts.isEmpty else { return false }
        return parts.allSatisfy { ($0 as? CKError)?.code == .serverRecordChanged }
    }

    public func erase(_ zone: CloudZone) async throws {
        do {
            let results = try await database.modifyRecordZones(saving: [], deleting: [Self.zoneID(zone)]).deleteResults
            for result in results.values { try result.get() }
        } catch let error as CKError where [.zoneNotFound, .userDeletedZone].contains(error.code) {}
    }

    private static func zoneID(_ zone: CloudZone) -> CKRecordZone.ID { CKRecordZone.ID(zoneName: zone.rawValue) }
    private static func recordID(_ id: CloudID) -> CKRecord.ID { CKRecord.ID(recordName: id.name, zoneID: zoneID(id.zone)) }

    private static func cloudID(_ id: CKRecord.ID) -> CloudID? {
        CloudZone(rawValue: id.zoneID.zoneName).map { CloudID($0, id.recordName) }
    }

    static func wanted(_ records: [CKRecord], in zones: Set<CloudZone>) -> [CKRecord] {
        records.filter { record in cloudID(record.recordID).map { zones.contains($0.zone) } ?? false }
    }

    static func item(_ record: CKRecord) -> CloudItem? {
        guard let id = cloudID(record.recordID) else { return nil }
        let small = record.encryptedValues[field] as? Data
        guard small?.isEmpty != false, let file = record[fileField] as? CKAsset else { return CloudItem(id: id, content: small) }
        guard let url = file.fileURL, let content = try? Data(contentsOf: url) else { return nil }
        return CloudItem(id: id, content: content)
    }

    static func record(_ id: CloudID, _ content: Data, tag: Data?, files folder: URL) throws -> CKRecord {
        let record = tag.flatMap(opened) ?? CKRecord(recordType: type, recordID: recordID(id))
        guard content.count > largestField else {
            record.encryptedValues[field] = content
            record[fileField] = nil
            return record
        }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let url = file(record.recordID, in: folder)
        try content.write(to: url, options: .atomic)
        record[fileField] = CKAsset(fileURL: url)
        record.encryptedValues[field] = Data()
        return record
    }

    private static func file(_ id: CKRecord.ID, in folder: URL) -> URL { folder.appending(path: id.recordName, directoryHint: .notDirectory) }

    static func tag(_ record: CKRecord) -> Data {
        let coder = NSKeyedArchiver(requiringSecureCoding: true)
        record.encodeSystemFields(with: coder)
        coder.finishEncoding()
        return coder.encodedData
    }

    private static func opened(_ tag: Data) -> CKRecord? {
        guard let coder = try? NSKeyedUnarchiver(forReadingFrom: tag) else { return nil }
        coder.requiresSecureCoding = true
        defer { coder.finishDecoding() }
        return CKRecord(coder: coder)
    }

    private func remember(_ record: CKRecord, always: Bool = false) {
        guard always || record.recordID.zoneID.zoneName == CloudZone.shared.rawValue || tags[record.recordID] != nil else { return }
        tags[record.recordID] = Self.tag(record)
    }
}

extension CloudKitCloud: CKSyncEngineDelegate {
    public func nextRecordZoneChangeBatch(
        _ context: CKSyncEngine.SendChangesContext, syncEngine: CKSyncEngine
    ) async -> CKSyncEngine.RecordZoneChangeBatch? {
        guard syncEngine === engine else { return nil }
        let changes = syncEngine.state.pendingRecordZoneChanges.filter { context.options.scope.contains($0) }
        return await CKSyncEngine.RecordZoneChangeBatch(pendingChanges: changes) { [weak self] id in
            if let record = await self?.record(for: id) { return record }
            syncEngine.state.remove(pendingRecordZoneChanges: [.saveRecord(id)])
            return nil
        }
    }

    private func record(for id: CKRecord.ID) async -> CKRecord? {
        guard let known = Self.cloudID(id), let content = await listener?.content(of: known),
              let record = try? Self.record(known, content, tag: tags[id], files: folder)
        else { return nil }
        sending[id] = content
        return record
    }

    public func handleEvent(_ event: CKSyncEngine.Event, syncEngine: CKSyncEngine) async {
        guard syncEngine === engine, let listener else { return }
        switch event {
        case .stateUpdate(let update):
            guard !missedFile else { return }
            if let data = try? JSONEncoder().encode(update.stateSerialization) { await listener.handle(.state(data)) }
        case .accountChange(let change):
            if case .signIn = change.changeType { return }
            await listener.handle(.accountChanged)
        case .fetchedDatabaseChanges(let changes):
            for deletion in changes.deletions {
                guard let zone = CloudZone(rawValue: deletion.zoneID.zoneName), zones.contains(zone) else { continue }
                await listener.handle(.lost(zone, deletion.reason == .encryptedDataReset ? .keysReset : .deleted))
            }
        case .fetchedRecordZoneChanges(let changes):
            let records = Self.wanted(changes.modifications.map(\.record), in: zones)
            for record in records { remember(record) }
            for deletion in changes.deletions { tags[deletion.recordID] = nil }
            let items = records.compactMap(Self.item)
            if items.count < records.count { missedFile = true }
            if !items.isEmpty { await listener.handle(.fetched(items)) }
            let gone = changes.deletions.compactMap { Self.cloudID($0.recordID) }.filter { zones.contains($0.zone) }
            if !gone.isEmpty { await listener.handle(.removed(gone)) }
        case .didFetchRecordZoneChanges(let end): await fetched(end, listener)
        case .sentRecordZoneChanges(let sent): await finish(sent, listener)
        default: break
        }
    }

    private func fetched(_ end: CKSyncEngine.Event.DidFetchRecordZoneChanges, _ listener: any CloudListener) async {
        guard let error = end.error, let zone = CloudZone(rawValue: end.zoneID.zoneName), zones.contains(zone) else { return }
        if let loss = Self.loss(error) {
            await tell(listener, zone, loss)
        } else {
            failed = true
        }
    }

    private func tell(_ listener: any CloudListener, _ zone: CloudZone, _ loss: CloudLoss) async {
        if loss == .keysReset { broken.insert(zone) }
        await listener.handle(.lost(zone, loss))
    }

    static func loss(_ error: CKError) -> CloudLoss? {
        switch error.code {
        case .zoneNotFound, .userDeletedZone:
            (error.userInfo[CKErrorUserDidResetEncryptedDataKey] as? NSNumber)?.boolValue == true ? .keysReset : .deleted
        default: nil
        }
    }

    private func finish(_ sent: CKSyncEngine.Event.SentRecordZoneChanges, _ listener: any CloudListener) async {
        for record in sent.savedRecords { remember(record) }
        var refused: [CloudItem] = []
        var losses: [CloudZone: CloudLoss] = [:]
        var isFull = false
        for failure in sent.failedRecordSaves {
            let id = failure.record.recordID
            if failure.error.code == .serverRecordChanged, let there = failure.error.serverRecord {
                let whole = Self.item(there) == nil ? try? await database.record(for: id) : there
                guard let whole, let item = Self.item(whole) else { continue }
                remember(whole, always: true)
                refused.append(item)
            } else if failure.error.code == .unknownItem {
                tags[id] = nil
                if let known = Self.cloudID(id) { want(saves: [known], removals: []) }
            } else if let zone = CloudZone(rawValue: id.zoneID.zoneName), let loss = Self.loss(failure.error) {
                losses[zone] = loss
            } else if failure.error.code == .quotaExceeded {
                isFull = true
            }
        }
        let missing = sent.failedRecordDeletes.filter { $0.value.code == .unknownItem }.map(\.key)
        let cleared = (sent.deletedRecordIDs + missing).compactMap(Self.cloudID)
        for (zone, loss) in losses { await tell(listener, zone, loss) }
        let saved = sent.savedRecords.compactMap { record in
            Self.cloudID(record.recordID).map { CloudItem(id: $0, content: sending[record.recordID]) }
        }
        for record in sent.savedRecords + sent.failedRecordSaves.map(\.record) {
            sending[record.recordID] = nil
            try? FileManager.default.removeItem(at: Self.file(record.recordID, in: folder))
        }
        if !saved.isEmpty { await listener.handle(.saved(saved)) }
        if !cleared.isEmpty { await listener.handle(.cleared(cleared)) }
        if !refused.isEmpty { await listener.handle(.refused(refused)) }
        if isFull { await listener.handle(.full) }
    }
}
