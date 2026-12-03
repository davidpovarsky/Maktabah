import Foundation
#if os(Linux)
import Glibc
#else
import Darwin
#endif

// Explicit domain/owner doubles. These are not a database, original transaction,
// UIKit renderer, shared SDK engine, or evidence of three-app acceptance.
struct Annotation: Sendable {
    enum Kind: Sendable { case highlight, underline }
    var id: Int64? = nil
    var note: String? = "seed שלום"
    var resolvedBookTitle = "Original book"
    var ckRecordId: String? = nil
    var colorHex = "#336699"
    var type: Kind = .highlight
    var tags: [String] = []
    var context = "original source witness"
}
enum AnnotationOriginalEditorUIError: Error { case saveFirst, saveChangesFirst, changed }
struct UIColor: Sendable { static let label = UIColor(); func hexString() -> String { "#fixture-label" } }
enum MarkdownStyler { static let imageExtensions: Set<String> = ["png"] }
enum AnnotationLocalEditorError: Error { case retired, unsupportedBody }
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
struct SourceWitness: Sendable {
    let exists: Bool
    let annotationUUID: UUID
    let metadata: [String: String]
    let digest: String
    let canonicalBytes: Data
}
struct Version: Sendable {
    let mutationID: UUID
    let payloadDigest: String
    let sourceDigest: String
    let destinationsJSON: String
}
struct AnnotationLocalEditorSnapshot: Sendable {
    let annotation: Annotation
    let annotationUUID: UUID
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
struct AnnotationEditorPreferenceScope {
    let profileID: UUID
    let documentID: String
    init(profileID: UUID, documentID: String) throws { self.profileID = profileID; self.documentID = documentID }
}
enum AnnotationLocalEditorPersistence { static let namespace = "otzaria.local.annotation" }
enum AnnotationExchangeValidation {
    static func identifier(_ value: String) -> Bool { !value.isEmpty && value.utf8.count <= 512 }
    static func digest(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy { (48...57).contains($0) || (97...102).contains($0) }
    }
}
final class AnnotationFirstSaveOperation {
    let mutationID: UUID
    let body: TorahAnnotationEnvelope.RichBody
    var committedReceipt: AnnotationExchangeCommit?
    var historicalCommit: Bool?
    init(_ id: UUID, _ body: TorahAnnotationEnvelope.RichBody) { mutationID = id; self.body = body }
}
enum FixtureFailure: Error { case lostAcknowledgement, unsupported, test(String) }
@MainActor
func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    guard condition() else { throw FixtureFailure.test(message) }
}

@MainActor
final class FirstOwner: NotebookAnnotationCreationSession {
    let annotationUUID = UUID()
    let profileID = UUID()
    var annotation = Annotation()
    var isCurrent = true
    var prepared: [AnnotationFirstSaveOperation] = []
    var submitted: [AnnotationFirstSaveOperation] = []
    var loseNextAcknowledgement = false
    var retireBeforeReply = false
    var throwWithCommit = false
    var historicalBeforeError = false
    var malformedReceipt = false
    var lastSnapshot: AnnotationLocalEditorSnapshot?

    func requireCurrent() throws { if !isCurrent { throw AnnotationLocalEditorError.retired } }
    func retire() { isCurrent = false }
    func prepareSave(mutationID: UUID, body: TorahAnnotationEnvelope.RichBody,
                     textPreview: String, editorRevision: String?) throws -> AnnotationFirstSaveOperation {
        try requireCurrent()
        let op = AnnotationFirstSaveOperation(mutationID, body)
        prepared.append(op)
        return op
    }
    func save(_ operation: AnnotationFirstSaveOperation) async throws -> AnnotationLocalEditorOutcome {
        submitted.append(operation)
        if loseNextAcknowledgement {
            loseNextAcknowledgement = false
            throw FixtureFailure.lostAcknowledgement
        }
        let sourceDigest = String(repeating: "a", count: 64)
        let payloadDigest = String(repeating: "b", count: 64)
        let metadata = ["source": annotation.context]
        var saved = annotation
        saved.id = 17; saved.ckRecordId = annotationUUID.uuidString
        saved.note = String(data: operation.body.bytes, encoding: .utf8)
        let envelope = TorahAnnotationEnvelope(annotationUUID: annotationUUID, deletionState: .active,
            source: metadata, richBody: operation.body)
        let snapshot = AnnotationLocalEditorSnapshot(annotation: saved, annotationUUID: annotationUUID,
            revision: 1, document: .supported(envelope, Data("original full opaque envelope".utf8)),
            source: SourceWitness(exists: true, annotationUUID: annotationUUID, metadata: metadata,
                digest: sourceDigest, canonicalBytes: Data("original source".utf8)),
            version: Version(mutationID: operation.mutationID, payloadDigest: payloadDigest,
                sourceDigest: sourceDigest, destinationsJSON: "[]"))
        lastSnapshot = snapshot
        let receipt = AnnotationExchangeCommit(mutationID: malformedReceipt ? UUID() : operation.mutationID,
            namespace: AnnotationLocalEditorPersistence.namespace, annotationUUID: annotationUUID,
            revision: 1, payloadDigest: payloadDigest)
        if historicalBeforeError { operation.historicalCommit = true; throw FixtureFailure.lostAcknowledgement }
        if throwWithCommit { operation.committedReceipt = receipt; throw FixtureFailure.lostAcknowledgement }
        if retireBeforeReply { retire(); return .completedWithoutOwnership(receipt) }
        return .committed(.init(receipt: receipt, snapshot: snapshot))
    }
}

@MainActor
final class SavedOwner: NotebookAnnotationEditorStorage {
    let editorDocumentID: String
    var isCurrent = true
    var committedWithoutDelivery: AnnotationExchangeCommit?
    var document: NotebookEditorDocument
    var loads = 0
    var edits: [NotebookEditorChanges] = []
    var failLoad = false

    init(_ snapshot: AnnotationLocalEditorSnapshot) throws {
        document = try NotebookAnnotationProjection.document(from: snapshot)
        editorDocumentID = document.documentID
    }
    func requireCurrent() throws { if !isCurrent { throw AnnotationLocalEditorError.retired } }
    func preferenceScope() throws -> AnnotationEditorPreferenceScope {
        try .init(profileID: UUID(), documentID: editorDocumentID)
    }
    func retire() { isCurrent = false }
    func load(documentID: String) async throws -> NotebookEditorDocument {
        loads += 1
        try requireCurrent()
        if failLoad { throw NotebookEditorStorageError.notFound }
        return document
    }
    func create(request: NotebookEditorCreateRequest) async throws -> NotebookEditorDocument {
        throw FixtureFailure.test("A saved owner must never create again")
    }
    func save(changes: NotebookEditorChanges, basedOn baseline: NotebookEditorDocument) async throws -> NotebookEditorDocument {
        edits.append(changes)
        document = NotebookEditorDocument(documentID: baseline.documentID, projectionID: baseline.projectionID,
            revision: "body:2:actual", title: baseline.title, source: changes.source ?? baseline.source,
            syntax: baseline.syntax, opaqueState: baseline.opaqueState, capabilities: baseline.capabilities)
        return document
    }
}

@MainActor
final class Fixture {
    let first = FirstOwner()
    var saved: SavedOwner?
    var failAdoption = false
    func storage() throws -> NotebookAnnotationFirstSaveStorage {
        try NotebookAnnotationFirstSaveStorage(first: first) { [self] snapshot in
            let result = try SavedOwner(snapshot)
            result.failLoad = failAdoption
            saved = result
            return result
        }
    }
    func request(_ storage: NotebookAnnotationFirstSaveStorage, source: String = "# שלום\n\nCafe\u{0301}") -> NotebookEditorCreateRequest {
        .init(operationID: storage.draft.operationID, title: storage.draft.title, source: source,
            syntax: storage.draft.syntax, opaqueContext: storage.draft.opaqueContext,
            reservedDocumentID: storage.draft.documentID)
    }
}

@main
struct Cases {
    @MainActor
    static func main() async {
        let tests: [(String, @MainActor () async throws -> Void)] = [
            ("OpeningRetainsReservedDraftWithoutStorageIO", {
                let f = Fixture(); let s = try f.storage()
                try expect(f.first.prepared.isEmpty && f.first.submitted.isEmpty, "Opening performed storage I/O")
                try expect(s.draft.documentID == f.first.annotationUUID.uuidString, "Reserved logical ID changed")
                try expect(s.draft.source == f.first.annotation.note, "Initial original source changed")
                try expect(s.draft.capabilities == [.editSource], "Draft granted unsupported title/asset authority")
                s.retire()
                try expect(!s.isCurrent && f.first.submitted.isEmpty, "Discard inserted a note")
            }),
            ("ExplicitFirstSaveAdoptsOriginalSnapshotAndLaterEdits", {
                let f = Fixture(); let s = try f.storage(); let request = f.request(s)
                let saved = try await s.create(request: request)
                try expect(f.first.prepared.count == 1 && f.first.submitted.count == 1, "First Save was not single-owner")
                try expect(f.first.prepared[0] === f.first.submitted[0], "Prepared original operation was replaced")
                try expect(f.first.prepared[0].body.bytes == Data(request.source.utf8), "Canonical source bytes changed")
                try expect(saved.documentID == s.editorDocumentID && saved.projectionID == "annotation-note", "Canonical identity was invented")
                try expect(saved.opaqueState == Data("original full opaque envelope".utf8), "Opaque acknowledged bytes lost")
                _ = try await s.save(changes: .init(source: "later draft"), basedOn: saved)
                try expect(f.first.submitted.count == 1 && f.saved?.edits.count == 1, "Later edit created another annotation")
            }),
            ("UnknownAcknowledgementRetainsExactOriginalOperation", {
                let f = Fixture(); let s = try f.storage(); let request = f.request(s, source: "Caf\u{00e9}")
                f.first.loseNextAcknowledgement = true
                do { _ = try await s.create(request: request); throw FixtureFailure.test("Unknown ACK accepted") }
                catch FixtureFailure.lostAcknowledgement {}
                let normalized = f.request(s, source: "Cafe\u{0301}")
                do { _ = try await s.create(request: normalized); throw FixtureFailure.test("Normalized replacement accepted") }
                catch NotebookEditorError.unresolvedCreation {}
                let saved = try await s.create(request: request)
                try expect(Data(saved.source.utf8) == Data(request.source.utf8), "Exact retry bytes were lost")
                try expect(f.first.prepared.count == 1 && f.first.submitted.count == 2, "Retry prepared another operation")
                try expect(f.first.submitted[0] === f.first.submitted[1], "Retry changed original operation identity")
            }),
            ("ForeignReservationAndUnsupportedInputRefusedBeforeDispatch", {
                let f = Fixture(); let s = try f.storage(); let good = f.request(s)
                let bad = [
                    NotebookEditorCreateRequest(operationID: good.operationID, title: good.title,
                        source: good.source, reservedDocumentID: nil),
                    NotebookEditorCreateRequest(operationID: good.operationID, title: good.title,
                        source: good.source, reservedDocumentID: UUID().uuidString),
                    NotebookEditorCreateRequest(operationID: good.operationID, title: "other",
                        source: good.source, reservedDocumentID: good.reservedDocumentID),
                    NotebookEditorCreateRequest(operationID: good.operationID, title: good.title,
                        source: good.source, opaqueContext: Data([1]), reservedDocumentID: good.reservedDocumentID),
                    NotebookEditorCreateRequest(operationID: good.operationID, title: good.title,
                        source: "bad\u{0000}source", reservedDocumentID: good.reservedDocumentID)
                ]
                for request in bad {
                    do { _ = try await s.create(request: request); throw FixtureFailure.test("Foreign/unsupported request dispatched") }
                    catch NotebookEditorStorageError.unsupportedProjection {}
                }
                try expect(f.first.prepared.isEmpty && f.first.submitted.isEmpty, "Refusal wrote a note")
            }),
            ("CommittedRetiredOwnerNeverRedispatchesOrDeliversContent", {
                let f = Fixture(); let s = try f.storage(); let request = f.request(s)
                f.first.retireBeforeReply = true
                do { _ = try await s.create(request: request); throw FixtureFailure.test("Retired content delivered") }
                catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
                try expect(s.committedWithoutDelivery?.mutationID == request.operationID, "Original receipt dropped")
                do { _ = try await s.create(request: request); throw FixtureFailure.test("Committed request redispatched") }
                catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
                try expect(f.first.submitted.count == 1 && f.saved == nil && !s.isCurrent, "Owner-loss boundary bypassed")
            }),
            ("PostCommitProjectionFailureCannotBecomeNoWriteRefusal", {
                let f = Fixture(); f.failAdoption = true; let s = try f.storage(); let request = f.request(s)
                do { _ = try await s.create(request: request); throw FixtureFailure.test("Bad readback accepted") }
                catch {
                    try expect(error is NotebookAnnotationDeliveryError, "Post-COMMIT no-write error escaped")
                    try expect(!(error is NotebookEditorStorageError), "SDK would clear its pending operation")
                }
                try expect(f.saved?.isCurrent == false, "Failed adopted owner was not retired")
                do { _ = try await s.create(request: request); throw FixtureFailure.test("Committed failure retried") }
                catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
                try expect(f.first.submitted.count == 1, "Readback failure duplicated creation")
            }),
            ("MalformedReceiptKeepsOriginalCreationUnresolved", {
                let f = Fixture(); f.first.malformedReceipt = true; let s = try f.storage(); let request = f.request(s)
                do { _ = try await s.create(request: request); throw FixtureFailure.test("Foreign receipt accepted") }
                catch NotebookEditorError.invalidStorageResponse {}
                let changed = f.request(s, source: "later text")
                do { _ = try await s.create(request: changed); throw FixtureFailure.test("Malformed ACK erased pending creation") }
                catch NotebookEditorError.unresolvedCreation {}
                try expect(f.first.prepared.count == 1 && f.first.submitted.count == 1, "Malformed ACK enabled a new operation")
            }),
            ("HistoricalOrRetainedCommitProofPreventsRedispatch", {
                for historical in [false, true] {
                    let f = Fixture(); let s = try f.storage(); let request = f.request(s)
                    f.first.throwWithCommit = !historical; f.first.historicalBeforeError = historical
                    do { _ = try await s.create(request: request); throw FixtureFailure.test("Proof-bearing error accepted") }
                    catch FixtureFailure.lostAcknowledgement {}
                    do { _ = try await s.create(request: request); throw FixtureFailure.test("Proven operation dispatched again") }
                    catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
                    try expect(f.first.submitted.count == 1 && !s.isCurrent, "Historical proof promoted to current ownership")
                }
            }),
            ("CachedCreationReceiptCannotReplaceANewerHead", {
                let f = Fixture(); let s = try f.storage(); let request = f.request(s)
                let first = try await s.create(request: request)
                _ = try await s.save(changes: .init(source: "newer current source"), basedOn: first)
                do { _ = try await s.create(request: request); throw FixtureFailure.test("Historical creation replaced current CAS") }
                catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
                try expect(f.first.submitted.count == 1 && f.saved?.edits.count == 1, "Historical replay performed another write")
            }),
            ("QuickDraftCapturePreservesExactTextStyleTagsAndSource", {
                let initial = Annotation()
                let text = "  Cafe\u{0301} שלום\n"
                let draft = AnnotationOriginalEditorEntryDraft(text: text, nativeText: text,
                    nativeEditorIsMounted: true, selectedColorHex: "#000000", isUnderline: true,
                    tagsText: " תורה، test, , שלום ")
                let captured = try draft.captureFirstSave(initial)
                try expect(captured.id == nil && captured.ckRecordId == nil, "Capture reserved or inserted an ID")
                try expect(Data(captured.note!.utf8) == Data(text.utf8), "Capture normalized or trimmed the draft")
                try expect(captured.type == .underline && captured.colorHex == "#000000", "Style lost")
                try expect(captured.tags == ["תורה", "test", "שלום"], "Original tag projection changed")
                try expect(captured.context == initial.context, "Source witness changed")
                let stale = AnnotationOriginalEditorEntryDraft(text: "Caf\u{00e9}", nativeText: "Cafe\u{0301}",
                    nativeEditorIsMounted: true, selectedColorHex: "#000000", isUnderline: true, tagsText: "")
                do { _ = try stale.captureFirstSave(initial); throw FixtureFailure.test("A stale native draft was adopted") }
                catch AnnotationOriginalEditorUIError.changed {}
            })
        ]
        var failures = 0
        for (name, test) in tests {
            do { try await test(); print("PASS \(name)") }
            catch { failures += 1; print("FAIL \(name): \(error)") }
        }
        print("{\"cases\":\(tests.count),\"passed\":\(tests.count-failures),\"failed\":\(failures),\"scope\":\"original consumer code with exact Notebook contract values and explicit owner doubles\"}")
        exit(failures == 0 ? 0 : 1)
    }
}
