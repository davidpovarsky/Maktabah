import XCTest
import Foundation
import SQLite3
@testable import Maktabah

/// Exercises the original SQLite wrapper, row mapper, repository insertion,
/// tags, pending queue and LocalEditor ledger in an isolated temporary database.
/// These checks do not activate an unsaved SDK editor or claim real UI gates.
@MainActor
final class AnnotationFirstSaveAcceptanceTests: XCTestCase {
    func testPreparationIsInertAndExplicitSaveCommitsOneOriginalRichAnnotation() throws {
        let fixture = try Fixture()
        let source = "# תורה\n\nExact source Caf\u{0065}\u{0301}"
        let operation = try fixture.prepare(source: source)
        XCTAssertNil(fixture.reserved.id)
        XCTAssertNotNil(fixture.reserved.ckRecordId.flatMap(UUID.init(uuidString:)))
        XCTAssertEqual(try fixture.count("annotations"), 0)
        XCTAssertEqual(try fixture.count("tags"), 0)
        XCTAssertEqual(try fixture.count("sync_pending"), 0)
        XCTAssertFalse(try fixture.ledger.hasInstalledSchema())
        XCTAssertNil(operation.committedReceipt)
        XCTAssertNil(operation.historicalCommit)

        let result = try fixture.persistence.commit(operation)
        let saved = result.saved
        XCTAssertFalse(saved.receipt.replayed)
        XCTAssertEqual(saved.receipt.annotationUUID, fixture.persistence.annotationUUID)
        XCTAssertEqual(saved.receipt.mutationID, operation.mutationID)
        XCTAssertEqual(saved.receipt.revision, 1)
        XCTAssertEqual(saved.snapshot.annotation.ckRecordId, fixture.reserved.ckRecordId)
        XCTAssertEqual(saved.snapshot.annotation.bkId, fixture.reserved.bkId)
        XCTAssertEqual(saved.snapshot.annotation.contentId, fixture.reserved.contentId)
        XCTAssertEqual(saved.snapshot.annotation.range, fixture.reserved.range)
        XCTAssertEqual(saved.snapshot.annotation.rangeDiacritics, fixture.reserved.rangeDiacritics)
        XCTAssertEqual(Data(saved.snapshot.annotation.context.utf8), Data(fixture.reserved.context.utf8))
        XCTAssertEqual(Set(saved.snapshot.annotation.tags), Set(["תורה", "Source"]))
        XCTAssertEqual(try fixture.body(saved.snapshot), Data(source.utf8))
        XCTAssertEqual(saved.snapshot.source,
                       try fixture.ledger.captureSource(annotationUUID: fixture.persistence.annotationUUID))
        XCTAssertEqual(try fixture.count("annotations"), 1)
        XCTAssertEqual(try fixture.count("otzaria_annotation_exchange_versions"), 1)
        XCTAssertEqual(try fixture.count("otzaria_annotation_exchange_heads"), 1)
        XCTAssertEqual(try fixture.count("otzaria_annotation_exchange_outbox"), 0)
        XCTAssertEqual(fixture.pending.fetchPendingSync(operation: "upload"), [fixture.reserved.ckRecordId!])
        XCTAssertTrue(result.persistence.canDeliver(saved))
        XCTAssertEqual(operation.committedReceipt?.mutationID, saved.receipt.mutationID)
        XCTAssertEqual(operation.committedReceipt?.payloadDigest, saved.receipt.payloadDigest)
    }

    func testSameOperationReplaysAndFreshOperationsCannotAdoptItsReceipt() throws {
        let fixture = try Fixture()
        let source = "Retained first source שלום"
        let operation = try fixture.prepare(source: source)
        let first = try fixture.persistence.commit(operation)
        let firstPending = try fixture.pendingStamp()
        let replay = try fixture.persistence.commit(operation)
        XCTAssertTrue(replay.saved.receipt.replayed)
        XCTAssertEqual(replay.saved.receipt.mutationID, first.saved.receipt.mutationID)
        XCTAssertEqual(replay.saved.receipt.revision, first.saved.receipt.revision)
        XCTAssertEqual(replay.saved.receipt.payloadDigest, first.saved.receipt.payloadDigest)
        XCTAssertEqual(replay.saved.snapshot.annotation.id, first.saved.snapshot.annotation.id)
        XCTAssertEqual(try fixture.pendingStamp(), firstPending)

        let replacement = try fixture.prepare(source: "different request", mutationID: operation.mutationID)
        XCTAssertThrowsError(try fixture.persistence.commit(replacement)) {
            XCTAssertEqual($0 as? AnnotationExchangeError, .idempotencyConflict)
        }
        let differentOperation = try fixture.prepare(source: "another creation")
        XCTAssertThrowsError(try fixture.persistence.commit(differentOperation)) {
            XCTAssertEqual($0 as? AnnotationExchangeError, .idempotencyConflict)
        }
        XCTAssertEqual(try fixture.count("annotations"), 1)
        XCTAssertEqual(try fixture.count("otzaria_annotation_exchange_versions"), 1)
        XCTAssertEqual(try fixture.body(try first.persistence.read()), Data(source.utf8))
    }

    func testFailedRichCommitRollsBackRowTagsPendingAndHistoryThenSameOperationCanRetry() throws {
        let fixture = try Fixture()
        try fixture.ledger.installSchema()
        let operation = try fixture.prepare(source: "Whole atomic draft תורה")
        var rejectedVersionInsert = false
        try withUnsafeMutablePointer(to: &rejectedVersionInsert) { rejected in
            let handle = fixture.database.dbPointer
            // The ledger verifies its schema before beginning a write. Deny
            // this connection's real INSERT without introducing a trigger.
            let status = sqlite3_set_authorizer(handle, { context, action, table, _, _, _ in
                guard action == SQLITE_INSERT, let context, let table,
                      String(cString: table) == "otzaria_annotation_exchange_versions" else {
                    return SQLITE_OK
                }
                context.assumingMemoryBound(to: Bool.self).pointee = true
                return SQLITE_DENY
            }, rejected)
            XCTAssertEqual(status, SQLITE_OK)
            defer { sqlite3_set_authorizer(handle, nil, nil) }
            XCTAssertThrowsError(try fixture.persistence.commit(operation)) {
                XCTAssertNotEqual($0 as? AnnotationExchangeError, .schemaMismatch)
            }
        }
        XCTAssertTrue(rejectedVersionInsert)
        XCTAssertNil(operation.committedReceipt, "An inner savepoint is not an outer commit receipt")
        for table in ["annotations", "annotation_tags", "tags", "sync_pending",
                      "otzaria_annotation_exchange_versions", "otzaria_annotation_exchange_heads",
                      "otzaria_annotation_exchange_outbox"] {
            XCTAssertEqual(try fixture.count(table), 0, "Outer rollback must cover \(table)")
        }
        XCTAssertEqual(sqlite3_get_autocommit(fixture.database.dbPointer), 1)
        let saved = try fixture.persistence.commit(operation).saved
        XCTAssertFalse(saved.receipt.replayed, "A rolled-back attempt has no durable receipt")
        XCTAssertEqual(saved.receipt.mutationID, operation.mutationID)
        XCTAssertEqual(saved.snapshot.annotation.ckRecordId, fixture.reserved.ckRecordId)
        XCTAssertEqual(saved.receipt.revision, 1)
        XCTAssertEqual(try fixture.count("annotations"), 1)
    }

    func testOwnerRetirementBeforeAndDuringFirstSaveLeavesNoPartialAnnotation() throws {
        let before = try Fixture()
        let refused = try before.prepare(source: "not admitted")
        before.owner.retire()
        XCTAssertThrowsError(try before.persistence.commit(refused)) {
            XCTAssertEqual($0 as? AnnotationLocalEditorError, .retired)
        }
        XCTAssertEqual(try before.count("annotations"), 0)
        XCTAssertFalse(try before.ledger.hasInstalledSchema())

        let during = try Fixture()
        try during.ledger.installSchema()
        let operation = try during.prepare(source: "revoked during original SQLite write")
        let handle = during.database.dbPointer
        // Observe a real version row insertion on this fixture's connection,
        // with the original SQLite schema still intact.
        let owner = Unmanaged.passUnretained(during.owner).toOpaque()
        sqlite3_update_hook(handle, { context, action, schema, table, _ in
            guard action == SQLITE_INSERT, let context, let schema, let table,
                  String(cString: schema) == "main",
                  String(cString: table) == "otzaria_annotation_exchange_versions" else { return }
            Unmanaged<AnnotationLocalEditorLifetime>.fromOpaque(context).takeUnretainedValue().retire()
        }, owner)
        defer {
            sqlite3_update_hook(handle, nil, nil)
            withExtendedLifetime(during.owner) {}
        }
        XCTAssertThrowsError(try during.persistence.commit(operation)) {
            XCTAssertEqual($0 as? AnnotationLocalEditorError, .retired)
        }
        XCTAssertNil(operation.committedReceipt)
        XCTAssertFalse(during.owner.isCurrent)
        for table in ["annotations", "tags", "annotation_tags", "sync_pending",
                      "otzaria_annotation_exchange_versions", "otzaria_annotation_exchange_heads"] {
            XCTAssertEqual(try during.count(table), 0)
        }
        XCTAssertEqual(sqlite3_get_autocommit(during.database.dbPointer), 1)
    }

    func testRetainedHistoricalCreationCannotReplaceAnAdvancedCurrentHead() throws {
        let fixture = try Fixture()
        let operation = try fixture.prepare(source: "first saved source")
        let first = try fixture.persistence.commit(operation)
        let nextSource = "newer saved source"
        let next = try first.persistence.prepare(snapshot: first.saved.snapshot, mutationID: UUID(),
            body: .init(format: "markdown", formatVersion: 1, bytes: Data(nextSource.utf8)),
            textPreview: nextSource, editorRevision: "second-explicit-save")
        let advanced = try first.persistence.commit(next)
        XCTAssertEqual(advanced.receipt.revision, 2)
        XCTAssertThrowsError(try fixture.persistence.commit(operation)) {
            XCTAssertEqual($0 as? AnnotationFirstSaveRecoveryError, .committedCurrentUnavailable)
        }
        let historical = try XCTUnwrap(operation.historicalCommit)
        XCTAssertEqual(historical.mutationID, operation.mutationID)
        XCTAssertEqual(historical.namespace, AnnotationLocalEditorPersistence.namespace)
        XCTAssertEqual(historical.annotationUUID, fixture.persistence.annotationUUID)
        XCTAssertEqual(historical.revision, first.saved.receipt.revision)
        XCTAssertEqual(historical.payloadDigest, first.saved.receipt.payloadDigest)
        XCTAssertEqual(historical.sourceDigest, first.saved.snapshot.source.digest)
        XCTAssertEqual(operation.committedReceipt?.mutationID, first.saved.receipt.mutationID)
        XCTAssertEqual(operation.committedReceipt?.revision, first.saved.receipt.revision)
        XCTAssertEqual(operation.committedReceipt?.payloadDigest, first.saved.receipt.payloadDigest)
        XCTAssertNotEqual(historical.revision, advanced.receipt.revision,
                          "A historical creation proof cannot stand in for the current head")
        XCTAssertEqual(try fixture.count("annotations"), 1)
        XCTAssertEqual(try fixture.count("otzaria_annotation_exchange_versions"), 2)
        XCTAssertEqual(try fixture.body(try first.persistence.read()), Data(nextSource.utf8))
    }

    func testForeignPreparedOperationIsRejectedBeforeAdmittingLocalCreation() throws {
        let local = try Fixture()
        let foreign = try Fixture()
        let foreignOperation = try foreign.prepare(source: "another captured profile")
        XCTAssertFalse(local.persistence.owns(foreignOperation))
        XCTAssertThrowsError(try local.persistence.commit(foreignOperation)) {
            XCTAssertEqual($0 as? AnnotationLocalEditorError, .wrongOwner)
        }
        XCTAssertEqual(try local.count("annotations"), 0)
        XCTAssertEqual(try foreign.count("annotations"), 0)
        XCTAssertNil(foreignOperation.committedReceipt)
        let ownOperation = try local.prepare(source: "local original source")
        XCTAssertTrue(local.persistence.owns(ownOperation))
        let saved = try local.persistence.commit(ownOperation).saved
        XCTAssertEqual(saved.receipt.annotationUUID, local.persistence.annotationUUID)
        XCTAssertEqual(try local.count("annotations"), 1)
        XCTAssertEqual(try foreign.count("annotations"), 0)
    }

    func testCommitGuardProtectsOuterCommitAndPreservesOrdinaryNestedRollback() throws {
        let fixture = try Fixture()
        try fixture.database.execute(query: "CREATE TABLE commit_probe (value INTEGER NOT NULL);")
        try fixture.database.transaction {
            try fixture.database.execute(query: "INSERT INTO commit_probe VALUES (1);")
            do {
                try fixture.database.transaction {
                    try fixture.database.execute(query: "INSERT INTO commit_probe VALUES (2);")
                    throw ProbeFailure.rollback
                }
                XCTFail("Nested rollback was not requested")
            } catch ProbeFailure.rollback {}
            XCTAssertThrowsError(try fixture.database.transaction(commitGuard: { try $0() }) {
                try fixture.database.execute(query: "INSERT INTO commit_probe VALUES (9);")
            })
            try fixture.database.execute(query: "INSERT INTO commit_probe VALUES (3);")
        }
        XCTAssertEqual(try fixture.database.fetch(query: "SELECT value FROM commit_probe ORDER BY value;") {
            $0.int64(at: 0)
        }, [1, 3])

        XCTAssertThrowsError(try fixture.database.transaction(commitGuard: { commit in
            try fixture.owner.withCurrent { try commit() }
        }) {
            try fixture.database.execute(query: "INSERT INTO commit_probe VALUES (4);")
            fixture.owner.retire()
        }) {
            XCTAssertEqual($0 as? AnnotationLocalEditorError, .retired)
        }
        XCTAssertEqual(try fixture.count("commit_probe"), 2)
        XCTAssertEqual(sqlite3_get_autocommit(fixture.database.dbPointer), 1)
    }

    func testSuccessfulCommitIsNeverReportedAsRollbackWhenGuardUnwindsAfterward() throws {
        let fixture = try Fixture()
        try fixture.database.execute(query: "CREATE TABLE commit_probe (value INTEGER NOT NULL);")
        XCTAssertNoThrow(try fixture.database.transaction(commitGuard: { commit in
            try commit()
            throw ProbeFailure.afterCommit
        }) {
            try fixture.database.execute(query: "INSERT INTO commit_probe VALUES (1);")
        })
        XCTAssertEqual(try fixture.count("commit_probe"), 1)
        XCTAssertEqual(sqlite3_get_autocommit(fixture.database.dbPointer), 1)
        XCTAssertThrowsError(try fixture.database.transaction(commitGuard: { _ in }) {
            try fixture.database.execute(query: "INSERT INTO commit_probe VALUES (2);")
        })
        XCTAssertEqual(try fixture.count("commit_probe"), 1)
    }

    func testRetirementAfterCommitSuppressesDeliveryWithoutUndoingReceipt() throws {
        let fixture = try Fixture()
        let operation = try fixture.prepare(source: "durable before retirement")
        let committed = try fixture.persistence.commit(operation)
        fixture.owner.retire()
        XCTAssertFalse(committed.persistence.canDeliver(committed.saved))
        XCTAssertEqual(committed.saved.receipt.mutationID, operation.mutationID)
        XCTAssertEqual(committed.saved.receipt.revision, 1)
        XCTAssertEqual(try fixture.count("annotations"), 1)
        XCTAssertEqual(try fixture.count("otzaria_annotation_exchange_versions"), 1)
        XCTAssertEqual(fixture.pending.fetchPendingSync(operation: "upload"), [fixture.reserved.ckRecordId!])
    }

    private enum ProbeFailure: Error { case rollback, afterCommit }

    private struct Fixture {
        let database: SQLiteDatabase
        let pending: SyncPendingStore
        let connection: AnnotationLocalEditorConnection
        let owner: AnnotationLocalEditorLifetime
        let reserved: Annotation
        let persistence: AnnotationFirstSavePersistence
        var ledger: AnnotationExchangeLedger {
            .init(database: database, digest: AnnotationExchangePlatformDigest())
        }

        init() throws {
            let directory = FileManager.default.temporaryDirectory
                .appendingPathComponent("PRO03-first-save-" + UUID().uuidString, isDirectory: true)
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            let url = directory.appendingPathComponent("Annotations.sqlite")
            let database = try SQLiteDatabase(path: url.path)
            // Exact original row column order consumed by makeAnnotation(from:).
            try database.execute(query: """
                CREATE TABLE annotations (
                    id INTEGER PRIMARY KEY AUTOINCREMENT, bkId INTEGER, contentId INTEGER,
                    startIndex INTEGER, length INTEGER, startIndexDiac INTEGER, lengthDiac INTEGER,
                    color TEXT, type INTEGER, note TEXT, createdAt INTEGER, context TEXT,
                    part INTEGER, page INTEGER, ckRecordId TEXT, lastModified INTEGER,
                    backendLocator TEXT
                );
                """)
            try database.execute(query: "CREATE TABLE tags (id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT, normalizedName TEXT UNIQUE);")
            try database.execute(query: "CREATE TABLE annotation_tags (annotationId INTEGER NOT NULL, tagId INTEGER NOT NULL, PRIMARY KEY(annotationId, tagId));")
            let pending = SyncPendingStore(database: database)
            try pending.createTable()
            let owner = AnnotationLocalEditorLifetime()
            let repository = AnnotationRepository.shared
            let connection = AnnotationLocalEditorConnection(database: database, syncPending: pending,
                databaseURL: url, lifetime: AnnotationLocalEditorLifetime(),
                mapRow: { repository.makeAnnotation(from: $0, tags: $1) })
            var annotation = Annotation(id: nil, bkId: 28, contentId: 42,
                range: NSRange(location: 7, length: 11), rangeDiacritics: NSRange(location: 9, length: 15),
                colorHex: "#123456", type: .underline, note: nil, createdAt: 1_700_000_001,
                context: "מקור תורני מקורי", page: 12, part: 2, ckRecordId: nil, lastModified: nil)
            annotation.tags = [" תורה ", "Source", "source"]
            let reserved = repository.assigningAnnotationIdentityForInsertion(annotation)
            self.database = database; self.pending = pending; self.connection = connection
            self.owner = owner; self.reserved = reserved
            persistence = try .init(connection: connection, owner: owner, sessionID: UUID(),
                reservedAnnotation: reserved, repository: repository,
                formats: [try .init(identifier: "markdown", version: 1)])
            print("PRO03_FIRST_SAVE_FIXTURE " + directory.path)
        }

        func prepare(source: String, mutationID: UUID = UUID()) throws -> AnnotationFirstSaveOperation {
            try persistence.prepare(mutationID: mutationID,
                body: .init(format: "markdown", formatVersion: 1, bytes: Data(source.utf8)),
                textPreview: source, editorRevision: mutationID.uuidString)
        }

        func count(_ table: String) throws -> Int64 {
            try database.fetch(query: "SELECT count(*) FROM \(table);") { $0.int64(at: 0) }.first ?? -1
        }

        func pendingStamp() throws -> Int64 {
            try database.fetch(query: "SELECT queued_at FROM sync_pending WHERE ck_record_id = ?;",
                parameters: [reserved.ckRecordId!]) { $0.int64(at: 0) }.first ?? -1
        }

        func body(_ snapshot: AnnotationLocalEditorSnapshot) throws -> Data {
            guard case .supported(let envelope, _)? = snapshot.document else {
                throw AnnotationLocalEditorError.unsupportedEnvelope
            }
            return try XCTUnwrap(envelope.richBody?.bytes)
        }
    }
}
