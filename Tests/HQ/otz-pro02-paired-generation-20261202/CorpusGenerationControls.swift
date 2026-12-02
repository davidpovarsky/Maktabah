import Foundation
import SQLite3
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// New grouped-publication controls over the original production journal and
/// original small SQLite fixture helper. The index is a fixture directory,
/// never a real Tantivy index. Two controls use actual separate OS processes;
/// none represents signed-device, full-corpus, native-engine or power-loss proof.
@main
@MainActor
enum CorpusGenerationControls {
    typealias Fixture = MigrationPublicationControls
    static let fm = FileManager.default
    static let oldDatabaseMetadata = Data("{\"profileID\":\"production\",\"old\":\"database\"}".utf8)
    static let oldIndexMetadata = Data("{\"profileID\":\"production\",\"old\":\"index\"}".utf8)
    static let sourceDigest = String(repeating: "a", count: 64)
    static let archiveDigest = String(repeating: "b", count: 64)
    static let databaseDigest = String(repeating: "c", count: 64)
    static let newDatabaseMetadata = Data("""
        {"profileID":"production","profileVersion":1,"new":"database",
         "digest":"sha256:\(sourceDigest)","multipart":{"digest":"sha256:\(archiveDigest)"}}
        """.utf8)
    static let newIndexMetadata = Data("""
        {"profileID":"production","profileVersion":1,"new":"index",
         "requiredDatabase":{"compressedAssetSHA256":"\(sourceDigest)","canonicalSHA256":"\(databaseDigest)"}}
        """.utf8)

    @MainActor
    struct State {
        let root: URL
        var shared: URL { root.appendingPathComponent("shared", isDirectory: true) }
        var database: Fixture.Asset { Fixture.asset(.database, at: shared) }
        var index: Fixture.Asset { Fixture.asset(.zayit, at: shared) }
        var preparedDatabase: URL {
            database.payload.appendingPathExtension("installing-412-AF4BAE98-6A48-4D2B-A3ED-BC719524D848")
        }
        var preparedIndex: URL {
            index.payload.appendingPathExtension("installing-412-BE4BAE98-6A48-4D2B-A3ED-BC719524D848")
        }
        var marker: URL { shared.appendingPathComponent("Otzaria/corpus-generation-pending.json") }
        var candidate: ITorahSharedContainer.CorpusGenerationCandidate {
            .init(profileID: Fixture.profile, profileVersion: 1,
                  database: preparedDatabase, databaseManifest: newDatabaseMetadata,
                  index: preparedIndex, indexManifest: newIndexMetadata,
                  sourceAssetSHA256: sourceDigest, archiveSHA256: archiveDigest,
                  databaseSHA256: databaseDigest)
        }
    }

    static func prepare(_ root: URL, withPreviousIndex: Bool = true) throws -> State {
        try Fixture.require(!fm.fileExists(atPath: root.path), "Refuse an existing fixture root")
        let state = State(root: root)
        try Fixture.makePayload(.database, at: state.database.payload, incoming: false)
        try oldDatabaseMetadata.write(to: state.database.metadata)
        if withPreviousIndex {
            try Fixture.makePayload(.zayit, at: state.index.payload, incoming: false)
            try oldIndexMetadata.write(to: state.index.metadata)
        }
        try Fixture.makePayload(.database, at: state.preparedDatabase, incoming: true)
        try Fixture.makePayload(.zayit, at: state.preparedIndex, incoming: true)
        return state
    }

    static func withRoot<T>(_ state: State, _ body: () throws -> T) rethrows -> T {
        ITorahSharedContainer.sharedRootOverride = state.shared
        defer { ITorahSharedContainer.sharedRootOverride = nil }
        return try body()
    }

    static func lineText(_ url: URL) throws -> String {
        var database: OpaquePointer?
        try Fixture.require(sqlite3_open_v2(url.path, &database, SQLITE_OPEN_READONLY, nil) == SQLITE_OK,
                            "Fixture read-only SQLite open failed")
        guard let database else { throw Fixture.Failure(message: "Missing fixture database") }
        defer { sqlite3_close(database) }
        var statement: OpaquePointer?
        try Fixture.require(sqlite3_prepare_v2(database, "SELECT text FROM line WHERE id=1", -1,
                                              &statement, nil) == SQLITE_OK, "Fixture SELECT failed")
        guard let statement else { throw Fixture.Failure(message: "Missing fixture statement") }
        defer { sqlite3_finalize(statement) }
        try Fixture.require(sqlite3_step(statement) == SQLITE_ROW, "Fixture row missing")
        guard let bytes = sqlite3_column_text(statement, 0) else { throw Fixture.Failure(message: "Fixture text missing") }
        return String(cString: bytes)
    }

    static func validateIncoming(_ database: URL, _ metadata: Data, _ index: URL, _ manifest: Data) throws {
        try Fixture.require(metadata == newDatabaseMetadata && manifest == newIndexMetadata,
                            "Incoming original sidecar bytes changed")
        try Fixture.require(lineText(database) == "Incoming original legacy source"
            && Data(contentsOf: index.appendingPathComponent("fixture.store"))
                == Data("Incoming original legacy source".utf8), "Incoming fixture members disagree")
    }

    static func validatePrevious(_ database: URL, _ metadata: Data?, _ index: URL, _ manifest: Data?) throws {
        try Fixture.require(metadata == oldDatabaseMetadata
            && lineText(database) == "Previous shared source", "Previous database identity changed")
        if let manifest {
            try Fixture.require(manifest == oldIndexMetadata
                && Data(contentsOf: index.appendingPathComponent("fixture.store"))
                    == Data("Previous shared source".utf8), "Previous index identity changed")
        } else {
            try Fixture.require(!fm.fileExists(atPath: index.path), "DB-only rollback fabricated an index")
        }
    }

    static func publish(
        _ state: State,
        activate: (ITorahSharedContainer.CorpusPublicationAdmission) throws -> Void
    ) throws {
        try ITorahSharedContainer.withCorpusGenerationMutation(profileID: Fixture.profile) {
            try ITorahSharedContainer.publishCorpusGenerationUnderLock(
                state.candidate, validate: validateIncoming, validatePrevious: validatePrevious, activate: activate)
        }
    }

    static func recover(_ state: State) throws {
        try ITorahSharedContainer.withCorpusGenerationMutation(profileID: Fixture.profile) {
            try ITorahSharedContainer.recoverCorpusGenerationUnderLock(
                profileID: Fixture.profile, validate: validateIncoming, validatePrevious: validatePrevious)
        }
    }

    static func expectRefusal(_ operation: () throws -> Void, _ message: String) throws {
        var refused = false
        do { try operation() } catch { refused = true }
        try Fixture.require(refused, message)
    }

    static func exactCommitAndScopedAdmission(_ root: URL) throws {
        let state = try prepare(root)
        let incomingDatabase = try Fixture.snapshot(state.preparedDatabase)
        let incomingIndex = try Fixture.snapshot(state.preparedIndex)
        try withRoot(state) {
            var escaped: ITorahSharedContainer.CorpusPublicationAdmission?
            var activations = 0
            try publish(state) { admission in
                activations += 1
                escaped = admission
                try admission.validate(databaseURL: state.database.payload)
                try expectRefusal({
                    try ITorahSharedContainer.validateCorpusReadAdmission(
                        profileID: Fixture.profile, databaseURL: state.database.payload)
                }, "Ordinary reader entered an uncommitted generation")
                try expectRefusal({
                    try ITorahSharedContainer.requireNoCorpusGenerationTransaction(profileID: "other-profile")
                }, "Global lexical fence admitted another profile's writer")
                let record = try JSONSerialization.jsonObject(with: Data(contentsOf: state.marker)) as? [String: Any]
                try Fixture.require(record?["sourceAssetSHA256"] as? String == sourceDigest
                    && record?["archiveSHA256"] as? String == archiveDigest
                    && record?["databaseSHA256"] as? String == databaseDigest,
                    "Three distinct artifact identities were conflated")
            }
            try Fixture.require(activations == 1 && escaped != nil, "Original activation callback count changed")
            try expectRefusal({ try escaped?.validate(databaseURL: state.database.payload) },
                              "Publication admission survived its synchronous scope")
            try Fixture.require(Fixture.same(state.database.payload, incomingDatabase)
                && Fixture.same(state.index.payload, incomingIndex)
                && Data(contentsOf: state.database.metadata) == newDatabaseMetadata
                && Data(contentsOf: state.index.metadata) == newIndexMetadata,
                "Commit did not publish both exact original members")
            try Fixture.require(!fm.fileExists(atPath: state.marker.path), "Completed group retained its admission fence")
        }
    }

    static func activationFailure(_ root: URL, withPreviousIndex: Bool) throws {
        let state = try prepare(root, withPreviousIndex: withPreviousIndex)
        let previousDatabase = try Fixture.snapshot(state.database.payload)
        let previousIndex = withPreviousIndex ? try Fixture.snapshot(state.index.payload) : nil
        try withRoot(state) {
            var calls = 0
            var originalError: NSError?
            do {
                try publish(state) { admission in
                    calls += 1
                    try admission.validate(databaseURL: state.database.payload)
                    if calls == 1 { throw NSError(domain: "CorpusFixture.NativeActivation", code: 51) }
                    try Fixture.require(lineText(state.database.payload) == "Previous shared source",
                                        "Rollback callback did not receive the old managed path")
                }
            } catch { originalError = error as NSError }
            try Fixture.require(originalError?.domain == "CorpusFixture.NativeActivation"
                && originalError?.code == 51 && calls == 2, "Original activation failure/rollback was not preserved")
            try Fixture.require(Fixture.same(state.database.payload, previousDatabase)
                && Data(contentsOf: state.database.metadata) == oldDatabaseMetadata,
                "Activation failure lost the previous database")
            if let previousIndex {
                try Fixture.require(Fixture.same(state.index.payload, previousIndex)
                    && Data(contentsOf: state.index.metadata) == oldIndexMetadata,
                    "Activation failure lost the previous index")
            } else {
                try Fixture.require(!fm.fileExists(atPath: state.index.payload.path)
                    && !fm.fileExists(atPath: state.index.metadata.path), "DB-only rollback acquired an index")
            }
            try Fixture.require(!fm.fileExists(atPath: state.marker.path), "Successful rollback retained the group fence")
        }
    }

    struct Child {
        let process: Process
        let input: FileHandle
        let output: FileHandle
        func send(_ command: String) { input.write(Data((command + "\n").utf8)) }
        func stop() {
            if process.isRunning { process.terminate() }
            process.waitUntilExit()
            try? input.close()
            try? output.close()
        }
    }

    static func spawn(_ mode: String, state: State) throws -> Child {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0]).standardizedFileURL
        process.arguments = [mode, state.root.path]
        let input = Pipe(), output = Pipe()
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.standardError
        try process.run()
        return Child(process: process, input: input.fileHandleForWriting, output: output.fileHandleForReading)
    }

    static func receive(_ handle: FileHandle) throws -> String {
        let deadline = DispatchTime.now().uptimeNanoseconds + 20_000_000_000
        var bytes: [UInt8] = []
        while bytes.count < 256 {
            let now = DispatchTime.now().uptimeNanoseconds
            try Fixture.require(now < deadline, "Child event deadline expired")
            var descriptor = pollfd(fd: handle.fileDescriptor, events: Int16(POLLIN), revents: 0)
            let timeout = Int32(min(20_000, (deadline - now) / 1_000_000 + 1))
            let result = poll(&descriptor, 1, timeout)
            if result < 0 && errno == EINTR { continue }
            try Fixture.require(result > 0, "Child event unavailable")
            var byte: UInt8 = 0
            let count = read(handle.fileDescriptor, &byte, 1)
            if count < 0 && errno == EINTR { continue }
            try Fixture.require(count == 1, "Child closed before expected event")
            if byte == 10 { return String(decoding: bytes, as: UTF8.self) }
            bytes.append(byte)
        }
        throw Fixture.Failure(message: "Unbounded child event")
    }

    static func event(_ value: String) { FileHandle.standardOutput.write(Data((value + "\n").utf8)) }

    static func processCrashAndRecovery(_ root: URL) throws {
        let state = try prepare(root)
        let previousDatabase = try Fixture.snapshot(state.database.payload)
        let previousIndex = try Fixture.snapshot(state.index.payload)
        let child = try spawn("--crash-before-commit", state: state)
        defer { child.stop() }
        try Fixture.require(receive(child.output) == "activation-before-commit", "Crash checkpoint not reached")
        child.process.waitUntilExit()
        try Fixture.require(child.process.terminationReason == .uncaughtSignal
            && child.process.terminationStatus == SIGKILL, "Control did not kill an actual writer process")
        try withRoot(state) {
            let originalRecord = try Data(contentsOf: state.marker)
            try expectRefusal({
                try ITorahSharedContainer.validateCorpusReadAdmission(
                    profileID: Fixture.profile, databaseURL: state.database.payload)
            }, "Crash residue admitted an uncommitted read")
            // A corrupt actual journal must not mutate either generation.
            try Data("{corrupt-original-group".utf8).write(to: state.marker, options: .atomic)
            let corrupted = try Fixture.snapshot(state.shared)
            try expectRefusal({ try recover(state) }, "Corrupt group was silently consumed")
            try Fixture.require(Fixture.same(state.shared, corrupted), "Corrupt recovery mutated retained members")
            try originalRecord.write(to: state.marker, options: .atomic)
            try recover(state)
            try Fixture.require(Fixture.same(state.database.payload, previousDatabase)
                && Fixture.same(state.index.payload, previousIndex)
                && Data(contentsOf: state.database.metadata) == oldDatabaseMetadata
                && Data(contentsOf: state.index.metadata) == oldIndexMetadata,
                "Actual killed writer did not recover both exact previous members")
            try Fixture.require(!fm.fileExists(atPath: state.marker.path), "Crash recovery did not clear the fence")
        }
    }

    static func unknownPublicationOutcomeRetainsEveryMember(_ root: URL) throws {
        for mode in ["missing", "corrupt", "conflicting-committed"] {
            let state = try prepare(root.appendingPathComponent(mode, isDirectory: true))
            let previousDatabase = try Fixture.snapshot(state.database.payload)
            let previousIndex = try Fixture.snapshot(state.index.payload)
            try withRoot(state) {
                var originalRecord: Data?
                var retained: [String: Data]?
                var activations = 0
                try expectRefusal({
                    try publish(state) { admission in
                        activations += 1
                        try admission.validate(databaseURL: state.database.payload)
                        let bytes = try Data(contentsOf: state.marker)
                        originalRecord = bytes
                        if mode == "missing" {
                            try fm.removeItem(at: state.marker)
                        } else if mode == "corrupt" {
                            try Data("{unknown-commit-outcome".utf8).write(to: state.marker, options: .atomic)
                        } else {
                            guard var object = try JSONSerialization.jsonObject(with: bytes) as? [String: Any],
                                  var database = object["database"] as? [String: Any] else {
                                throw Fixture.Failure(message: "Original record projection missing")
                            }
                            object["phase"] = "committed"
                            database["previousPayload"] = NSNull()
                            object["database"] = database
                            try Fixture.object(object, at: state.marker)
                        }
                        retained = try Fixture.snapshot(state.shared)
                        throw NSError(domain: "CorpusFixture.UnknownCommit", code: 62)
                    }
                }, "Unknown commit outcome was reported as successful")
                guard let originalRecord, let retained else {
                    throw Fixture.Failure(message: "Unknown-outcome checkpoint did not execute")
                }
                try Fixture.require(activations == 1 && Fixture.same(state.shared, retained),
                                    "Unknown outcome inferred rollback/cleanup authority")
                // Test-only restoration of the exact captured original record
                // proves the retained old members remain available to recovery.
                try originalRecord.write(to: state.marker, options: .atomic)
                try recover(state)
                try Fixture.require(Fixture.same(state.database.payload, previousDatabase)
                    && Fixture.same(state.index.payload, previousIndex),
                    "Uncertain outcome discarded original rollback members")
            }
        }
    }

    /// The fixture reader uses the original lock files and POSIX SH mode. It
    /// holds them for one actual read, closes the SQLite handle, then releases
    /// them. It is not a replacement app/Kit lease implementation.
    static func withFixtureReadLease<T>(_ state: State, _ body: () throws -> T) throws -> T {
        let directory = state.shared.appendingPathComponent("Otzaria/.locks", isDirectory: true)
        try fm.createDirectory(at: directory, withIntermediateDirectories: true)
        let names = ["migration-production", "database-mutation-production",
                     "zayit-search-mutation-production", "lexical-db-mutation"]
        var descriptors: [Int32] = []
        defer { for descriptor in descriptors.reversed() { _ = flock(descriptor, LOCK_UN); close(descriptor) } }
        for name in names {
            let descriptor = open(directory.appendingPathComponent(name + ".lock").path,
                                  O_CREAT | O_RDWR | O_CLOEXEC | O_NOFOLLOW, mode_t(0o600))
            try Fixture.require(descriptor >= 0, "Fixture SH lock open failed")
            descriptors.append(descriptor)
            var result: Int32
            repeat { result = flock(descriptor, LOCK_SH) } while result < 0 && errno == EINTR
            try Fixture.require(result == 0, "Fixture SH lock acquisition failed")
        }
        return try body()
    }

    static func readerChild(_ state: State) throws {
        try withRoot(state) {
            try withFixtureReadLease(state) {
                try ITorahSharedContainer.validateCorpusReadAdmission(
                    profileID: Fixture.profile, databaseURL: state.database.payload)
                try Fixture.require(lineText(state.database.payload) == "Previous shared source"
                    && Data(contentsOf: state.index.payload.appendingPathComponent("fixture.store"))
                        == Data("Previous shared source".utf8), "Reader opened a mixed old pair")
                event("reading-old")
                try Fixture.require(receive(.standardInput) == "release", "Unexpected release event")
            }
            event("released-old")
            try Fixture.require(receive(.standardInput) == "read-new", "Unexpected read event")
            try withFixtureReadLease(state) {
                try ITorahSharedContainer.validateCorpusReadAdmission(
                    profileID: Fixture.profile, databaseURL: state.database.payload)
                try validateIncoming(state.database.payload, Data(contentsOf: state.database.metadata),
                                     state.index.payload, Data(contentsOf: state.index.metadata))
            }
            event("read-new")
        }
    }

    static func twoLiveReaders(_ root: URL) throws {
        let state = try prepare(root)
        let first = try spawn("--reader", state: state)
        defer { first.stop() }
        let second = try spawn("--reader", state: state)
        defer { second.stop() }
        try Fixture.require(receive(first.output) == "reading-old"
            && receive(second.output) == "reading-old", "Both readers did not acquire the old generation")
        let writer = try spawn("--writer", state: state)
        defer { writer.stop() }
        try Fixture.require(receive(writer.output) == "writer-starting", "Writer did not attempt update")
        try withRoot(state) {
            let excluded = try ITorahStorageLock.tryWithLock(name: "migration-production") { true }
            try Fixture.require(excluded == nil, "Writer mode was admitted while both readers held SH")
        }
        first.send("release")
        try Fixture.require(receive(first.output) == "released-old", "First reader did not release")
        try withRoot(state) {
            let excluded = try ITorahStorageLock.tryWithLock(name: "migration-production") { true }
            try Fixture.require(excluded == nil, "One reader's release dropped the second reader's SH lock")
        }
        second.send("release")
        try Fixture.require(receive(second.output) == "released-old", "Second reader did not release")
        try Fixture.require(receive(writer.output) == "writer-committed", "Writer did not finish after both reads")
        try Fixture.require(first.process.isRunning && second.process.isRunning,
                            "Update required reader process closure")
        first.send("read-new"); second.send("read-new")
        try Fixture.require(receive(first.output) == "read-new" && receive(second.output) == "read-new",
                            "Live reader processes did not reopen the complete new pair")
        for child in [first, second, writer] {
            child.process.waitUntilExit()
            try Fixture.require(child.process.terminationReason == .exit && child.process.terminationStatus == 0,
                                "A reader/writer helper failed")
        }
    }

    static func committedCleanupFailure(_ root: URL) throws {
        let state = try prepare(root)
        var backup: URL?
        try withRoot(state) {
            try publish(state) { admission in
                try admission.validate(databaseURL: state.database.payload)
                guard let record = try JSONSerialization.jsonObject(with: Data(contentsOf: state.marker)) as? [String: Any],
                      let index = record["zayit"] as? [String: Any],
                      let name = index["payloadBackupName"] as? String else {
                    throw Fixture.Failure(message: "Original group backup identity missing")
                }
                let directory = state.index.payload.deletingLastPathComponent().appendingPathComponent(name)
                backup = directory
                try fm.setAttributes([.posixPermissions: 0o555], ofItemAtPath: directory.path)
            }
            guard let backup else { throw Fixture.Failure(message: "Cleanup obstruction missing") }
            defer { try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: backup.path) }
            let record = try JSONSerialization.jsonObject(with: Data(contentsOf: state.marker)) as? [String: Any]
            try Fixture.require(record?["phase"] as? String == "committed"
                && fm.fileExists(atPath: backup.path), "Cleanup denial was not retained after commit")
            try ITorahSharedContainer.validateCorpusReadAdmission(
                profileID: Fixture.profile, databaseURL: state.database.payload)
            try validateIncoming(state.database.payload, Data(contentsOf: state.database.metadata),
                                 state.index.payload, Data(contentsOf: state.index.metadata))
            let committedBytes = try Data(contentsOf: state.marker)
            for field in ["sourceAssetSHA256", "archiveSHA256", "databaseSHA256", "profileVersion"] {
                guard var changed = try JSONSerialization.jsonObject(with: committedBytes) as? [String: Any] else {
                    throw Fixture.Failure(message: "Committed group projection missing")
                }
                if field == "profileVersion" { changed[field] = 2 }
                else { changed[field] = String(repeating: "d", count: 64) }
                try Fixture.object(changed, at: state.marker)
                let retained = try Fixture.snapshot(state.shared)
                try expectRefusal({
                    try ITorahSharedContainer.validateCorpusReadAdmission(
                        profileID: Fixture.profile, databaseURL: state.database.payload)
                }, "Committed group identity mismatch admitted a reader")
                try expectRefusal({ try recover(state) }, "Recovery erased a committed identity mismatch")
                try Fixture.require(Fixture.same(state.shared, retained),
                                    "Mismatched committed record changed retained members")
                try committedBytes.write(to: state.marker, options: .atomic)
            }
            try fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: backup.path)
            try recover(state)
            try Fixture.require(!fm.fileExists(atPath: state.marker.path)
                && !fm.fileExists(atPath: backup.path), "Committed recovery did not finish cleanup")
            try validateIncoming(state.database.payload, Data(contentsOf: state.database.metadata),
                                 state.index.payload, Data(contentsOf: state.index.metadata))
        }
    }

    static func main() {
        do {
            let arguments = CommandLine.arguments
            try Fixture.require(geteuid() != 0, "Denial control requires an ordinary user")
            if arguments.count == 3 && arguments[1].hasPrefix("--") {
                let state = State(root: URL(fileURLWithPath: arguments[2], isDirectory: true))
                if arguments[1] == "--reader" { try readerChild(state); exit(0) }
                try withRoot(state) {
                    if arguments[1] == "--writer" {
                        event("writer-starting")
                        try publish(state) { try $0.validate(databaseURL: state.database.payload) }
                        event("writer-committed")
                    } else if arguments[1] == "--crash-before-commit" {
                        try publish(state) {
                            try $0.validate(databaseURL: state.database.payload)
                            event("activation-before-commit")
                            _ = kill(getpid(), SIGKILL)
                            throw Fixture.Failure(message: "SIGKILL unexpectedly returned")
                        }
                    } else { throw Fixture.Failure(message: "Unknown helper mode") }
                }
                exit(0)
            }
            try Fixture.require(arguments.count == 2
                || (arguments.count == 4 && arguments[2] == "--case"), "Expected new root and optional exact case")
            let root = URL(fileURLWithPath: arguments[1], isDirectory: true)
            try Fixture.require(!fm.fileExists(atPath: root.path), "Refuse an existing fixture root")
            let available: [(String, (URL) throws -> Void)] = [
                ("group_commit_and_expiring_original_admission", exactCommitAndScopedAdmission),
                ("activation_failure_restores_both_members", { try activationFailure($0, withPreviousIndex: true) }),
                ("failed_first_search_preserves_standalone_database", { try activationFailure($0, withPreviousIndex: false) }),
                ("actual_killed_writer_recovers_previous_pair", processCrashAndRecovery),
                ("unknown_publication_outcome_retains_every_member", unknownPublicationOutcomeRetainsEveryMember),
                ("two_live_reader_processes_continue_after_update", twoLiveReaders),
                ("committed_cleanup_failure_never_rolls_back", committedCleanupFailure)
            ]
            let cases = arguments.count == 4 ? available.filter { $0.0 == arguments[3] } : available
            try Fixture.require(!cases.isEmpty, "Unknown new control")
            var failed = 0
            for (name, run) in cases {
                do {
                    try run(root.appendingPathComponent(name, isDirectory: true))
                    try Fixture.emit(["case": name, "status": "PASS"])
                } catch {
                    failed += 1
                    try Fixture.emit(["case": name, "status": "FAIL", "error": String(describing: error)])
                }
            }
            try Fixture.emit(["passed": cases.count - failed, "failed": failed, "skipped": 0,
                "actual_process_crash_control_selected": cases.contains { $0.0 == "actual_killed_writer_recovers_previous_pair" },
                "two_process_reader_control_selected": cases.contains { $0.0 == "two_live_reader_processes_continue_after_update" },
                "real_corpus": false, "native_index_engine": false, "signed_device": false,
                "power_loss": false, "fixture_root": root.path])
            exit(failed == 0 ? 0 : 1)
        } catch {
            try? Fixture.emit(["status": "NOT_ACCEPTED", "error": String(describing: error)])
            exit(2)
        }
    }
}
