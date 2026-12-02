import Foundation
import SQLite3

private struct CheckFailure: Error, CustomStringConvertible {
    let description: String
}
private func require(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
    if try value() == false { throw CheckFailure(description: message) }
}
private final class ConnectionOwner: @unchecked Sendable {
    private let lock = NSLock()
    private var connection: OtzariaSQLiteConnection?
    init(_ connection: OtzariaSQLiteConnection) { self.connection = connection }
    func borrow() throws -> OtzariaSQLiteConnection {
        try lock.withLock {
            guard let connection else { throw CheckFailure(description: "Owner was already released") }
            return connection
        }
    }
    func release() { lock.withLock { connection = nil } }
}
private final class WeakConnection: @unchecked Sendable {
    private weak var connection: OtzariaSQLiteConnection?
    init(_ connection: OtzariaSQLiteConnection) { self.connection = connection }
    var isAlive: Bool { connection != nil }
}
private final class Trace: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String] = []
    func append(_ value: String) { lock.withLock { values.append(value) } }
    func snapshot() -> [String] { lock.withLock { values } }
}

// Test-only access to the actual original queue, following the existing HQ
// SQLite private-lock inspection style. No production hook or replacement
// queue is used. The noninlined constructor leaves only ConnectionOwner strong.
@inline(never)
private func makeOwner(_ url: URL) throws -> (ConnectionOwner, WeakConnection, DispatchQueue) {
    let connection = try OtzariaSQLiteConnection.openReadOnly(url: url)
    guard let queue = Mirror(reflecting: connection).children
        .first(where: { $0.label == "queue" })?.value as? DispatchQueue else {
        throw CheckFailure(description: "Original connection queue was not found")
    }
    return (ConnectionOwner(connection), WeakConnection(connection), queue)
}

private func createFixture(_ url: URL) throws {
    try require(!FileManager.default.fileExists(atPath: url.path), "Fixture already exists")
    var db: OpaquePointer?
    guard sqlite3_open(url.path, &db) == SQLITE_OK, let db else {
        throw CheckFailure(description: "Fixture open failed")
    }
    defer { sqlite3_close(db) }
    try require(sqlite3_exec(db,
        "CREATE TABLE sample(value TEXT NOT NULL); INSERT INTO sample VALUES('שלום');",
        nil, nil, nil) == SQLITE_OK, "Fixture SQL failed")
}
private func readValue(_ db: OpaquePointer) throws -> String {
    var statement: OpaquePointer?
    guard sqlite3_prepare_v2(db, "SELECT value FROM sample", -1, &statement, nil) == SQLITE_OK,
          let statement else { throw CheckFailure(description: "Original read SQL did not prepare") }
    defer { sqlite3_finalize(statement) }
    try require(sqlite3_step(statement) == SQLITE_ROW, "Original read did not return its row")
    guard let text = sqlite3_column_text(statement, 0) else {
        throw CheckFailure(description: "Original read returned NULL")
    }
    return String(cString: text)
}
private func openDescriptors(_ url: URL) throws -> Int {
#if os(Linux)
    // A unique owned fixture gives a concrete closed-handle oracle without
    // dereferencing a freed SQLite pointer or substituting sqlite3_close.
    return try FileManager.default.contentsOfDirectory(atPath: "/proc/self/fd").reduce(0) {
        count, name in
        let target = try? FileManager.default.destinationOfSymbolicLink(atPath: "/proc/self/fd/" + name)
        return count + (target == url.path ? 1 : 0)
    }
#else
    throw CheckFailure(description: "This focused descriptor oracle is Linux-only; no Apple credit")
#endif
}
private func waitForSignal(_ signal: DispatchSemaphore, deadline: DispatchTime) async -> Bool {
    await withCheckedContinuation { continuation in
        DispatchQueue.global(qos: .userInitiated).async {
            continuation.resume(returning: signal.wait(timeout: deadline) == .success)
        }
    }
}

private func sameQueueDeinit(_ url: URL) throws {
    let (owner, weak, originalQueue) = try makeOwner(url)
    try require(weak.isAlive, "Original connection is not live")
    try require(try openDescriptors(url) > 0, "Actual SQLite file was not opened")
    // Exactly one final release on the real private queue. The unchanged
    // production source traps here in its deinit -> close -> queue.sync.
    originalQueue.sync { owner.release() }
    try require(!weak.isAlive, "Connection was retained after its last owner released")
    try require(try openDescriptors(url) == 0, "Destructor leaked the actual SQLite file")
}
private func offQueueDeinit(_ url: URL) throws {
    let (owner, weak, _) = try makeOwner(url)
    try require(try openDescriptors(url) > 0, "Actual SQLite file was not opened")
    owner.release()
    try require(!weak.isAlive, "Off-queue destruction retained the connection")
    try require(try openDescriptors(url) == 0, "Off-queue destruction leaked the handle")
}
private func heldReadLifetime(_ url: URL) async throws {
    let (owner, weak, originalQueue) = try makeOwner(url)
    let entered = DispatchSemaphore(value: 0)
    let releaseRead = DispatchSemaphore(value: 0)
    let read = Task.detached {
        try await owner.borrow().read { db in
            entered.signal()
            try require(releaseRead.wait(timeout: .now() + 5) == .success, "Held read deadline")
            return try readValue(db)
        }
    }
    guard await waitForSignal(entered, deadline: .now() + 5) else {
        releaseRead.signal()
        _ = try? await read.value
        throw CheckFailure(description: "Actual original read did not enter")
    }
    owner.release()
    let retainedDuringRead = weak.isAlive
    let handleWasOpen = try openDescriptors(url) > 0
    releaseRead.signal()
    let value = try await read.value
    originalQueue.sync {}
    try require(retainedDuringRead, "Last external release destroyed an active reader")
    try require(handleWasOpen, "Active reader's SQLite handle closed early")
    try require(value == "שלום", "Actual read failed after external owner release")
    try require(!weak.isAlive, "Joined read leaked its final strong owner")
    try require(try openDescriptors(url) == 0, "Joined read leaked its SQLite handle")
}
private func explicitCloseSerialization(_ url: URL) async throws {
    let (owner, _, originalQueue) = try makeOwner(url)
    let connection = try owner.borrow()
    let entered = DispatchSemaphore(value: 0)
    let releaseRead = DispatchSemaphore(value: 0)
    let closeStarted = DispatchSemaphore(value: 0)
    let closeFinished = DispatchSemaphore(value: 0)
    let trace = Trace()
    let read = Task.detached {
        try await connection.read { db in
            trace.append("read-enter")
            entered.signal()
            try require(releaseRead.wait(timeout: .now() + 5) == .success, "Close/read barrier deadline")
            let result = try readValue(db)
            trace.append("read-leave")
            return result
        }
    }
    guard await waitForSignal(entered, deadline: .now() + 5) else {
        releaseRead.signal()
        _ = try? await read.value
        throw CheckFailure(description: "Actual original read did not enter")
    }
    DispatchQueue.global(qos: .userInitiated).async {
        trace.append("close-start")
        closeStarted.signal()
        connection.close()
        trace.append("close-finished")
        closeFinished.signal()
    }
    let started = await waitForSignal(closeStarted, deadline: .now() + 5)
    let closedBeforeReadReleased = trace.snapshot().contains("close-finished")
    releaseRead.signal()
    let value = try await read.value
    let finished = await waitForSignal(closeFinished, deadline: .now() + 5)
    try require(started && finished, "Explicit close did not join")
    try require(!closedBeforeReadReleased, "Explicit close bypassed the active original read")
    try require(value == "שלום", "Explicit close broke the in-flight original read")
    let events = trace.snapshot()
    guard let readLeft = events.firstIndex(of: "read-leave"),
          let closed = events.firstIndex(of: "close-finished") else {
        throw CheckFailure(description: "Original close/read event evidence incomplete")
    }
    try require(readLeft < closed, "Explicit close finished before original read released the queue")
    try require(try openDescriptors(url) == 0, "Explicit close leaked its SQLite handle")
    connection.close() // Existing idempotence must remain intact.
    do {
        _ = try await connection.read { try readValue($0) }
        throw CheckFailure(description: "Read after explicit close returned data")
    } catch OtzariaSQLiteError.databaseClosed {
        // The actual original error is required; arbitrary failures do not pass.
    }
    originalQueue.sync {}
    owner.release()
}

@main
private enum OtzariaSQLiteLifetimeAcceptance {
    static func main() async {
        do {
            try require(CommandLine.arguments.count == 3, "Expected CASE and owned fixture path")
            let name = CommandLine.arguments[1]
            let fixture = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL
            try createFixture(fixture)
            switch name {
            case "same-queue-deinit": try sameQueueDeinit(fixture)
            case "off-queue-deinit": try offQueueDeinit(fixture)
            case "held-read-lifetime": try await heldReadLifetime(fixture)
            case "explicit-close-serialization": try await explicitCloseSerialization(fixture)
            default: throw CheckFailure(description: "Unknown exact case")
            }
            let output: [String: String] = ["case": name, "status": "PASS", "scope": "actual-original-SQLite-Linux"]
            let data = try JSONSerialization.data(withJSONObject: output, options: [.sortedKeys])
            FileHandle.standardOutput.write(data + Data([10]))
        } catch {
            FileHandle.standardError.write(Data(("FAIL: \(error)\n").utf8))
            exit(1)
        }
    }
}
