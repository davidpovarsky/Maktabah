import Foundation
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

// Explicit host/session boundary values. No database, native renderer or SDK
// implementation is supplied by these fixtures. The original saved adapter,
// projection and Notebook SDK contract values are compiled without body edits.
struct Annotation: Sendable {
    var id: Int64? = 17
    var note: String? = "Original source שלום"
    var resolvedBookTitle = "Original book"
}
enum MarkdownStyler { static let imageExtensions: Set<String> = ["png"] }
enum AnnotationLocalEditorError: Error { case retired, unsupportedBody, wrongOwner }
enum AnnotationExchangeError: Error { case staleSource, staleRevision }
enum TorahAnnotationPayloadLimits { static let maximumBodyBytes = 8_388_608 }
struct TorahAnnotationEnvelope: Sendable {
    struct RichBody: Sendable { let format: String; let formatVersion: Int64; let bytes: Data }
    enum DeletionState: Sendable { case active, deleted }
    let annotationUUID: UUID
    let deletionState: DeletionState
    let source: [String: String]
    let richBody: RichBody?
}
enum EnvelopeDocument: Sendable {
    case supported(TorahAnnotationEnvelope, Data)
    case unsupported(Data)
    var originalBytes: Data {
        switch self { case .supported(_, let bytes), .unsupported(let bytes): bytes }
    }
}
struct SourceWitness: Sendable, Equatable {
    let exists: Bool
    let annotationUUID: UUID
    let metadata: [String: String]
    let digest: String
    let canonicalBytes: Data
}
struct Version: Sendable, Equatable {
    let mutationID: UUID
    let payloadDigest: String
    let sourceDigest: String
    let destinationsJSON: String
}
struct AnnotationLocalEditorSnapshot: Sendable {
    let annotation: Annotation
    let annotationUUID: UUID
    let databaseURL: URL
    let revision: Int64
    let document: EnvelopeDocument?
    let source: SourceWitness
    let version: Version?
}
struct AnnotationExchangeCommit: Sendable {
    let mutationID: UUID
    let namespace: String
    let annotationUUID: UUID
    let revision: Int64
    let payloadDigest: String
}
struct AnnotationLocalEditorCommitted: Sendable {
    let receipt: AnnotationExchangeCommit
    let snapshot: AnnotationLocalEditorSnapshot
}
enum AnnotationLocalEditorOutcome: Sendable {
    case committed(AnnotationLocalEditorCommitted)
    case completedWithoutOwnership(AnnotationExchangeCommit)
}
final class AnnotationLocalEditorIntent {
    let mutationID: UUID
    let snapshot: AnnotationLocalEditorSnapshot
    let body: TorahAnnotationEnvelope.RichBody
    init(mutationID: UUID, snapshot: AnnotationLocalEditorSnapshot, body: TorahAnnotationEnvelope.RichBody) {
        self.mutationID = mutationID; self.snapshot = snapshot; self.body = body
    }
}
struct AnnotationEditorPreferenceScope {
    let profileID: UUID
    let documentID: String
    init(profileID: UUID, documentID: String) throws {
        self.profileID = profileID; self.documentID = documentID
    }
}
enum AnnotationLocalEditorPersistence { static let namespace = "otzaria.local.annotation" }
enum AnnotationExchangeValidation {
    static func identifier(_ value: String) -> Bool { !value.isEmpty && value.utf8.count <= 512 }
    static func digest(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}
enum FixtureFailure: Error { case lostAcknowledgement, test(String) }
@MainActor
func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    guard condition() else { throw FixtureFailure.test(message) }
}

@MainActor
final class SourceOwner: NotebookAnnotationSourceOwner {
    let annotationID: Int64 = 17
    let annotationUUID: UUID
    let profileID = UUID()
    var isCurrent = true
    init(_ id: UUID) { annotationUUID = id }
    func requireCurrent() throws { if !isCurrent { throw AnnotationLocalEditorError.retired } }
    func retire() { isCurrent = false }
}

@MainActor
final class LocalOwner: NotebookAnnotationLocalSession {
    enum Reply: CaseIterable {
        case valid, unsupportedEnvelope, unsupportedBody, missingSource, sourceMismatch
        case snapshotMismatch, returnedSourceMismatch, completedWithoutOwnership, retiredAfterCommit
        case malformedReceipt, lostAcknowledgement, staleSource
    }
    let annotationUUID: UUID
    let databaseURL: URL
    var isCurrent = true
    var snapshot: AnnotationLocalEditorSnapshot
    var reply = Reply.valid
    var prepared: [AnnotationLocalEditorIntent] = []
    var submitted: [AnnotationLocalEditorIntent] = []
    var lastReceipt: AnnotationExchangeCommit?
    var readCount = 0
    var onRead: (@MainActor () async throws -> Void)?

    init() {
        annotationUUID = UUID()
        databaseURL = URL(fileURLWithPath: "/fixture-owned/annotations.sqlite")
        let witness = SourceWitness(exists: true, annotationUUID: annotationUUID,
            metadata: ["work": "original"], digest: String(repeating: "a", count: 64),
            canonicalBytes: Data("source provenance".utf8))
        snapshot = .init(annotation: Annotation(), annotationUUID: annotationUUID,
            databaseURL: databaseURL, revision: 0, document: nil, source: witness, version: nil)
    }
    func retire() { isCurrent = false }
    func read() async throws -> AnnotationLocalEditorSnapshot {
        readCount += 1
        try await onRead?()
        return snapshot
    }
    func prepareSave(snapshot: AnnotationLocalEditorSnapshot, mutationID: UUID,
                     body: TorahAnnotationEnvelope.RichBody, textPreview: String,
                     editorRevision: String?) throws -> AnnotationLocalEditorIntent {
        let intent = AnnotationLocalEditorIntent(mutationID: mutationID, snapshot: snapshot, body: body)
        prepared.append(intent)
        return intent
    }
    func save(_ intent: AnnotationLocalEditorIntent) async throws -> AnnotationLocalEditorOutcome {
        submitted.append(intent)
        if reply == .lostAcknowledgement { throw FixtureFailure.lostAcknowledgement }
        if reply == .staleSource { throw AnnotationExchangeError.staleSource }
        let receipt = AnnotationExchangeCommit(
            mutationID: reply == .malformedReceipt ? UUID() : intent.mutationID,
            namespace: AnnotationLocalEditorPersistence.namespace, annotationUUID: annotationUUID,
            revision: 1, payloadDigest: String(repeating: "b", count: 64))
        lastReceipt = receipt
        if reply == .completedWithoutOwnership { return .completedWithoutOwnership(receipt) }
        let metadata = intent.snapshot.source.metadata
        let body: TorahAnnotationEnvelope.RichBody
        if reply == .unsupportedBody {
            body = .init(format: "unrecognized-original-body", formatVersion: 1, bytes: intent.body.bytes)
        } else if reply == .returnedSourceMismatch {
            body = .init(format: intent.body.format, formatVersion: 1, bytes: Data("different body".utf8))
        } else { body = intent.body }
        let envelope = TorahAnnotationEnvelope(annotationUUID: annotationUUID, deletionState: .active,
            source: reply == .sourceMismatch ? ["work": "different"] : metadata, richBody: body)
        let witness = SourceWitness(exists: reply != .missingSource, annotationUUID: annotationUUID,
            metadata: metadata, digest: intent.snapshot.source.digest,
            canonicalBytes: intent.snapshot.source.canonicalBytes)
        var annotation = intent.snapshot.annotation
        annotation.note = String(data: body.bytes, encoding: .utf8)
        let committed = AnnotationLocalEditorSnapshot(annotation: annotation, annotationUUID: annotationUUID,
            databaseURL: databaseURL, revision: reply == .snapshotMismatch ? 2 : 1,
            document: reply == .unsupportedEnvelope ? .unsupported(Data("opaque future envelope".utf8))
                : .supported(envelope, Data("complete acknowledged original envelope".utf8)),
            source: witness, version: .init(mutationID: intent.mutationID,
                payloadDigest: receipt.payloadDigest, sourceDigest: witness.digest, destinationsJSON: "[]"))
        snapshot = committed
        if reply == .retiredAfterCommit { retire() }
        return .committed(.init(receipt: receipt, snapshot: committed))
    }
}

@MainActor
final class Fixture {
    let local = LocalOwner()
    let owner: SourceOwner
    let storage: NotebookAnnotationStorage
    init() throws {
        owner = SourceOwner(local.annotationUUID)
        storage = try NotebookAnnotationStorage(local: local, sourceOwner: owner, inspected: local.snapshot)
    }
    func load() async throws -> NotebookEditorDocument {
        try await storage.load(documentID: local.annotationUUID.uuidString)
    }
}

@main
struct Cases {
    @MainActor
    static func main() async {
        var tests: [(String, @MainActor () async throws -> Void)] = []
        for reply in [LocalOwner.Reply.unsupportedEnvelope, .unsupportedBody, .missingSource, .sourceMismatch,
                      .snapshotMismatch, .returnedSourceMismatch] {
            tests.append(("Committed\(reply)RetainsReceiptAndNeverRedispatches", {
                let f = try Fixture()
                let baseline = try await f.load()
                let changes = NotebookEditorChanges(source: "Complete original draft Cafe\u{0301} שלום")
                f.local.reply = reply
                do {
                    _ = try await f.storage.save(changes: changes, basedOn: baseline)
                    throw FixtureFailure.test("Invalid post-COMMIT snapshot was published")
                } catch {
                    try expect(error is NotebookAnnotationDeliveryError,
                               "Proven commit escaped without retained delivery-error classification: \(error)")
                    try expect(!(error is NotebookEditorStorageError), "SDK would clear its pending operation")
                }
                let receipt = f.storage.committedWithoutDelivery
                try expect(receipt?.mutationID == changes.operationID && !f.storage.isCurrent,
                           "Confirmed receipt or delivery fence was lost")
                try expect(f.local.prepared[0].body.bytes == Data(changes.source!.utf8),
                           "Opaque original prepared draft bytes changed")
                do {
                    _ = try await f.storage.save(changes: changes, basedOn: baseline)
                    throw FixtureFailure.test("Proven operation was dispatched again")
                } catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
                try expect(f.local.prepared.count == 1 && f.local.submitted.count == 1,
                           "A known commit was prepared or dispatched again")
                do {
                    _ = try await f.storage.save(changes: .init(source: "newer draft"), basedOn: baseline)
                    throw FixtureFailure.test("A different operation replaced the retained draft")
                } catch NotebookEditorError.unresolvedSave {}
            }))
        }
        tests.append(("ExactSuccessAndAcknowledgedReplayKeepOriginalReceipt", {
            let f = try Fixture(); let baseline = try await f.load()
            let changes = NotebookEditorChanges(source: "Saved original שלום Cafe\u{0301}")
            let saved = try await f.storage.save(changes: changes, basedOn: baseline)
            let replay = try await f.storage.save(changes: changes, basedOn: baseline)
            try expect(saved.source.utf8.elementsEqual(changes.source!.utf8), "Source bytes changed")
            try expect(saved.opaqueState == Data("complete acknowledged original envelope".utf8), "Opaque body lost")
            try expect(replay == saved && f.local.submitted.count == 1, "Acknowledged replay resubmitted")
            try expect(f.local.readCount == 2, "Acknowledged replay did not reread the original head")
            try expect(f.storage.isCurrent && f.storage.committedWithoutDelivery == nil, "Success lost ownership")
        }))
        for mutation in ["advancedRevision", "replacedMutation", "changedWitness", "opaqueBytes", "unicodeSource"] {
            tests.append(("AcknowledgedReplayRejects\(mutation)WithoutRedispatch", {
                let f = try Fixture(); let baseline = try await f.load()
                let changes = NotebookEditorChanges(source: "Saved original שלום Cafe\u{0301}")
                _ = try await f.storage.save(changes: changes, basedOn: baseline)
                let saved = f.local.snapshot
                var revision = saved.revision
                var version = saved.version!
                var witness = saved.source
                var document = saved.document
                switch mutation {
                case "advancedRevision":
                    revision += 1
                    version = .init(mutationID: UUID(), payloadDigest: String(repeating: "c", count: 64),
                        sourceDigest: version.sourceDigest, destinationsJSON: version.destinationsJSON)
                case "replacedMutation":
                    version = .init(mutationID: UUID(), payloadDigest: version.payloadDigest,
                        sourceDigest: version.sourceDigest, destinationsJSON: version.destinationsJSON)
                case "changedWitness":
                    witness = .init(exists: true, annotationUUID: witness.annotationUUID,
                        metadata: witness.metadata, digest: witness.digest, canonicalBytes: Data("different original location".utf8))
                case "opaqueBytes":
                    guard case .supported(let envelope, _) = document else { throw FixtureFailure.test("Missing committed envelope") }
                    document = .supported(envelope, Data("new opaque original envelope bytes".utf8))
                case "unicodeSource":
                    guard case .supported(let envelope, let bytes) = document, let body = envelope.richBody
                    else { throw FixtureFailure.test("Missing committed body") }
                    let normalized = changes.source!.precomposedStringWithCanonicalMapping
                    try expect(normalized == changes.source! && !normalized.utf8.elementsEqual(changes.source!.utf8),
                               "Unicode control is not canonically equivalent and byte-distinct")
                    document = .supported(.init(annotationUUID: envelope.annotationUUID, deletionState: .active,
                        source: envelope.source, richBody: .init(format: body.format, formatVersion: body.formatVersion,
                            bytes: Data(normalized.utf8))), bytes)
                default: throw FixtureFailure.test("Unknown mutation")
                }
                f.local.snapshot = .init(annotation: saved.annotation, annotationUUID: saved.annotationUUID,
                    databaseURL: saved.databaseURL, revision: revision, document: document, source: witness, version: version)
                do {
                    _ = try await f.storage.save(changes: changes, basedOn: baseline)
                    throw FixtureFailure.test("Historical acknowledged content was delivered after \(mutation)")
                } catch {
                    try expect(error is NotebookAnnotationDeliveryError && !(error is NotebookEditorStorageError),
                               "Known commit was not retained as a delivery failure: \(error)")
                }
                try expect(f.storage.committedWithoutDelivery?.mutationID == changes.operationID && !f.storage.isCurrent,
                           "Historical durable receipt lost after current-head refusal")
                do { _ = try await f.storage.save(changes: changes, basedOn: baseline); throw FixtureFailure.test("Fenced replay delivered") }
                catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
                try expect(f.local.prepared.count == 1 && f.local.submitted.count == 1 && f.local.readCount == 2,
                           "Replay resubmitted, re-prepared, or bypassed the delivery fence")
            }))
        }
        tests.append(("AcknowledgedReplayReadFailureRetainsKnownCommit", {
            let f = try Fixture(); let baseline = try await f.load()
            let changes = NotebookEditorChanges(source: "Durable original")
            _ = try await f.storage.save(changes: changes, basedOn: baseline)
            f.local.onRead = { throw NotebookEditorStorageError.notFound }
            do { _ = try await f.storage.save(changes: changes, basedOn: baseline); throw FixtureFailure.test("Unreadable head delivered") }
            catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
            try expect(f.storage.committedWithoutDelivery?.mutationID == changes.operationID
                && f.local.prepared.count == 1 && f.local.submitted.count == 1 && f.local.readCount == 2,
                "Read failure lost the original receipt or resubmitted")
        }))
        tests.append(("AcknowledgedReplayRechecksOwnershipAfterAwait", {
            let f = try Fixture(); let baseline = try await f.load()
            let changes = NotebookEditorChanges(source: "Owned original")
            _ = try await f.storage.save(changes: changes, basedOn: baseline)
            f.local.onRead = { await Task.yield(); f.owner.retire() }
            do { _ = try await f.storage.save(changes: changes, basedOn: baseline); throw FixtureFailure.test("Retired owner received cached content") }
            catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
            f.local.onRead = nil
            try expect(f.storage.committedWithoutDelivery?.mutationID == changes.operationID
                && f.local.submitted.count == 1 && f.local.readCount == 2, "Ownership loss discarded the known commit")
        }))
        tests.append(("AcknowledgedReplayHoldsBusyAcrossOriginalRead", {
            let f = try Fixture(); let baseline = try await f.load()
            let changes = NotebookEditorChanges(source: "Owned original")
            let saved = try await f.storage.save(changes: changes, basedOn: baseline)
            var checked = false
            f.local.onRead = {
                await Task.yield()
                do { _ = try await f.storage.load(documentID: f.local.annotationUUID.uuidString); throw FixtureFailure.test("Concurrent load entered") }
                catch NotebookEditorError.busy {}
                do { _ = try await f.storage.save(changes: .init(source: "new operation"), basedOn: saved); throw FixtureFailure.test("Concurrent save entered") }
                catch NotebookEditorError.busy {}
                checked = true
            }
            let replay = try await f.storage.save(changes: changes, basedOn: baseline)
            f.local.onRead = nil
            try expect(checked && replay == saved && f.storage.isCurrent && f.storage.committedWithoutDelivery == nil,
                       "Replay omitted the owned read or failed to restore the busy state")
            try expect(f.local.prepared.count == 1 && f.local.submitted.count == 1 && f.local.readCount == 2,
                       "Reentrant operation reached the original owner")
        }))
        for reply in [LocalOwner.Reply.completedWithoutOwnership, .retiredAfterCommit] {
            tests.append(("Existing\(reply)ReceiptBarrierIsPreserved", {
                let f = try Fixture(); let baseline = try await f.load()
                let changes = NotebookEditorChanges(source: "Original unsent draft")
                f.local.reply = reply
                do { _ = try await f.storage.save(changes: changes, basedOn: baseline); throw FixtureFailure.test("Content delivered") }
                catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
                do { _ = try await f.storage.save(changes: changes, basedOn: baseline); throw FixtureFailure.test("Commit retried") }
                catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
                try expect(f.local.submitted.count == 1 && f.storage.committedWithoutDelivery?.mutationID == changes.operationID,
                           "Original receipt was lost or redispatched")
            }))
        }
        for reply in [LocalOwner.Reply.malformedReceipt, .lostAcknowledgement] {
            tests.append(("Unproven\(reply)RetainsExactRetryWithoutInventingCommit", {
                let f = try Fixture(); let baseline = try await f.load()
                let changes = NotebookEditorChanges(source: "Original retained operation")
                f.local.reply = reply
                do { _ = try await f.storage.save(changes: changes, basedOn: baseline); throw FixtureFailure.test("Unproven result accepted") }
                catch NotebookEditorError.invalidStorageResponse where reply == .malformedReceipt {}
                catch FixtureFailure.lostAcknowledgement where reply == .lostAcknowledgement {}
                try expect(f.storage.committedWithoutDelivery == nil && f.storage.isCurrent, "Unproven receipt promoted")
                f.local.reply = .valid
                _ = try await f.storage.save(changes: changes, basedOn: baseline)
                try expect(f.local.prepared.count == 1 && f.local.submitted.count == 2
                    && f.local.submitted[0] === f.local.submitted[1], "Uncertain retry lost exact original intent")
            }))
        }
        tests.append(("DefinitiveBeforeCommitConflictAllowsASeparateCorrection", {
            let f = try Fixture(); let baseline = try await f.load()
            f.local.reply = .staleSource
            do { _ = try await f.storage.save(changes: .init(source: "old draft"), basedOn: baseline); throw FixtureFailure.test("Conflict accepted") }
            catch NotebookEditorStorageError.conflict {}
            try expect(f.storage.committedWithoutDelivery == nil, "No-write conflict invented a commit")
            f.local.reply = .valid
            _ = try await f.storage.save(changes: .init(source: "corrected draft"), basedOn: baseline)
            try expect(f.local.prepared.count == 2 && f.local.submitted.count == 2, "Correction remained falsely unresolved")
        }))
        tests.append(("UncertainRetryConflictCannotEraseEarlierUnknownOperation", {
            let f = try Fixture(); let baseline = try await f.load()
            let changes = NotebookEditorChanges(source: "Uncertain draft")
            f.local.reply = .lostAcknowledgement
            do { _ = try await f.storage.save(changes: changes, basedOn: baseline); throw FixtureFailure.test("Unknown outcome accepted") }
            catch FixtureFailure.lostAcknowledgement {}
            f.local.reply = .staleSource
            do { _ = try await f.storage.save(changes: changes, basedOn: baseline); throw FixtureFailure.test("Stale retry accepted") }
            catch AnnotationExchangeError.staleSource {}
            do { _ = try await f.storage.save(changes: .init(source: "replacement"), basedOn: baseline); throw FixtureFailure.test("Pending operation discarded") }
            catch NotebookEditorError.unresolvedSave {}
            try expect(f.local.prepared.count == 1 && f.local.submitted.count == 2, "Retry prepared a replacement")
        }))
        var failed = 0
        for (name, run) in tests {
            do { try await run(); print("PASS \(name)") }
            catch { failed += 1; print("FAIL \(name): \(error)") }
        }
        print("RESULT passed=\(tests.count-failed) failed=\(failed) total=\(tests.count)")
        exit(failed == 0 ? 0 : 1)
    }
}
