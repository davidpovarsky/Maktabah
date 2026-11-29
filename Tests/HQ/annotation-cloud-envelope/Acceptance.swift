import Foundation
import SQLite3
import OtzariaActionCore

struct CheckFailure: Error, CustomStringConvertible { let description: String }
func check(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
    guard try value() else { throw CheckFailure(description: message) }
}
func refuses(_ work: () throws -> Void) throws {
    do { try work() } catch { return }
    throw CheckFailure(description: "Expected refusal, but operation succeeded")
}
let digest = AnnotationExchangePlatformDigest()
let ns = AnnotationLocalEditorPersistence.namespace
let destination = try! AnnotationExchangeDestination(destination: "cloudkit", account: String(repeating: "a", count: 64), space: "fixture-zone")

struct Fixture {
    let connection: AnnotationLocalEditorConnection
    let repository = AnnotationRepository.shared
    var db: SQLiteDatabase { connection.database }
    var store: AnnotationCloudEnvelopeStore { .init(connection: connection, digest: digest) }
    var ledger: AnnotationExchangeLedger { .init(database: db, digest: digest) }

    init(_ root: URL, _ name: String) throws {
        AnnotationRepository.shared.disconnect()
        _ = try AnnotationRepository.shared.setupAnnotationsDatabase(at: root.appendingPathComponent(name))
        connection = try AnnotationRepository.shared.captureLocalEditorConnection()
    }
    func add(uuid: UUID = UUID(), book: Int = 28, preview: String = "saved rich preview", record: String? = nil) throws -> Annotation {
        let value = Annotation(id: nil, bkId: book, contentId: 2,
            range: NSRange(location: 4, length: 5), rangeDiacritics: NSRange(location: 6, length: 7),
            colorHex: "#123456", type: .underline, note: preview,
            createdAt: 1_700_000_001, context: "original context שָׁלוֹם", page: 9, part: 1,
            tags: ["עיון", "second"], ckRecordId: record ?? uuid.uuidString, lastModified: nil,
            backendLocator: .init(backend: .fixture, workKey: "fixture:\(book):2"))
        return try repository.addAnnotation(value).saved
    }
    func rich(_ annotation: Annotation, revision: Int64 = 0, previewOverride: String? = nil) throws -> AnnotationExchangeVersion {
        let uuid = UUID(uuidString: annotation.ckRecordId!)!
        try ledger.installSchema()
        let source = try ledger.captureSource(annotationUUID: uuid)
        let bytes = try TorahAnnotationEnvelopeCodec.encode(.init(namespace: ns, annotationUUID: uuid,
            originatingApp: "otzaria", source: source.metadata,
            richBody: .init(format: "org.otzaria.fixture.blocks", formatVersion: 1,
                bytes: Data([0, 255, 1, 10] + Array("complete two blocks שלום \(revision)".utf8))),
            textPreview: previewOverride ?? annotation.note ?? "", editorRevision: "fixture-original-\(revision)", title: "full note", deletionState: .active))
        var fields = try AnnotationEnvelopeJSONCodec.decodeObject(bytes)
        fields["futureOpaqueField"] = .object(["unknown": .array([.integer(9), .string("שלום")])])
        let payload = try AnnotationExchangeValidation.canonical(.object(fields))
        let result = try ledger.commitLocal(mutationID: UUID(), payload: payload,
            expectedSource: source, expectedRevision: revision)
        return try ledger.version(mutationID: result.mutationID)!
    }
    func packet(_ annotation: Annotation, version: AnnotationExchangeVersion) throws -> AnnotationCloudUploadValue {
        .init(annotation: annotation, envelope: try .init(annotation: annotation, version: version,
            source: ledger.captureSource(annotationUUID: version.annotationUUID), digest: digest))
    }
    func apply(_ packet: AnnotationCloudUploadValue, account: AnnotationLocalEditorLifetime = .init()) throws -> AnnotationCloudEnvelopeStore.Changes {
        let ann = packet.annotation, envelope = packet.envelope!
        let incoming = try AnnotationCloudEnvelope(annotation: ann, metadata: envelope.originalMetadata,
            payload: envelope.payload, digest: digest)
        return try store.importChanges(annotations: [ann], incoming: [ann.ckRecordId!: .init(annotation: ann,
            envelope: incoming, changeTag: "actual-provider-boundary-fixture")], deletions: [],
            account: account, destination: destination, repository: repository)
    }
    func scalar(_ sql: String, _ params: [Any] = []) throws -> Int64 {
        try db.fetch(query: sql, parameters: params) { $0.int64(at: 0) }.first ?? -1
    }
    func linkAndQueue(_ annotation: Annotation, first: AnnotationExchangeVersion) throws -> AnnotationExchangeLinkedDelivery {
        let origin = AnnotationExchangeNativeReadOrigin(destination: try .init(destination: "anytype-original", account: "fixture-account", space: "fixture-space"),
            objectID: "fixture-existing-object", nativeRootSHA256: String(repeating: "b", count: 64),
            nativeResponseSHA256: String(repeating: "c", count: 64))
        try db.transaction {
            try ledger.acceptNativeOrigin(origin, version: first, enableLink: true,
                expectedConsent: ledger.nativeConsentObservation(namespace: ns, annotationUUID: first.annotationUUID))
        }
        let next = try rich(annotation, revision: first.revision)
        try db.transaction { try ledger.enqueueLinkedVersion(next) }
        let link = try ledger.nativeLinks(namespace: ns, annotationUUID: first.annotationUUID).first!
        return try ledger.linkedDeliveries(for: link).last!
    }
}

@main
struct Acceptance {
    static func main() throws {
        let mode = CommandLine.arguments[1], root = URL(fileURLWithPath: CommandLine.arguments[2])
        if mode != "cases" { try cold(mode, root: root); return }
        var cases: [[String: String]] = []
        func run(_ name: String, _ body: () throws -> Void) {
            do { try body(); cases.append(["name": name, "status": "PASS"]) }
            catch { cases.append(["name": name, "status": "FAIL", "error": String(describing: error)]) }
        }
        run("rich_import_preserves_body_unknown_keys_and_rebinds_original_row") {
            let remote = try Fixture(root, "remote1"), ann = try remote.add()
            let version = try remote.rich(ann), packet = try remote.packet(ann, version: version)
            let local = try Fixture(root, "local1")
            _ = try local.add(book: 99)
            let result = try local.apply(packet)
            try check(result.added.count == 1, "original row insert missing")
            let saved = try local.ledger.currentVersion(namespace: ns, annotationUUID: version.annotationUUID)!
            let source = try local.ledger.captureSource(annotationUUID: version.annotationUUID)
            let original = try AnnotationEnvelopeJSONCodec.decodeObject(version.payload)
            let received = try AnnotationEnvelopeJSONCodec.decodeObject(saved.payload)
            try check(received["futureOpaqueField"] == original["futureOpaqueField"], "unknown fields lost")
            try check(received["richBody"] == original["richBody"], "complete rich body changed")
            try check(saved.sourceDigest == source.digest && saved.sourceDigest != version.sourceDigest, "foreign local row witness was reused")
            try check(saved.mutationID != version.mutationID, "rebound bytes reused the remote immutable mutation ID")
            try check(try local.scalar("SELECT COUNT(*) FROM otzaria_annotation_exchange_inbox WHERE payload_base64 = ?", [version.payload.base64EncodedString()]) == 1, "original remote bytes missing")
            try check(try local.scalar("SELECT COUNT(*) FROM sync_pending WHERE ck_record_id=?", [ann.ckRecordId!]) == 0, "import echoed into CloudKit queue")
            try check(try local.scalar("SELECT COUNT(*) FROM otzaria_annotation_exchange_outbox") == 0, "import invented native consent")
        }
        run("repeated_rich_import_is_idempotent") {
            let remote = try Fixture(root, "remote2"), ann = try remote.add()
            let packet = try remote.packet(ann, version: remote.rich(ann))
            let local = try Fixture(root, "local2")
            _ = try local.apply(packet); let writes = sqlite3_total_changes64(local.db.dbPointer)
            let repeated = try local.apply(packet)
            try check(repeated.added.isEmpty && repeated.updated.isEmpty, "replay reapplied note")
            try check(sqlite3_total_changes64(local.db.dbPointer) == writes, "replay changed durable rows")
        }
        run("two_device_projection_reupload_preserves_immutable_ids_without_echo_conflict") {
            let remote = try Fixture(root, "roundTripA"), ann = try remote.add()
            let original = try remote.rich(ann), packet = try remote.packet(ann, version: original)
            remote.connection.syncPending.removePendingSync(ckRecordIds: [ann.ckRecordId!])
            let local = try Fixture(root, "roundTripB")
            _ = try local.add(book: 99)
            _ = try local.apply(packet)
            let projection = try local.ledger.currentVersion(namespace: ns, annotationUUID: original.annotationUUID)!
            try check(projection.mutationID != original.mutationID && projection.payloadDigest != original.payloadDigest,
                "new projection reused original mutation identity")
            let projectedAnnotation = try local.store.annotation(record: ann.ckRecordId!)!
            let returned = try local.packet(projectedAnnotation, version: projection)
            let reopened = try Fixture(root, "roundTripA")
            let result = try reopened.apply(returned)
            try check(result.updated.isEmpty && result.added.isEmpty, "unchanged projection reapplied as a mutation")
            try check(try reopened.ledger.currentVersion(namespace: ns, annotationUUID: original.annotationUUID) == original,
                "return changed original immutable version")
            try check(try reopened.store.reviews(destination: destination).isEmpty, "unchanged return created false conflict")
            try check(try reopened.scalar("SELECT COUNT(*) FROM sync_pending WHERE ck_record_id=?", [ann.ckRecordId!]) == 0,
                "return created CloudKit echo")
        }
        run("pending_local_edit_retains_exact_remote_payload_as_conflict") {
            let remote = try Fixture(root, "remote3"), ann = try remote.add()
            let packet = try remote.packet(ann, version: remote.rich(ann))
            let local = try Fixture(root, "local3"), existing = try local.add(uuid: UUID(uuidString: ann.ckRecordId!)!, preview: "LOCAL remains")
            let result = try local.apply(packet)
            try check(result.updated.isEmpty && result.added.isEmpty, "local pending edit overwritten")
            try check(try local.store.annotation(id: existing.id!)?.note == "LOCAL remains", "local plain source changed")
            let reviews = try local.store.reviews(destination: destination)
            try check(reviews.count == 1 && reviews[0].outcome == .conflict && reviews[0].incoming == packet.envelope!.payload, "full conflict not retained")
        }
        run("unsupported_remote_version_stays_exact_and_inert") {
            let remote = try Fixture(root, "remote4"), ann = try remote.add()
            let original = try remote.packet(ann, version: remote.rich(ann)).envelope!
            var object = try AnnotationEnvelopeJSONCodec.decodeObject(original.payload)
            object["schemaVersion"] = .integer(999)
            let bytes = try AnnotationExchangeValidation.canonical(.object(object))
            let metadata = try AnnotationCloudEnvelope.Metadata(namespace: ns, annotationUUID: original.metadata.annotationUUID,
                mutationID: UUID(), revision: 1, payloadSHA256: digest.sha256(bytes), annotationSHA256: original.metadata.annotationSHA256)
            let envelope = try AnnotationCloudEnvelope(annotation: ann, metadata: metadata.bytes, payload: bytes, digest: digest)
            let local = try Fixture(root, "local4")
            let result = try local.apply(.init(annotation: ann, envelope: envelope))
            try check(result.added.isEmpty && result.updated.isEmpty, "unknown schema applied")
            let reviews = try local.store.reviews(destination: destination)
            try check(reviews.count == 1 && reviews[0].outcome == .unsupported && reviews[0].incoming == bytes, "unknown bytes not retained")
        }
        run("metadata_and_payload_tampering_refused_before_import") {
            let f = try Fixture(root, "tamper"), ann = try f.add()
            let packet = try f.packet(ann, version: f.rich(ann)), envelope = packet.envelope!
            try refuses { _ = try AnnotationCloudEnvelope(annotation: ann, metadata: envelope.originalMetadata, payload: Data("different".utf8), digest: digest) }
            var fields = try AnnotationEnvelopeJSONCodec.decodeObject(envelope.originalMetadata)
            fields["unexpected"] = .bool(true)
            try refuses { _ = try AnnotationCloudEnvelope.Metadata(bytes: AnnotationExchangeValidation.canonical(.object(fields))) }
            let duplicate = Data("{\"schemaVersion\":1,\"schemaVersion\":1}".utf8)
            try refuses { _ = try AnnotationCloudEnvelope.Metadata(bytes: duplicate) }
            var other = ann; other.ckRecordId = UUID().uuidString
            try refuses { _ = try AnnotationCloudEnvelope(annotation: other, metadata: envelope.originalMetadata, payload: envelope.payload, digest: digest) }
        }
        run("plain_record_envelope_mismatch_is_retained_conflict") {
            let remote = try Fixture(root, "remote5"), ann = try remote.add()
            let envelope = try remote.packet(ann, version: remote.rich(ann)).envelope!
            var altered = ann; altered.note = "legacy client changed the preview"
            let incoming = try AnnotationCloudEnvelope(annotation: altered, metadata: envelope.originalMetadata, payload: envelope.payload, digest: digest)
            try check(!incoming.annotationMatches, "plain/asset disagreement hidden")
            let local = try Fixture(root, "local5")
            let result = try local.apply(.init(annotation: altered, envelope: incoming))
            try check(result.added.isEmpty, "mismatched full record applied")
            try check(try local.store.reviews(destination: destination).first?.outcome == .conflict, "mismatch not retained")
        }
        run("legacy_plain_save_and_remote_delete_cannot_flatten_rich_note") {
            let f = try Fixture(root, "plainDelete"), ann = try f.add()
            let version = try f.rich(ann)
            f.connection.syncPending.removePendingSync(ckRecordIds: [ann.ckRecordId!])
            var incoming = ann; incoming.note = "plain-only replacement"; incoming.lastModified = ann.lastModified! + 1
            let first = try f.store.importChanges(annotations: [incoming], incoming: [:], deletions: [],
                account: .init(), destination: destination, repository: f.repository)
            let second = try f.store.importChanges(annotations: [], incoming: [:], deletions: [ann.ckRecordId!],
                account: .init(), destination: destination, repository: f.repository)
            try check(first.updated.isEmpty && second.deleted.isEmpty, "rich row changed by plain/delete")
            try check(try f.ledger.currentVersion(namespace: ns, annotationUUID: version.annotationUUID) == version, "rich version changed")
            try check(try Set(f.store.reviews(destination: destination).map(\.outcome.rawValue)) == ["plain_conflict", "deletion_conflict"], "conflicts absent")
        }
        run("captured_upload_contains_full_current_envelope") {
            let f = try Fixture(root, "upload"), ann = try f.add()
            let version = try f.rich(ann), owner = f.store
            let batch = try owner.captureUploads([ann], trackPending: false)
            try check(batch.items.count == 1 && batch.items[0].value.envelope?.payload == version.payload, "rich upload flattened")
            let account = AnnotationLocalEditorLifetime()
            try owner.validate(batch, account: account)
            let ack = try owner.acknowledge(batch, account: account)
            try check(try f.scalar("SELECT COUNT(*) FROM sync_pending WHERE ck_record_id=?", [ann.ckRecordId!]) == 0, "actual completion did not clear exact queue row")
            try owner.validate(ack, account: account)
        }
        run("tag_fingerprint_ignores_only_order_preserving_duplicates_and_utf8") {
            let f = try Fixture(root, "tagOrder"), first = try f.add()
            var reversed = first; reversed.tags = Array(first.tags.reversed())
            try check(try AnnotationCloudPlainRecord.bytes(first) == AnnotationCloudPlainRecord.bytes(reversed), "tag order changed record identity")
            var duplicate = first; duplicate.tags.append(first.tags[0])
            try check(try AnnotationCloudPlainRecord.bytes(first) != AnnotationCloudPlainRecord.bytes(duplicate), "duplicate tag disappeared")
            var composed = first; composed.tags = ["\u{00E9}"]
            var decomposed = first; decomposed.tags = ["e\u{0301}"]
            try check(try AnnotationCloudPlainRecord.bytes(composed) != AnnotationCloudPlainRecord.bytes(decomposed), "byte-distinct canonical variants collapsed")
        }
        run("original_tag_update_rebinds_body_without_changing_immutable_version") {
            let f = try Fixture(root, "tagProjection"), ann = try f.add(), first = try f.rich(ann)
            let pending = try f.linkAndQueue(ann, first: first)
            let prior = try f.ledger.currentVersion(namespace: ns, annotationUUID: first.annotationUUID)!
            let changed = try f.repository.addTags(["new tag"], toAnnotationIDs: [ann.id!])
            try check(changed.count == 1, "original tag method did not execute")
            let projected = try f.ledger.currentVersion(namespace: ns, annotationUUID: first.annotationUUID)!
            let source = try f.ledger.captureSource(annotationUUID: first.annotationUUID)
            try check(projected.mutationID != prior.mutationID && projected.revision == prior.revision + 1,
                "metadata reused an immutable version")
            try check(projected.sourceDigest == source.digest, "metadata left body stale")
            let before = try AnnotationEnvelopeJSONCodec.decodeObject(prior.payload)
            let after = try AnnotationEnvelopeJSONCodec.decodeObject(projected.payload)
            try check(before["richBody"] == after["richBody"] && before["futureOpaqueField"] == after["futureOpaqueField"], "tag edit changed rich/unknown body bytes")
            try check(try f.ledger.version(mutationID: prior.mutationID) == prior, "original immutable version overwritten")
            try check(try f.ledger.linkedDelivery(messageID: pending.delivery.messageID)?.state == .superseded, "obsolete undispatched source remained current")
            let owner = f.store, batch = try owner.captureUploads(changed, trackPending: false)
            try check(batch.items[0].value.envelope?.payload == projected.payload, "tag upload did not carry complete rebound body")
        }
        run("metadata_rebinding_refuses_a_changed_note_and_rolls_back_tag_transaction") {
            let f = try Fixture(root, "tagRejectBody"), ann = try f.add(), prior = try f.rich(ann)
            try refuses {
                try f.db.transaction {
                    try f.db.execute(query: "UPDATE annotations SET note='unapproved body change' WHERE id=?", parameters: [ann.id!])
                    _ = try f.repository.addTags(["new tag"], toAnnotationIDs: [ann.id!])
                }
            }
            try check(try f.store.annotation(id: ann.id!)?.note == ann.note, "rejected metadata transaction retained body write")
            try check(try f.ledger.currentVersion(namespace: ns, annotationUUID: prior.annotationUUID) == prior, "rejected metadata changed rich head")
            try check(try f.scalar("SELECT COUNT(*) FROM tags WHERE name='new tag'") == 0, "rejected metadata retained tag")
        }
        run("metadata_rebinding_refuses_a_changed_original_locator") {
            let f = try Fixture(root, "tagRejectLocator"), ann = try f.add(), prior = try f.rich(ann)
            try refuses {
                try f.db.transaction {
                    try f.db.execute(query: "UPDATE annotations SET bkId=bkId+1 WHERE id=?", parameters: [ann.id!])
                    _ = try f.repository.addTags(["new tag"], toAnnotationIDs: [ann.id!])
                }
            }
            try check(try f.store.annotation(id: ann.id!)?.bkId == ann.bkId, "locator refusal did not roll back")
            try check(try f.ledger.currentVersion(namespace: ns, annotationUUID: prior.annotationUUID) == prior, "locator was adopted as metadata")
        }
        run("metadata_rebinding_proves_full_long_note_without_preview_truncation") {
            let f = try Fixture(root, "tagLongNote"), note = String(repeating: "long original text ", count: 600)
            let ann = try f.add(preview: note), prior = try f.rich(ann, previewOverride: "short native preview")
            _ = try f.repository.addTags(["new tag"], toAnnotationIDs: [ann.id!])
            let projected = try f.ledger.currentVersion(namespace: ns, annotationUUID: prior.annotationUUID)!
            try check(try f.store.annotation(id: ann.id!)?.note == note, "metadata truncated original full note")
            try check(projected.sourceDigest == (try f.ledger.captureSource(annotationUUID: prior.annotationUUID)).digest,
                "full note source was not rebound")
        }
        run("equal_pending_replacement_cannot_acknowledge_new_work") {
            let f = try Fixture(root, "aba"), ann = try f.add(); _ = try f.rich(ann)
            let owner = f.store, batch = try owner.captureUploads([ann], trackPending: false)
            try f.connection.syncPending.addPendingSync(ckRecordId: ann.ckRecordId!, operation: "upload")
            try refuses { _ = try owner.acknowledge(batch, account: .init()) }
            try check(try f.scalar("SELECT COUNT(*) FROM sync_pending WHERE ck_record_id=?", [ann.ckRecordId!]) == 1, "new work was acknowledged")
        }
        run("retired_account_and_profile_cannot_ack_or_import") {
            let f = try Fixture(root, "retired"), ann = try f.add(), version = try f.rich(ann)
            let packet = try f.packet(ann, version: version), owner = f.store
            let batch = try owner.captureUploads([ann], trackPending: false), account = AnnotationLocalEditorLifetime()
            account.retire()
            try refuses { _ = try owner.acknowledge(batch, account: account) }
            try refuses { _ = try f.apply(packet, account: account) }
            _ = try Fixture(root, "newProfile")
            try refuses { _ = try owner.acknowledge(batch, account: .init()) }
            try refuses { _ = try f.apply(packet) }
        }
        run("plain_source_change_cannot_upload_stale_rich_body") {
            let f = try Fixture(root, "staleBody"), ann = try f.add(); _ = try f.rich(ann)
            try f.db.execute(query: "UPDATE annotations SET note='foreign update' WHERE id=?", parameters: [ann.id!])
            let changed = try f.store.annotation(id: ann.id!)!
            try refuses { _ = try f.store.captureUploads([changed], trackPending: false) }
        }
        run("external_database_write_invalidates_pending_ack") {
            let f = try Fixture(root, "external"), ann = try f.add(); _ = try f.rich(ann)
            let owner = f.store, batch = try owner.captureUploads([ann], trackPending: false)
            let before = try f.scalar("PRAGMA data_version;")
            let other = try SQLiteDatabase(path: f.connection.databaseURL.path)
            // A no-op UPDATE can leave the SQLite file unchanged. Prove a real
            // externally committed ABA write, whose final source bytes match.
            try other.execute(query: "UPDATE annotations SET note=? WHERE id=?",
                parameters: ["external committed intermediate value", ann.id!])
            try other.execute(query: "UPDATE annotations SET note=? WHERE id=?",
                parameters: [ann.note!, ann.id!])
            try check(try f.scalar("PRAGMA data_version;") != before, "external writer did not commit a file change")
            try check(try AnnotationCloudPlainRecord.bytes(owner.annotation(id: ann.id!)!)
                == AnnotationCloudPlainRecord.bytes(ann), "ABA fixture did not restore exact original bytes")
            try refuses { _ = try owner.acknowledge(batch, account: .init()) }
            try check(try f.scalar("SELECT COUNT(*) FROM sync_pending WHERE ck_record_id=?", [ann.ckRecordId!]) == 1,
                "external ABA replacement work was acknowledged")
        }
        run("closed_note_inventory_retains_backoff_and_uncertainty") {
            let f = try Fixture(root, "inventory"), ann = try f.add(), version = try f.rich(ann)
            let delivery = try f.linkAndQueue(ann, first: version)
            let before = sqlite3_total_changes64(f.db.dbPointer)
            let rows = try AnnotationOriginalEditorReplayInventory.rows(connection: f.connection, digest: digest)
            try check(rows.count == 1 && rows[0].hasPending && !rows[0].requiresReview, "closed note absent")
            try check(sqlite3_total_changes64(f.db.dbPointer) == before, "scan mutated durable state")
            try f.ledger.deferLinkedRead(delivery, now: 1000)
            let deferred = try f.ledger.linkedDelivery(messageID: delivery.delivery.messageID)!
            try check(try f.ledger.nativeReplayRows(namespace: ns).first?.notBefore == deferred.notBefore, "backoff was reset")
            try f.db.transaction { try f.ledger.markLinkedRevisionDispatch(deferred, attemptID: UUID(),
                observedRootSHA256: deferred.link.nativeRootSHA256, now: deferred.notBefore) }
            let blocked = try f.ledger.nativeReplayRows(namespace: ns)
            try check(blocked.count == 1 && blocked[0].requiresReview, "uncertain dispatch scheduled as fresh work")
            try check(try f.scalar("SELECT COUNT(*) FROM otzaria_annotation_exchange_outbox WHERE status='acknowledged'") == 0, "scan fabricated native ACK")
        }
        run("revoked_consent_removed_from_replay_without_erasing_history") {
            let f = try Fixture(root, "unlink"), ann = try f.add(), version = try f.rich(ann)
            let delivery = try f.linkAndQueue(ann, first: version)
            try f.ledger.unlinkNativeCopy(delivery.link)
            try check(try f.ledger.nativeReplayRows(namespace: ns).isEmpty, "revoked link remained eligible")
            try check(try f.ledger.linkedDelivery(messageID: delivery.delivery.messageID)?.state == .unlinked, "original history erased")
        }
        run("inventory_bound_refuses_incomplete_catalog") {
            let f = try Fixture(root, "catalogLimit"), ann = try f.add(), version = try f.rich(ann)
            _ = try f.linkAndQueue(ann, first: version)
            try refuses { _ = try f.ledger.nativeReplayRows(namespace: ns, limit: 0) }
            try check(try f.ledger.nativeReplayRows(namespace: "unrelated.namespace").isEmpty, "namespace leaked")
        }
        run("receipt_schema_shadow_rejected_without_note_change") {
            let remote = try Fixture(root, "remote6"), ann = try remote.add()
            let packet = try remote.packet(ann, version: remote.rich(ann))
            let f = try Fixture(root, "shadow")
            try f.db.execute(query: "CREATE TEMP TABLE otzaria_annotation_cloud_import_receipts (fake TEXT)")
            try refuses { _ = try f.apply(packet) }
            try check(try f.scalar("SELECT COUNT(*) FROM annotations") == 0, "refused schema committed a note")
        }
        run("portable_original_record_witness_decodes_without_local_row_identity") {
            let f = try Fixture(root, "portableWitness"), ann = try f.add()
            let bytes = try AnnotationCloudPlainRecord.bytes(ann)
            let decoded = try AnnotationCloudPlainRecord.annotation(bytes: bytes)
            try check(decoded.id == nil && decoded.ckRecordId == ann.ckRecordId,
                "portable witness supplied a device-local row identity")
            try check(try AnnotationCloudPlainRecord.bytes(decoded) == bytes, "portable witness changed exact original fields")
        }
        run("acked_local_rich_head_is_not_replaced_by_newer_remote_timestamp") {
            let uuid = UUID(), remote = try Fixture(root, "ackedRemote"), incoming = try remote.add(uuid: uuid, preview: "received body")
            let packet = try remote.packet(incoming, version: remote.rich(incoming))
            let f = try Fixture(root, "ackedLocal"), ann = try f.add(uuid: uuid, preview: "local current body")
            let previous = try f.rich(ann), owner = f.store, account = AnnotationLocalEditorLifetime()
            let batch = try owner.captureUploads([ann], trackPending: false)
            _ = try owner.acknowledge(batch, account: account, destination: destination)
            let changes = try f.apply(packet)
            try check(changes.added.isEmpty && changes.updated.isEmpty
                && (try f.ledger.currentVersion(namespace: ns, annotationUUID: uuid)) == previous,
                "remote timestamp silently won over an ACKed rich head")
            try check(try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).count == 1,
                "ACKed conflict was not reviewable")
        }
        run("explicit_keep_local_authorizes_only_the_exact_displayed_server_version") {
            let uuid = UUID(), remote = try Fixture(root, "keepRemote"), received = try remote.add(uuid: uuid, preview: "remote choice")
            let packet = try remote.packet(received, version: remote.rich(received))
            let f = try Fixture(root, "keepLocal"), ann = try f.add(uuid: uuid, preview: "local choice")
            _ = try f.rich(ann); _ = try f.apply(packet)
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            let snapshot = try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).first!
            try check(snapshot.canKeepLocal && snapshot.canAcceptIncoming, "supported exact review choices missing")
            _ = try owner.resolve(snapshot, choice: .keepLocal, account: account, repository: f.repository)
            let outgoing = try owner.captureUploads([ann], trackPending: false).items[0].value
            let observed = AnnotationCloudIncoming(annotation: received, envelope: packet.envelope!, changeTag: "actual-provider-boundary-fixture")
            let writes = sqlite3_total_changes64(f.db.dbPointer)
            try check(try owner.authorizeUpload(outgoing, remote: .rich(observed), destination: destination, account: account),
                "exact explicit keep-local choice was lost")
            try check(sqlite3_total_changes64(f.db.dbPointer) == writes, "allowed upload changed pending witness")
            let changed = AnnotationCloudIncoming(annotation: received, envelope: packet.envelope!, changeTag: "different-server-generation")
            try check(try !owner.authorizeUpload(outgoing, remote: .rich(changed), destination: destination, account: account),
                "old confirmation authorized a later server generation")
            try refuses { _ = try owner.resolve(snapshot, choice: .acceptIncoming, account: account, repository: f.repository) }
        }
        run("explicit_accept_incoming_preserves_both_immutable_versions_and_raw_inbox") {
            let uuid = UUID(), remote = try Fixture(root, "acceptRemote"), received = try remote.add(uuid: uuid, preview: "received complete note")
            let remoteVersion = try remote.rich(received), packet = try remote.packet(received, version: remoteVersion)
            let f = try Fixture(root, "acceptLocal"), ann = try f.add(uuid: uuid, preview: "kept previous complete note")
            let previous = try f.rich(ann); _ = try f.apply(packet)
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            let snapshot = try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).first!
            let applied = try owner.resolve(snapshot, choice: .acceptIncoming, account: account, repository: f.repository)!
            let current = try f.ledger.currentVersion(namespace: ns, annotationUUID: uuid)!
            try check(applied.id == ann.id && applied.ckRecordId == ann.ckRecordId && applied.note == received.note,
                "reviewed import replaced identity or failed original row update")
            try check(current.mutationID != remoteVersion.mutationID && current.mutationID != previous.mutationID
                && current.revision == previous.revision + 1, "review reused a remote immutable mutation identity")
            try check(try f.ledger.version(mutationID: previous.mutationID) == previous, "review erased previous rich version")
            let oldFields = try AnnotationEnvelopeJSONCodec.decodeObject(remoteVersion.payload)
            let acceptedFields = try AnnotationEnvelopeJSONCodec.decodeObject(current.payload)
            try check(oldFields["richBody"] == acceptedFields["richBody"]
                && oldFields["futureOpaqueField"] == acceptedFields["futureOpaqueField"], "review flattened rich/unknown bytes")
            try check(try f.scalar("SELECT COUNT(*) FROM otzaria_annotation_exchange_inbox WHERE payload_base64=?", [remoteVersion.payload.base64EncodedString()]) == 1,
                "review erased exact received payload")
            try check(try f.scalar("SELECT COUNT(*) FROM sync_pending WHERE ck_record_id=?", [ann.ckRecordId!]) == 0,
                "accepted remote echoed old local upload")
            try check(try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).isEmpty,
                "committed resolution remained unacknowledged")
            try refuses { _ = try owner.resolve(snapshot, choice: .acceptIncoming, account: account, repository: f.repository) }
        }
        run("stale_review_cannot_adopt_equal_pending_replacement_or_foreign_account") {
            let uuid = UUID(), remote = try Fixture(root, "staleReviewRemote"), received = try remote.add(uuid: uuid)
            let packet = try remote.packet(received, version: remote.rich(received))
            let f = try Fixture(root, "staleReviewLocal"), ann = try f.add(uuid: uuid)
            _ = try f.rich(ann); _ = try f.apply(packet)
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            let snapshot = try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).first!
            try refuses { _ = try owner.resolve(snapshot, choice: .keepLocal, account: .init(), repository: f.repository) }
            try f.connection.syncPending.addPendingSync(ckRecordId: ann.ckRecordId!, operation: "upload")
            try refuses { _ = try owner.resolve(snapshot, choice: .acceptIncoming, account: account, repository: f.repository) }
            let otherZone = try AnnotationExchangeDestination(destination: "cloudkit", account: destination.account, space: "different-zone")
            try check(try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: otherZone, account: account).isEmpty,
                "receipt escaped its original account/zone")
            try check(try owner.reviews(destination: otherZone).isEmpty, "compact review enumeration escaped the exact private zone")
        }
        run("explicit_rich_review_cannot_discard_pending_or_uncertain_native_delivery") {
            let uuid = UUID(), remote = try Fixture(root, "linkedReviewRemote"), received = try remote.add(uuid: uuid)
            let packet = try remote.packet(received, version: remote.rich(received))
            let f = try Fixture(root, "linkedReviewLocal"), ann = try f.add(uuid: uuid), first = try f.rich(ann)
            let delivery = try f.linkAndQueue(ann, first: first); _ = try f.apply(packet)
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            var snapshot = try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).first!
            try check(!snapshot.canAcceptIncoming, "pending linked native mutation was discardable")
            try refuses { _ = try owner.resolve(snapshot, choice: .acceptIncoming, account: account, repository: f.repository) }
            try f.db.transaction { try f.ledger.markLinkedRevisionDispatch(delivery, attemptID: UUID(),
                observedRootSHA256: delivery.link.nativeRootSHA256, now: delivery.notBefore) }
            snapshot = try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).first!
            try check(!snapshot.canAcceptIncoming, "possible native dispatch became discardable")
            try refuses { _ = try owner.resolve(snapshot, choice: .acceptIncoming, account: account, repository: f.repository) }
        }
        run("known_remote_deletion_requires_explicit_current_local_review") {
            let f = try Fixture(root, "knownDeletion"), ann = try f.add(); _ = try f.rich(ann)
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            var batch = try owner.captureUploads([ann], trackPending: false)
            _ = try owner.acknowledge(batch, account: account, destination: destination)
            try f.connection.syncPending.addPendingSync(ckRecordId: ann.ckRecordId!, operation: "upload")
            batch = try owner.captureUploads([ann], trackPending: false)
            try check(try !owner.authorizeUpload(batch.items[0].value, remote: .missing, destination: destination, account: account),
                "known deleted server note was silently recreated")
            let snapshot = try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).first!
            try check(snapshot.kind == .deletion && snapshot.canKeepLocal && snapshot.canAcceptIncoming,
                "deletion review did not retain original note safely")
            _ = try owner.resolve(snapshot, choice: .keepLocal, account: account, repository: f.repository)
            let value = try owner.captureUploads([ann], trackPending: false).items[0].value
            try check(try owner.authorizeUpload(value, remote: .missing, destination: destination, account: account),
                "explicit reviewed restoration was not retained")
        }
        run("known_immutable_ancestor_requires_exact_retained_original_plain_witness") {
            let f = try Fixture(root, "ancestorProof"), ann = try f.add(), first = try f.rich(ann)
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            let previous = try owner.captureUploads([ann], trackPending: false)
            _ = try owner.acknowledge(previous, account: account, destination: destination)
            _ = try f.rich(ann, revision: first.revision)
            try f.connection.syncPending.addPendingSync(ckRecordId: ann.ckRecordId!, operation: "upload")
            let outgoing = try owner.captureUploads([ann], trackPending: false).items[0].value
            let old = previous.items[0].value
            let genuine = AnnotationCloudIncoming(annotation: old.annotation, envelope: old.envelope!, changeTag: "original-server-generation")
            let writes = sqlite3_total_changes64(f.db.dbPointer)
            try check(try owner.authorizeUpload(outgoing, remote: .rich(genuine), destination: destination, account: account),
                "actual retained immutable ancestor was rejected")
            try check(sqlite3_total_changes64(f.db.dbPointer) == writes, "ancestry check changed ACK witness")
            var changed = old.annotation; changed.note = "different rich record plain fields"
            let meta = old.envelope!.metadata
            let replacement = try AnnotationCloudEnvelope.Metadata(namespace: meta.namespace, annotationUUID: meta.annotationUUID,
                mutationID: meta.mutationID, revision: meta.revision, payloadSHA256: meta.payloadSHA256,
                annotationSHA256: digest.sha256(AnnotationCloudPlainRecord.bytes(changed)))
            let forged = try AnnotationCloudEnvelope(annotation: changed, metadata: replacement.bytes,
                payload: old.envelope!.payload, digest: digest)
            try check(forged.annotationMatches, "fixture did not recompute its own server-supplied plain hash")
            try check(try !owner.authorizeUpload(outgoing, remote: .rich(.init(annotation: changed, envelope: forged,
                changeTag: "changed-server-generation")), destination: destination, account: account),
                "same rich payload plus self-declared changed plain hash inherited authority")
        }
        run("explicit_deletion_retains_rich_history_unlinks_native_copy_and_emits_no_echo") {
            let f = try Fixture(root, "acceptDeletion"), ann = try f.add(), previous = try f.rich(ann)
            let origin = AnnotationExchangeNativeReadOrigin(destination: try .init(destination: "anytype-original",
                account: "fixture-account", space: "fixture-space"), objectID: "retained-remote-copy",
                nativeRootSHA256: String(repeating: "b", count: 64), nativeResponseSHA256: String(repeating: "c", count: 64))
            try f.db.transaction {
                try f.ledger.acceptNativeOrigin(origin, version: previous, enableLink: true,
                    expectedConsent: f.ledger.nativeConsentObservation(namespace: ns, annotationUUID: previous.annotationUUID))
            }
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            _ = try owner.importChanges(annotations: [], incoming: [:], deletions: [ann.ckRecordId!],
                account: account, destination: destination, repository: f.repository)
            let snapshot = try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).first!
            try check(snapshot.kind == .deletion && snapshot.canAcceptIncoming, "supported deletion unavailable")
            let result = try owner.resolve(snapshot, choice: .acceptIncoming, account: account, repository: f.repository)
            try check(result == nil && (try f.repository.loadAnnotationById(ann.id!)) == nil, "original annotation survived accepted deletion")
            let current = try f.ledger.currentVersion(namespace: ns, annotationUUID: previous.annotationUUID)!
            guard case .supported(let tombstone, _) = try TorahAnnotationEnvelopeCodec.decode(current.payload) else {
                throw CheckFailure(description: "original tombstone was not readable")
            }
            try check(tombstone.deletionState == .tombstone && tombstone.richBody == nil
                && current.revision == previous.revision + 1, "original ledger tombstone absent")
            try check(try f.ledger.version(mutationID: previous.mutationID) == previous, "complete old rich body was removed")
            let retained = try f.ledger.nativeLinks(namespace: ns, annotationUUID: previous.annotationUUID, activeOnly: false)
            try check(retained.count == 1 && !retained[0].active && retained[0].objectID == origin.objectID,
                "explicit local deletion discarded native object identity or retained active linkage")
            try check(try f.scalar("SELECT COUNT(*) FROM sync_pending WHERE ck_record_id=?", [ann.ckRecordId!]) == 0
                && f.scalar("SELECT COUNT(*) FROM otzaria_annotation_exchange_outbox") == 0,
                "accepted CloudKit deletion queued an outgoing delete or native mutation")
            try check(try f.scalar("SELECT COUNT(*) FROM otzaria_annotation_cloud_import_receipts WHERE receipt_id=? AND resolved_by IS NOT NULL AND annotation_base64=?",
                [snapshot.id, AnnotationCloudPlainRecord.bytes(ann).base64EncodedString()]) == 1,
                "full original plain record or atomic resolution was lost")
            try refuses { _ = try owner.resolve(snapshot, choice: .acceptIncoming, account: account, repository: f.repository) }
        }
        run("explicit_plain_legacy_deletion_preserves_full_receipt_and_original_identity") {
            let f = try Fixture(root, "plainDeletion"), ann = try f.add(preview: String(repeating: "完整ש", count: 3_000),
                record: "legacy_28_2_4_1700000001")
            let uuid = try AnnotationExchangeIdentity.expectedIdentity(originalRecordID: ann.ckRecordId!)
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            _ = try owner.importChanges(annotations: [], incoming: [:], deletions: [ann.ckRecordId!],
                account: account, destination: destination, repository: f.repository)
            let snapshot = try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).first!
            try check(snapshot.canAcceptIncoming && !(try f.ledger.captureSource(annotationUUID: uuid)).exists,
                "inert review registered a legacy source or disabled supported deletion")
            _ = try owner.resolve(snapshot, choice: .acceptIncoming, account: account, repository: f.repository)
            try check(try f.repository.loadAnnotationById(ann.id!) == nil, "original plain row was not deleted")
            try check(try f.scalar("SELECT COUNT(*) FROM otzaria_annotation_cloud_import_receipts WHERE receipt_id=? AND resolved_by IS NOT NULL AND annotation_base64=?",
                [snapshot.id, AnnotationCloudPlainRecord.bytes(ann).base64EncodedString()]) == 1,
                "full long plain note was truncated or lost during deletion")
            try check(try f.scalar("SELECT COUNT(*) FROM otzaria_annotation_exchange_legacy_identities WHERE annotation_uuid=?",
                [uuid.uuidString]) == 1, "explicit legacy identity was lost")
        }
        run("deletion_refuses_uncertain_native_work_even_after_explicit_unlink") {
            let f = try Fixture(root, "uncertainDeletion"), ann = try f.add(), first = try f.rich(ann)
            let pending = try f.linkAndQueue(ann, first: first)
            try f.db.transaction {
                try f.ledger.markLinkedRevisionDispatch(pending, attemptID: UUID(),
                    observedRootSHA256: pending.link.nativeRootSHA256, now: pending.notBefore)
                try f.ledger.unlinkNativeCopy(pending.link)
            }
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            _ = try owner.importChanges(annotations: [], incoming: [:], deletions: [ann.ckRecordId!],
                account: account, destination: destination, repository: f.repository)
            let snapshot = try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).first!
            try check(snapshot.canKeepLocal && !snapshot.canAcceptIncoming, "unlink hid uncertain native dispatch")
            try refuses { _ = try owner.resolve(snapshot, choice: .acceptIncoming, account: account, repository: f.repository) }
            try check(try f.repository.loadAnnotationById(ann.id!) != nil, "uncertain native work lost its original source")
        }
        run("legacy_keep_local_reopen_binds_real_source_and_refuses_recreated_row") {
            let f = try Fixture(root, "legacyKeep"), ann = try f.add(record: "legacy_28_2_4_1700000001")
            let uuid = try AnnotationExchangeIdentity.expectedIdentity(originalRecordID: ann.ckRecordId!)
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            _ = try owner.importChanges(annotations: [], incoming: [:], deletions: [ann.ckRecordId!],
                account: account, destination: destination, repository: f.repository)
            let snapshot = try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).first!
            try check(!(try f.ledger.captureSource(annotationUUID: uuid)).exists, "read-only review registered identity")
            _ = try owner.resolve(snapshot, choice: .keepLocal, account: account, repository: f.repository)
            try check(try f.ledger.captureSource(annotationUUID: uuid).exists, "explicit legacy choice retained absent source witness")
            let reopened = try Fixture(root, "legacyKeep"), live = try reopened.repository.loadAnnotationById(ann.id!)!
            let replayOwner = reopened.store, replayAccount = AnnotationLocalEditorLifetime()
            let outgoing = try replayOwner.captureUploads([live], trackPending: false).items[0].value
            try check(try replayOwner.authorizeUpload(outgoing, remote: .missing, destination: destination, account: replayAccount),
                "legitimate source-bound choice was not durable across original DB reopen")
            let replacementID = ann.id! + 1000
            try reopened.db.execute(query: "UPDATE annotation_tags SET annotationId=? WHERE annotationId=?;", parameters: [replacementID, ann.id!])
            try reopened.db.execute(query: "UPDATE annotations SET id=? WHERE id=?;", parameters: [replacementID, ann.id!])
            let replacement = try reopened.repository.loadAnnotationById(replacementID)!
            try check(try AnnotationCloudPlainRecord.bytes(replacement) == AnnotationCloudPlainRecord.bytes(live),
                "replacement fixture changed portable plain fields")
            let replaced = try replayOwner.captureUploads([replacement], trackPending: false).items[0].value
            try check(try !replayOwner.authorizeUpload(replaced, remote: .missing, destination: destination, account: replayAccount),
                "same portable fields on another original row inherited durable overwrite authorization")
        }
        run("same_mutation_inbound_echo_requires_exact_current_plain_and_source") {
            let f = try Fixture(root, "exactEcho"), ann = try f.add(), version = try f.rich(ann)
            let original = try f.packet(ann, version: version)
            var changed = ann; changed.note = "remote metadata changed its own plain hash"
            let meta = original.envelope!.metadata
            let replacement = try AnnotationCloudEnvelope.Metadata(namespace: meta.namespace, annotationUUID: meta.annotationUUID,
                mutationID: meta.mutationID, revision: meta.revision, payloadSHA256: meta.payloadSHA256,
                annotationSHA256: digest.sha256(AnnotationCloudPlainRecord.bytes(changed)))
            let envelope = try AnnotationCloudEnvelope(annotation: changed, metadata: replacement.bytes,
                payload: version.payload, digest: digest)
            _ = try f.apply(.init(annotation: changed, envelope: envelope))
            try check(try f.store.reviews(destination: destination).map(\.outcome) == [.conflict],
                "same immutable body concealed changed plain fields as an echo")
            try check(try f.ledger.currentVersion(namespace: ns, annotationUUID: version.annotationUUID) == version,
                "rejected plain/body mismatch changed the local head")
        }
        run("retained_origin_inbound_echo_requires_exact_accepted_remote_plain_witness") {
            let remote = try Fixture(root, "originEchoRemote"), ann = try remote.add(), version = try remote.rich(ann)
            let original = try remote.packet(ann, version: version)
            let f = try Fixture(root, "originEchoLocal")
            let imported = try f.apply(original).added.first!
            var changed = ann; changed.note = "changed fields on the same imported origin"
            let meta = original.envelope!.metadata
            let replacement = try AnnotationCloudEnvelope.Metadata(namespace: meta.namespace, annotationUUID: meta.annotationUUID,
                mutationID: meta.mutationID, revision: meta.revision, payloadSHA256: meta.payloadSHA256,
                annotationSHA256: digest.sha256(AnnotationCloudPlainRecord.bytes(changed)))
            let envelope = try AnnotationCloudEnvelope(annotation: changed, metadata: replacement.bytes,
                payload: version.payload, digest: digest)
            _ = try f.apply(.init(annotation: changed, envelope: envelope))
            try check(try f.store.reviews(destination: destination).map(\.outcome) == [.conflict],
                "retained origin concealed changed remote plain fields as an echo")
            try check(try f.repository.loadAnnotationById(imported.id!)?.note == ann.note, "origin conflict overwrote original note")
        }
        run("unknown_remote_rich_format_remains_saved_but_cannot_be_accepted") {
            let uuid = UUID(), remote = try Fixture(root, "unknownReviewRemote"), ann = try remote.add(uuid: uuid)
            let version = try remote.rich(ann), original = try remote.packet(ann, version: version)
            var fields = try AnnotationEnvelopeJSONCodec.decodeObject(version.payload)
            fields["schemaVersion"] = .integer(999)
            let payload = try AnnotationExchangeValidation.canonical(.object(fields)), meta = original.envelope!.metadata
            let metadata = try AnnotationCloudEnvelope.Metadata(namespace: meta.namespace, annotationUUID: uuid,
                mutationID: meta.mutationID, revision: meta.revision, payloadSHA256: digest.sha256(payload),
                annotationSHA256: meta.annotationSHA256)
            let envelope = try AnnotationCloudEnvelope(annotation: ann, metadata: metadata.bytes, payload: payload, digest: digest)
            let f = try Fixture(root, "unknownReviewLocal"), local = try f.add(uuid: uuid); _ = try f.rich(local)
            _ = try f.apply(.init(annotation: ann, envelope: envelope))
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            let snapshot = try owner.reviewSnapshots(annotationID: local.id, expectedRecordID: local.ckRecordId, destination: destination, account: account).first!
            try check(snapshot.kind == .unsupported && !snapshot.canAcceptIncoming, "unknown format became a decoded edit")
            try refuses { _ = try owner.resolve(snapshot, choice: .acceptIncoming, account: account, repository: f.repository) }
            try check(try f.scalar("SELECT COUNT(*) FROM otzaria_annotation_exchange_inbox WHERE payload_base64=?", [payload.base64EncodedString()]) == 1,
                "unsupported complete bytes disappeared")
        }
        run("selected_note_row_id_reuse_cannot_adopt_another_original_record_conflict") {
            let f = try Fixture(root, "selectedIdentity"), selected = try f.add(preview: "original selected note")
            let replacement = try f.add(preview: "another record that reused the local row")
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            _ = try owner.importChanges(annotations: [], incoming: [:], deletions: [replacement.ckRecordId!],
                account: account, destination: destination, repository: f.repository)
            // Actual original deletion, followed by a real local-row identity
            // reuse, models a profile/database writer while OS lookup awaits.
            try f.db.transaction {
                _ = try f.repository.applyCloudKitDeletions(recordIdsToDelete: [selected.ckRecordId!], database: f.db)
                try f.db.execute(query: "UPDATE annotation_tags SET annotationId=? WHERE annotationId=?;",
                    parameters: [selected.id!, replacement.id!])
                try f.db.execute(query: "UPDATE annotations SET id=? WHERE id=?;",
                    parameters: [selected.id!, replacement.id!])
            }
            let writes = sqlite3_total_changes64(f.db.dbPointer)
            try refuses {
                _ = try owner.reviewSnapshots(annotationID: selected.id, expectedRecordID: selected.ckRecordId,
                    destination: destination, account: account)
            }
            try refuses {
                _ = try owner.reviewSnapshots(annotationID: selected.id, expectedRecordID: nil,
                    destination: destination, account: account)
            }
            try refuses {
                _ = try owner.reviewSnapshots(annotationID: nil, expectedRecordID: selected.ckRecordId,
                    destination: destination, account: account)
            }
            let correct = try owner.reviewSnapshots(annotationID: selected.id, expectedRecordID: replacement.ckRecordId,
                destination: destination, account: account)
            let global = try owner.reviewSnapshots(annotationID: nil, expectedRecordID: nil,
                destination: destination, account: account)
            try check(correct.count == 1 && global.map(\.id) == correct.map(\.id)
                && sqlite3_total_changes64(f.db.dbPointer) == writes,
                "explicit matching/global discovery changed state or lost the genuine replacement conflict")
        }
        run("account_retirement_and_profile_retirement_refuse_displayed_conflict_resolution") {
            let uuid = UUID(), remote = try Fixture(root, "retireReviewRemote"), received = try remote.add(uuid: uuid)
            let packet = try remote.packet(received, version: remote.rich(received))
            let f = try Fixture(root, "retireReviewLocal"), ann = try f.add(uuid: uuid); _ = try f.rich(ann); _ = try f.apply(packet)
            let owner = f.store, account = AnnotationLocalEditorLifetime()
            let snapshot = try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: account).first!
            account.retire()
            try refuses { _ = try owner.resolve(snapshot, choice: .keepLocal, account: account, repository: f.repository) }
            let secondAccount = AnnotationLocalEditorLifetime()
            let second = try owner.reviewSnapshots(annotationID: ann.id, expectedRecordID: ann.ckRecordId, destination: destination, account: secondAccount).first!
            f.connection.lifetime.retire()
            try refuses { _ = try owner.resolve(second, choice: .acceptIncoming, account: secondAccount, repository: f.repository) }
        }
        let data = try JSONSerialization.data(withJSONObject: cases, options: [.sortedKeys, .prettyPrinted])
        try data.write(to: root.appendingPathComponent("CASES.json"))
        print(String(decoding: data, as: UTF8.self))
        guard cases.allSatisfy({ $0["status"] == "PASS" }) else { throw CheckFailure(description: "Component failures retained") }
    }

    static func cold(_ mode: String, root: URL) throws {
        let f = try Fixture(root, "cold-profile")
        if mode == "cold-write" {
            let annotation = try f.add(), first = try f.rich(annotation)
            _ = try f.linkAndQueue(annotation, first: first)
        }
        let rows = try AnnotationOriginalEditorReplayInventory.rows(connection: f.connection, digest: digest)
        try check(rows.count == 1 && rows[0].hasPending && !rows[0].requiresReview, "cold durable pending lost")
        let pending = try f.scalar("SELECT COUNT(*) FROM sync_pending WHERE operation='upload'")
        let value: [String: Any] = ["pid": ProcessInfo.processInfo.processIdentifier,
            "rows": rows.map { $0.link.id.uuidString }, "pending": pending,
            "status": "PASS_DURABLE_SQLITE_PROCESS_REOPEN", "native_session_reconstructed": false]
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys, .prettyPrinted])
            .write(to: root.appendingPathComponent(mode + ".json"))
    }
}
