import Foundation
import SQLite3
#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

// This harness calls the complete, unchanged production source in inputs/.
// It neither replaces ITorahStorageLock nor intercepts an OS locking syscall.
private enum LockProbe {
    static let allowedPrefix = "/Users/m1/builds/Maktabah-otz-pro02-20261201/lock-qa-"
    static let markerName = ".otzpro02-lock-qa-token"
    static let suiteName = "otzpro02-original-lock"
    static let migrationName = "migration-production"
    static let databaseName = "database-mutation-production"

    static func failure(_ reason: String) -> NSError {
        NSError(domain: "OTZPRO02.LockProbe", code: 1,
                userInfo: [NSLocalizedDescriptionKey: reason])
    }

    static func errorRecord(_ error: Error, depth: Int = 0) -> [String: Any] {
        let value = error as NSError
        var record: [String: Any] = [
            "domain": value.domain, "code": value.code,
            "description": value.localizedDescription
        ]
        if depth < 3, let underlying = value.userInfo[NSUnderlyingErrorKey] as? Error {
            record["underlying"] = errorRecord(underlying, depth: depth + 1)
        }
        return record
    }

    static func emit(_ record: [String: Any]) throws {
        let data = try JSONSerialization.data(withJSONObject: record, options: [.sortedKeys])
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data([10]))
    }

    static func privateFixture(path: String, token: String) throws -> URL {
        guard path.hasPrefix("/"), path.hasPrefix(allowedPrefix),
              token.count == 64, token.allSatisfy({ $0.isHexDigit }) else {
            throw failure("Fixture must be a newly owned lock-qa directory with its exact token")
        }
        let root = URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
        guard root.path == root.resolvingSymlinksInPath().path,
              getuid() != 0, getuid() == geteuid(), NSUserName() == "m1" else {
            throw failure("Only the ordinary m1 user and a nonsymlink private fixture are supported")
        }
        let attributes = try FileManager.default.attributesOfItem(atPath: root.path)
        guard attributes[.type] as? FileAttributeType == .typeDirectory,
              (attributes[.ownerAccountID] as? NSNumber)?.uint32Value == getuid(),
              ((attributes[.posixPermissions] as? NSNumber)?.intValue ?? 0) & 0o077 == 0 else {
            throw failure("Fixture must be an owned directory without group/world permissions")
        }
        let marker = root.appendingPathComponent(markerName)
        let markerAttributes = try FileManager.default.attributesOfItem(atPath: marker.path)
        guard markerAttributes[.type] as? FileAttributeType == .typeRegular,
              try String(contentsOf: marker, encoding: .utf8) == token + "\n" else {
            throw failure("Fixture ownership marker does not match")
        }
        return root
    }

    static func configureStorage(_ fixture: URL, scenario: String?) throws -> URL {
        let parent = scenario.map { fixture.appendingPathComponent($0, isDirectory: true) } ?? fixture
        let shared = parent.appendingPathComponent("shared", isDirectory: true)
        try FileManager.default.createDirectory(at: shared, withIntermediateDirectories: true,
                                                attributes: [.posixPermissions: 0o700])
        // Existing original production seam, set before accessing a resolved storage root.
        ITorahSharedContainer.sharedRootOverride = shared
        guard try ITorahSharedContainer.resolveSharedRootURL().standardizedFileURL.path == shared.path,
              ITorahSharedContainer.otzariaRootURL.path == shared.appendingPathComponent("Otzaria").path else {
            throw failure("Original storage override did not resolve to the private fixture")
        }
        return shared
    }

    static func bodyMarker(_ shared: URL, _ label: String) -> URL {
        shared.appendingPathComponent(label + ".body")
    }

    static func runWith(_ shared: URL, scenario: String, name: String) -> [String: Any] {
        var count = 0
        var value: Int?
        var caught: [String: Any]?
        let marker = bodyMarker(shared, scenario + "-with")
        do {
            value = try ITorahStorageLock.withLock(name: name) {
                count += 1
                try Data("original withLock body ran\n".utf8).write(to: marker, options: .withoutOverwriting)
                return 71
            }
        } catch {
            caught = errorRecord(error)
        }
        return [
            "record": "lock-result", "scenario": scenario, "api": "withLock",
            "name": name, "pid": getpid(), "sharedRoot": shared.path,
            "bodyCount": count, "bodyMarker": marker.path,
            "bodyMarkerExists": FileManager.default.fileExists(atPath: marker.path),
            "returnValue": value.map { $0 as Any } ?? NSNull(),
            "error": caught.map { $0 as Any } ?? NSNull()
        ]
    }

    static func runTry(_ shared: URL, scenario: String, name: String) -> [String: Any] {
        var count = 0
        var value: Int?
        var caught: [String: Any]?
        let marker = bodyMarker(shared, scenario + "-try")
        do {
            value = try ITorahStorageLock.tryWithLock(name: name) {
                count += 1
                try Data("original tryWithLock body ran\n".utf8).write(to: marker, options: .withoutOverwriting)
                return 73
            }
        } catch {
            caught = errorRecord(error)
        }
        return [
            "record": "lock-result", "scenario": scenario, "api": "tryWithLock",
            "name": name, "pid": getpid(), "sharedRoot": shared.path,
            "bodyCount": count, "bodyMarker": marker.path,
            "bodyMarkerExists": FileManager.default.fileExists(atPath: marker.path),
            "returnValue": value.map { $0 as Any } ?? NSNull(),
            "error": caught.map { $0 as Any } ?? NSNull()
        ]
    }

    static func osErrorProbe(_ shared: URL, scenario: String) throws {
        let lockDirectory = shared.appendingPathComponent("Otzaria/.locks", isDirectory: true)
        let lockFile = lockDirectory.appendingPathComponent(suiteName + ".lock")
        var mkdirError: [String: Any]?
        do {
            try FileManager.default.createDirectory(at: lockDirectory, withIntermediateDirectories: true)
        } catch {
            mkdirError = errorRecord(error)
        }
        errno = 0
        let descriptor = open(lockFile.path, O_CREAT | O_RDWR, 0o666)
        let openError = descriptor < 0 ? errno : 0
        if descriptor >= 0 { close(descriptor) }
        try emit([
            "record": "os-error-probe", "scenario": scenario, "pid": getpid(),
            "sharedRoot": shared.path, "lockDirectory": lockDirectory.path,
            "lockFile": lockFile.path, "mkdirError": mkdirError.map { $0 as Any } ?? NSNull(),
            "openResult": descriptor, "openErrno": openError,
            "openMessage": String(cString: strerror(openError))
        ])
    }

    static func single(_ fixture: URL) throws {
        var shared = try configureStorage(fixture, scenario: "healthy-before")
        try emit(runWith(shared, scenario: "healthy-before", name: suiteName))
        try emit(runTry(shared, scenario: "healthy-before", name: suiteName))

        shared = try configureStorage(fixture, scenario: "lock-directory-is-file")
        let namespace = shared.appendingPathComponent("Otzaria", isDirectory: true)
        try FileManager.default.createDirectory(at: namespace, withIntermediateDirectories: true)
        try Data("intentional regular-file blocker\n".utf8)
            .write(to: namespace.appendingPathComponent(".locks"), options: .withoutOverwriting)
        try osErrorProbe(shared, scenario: "lock-directory-is-file")
        try emit(runWith(shared, scenario: "lock-directory-is-file", name: suiteName))
        try emit(runTry(shared, scenario: "lock-directory-is-file", name: suiteName))

        shared = try configureStorage(fixture, scenario: "lock-file-is-directory")
        let blockedFile = shared.appendingPathComponent("Otzaria/.locks/" + suiteName + ".lock",
                                                       isDirectory: true)
        try FileManager.default.createDirectory(at: blockedFile, withIntermediateDirectories: true)
        try osErrorProbe(shared, scenario: "lock-file-is-directory")
        try emit(runWith(shared, scenario: "lock-file-is-directory", name: suiteName))
        try emit(runTry(shared, scenario: "lock-file-is-directory", name: suiteName))

        shared = try configureStorage(fixture, scenario: "healthy-after")
        try emit(runTry(shared, scenario: "healthy-after", name: suiteName))
        try emit(["record": "single-complete", "pid": getpid(), "platform": "Darwin"])
    }

    static func readCommand() throws -> String {
        let limit = ProcessInfo.processInfo.systemUptime + 20
        while true {
            let remaining = limit - ProcessInfo.processInfo.systemUptime
            guard remaining > 0 else { throw failure("Owned IPC deadline expired") }
            var descriptor = pollfd(fd: STDIN_FILENO, events: Int16(POLLIN), revents: 0)
            let status = poll(&descriptor, 1, Int32(min(remaining * 1000, 20_000)))
            if status < 0, errno == EINTR { continue }
            guard status > 0, let command = readLine(strippingNewline: true) else {
                throw failure("Owned IPC closed or timed out")
            }
            return command
        }
    }

    static func holder(_ fixture: URL) throws {
        let shared = try configureStorage(fixture, scenario: nil)
        try ITorahStorageLock.withLock(name: migrationName) {
            let marker = bodyMarker(shared, "holder-entered")
            try Data("migration lock body entered\n".utf8).write(to: marker, options: .withoutOverwriting)
            try emit([
                "record": "holder-entered", "pid": getpid(), "name": migrationName,
                "sharedRoot": shared.path, "bodyMarker": marker.path
            ])
            guard try readCommand() == "RELEASE" else { throw failure("Expected owned RELEASE command") }
            try emit(["record": "holder-leaving-body", "pid": getpid(), "name": migrationName])
        }
        try emit(["record": "holder-released", "pid": getpid(), "name": migrationName])
    }

    static func challenger(_ fixture: URL) throws {
        let shared = try configureStorage(fixture, scenario: nil)
        try emit(["record": "challenger-ready", "pid": getpid(), "sharedRoot": shared.path])
        for ordinal in 0..<4 {
            let command = try readCommand()
            if command == "QUIT" {
                try emit(["record": "challenger-complete", "pid": getpid()])
                return
            }
            guard command == "TRY " + migrationName || command == "TRY " + databaseName else {
                throw failure("Only the two inspected production lock names are allowed")
            }
            let name = String(command.dropFirst(4))
            var result = runTry(shared, scenario: "attempt-" + String(ordinal), name: name)
            result["record"] = "challenger-attempt"
            result["ordinal"] = ordinal
            try emit(result)
        }
        throw failure("Owned challenger command limit exceeded")
    }
}

@main
private struct LockProbeMain {
    static func main() {
        #if !canImport(Darwin)
        // The Linux build is syntax/closure validation only. Never execute substitute locking.
        print("{\"record\":\"unsupported-platform\",\"platform\":\"non-Darwin\",\"darwinRuntimeExecuted\":false}")
        exit(77)
        #else
        do {
            let args = CommandLine.arguments
            guard args.count == 4 else { throw LockProbe.failure("Usage: LockProbe single|holder|challenger <fixture> <token>") }
            let fixture = try LockProbe.privateFixture(path: args[2], token: args[3])
            switch args[1] {
            case "single": try LockProbe.single(fixture)
            case "holder": try LockProbe.holder(fixture)
            case "challenger": try LockProbe.challenger(fixture)
            default: throw LockProbe.failure("Unknown probe mode")
            }
        } catch {
            try? LockProbe.emit([
                "record": "harness-error", "pid": getpid(),
                "error": LockProbe.errorRecord(error)
            ])
            exit(2)
        }
        #endif
    }
}
