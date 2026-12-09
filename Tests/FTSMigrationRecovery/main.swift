import Foundation
import SQLite3

struct IndexSnapshot: Codable, Equatable {
    let hasIndex: Bool
    let hasFTS: Bool
    let indexRows: [[Int64]]
    let oldTokenRows: [[Int64]]
    let newTokenRows: [[Int64]]
    let version: Int64?
}

struct CaseResult: Codable {
    let name: String
    let status: String
    let assertions: Int
    let failures: [String]
    let observedError: String?
    let errorDomain: String?
    let cancellationObserved: Bool
    let before: IndexSnapshot?
    let after: IndexSnapshot?
    let sourceBytesUnchanged: Bool
    let originalIndexBytesUnchanged: Bool
    let originalManagerRemainsIdle: Bool
    let migrationStillRequired: Bool
    let originalCloseCalls: Int
}

struct Report: Codable {
    let scope: String
    let sqliteVersion: String
    let sqliteSourceID: String
    let cases: [CaseResult]
    let passed: Int
    let failed: Int
    let assertions: Int
    let uniqueUserDataLossClaimed: Bool
    let applicationUIExecuted: Bool
}

enum FixtureError: Error { case failure(String) }

func openFixture(_ path: String, readonly: Bool = false) throws -> OpaquePointer {
    var pointer: OpaquePointer?
    let flags = readonly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
    let rc = sqlite3_open_v2(path, &pointer, flags | SQLITE_OPEN_NOMUTEX, nil)
    guard rc == SQLITE_OK, let pointer else {
        let text = pointer.map { String(cString: sqlite3_errmsg($0)) } ?? "no SQLite handle"
        if let pointer { sqlite3_close(pointer) }
        throw FixtureError.failure("Open fixture failed: \(rc): \(text)")
    }
    return pointer
}

func execute(_ database: OpaquePointer, _ sql: String) throws {
    let rc = sqlite3_exec(database, sql, nil, nil, nil)
    guard rc == SQLITE_OK else {
        throw FixtureError.failure("Fixture SQL failed: \(rc): \(String(cString: sqlite3_errmsg(database)))")
    }
}

func integers(_ database: OpaquePointer, _ sql: String) throws -> [[Int64]] {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK,
          let statement else {
        throw FixtureError.failure("Fixture SELECT preparation failed: \(String(cString: sqlite3_errmsg(database)))")
    }
    defer { sqlite3_finalize(statement) }
    var rows: [[Int64]] = []
    var status = sqlite3_step(statement)
    while status == SQLITE_ROW {
        rows.append((0..<sqlite3_column_count(statement)).map { sqlite3_column_int64(statement, $0) })
        status = sqlite3_step(statement)
    }
    guard status == SQLITE_DONE else {
        throw FixtureError.failure("Fixture SELECT did not finish: \(status)")
    }
    return rows
}

func snapshot(_ path: String) throws -> IndexSnapshot {
    let db = try openFixture(path, readonly: true)
    defer { sqlite3_close(db) }
    let hasIndex = try integers(db, "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='archive_index';").first?.first == 1
    let hasFTS = try integers(db, "SELECT count(*) FROM sqlite_master WHERE type='table' AND name='archive_fts';").first?.first == 1
    let rows = hasIndex ? try integers(db, "SELECT rowid,book_id,page,id,part FROM archive_index ORDER BY rowid;") : []
    let old = hasFTS ? try integers(db, "SELECT rowid FROM archive_fts WHERE archive_fts MATCH 'sentinelold' ORDER BY rowid;") : []
    let new = hasFTS ? try integers(db, "SELECT rowid FROM archive_fts WHERE archive_fts MATCH 'replacementtoken' ORDER BY rowid;") : []
    let version = try integers(db, "SELECT value FROM metadata WHERE key='fts_version';").first?.first
    return IndexSnapshot(hasIndex: hasIndex, hasFTS: hasFTS, indexRows: rows,
                         oldTokenRows: old, newTokenRows: new, version: version)
}

func prepare(_ id: Int, malformedSource: Bool, readonlyIndex: Bool) throws -> (String, String) {
    guard let source = AppConfig.archiveDatabasePath(archiveId: id),
          let index = AppConfig.archiveFtsDatabasePath(archiveId: id) else {
        throw FixtureError.failure("Fixture paths missing")
    }
    guard !FileManager.default.fileExists(atPath: source),
          !FileManager.default.fileExists(atPath: index) else {
        throw FixtureError.failure("A fixture would overwrite an existing file")
    }
    let archive = try openFixture(source)
    do {
        let textColumn = malformedSource ? "retained_payload" : "nass"
        try execute(archive, "CREATE TABLE b1(id INTEGER PRIMARY KEY, \(textColumn) TEXT, page INTEGER, part INTEGER);")
        try execute(archive, "INSERT INTO b1 VALUES(1,'replacementtoken',2,3);")
        guard sqlite3_close(archive) == SQLITE_OK else { throw FixtureError.failure("Fixture archive remained busy") }
    } catch {
        sqlite3_close(archive)
        throw error
    }
    let fts = try openFixture(index)
    do {
        try ArchiveDatabaseTools.createUnifiedFTS(db: fts, ftsSchema: "main")
        try execute(fts, "CREATE TABLE metadata(key TEXT PRIMARY KEY,value INTEGER);")
        try execute(fts, "INSERT INTO metadata VALUES('fts_version',4);")
        try execute(fts, "INSERT INTO archive_index(rowid,book_id,page,id,part) VALUES(4294967297,1,9,1,8);")
        try execute(fts, "INSERT INTO archive_fts(rowid,nass_clean) VALUES(4294967297,'sentinelold');")
        guard sqlite3_get_autocommit(fts) == 1 else { throw FixtureError.failure("Fixture setup left an outer transaction") }
        guard sqlite3_close(fts) == SQLITE_OK else { throw FixtureError.failure("Fixture index remained busy") }
    } catch {
        sqlite3_close(fts)
        throw error
    }
    let root = URL(fileURLWithPath: CommandLine.arguments[1])
    try FileManager.default.copyItem(at: URL(fileURLWithPath: source), to: root.appendingPathComponent("before-\(id)-source.sqlite"))
    try FileManager.default.copyItem(at: URL(fileURLWithPath: index), to: root.appendingPathComponent("before-\(id)-index.sqlite"))
    if readonlyIndex {
        try FileManager.default.setAttributes([.posixPermissions: 0o444], ofItemAtPath: index)
    }
    return (source, index)
}

enum Operation {
    case selectFailure, taskCancellation, publicCancellation, success
}

@MainActor
func runCase(_ name: String, id: Int, readonly: Bool, operation: Operation) async -> CaseResult {
    var checks = 0
    var failures: [String] = []
    func check(_ value: Bool, _ message: String) {
        checks += 1
        if !value { failures.append(message) }
    }
    var before: IndexSnapshot?
    var after: IndexSnapshot?
    var observed: Error?
    var sourceUnchanged = false
    var indexBytesUnchanged = false
    var closeCalls = 0
    let manager = FtsMigrationManager.shared
    do {
        let (source, index) = try prepare(id, malformedSource: operation == .selectFailure, readonlyIndex: readonly)
        before = try snapshot(index)
        let sourceBytes = try Data(contentsOf: URL(fileURLWithPath: source))
        let indexBytes = try Data(contentsOf: URL(fileURLWithPath: index))
        let oldCloseCalls = LibraryDataManager.shared.closeCalls
        LibraryDataManager.shared.cancelAtCloseBoundary = operation == .publicCancellation
        if operation == .taskCancellation {
            // MainActor inheritance guarantees cancel precedes the first await
            // that lets this child start. Production code is not instrumented.
            let operationTask = Task { @MainActor in
                try await manager.migrateArchive(archiveId: id)
            }
            operationTask.cancel()
            do { try await operationTask.value } catch { observed = error }
        } else {
            do { try await manager.migrateArchive(archiveId: id) } catch { observed = error }
        }
        closeCalls = LibraryDataManager.shared.closeCalls - oldCloseCalls
        after = try snapshot(index)
        sourceUnchanged = try Data(contentsOf: URL(fileURLWithPath: source)) == sourceBytes
        indexBytesUnchanged = try Data(contentsOf: URL(fileURLWithPath: index)) == indexBytes
        check(sourceUnchanged, "Original source archive bytes changed")
        check(closeCalls == 1, "Original public caller did not close its connection owner once")
        check(!manager.isMigrating, "Original public caller stayed active after completion")
        check(!FileManager.default.fileExists(atPath: index + ".tmp"), "Original temporary index remained after completion")
        if operation == .success {
            check(observed == nil, "Successful migration surfaced an error")
            check(after?.hasIndex == true && after?.hasFTS == true, "Successful migration has no unified index")
            check(after?.indexRows == [[4294967297, 1, 2, 1, 3]], "Successful migration has wrong derived source mapping")
            check(after?.newTokenRows == [[4294967297]] && after?.oldTokenRows.isEmpty == true, "Successful migration did not replace derived tokens")
            check(after?.version == Int64(AppConfig.currentFtsVersion), "Successful migration did not record the original current version")
        } else {
            check(observed != nil, "Failed/cancelled operation returned normally")
            if operation == .selectFailure {
                check((observed as NSError?)?.domain == "ArchiveDatabaseTools", "The real original SELECT error was not surfaced")
            } else {
                check(observed is CancellationError, "Original cancellation did not surface CancellationError")
            }
            check(after == before, "Rollback did not preserve the prior derived index, tokens and metadata")
            check(manager.doesArchiveNeedAction(id), "Original recovery scan no longer offers required migration")
            if readonly { check(indexBytesUnchanged, "Readonly original index bytes changed during rejected migration") }
        }
    } catch {
        failures.append("Fixture setup/inspection failed: \(error)")
    }
    return CaseResult(name: name, status: failures.isEmpty ? "PASS" : "FAIL", assertions: checks,
                      failures: failures, observedError: observed.map { String(describing: $0) },
                      errorDomain: (observed as NSError?)?.domain, cancellationObserved: observed is CancellationError,
                      before: before, after: after, sourceBytesUnchanged: sourceUnchanged,
                      originalIndexBytesUnchanged: indexBytesUnchanged, originalManagerRemainsIdle: !manager.isMigrating,
                      migrationStillRequired: manager.doesArchiveNeedAction(id), originalCloseCalls: closeCalls)
}

@MainActor
func retryCase() async -> CaseResult {
    var checks = 0
    var failures: [String] = []
    func check(_ value: Bool, _ message: String) { checks += 1; if !value { failures.append(message) } }
    var before: IndexSnapshot?
    var after: IndexSnapshot?
    var observed: Error?
    var sourceUnchanged = false
    var closeCalls = 0
    let manager = FtsMigrationManager.shared
    do {
        let (source, index) = try prepare(9, malformedSource: true, readonlyIndex: false)
        before = try snapshot(index)
        let sourceBefore = try Data(contentsOf: URL(fileURLWithPath: source))
        let oldCloseCalls = LibraryDataManager.shared.closeCalls
        do { try await manager.migrateArchive(archiveId: 9) } catch { observed = error }
        check((observed as NSError?)?.domain == "ArchiveDatabaseTools", "Initial original SELECT failure not observed")
        check(try Data(contentsOf: URL(fileURLWithPath: source)) == sourceBefore, "Initial failed migration changed source archive")
        check(manager.doesArchiveNeedAction(9), "Original recovery scan does not offer retry")
        // This is an explicit fixture repair of the malformed source, not a
        // claim that the app itself repairs corrupt source archives.
        let archive = try openFixture(source)
        try execute(archive, "ALTER TABLE b1 ADD COLUMN nass TEXT;")
        try execute(archive, "UPDATE b1 SET nass=retained_payload;")
        guard sqlite3_close(archive) == SQLITE_OK else { throw FixtureError.failure("Repair fixture remained busy") }
        let repairedSource = try Data(contentsOf: URL(fileURLWithPath: source))
        try await manager.migrateArchive(archiveId: 9)
        after = try snapshot(index)
        sourceUnchanged = try Data(contentsOf: URL(fileURLWithPath: source)) == repairedSource
        closeCalls = LibraryDataManager.shared.closeCalls - oldCloseCalls
        check(sourceUnchanged, "Retry changed the explicitly repaired source bytes")
        check(after?.newTokenRows == [[4294967297]], "Retry did not rebuild the real derived token index")
        check(after?.indexRows == [[4294967297, 1, 2, 1, 3]], "Retry did not recover the original source mapping")
        check(after?.version == Int64(AppConfig.currentFtsVersion), "Retry did not record original current version")
        check(closeCalls == 2 && !manager.isMigrating, "Original retry caller did not complete both owner closures")
    } catch { failures.append("Retry fixture failed: \(error)") }
    return CaseResult(name: "explicit_source_fixture_repair_then_original_retry", status: failures.isEmpty ? "PASS" : "FAIL",
                      assertions: checks, failures: failures, observedError: observed.map { String(describing: $0) },
                      errorDomain: (observed as NSError?)?.domain, cancellationObserved: false, before: before, after: after,
                      sourceBytesUnchanged: sourceUnchanged, originalIndexBytesUnchanged: false,
                      originalManagerRemainsIdle: !manager.isMigrating, migrationStillRequired: manager.doesArchiveNeedAction(9),
                      originalCloseCalls: closeCalls)
}

@main
struct Main {
    @MainActor static func main() async throws {
        var cases: [CaseResult] = []
        let operations: [(String, Operation)] = [("select_failure", .selectFailure), ("task_cancellation", .taskCancellation),
                                                ("public_cancel_action", .publicCancellation), ("successful_rebuild", .success)]
        for (position, pair) in operations.enumerated() {
            cases.append(await runCase(pair.0 + "_writable", id: position * 2 + 1, readonly: false, operation: pair.1))
            cases.append(await runCase(pair.0 + "_readonly", id: position * 2 + 2, readonly: true, operation: pair.1))
        }
        cases.append(await retryCase())
        cases.append(await readonlyPublicationMetadataCase())
        cases.append(await deniedDirectoryPublicationCase())
        let report = Report(scope: "WHOLE_ORIGINAL_MANAGER_AND_SQLITE_WITH_OWNED_FOLDER_CONNECTION_OWNER_AND_PROGRESS_STRING_BOUNDARIES",
                            sqliteVersion: String(cString: sqlite3_libversion()), sqliteSourceID: String(cString: sqlite3_sourceid()),
                            cases: cases, passed: cases.filter { $0.status == "PASS" }.count,
                            failed: cases.filter { $0.status != "PASS" }.count, assertions: cases.reduce(0) { $0 + $1.assertions },
                            uniqueUserDataLossClaimed: false, applicationUIExecuted: false)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(report)
        try data.write(to: URL(fileURLWithPath: CommandLine.arguments[2]), options: .atomic)
        print(String(decoding: data, as: UTF8.self))
        if report.failed > 0 { exit(1) }
    }
}
