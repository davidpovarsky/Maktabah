import CloudKit
import Foundation

/// CKAsset files belong to one actual operation and survive through its real
/// completion. A rich record is never rebuilt from a subsequently selected DB.
enum AnnotationCloudEnvelopeCloudKit {
    static func deleteAnnotations(_ batch: [CKRecord.ID], core: CloudKitCoreManager) async throws {
        guard let database = core.privateDatabase else { throw AnnotationCloudEnvelopeError.unavailableOwner }
        let owner = try await AnnotationCloudImportOwner.capture(repository: .shared, zone: core.zoneId)
        let queue = AnnotationSyncQueue(db: owner.store.connection.database)
        var captured: [CKRecord.ID: AnnotationSyncQueue.CloudDelete] = [:]
        for id in batch { captured[id] = try queue.cloudDelete(id.recordName) }
        guard !captured.isEmpty else { return }
        let fetched = try await database.records(for: Array(captured.keys), desiredKeys: nil)
        try await owner.validate()
        var approved: [CKRecord.ID: AnnotationSyncQueue.CloudDelete] = [:]
        var failure: (any Error)?
        for (id, item) in captured {
            do {
                guard try queue.cloudDelete(id.recordName) == item else { continue }
                switch fetched[id] {
                case .success(let record):
                    guard record.recordType == AnnotationSyncHandler.recordType,
                          let note = AnnotationSyncHandler.parse(from: record) else { throw AnnotationCloudEnvelopeError.invalidMetadata }
                    let rich = try AnnotationCloudEnvelopeCloudKit.incoming([record], zone: core.zoneId)
                    if item.protectsRemote(note) {
                        guard AnnotationStore.shared.applyCloudKitChanges(annotationsToSave: [note], recordIdsToDelete: [],
                            envelopeBatch: .init(owner: owner, incoming: rich)) else { throw AnnotationCloudEnvelopeError.staleSource }
                    } else { approved[id] = item }
                case .failure(let error):
                    guard (error as? CKError)?.code == .unknownItem else { throw error }
                    try queue.acknowledgeCloudDelete(id.recordName, item)
                case nil: throw AnnotationCloudEnvelopeError.invalidMetadata
                }
            } catch { failure = error }
        }
        try await owner.validate()
        let current = try approved.filter { try queue.cloudDelete($0.key.recordName) == $0.value }
        if !current.isEmpty {
            try await core.delete(recordIds: Array(current.keys))
            try await owner.validate()
            for (id, item) in current { try queue.acknowledgeCloudDelete(id.recordName, item) }
        }
        if let failure { throw failure }
    }

    fileprivate final class Asset {
        let directory: URL
        let url: URL

        init(bytes: Data) throws {
            guard !bytes.isEmpty, bytes.count <= TorahAnnotationEnvelopeCodec.maximumBytes else {
                throw AnnotationCloudEnvelopeError.invalidAsset
            }
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("otzaria-cloud-envelope-" + UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: false,
                                                     attributes: [.posixPermissions: 0o700])
            let url = directory.appendingPathComponent("envelope.json", isDirectory: false)
            do {
                try bytes.write(to: url, options: .atomic)
                try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
            } catch {
                try? FileManager.default.removeItem(at: directory)
                throw error
            }
            self.directory = directory; self.url = url
        }

        deinit { try? FileManager.default.removeItem(at: directory) }
    }

    /// The same value is used by the actual upload and the source-bound Apple
    /// CKRecord/CKAsset controls. Its lifetime owns every private temporary file.
    final class Prepared {
        let records: [CKRecord]
        private let assets: [Asset]
        fileprivate init(records: [CKRecord], assets: [Asset]) {
            self.records = records; self.assets = assets
        }
    }

    static func prepare(_ values: [AnnotationCloudUploadValue], zone: CKRecordZone.ID,
                        fetchedRecords: [String: CKRecord] = [:]) throws -> Prepared {
        guard !values.isEmpty, values.count <= 300 else { throw AnnotationCloudEnvelopeError.invalidMetadata }
        var records: [CKRecord] = []
        var assets: [Asset] = []
        var identifiers = Set<String>()
        for value in values {
            guard let mappedRecord = value.annotation.toCKRecord(zoneID: zone),
                  identifiers.insert(mappedRecord.recordID.recordName).inserted else {
                throw AnnotationCloudEnvelopeError.invalidMetadata
            }
            let record: CKRecord
            if let fetched = fetchedRecords[mappedRecord.recordID.recordName] {
                guard fetched.recordType == AnnotationSyncHandler.recordType,
                      sameRecordID(fetched.recordID, mappedRecord.recordID) else {
                    throw AnnotationCloudEnvelopeError.invalidMetadata
                }
                // Keep the ACTUAL fetched record and all of its system fields,
                // including recordChangeTag. Copy only original annotation
                // fields; unrelated server fields are never reconstructed.
                record = fetched
                let keys = Set(mappedRecord.allKeys() + mappedRecord.changedKeys() + ["note", "backendLocator"])
                for key in keys { record[key] = mappedRecord[key] }
            } else { record = mappedRecord }
            if let envelope = value.envelope {
                // Check the actual original mapper's output, including its
                // timestamp/locator encoding, against this complete envelope.
                guard envelope.annotationMatches,
                      let mapped = AnnotationSyncHandler.parse(from: record),
                      try AnnotationExchangePlatformDigest().sha256(AnnotationCloudPlainRecord.bytes(mapped))
                        == envelope.metadata.annotationSHA256,
                      let metadata = String(data: try envelope.metadata.bytes, encoding: .utf8) else {
                    throw AnnotationCloudEnvelopeError.mismatchedAnnotation
                }
                let file = try Asset(bytes: envelope.payload); assets.append(file)
                record[AnnotationCloudEnvelope.assetField] = CKAsset(fileURL: file.url)
                record[AnnotationCloudEnvelope.metadataField] = metadata
            } else {
                // A plain replacement is possible only after the same exact
                // remote observation passed the captured store's authorization.
                record[AnnotationCloudEnvelope.assetField] = nil
                record[AnnotationCloudEnvelope.metadataField] = nil
            }
            records.append(record)
        }
        guard Set(fetchedRecords.keys).isSubset(of: identifiers) else {
            throw AnnotationCloudEnvelopeError.invalidMetadata
        }
        return .init(records: records, assets: assets)
    }

    /// The production instance closes over the ORIGINAL private database and
    /// original operation queue. Component controls can inject only the two
    /// I/O boundaries, using the same real CKRecord/CKAsset preparation code.
    struct Transport: Sendable {
        let zone: CKRecordZone.ID
        let fetch: @Sendable ([CKRecord.ID]) async throws -> [CKRecord.ID: Result<CKRecord, any Error>]
        let save: @Sendable ([CKRecord], CKModifyRecordsOperation.RecordSavePolicy) async -> AnnotationLocalEditorCloudRemoteResult
    }

    static func destination(identity: AnnotationLocalEditorCloudAccount,
                            zone: CKRecordZone.ID) throws -> AnnotationExchangeDestination {
        let digest = AnnotationExchangePlatformDigest()
        let scope = try identity.receiptScope(digest: digest)
        let zoneScope = try digest.sha256(AnnotationExchangeValidation.canonical(.array([
            .string("otzaria.cloud-private-zone.v1"), .string(zone.zoneName), .string(zone.ownerName),
        ])))
        return try .init(destination: "cloudkit", account: scope, space: zoneScope)
    }

    static func upload(_ value: AnnotationCloudUploadValue,
                       core: CloudKitCoreManager,
                       authorization: AnnotationLocalEditorCloudUploadAuthorization) async -> AnnotationLocalEditorCloudRemoteResult {
        await upload([value], core: core, authorization: authorization)
    }

    static func upload(_ values: [AnnotationCloudUploadValue],
                       core: CloudKitCoreManager,
                       authorization: AnnotationLocalEditorCloudUploadAuthorization) async -> AnnotationLocalEditorCloudRemoteResult {
        guard let database = core.privateDatabase else { return .notAttempted(.unavailable) }
        let transport = Transport(zone: core.zoneId, fetch: { identifiers in
            try await database.records(for: identifiers, desiredKeys: nil)
        }, save: { records, policy in
            await withCheckedContinuation { continuation in
                // The captured owner validates and acknowledges its own queue;
                // suppress only the old live-singleton worker callback here.
                core.upload(records: records, completionNotification: {}, savePolicy: policy) { result in
                    switch result {
                    case .success: continuation.resume(returning: .succeeded)
                    case .failure(let error): continuation.resume(returning: .failed(error))
                    }
                }
            }
        })
        return await upload(values, transport: transport, authorization: authorization)
    }

    static func upload(_ values: [AnnotationCloudUploadValue], transport: Transport,
                       authorization: AnnotationLocalEditorCloudUploadAuthorization) async -> AnnotationLocalEditorCloudRemoteResult {
        let store = AnnotationCloudEnvelopeStore(connection: authorization.connection,
                                                 digest: AnnotationExchangePlatformDigest())
        let prepared: Prepared
        do {
            guard !values.isEmpty, values.count <= 300,
                  try destination(identity: authorization.identity, zone: transport.zone) == authorization.destination else {
                throw AnnotationCloudEnvelopeError.unavailableOwner
            }
            let identifiers = try values.map { value -> CKRecord.ID in
                guard let name = value.annotation.ckRecordId, !name.isEmpty, name.utf8.count <= 512 else {
                    throw AnnotationCloudEnvelopeError.invalidMetadata
                }
                return .init(recordName: name, zoneID: transport.zone)
            }
            guard Set(identifiers).count == identifiers.count else { throw AnnotationCloudEnvelopeError.duplicateRecord }
            try Task.checkCancellation()
            try await authorization.validate()
            let fetched: [CKRecord.ID: Result<CKRecord, any Error>]
            do { fetched = try await transport.fetch(identifiers) }
            catch { return .notAttempted(.remoteFailure) }
            try await authorization.validate()
            try Task.checkCancellation()
            guard Set(fetched.keys) == Set(identifiers) else { return .notAttempted(.remoteFailure) }
            // Check every fetch before isolating a refusal earlier in this batch.
            for case let .failure(error) in fetched.values where (error as? CKError)?.code != .unknownItem {
                return .notAttempted(.remoteFailure)
            }
            var existing: [String: CKRecord] = [:]
            for (value, identifier) in zip(values, identifiers) {
                let observation: AnnotationCloudEnvelopeStore.RemoteObservation
                switch fetched[identifier]! {
                case .success(let record):
                    observation = try Self.observation(record, expected: identifier, zone: transport.zone)
                    existing[identifier.recordName] = record
                case .failure: observation = .missing
                }
                // A refusal writes the complete remote conflict and preserves
                // sync_pending. A successful authorization performs NO write,
                // preserving the exact original pending/source ACK witness.
                guard try store.authorizeUpload(value, remote: observation, destination: authorization.destination,
                                                account: authorization.account) else {
                    if case let .plain(remote, _) = observation, value.envelope == nil,
                       try AnnotationSyncQueue(db: authorization.connection.database).cloudWins(local: value.annotation, remote: remote) {
                        try await authorization.validate()
                        let result = try store.importChanges(annotations: [remote], incoming: [:], deletions: [],
                            account: authorization.account, destination: authorization.destination, repository: .shared)
                        if !result.updated.isEmpty { AnnotationStore.shared.reloadAfterExternalChanges() }
                    }
                    return .notAttempted(.invalidRecord)
                }
            }
            prepared = try prepare(values, zone: transport.zone, fetchedRecords: existing)
            // Fetch and record preparation may suspend or take time. Reprove
            // the original account, source and queue immediately before save.
            try await authorization.validate()
            try Task.checkCancellation()
        } catch {
            return .notAttempted(deferral(error))
        }
        let result = await transport.save(prepared.records, .ifServerRecordUnchanged)
        withExtendedLifetime(prepared) {}
        if case .failed(let error) = result {
            // A server-side race is never retried or merged. Retain any exact
            // newer server record supplied by the ACTUAL failed operation for
            // explicit review, provided the original owner still authorizes it.
            await retainSaveConflicts(error, values: values, zone: transport.zone,
                                      store: store, authorization: authorization)
        }
        return result
    }

    private static func sameRecordID(_ left: CKRecord.ID, _ right: CKRecord.ID) -> Bool {
        left.recordName.utf8.elementsEqual(right.recordName.utf8)
            && left.zoneID.zoneName.utf8.elementsEqual(right.zoneID.zoneName.utf8)
            && left.zoneID.ownerName.utf8.elementsEqual(right.zoneID.ownerName.utf8)
    }

    private static func observation(_ record: CKRecord, expected: CKRecord.ID,
                                    zone: CKRecordZone.ID) throws -> AnnotationCloudEnvelopeStore.RemoteObservation {
        guard sameRecordID(record.recordID, expected), record.recordType == AnnotationSyncHandler.recordType,
              let annotation = AnnotationSyncHandler.parse(from: record) else {
            throw AnnotationCloudEnvelopeError.invalidMetadata
        }
        if let rich = try incoming([record], zone: zone)[expected.recordName] { return .rich(rich) }
        return .plain(annotation, changeTag: record.recordChangeTag)
    }

    private static func deferral(_ error: any Error) -> AnnotationLocalEditorCloudDeferral {
        if let reason = error as? AnnotationLocalEditorCloudDeferral { return reason }
        if let reason = error as? AnnotationCloudEnvelopeError {
            switch reason {
            case .unavailableOwner: return .ownerRetired
            case .staleSource: return .sourceChanged
            case .stalePending: return .pendingChanged
            case .unsafeStorage, .corruptReceipt: return .unavailable
            default: return .invalidRecord
            }
        }
        return .remoteFailure
    }

    private static func retainSaveConflicts(_ error: any Error, values: [AnnotationCloudUploadValue],
                                           zone: CKRecordZone.ID, store: AnnotationCloudEnvelopeStore,
                                           authorization: AnnotationLocalEditorCloudUploadAuthorization) async {
        guard let cloudError = error as? CKError else { return }
        let errors: [any Error]
        if cloudError.code == .partialFailure {
            errors = Array((cloudError.partialErrorsByItemID ?? [:]).values)
        } else { errors = [cloudError] }
        // A partial result retains the entire queue. The first durable conflict
        // changes the pending witness, so no second observation can borrow it.
        for error in errors {
            guard let changed = error as? CKError, changed.code == .serverRecordChanged,
                  let record = changed.serverRecord,
                  let value = values.first(where: { value in
                      value.annotation.ckRecordId?.utf8.elementsEqual(record.recordID.recordName.utf8) == true
                  }) else { continue }
            do {
                try await authorization.validate()
                let expected = CKRecord.ID(recordName: record.recordID.recordName, zoneID: zone)
                let remote = try observation(record, expected: expected, zone: zone)
                _ = try store.authorizeUpload(value, remote: remote, destination: authorization.destination,
                                              account: authorization.account)
            } catch { return }
        }
    }

    static func incoming(_ records: [CKRecord], zone: CKRecordZone.ID) throws -> [String: AnnotationCloudIncoming] {
        var result: [String: AnnotationCloudIncoming] = [:]
        for record in records where record.recordType == AnnotationSyncHandler.recordType {
            let assetValue = record[AnnotationCloudEnvelope.assetField]
            let metadataValue = record[AnnotationCloudEnvelope.metadataField]
            if assetValue == nil && metadataValue == nil { continue }
            guard record.recordID.zoneID == zone,
                  let asset = assetValue as? CKAsset, let url = asset.fileURL, url.isFileURL,
                  let rawMetadata = metadataValue as? String,
                  let annotation = AnnotationSyncHandler.parse(from: record),
                  result[record.recordID.recordName] == nil else {
                throw AnnotationCloudEnvelopeError.invalidAsset
            }
            let before = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard before.isRegularFile == true, before.isSymbolicLink != true,
                  let size = before.fileSize, size > 0, size <= TorahAnnotationEnvelopeCodec.maximumBytes else {
                throw AnnotationCloudEnvelopeError.invalidAsset
            }
            let bytes = try Data(contentsOf: url, options: [.mappedIfSafe])
            let after = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
            guard bytes.count == size, after.isRegularFile == true, after.isSymbolicLink != true, after.fileSize == size else {
                throw AnnotationCloudEnvelopeError.invalidAsset
            }
            let envelope = try AnnotationCloudEnvelope(annotation: annotation, metadata: Data(rawMetadata.utf8),
                payload: bytes, digest: AnnotationExchangePlatformDigest())
            result[record.recordID.recordName] = .init(annotation: annotation, envelope: envelope, changeTag: record.recordChangeTag)
        }
        return result
    }
}

/// The original account and profile are captured before fetch starts, then
/// revalidated before the same captured DB transaction. Server records and
/// persisted IDs can never reconstruct this live owner after relaunch.
final class AnnotationCloudImportOwner: Sendable {
    let store: AnnotationCloudEnvelopeStore
    let client: AnnotationLocalEditorCloudClient
    let identity: AnnotationLocalEditorCloudAccount
    let destination: AnnotationExchangeDestination

    private init(store: AnnotationCloudEnvelopeStore, client: AnnotationLocalEditorCloudClient,
                 identity: AnnotationLocalEditorCloudAccount, destination: AnnotationExchangeDestination) {
        self.store = store; self.client = client; self.identity = identity; self.destination = destination
    }

    static func capture(repository: AnnotationRepository, zone: CKRecordZone.ID) async throws -> AnnotationCloudImportOwner {
        let connection = try repository.captureLocalEditorConnection()
        guard let client = AnnotationLocalEditorCloudClient.original(), client.isPermitted(), client.account.lifetime.isCurrent,
              let identity = try await client.resolveAccount() else { throw AnnotationCloudEnvelopeError.unavailableOwner }
        try connection.lifetime.requireCurrent()
        guard client.isPermitted(), client.account.lifetime.isCurrent else { throw AnnotationCloudEnvelopeError.unavailableOwner }
        let destination = try AnnotationCloudEnvelopeCloudKit.destination(identity: identity, zone: zone)
        return .init(store: .init(connection: connection, digest: AnnotationExchangePlatformDigest()), client: client,
                     identity: identity, destination: destination)
    }

    func validate() async throws {
        try store.connection.lifetime.requireCurrent()
        guard client.account.lifetime.isCurrent, client.isPermitted(),
              try await client.resolveAccount() == identity,
              client.account.lifetime.isCurrent, client.isPermitted() else {
            throw AnnotationCloudEnvelopeError.unavailableOwner
        }
        try store.connection.lifetime.requireCurrent()
    }
}

struct AnnotationCloudImportBatch: Sendable {
    let owner: AnnotationCloudImportOwner
    let incoming: [String: AnnotationCloudIncoming]

    func apply(repository: AnnotationRepository, annotations: [Annotation], deletions: [String]) throws -> AnnotationCloudEnvelopeStore.Changes {
        try owner.store.importChanges(annotations: annotations, incoming: incoming, deletions: deletions,
            account: owner.client.account.lifetime, destination: owner.destination, repository: repository)
    }
}

/// A serial owner for the original annotation queue. No new durable queue is
/// introduced: relaunch/foreground/network recovery read sync_pending again.
private actor AnnotationCloudUploadSerial {
    static let shared = AnnotationCloudUploadSerial()
    private var tail: Task<Void, Never>?

    func enqueue(_ operation: @escaping @Sendable () async -> Void) {
        let previous = tail
        tail = Task {
            if let previous { await previous.value }
            await operation()
        }
    }
}

enum AnnotationCloudUploadPipeline {
    static func upload(annotations: [Annotation], repository: AnnotationRepository,
                       debounce: Bool, trackPending: Bool,
                       completion: (@Sendable (Result<Void, any Error>) -> Void)?) {
        guard AppConfig.syncsNotesWithICloud else { completion?(.success(())); return }
        guard !annotations.isEmpty else { completion?(.success(())); return }
        let connection: AnnotationLocalEditorConnection
        let client: AnnotationLocalEditorCloudClient
        let core = CloudKitCoreManager.shared
        do {
            connection = try repository.captureLocalEditorConnection()
            guard let original = AnnotationLocalEditorCloudClient.original() else { throw AnnotationCloudEnvelopeError.unavailableOwner }
            client = original
        } catch { completion?(.failure(error)); return }
        let worker = client.workerRequest()
        Task.detached {
            let store = AnnotationCloudEnvelopeStore(connection: connection, digest: AnnotationExchangePlatformDigest())
            await AnnotationCloudUploadSerial.shared.enqueue {
                    var shouldDebounce = debounce
                    var groups = Array(annotations.chunked(into: 32).reversed())
                    var failure: (any Error)?
                    while let annotations = groups.popLast() {
                        var attempted = false
                        do {
                            // This bounded operation freezes its rows, complete
                            // envelopes and pending witnesses before its first
                            // suspension. Expected rows and the original profile
                            // were retained before entering the serial scheduler.
                            let batch = try store.captureUploads(annotations, trackPending: trackPending)
                            let values = try await debounced(batch.items.map(\.value), enabled: shouldDebounce)
                            shouldDebounce = false
                            guard client.isPermitted(), client.account.lifetime.isCurrent,
                                  let identity = try await client.resolveAccount() else { throw AnnotationCloudEnvelopeError.unavailableOwner }
                            try await requireAccount(client, identity: identity)
                            try store.validate(batch, account: client.account.lifetime)
                            let destination = try client.uploadDestination(identity)
                            let authorization = AnnotationLocalEditorCloudUploadAuthorization(
                                connection: connection, account: client.account.lifetime, identity: identity,
                                destination: destination, validate: {
                                    try store.validate(batch, account: client.account.lifetime)
                                    try await requireAccount(client, identity: identity)
                                    try store.validate(batch, account: client.account.lifetime)
                                })
                            // One ORIGINAL CloudKit batch. A partial/unknown
                            // result retains every exact pending row for replay.
                            switch await AnnotationCloudEnvelopeCloudKit.upload(values, core: core, authorization: authorization) {
                            case .succeeded: break
                            case .notAttempted(let reason): throw reason
                            case .failed(let error):
                                attempted = true
                                throw error
                            }
                            attempted = true
                            try await requireAccount(client, identity: identity)
                            let acknowledged = try store.acknowledge(batch, account: client.account.lifetime, destination: destination)
                            if let worker {
                                // Same original delayed worker request, with
                                // this completed source's continuing ownership.
                                Task.detached {
                                    do {
                                        try await client.waitForWorker()
                                        try await requireAccount(client, identity: identity)
                                        try store.validate(acknowledged, account: client.account.lifetime)
                                        guard let current = client.workerRequest(), current == worker,
                                              current.url?.absoluteString.utf8.elementsEqual(worker.url?.absoluteString.utf8 ?? "".utf8) == true else { return }
                                        _ = await client.sendWorker(worker)
                                    } catch { /* The upload/ACK remains real; only this notification is deferred. */ }
                                }
                            }
                        } catch {
                            switch AnnotationCloudUploadRecovery.decide(error, count: annotations.count,
                                attempted: attempted || Task.isCancelled) {
                            case .split: groups.append(contentsOf: annotations.reversed().map { [$0] })
                            case .skip: failure = error
                            case .stop:
                                await MainActor.run { completion?(.failure(error)) }
                                return
                            }
                        }
                    }
                    if let failure {
                        await MainActor.run { completion?(.failure(failure)) }
                    } else {
                        await MainActor.run { completion?(.success(())) }
                    }
            }
        }
    }

    private static func debounced(_ values: [AnnotationCloudUploadValue], enabled: Bool) async throws -> [AnnotationCloudUploadValue] {
        let debouncer = CloudKitUploadDebouncer<AnnotationCloudUploadValue>()
        let items = try values.map { value -> (id: String, item: AnnotationCloudUploadValue) in
            guard let id = value.annotation.ckRecordId else { throw AnnotationCloudEnvelopeError.invalidMetadata }
            return (id, value)
        }
        let result: [AnnotationCloudUploadValue] = try await withCheckedThrowingContinuation { continuation in
            Task {
                await debouncer.add(items: items, completion: nil, debounce: enabled) { received, callbacks in
                    do {
                        guard callbacks.isEmpty, received.count == values.count else { throw AnnotationCloudEnvelopeError.staleSource }
                        for value in received {
                            guard let original = values.first(where: { $0.annotation.ckRecordId == value.annotation.ckRecordId }),
                                  original.envelope == value.envelope,
                                  try AnnotationCloudPlainRecord.bytes(original.annotation) == AnnotationCloudPlainRecord.bytes(value.annotation) else {
                                throw AnnotationCloudEnvelopeError.staleSource
                            }
                        }
                        continuation.resume(returning: received)
                    } catch { continuation.resume(throwing: error) }
                }
            }
        }
        withExtendedLifetime(debouncer) {}
        return result
    }

    private static func requireAccount(_ client: AnnotationLocalEditorCloudClient,
                                       identity: AnnotationLocalEditorCloudAccount) async throws {
        guard client.isPermitted(), client.account.lifetime.isCurrent,
              try await client.resolveAccount() == identity,
              client.isPermitted(), client.account.lifetime.isCurrent else {
            throw AnnotationCloudEnvelopeError.unavailableOwner
        }
    }
}
