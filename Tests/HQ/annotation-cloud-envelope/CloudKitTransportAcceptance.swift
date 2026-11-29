import Foundation
import CloudKit
import Synchronization
import OtzariaActionCore

/// Executes the production conditional-save adapter with real Apple records
/// and the original SQLite store. Only network fetch/save are explicit doubles;
/// no CloudKit account, service, native application or server change tag is
/// fabricated by this component executable.
@main
struct CloudKitTransportAcceptance {
    struct Row: Codable { let name: String; let status: String; let error: String? }

    final class Calls: Sendable {
        private struct State { var fetches = 0; var saves = 0 }
        private let state = Mutex(State())
        func fetch() { state.withLock { $0.fetches += 1 } }
        func save() { state.withLock { $0.saves += 1 } }
        var counts: (fetch: Int, save: Int) { state.withLock { ($0.fetches, $0.saves) } }
    }

    struct Captured: Sendable {
        let store: AnnotationCloudEnvelopeStore
        let batch: AnnotationCloudEnvelopeStore.UploadBatch
        let authorization: AnnotationLocalEditorCloudUploadAuthorization
        var value: AnnotationCloudUploadValue { batch.items[0].value }
    }

    static let zone = CKRecordZone.ID(zoneName: "fixture-owned-zone", ownerName: CKCurrentUserDefaultName)

    @MainActor static func capture(_ fixture: LocalFixture, annotation: Annotation,
                                   account: AnnotationLocalEditorLifetime = .init()) throws -> Captured {
        let connection = try fixture.repository.captureLocalEditorConnection()
        let store = AnnotationCloudEnvelopeStore(connection: connection, digest: AnnotationExchangePlatformDigest())
        let batch = try store.captureUploads([annotation], trackPending: false)
        let identity = try AnnotationLocalEditorCloudAccount(recordName: "fixture-account",
            zoneName: "fixture-account-zone", ownerName: "fixture-account-owner")
        let destination = try AnnotationCloudEnvelopeCloudKit.destination(identity: identity, zone: zone)
        let authorization = AnnotationLocalEditorCloudUploadAuthorization(connection: connection,
            account: account, identity: identity, destination: destination, validate: {
                try store.validate(batch, account: account)
            })
        return .init(store: store, batch: batch, authorization: authorization)
    }

    static func missing(_ identifiers: [CKRecord.ID]) -> [CKRecord.ID: Result<CKRecord, any Error>] {
        Dictionary(uniqueKeysWithValues: identifiers.map { ($0, .failure(CKError(.unknownItem))) })
    }

    static func changedRemote(_ value: AnnotationCloudUploadValue) throws -> AnnotationCloudEnvelopeCloudKit.Prepared {
        let original = value.envelope!
        var fields = try AnnotationEnvelopeJSONCodec.decodeObject(original.payload)
        fields["textPreview"] = .string("remote changed preview")
        let payload = try AnnotationExchangeValidation.canonical(.object(fields))
        var annotation = value.annotation
        annotation.note = "remote changed preview"
        annotation.lastModified = (annotation.lastModified ?? 0) + 1
        let digest = AnnotationExchangePlatformDigest()
        let metadata = try AnnotationCloudEnvelope.Metadata(namespace: original.metadata.namespace,
            annotationUUID: original.metadata.annotationUUID, mutationID: UUID(),
            revision: original.metadata.revision + 1, payloadSHA256: digest.sha256(payload),
            annotationSHA256: digest.sha256(AnnotationCloudPlainRecord.bytes(annotation)))
        let envelope = try AnnotationCloudEnvelope(annotation: annotation, metadata: metadata.bytes,
                                                   payload: payload, digest: digest)
        return try AnnotationCloudEnvelopeCloudKit.prepare([.init(annotation: annotation, envelope: envelope)], zone: zone)
    }

    static func succeeded(_ result: AnnotationLocalEditorCloudRemoteResult) throws {
        guard case .succeeded = result else { throw LocalCheckFailure("conditional transport did not succeed") }
    }
    static func refused(_ result: AnnotationLocalEditorCloudRemoteResult) throws {
        guard case .notAttempted = result else { throw LocalCheckFailure("refused transport attempted a save") }
    }

    @MainActor static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1])
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        var cases: [Row] = []
        func run(_ name: String, _ work: @MainActor () async throws -> Void) async {
            do { try await work(); cases.append(.init(name: name, status: "PASS", error: nil)) }
            catch { cases.append(.init(name: name, status: "FAIL", error: String(describing: error))) }
        }
        func fixture(_ name: String) async throws -> (LocalFixture, Captured) {
            let fixture = try LocalFixture(root: root, name: name)
            let session = try fixture.session(), saved = try await fixture.initialSave(session)
            return (fixture, try capture(fixture, annotation: saved.snapshot.annotation))
        }

        await run("new_remote_record_uses_conditional_policy_and_preserves_pending_until_ack") {
            let (f, c) = try await fixture("new-record"), calls = Calls()
            let before = try f.databaseImage()
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { ids in
                calls.fetch(); return missing(ids)
            }, save: { records, policy in
                calls.save()
                do {
                    try check(policy == .ifServerRecordUnchanged && records.count == 1,
                              "conditional policy or exact record count changed")
                    let incoming = try AnnotationCloudEnvelopeCloudKit.incoming(records, zone: zone)
                    try check(incoming[c.value.annotation.ckRecordId!]?.envelope.payload == c.value.envelope?.payload,
                              "saved full envelope differs")
                    return .succeeded
                } catch { return .failed(error) }
            })
            try succeeded(await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization))
            try check(calls.counts == (1, 1) && (try f.databaseImage()) == before,
                      "transport changed local SQLite or repeated an operation")
            try c.store.validate(c.batch, account: c.authorization.account)
        }
        await run("existing_current_record_keeps_actual_object_and_unrelated_fields") {
            let (f, c) = try await fixture("same-record"), calls = Calls()
            let owner = try AnnotationCloudEnvelopeCloudKit.prepare([c.value], zone: zone)
            let record = owner.records[0], tag = record.recordChangeTag
            record["unrelatedFutureField"] = "retained"
            let before = try f.databaseImage()
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { ids in
                calls.fetch(); return [ids[0]: .success(record)]
            }, save: { records, policy in
                calls.save()
                do {
                    try check(records.count == 1 && records[0] === record
                        && records[0].recordChangeTag == tag && policy == .ifServerRecordUnchanged
                        && records[0]["unrelatedFutureField"] as? String == "retained",
                        "fetched object/system fields were replaced")
                    return .succeeded
                } catch { return .failed(error) }
            })
            try succeeded(await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization))
            withExtendedLifetime(owner) {}
            try check(calls.counts == (1, 1) && (try f.databaseImage()) == before,
                      "equal current remote observation changed exact ACK witness")
        }
        await run("source_write_during_fetch_refuses_save_and_keeps_pending") {
            let (f, c) = try await fixture("source-race"), calls = Calls(), database = f.db
            let row = c.value.annotation.id!
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { ids in
                calls.fetch()
                try database.execute(query: "UPDATE annotations SET note = ? WHERE id = ?;",
                                     parameters: ["changed while fetching", row])
                return missing(ids)
            }, save: { _, _ in calls.save(); return .succeeded })
            try refused(await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization))
            try check(calls.counts == (1, 0)
                && (try f.scalar("SELECT count(*) FROM sync_pending WHERE ck_record_id = ?;", [c.value.annotation.ckRecordId!])) == 1,
                "source race wrote remotely or acknowledged pending")
        }
        await run("account_retirement_during_fetch_refuses_save") {
            let (_, c) = try await fixture("account-race"), calls = Calls()
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { ids in
                calls.fetch(); c.authorization.account.retire(); return missing(ids)
            }, save: { _, _ in calls.save(); return .succeeded })
            try refused(await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization))
            try check(calls.counts == (1, 0), "retired account reached save")
        }
        await run("retired_original_connection_refuses_before_fetch") {
            let (_, c) = try await fixture("retired-connection"), calls = Calls()
            c.authorization.connection.lifetime.retire()
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { ids in
                calls.fetch(); return missing(ids)
            }, save: { _, _ in calls.save(); return .succeeded })
            try refused(await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization))
            try check(calls.counts == (0, 0), "retired source performed remote I/O")
        }
        await run("different_zone_destination_refuses_before_fetch") {
            let (_, c) = try await fixture("foreign-destination"), calls = Calls()
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(
                zone: .init(zoneName: "different-zone", ownerName: CKCurrentUserDefaultName), fetch: { ids in
                    calls.fetch(); return missing(ids)
                }, save: { _, _ in calls.save(); return .succeeded })
            try refused(await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization))
            try check(calls.counts == (0, 0), "foreign destination performed remote I/O")
        }
        await run("incomplete_fetch_result_cannot_be_reinterpreted_as_missing") {
            let (_, c) = try await fixture("incomplete-fetch"), calls = Calls()
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { _ in
                calls.fetch(); return [:]
            }, save: { _, _ in calls.save(); return .succeeded })
            try refused(await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization))
            try check(calls.counts == (1, 0), "incomplete server result created a record")
        }
        await run("network_error_cannot_be_reinterpreted_as_missing") {
            let (_, c) = try await fixture("network-failure"), calls = Calls()
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { ids in
                calls.fetch(); return [ids[0]: .failure(CKError(.networkUnavailable))]
            }, save: { _, _ in calls.save(); return .succeeded })
            try refused(await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization))
            try check(calls.counts == (1, 0), "read failure created or replaced a record")
        }
        await run("foreign_record_returned_under_requested_key_refuses_save") {
            let (_, c) = try await fixture("wrong-record"), calls = Calls()
            var foreign = c.value.annotation; foreign.ckRecordId = UUID().uuidString
            let record = foreign.toCKRecord(zoneID: zone)!
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { ids in
                calls.fetch(); return [ids[0]: .success(record)]
            }, save: { _, _ in calls.save(); return .succeeded })
            try refused(await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization))
            try check(calls.counts == (1, 0), "foreign fetched identity reached save")
        }
        await run("unknown_rich_head_retains_complete_conflict_and_pending_without_save") {
            let (f, c) = try await fixture("unknown-rich"), calls = Calls()
            let owner = try changedRemote(c.value), record = owner.records[0]
            let remote = try AnnotationCloudEnvelopeCloudKit.incoming([record], zone: zone)[record.recordID.recordName]!
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { ids in
                calls.fetch(); return [ids[0]: .success(record)]
            }, save: { _, _ in calls.save(); return .succeeded })
            try refused(await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization))
            withExtendedLifetime(owner) {}
            let reviews = try c.store.reviews(destination: c.authorization.destination)
            try check(calls.counts == (1, 0) && reviews.count == 1 && reviews[0].incoming == remote.envelope.payload
                && (try f.scalar("SELECT count(*) FROM sync_pending WHERE ck_record_id = ?;", [c.value.annotation.ckRecordId!])) == 1,
                "unknown rich version was overwritten, discarded or acknowledged")
        }
        await run("server_change_after_fetch_retains_conflict_and_never_retries") {
            let (f, c) = try await fixture("save-race"), calls = Calls()
            let owner = try changedRemote(c.value), record = owner.records[0]
            let changed = CKError(.serverRecordChanged, userInfo: [CKRecordChangedErrorServerRecordKey: record])
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { ids in
                calls.fetch(); return missing(ids)
            }, save: { _, policy in
                calls.save()
                guard policy == .ifServerRecordUnchanged else { return .succeeded }
                return .failed(changed)
            })
            let result = await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization)
            withExtendedLifetime(owner) {}
            guard case .failed(let error) = result, (error as? CKError)?.code == .serverRecordChanged else {
                throw LocalCheckFailure("actual save error was relabeled as success or refusal")
            }
            try check(calls.counts == (1, 1) && (try c.store.reviews(destination: c.authorization.destination)).count == 1
                && (try f.scalar("SELECT count(*) FROM sync_pending WHERE ck_record_id = ?;", [c.value.annotation.ckRecordId!])) == 1,
                "server race retried, lost conflict or acknowledged pending")
        }
        await run("partial_server_conflict_preserves_actual_failed_result_and_full_pending") {
            let (f, c) = try await fixture("partial-race"), calls = Calls()
            let owner = try changedRemote(c.value), record = owner.records[0]
            let changed = CKError(.serverRecordChanged, userInfo: [CKRecordChangedErrorServerRecordKey: record])
            let partial = CKError(.partialFailure, userInfo: [CKPartialErrorsByItemIDKey: [record.recordID: changed]])
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { ids in
                calls.fetch(); return missing(ids)
            }, save: { _, _ in calls.save(); return .failed(partial) })
            let result = await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization)
            withExtendedLifetime(owner) {}
            guard case .failed(let error) = result, (error as? CKError)?.code == .partialFailure else {
                throw LocalCheckFailure("partial failure lost its actual identity")
            }
            try check(calls.counts == (1, 1) && (try c.store.reviews(destination: c.authorization.destination)).count == 1
                && (try f.scalar("SELECT count(*) FROM sync_pending WHERE ck_record_id = ?;", [c.value.annotation.ckRecordId!])) == 1,
                "partial conflict lost pending or retried")
        }
        await run("known_uploaded_record_disappearing_requires_explicit_review") {
            let f = try LocalFixture(root: root, name: "remote-deletion")
            let session = try f.session(), first = try await f.initialSave(session)
            let firstCapture = try capture(f, annotation: first.snapshot.annotation)
            _ = try firstCapture.store.acknowledge(firstCapture.batch, account: firstCapture.authorization.account,
                                                  destination: firstCapture.authorization.destination)
            let snapshot = try await session.read()
            let second = try await f.save(session, f.intent(session, snapshot: snapshot, suffix: "after-first-upload"))
            let c = try capture(f, annotation: second.snapshot.annotation), calls = Calls()
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { ids in
                calls.fetch(); return missing(ids)
            }, save: { _, _ in calls.save(); return .succeeded })
            try refused(await AnnotationCloudEnvelopeCloudKit.upload([c.value], transport: transport, authorization: c.authorization))
            let reviews = try c.store.reviews(destination: c.authorization.destination)
            try check(calls.counts == (1, 0) && reviews.contains(where: { $0.outcome == .deletionConflict })
                && (try f.scalar("SELECT count(*) FROM sync_pending WHERE ck_record_id = ?;", [c.value.annotation.ckRecordId!])) == 1,
                "known remote deletion was silently recreated")
        }
        await run("duplicate_outgoing_identity_is_refused_before_network") {
            let (_, c) = try await fixture("duplicate-outgoing"), calls = Calls()
            let transport = AnnotationCloudEnvelopeCloudKit.Transport(zone: zone, fetch: { ids in
                calls.fetch(); return missing(ids)
            }, save: { _, _ in calls.save(); return .succeeded })
            try refused(await AnnotationCloudEnvelopeCloudKit.upload([c.value, c.value], transport: transport, authorization: c.authorization))
            try check(calls.counts == (0, 0), "duplicate outgoing identity performed I/O")
        }

        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(cases).write(to: root.appendingPathComponent("CASES.json"))
        print(String(decoding: try encoder.encode(cases), as: UTF8.self))
        guard cases.count == 14, cases.allSatisfy({ $0.status == "PASS" }) else {
            throw LocalCheckFailure("Conditional CloudKit transport controls failed; no live service executed")
        }
    }
}
