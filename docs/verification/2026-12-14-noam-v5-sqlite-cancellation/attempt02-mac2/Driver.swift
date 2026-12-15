import Foundation
import Dispatch
import SQLite3

private struct FixtureFailure: Error, CustomStringConvertible {
    let description: String
}

private final class Probe: @unchecked Sendable {
    let started = DispatchSemaphore(value: 0)
    let release = DispatchSemaphore(value: 0)
    let finished = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    private var executions = 0
    private var nativeError: Int32 = 0

    func execute() { lock.lock(); executions += 1; lock.unlock() }
    func record(_ error: Int32) { lock.lock(); nativeError = error; lock.unlock() }
    var count: Int { lock.lock(); defer { lock.unlock() }; return executions }
    var error: Int32 { lock.lock(); defer { lock.unlock() }; return nativeError }
}

private func signal(_ semaphore: DispatchSemaphore, seconds: Double = 5) async -> Bool {
    await withCheckedContinuation { continuation in
        DispatchQueue.global().async {
            continuation.resume(returning: semaphore.wait(timeout: .now() + seconds) == .success)
        }
    }
}

private func requireSignal(_ semaphore: DispatchSemaphore) async throws {
    guard await signal(semaphore) else {
        throw FixtureFailure(description: "Owned coordination signal timed out")
    }
}

private func scalar(_ db: OpaquePointer, _ sql: String = "SELECT n FROM fixture") throws -> Int {
    let statement = try OtzariaSQLiteStatement(database: db, sql: sql)
    guard try statement.step() else { throw FixtureFailure(description: "Missing SQLite scalar") }
    let value = statement.columnInt(0)
    guard try !statement.step() else { throw FixtureFailure(description: "Unexpected second row") }
    return value
}

private let maximum = 2_000_000
private let expectedSum = maximum * (maximum + 1) / 2
private let longQuery = "WITH RECURSIVE counter(n) AS (SELECT 0 UNION ALL SELECT n + 1 FROM counter WHERE n < \(maximum)) SELECT sum(n) FROM counter"

private func slowSQL(_ db: OpaquePointer, probe: Probe) throws -> Int {
    // Observe entry into the real sqlite3_step. This trace callback does not
    // replace SQLite's progress handler or implement cancellation for the product.
    let traceResult = sqlite3_trace_v2(db, UInt32(SQLITE_TRACE_STMT), { mask, context, _, _ in
        guard mask == UInt32(SQLITE_TRACE_STMT), let context else { return 0 }
        Unmanaged<Probe>.fromOpaque(context).takeUnretainedValue().started.signal()
        return 0
    }, Unmanaged.passUnretained(probe).toOpaque())
    guard traceResult == SQLITE_OK else { throw FixtureFailure(description: "Trace registration failed") }
    defer { sqlite3_trace_v2(db, 0, nil, nil) }
    return try withExtendedLifetime(probe) {
        do { return try scalar(db, longQuery) }
        catch {
            probe.record(sqlite3_extended_errcode(db))
            throw error
        }
    }
}

private func isCancelled<T>(_ result: Result<T, Error>) -> Bool {
    if case .failure(let error) = result { return error is CancellationError }
    return false
}

private func value<T>(_ result: Result<T, Error>) -> T? {
    if case .success(let value) = result { return value }
    return nil
}

private func makeFixture(_ url: URL) throws {
    guard !FileManager.default.fileExists(atPath: url.path) else {
        throw FixtureFailure(description: "Refusing to replace a fixture")
    }
    var db: OpaquePointer?
    guard sqlite3_open_v2(url.path, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE, nil) == SQLITE_OK,
          let db else { throw FixtureFailure(description: "Create fixture") }
    defer { sqlite3_close(db) }
    guard sqlite3_exec(db, "CREATE TABLE fixture(n INTEGER NOT NULL); INSERT INTO fixture VALUES(7);", nil, nil, nil) == SQLITE_OK else {
        throw FixtureFailure(description: "Initialize fixture")
    }
}

@main private struct CancellationAcceptance {
    static func main() async {
        var checks: [[String: Any]] = []
        func check(_ name: String, _ passed: Bool, _ details: [String: Any] = [:]) {
            checks.append(["name": name, "passed": passed, "details": details])
        }
        do {
            guard CommandLine.arguments.count == 2 else { throw FixtureFailure(description: "Expected fresh fixture root") }
            let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
            guard !FileManager.default.fileExists(atPath: root.path) else { throw FixtureFailure(description: "Existing fixture root") }
            try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)

            func connection(_ name: String) throws -> OtzariaSQLiteConnection {
                let url = root.appendingPathComponent(name + ".sqlite")
                try makeFixture(url)
                return try OtzariaSQLiteConnection.openReadOnly(url: url)
            }

            // Successful reads and original database failures retain their semantics.
            let ordinary = try connection("ordinary")
            check("ordinary read", try await ordinary.read { try scalar($0) } == 7)
            do {
                _ = try await ordinary.read { try scalar($0, "SELECT n FROM missing_table") }
                check("original SQLite error survives", false)
            } catch {
                check("original SQLite error survives", error is OtzariaSQLiteError && !(error is CancellationError))
            }
            ordinary.close()
            do {
                _ = try await ordinary.read { try scalar($0) }
                check("closed connection refuses read", false)
            } catch {
                check("closed connection refuses read", error is OtzariaSQLiteError)
            }

            // Cancellation before invocation cannot run the caller's closure.
            let pre = try connection("pre")
            let preProbe = Probe()
            let preTask = Task.detached { () throws -> Int in
                withUnsafeCurrentTask { $0?.cancel() }
                return try await pre.read { db in preProbe.execute(); return try scalar(db) }
            }
            let preResult = await preTask.result
            check("pre-cancelled read throws CancellationError", isCancelled(preResult))
            check("pre-cancelled read never executes caller", preProbe.count == 0, ["executions": preProbe.count])
            check("pre-cancellation leaves connection usable", try await pre.read { try scalar($0) } == 7)
            pre.close()

            // The original serial owner remains blocked while a second caller
            // cancels. It must return without waiting and must never run later.
            let queued = try connection("queued")
            let ownerProbe = Probe()
            let owner = Task.detached {
                try await queued.read { db in
                    ownerProbe.started.signal()
                    guard ownerProbe.release.wait(timeout: .now() + 5) == .success else {
                        throw FixtureFailure(description: "Owner release timeout")
                    }
                    return try scalar(db)
                }
            }
            try await requireSignal(ownerProbe.started)
            let queuedProbe = Probe()
            let waiter = Task.detached {
                defer { queuedProbe.finished.signal() }
                queuedProbe.started.signal()
                return try await queued.read { db in queuedProbe.execute(); return try scalar(db) }
            }
            try await requireSignal(queuedProbe.started)
            // This short dispatch allowance is not an oracle. The held original
            // owner and completion-before-release are the behavioral observations.
            try await Task.sleep(for: .milliseconds(20))
            waiter.cancel()
            let returnedBeforeOwner = await signal(queuedProbe.finished, seconds: 0.5)
            check("queued cancellation returns before active owner releases", returnedBeforeOwner)
            ownerProbe.release.signal()
            let ownerResult = await owner.result
            let queuedResult = await waiter.result
            check("queued cancellation does not change active owner", value(ownerResult) == 7)
            check("queued caller receives CancellationError", isCancelled(queuedResult))
            check("cancelled queued closure never executes", queuedProbe.count == 0, ["executions": queuedProbe.count])
            check("queue remains usable after discarded read", try await queued.read { try scalar($0) } == 7)
            queued.close()

            // Cancellation of one queued request must not interrupt another
            // request's real running SQLite VM on the same connection.
            let shared = try connection("same-connection")
            let runningProbe = Probe()
            let running = Task.detached { try await shared.read { try slowSQL($0, probe: runningProbe) } }
            try await requireSignal(runningProbe.started)
            let otherProbe = Probe()
            let other = Task.detached {
                otherProbe.started.signal()
                return try await shared.read { db in otherProbe.execute(); return try scalar(db) }
            }
            try await requireSignal(otherProbe.started)
            other.cancel()
            let runningResult = await running.result
            let otherResult = await other.result
            check("queued cancellation never interrupts another running SQLite owner",
                  value(runningResult) == expectedSum, ["sqliteError": runningProbe.error])
            check("queued cancellation while SQLite is busy is retained", isCancelled(otherResult))
            check("queued cancelled SQL does not execute after real owner", otherProbe.count == 0)
            shared.close()

            // The cancellation reaches the exact admitted running SQLite query.
            let active = try connection("active")
            let activeProbe = Probe()
            let activeTask = Task.detached { try await active.read { try slowSQL($0, probe: activeProbe) } }
            try await requireSignal(activeProbe.started)
            let beganCancellation = ContinuousClock.now
            activeTask.cancel()
            let activeResult = await activeTask.result
            let cancelDuration = beganCancellation.duration(to: .now)
            check("running SQL receives CancellationError", isCancelled(activeResult),
                  ["duration": String(describing: cancelDuration)])
            check("running SQL actually reports SQLITE_INTERRUPT", activeProbe.error == SQLITE_INTERRUPT,
                  ["sqliteError": activeProbe.error])
            check("next read survives active cancellation", try await active.read { try scalar($0) } == 7)
            activeTask.cancel()
            check("late cancellation cannot interrupt later reads", try await active.read { try scalar($0) } == 7)
            active.close()

            // sqlite3_interrupt before sqlite3_step alone is insufficient. The
            // caller is cancelled after admission, but before starting its SQL.
            let delayed = try connection("before-sql")
            let delayedProbe = Probe()
            let delayedTask = Task.detached {
                try await delayed.read { db in
                    delayedProbe.started.signal()
                    guard delayedProbe.release.wait(timeout: .now() + 5) == .success else {
                        throw FixtureFailure(description: "Delayed SQL release timeout")
                    }
                    do { return try scalar(db, longQuery) }
                    catch { delayedProbe.record(sqlite3_extended_errcode(db)); throw error }
                }
            }
            try await requireSignal(delayedProbe.started)
            delayedTask.cancel()
            delayedProbe.release.signal()
            let delayedResult = await delayedTask.result
            check("cancellation before SQL remains CancellationError", isCancelled(delayedResult))
            check("cancellation before SQL interrupts its later SQLite work", delayedProbe.error == SQLITE_INTERRUPT,
                  ["sqliteError": delayedProbe.error])
            check("per-read progress handler is removed before successor", try await delayed.read { try scalar($0) } == 7)
            delayed.close()

            // A result completed by SQLite but not yet published must not escape
            // after this operation's cancellation.
            let publication = try connection("publication")
            let publicationProbe = Probe()
            let publicationTask = Task.detached {
                try await publication.read { db in
                    let result = try scalar(db)
                    publicationProbe.started.signal()
                    guard publicationProbe.release.wait(timeout: .now() + 5) == .success else {
                        throw FixtureFailure(description: "Publication release timeout")
                    }
                    return result
                }
            }
            try await requireSignal(publicationProbe.started)
            publicationTask.cancel()
            publicationProbe.release.signal()
            check("cancelled result is not published", isCancelled(await publicationTask.result))
            check("successor succeeds after cancelled publication", try await publication.read { try scalar($0) } == 7)
            publication.close()

            // Explicit close must stay serialized with cancellation cleanup. An
            // interrupt from the admitted reader cannot outlive the actual handle.
            let closing = try connection("cancel-close")
            let closingProbe = Probe()
            let closingTask = Task.detached {
                try await closing.read { try slowSQL($0, probe: closingProbe) }
            }
            try await requireSignal(closingProbe.started)
            let closeProbe = Probe()
            DispatchQueue.global().async {
                closeProbe.started.signal()
                closing.close()
                closeProbe.finished.signal()
            }
            try await requireSignal(closeProbe.started)
            closingTask.cancel()
            let closingResult = await closingTask.result
            check("concurrent close preserves CancellationError", isCancelled(closingResult))
            check("cancelled SQL is interrupted before close completes", closingProbe.error == SQLITE_INTERRUPT,
                  ["sqliteError": closingProbe.error])
            check("explicit close joins after cancellation", await signal(closeProbe.finished))
            do {
                _ = try await closing.read { try scalar($0) }
                check("read after cancel and close preserves closed error", false)
            } catch {
                check("read after cancel and close preserves closed error",
                      error is OtzariaSQLiteError && !(error is CancellationError))
            }

            let failed = checks.filter { !($0["passed"] as! Bool) }.count
            let result: [String: Any] = [
                "scope": "original Otzaria SQLite connection/statement/error; real owned SQLite fixtures",
                "checks": checks, "count": checks.count, "passed": checks.count - failed, "failed": failed,
                "fixtureErrors": 0, "sqliteVersion": String(cString: sqlite3_libversion()),
                "longQueryRows": maximum + 1
            ]
            let bytes = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
            FileHandle.standardOutput.write(bytes + Data([10]))
            exit(failed == 0 ? 0 : 1)
        } catch {
            let result: [String: Any] = ["fixtureErrors": 1, "error": String(describing: error), "checks": checks]
            let bytes = (try? JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])) ?? Data()
            FileHandle.standardOutput.write(bytes + Data([10]))
            exit(2)
        }
    }
}
