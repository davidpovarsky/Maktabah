import Foundation
import XCTest
@testable import NotesSyncCore

// Only the providers are simulated. Imports, projection, trigger writes, capture and ACK use the app's SQLite store.
private final class Cloud {
    var notes: [String: Annotation] = [:]
    var events: [(String, Annotation?)] = []
    func send(_ id: String, _ note: Annotation?) {
        notes[id] = note
        events.append((id, note))
    }
}

private final class SQLiteDevice: NotesSyncStore {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    let repository = AnnotationRepository(connectionLifetime: { _ in nil })
    let lifetime = AnnotationLocalEditorLifetime()
    let destination = try! AnnotationExchangeDestination(destination: "cloudkit", account: String(repeating: "a", count: 64), space: "zone")
    let library: AnnotationBookResolver.Library
    var cursor = 0
    var state = NotesSyncState()
    var db: SQLiteDatabase { repository.db! }
    var outbox: AnnotationSyncQueue { .init(db: db) }
    var envelopes: AnnotationCloudEnvelopeStore {
        get throws { try .init(connection: repository.captureLocalEditorConnection(), digest: AnnotationExchangePlatformDigest()) }
    }

    init(_ library: AnnotationBookResolver.Library = first, account: String? = "account", cloud: Bool = true,
         upgrade: Bool = false) throws {
        self.library = library
        try reopen()
        if !upgrade { try outbox.configure(account: account, cloud: cloud) }
    }

    func reopen() throws {
        repository.disconnect()
        _ = try repository.setupAnnotationsDatabase(at: root)
    }

    deinit {
        repository.disconnect()
        try? FileManager.default.removeItem(at: root)
    }

    func note(_ id: String = recordName) throws -> Annotation? { try envelopes.annotation(record: id) }

    func annotations(ids: [String]) throws -> [Annotation] { try ids.compactMap { try note($0) } }
    func queue(_ operation: NotesSyncOperation) throws -> [String: NotesSyncItem] { try outbox.pending(operation.rawValue).mapValues(NotesSyncItem.init) }
    func queueEverything() throws { try outbox.queueEverything() }
    func acknowledge(_ items: [String: NotesSyncItem]) throws { try outbox.acknowledge(items.mapValues(\.change)) }
    func apply(saves: [Annotation], deletes: [String: Int64]) throws {
        _ = try outbox.applyAccount(repository: repository, saves: saves, deletes: deletes)
    }

    func write(_ value: Annotation, at time: Int64) throws {
        let id = value.ckRecordId!
        try db.transaction {
            if let old = try note(id) {
                _ = try repository.updateCloudKitAnnotation(db: db, ann: value, existingId: old.id!)
            } else { _ = try repository.addAnnotation(value) }
            try db.execute(query: "UPDATE annotations SET lastModified=? WHERE ckRecordId=?", parameters: [time, id])
            try repository.addPendingSync(ckRecordId: id, operation: "upload")
        }
    }

    func sync(_ server: MemoryServer) async throws {
        let engine = NotesSyncEngine(server: server, store: self, resolver: .init(library: library)) { self.state = $0 }
        try await engine.run(state, library: "library")
    }

    func receive(_ id: String, _ value: Annotation?) throws {
        _ = try envelopes.importChanges(annotations: value.map { [$0] } ?? [], incoming: [:],
            deletions: value == nil ? [id] : [], account: lifetime, destination: destination, repository: repository)
    }

    func sync(_ cloud: Cloud) throws {
        while cursor < cloud.events.count {
            let event = cloud.events[cursor]
            try receive(event.0, event.1)
            cursor += 1
        }
        for id in repository.fetchPendingSync(operation: "delete") {
            guard let item = try outbox.cloudDelete(id) else { continue }
            if let remote = cloud.notes[id], item.protectsRemote(remote, rich: false) {
                try receive(id, remote)
                continue
            }
            if cloud.notes[id] != nil { cloud.send(id, nil) }
            try outbox.acknowledgeCloudDelete(id, item)
        }
        for id in repository.fetchPendingSync(operation: "upload") {
            let owner = try envelopes
            guard let local = try note(id) else { continue }
            let batch = try owner.captureUploads([local], trackPending: false)
            let observation = cloud.notes[id].map { AnnotationCloudEnvelopeStore.RemoteObservation.plain($0, changeTag: nil) } ?? .missing
            if try owner.authorizeUpload(batch.items[0].value, remote: observation, destination: destination, account: lifetime) {
                cloud.send(id, local)
                _ = try owner.acknowledge(batch, account: lifetime, destination: destination)
            } else if let remote = cloud.notes[id], try outbox.cloudWins(local: local, remote: remote) {
                try receive(id, remote)
            }
        }
    }
}

final class BothChannelsTests: XCTestCase {
    func testOneWriteTwoIndependentAcknowledgementsAndConcurrentEdit() async throws {
        let device = try SQLiteDevice(), cloud = Cloud(), server = MemoryServer()
        try device.write(makeNote(), at: 100)
        let owner = try device.envelopes
        let batch = try owner.captureUploads([XCTUnwrap(device.note())], trackPending: false)
        try await device.sync(server)
        XCTAssertThrowsError(try owner.validate(batch, account: device.lifetime))
        XCTAssertEqual(device.repository.fetchPendingSync(operation: "upload"), [recordName])
        try device.sync(cloud)
        try await device.sync(server)
        try device.sync(cloud)
        XCTAssertEqual([cloud.events.count, server.pushed], [1, 1])

        try device.write(makeNote(note: "edit"), at: 101)
        server.whilePushing = { try! device.write(makeNote(note: "edit"), at: 101) }
        try await device.sync(server)
        XCTAssertEqual(try device.queue(.upload).count, 1)
    }

    func testDifferentLibrariesConvergeAndTrafficStops() async throws {
        let a = try SQLiteDevice(), b = try SQLiteDevice(second), cloud = Cloud(), server = MemoryServer()
        try a.write(makeNote(note: "one"), at: 100)
        try a.sync(cloud)
        try b.sync(cloud)
        try await b.sync(server)
        XCTAssertEqual(server.pushed, 0)
        XCTAssertEqual(try b.queue(.upload).count, 1)
        try await a.sync(server)
        try await b.sync(server)
        XCTAssertEqual(try b.note()?.bkId, 70)
        try b.sync(cloud)
        XCTAssertEqual(cloud.events.count, 1)
        var edit = try XCTUnwrap(b.note())
        edit.note = "two"
        edit.tags = ["second"]
        try b.write(edit, at: 200)
        try b.sync(cloud)
        try a.sync(cloud)
        XCTAssertEqual(try a.note()?.bkId, 7)
        XCTAssertEqual(try a.note()?.tags, ["second"])
        try await b.sync(server)
        try await a.sync(server)
        var equal = makeNote(note: "stale")
        equal.lastModified = 200
        try b.receive(recordName, equal)
        XCTAssertEqual(try b.note()?.note, "two")
        let traffic = [server.pushed, cloud.events.count]
        for _ in 0 ..< 30 {
            for device in [a, b] { try device.sync(cloud); try await device.sync(server) }
        }
        XCTAssertEqual([server.pushed, cloud.events.count], traffic)
        XCTAssertEqual(try b.note()?.bkId, 70)
        XCTAssertEqual(try a.note()?.bkId, 7)
    }

    func testBothDeletionDirectionsAndLateCopiesAcrossReopen() async throws {
        for fromAccount in [true, false] {
            let device = try SQLiteDevice(), cloud = Cloud(), server = MemoryServer()
            let old = makeNote(note: "old")
            try device.write(old, at: 100)
            try await device.sync(server)
            try device.sync(cloud)
            try device.sync(cloud)
            if fromAccount {
                _ = try await server.push([.init(id: recordName, modified: 100999, content: .deleted)])
                try await device.sync(server)
            } else {
                cloud.send(recordName, nil)
                try device.sync(cloud)
            }
            for _ in 0 ..< 2 {
                try device.reopen()
                try device.receive(recordName, old)
                try device.apply(saves: [old], deletes: [:])
                XCTAssertNil(try device.note())
                XCTAssertEqual(try device.outbox.deleted(recordName), 100999)
                try device.sync(cloud)
                try await device.sync(server)
            }
            XCTAssertNil(cloud.notes[recordName])
            guard case .deleted = server.records[recordName]?.record.content else { return XCTFail("missing delete") }
            var restored = old
            restored.lastModified = 101
            try device.apply(saves: [restored], deletes: [:])
            XCTAssertEqual(try device.note()?.lastModified, 101)
            XCTAssertEqual(device.repository.fetchPendingSync(operation: "upload"), [recordName])
            try device.sync(cloud)
            XCTAssertEqual(cloud.notes[recordName]?.lastModified, 101)
        }
    }

    func testRestoreBeforeDeliveryAndNewerCloudVersionWin() throws {
        let device = try SQLiteDevice(), cloud = Cloud()
        var newer = makeNote(note: "newer")
        newer.lastModified = 200
        try device.write(makeNote(), at: 100)
        try device.apply(saves: [], deletes: [recordName: 150000])
        XCTAssertTrue(device.repository.fetchPendingSync(operation: "upload").isEmpty)
        XCTAssertTrue(try device.queue(.upload).isEmpty)
        try device.apply(saves: [newer], deletes: [:])
        XCTAssertTrue(device.repository.fetchPendingSync(operation: "delete").isEmpty)
        try device.apply(saves: [], deletes: [recordName: 150000])
        XCTAssertEqual(try device.note()?.note, "newer")
        newer.lastModified = 300
        cloud.notes[recordName] = newer
        try device.sync(cloud)
        XCTAssertEqual(try device.note()?.lastModified, 300)
        try device.apply(saves: [], deletes: [recordName: 300999])
        newer.lastModified = 301
        cloud.notes[recordName] = newer
        try device.sync(cloud)
        XCTAssertEqual(try device.note()?.lastModified, 301)
        XCTAssertEqual(cloud.events.count, 0)
    }

    func testOfflineWithThreeKindsOfDevice() async throws {
        let apple = try SQLiteDevice(account: nil), bridge = try SQLiteDevice(), linux = try SQLiteDevice(cloud: false)
        let server = MemoryServer(), cloud = Cloud()
        try apple.write(makeNote(note: "from cloud"), at: 100)
        try apple.sync(cloud)
        try bridge.sync(cloud)
        try bridge.reopen()
        try await bridge.sync(server)
        try await linux.sync(server)
        XCTAssertEqual(try linux.note()?.note, "from cloud")
        try linux.write(makeNote(note: "answer"), at: 201)
        try await linux.sync(server)
        try await bridge.sync(server)
        try bridge.reopen()
        try bridge.sync(cloud)
        try apple.sync(cloud)
        for device in [apple, bridge, linux] { XCTAssertEqual(try device.note()?.note, "answer") }
        XCTAssertTrue(try apple.queue(.upload).isEmpty)
    }

    func testInterruptedMigrationAndPendingCopyDeletion() throws {
        let d = try SQLiteDevice(upgrade: true)
        try d.write(makeNote(), at: 100)
        d.repository.removePendingSync(ckRecordIds: [recordName])
        try d.write(makeNote("queued"), at: 101)
        try d.repository.addPendingSync(ckRecordId: "gone", operation: "delete")
        try d.db.execute(query: "CREATE TRIGGER stop BEFORE UPDATE OF migrated ON note_channels BEGIN SELECT RAISE(ABORT,'stop'); END")
        XCTAssertThrowsError(try d.outbox.configure(account: "same", cloud: true, legacy: ["old"]))
        XCTAssertTrue(try d.queue(.upload).isEmpty)
        try d.db.execute(query: "DROP TRIGGER stop")
        try d.reopen()
        try d.outbox.configure(account: "same", cloud: true, legacy: ["old"])
        XCTAssertEqual(Set(d.repository.fetchPendingSync(operation: "delete")), ["gone", "old"])
        XCTAssertEqual(try d.queue(.delete).count, 1)
        XCTAssertEqual(Array(try d.queue(.upload).keys), ["study.segment.v1.queued"])
        try d.reopen()
        XCTAssertTrue(try d.outbox.needsFetch)
        try d.outbox.fetched()
        try d.receive(recordName, nil)
        XCTAssertNil(try d.note())
        XCTAssertTrue(try d.envelopes.reviews(destination: d.destination).isEmpty)
        try d.acknowledge(d.queue(.upload))
        try d.outbox.configure(account: "same", cloud: true, legacy: ["wrong"])
        XCTAssertFalse(try d.outbox.needsFetch)
        XCTAssertTrue(try d.queue(.upload).isEmpty)
        XCTAssertNil(try d.outbox.deleted("wrong"))
    }

    func testExtensionRollbackTagsMigrationBackfillAndNuke() throws {
        let d = try SQLiteDevice()
        let other = AnnotationRepository(connectionLifetime: { _ in nil })
        _ = try other.setupAnnotationsDatabase(at: d.root)
        let saved = try other.addAnnotation(makeNote())
        let first = try d.queue(.upload)
        XCTAssertEqual(first.count, 1)
        _ = try other.addTags(["tag"], toAnnotationIDs: [saved.id])
        try d.acknowledge(first)
        XCTAssertEqual(try d.queue(.upload).count, 1)
        try d.acknowledge(d.queue(.upload))
        _ = try other.migrateBookIdLocally(from: 7, to: 9)
        XCTAssertEqual(try d.queue(.upload).count, 1)
        try d.acknowledge(d.queue(.upload))
        try d.db.execute(query: "INSERT INTO annotations(bkId,contentId,startIndex,createdAt) VALUES(1,2,3,4)")
        _ = try d.repository.backfillCloudKitFieldsIfNeeded()
        XCTAssertNotNil(try d.queue(.upload)["legacy_1_2_3_4"])
        _ = try d.repository.importAnnotations([makeNote("import")])
        XCTAssertNotNil(try d.queue(.upload)["study.segment.v1.import"])
        XCTAssertThrowsError(try d.db.transaction {
            _ = try d.repository.addAnnotation(makeNote("rollback"))
            throw SQLiteError.notFound
        })
        XCTAssertNil(try d.queue(.upload)["study.segment.v1.rollback"])
        try d.repository.nukeDatabase()
        XCTAssertTrue(try d.queue(.delete).isEmpty)
        XCTAssertTrue(try d.queue(.upload).isEmpty)
        XCTAssertNil(try d.outbox.deleted(recordName))
    }

    func testIndependentSwitchesAndAnotherAccount() async throws {
        let d = try SQLiteDevice(), server = MemoryServer()
        try d.write(makeNote(), at: 100)
        try await d.sync(server)
        try d.outbox.configure(account: nil, cloud: true)
        try d.write(makeNote(note: "offline"), at: 200)
        XCTAssertTrue(try d.queue(.upload).isEmpty)
        XCTAssertEqual(d.repository.fetchPendingSync(operation: "upload"), [recordName])
        try d.outbox.configure(account: "other", cloud: true)
        let before = try d.queue(.upload)
        try d.outbox.configure(account: "other", cloud: false)
        XCTAssertEqual(try d.queue(.upload), before)
        try d.outbox.configure(account: "other", cloud: true)
        let other = MemoryServer()
        d.state = .init()
        try await d.sync(other)
        XCTAssertEqual(other.pushed, 1)
    }

    func testReconnectOnlyResendsMissedDeletesForRecordsTheAccountStillHas() async throws {
        let d = try SQLiteDevice(), server = MemoryServer()
        try d.write(makeNote(), at: 100)
        try await d.sync(server)
        try d.sync(Cloud())
        try d.outbox.configure(account: nil, cloud: true)
        try d.receive(recordName, nil)
        XCTAssertTrue(try d.queue(.delete).isEmpty)
        try d.reopen()
        try d.outbox.configure(account: "another", cloud: true)
        let empty = MemoryServer()
        d.state = .init()
        try await d.sync(empty)
        XCTAssertEqual(empty.pushed, 0)
        try d.outbox.configure(account: "returning", cloud: true)
        d.state = .init()
        try await d.sync(server)
        try await d.sync(server)
        XCTAssertNil(try d.note())
        XCTAssertEqual(server.pushed, 2)
        guard case .deleted = server.records[recordName]?.record.content else { return XCTFail("missed deletion") }
    }

    func testRichHeadSurvivesRepeatedAccountChangesAndCloudACKStillWorks() throws {
        let d = try SQLiteDevice()
        let uuid = UUID(), id = uuid.uuidString
        var rich = makeNote(note: "preview")
        rich.ckRecordId = id
        try d.write(rich, at: 100)
        let ledger = AnnotationExchangeLedger(database: d.db, digest: AnnotationExchangePlatformDigest())
        try ledger.installSchema()
        let source = try ledger.captureSource(annotationUUID: uuid)
        let payload = try TorahAnnotationEnvelopeCodec.encode(.init(namespace: AnnotationLocalEditorPersistence.namespace,
            annotationUUID: uuid, originatingApp: "otzaria", source: source.metadata,
            richBody: .init(format: "org.otzaria.fixture.blocks", formatVersion: 1, bytes: Data([0, 255, 1])),
            textPreview: "preview", editorRevision: "1", title: "title", deletionState: .active))
        _ = try ledger.commitLocal(mutationID: UUID(), payload: payload, expectedSource: source, expectedRevision: 0)
        rich.note = "replacement"
        rich.lastModified = 200
        for _ in 0 ..< 4 {
            try d.apply(saves: [rich], deletes: [:])
            try d.apply(saves: [], deletes: [id: 300000])
        }
        XCTAssertEqual(try d.note(id)?.note, "preview")
        XCTAssertEqual(try ledger.captureSource(annotationUUID: uuid), source)
        let owner = try d.envelopes
        XCTAssertTrue(try owner.reviews(destination: d.destination).isEmpty)
        let batch = try owner.captureUploads([XCTUnwrap(d.note(id))], trackPending: false)
        XCTAssertEqual(batch.items.first?.value.envelope?.payload, payload)
        _ = try owner.acknowledge(batch, account: d.lifetime, destination: d.destination)
        XCTAssertTrue(d.repository.fetchPendingSync(operation: "upload").isEmpty)
    }

    func testCloudDeletionDistinguishesCopiesFromEdits() throws {
        let copy = try SQLiteDevice()
        try copy.apply(saves: [makeNote()], deletes: [:])
        try copy.receive(recordName, nil)
        XCTAssertNil(try copy.note())
        XCTAssertEqual(try copy.queue(.delete)[recordName]?.modified, 100999)
        XCTAssertTrue(try copy.envelopes.reviews(destination: copy.destination).isEmpty)

        for account in [true, false] {
            let device = try SQLiteDevice()
            try device.receive(recordName, makeNote())
            var edited = makeNote(note: "unsent")
            edited.lastModified = 200
            if account { try device.apply(saves: [edited], deletes: [:]) }
            else { try device.write(edited, at: 200) }
            try device.receive(recordName, nil)
            try device.receive(recordName, nil)
            XCTAssertEqual(try device.note()?.note, "unsent")
            XCTAssertEqual(try device.envelopes.reviews(destination: device.destination).count, 1)
            XCTAssertEqual(device.repository.fetchPendingSync(operation: "upload"), [recordName])
        }
    }

    func testLocalDeleteDoesNotReturnFromTheOfflineChannel() async throws {
        let d = try SQLiteDevice(), cloud = Cloud(), server = MemoryServer()
        try d.write(makeNote(), at: 100)
        try await d.sync(server)
        try d.sync(cloud)
        _ = try d.repository.deleteAnnotationRow(id: XCTUnwrap(d.note()?.id))
        try d.sync(cloud)
        try await d.sync(server)
        try d.reopen()
        try d.receive(recordName, makeNote())
        XCTAssertNil(try d.note())
        XCTAssertNil(cloud.notes[recordName])
        guard case .deleted = server.records[recordName]?.record.content else { return XCTFail("missing local deletion") }
    }

    func testTombstoneBoundPreservesActivePendingWork() throws {
        let d = try SQLiteDevice()
        try d.apply(saves: [], deletes: ["pending": 1])
        try d.db.execute(query: """
            WITH RECURSIVE ids(n) AS (VALUES(2) UNION ALL SELECT n+1 FROM ids WHERE n<10002)
            INSERT INTO note_deletions SELECT cast(n AS TEXT),n,0,0 FROM ids
            """)
        XCTAssertEqual(try d.outbox.deleted("pending"), 1)
        XCTAssertNil(try d.outbox.deleted("2"))
        XCTAssertEqual(try d.outbox.deleted("10002"), 10002)
    }
}
