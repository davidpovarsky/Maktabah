import Foundation
import OtzariaActionCore

private struct Failure: Error, CustomStringConvertible { let description: String }
private func require(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
    guard try value() else { throw Failure(description: message) }
}

@main
struct NativeNoteCommitAcceptance {
    static let requestID = UUID(uuidString: "11111111-2222-3333-4444-555555555555")!
    static let sourceDigest = String(repeating: "a", count: 64)
    static let text = "הערה מקורית\nملاحظة أصلية\n👩🏽‍💻 e\u{301}"
    static let locator = TextLocator(backend: .sefariaEmbedded, workKey: "Genesis",
        position: .canonicalRef("Genesis 1:3"))
    static let reference = ActionTextRef(backend: .sefariaEmbedded, workKey: "Genesis", position: .canonicalRef("Genesis 1:3"))

    static func main() throws {
        if CommandLine.arguments.count == 3, CommandLine.arguments[1] == "cold-replay" {
            try coldReplay(URL(fileURLWithPath: CommandLine.arguments[2])); return
        }
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("system-note-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { AnnotationRepository.shared.disconnect(); try? FileManager.default.removeItem(at: root) }
        try originalSave(root.appendingPathComponent("original"))
        try originalCommit(root.appendingPathComponent("commit"))
        try replayAndConflict(root.appendingPathComponent("replay"))
        try guardsRollback(root.appendingPathComponent("guards"))
        try sqliteFailureRollback(root.appendingPathComponent("sqlite"))
        try readbackRollback(root.appendingPathComponent("readback"))
        try retiredConnection(root.appendingPathComponent("retired"))
        try coldProcess(root.appendingPathComponent("cold"))
        print("PASS 11 original note commit groups; actual SQLite/repository/identity/pending queue and cold process")
    }

    static func open(_ directory: URL) throws -> (AnnotationRepository, AnnotationLocalEditorConnection) {
        let repository = AnnotationRepository.shared
        repository.disconnect()
        _ = try repository.setupAnnotationsDatabase(at: directory)
        return (repository, try repository.captureLocalEditorConnection())
    }
    static func annotation(_ id: UUID = requestID) -> Annotation {
        let scope = LibraryStudyAnnotationScope(digest: sourceDigest, uuid: id)!
        return Annotation(id: nil, bkId: -10, contentId: -20, range: NSRange(location: 2, length: 4),
            rangeDiacritics: NSRange(location: 2, length: 5), colorHex: "#FFFF00", type: .highlight, note: text,
            createdAt: 1_700_000_000, context: "אור", page: 3, part: 1, tags: [" תורה ", "תורה", "شرح"],
            ckRecordId: scope.recordID, backendLocator: locator)
    }
    static func request(_ value: Annotation, id: UUID = requestID) -> ActionUserDataMutationRequest {
        .init(requestID: id, locator: reference, note: value.note!)
    }
    static func save(_ value: Annotation, id: UUID = requestID, repository: AnnotationRepository,
                     connection: AnnotationLocalEditorConnection, authorizing: () throws -> Void = {}) throws
        -> MaktabahOriginalNoteCommit.Result {
        let digest = try MaktabahOriginalNoteCommit.digest(request: request(value, id: id), annotation: value)
        return try MaktabahOriginalNoteCommit.save(value, requestID: id, payloadDigest: digest,
            repository: repository, connection: connection, authorizing: authorizing)
    }
    static func count(_ database: SQLiteDatabase, _ table: String) throws -> Int64 {
        let exists = try database.fetch(query: "SELECT count(*) FROM main.sqlite_master WHERE type='table' AND name=?;",
            parameters: [table]) { $0.int64(at: 0) }.first ?? 0
        guard exists == 1 else { return 0 }
        return try database.fetch(query: "SELECT count(*) FROM main.\(table);") { $0.int64(at: 0) }.first ?? 0
    }
    static func counts(_ database: SQLiteDatabase) throws -> [Int64] {
        try ["annotations", "tags", "annotation_tags", "sync_pending",
             "otzaria_annotation_exchange_legacy_identities", "system_note_requests_v1"].map { try count(database, $0) }
    }
    static func originalSave(_ directory: URL) throws {
        let (repository, connection) = try open(directory)
        var value = annotation(); value.ckRecordId = nil
        let saved = try repository.addAnnotation(value)
        let loaded = try repository.getAnnotations(bkId: value.bkId, contentId: value.contentId)
        try require(loaded.count == 1 && loaded[0].id == saved.id, "original default insertion remains")
        try require(loaded[0].note?.utf8.elementsEqual(text.utf8) == true, "original note UTF8 unchanged")
        try require(Set(loaded[0].tags) == Set(["תורה", "شرح"]), "original tag normalization retained")
        try require(connection.syncPending.fetchPendingSync(operation: "upload") == [saved.saved.ckRecordId!],
            "original pending queue populated")
        print("PASS original default save uses captured original owner")
    }
    static func originalCommit(_ directory: URL) throws {
        let (repository, connection) = try open(directory)
        let result = try save(annotation(), repository: repository, connection: connection)
        try require(!result.replayed && result.recordID == annotation().ckRecordId, "new original receipt")
        try require(try counts(connection.database) == [1, 2, 2, 1, 1, 1], "one atomic original row/tags/queue/identity/receipt")
        let value = try repository.getAnnotations(bkId: -10, contentId: -20).first!
        try require(value.backendLocator == locator && value.rangeDiacritics == annotation().rangeDiacritics,
            "source locator and original UTF16 coordinates persisted")
        try require(try AnnotationExchangeIdentity.resolve(database: connection.database, annotationID: value.id!,
            originalRecordID: value.ckRecordId) == requestID, "original study scope identity resolves")
        print("PASS atomic original note + source identity + queue + tags")
    }
    static func replayAndConflict(_ directory: URL) throws {
        let (repository, connection) = try open(directory)
        let value = annotation()
        _ = try save(value, repository: repository, connection: connection)
        let before = try counts(connection.database)
        let clock = try connection.database.fetch(query: "SELECT lastModified FROM annotations;") { $0.int64(at: 0) }
        let replay = try save(value, repository: repository, connection: connection)
        try require(replay.replayed && (try counts(connection.database)) == before, "replay cannot duplicate effects")
        try require(try connection.database.fetch(query: "SELECT lastModified FROM annotations;") { $0.int64(at: 0) } == clock,
            "replay preserves original timestamp")
        try connection.database.execute(query: "UPDATE annotations SET note = ?, lastModified = ?;", parameters: ["later user note", 1_800_000_000])
        _ = try save(value, repository: repository, connection: connection)
        try require(try connection.database.fetch(query: "SELECT note FROM annotations;") { $0.string(at: 0) } == ["later user note"],
            "replay preserves later user edit")
        var changed = value; changed.note = "different request payload"
        do { _ = try save(changed, repository: repository, connection: connection); throw Failure(description: "conflict accepted") }
        catch MaktabahUserDataWriteError.conflictingRequest {}
        try require(try counts(connection.database) == before, "conflict leaves all original rows unchanged")
        try connection.database.execute(query: "DELETE FROM annotations;")
        let deletedReplay = try save(value, repository: repository, connection: connection)
        try require(deletedReplay.replayed && (try count(connection.database, "annotations")) == 0,
            "replay cannot resurrect a user-deleted note")
        print("PASS replay, later edit/deletion preservation, request conflict")
    }
    static func guardsRollback(_ directory: URL) throws {
        let (repository, connection) = try open(directory)
        let before = try counts(connection.database)
        do {
            _ = try save(annotation(), repository: repository, connection: connection) { throw MaktabahUserDataWriteError.changedSource }
            throw Failure(description: "first source guard accepted")
        } catch MaktabahUserDataWriteError.changedSource {}
        try require(try counts(connection.database) == before, "initial guard has no effects")
        var calls = 0
        do {
            _ = try save(annotation(), repository: repository, connection: connection) {
                calls += 1
                if calls == 2 { throw CancellationError() }
            }
            throw Failure(description: "final cancellation guard accepted")
        } catch is CancellationError {}
        try require(calls == 2 && (try counts(connection.database)) == before,
            "final guard rolls back note, tags, identity, queue and receipt together")
        print("PASS first/final synchronous authorization boundaries")
    }
    static func sqliteFailureRollback(_ directory: URL) throws {
        let (repository, connection) = try open(directory)
        _ = try save(annotation(), repository: repository, connection: connection)
        let before = try counts(connection.database)
        try connection.database.execute(query: """
            CREATE TRIGGER fail_system_receipt BEFORE INSERT ON system_note_requests_v1
            BEGIN SELECT RAISE(ABORT, 'owned acceptance failure'); END;
            """)
        let id = UUID(); var value = annotation(id); value.tags = ["new tag"]
        do {
            _ = try save(value, id: id, repository: repository, connection: connection)
            throw Failure(description: "injected SQLite failure accepted")
        } catch is SQLiteError {}
        try require(try counts(connection.database) == before, "SQLite abort rolls back every original side effect")
        print("PASS original SQLite failure rollback")
    }
    static func readbackRollback(_ directory: URL) throws {
        let (repository, connection) = try open(directory)
        let before = try counts(connection.database)
        try connection.database.execute(query: """
            CREATE TRIGGER change_note_after_insert AFTER INSERT ON annotations
            BEGIN UPDATE annotations SET note = 'unexpected' WHERE id = NEW.id; END;
            """)
        do {
            _ = try save(annotation(), repository: repository, connection: connection)
            throw Failure(description: "changed note returned a successful receipt")
        } catch MaktabahUserDataWriteError.changedSource {}
        try require(try counts(connection.database) == before, "mismatched readback rolls back every original side effect")
        try connection.database.execute(query: "DROP TRIGGER change_note_after_insert;")
        let retry = try save(annotation(), repository: repository, connection: connection)
        try require(!retry.replayed, "rolled-back request must be retryable")
        let loaded = try repository.getAnnotations(bkId: -10, contentId: -20)
        try require(loaded.count == 1 && loaded[0].note?.utf8.elementsEqual(text.utf8) == true,
                    "retry commits original text exactly once")
        print("PASS transactional readback failure and retry")
    }
    static func retiredConnection(_ directory: URL) throws {
        let (repository, connection) = try open(directory)
        repository.disconnect()
        do {
            _ = try save(annotation(), repository: repository, connection: connection)
            throw Failure(description: "retired connection accepted")
        } catch AnnotationLocalEditorError.retired {}
        try require(try count(connection.database, "annotations") == 0, "retired original owner never writes")
        print("PASS original connection retirement")
    }
    static func coldProcess(_ directory: URL) throws {
        let (repository, connection) = try open(directory)
        _ = try save(annotation(), repository: repository, connection: connection)
        repository.disconnect()
        let process = Process(); process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        process.arguments = ["cold-replay", directory.path]
        try process.run(); process.waitUntilExit()
        try require(process.terminationStatus == 0, "actual cold process replay")
        print("PASS actual separate-process original note replay")
    }
    static func coldReplay(_ directory: URL) throws {
        let (repository, connection) = try open(directory)
        let replay = try save(annotation(), repository: repository, connection: connection)
        try require(replay.replayed && (try counts(connection.database)) == [1, 2, 2, 1, 1, 1], "cold replay uses original durable receipt")
        try require(try repository.getAnnotations(bkId: -10, contentId: -20).first?.note?.utf8.elementsEqual(text.utf8) == true,
            "cold original row retains all note bytes")
        print("PASS child process \(ProcessInfo.processInfo.processIdentifier)")
    }
}
