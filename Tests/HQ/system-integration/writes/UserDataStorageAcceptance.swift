import Foundation

private enum Failure: Error { case check(String), injected }

private func require(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
    if try !value() { throw Failure.check(message) }
}

private func expectStorageError(_ body: () throws -> Void, _ message: String) throws {
    do { try body(); throw Failure.check(message) }
    catch is MaktabahUserDataStorageError {}
}

@main
struct UserDataStorageAcceptance {
    static func locator(_ index: Int) -> TextLocator {
        .init(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:\(index + 1)"))
    }

    static func child(_ arguments: [String]) async throws -> Bool {
        guard let command = arguments.first else { return false }
        if command == "lease-child" {
            let lease = try MaktabahUserDataFileLease(url: URL(fileURLWithPath: arguments[1]), exclusive: false)
            FileHandle.standardOutput.write(Data("ready\n".utf8))
            _ = readLine()
            withExtendedLifetime(lease) {}
            return true
        }
        if command == "identity-child" {
            let registry = try LegacyIdentitySharedDatabase(url: URL(fileURLWithPath: arguments[1]), mayMigrate: false,
                map: [:], reverse: [:], titles: [:])
            let start = Int(arguments[2])!
            for index in 0..<40 {
                _ = try registry.id(for: locator(index), title: nil)
                _ = try registry.id(for: locator(start + index), title: nil)
            }
            return true
        }
        if command == "favorites-child" {
            let url = URL(fileURLWithPath: arguments[1]), start = Int(arguments[2])!
            let owner = QualifiedLocatorStore(fileURL: url)
            var activated = false
            for _ in 0..<100 {
                do { try owner.activateSharedStorage(at: url, mayMigrate: false); activated = true; break }
                catch MaktabahUserDataStorageError.busy { try await Task.sleep(for: .milliseconds(2)) }
            }
            try require(activated, "Concurrent original-owner activation retry exhausted")
            for index in start..<(start + 30) {
                var saved = false
                for _ in 0..<100 {
                    do {
                        try await owner.setFavorite(true, locator: locator(index), title: "Book \(index)")
                        saved = true; break
                    } catch MaktabahUserDataStorageError.busy {
                        try await Task.sleep(for: .milliseconds(2))
                    }
                }
                try require(saved, "Concurrent favorite retry exhausted")
            }
            return true
        }
        return false
    }

    static func launch(_ arguments: [String], input: Pipe? = nil, output: Pipe? = nil) throws -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: CommandLine.arguments[0])
        process.arguments = arguments
        if let input { process.standardInput = input }
        if let output { process.standardOutput = output }
        try process.run()
        return process
    }

    @MainActor
    static func main() async throws {
        if try await child(Array(CommandLine.arguments.dropFirst())) { return }
        let manager = FileManager.default
        let temporary = manager.temporaryDirectory.appendingPathComponent("maktabah-user-data-\(UUID().uuidString)")
        try manager.createDirectory(at: temporary, withIntermediateDirectories: true)
        defer { try? manager.removeItem(at: temporary) }
        var passed: [String] = []
        func folder(_ name: String) throws -> URL {
            let url = temporary.appendingPathComponent(name, isDirectory: true)
            try manager.createDirectory(at: url, withIntermediateDirectories: true)
            return url
        }
        func record(_ name: String) { passed.append(name); FileHandle.standardOutput.write(Data("PASS \(name)\n".utf8)) }

        do {
            let owner = MaktabahUserDataStorage(root: try folder("not-ready"))
            try expectStorageError({ _ = try owner.connectionLease(for: owner.defaultFolder.appendingPathComponent("Annotations.sqlite"), extensionProcess: true) }, "Unprepared extension admitted")
            try require(!manager.fileExists(atPath: owner.defaultFolder.path), "Extension invented a private database")
            record("Unprepared extension fails before database creation")
        }

        do {
            let source = try folder("legacy-families"), owner = MaktabahUserDataStorage(root: try folder("shared-families"))
            for name in MaktabahUserDataStorage.databaseFiles {
                try Data("original-\(name)".utf8).write(to: source.appendingPathComponent(name))
            }
            try Data("keep".utf8).write(to: source.appendingPathComponent("other-app-data.json"))
            let result = try owner.prepare(legacyFolder: source) { _ in }
            for name in MaktabahUserDataStorage.databaseFiles {
                try require(Data(contentsOf: result.appendingPathComponent(name)) == Data("original-\(name)".utf8), "Lost SQLite family bytes")
                try require(!manager.fileExists(atPath: source.appendingPathComponent(name).path), "Left a shadow original database")
            }
            try require(manager.fileExists(atPath: source.appendingPathComponent("other-app-data.json").path), "Moved unrelated AppSupport data")
            try require(owner.publishedLocation()?.phase == .ready, "Location not published")
            record("All three SQLite/WAL/SHM families preserved; unrelated data retained")
        }

        do {
            let source = try folder("real-sqlite"), owner = MaktabahUserDataStorage(root: try folder("real-shared"))
            let url = source.appendingPathComponent("Annotations.sqlite")
            var database: SQLiteDatabase? = try SQLiteDatabase(path: url.path,
                fileLifetime: owner.connectionLease(for: url, extensionProcess: false))
            try database!.execute(query: "CREATE TABLE actual_original_rows(value TEXT);")
            try database!.execute(query: "INSERT INTO actual_original_rows(value) VALUES (?);", parameters: ["הערה שמורה"])
            var captured = database
            database = nil
            try withExtendedLifetime(captured) {
                try require(MaktabahUserDataFileLease.hasOpenDescriptors, "Early drain while SQLite captured the file lease")
                try expectStorageError({ _ = try owner.prepare(legacyFolder: source) { _ in } }, "Moved a captured SQLite connection")
            }
            captured = nil
            try require(!MaktabahUserDataFileLease.hasOpenDescriptors, "Lease survived the last SQLite handle")
            let target = try owner.prepare(legacyFolder: source) { _ in }
            let reopened = try SQLiteDatabase(path: target.appendingPathComponent("Annotations.sqlite").path,
                fileLifetime: owner.connectionLease(for: target.appendingPathComponent("Annotations.sqlite"), extensionProcess: true))
            let values = try reopened.fetch(query: "SELECT value FROM actual_original_rows;", mapping: { $0.string(at: 0) })
            try require(values == ["הערה שמורה"], "Real SQLite row changed during migration")
            record("Captured original SQLite handle blocks migration through its real lifetime")
        }

        do {
            let source = try folder("process-legacy"), owner = MaktabahUserDataStorage(root: try folder("process-shared"))
            let input = Pipe(), output = Pipe()
            let process = try launch(["lease-child", owner.leaseURL.path], input: input, output: output)
            defer { if process.isRunning { process.terminate() } }
            try require(String(decoding: output.fileHandleForReading.availableData, as: UTF8.self).contains("ready"), "Child lease not ready")
            try expectStorageError({ _ = try owner.prepare(legacyFolder: source) { _ in } }, "Another process lease was ignored")
            input.fileHandleForWriting.write(Data("close\n".utf8)); process.waitUntilExit()
            try require(process.terminationStatus == 0, "Lease child failed")
            _ = try owner.prepare(legacyFolder: source) { _ in }
            record("Separate process lease blocks maintenance before any move")
        }

        do {
            let source = try folder("interrupted-source"), owner = MaktabahUserDataStorage(root: try folder("interrupted-shared"))
            let names = MaktabahUserDataStorage.databaseFiles
            let staging = owner.root.appendingPathComponent("Migration-resume", isDirectory: true)
            try manager.createDirectory(at: staging, withIntermediateDirectories: true)
            for (index, name) in names.enumerated() {
                try Data(name.utf8).write(to: (index < 4 ? staging : source).appendingPathComponent(name))
            }
            let location = MaktabahUserDataStorage.Location(revision: UUID(), phase: .preparing,
                folderPath: owner.defaultFolder.path, migration: .init(sourcePath: source.path, stagingPath: staging.path, filenames: names))
            try MaktabahUserDataAtomicFile.write(location, to: owner.locationURL)
            let result = try owner.prepare(legacyFolder: source) { _ in }
            for name in names { try require(Data(contentsOf: result.appendingPathComponent(name)) == Data(name.utf8), "Resume lost a file") }
            record("Interrupted staged SQLite-family migration resumes without copies")
        }

        do {
            let source = try folder("schema-source"), owner = MaktabahUserDataStorage(root: try folder("schema-shared"))
            try Data("preserved".utf8).write(to: source.appendingPathComponent("Annotations.sqlite"))
            do { _ = try owner.prepare(legacyFolder: source) { _ in throw Failure.injected }; throw Failure.check("Injected open failure ignored") }
            catch Failure.injected {}
            try expectStorageError({ _ = try owner.publishedLocation() }, "Incomplete schema preparation published ready")
            try require(Data(contentsOf: owner.defaultFolder.appendingPathComponent("Annotations.sqlite")) == Data("preserved".utf8), "Failed open lost migrated data")
            _ = try owner.prepare(legacyFolder: source) { _ in }
            record("Failure after final rename remains pending and retries intact")
        }

        do {
            let source = try folder("conflict-source"), owner = MaktabahUserDataStorage(root: try folder("conflict-shared"))
            try manager.createDirectory(at: owner.defaultFolder, withIntermediateDirectories: true)
            try Data("legacy".utf8).write(to: source.appendingPathComponent("Annotations.sqlite"))
            try Data("existing".utf8).write(to: owner.defaultFolder.appendingPathComponent("Annotations.sqlite"))
            try expectStorageError({ _ = try owner.prepare(legacyFolder: source) { _ in } }, "Conflicting databases overwritten")
            try require(Data(contentsOf: source.appendingPathComponent("Annotations.sqlite")) == Data("legacy".utf8), "Legacy conflict lost")
            try require(Data(contentsOf: owner.defaultFolder.appendingPathComponent("Annotations.sqlite")) == Data("existing".utf8), "Shared conflict lost")
            record("Conflicting original and shared databases both preserved")
        }

        do {
            let group = "Containers/Shared/AppGroup/"
            let old = try folder(group + UUID().uuidString + "/SystemUserData/v1")
            let current = try folder(group + UUID().uuidString + "/SystemUserData/v1")
            let owner = MaktabahUserDataStorage(root: current)
            let source = try folder("legacy-relocated")
            let stage = "Migration-" + UUID().uuidString
            let active = current.appendingPathComponent(stage, isDirectory: true)
            try manager.createDirectory(at: active, withIntermediateDirectories: true)
            let names = ["Annotations.sqlite", "Annotations.sqlite-wal"]
            try Data("original".utf8).write(to: active.appendingPathComponent(names[0]))
            try Data("wal".utf8).write(to: source.appendingPathComponent(names[1]))
            let receipt = MaktabahUserDataStorage.Location(revision: UUID(), phase: .preparing,
                folderPath: old.appendingPathComponent("Databases").path, migration: .init(
                    sourcePath: source.path, stagingPath: old.appendingPathComponent(stage).path, filenames: names))
            try MaktabahUserDataAtomicFile.write(receipt, to: owner.locationURL)
            let result = try owner.prepare(legacyFolder: source) { _ in }
            try require(result.path == owner.defaultFolder.path, "Did not use current group")
            try require(Data(contentsOf: result.appendingPathComponent(names[0])) == Data("original".utf8), "Notes lost")
            try require(Data(contentsOf: result.appendingPathComponent(names[1])) == Data("wal".utf8), "WAL lost")
            var ready = receipt
            ready.phase = .ready
            ready.migration = nil
            try MaktabahUserDataAtomicFile.write(ready, to: owner.locationURL)
            _ = try owner.prepare(legacyFolder: source) { url in
                try require(url.path == result.path, "Stale absolute ready location")
            }
            try require(owner.publishedLocation()?.folderPath == result.path, "Receipt not repaired")
            record("Relocated group resumes interrupted SQLite migration and rebinds ready receipt")
        }

        // iOS reports the group container as /private/var/…, and Foundation drops "/private" only from
        // a path that exists. The shared folder does not exist yet on a first launch.
        if temporary.path.hasPrefix("/var/") {
            let source = try folder("private-source"), group = try folder("private-group")
            let spelled = URL(fileURLWithPath: "/private" + group.path, isDirectory: true)
                .appendingPathComponent("SystemUserData/v1", isDirectory: true)
            try Data("original".utf8).write(to: source.appendingPathComponent("Annotations.sqlite"))
            let owner = MaktabahUserDataStorage(root: spelled)
            let result = try owner.prepare(legacyFolder: source) { folder in
                _ = try owner.connectionLease(for: folder.appendingPathComponent("Annotations.sqlite"), extensionProcess: false)
            }
            try require(Data(contentsOf: result.appendingPathComponent("Annotations.sqlite")) == Data("original".utf8), "Notes lost")
            // A receipt that kept the long spelling still names the same folder.
            var receipt = try owner.publishedLocation()!
            receipt.folderPath = "/private" + receipt.folderPath
            try MaktabahUserDataAtomicFile.write(receipt, to: owner.locationURL)
            let relaunched = MaktabahUserDataStorage(root: spelled)
            try require(relaunched.publishedFolder()?.path == result.path, "Long spelling refused")
            try require(relaunched.prepare(legacyFolder: source) { _ in }.path == result.path, "Long spelling not prepared")
            record("First launch and receipts accept both spellings of the group container")
        }

        do {
            let source = try folder("identity-source"), target = try folder("identity-shared").appendingPathComponent("identities.sqlite")
            let domain = "MaktabahIdentityAcceptance.\(UUID().uuidString)"
            let defaults = UserDefaults(suiteName: domain)!
            defer { defaults.removePersistentDomain(forName: domain) }
            let original = LegacyIdentityRegistry(defaults: defaults, persistenceDelay: 600)
            let first = try original.id(for: locator(0), title: "בראשית")
            let second = try original.id(for: locator(1))
            original.flush()
            try original.activateSharedStorage(at: target, mayMigrate: true)
            let other = try LegacyIdentitySharedDatabase(url: target, mayMigrate: false, map: [:], reverse: [:], titles: [:])
            try require(other.id(for: locator(0), title: nil) == first, "Existing surrogate reallocated")
            try require(other.id(for: locator(1), title: nil) == second, "Existing second surrogate reallocated")
            try require(other.locator(for: first) == locator(0), "Reverse locator changed")
            try require(other.title(for: first) == "בראשית", "Original title lost")
            try require(defaults.dictionary(forKey: "qualifiedLocatorSurrogates.v1") != nil, "Recoverable original defaults removed")
            _ = source
            record("Original negative IDs, reverse locators and titles imported unchanged")

            let one = try launch(["identity-child", target.path, "1000"])
            let two = try launch(["identity-child", target.path, "2000"])
            one.waitUntilExit(); two.waitUntilExit()
            try require(one.terminationStatus == 0 && two.terminationStatus == 0, "Concurrent identity child failed")
            var ids = Set<Int>()
            for index in Array(0..<40) + Array(1000..<1040) + Array(2000..<2040) {
                let id = try other.id(for: locator(index), title: nil)
                try require(ids.insert(id).inserted, "Two locators received the same ID")
                try require(other.locator(for: id) == locator(index), "Concurrent reverse mapping changed")
            }
            try require(original.id(for: locator(1010)) == other.id(for: locator(1010), title: nil), "Original process did not observe external allocation")
            record("Two real processes allocate unique, stable original registry identities")
        }

        do {
            let target = try folder("bad-identities").appendingPathComponent("identities.sqlite")
            try expectStorageError({
                _ = try LegacyIdentitySharedDatabase(url: target, mayMigrate: true,
                    map: [locator(0).persistenceKey: -1, locator(1).persistenceKey: -1], reverse: [:], titles: [:])
            }, "Conflicting legacy surrogate map accepted")
            record("Conflicting legacy identity import rolls back")
        }

        do {
            let originalURL = try folder("favorite-source").appendingPathComponent("qualified-locators-v1.json")
            let target = try folder("favorite-shared").appendingPathComponent("qualified-locators-v1.json")
            let original = QualifiedLocatorStore(fileURL: originalURL)
            try await original.record(locator(0), title: "בראשית")
            try await original.associate(locator(0), withLegacyKey: "existing-key")
            try await original.setFavorite(true, locator: locator(0), title: "בראשית")
            try original.activateSharedStorage(at: target, mayMigrate: true)
            try require(!manager.fileExists(atPath: originalURL.path), "Shadow favorites file retained")
            let other = QualifiedLocatorStore(fileURL: try folder("unused-private").appendingPathComponent("qualified-locators-v1.json"))
            try other.activateSharedStorage(at: target, mayMigrate: false)
            let observed = await other.entries()
            try require(observed.count == 1 && observed[0].isFavorite, "Original favorite/history lost")
            let legacy = await other.locator(forLegacyKey: "existing-key")
            try require(legacy == locator(0), "Legacy association lost")
            let before = await original.entriesWithObservation()
            try require(before.observation?.isCurrent == true, "Fresh publication not current")
            try await other.setFavorite(false, locator: locator(0), title: "בראשית")
            try require(before.observation?.isCurrent == false, "External original-owner write did not invalidate observation")
            let reloaded = await original.entries()
            try require(reloaded[0].isFavorite == false, "Original owner did not reload shared change")
            record("Original favorites/history/association file migrates and reloads external changes")

            let one = try launch(["favorites-child", target.path, "100"])
            let two = try launch(["favorites-child", target.path, "200"])
            one.waitUntilExit(); two.waitUntilExit()
            try require(one.terminationStatus == 0 && two.terminationStatus == 0, "Concurrent favorites child failed")
            let entries = await original.entries()
            try require(entries.count == 61, "Cross-process favorite writes lost another owner's history")
            record("Two real processes preserve each other's favorites and original history")

            let request = UUID()
            let first = try original.setFavoriteSynchronously(false, locator: locator(100), title: "Book",
                requestID: request, requestPayload: "same-request") {}
            try require(!first, "First trusted favorite reported replay")
            try await other.setFavorite(true, locator: locator(100), title: "Book")
            let replay = try original.setFavoriteSynchronously(false, locator: locator(100), title: "Book",
                requestID: request, requestPayload: "same-request") {}
            try require(replay, "Same trusted favorite did not replay")
            let latest = await original.entries()
            try require(latest.first(where: { $0.locator == locator(100) })?.isFavorite == true, "Replay overwrote a later original user change")
            try expectStorageError({
                _ = try original.setFavoriteSynchronously(true, locator: locator(100), title: "Book",
                    requestID: request, requestPayload: "conflicting-request") {}
            }, "Conflicting native request ID accepted")
            record("Favorite replay metadata is atomic and preserves later original user changes")

            let savedBytes = try Data(contentsOf: target)
            do {
                _ = try original.setFavoriteSynchronously(true, locator: locator(900), title: "Rejected",
                    requestID: UUID(), requestPayload: "rejected") { throw Failure.injected }
                throw Failure.check("Rejected final authorization persisted")
            } catch Failure.injected {}
            try require(Data(contentsOf: target) == savedBytes, "Failed final guard changed original file")
            record("Final synchronous authorization failure leaves original favorites unchanged")

            try Data("malformed-original".utf8).write(to: target, options: .atomic)
            do {
                try await original.setFavorite(true, locator: locator(999), title: "Must not overwrite")
                throw Failure.check("Corrupt original file overwritten")
            } catch is DecodingError {}
            try require(Data(contentsOf: target) == Data("malformed-original".utf8), "Corrupt recoverable file lost")
            record("Corrupt original favorites are preserved; writes fail closed")
        }

        let receipt: [String: Any] = ["suite": "Original user-data storage", "passed": passed.count, "checks": passed]
        print(String(decoding: try JSONSerialization.data(withJSONObject: receipt, options: [.sortedKeys]), as: UTF8.self))
    }
}
