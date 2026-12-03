#if canImport(UnifiedDocumentsSDK)
import XCTest
import Foundation
import SQLite3
import Synchronization
import OtzariaActionCore
import UnifiedDocumentsSDK
#if canImport(UnifiedDocumentsProvenance) && canImport(PinkhaAnyEngine)
import UnifiedDocumentsProvenance
import PinkhaAnyEngine
#endif
@testable import Maktabah

/// Actual original SQLite/ledger checks in disposable databases. The intention
/// fixture encodes the ORIGINAL public UnifiedOpaquePayload, not a mirror SDK.
/// These checks establish no native service, shared authority or UI acceptance.
@MainActor
final class UnifiedAnnotationLedgerAcceptanceTests: XCTestCase {
    func testExplicitRetentionIsAtomicAndLeavesOriginalAnnotationHistoryAndCloudQueueIntact() throws {
        let f = try Fixture()
        let original = try f.originalState()
        let observed = try f.shared.observe()
        XCTAssertEqual(try f.extensionTableCount(), 0, "Discovery must not install a schema")
        let intent = try f.intent()
        let retained = try f.shared.admitAndRetain(intent, consent: f.consent, observed: observed)
        XCTAssertEqual(retained.intent.originalBytes, intent.originalBytes)
        XCTAssertEqual(retained.sourceVersion.payload, f.version.payload)
        XCTAssertEqual(retained.originalDecisionBytes, try f.consent.originalDecisionBytes)
        XCTAssertEqual(retained.head.generation, 1)
        XCTAssertEqual(retained.head.state, .held)
        XCTAssertFalse(retained.head.selectsSharedAuthority)
        XCTAssertEqual(try f.originalState(), original)
        XCTAssertThrowsError(try f.shared.requireSharedAuthorityEnforcement()) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .sharedAuthorityUnavailable)
        }
        XCTAssertEqual(try f.count("otzaria_annotation_exchange_unified_intents"), 1)
        XCTAssertEqual(try f.count("otzaria_annotation_exchange_unified_receipts"), 0)
    }

    func testRetainedOperationReopensAndReplaysExactBytesWithoutNewIdentityOrCAS() throws {
        let f = try Fixture()
        let intent = try f.intent(sourceSuffix: "Caf\u{0065}\u{0301}")
        let first = try f.shared.admitAndRetain(intent, consent: f.consent, observed: f.shared.observe())
        let reopened = try f.reopen()
        let historical = try XCTUnwrap(reopened.retainedOriginalIntent(operationID: intent.operationID))
        XCTAssertEqual(historical.intent.originalBytes, intent.originalBytes)
        let replay = try reopened.admitAndRetain(intent, consent: f.consent, observed: reopened.observe())
        XCTAssertEqual(replay.head, first.head)
        XCTAssertEqual(try reopened.recheckOriginalSourceAndConsent(intent).head, first.head)

        let normalized = try f.intent(operationID: intent.operationID, sourceSuffix: "Caf\u{00e9}")
        XCTAssertNotEqual(normalized.originalBytes, intent.originalBytes)
        XCTAssertThrowsError(try reopened.admitAndRetain(normalized, consent: f.consent, observed: reopened.observe())) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .invalidIntent)
        }
        XCTAssertThrowsError(try reopened.admitAndRetain(f.intent(), consent: f.consent, observed: reopened.observe())) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .intentAlreadyRetained)
        }
        XCTAssertEqual(try f.count("annotations"), 1)
        XCTAssertEqual(try f.count("otzaria_annotation_exchange_versions"), 1)
        XCTAssertEqual(try f.count("otzaria_annotation_exchange_unified_intents"), 1)
    }

    func testSourceChangeOrAdvancedLedgerHeadRefusesTheCapturedIntentBeforeExtensionWrites() throws {
        let f = try Fixture()
        let observed = try f.shared.observe()
        try f.database.execute(query: "UPDATE annotations SET context = ? WHERE ckRecordId = ?;",
                               parameters: ["Caf\u{00e9}", f.annotationUUID.uuidString])
        XCTAssertThrowsError(try f.shared.admitAndRetain(f.intent(), consent: f.consent, observed: observed)) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .staleObservation)
        }
        XCTAssertEqual(try f.extensionTableCount(), 0)

        let advanced = try Fixture()
        let before = try advanced.shared.observe()
        _ = try advanced.ledger.commitLocal(mutationID: UUID(), payload: advanced.version.payload,
            expectedSource: before.source, expectedRevision: before.version.revision)
        XCTAssertThrowsError(try advanced.shared.admitAndRetain(advanced.intent(), consent: advanced.consent, observed: before)) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .staleObservation)
        }
        XCTAssertEqual(try advanced.extensionTableCount(), 0)
    }

    func testRevocationAndNewOptInUseMonotonicCASAndCannotReactivateOldOperation() throws {
        let f = try Fixture()
        let first = try f.shared.admitAndRetain(f.intent(), consent: f.consent, observed: f.shared.observe())
        let revoked = try f.shared.releaseUnselectedHold(first.head, revokeConsent: true)
        XCTAssertEqual(revoked.generation, 2)
        XCTAssertEqual(revoked.state, .revoked)
        XCTAssertThrowsError(try f.shared.recheckOriginalSourceAndConsent(first.intent)) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .revokedIntent)
        }
        let nextConsent = try f.makeConsent(id: UUID())
        let next = try f.shared.admitAndRetain(f.intent(consentID: nextConsent.id),
            consent: nextConsent, observed: f.shared.observe())
        XCTAssertEqual(next.head.generation, 3)
        XCTAssertThrowsError(try f.shared.releaseUnselectedHold(first.head, revokeConsent: true)) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .staleObservation)
        }
        XCTAssertThrowsError(try f.shared.admitAndRetain(first.intent, consent: f.consent, observed: f.shared.observe())) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .revokedIntent)
        }
        XCTAssertEqual(try f.count("otzaria_annotation_exchange_unified_intents"), 2)
        XCTAssertEqual(try f.count("annotations"), 1)
    }

    func testCrossProfileAccountAndForeignObservationCannotReadOrRenewAnIntent() throws {
        let f = try Fixture()
        let observed = try f.shared.observe()
        let retained = try f.shared.admitAndRetain(f.intent(), consent: f.consent, observed: observed)
        let otherProfile = try f.makeShared(profileID: UUID())
        XCTAssertThrowsError(try otherProfile.retainedOriginalIntent(operationID: retained.intent.operationID)) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .wrongScope)
        }
        let otherAccount = try f.makeShared(account: "other-account")
        XCTAssertThrowsError(try otherAccount.retainedOriginalIntent(operationID: retained.intent.operationID)) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .wrongScope)
        }
        let sameScopeNewOwner = try f.makeShared()
        XCTAssertThrowsError(try sameScopeNewOwner.admitAndRetain(retained.intent, consent: f.consent, observed: observed)) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .wrongScope)
        }
        XCTAssertEqual(try f.count("otzaria_annotation_exchange_unified_intents"), 1)
    }

    func testRevokedConsentCannotAuthorizeANewOperationEvenAfterFreshObservationAndLaterHeads() throws {
        let f = try Fixture()
        let first = try f.shared.admitAndRetain(f.intent(), consent: f.consent, observed: f.shared.observe())
        _ = try f.shared.releaseUnselectedHold(first.head, revokeConsent: true)
        let newOperationSameConsent = try f.intent()
        XCTAssertThrowsError(try f.shared.admitAndRetain(newOperationSameConsent,
            consent: f.consent, observed: f.shared.observe())) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .revokedIntent)
        }
        let freshConsent = try f.makeConsent(id: UUID())
        let next = try f.shared.admitAndRetain(f.intent(consentID: freshConsent.id),
            consent: freshConsent, observed: f.shared.observe())
        _ = try f.shared.releaseUnselectedHold(next.head, revokeConsent: false)
        XCTAssertThrowsError(try f.shared.admitAndRetain(newOperationSameConsent,
            consent: f.consent, observed: f.shared.observe())) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .revokedIntent)
        }
        XCTAssertTrue(try XCTUnwrap(f.shared.retainedOriginalIntent(operationID: first.intent.operationID)).consentRevoked)
        XCTAssertEqual(try f.count("otzaria_annotation_exchange_unified_intents"), 2)
    }

    func testOwnerRetiredAfterIntentInsertRollsBackExtensionAtActualOuterCommit() throws {
        let f = try Fixture()
        let original = try f.originalState()
        let observed = try f.shared.observe()
        f.database.retireAfterIntentInsert(f.owner)
        XCTAssertThrowsError(try f.shared.admitAndRetain(f.intent(), consent: f.consent, observed: observed)) {
            XCTAssertEqual($0 as? AnnotationLocalEditorError, .retired)
        }
        XCTAssertFalse(f.owner.isCurrent)
        XCTAssertEqual(sqlite3_get_autocommit(f.database.dbPointer), 1)
        XCTAssertEqual(try f.extensionTableCount(), 0)
        XCTAssertEqual(try f.originalState(), original)
    }

    func testUnselectedReceiptIsImmutableAndSurvivesReleaseWithoutSelectingOrDeletingData() throws {
        let f = try Fixture()
        let held = try f.shared.admitAndRetain(f.intent(), consent: f.consent, observed: f.shared.observe())
        let target = try UnifiedDocumentReference(scope: f.scope.documents,
            logicalID: f.annotationUUID, nativeObjectID: "native-staging-target")
        let receipt = Data("historical original SDK receipt fixture".utf8)
        let prepared = try f.shared.retainUnselectedPreparation(operationID: held.intent.operationID,
            target: target, originalReceipt: receipt, expectedHead: held.head)
        XCTAssertEqual(prepared.head.generation, 2)
        let replay = try f.shared.retainUnselectedPreparation(operationID: held.intent.operationID,
            target: target, originalReceipt: receipt, expectedHead: prepared.head)
        XCTAssertEqual(replay.head, prepared.head)
        XCTAssertThrowsError(try f.shared.retainUnselectedPreparation(operationID: held.intent.operationID,
            target: target, originalReceipt: Data("different".utf8), expectedHead: prepared.head)) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .invalidIntent)
        }
        let released = try f.shared.releaseUnselectedHold(prepared.head, revokeConsent: false)
        XCTAssertEqual(released.state, .released)
        XCTAssertFalse(released.selectsSharedAuthority)
        let retained = try XCTUnwrap(f.shared.retainedOriginalIntent(operationID: held.intent.operationID))
        XCTAssertEqual(retained.preparationReceipt, receipt)
        XCTAssertEqual(retained.target, target)
        XCTAssertEqual(try f.count("annotations"), 1)
        XCTAssertEqual(try f.count("otzaria_annotation_exchange_versions"), 1)
    }

    func testExistingNativeConsentLinkThenUnlinkDoesNotRenewAnOldObservation() throws {
        let f = try Fixture()
        let observed = try f.shared.observe()
        let destination = try AnnotationExchangeDestination(destination: "anytype.original",
            account: f.scope.documents.accountID, space: f.scope.documents.spaceID)
        try f.database.transaction {
            try f.ledger.acceptNativeOrigin(.init(destination: destination, objectID: "native-source",
                nativeRootSHA256: String(repeating: "a", count: 64), nativeResponseSHA256: String(repeating: "b", count: 64)),
                version: f.version, enableLink: true, expectedConsent: observed.nativeConsent)
        }
        let link = try XCTUnwrap(f.ledger.nativeLinks(namespace: f.scope.namespace, annotationUUID: f.annotationUUID).first)
        try f.ledger.unlinkNativeCopy(link)
        XCTAssertTrue(try f.ledger.nativeLinks(namespace: f.scope.namespace, annotationUUID: f.annotationUUID).isEmpty)
        XCTAssertThrowsError(try f.shared.admitAndRetain(f.intent(), consent: f.consent, observed: observed)) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .staleObservation)
        }
        XCTAssertEqual(try f.extensionTableCount(), 0)
    }

    func testPartialFutureSchemaAndPendingOriginalDeletionFailClosed() throws {
        let f = try Fixture()
        try f.database.execute(query: "CREATE TABLE otzaria_annotation_exchange_unified_schema (future_contract TEXT);")
        XCTAssertThrowsError(try f.shared.observe()) {
            XCTAssertEqual($0 as? AnnotationExchangeUnifiedDocumentsError, .unsupportedSchema)
        }
        XCTAssertEqual(try f.extensionTableCount(), 1)
        let deleting = try Fixture()
        try deleting.connection.syncPending.addPendingSync(ckRecordId: deleting.annotationUUID.uuidString, operation: "delete")
        XCTAssertThrowsError(try deleting.shared.observe()) {
            XCTAssertEqual($0 as? AnnotationLocalEditorError, .pendingDeletion)
        }
        XCTAssertEqual(try deleting.extensionTableCount(), 0)
    }

    #if canImport(UnifiedDocumentsProvenance) && canImport(PinkhaAnyEngine)
    func testActualProvenanceCallbackParsesOriginalEnvelopeAndRetainsCanonicalSDKIntent() async throws {
        let f = try Fixture()
        let target = try f.nativeTarget()
        let authority = try OtzariaUnifiedAnnotationCarrierAuthority(ledger: f.shared, consent: f.consent,
            observed: f.shared.observe(), target: target, requireCurrentOriginalOwner: { try f.owner.requireCurrent() })
        let envelope = try authority.originalEnvelope()
        XCTAssertEqual(envelope.bytes, f.version.payload)
        let intent = try f.carrierIntent(target: target, envelope: envelope)
        let witness = try await authority.admitAndRetainOriginalIntent(intent)
        XCTAssertEqual(witness.annotationUUID, f.annotationUUID)
        XCTAssertEqual(witness.namespace, f.version.namespace)
        XCTAssertEqual(witness.envelopeSchemaVersion, Int(TorahAnnotationEnvelopeCodec.schemaVersion))
        XCTAssertEqual(witness.envelopeSHA256, f.version.payloadDigest)
        XCTAssertEqual(witness.intentSHA256, try intent.intentSHA256())
        let retained = try XCTUnwrap(f.shared.retainedOriginalIntent(operationID: intent.operationID))
        XCTAssertEqual(retained.intent.originalBytes, try intent.canonicalIntentBytes())
        XCTAssertEqual(retained.sourceVersion.payload, envelope.bytes)
        let repeated = try await authority.recheckOriginalSourceAndConsent(intent)
        XCTAssertEqual(repeated, witness)
        XCTAssertFalse(retained.head.selectsSharedAuthority)
    }

    func testActualProvenanceCallbackRefusesChangedCASDestinationAndEnvelopeBeforeRetention() async throws {
        let f = try Fixture()
        let target = try f.nativeTarget()
        let authority = try OtzariaUnifiedAnnotationCarrierAuthority(ledger: f.shared, consent: f.consent,
            observed: f.shared.observe(), target: target, requireCurrentOriginalOwner: { try f.owner.requireCurrent() })
        let envelope = try authority.originalEnvelope()
        let changedCAS = try f.carrierIntent(target: target, envelope: envelope, nativeVersion: "another-owner-token")
        let otherTarget = try f.nativeTarget(objectID: "unselected-object")
        let changedDestination = try f.carrierIntent(target: otherTarget, envelope: envelope)
        let changedEnvelope = try UnifiedOpaquePayload(contractIdentifier: envelope.contractIdentifier,
            schemaVersion: envelope.schemaVersion, bytes: envelope.bytes + Data(" ".utf8))
        let changedBytes = try f.carrierIntent(target: target, envelope: changedEnvelope)
        for intent in [changedCAS, changedDestination, changedBytes] {
            do { _ = try await authority.admitAndRetainOriginalIntent(intent); XCTFail("Unadmitted original bytes accepted") }
            catch { XCTAssertEqual(error as? AnnotationExchangeUnifiedDocumentsError, .invalidIntent) }
        }
        XCTAssertEqual(try f.extensionTableCount(), 0)
        XCTAssertEqual(try f.count("otzaria_annotation_exchange_versions"), 1)
    }

    func testActualProvenanceRecheckRejectsRevokedConsentAndRetainsTheHistoricalIntent() async throws {
        let f = try Fixture()
        let target = try f.nativeTarget()
        let authority = try OtzariaUnifiedAnnotationCarrierAuthority(ledger: f.shared, consent: f.consent,
            observed: f.shared.observe(), target: target, requireCurrentOriginalOwner: { try f.owner.requireCurrent() })
        let intent = try f.carrierIntent(target: target, envelope: authority.originalEnvelope())
        _ = try await authority.admitAndRetainOriginalIntent(intent)
        let retained = try XCTUnwrap(f.shared.retainedOriginalIntent(operationID: intent.operationID))
        _ = try f.shared.releaseUnselectedHold(retained.head, revokeConsent: true)
        do { _ = try await authority.recheckOriginalSourceAndConsent(intent); XCTFail("Revoked carrier adopted") }
        catch { XCTAssertEqual(error as? AnnotationExchangeUnifiedDocumentsError, .revokedIntent) }
        XCTAssertEqual(try f.shared.retainedOriginalIntent(operationID: intent.operationID)?.intent.originalBytes,
                       try intent.canonicalIntentBytes())
        XCTAssertEqual(try f.count("otzaria_annotation_exchange_unified_receipts"), 0)
        XCTAssertEqual(try f.count("annotations"), 1)
    }
    #endif

    private final class RetirementDatabase: SQLiteDatabase, @unchecked Sendable {
        private let retireOnInsert = Mutex<AnnotationLocalEditorLifetime?>(nil)
        func retireAfterIntentInsert(_ owner: AnnotationLocalEditorLifetime) { retireOnInsert.withLock { $0 = owner } }
        override func execute(query: String, parameters: [Any] = []) throws {
            try super.execute(query: query, parameters: parameters)
            if query.contains("INSERT INTO main.otzaria_annotation_exchange_unified_intents") {
                let owner = retireOnInsert.withLock { value -> AnnotationLocalEditorLifetime? in
                    let retained = value; value = nil; return retained
                }
                owner?.retire()
            }
        }
    }

    private final class Fixture {
        let url: URL
        let database: RetirementDatabase
        let connection: AnnotationLocalEditorConnection
        let owner: AnnotationLocalEditorLifetime
        let ledger: AnnotationExchangeLedger
        let shared: AnnotationExchangeUnifiedDocumentsLedger
        let annotationUUID: UUID
        let scope: AnnotationExchangeUnifiedScope
        let consent: AnnotationExchangeUnifiedConsent
        let version: AnnotationExchangeVersion

        init() throws {
            let directory = FileManager.default.temporaryDirectory.appendingPathComponent("PRO03-Unified-Ledger-" + UUID().uuidString)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("annotations.sqlite")
            let database = try RetirementDatabase(path: url.path)
            try database.execute(query: "CREATE TABLE annotations (id INTEGER PRIMARY KEY, ckRecordId TEXT, bkId INTEGER, contentId INTEGER, context TEXT, note TEXT, backendLocator TEXT, lastModified INTEGER);")
            try database.execute(query: "CREATE TABLE tags (id INTEGER PRIMARY KEY, name TEXT, normalizedName TEXT);")
            try database.execute(query: "CREATE TABLE annotation_tags (annotationId INTEGER, tagId INTEGER);")
            let uuid = UUID()
            try database.execute(query: "INSERT INTO annotations VALUES (1, ?, 28, 42, ?, ?, NULL, 1700000001);",
                parameters: [uuid.uuidString, "Caf\u{0065}\u{0301}", "מקור מקומי מקורי"])
            let pending = SyncPendingStore(database: database)
            try pending.createTable()
            try pending.addPendingSync(ckRecordId: uuid.uuidString, operation: "upload")
            let repository = AnnotationRepository.shared
            let connection = AnnotationLocalEditorConnection(database: database, syncPending: pending,
                databaseURL: url, lifetime: AnnotationLocalEditorLifetime(),
                mapRow: { repository.makeAnnotation(from: $0, tags: $1) })
            let ledger = AnnotationExchangeLedger(database: database, digest: AnnotationExchangePlatformDigest())
            let source = try ledger.captureSource(annotationUUID: uuid)
            let payload = try TorahAnnotationEnvelopeCodec.encode(.init(namespace: AnnotationLocalEditorPersistence.namespace,
                annotationUUID: uuid, originatingApp: "otzaria", source: source.metadata,
                richBody: .init(format: "markdown", formatVersion: 1, bytes: Data("# תורה\nCaf\u{0065}\u{0301}".utf8)),
                textPreview: "מקור מקומי מקורי", editorRevision: "fixture-source", title: "תורה", deletionState: .active))
            var fields = try AnnotationEnvelopeJSONCodec.decodeObject(payload)
            fields["futureUnknownMetadata"] = .object(["kept": .string("exact opaque value")])
            let original = try AnnotationExchangeValidation.canonical(.object(fields))
            try ledger.installSchema()
            let committed = try ledger.commitLocal(mutationID: UUID(), payload: original,
                expectedSource: source, expectedRevision: 0)
            let version = try XCTUnwrap(ledger.version(mutationID: committed.mutationID))
            let scope = try AnnotationExchangeUnifiedScope(profileID: UUID(), namespace: version.namespace,
                annotationUUID: uuid, documents: .init(accountID: "existing-account", workspaceID: "existing-workspace", spaceID: "existing-space"))
            let owner = AnnotationLocalEditorLifetime()
            self.url = url; self.database = database; self.connection = connection; self.owner = owner
            self.ledger = ledger; self.annotationUUID = uuid; self.scope = scope; self.version = version
            shared = try ledger.unifiedDocumentsState(scope: scope, connection: connection, owner: owner)
            consent = try .init(scope: scope, id: UUID(),
                target: .existingDocument(.init(scope: scope.documents, logicalID: uuid, nativeObjectID: "native-staging-target")),
                serverReadableContentAcknowledged: true,
                serverReadableSourceMetadataAcknowledged: true, originalSourceRetentionAcknowledged: true)
            print("PRO03_UNIFIED_LEDGER_FIXTURE " + directory.path)
        }

        func makeConsent(id: UUID) throws -> AnnotationExchangeUnifiedConsent {
            try .init(scope: scope, id: id,
                target: .existingDocument(.init(scope: scope.documents, logicalID: annotationUUID, nativeObjectID: "native-staging-target")),
                serverReadableContentAcknowledged: true,
                serverReadableSourceMetadataAcknowledged: true, originalSourceRetentionAcknowledged: true)
        }

        func intent(operationID: UUID = UUID(), consentID: UUID? = nil,
                    sourceSuffix: String = "original") throws -> AnnotationExchangeUnifiedIntent {
            let opaque = try UnifiedOpaquePayload(contractIdentifier: "otzaria-annotation-envelope",
                schemaVersion: 1, bytes: version.payload + Data(sourceSuffix.utf8))
            return try .init(operationID: operationID, purpose: .provenance,
                originalContract: "original-sdk-retention-fixture-v1",
                originalBytes: AnnotationExchangeUnifiedDocumentsLedger.encodeOriginal(opaque),
                consentID: consentID ?? consent.id)
        }

        func makeShared(profileID: UUID? = nil, account: String? = nil) throws -> AnnotationExchangeUnifiedDocumentsLedger {
            let next = try AnnotationExchangeUnifiedScope(profileID: profileID ?? scope.profileID,
                namespace: scope.namespace, annotationUUID: annotationUUID,
                documents: .init(accountID: account ?? scope.documents.accountID,
                                 workspaceID: scope.documents.workspaceID, spaceID: scope.documents.spaceID))
            return try ledger.unifiedDocumentsState(scope: next, connection: connection, owner: AnnotationLocalEditorLifetime())
        }

        func reopen() throws -> AnnotationExchangeUnifiedDocumentsLedger {
            let reopened = try SQLiteDatabase(path: url.path)
            let repository = AnnotationRepository.shared
            let connection = AnnotationLocalEditorConnection(database: reopened, syncPending: SyncPendingStore(database: reopened),
                databaseURL: url, lifetime: AnnotationLocalEditorLifetime(), mapRow: { repository.makeAnnotation(from: $0, tags: $1) })
            return try AnnotationExchangeLedger(database: reopened, digest: AnnotationExchangePlatformDigest())
                .unifiedDocumentsState(scope: scope, connection: connection, owner: AnnotationLocalEditorLifetime())
        }

        #if canImport(UnifiedDocumentsProvenance) && canImport(PinkhaAnyEngine)
        func nativeTarget(objectID: String = "native-staging-target") throws -> UnifiedDocumentSnapshot {
            let reference = try UnifiedDocumentReference(scope: scope.documents,
                logicalID: annotationUUID, nativeObjectID: objectID)
            let query: AnyJSON = .object(["records": .array([.object([
                "id": .string("paragraph"), "type": .string("paragraph"), "text": .string("Existing native body"),
                "nav": .object(["parentId": .string(""), "pos": .string("a")]),
                "_ver": .object(["*": .string("original-native-block")])
            ])]), "total": .integer(1), "hasNext": .bool(false)])
            let row: AnyJSON = .object(["id": .string(objectID), "spaceId": .string(scope.documents.spaceID),
                "any": .object(["type": .string("page"), "name": .string("Existing native document")])])
            return .init(reference: reference, nativeVersion: "original-native-version", engineStartedAt: "fixture-owner-run",
                ownerGeneration: UUID(), native: try .init(spaceID: scope.documents.spaceID, objectID: objectID,
                    title: "Existing native document", response: query), nativeObject: row, markdown: "Existing native body",
                responses: .init(identity: Data(), object: Data(), blockQuery: Data(), markdown: Data()))
        }

        /// Decode an actual public SDK intention for host callback tests. No
        /// duplicate SDK type/backend/native runtime is defined by this fixture.
        func carrierIntent(target: UnifiedDocumentSnapshot, envelope: UnifiedOpaquePayload,
                           nativeVersion: String? = nil) throws -> UnifiedAnnotationCarrierIntent {
            let encoder = JSONEncoder()
            let fields: [String: Any] = [
                "contract": UnifiedDocumentsProvenanceContract.carrier,
                "document": try JSONSerialization.jsonObject(with: encoder.encode(target.reference)),
                "originalNativeVersion": nativeVersion ?? target.nativeVersion,
                "operationID": UUID().uuidString, "namespace": scope.namespace,
                "annotationUUID": annotationUUID.uuidString,
                "originalEnvelope": try JSONSerialization.jsonObject(with: encoder.encode(envelope)),
                "serverReadableConsent": true
            ]
            return try JSONDecoder().decode(UnifiedAnnotationCarrierIntent.self,
                from: JSONSerialization.data(withJSONObject: fields, options: [.sortedKeys, .withoutEscapingSlashes]))
        }
        #endif

        func count(_ name: String) throws -> Int64 {
            try database.fetch(query: "SELECT COUNT(*) FROM \(name);") { $0.int64(at: 0) }.first ?? -1
        }
        func extensionTableCount() throws -> Int64 {
            try database.fetch(query: "SELECT COUNT(*) FROM sqlite_master WHERE type = 'table' AND name GLOB 'otzaria_annotation_exchange_unified_*';") { $0.int64(at: 0) }.first ?? -1
        }
        func originalState() throws -> Data {
            let source = try ledger.captureSource(annotationUUID: annotationUUID)
            let head = try XCTUnwrap(ledger.currentVersion(namespace: scope.namespace, annotationUUID: annotationUUID))
            let pending = try database.fetch(query: "SELECT ck_record_id, operation, queued_at FROM sync_pending ORDER BY ck_record_id;") { row in
                [row.string(at: 0)!, row.string(at: 1)!, String(row.int64(at: 2))]
            }
            return try JSONEncoder().encode([source.canonicalBytes.base64EncodedString(), head.payload.base64EncodedString(),
                String(head.revision), String(try count("annotations")), String(try count("otzaria_annotation_exchange_versions")),
                String(try count("otzaria_annotation_exchange_outbox")), String(decoding: JSONEncoder().encode(pending), as: UTF8.self)])
        }
    }
}
#endif
