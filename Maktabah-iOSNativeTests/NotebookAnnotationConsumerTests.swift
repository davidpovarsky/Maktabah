// The consumer under test exists only with NotebookKit and the original editor
// framework (NotebookAnnotationStorage.swift); a local simulator build has neither.
#if canImport(NotebookKit) && canImport(AnytypeOriginalEditor)
import XCTest
import Foundation
import NotebookKit
import OtzariaActionCore
@testable import Maktabah

/// Tests the new consumer against genuine NotebookKit contract types and
/// original host-domain values. The narrow local-session fixture records the
/// intents handed to the existing persistence boundary. It is not a database,
/// replacement SDK/editor, or evidence of real SQLite/UI acceptance.
@MainActor
final class NotebookAnnotationConsumerTests: XCTestCase {
    func testLegacyProjectionKeepsIdentitySourceAndOriginalOpaqueWitness() throws {
        let fixture = try Fixture()
        let document = try NotebookAnnotationProjection.document(from: fixture.initial, title: "Source title")
        XCTAssertEqual(document.documentID, fixture.uuid.uuidString)
        XCTAssertEqual(document.projectionID, "annotation-note")
        XCTAssertEqual(document.source, fixture.initial.annotation.note)
        XCTAssertEqual(document.opaqueState, fixture.initial.source.canonicalBytes)
        XCTAssertEqual(document.capabilities, [.editSource])
        XCTAssertNil(document.assetBaseURL)
    }

    func testOriginalMarkdownAndAsciiDocKeepUTF8AndUnknownEnvelopeFields() throws {
        let fixture = try Fixture()
        let source = "= כותרת\n\n| A | ב |\n|---|---|\n| 1 | 2 |\n\nimage:opaque-file.png[]\n"
        for syntax in NoteSyntax.allCases {
            let snapshot = try fixture.saved(source: source, syntax: syntax)
            let document = try NotebookAnnotationProjection.document(from: snapshot, title: "Source title")
            XCTAssertEqual(document.source, source)
            XCTAssertEqual(document.syntax, syntax)
            XCTAssertEqual(document.opaqueState, snapshot.document?.originalBytes)
            XCTAssertTrue(String(decoding: document.opaqueState, as: UTF8.self).contains("future-private-field"))
            let body = try NotebookAnnotationProjection.body(source: document.source, syntax: document.syntax)
            XCTAssertEqual(body.bytes, Data(source.utf8))
            XCTAssertEqual(body.format, syntax.rawValue)
            XCTAssertEqual(NotebookAnnotationProjection.documentType(in: snapshot),
                           syntax == .markdown ? "text/markdown" : "text/asciidoc")
        }
    }

    func testOpaqueNativeAndUnsupportedSourcesAreRefusedWithoutPreviewFallback() throws {
        let fixture = try Fixture()
        for (format, version, bytes) in [
            ("anytype.native-protobuf-archive", Int64(1), Data([0, 1, 2, 3])),
            ("markdown", Int64(2), Data("future source".utf8)),
            ("markdown", Int64(1), Data([0xff, 0xfe]))
        ] {
            let snapshot = try fixture.saved(body: .init(format: format, formatVersion: version, bytes: bytes))
            XCTAssertThrowsError(try NotebookAnnotationProjection.source(in: snapshot)) {
                XCTAssertEqual($0 as? NotebookEditorStorageError, .unsupportedProjection)
            }
        }
    }

    func testPreviewBudgetDoesNotSplitUTF8OrChangeTheCompleteBody() throws {
        let text = String(repeating: "a", count: 8_191) + "📖שלום"
        let preview = NotebookAnnotationProjection.preview(of: text)
        XCTAssertLessThanOrEqual(preview.utf8.count, 8_192)
        XCTAssertTrue(text.utf8.starts(with: preview.utf8))
        XCTAssertEqual(try NotebookAnnotationProjection.body(source: text, syntax: .markdown).bytes,
                       Data(text.utf8))
        XCTAssertEqual(try NotebookAnnotationProjection.body(source: "", syntax: .markdown).bytes, Data())
        XCTAssertThrowsError(try NotebookAnnotationProjection.body(source: "x\u{0000}y", syntax: .markdown))
        XCTAssertThrowsError(try NotebookAnnotationProjection.body(
            source: String(repeating: "x", count: TorahAnnotationPayloadLimits.maximumBodyBytes + 1),
            syntax: .markdown))
    }

    func testLostAcknowledgementRetriesTheSameOriginalIntentAndCachesItsReceipt() async throws {
        let fixture = try Fixture()
        let scope = Scope(fixture)
        let local = LocalPort(fixture.initial)
        let changed = "# מקור\n\nExact supported source"
        let operation = UUID()
        let snapshot = try fixture.saved(source: changed, mutationID: operation)
        local.result = .committed(.init(receipt: fixture.receipt(operation, snapshot: snapshot), snapshot: snapshot))
        local.loseNextAcknowledgement = true
        let storage = try NotebookAnnotationStorage(local: local, sourceOwner: scope, inspected: fixture.initial)
        let baseline = try await storage.load(documentID: fixture.uuid.uuidString)
        let changes = NotebookEditorChanges(operationID: operation, source: changed)
        do { _ = try await storage.save(changes: changes, basedOn: baseline); XCTFail("Lost ACK was accepted") }
        catch FixtureFailure.lostAcknowledgement {}
        do {
            _ = try await storage.save(changes: .init(source: "competing operation"), basedOn: baseline)
            XCTFail("Unknown outcome was replaced")
        } catch NotebookEditorError.unresolvedSave {}
        let saved = try await storage.save(changes: changes, basedOn: baseline)
        XCTAssertEqual(saved.source, changed)
        XCTAssertEqual(saved.title, baseline.title)
        XCTAssertNotEqual(saved.revision, baseline.revision)
        XCTAssertEqual(local.intents.count, 2)
        XCTAssertEqual(local.preparations, 1)
        XCTAssertEqual(local.intents.map(\.mutationID), [operation, operation])
        XCTAssertEqual(local.intents[0].intentDigest, local.intents[1].intentDigest)
        XCTAssertEqual(local.intents[1].snapshot.source, fixture.initial.source)
        XCTAssertEqual(local.intents[1].snapshot.revision, fixture.initial.revision)
        XCTAssertEqual(local.intents[1].body.bytes, Data(changed.utf8))
        let replayed = try await storage.save(changes: changes, basedOn: baseline)
        XCTAssertEqual(replayed, saved)
        XCTAssertEqual(local.intents.count, 2, "A duplicate acknowledged call cannot write again")
        scope.retire()
        do { _ = try await storage.save(changes: changes, basedOn: baseline); XCTFail("Cached content reached a retired owner") }
        catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
        XCTAssertEqual(storage.committedWithoutDelivery?.mutationID, operation)
        XCTAssertEqual(storage.committedWithoutDelivery?.revision, snapshot.revision)
        XCTAssertFalse(storage.isCurrent)
        XCTAssertEqual(local.intents.count, 2)
    }

    func testRetirementAfterUnknownOutcomeDoesNotDeclareThatNoWriteCommitted() async throws {
        let fixture = try Fixture()
        let scope = Scope(fixture)
        let local = LocalPort(fixture.initial)
        local.loseNextAcknowledgement = true
        let storage = try NotebookAnnotationStorage(local: local, sourceOwner: scope, inspected: fixture.initial)
        let baseline = try await storage.load(documentID: fixture.uuid.uuidString)
        let changes = NotebookEditorChanges(source: "captured draft")
        do { _ = try await storage.save(changes: changes, basedOn: baseline); XCTFail("Lost ACK was accepted") }
        catch FixtureFailure.lostAcknowledgement {}
        scope.retire()
        do { _ = try await storage.save(changes: changes, basedOn: baseline); XCTFail("Retired source was adopted") }
        catch {
            XCTAssertNil(error as? NotebookEditorStorageError,
                         "An uncertain admitted operation cannot become a definitive no-write refusal")
            XCTAssertEqual(error as? AnnotationLocalEditorError, .retired)
        }
        XCTAssertEqual(local.intents.count, 1)
    }

    func testSupersededHeadAfterUnknownAcknowledgementKeepsTheOriginalOperationUnresolved() async throws {
        let fixture = try Fixture()
        let local = LocalPort(fixture.initial)
        local.loseNextAcknowledgement = true
        let storage = try NotebookAnnotationStorage(local: local, sourceOwner: Scope(fixture), inspected: fixture.initial)
        let baseline = try await storage.load(documentID: fixture.uuid.uuidString)
        let changes = NotebookEditorChanges(source: "possibly committed source")
        do { _ = try await storage.save(changes: changes, basedOn: baseline); XCTFail("Lost ACK was accepted") }
        catch FixtureFailure.lostAcknowledgement {}
        local.refuseAsSuperseded = true
        do { _ = try await storage.save(changes: changes, basedOn: baseline); XCTFail("Superseded head was adopted") }
        catch {
            XCTAssertNil(error as? NotebookEditorStorageError)
            XCTAssertEqual(error as? AnnotationExchangeError, .staleRevision)
        }
        do { _ = try await storage.save(changes: .init(source: "new mutation"), basedOn: baseline); XCTFail("Pending receipt was forgotten") }
        catch NotebookEditorError.unresolvedSave {}
        XCTAssertEqual(local.intents.map(\.mutationID), [changes.operationID, changes.operationID])
        XCTAssertEqual(local.preparations, 1)
    }

    func testForeignBaselineAndUnsupportedTitleNeverReachHostSave() async throws {
        let fixture = try Fixture()
        let local = LocalPort(fixture.initial)
        let storage = try NotebookAnnotationStorage(local: local, sourceOwner: Scope(fixture), inspected: fixture.initial)
        let baseline = try await storage.load(documentID: fixture.uuid.uuidString)
        let foreign = NotebookEditorDocument(documentID: UUID().uuidString, projectionID: baseline.projectionID,
            revision: baseline.revision, title: baseline.title, source: baseline.source,
            syntax: baseline.syntax, opaqueState: baseline.opaqueState, capabilities: baseline.capabilities)
        do { _ = try await storage.save(changes: .init(source: "foreign"), basedOn: foreign); XCTFail("Foreign identity accepted") }
        catch NotebookEditorStorageError.conflict(_) {}
        do { _ = try await storage.save(changes: .init(title: "unsupported title"), basedOn: baseline); XCTFail("Title replacement accepted") }
        catch NotebookEditorStorageError.unsupportedProjection {}
        XCTAssertEqual(local.preparations, 0)
        XCTAssertTrue(local.intents.isEmpty)
    }

    func testCanonicallyEquivalentBaselineCannotReplaceOriginalSourceBytes() async throws {
        let original = "Caf\u{00e9}"
        let normalized = "Cafe\u{0301}"
        XCTAssertEqual(original, normalized, "This exercises Swift's canonical equivalence")
        XCTAssertNotEqual(Data(original.utf8), Data(normalized.utf8))
        let fixture = try Fixture(source: original)
        let local = LocalPort(fixture.initial)
        let storage = try NotebookAnnotationStorage(local: local, sourceOwner: Scope(fixture), inspected: fixture.initial)
        let baseline = try await storage.load(documentID: fixture.uuid.uuidString)
        let changedBaseline = NotebookEditorDocument(documentID: baseline.documentID,
            projectionID: baseline.projectionID, revision: baseline.revision, title: baseline.title,
            source: normalized, syntax: baseline.syntax, assetBaseURL: baseline.assetBaseURL,
            opaqueState: baseline.opaqueState, capabilities: baseline.capabilities)
        XCTAssertEqual(baseline, changedBaseline, "The SDK value's synthesized equality is insufficient here")
        do { _ = try await storage.save(changes: .init(source: "new source"), basedOn: changedBaseline); XCTFail("Changed baseline bytes were admitted") }
        catch NotebookEditorStorageError.conflict(_) {}
        XCTAssertEqual(local.preparations, 0)
        XCTAssertTrue(local.intents.isEmpty)
    }

    func testCanonicallyEquivalentRetryAndAcknowledgementKeepOriginalOperationBytes() async throws {
        let requested = "Caf\u{00e9}"
        let normalized = "Cafe\u{0301}"
        XCTAssertEqual(requested, normalized)
        XCTAssertNotEqual(Data(requested.utf8), Data(normalized.utf8))
        let fixture = try Fixture()
        let local = LocalPort(fixture.initial)
        local.loseNextAcknowledgement = true
        let operation = UUID()
        let normalizedSnapshot = try fixture.saved(source: normalized, mutationID: operation)
        local.result = .committed(.init(receipt: fixture.receipt(operation, snapshot: normalizedSnapshot),
                                       snapshot: normalizedSnapshot))
        let storage = try NotebookAnnotationStorage(local: local, sourceOwner: Scope(fixture), inspected: fixture.initial)
        let baseline = try await storage.load(documentID: fixture.uuid.uuidString)
        let changes = NotebookEditorChanges(operationID: operation, source: requested)
        let normalizedChanges = NotebookEditorChanges(operationID: operation, source: normalized)
        XCTAssertEqual(changes, normalizedChanges, "The SDK value's synthesized equality is insufficient here")
        do { _ = try await storage.save(changes: changes, basedOn: baseline); XCTFail("Lost ACK was accepted") }
        catch FixtureFailure.lostAcknowledgement {}
        do { _ = try await storage.save(changes: normalizedChanges, basedOn: baseline); XCTFail("A normalized retry replaced the retained operation") }
        catch NotebookEditorError.unresolvedSave {}
        XCTAssertEqual(local.intents.count, 1)
        do { _ = try await storage.save(changes: changes, basedOn: baseline); XCTFail("Normalized acknowledgement bytes were accepted") }
        catch NotebookEditorError.invalidStorageResponse {}
        do { _ = try await storage.save(changes: .init(source: "new operation"), basedOn: baseline); XCTFail("The malformed ACK released the operation") }
        catch NotebookEditorError.unresolvedSave {}
        let exactSnapshot = try fixture.saved(source: requested, mutationID: operation)
        local.result = .committed(.init(receipt: fixture.receipt(operation, snapshot: exactSnapshot), snapshot: exactSnapshot))
        let saved = try await storage.save(changes: changes, basedOn: baseline)
        XCTAssertEqual(Data(saved.source.utf8), Data(requested.utf8))
        do { _ = try await storage.save(changes: normalizedChanges, basedOn: baseline); XCTFail("Cached receipt admitted a different exact request") }
        catch NotebookEditorStorageError.unsupportedProjection {}
        XCTAssertEqual(local.preparations, 1)
        XCTAssertEqual(local.intents.count, 3)
        XCTAssertTrue(local.intents.allSatisfy { $0.mutationID == operation && $0.body.bytes == Data(requested.utf8) })
    }

    func testCommittedReceiptAfterOwnershipLossSuppressesDeliveryAndNeverResubmits() async throws {
        let fixture = try Fixture()
        let scope = Scope(fixture)
        let local = LocalPort(fixture.initial)
        let operation = UUID()
        let snapshot = try fixture.saved(source: "committed source", mutationID: operation)
        local.result = .completedWithoutOwnership(fixture.receipt(operation, snapshot: snapshot))
        local.beforeReply = { scope.retire() }
        let storage = try NotebookAnnotationStorage(local: local, sourceOwner: scope, inspected: fixture.initial)
        let baseline = try await storage.load(documentID: fixture.uuid.uuidString)
        let changes = NotebookEditorChanges(operationID: operation, source: "committed source")
        do { _ = try await storage.save(changes: changes, basedOn: baseline); XCTFail("Suppressed content was delivered") }
        catch {
            XCTAssertTrue(error is NotebookAnnotationDeliveryError)
            XCTAssertNil(error as? NotebookEditorStorageError, "A proven commit cannot become a no-write refusal")
        }
        XCTAssertEqual(storage.committedWithoutDelivery?.mutationID, operation)
        XCTAssertEqual(storage.committedWithoutDelivery?.revision, snapshot.revision)
        XCTAssertFalse(storage.isCurrent)
        do { _ = try await storage.save(changes: changes, basedOn: baseline); XCTFail("A suppressed receipt was redelivered") }
        catch NotebookAnnotationDeliveryError.committedWithoutOwnership {}
        do { _ = try await storage.save(changes: .init(source: "new mutation"), basedOn: baseline); XCTFail("The unresolved SDK operation was replaced") }
        catch NotebookEditorError.unresolvedSave {}
        XCTAssertEqual(local.intents.count, 1)
    }

    private enum FixtureFailure: Error { case lostAcknowledgement, missingReply }

    private struct Fixture {
        let uuid = UUID()
        let profile = UUID()
        let initial: AnnotationLocalEditorSnapshot

        init(source: String = "original source שלום") throws {
            let row = Annotation(id: 17, bkId: 28, contentId: 2,
                range: NSRange(location: 4, length: 5), rangeDiacritics: NSRange(location: 6, length: 7),
                colorHex: "#123456", type: .underline, note: source,
                createdAt: 1_700_000_001, context: "Original source context", page: 9, part: 1,
                ckRecordId: uuid.uuidString, lastModified: nil)
            let canonical = Data("scoped-original-source-witness".utf8)
            let digest = AnnotationExchangePlatformDigest().sha256(canonical)
            let witness = AnnotationExchangeSourceWitness(annotationUUID: uuid, exists: true,
                canonicalBytes: canonical, digest: digest,
                metadata: ["snapshotSHA256": .string(digest), "state": .string("present")])
            initial = .init(annotation: row, annotationUUID: uuid,
                databaseURL: URL(fileURLWithPath: "/fixture/Notebook-consumer/Annotations.sqlite"),
                revision: 0, document: nil, source: witness, version: nil, sessionID: UUID())
        }

        func saved(source: String, syntax: NoteSyntax = .markdown,
                   mutationID: UUID = UUID()) throws -> AnnotationLocalEditorSnapshot {
            try saved(body: NotebookAnnotationProjection.body(source: source, syntax: syntax), mutationID: mutationID)
        }

        func saved(body: TorahAnnotationEnvelope.RichBody,
                   mutationID: UUID = UUID()) throws -> AnnotationLocalEditorSnapshot {
            let envelope = TorahAnnotationEnvelope(namespace: AnnotationLocalEditorPersistence.namespace,
                annotationUUID: uuid, originatingApp: "otzaria", source: initial.source.metadata,
                richBody: body, textPreview: initial.annotation.note ?? "", editorRevision: nil,
                title: nil, deletionState: .active)
            let original = try TorahAnnotationEnvelopeCodec.encode(envelope)
            var object = try XCTUnwrap(JSONSerialization.jsonObject(with: original) as? [String: Any])
            object["future-private-field"] = ["preserve": "exact opaque metadata"]
            let bytes = try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
            let document = try TorahAnnotationEnvelopeCodec.decode(bytes)
            let version = AnnotationExchangeVersion(mutationID: mutationID, namespace: envelope.namespace,
                annotationUUID: uuid, revision: 1, sourceDigest: initial.source.digest,
                payloadDigest: AnnotationExchangePlatformDigest().sha256(bytes), payload: bytes, destinationsJSON: "[]")
            return .init(annotation: initial.annotation, annotationUUID: uuid, databaseURL: initial.databaseURL,
                revision: 1, document: document, source: initial.source, version: version, sessionID: initial.sessionID)
        }

        func receipt(_ operation: UUID, snapshot: AnnotationLocalEditorSnapshot) -> AnnotationExchangeCommit {
            .init(mutationID: operation, namespace: AnnotationLocalEditorPersistence.namespace,
                annotationUUID: uuid, revision: snapshot.revision,
                payloadDigest: snapshot.version!.payloadDigest, replayed: false, deliveries: [])
        }
    }

    private final class Scope: NotebookAnnotationSourceOwner {
        let annotationID: Int64 = 17
        let annotationUUID: UUID
        let profileID: UUID
        var isCurrent = true
        init(_ fixture: Fixture) { annotationUUID = fixture.uuid; profileID = fixture.profile }
        func requireCurrent() throws { if !isCurrent { throw AnnotationLocalEditorError.retired } }
        func retire() { isCurrent = false }
    }

    private final class LocalPort: NotebookAnnotationLocalSession {
        let snapshot: AnnotationLocalEditorSnapshot
        var annotationUUID: UUID { snapshot.annotationUUID }
        var databaseURL: URL { snapshot.databaseURL }
        var isCurrent = true
        var preparations = 0
        var intents: [AnnotationLocalEditorIntent] = []
        var loseNextAcknowledgement = false
        var refuseAsSuperseded = false
        var result: AnnotationLocalEditorOutcome?
        var beforeReply: (() -> Void)?
        init(_ snapshot: AnnotationLocalEditorSnapshot) { self.snapshot = snapshot }
        func read() async throws -> AnnotationLocalEditorSnapshot { snapshot }
        func prepareSave(snapshot: AnnotationLocalEditorSnapshot, mutationID: UUID,
                         body: TorahAnnotationEnvelope.RichBody, textPreview: String,
                         editorRevision: String?) throws -> AnnotationLocalEditorIntent {
            preparations += 1
            return .init(mutationID: mutationID, snapshot: snapshot, body: body,
                textPreview: textPreview, editorRevision: editorRevision,
                intentDigest: AnnotationExchangePlatformDigest().sha256(body.bytes))
        }
        func save(_ intent: AnnotationLocalEditorIntent) async throws -> AnnotationLocalEditorOutcome {
            intents.append(intent)
            if loseNextAcknowledgement {
                loseNextAcknowledgement = false
                throw FixtureFailure.lostAcknowledgement
            }
            if refuseAsSuperseded { throw AnnotationExchangeError.staleRevision }
            beforeReply?()
            guard let result else { throw FixtureFailure.missingReply }
            return result
        }
        func retire() { isCurrent = false }
    }
}

#else
import XCTest

final class NotebookAnnotationConsumerTests: XCTestCase {
    func testSkippedInThisBuild() throws {
        throw XCTSkip("NotebookKit or AnytypeOriginalEditor is not part of this build, so the notebook consumer it tests is not compiled; these tests did not run.")
    }
}
#endif
