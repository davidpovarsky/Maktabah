import Foundation
import SQLite3

/// Compiles the entire production storage file. SQLite and filesystem I/O are
/// real; index payloads are structural fixtures, not running search engines.
@MainActor
@main enum ManifestControls {
    private struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ message: String) { description = message }
    }

    private struct Gate {
        let name: String
        let payload: URL
        let manifest: URL
        let profileAware: Bool
        let sizeKey: String?
        let byteCount: Int64?
        let validate: (URL, String) -> Bool
    }

    private static let fm = FileManager.default

    private static func require(_ condition: @autoclosure () throws -> Bool, _ message: String) throws {
        if try !condition() { throw Failure(message) }
    }

    private static func emit(_ object: [String: Any]) {
        let data = try! JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
        print(String(decoding: data, as: UTF8.self))
    }

    private static func makeDatabase(_ path: URL) throws {
        try fm.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
        var db: OpaquePointer?
        guard sqlite3_open_v2(path.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK,
              let db else { throw Failure("Could not create isolated SQLite database") }
        defer { sqlite3_close(db) }
        let sql = """
        CREATE TABLE book(id INTEGER PRIMARY KEY, title TEXT);
        CREATE TABLE line(id INTEGER PRIMARY KEY, text TEXT);
        CREATE TABLE category(id INTEGER PRIMARY KEY);
        INSERT INTO book VALUES(1, 'Original library fixture');
        INSERT INTO line VALUES(1, 'Preserved source text');
        """
        try require(sqlite3_exec(db, sql, nil, nil, nil) == SQLITE_OK, "Could not populate SQLite fixture")
    }

    private static func writeObject(_ object: [String: Any], to path: URL) throws {
        try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys]).write(to: path)
    }

    private static func removeManifest(_ path: URL) throws {
        if let attributes = try? fm.attributesOfItem(atPath: path.path) {
            if attributes[.type] as? FileAttributeType == .typeRegular {
                try fm.setAttributes([.posixPermissions: 0o600], ofItemAtPath: path.path)
            }
            try fm.removeItem(at: path)
        }
    }

    private static func migrationRecovery(at root: URL) throws {
        let legacyRoot = root.appendingPathComponent("legacy", isDirectory: true)
        let sharedRoot = root.appendingPathComponent("shared", isDirectory: true)
        try fm.createDirectory(at: sharedRoot, withIntermediateDirectories: true)
        ITorahSharedContainer.sharedRootOverride = sharedRoot
        defer { ITorahSharedContainer.sharedRootOverride = nil }

        let incomingDatabase = OtzariaProfileStorage.applicationSupportRoot(
            base: legacyRoot, component: .database, profileID: "production").appendingPathComponent("seforim.db")
        let currentDatabase = OtzariaProfileStorage.applicationSupportRoot(
            base: sharedRoot, component: .database, profileID: "production").appendingPathComponent("seforim.db")
        try makeDatabase(incomingDatabase)
        try makeDatabase(currentDatabase)
        var db: OpaquePointer?
        try require(sqlite3_open_v2(incomingDatabase.path, &db, SQLITE_OPEN_READWRITE, nil) == SQLITE_OK,
                    "Could not reopen owned incoming database")
        if let db {
            let status = sqlite3_exec(db, "UPDATE book SET title = 'Recovered original legacy source';", nil, nil, nil)
            sqlite3_close(db)
            try require(status == SQLITE_OK, "Could not distinguish incoming SQLite source")
        } else { throw Failure("Missing owned incoming SQLite handle") }
        let incomingBytes = try Data(contentsOf: incomingDatabase)
        try require(incomingBytes != Data(contentsOf: currentDatabase), "Migration needs different source and destination")
        let incomingManifest = incomingDatabase.deletingLastPathComponent().appendingPathComponent("seforim-installation.json")
        let currentManifest = currentDatabase.deletingLastPathComponent().appendingPathComponent("seforim-installation.json")
        try writeObject(["profileID": "production", "databaseFileSize": incomingBytes.count], to: incomingManifest)
        let incomingIdentity = try Data(contentsOf: incomingManifest)
        try Data("{broken destination identity".utf8).write(to: currentManifest)

        let incomingZayit = OtzariaProfileStorage.applicationSupportRoot(
            base: legacyRoot, component: .zayitSearch, profileID: "production")
            .appendingPathComponent("zayit-search-index", isDirectory: true)
        let currentZayit = OtzariaProfileStorage.applicationSupportRoot(
            base: sharedRoot, component: .zayitSearch, profileID: "production")
            .appendingPathComponent("zayit-search-index", isDirectory: true)
        for directory in [incomingZayit, currentZayit] {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            try writeObject(["segments": [], "schema": []], to: directory.appendingPathComponent("meta.json"))
            try writeObject(["schema_version": 2], to: directory.appendingPathComponent("zayit-index-metadata.json"))
        }
        let incomingSegment = Data("Original incoming structural Zayit payload".utf8)
        try incomingSegment.write(to: incomingZayit.appendingPathComponent("fixture.store"))
        try Data("Previous Zayit payload".utf8).write(to: currentZayit.appendingPathComponent("fixture.store"))
        let incomingZayitManifest = incomingZayit.deletingLastPathComponent().appendingPathComponent("zayit-installation.json")
        let currentZayitManifest = currentZayit.deletingLastPathComponent().appendingPathComponent("zayit-installation.json")
        try writeObject(["profileID": "production"], to: incomingZayitManifest)
        let incomingZayitIdentity = try Data(contentsOf: incomingZayitManifest)
        try Data("{broken Zayit destination identity".utf8).write(to: currentZayitManifest)

        ITorahSharedContainer.migrateLegacyDataIfNeeded(profileID: "production", customLegacyRoots: [legacyRoot])
        let recoveredDatabase = try Data(contentsOf: currentDatabase) == incomingBytes
        let recoveredDatabaseIdentity = try Data(contentsOf: currentManifest) == incomingIdentity
        let recoveredZayit = try Data(contentsOf: currentZayit.appendingPathComponent("fixture.store")) == incomingSegment
        let recoveredZayitIdentity = try Data(contentsOf: currentZayitManifest) == incomingZayitIdentity
        emit(["sequence": "legacy_migration", "database_recovered": recoveredDatabase,
              "database_identity_recovered": recoveredDatabaseIdentity,
              "zayit_payload_recovered": recoveredZayit, "zayit_identity_recovered": recoveredZayitIdentity])
        try require(recoveredDatabase && recoveredDatabaseIdentity && recoveredZayit && recoveredZayitIdentity,
                    "Valid incoming data and identity were not recovered together")
        try require(Data(contentsOf: incomingDatabase) == incomingBytes, "Legacy database was modified")
        try require(Data(contentsOf: incomingManifest) == incomingIdentity, "Legacy database identity was modified")
        try require(Data(contentsOf: incomingZayit.appendingPathComponent("fixture.store")) == incomingSegment,
                    "Legacy Zayit payload was modified")
        try require(Data(contentsOf: incomingZayitManifest) == incomingZayitIdentity, "Legacy Zayit identity was modified")
    }

    static func main() {
        do { try run() }
        catch {
            emit(["status": "FIXTURE_ERROR", "error": String(describing: error),
                  "ui_acceptance": false, "production_corpus_acceptance": false])
            exit(2)
        }
    }

    private static func run() throws {
        let root = fm.temporaryDirectory.appendingPathComponent("OtzariaManifestControls-\(UUID())", isDirectory: true)
        try fm.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: root) }
        let database = root.appendingPathComponent("database/seforim.db")
        let lexical = root.appendingPathComponent("lexical/lexical.db")
        try makeDatabase(database)
        try makeDatabase(lexical)
        let originalDatabase = try Data(contentsOf: database)
        let originalLexical = try Data(contentsOf: lexical)
        let userData = root.appendingPathComponent("user-notes-bookmarks-history")
        let originalUserData = Data("Preserved unrelated user data".utf8)
        try originalUserData.write(to: userData)

        let otzaria = root.appendingPathComponent("otzaria-index", isDirectory: true)
        try fm.createDirectory(at: otzaria, withIntermediateDirectories: false)
        try writeObject(["segments": [], "schema": []], to: otzaria.appendingPathComponent("meta.json"))
        try Data("Structural segment fixture".utf8).write(to: otzaria.appendingPathComponent("fixture.store"))
        let zayit = root.appendingPathComponent("zayit-index/active", isDirectory: true)
        try fm.createDirectory(at: zayit, withIntermediateDirectories: true)
        try writeObject(["segments": [], "schema": []], to: zayit.appendingPathComponent("meta.json"))
        try writeObject(["schema_version": 2], to: zayit.appendingPathComponent("zayit-index-metadata.json"))

        let databaseManifest = database.deletingLastPathComponent().appendingPathComponent("seforim-installation.json")
        let gates: [Gate] = [
            Gate(name: "database_integrity", payload: database, manifest: databaseManifest,
                 profileAware: true, sizeKey: "databaseFileSize", byteCount: Int64(originalDatabase.count),
                 validate: ITorahSharedContainer.isDatabaseValid),
            Gate(name: "database_startup", payload: database, manifest: databaseManifest,
                 profileAware: true, sizeKey: "databaseFileSize", byteCount: Int64(originalDatabase.count),
                 validate: ITorahSharedContainer.validateTrustedInstalledDatabaseForStartup),
            Gate(name: "otzaria_index", payload: otzaria,
                 manifest: otzaria.appendingPathComponent("otzaria_prebuilt_installation.json"),
                 profileAware: true, sizeKey: nil, byteCount: nil,
                 validate: ITorahSharedContainer.isOtzariaSearchValid),
            Gate(name: "zayit_index", payload: zayit,
                 manifest: zayit.deletingLastPathComponent().appendingPathComponent("zayit-installation.json"),
                 profileAware: true, sizeKey: nil, byteCount: nil,
                 validate: ITorahSharedContainer.isZayitSearchValid),
            Gate(name: "lexical_database", payload: lexical, manifest: lexical.appendingPathExtension("release.json"),
                 profileAware: false, sizeKey: "size", byteCount: Int64(originalLexical.count),
                 validate: { url, _ in ITorahSharedContainer.isLexicalDatabaseValid(at: url) }),
        ]
        var passed = 0
        var failed = 0
        func check(_ name: String, _ body: () throws -> Void) {
            do {
                try body()
                passed += 1
                emit(["case": name, "status": "PASS"])
            } catch {
                failed += 1
                emit(["case": name, "status": "FAIL", "error": String(describing: error)])
            }
        }
        for gate in gates {
            let prefix = gate.name + "/"
            func test(_ name: String, expected: Bool, profile: String = "production",
                      prepare: () throws -> Void) {
                check(prefix + name) {
                    try removeManifest(gate.manifest)
                    defer { try? removeManifest(gate.manifest) }
                    try prepare()
                    let actual = gate.validate(gate.payload, profile)
                    try require(actual == expected, "Expected \(expected), got \(actual)")
                }
            }
            test("absent_legacy_manifest", expected: true) {}
            test("legacy_optional_fields_absent", expected: true) {
                try writeObject([:], to: gate.manifest)
            }
            test("valid_current_metadata", expected: true) {
                var object: [String: Any] = ["profileID": "production"]
                if let key = gate.sizeKey, let count = gate.byteCount { object[key] = count }
                try writeObject(object, to: gate.manifest)
            }
            test("malformed_json_rejected", expected: false) {
                try Data("{\"profileID\":".utf8).write(to: gate.manifest)
            }
            test("json_array_rejected", expected: false) {
                try Data("[]".utf8).write(to: gate.manifest)
            }
            test("json_null_rejected", expected: false) {
                try Data("null".utf8).write(to: gate.manifest)
            }
            test("empty_file_rejected", expected: false) {
                try Data().write(to: gate.manifest)
            }
            test("directory_rejected", expected: false) {
                try fm.createDirectory(at: gate.manifest, withIntermediateDirectories: false)
            }
            test("unreadable_file_rejected", expected: false) {
                try Data("{}".utf8).write(to: gate.manifest)
                try fm.setAttributes([.posixPermissions: 0o000], ofItemAtPath: gate.manifest.path)
                try require((try? Data(contentsOf: gate.manifest)) == nil,
                            "Permission fixture is readable; run as the ordinary non-root build user")
            }
            test("dangling_link_rejected", expected: false) {
                try fm.createSymbolicLink(at: gate.manifest,
                                         withDestinationURL: root.appendingPathComponent("missing-\(UUID())"))
            }
            if gate.profileAware {
                test("wrong_profile_rejected", expected: false) {
                    try writeObject(["profileID": "miniTest10"], to: gate.manifest)
                }
                test("matching_mini_profile", expected: true, profile: "miniTest10") {
                    try writeObject(["profileID": "miniTest10"], to: gate.manifest)
                }
                test("legacy_effective_profile", expected: true, profile: "miniTest10") {
                    try writeObject(["effectiveProfileID": "miniTest10"], to: gate.manifest)
                }
                test("wrong_profile_type_rejected", expected: false) {
                    try writeObject(["profileID": 42], to: gate.manifest)
                }
                test("legacy_null_profile", expected: true) {
                    try writeObject(["profileID": NSNull()], to: gate.manifest)
                }
            }
            if let key = gate.sizeKey, let count = gate.byteCount {
                test("wrong_size_rejected", expected: false) {
                    try writeObject([key: count + 1], to: gate.manifest)
                }
                test("string_size_rejected", expected: false) {
                    try writeObject([key: String(count)], to: gate.manifest)
                }
                test("boolean_size_rejected", expected: false) {
                    try writeObject([key: true], to: gate.manifest)
                }
                test("fractional_size_rejected", expected: false) {
                    try writeObject([key: Double(count) + 0.5], to: gate.manifest)
                }
            }
        }
        check("legacy_migration_recovers_valid_incoming_identity") {
            try migrationRecovery(at: root.appendingPathComponent("migration", isDirectory: true))
        }
        check("validation_preserves_database_lexical_and_user_bytes") {
            try require(Data(contentsOf: database) == originalDatabase, "Database bytes changed")
            try require(Data(contentsOf: lexical) == originalLexical, "Lexical bytes changed")
            try require(Data(contentsOf: userData) == originalUserData, "User data changed")
            for url in [database, lexical] {
                for suffix in ["-wal", "-shm", "-journal"] {
                    try require(!fm.fileExists(atPath: url.path + suffix), "Read validation wrote a SQLite sidecar")
                }
            }
        }
        emit(["scope": "complete-production-storage-source-real-filesystem-SQLite",
              "passed": passed, "failed": failed, "skipped": 0,
              "sqlite_version": String(cString: sqlite3_libversion()),
              "index_engine_acceptance": false, "ui_acceptance": false,
              "production_corpus_acceptance": false])
        exit(failed == 0 ? 0 : 1)
    }
}
