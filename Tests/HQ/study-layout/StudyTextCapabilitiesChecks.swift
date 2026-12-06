import Foundation
import SQLite3
import CryptoKit

private struct CapabilityCheckError: Error, CustomStringConvertible { let description: String }
private func require(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
    guard try value() else { throw CapabilityCheckError(description: message) }
}
private func sha(_ data: Data) -> String { SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined() }
private func json(_ value: Any) throws -> Data { try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]) }
private func write(_ value: Any, to path: URL) throws { try json(value).write(to: path, options: .withoutOverwriting) }
private let inventoryPrefix = "SELECT type, name, COALESCE(sql"

private final class NativeGate: @unchecked Sendable {
    private let lock = NSLock()
    private let releaseSignal = DispatchSemaphore(value: 0)
    private var didEnter = false
    private var didExpire = false
    private var continuation: CheckedContinuation<Bool, Never>?
    var expired: Bool { lock.withLock { didExpire } }

    func waitForEntry() async -> Bool {
        await withCheckedContinuation { continuation in
            let ready: Bool? = lock.withLock {
                if didExpire { return false }
                if didEnter { return true }
                self.continuation = continuation
                return nil
            }
            if let ready { continuation.resume(returning: ready) }
        }
    }
    // The wait belongs to an actual synchronous SQLite trace callback, never an async Task body.
    func enterSynchronously() {
        let waiter = lock.withLock {
            didEnter = true
            let waiter = continuation; continuation = nil
            return waiter
        }
        waiter?.resume(returning: true)
        if releaseSignal.wait(timeout: .now() + 5) == .timedOut { expire() }
    }
    func release() { releaseSignal.signal() }
    func expire() {
        let waiter = lock.withLock {
            didExpire = true
            let waiter = continuation; continuation = nil
            return waiter
        }
        waiter?.resume(returning: false)
        release()
    }
}

private final class NativeTrace: @unchecked Sendable {
    private let lock = NSLock()
    private var statements: [String: Int] = [:]
    private var gate: NativeGate?
    private var gatePrefix = ""
    private var gateOccurrence = 1
    private var matched = 0
    private var faultPrefix: String?
    private var faultMinimumInventories = 0
    private var interrupted = false

    var inventories: Int { lock.withLock { statements.filter { $0.key.hasPrefix(inventoryPrefix) }.values.reduce(0, +) } }
    func snapshot() -> [String: Int] { lock.withLock { statements } }
    func record(_ text: String) {
        let sql = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let blocked: NativeGate? = lock.withLock {
            statements[sql, default: 0] += 1
            let inventories = statements.filter { $0.key.hasPrefix(inventoryPrefix) }.values.reduce(0, +)
            if let faultPrefix, sql.hasPrefix(faultPrefix), inventories >= faultMinimumInventories { interrupted = true }
            if gate != nil && sql.hasPrefix(gatePrefix) {
                matched += 1
                if matched == gateOccurrence { return gate }
            }
            return nil
        }
        blocked?.enterSynchronously()
    }
    func arm(_ gate: NativeGate, prefix: String, occurrence: Int = 1) {
        lock.withLock { self.gate = gate; gatePrefix = prefix; gateOccurrence = occurrence; matched = 0 }
    }
    func disarm() { lock.withLock { gate = nil } }
    func fault(prefix: String?, afterInventories: Int = 0) {
        lock.withLock { faultPrefix = prefix; faultMinimumInventories = afterInventories; interrupted = false }
    }
    func shouldInterrupt() -> Int32 { lock.withLock { interrupted ? 1 : 0 } }
    func attach(_ database: SQLiteDatabase) throws {
        let pointer = Unmanaged.passUnretained(self).toOpaque()
        try require(sqlite3_trace_v2(database.dbPointer, UInt32(SQLITE_TRACE_STMT), capabilityTrace, pointer) == SQLITE_OK, "Actual SQLite trace attachment failed")
    }
    func enableProgressFault(_ database: SQLiteDatabase) {
        sqlite3_progress_handler(database.dbPointer, 1, capabilityProgress, Unmanaged.passUnretained(self).toOpaque())
    }
    func clearProgressFault(_ database: SQLiteDatabase) {
        sqlite3_progress_handler(database.dbPointer, 0, nil, nil); fault(prefix: nil)
    }
    func detach(_ database: SQLiteDatabase) {
        clearProgressFault(database); sqlite3_trace_v2(database.dbPointer, 0, nil, nil); disarm()
    }
}
private let capabilityTrace: @convention(c) (UInt32, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?, UnsafeMutableRawPointer?) -> Int32 = {
    kind, context, statement, _ in
    if kind == UInt32(SQLITE_TRACE_STMT), let context, let statement, let sql = sqlite3_sql(OpaquePointer(statement)) {
        Unmanaged<NativeTrace>.fromOpaque(context).takeUnretainedValue().record(String(cString: sql))
    }
    return 0
}
private let capabilityProgress: @convention(c) (UnsafeMutableRawPointer?) -> Int32 = { context in
    guard let context else { return 0 }
    return Unmanaged<NativeTrace>.fromOpaque(context).takeUnretainedValue().shouldInterrupt()
}

private struct ExpectedSegment: Codable, Equatable, Sendable {
    let locator: String
    let heRef: String?
    let primaryUTF8Bytes: Int
    let primaryUTF16: Int
    let primarySHA256: String
    let canonicalSHA256: String
}
private struct Request: Codable, Sendable {
    let bookID: Int
    let lineIndices: [Int]
    let expected: [ExpectedSegment]
}
private struct Workload: Decodable, Sendable {
    let bookID: Int
    let completeGraphLinks: Int
    let requests: [Request]
}
private struct Inputs: Decodable, Sendable { let workloads: [Workload] }

private func text(_ bridge: OtzariaMaktabahBridge) throws -> String {
    let rows = try bridge.fetchStudyText(bookID: 7, lineIndices: [0])
    try require(rows.count == 1 && rows[0].lineIndex == 0, "Actual fixture text identity changed")
    return rows[0].content
}
private func fixture(_ directory: URL, _ name: String, split: Bool = false, body: String = "original") throws
    -> (writer: SQLiteDatabase, reader: SQLiteDatabase, bridge: OtzariaMaktabahBridge) {
    let path = directory.appendingPathComponent(name + ".sqlite").path
    let writer = try SQLiteDatabase(path: path)
    let journal = try writer.fetch(query: "PRAGMA journal_mode=WAL") { $0.string(at: 0) }
    try require((journal.first ?? nil) == "wal", "Owned mutation controls require actual SQLite WAL mode")
    try writer.execute(query: "CREATE TABLE db_meta(key TEXT, value TEXT)")
    try writer.execute(query: "INSERT INTO db_meta VALUES('revision','original')")
    try writer.execute(query: split
        ? "CREATE TABLE line(id INTEGER PRIMARY KEY, bookId INTEGER, lineIndex INTEGER, heRef TEXT)"
        : "CREATE TABLE line(id INTEGER PRIMARY KEY, bookId INTEGER, lineIndex INTEGER, heRef TEXT, content TEXT)")
    if split {
        try writer.execute(query: "CREATE TABLE line_content(id INTEGER PRIMARY KEY, content TEXT)")
        try writer.execute(query: "INSERT INTO line VALUES(1,7,0,'actual')")
        try writer.execute(query: "INSERT INTO line_content VALUES(1,?)", parameters: [body])
    } else {
        try writer.execute(query: "INSERT INTO line VALUES(1,7,0,'actual',?)", parameters: [body])
    }
    let reader = try SQLiteDatabase(path: path, flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX)
    try require(sqlite3_db_readonly(reader.dbPointer, "main") == 1, "Fixture must use a real read-only main connection")
    return (writer, reader, OtzariaMaktabahBridge(database: reader))
}
private func split(_ writer: SQLiteDatabase, body: String) throws {
    try writer.transaction {
        try writer.execute(query: "ALTER TABLE line RENAME TO prior_line")
        try writer.execute(query: "CREATE TABLE line(id INTEGER PRIMARY KEY, bookId INTEGER, lineIndex INTEGER, heRef TEXT)")
        try writer.execute(query: "CREATE TABLE line_content(id INTEGER PRIMARY KEY, content TEXT)")
        try writer.execute(query: "INSERT INTO line SELECT id,bookId,lineIndex,heRef FROM prior_line")
        try writer.execute(query: "INSERT INTO line_content VALUES(1,?)", parameters: [body])
        try writer.execute(query: "DROP TABLE prior_line")
        try writer.execute(query: "UPDATE db_meta SET value='changed' WHERE key='revision'")
    }
}

@main struct StudyTextCapabilitiesChecks {
    @MainActor private static var controls: [[String: Any]] = []
    @MainActor private static func check(_ name: String, _ passed: Bool, optimization: Bool = false, details: [String: Any] = [:]) throws {
        controls.append(["name": name, "passed": passed, "optimization": optimization, "details": details])
        if !passed && !optimization { throw CapabilityCheckError(description: name) }
    }

    @MainActor private static func gatedRead(
        _ bridge: OtzariaMaktabahBridge, trace: NativeTrace, prefix: String, occurrence: Int = 1,
        action: (Task<String, Error>, NativeGate) async throws -> Void
    ) async throws -> Result<String, Error> {
        let gate = NativeGate()
        trace.arm(gate, prefix: prefix, occurrence: occurrence)
        let worker = Task.detached { try text(bridge) }
        let watchdog = DispatchWorkItem { gate.expire() }
        DispatchQueue.global().asyncAfter(deadline: .now() + 5, execute: watchdog)
        defer { watchdog.cancel(); gate.release(); trace.disarm() }
        guard await gate.waitForEntry() else {
            worker.cancel(); gate.release(); _ = await worker.result
            throw CapabilityCheckError(description: "Actual SQLite gate was not reached before the owned watchdog")
        }
        do { try await action(worker, gate) }
        catch { worker.cancel(); gate.release(); _ = await worker.result; throw error }
        gate.release()
        return await worker.result
    }

    @MainActor private static func lifecycle(_ out: URL) async throws {
        let ordinary = try fixture(out, "ordinary")
        let trace = NativeTrace(); try trace.attach(ordinary.reader); defer { trace.detach(ordinary.reader) }
        try require(try text(ordinary.bridge) == "original", "Original read failed")
        let first = trace.inventories
        try require(try text(ordinary.bridge) == "original", "Warm read changed original data")
        let warmReuse = trace.inventories == first
        try check("warm read-only capability reuse", warmReuse, optimization: true,
            details: ["firstInventories": first, "afterWarm": trace.inventories])
        try split(ordinary.writer, body: "external split")
        try check("external WAL schema and metadata commit updates original projection", try text(ordinary.bridge) == "external split")
        let beforeData = trace.inventories
        try ordinary.writer.execute(query: "UPDATE line_content SET content='external data'")
        try check("external WAL data commit invalidates snapshot", try text(ordinary.bridge) == "external data" && trace.inventories == beforeData + 1)

        let hit = try fixture(out, "hit")
        let hitTrace = NativeTrace(); try hitTrace.attach(hit.reader); defer { hitTrace.detach(hit.reader) }
        _ = try text(hit.bridge)
        // Both variants perform the same external commit during an actual call.
        // An uncached baseline pauses at its inventory; the cached candidate
        // pauses after its initial main cookies, immediately before lookup.
        let hitPrefix = warmReuse ? "PRAGMA temp.schema_version" : inventoryPrefix
        let hitResult = try await gatedRead(hit.bridge, trace: hitTrace, prefix: hitPrefix) { _, _ in
            try split(hit.writer, body: "changed during lookup")
        }
        try check("WAL commit between initial version read and hot lookup cannot return stale projection",
            try hitResult.get() == "changed during lookup", details: ["actualGatePrefix": hitPrefix])

        let temp = try fixture(out, "temporary", split: true, body: "main split")
        let tempTrace = NativeTrace(); try tempTrace.attach(temp.reader); defer { tempTrace.detach(temp.reader) }
        try require(try text(temp.bridge) == "main split", "Initial split fixture failed")
        try temp.reader.execute(query: "CREATE TEMP TABLE line(id INTEGER PRIMARY KEY, bookId INTEGER, lineIndex INTEGER, heRef TEXT, content TEXT)")
        try temp.reader.execute(query: "INSERT INTO temp.line VALUES(1,7,0,'temporary','TEMP text')")
        try check("read-only main with TEMP shadow keeps original unqualified projection", try text(temp.bridge) == "TEMP text")
        let beforeTempData = tempTrace.inventories
        try temp.reader.execute(query: "UPDATE temp.line SET content='TEMP changed'")
        try check("same-connection TEMP data mutation invalidates capabilities", try text(temp.bridge) == "TEMP changed" && tempTrace.inventories == beforeTempData + 1)
        try temp.reader.execute(query: "DROP TABLE temp.line")
        try check("dropping TEMP shadow restores original main projection", try text(temp.bridge) == "main split")

        let mutableTrace = NativeTrace(); try mutableTrace.attach(ordinary.writer); defer { mutableTrace.detach(ordinary.writer) }
        let mutable = OtzariaMaktabahBridge(database: ordinary.writer)
        _ = try text(mutable); _ = try text(mutable)
        try check("writable main connection preserves original uncached behavior", mutableTrace.inventories == 2)

        let cancelled = try fixture(out, "cancelled")
        let cancelTrace = NativeTrace(); try cancelTrace.attach(cancelled.reader); defer { cancelTrace.detach(cancelled.reader) }
        let cancelResult = try await gatedRead(cancelled.bridge, trace: cancelTrace, prefix: inventoryPrefix) { task, _ in task.cancel() }
        let cancelledAsExpected: Bool
        switch cancelResult { case .failure(let error): cancelledAsExpected = error is CancellationError; case .success: cancelledAsExpected = false }
        let beforeRetry = cancelTrace.inventories
        try check("cancelled cold reconstruction is not published", cancelledAsExpected
            && (try text(cancelled.bridge)) == "original" && cancelTrace.inventories == beforeRetry + 1)

        let hotCancelPrefix = warmReuse ? "PRAGMA temp.schema_version" : inventoryPrefix
        let hotCancelOccurrence = warmReuse ? 2 : 1
        let hotCancel = try await gatedRead(cancelled.bridge, trace: cancelTrace, prefix: hotCancelPrefix, occurrence: hotCancelOccurrence) { task, _ in task.cancel() }
        let hitCancelled: Bool
        switch hotCancel { case .failure(let error): hitCancelled = error is CancellationError; case .success: hitCancelled = false }
        try check("cancellation during a warm capability read is delivered", hitCancelled && (try text(cancelled.bridge)) == "original")

        for phase in ["before", "after"] {
            let failed = try fixture(out, "failure-" + phase)
            let failedTrace = NativeTrace(); try failedTrace.attach(failed.reader); defer { failedTrace.detach(failed.reader) }
            let prefix = warmReuse ? (phase == "before" ? "PRAGMA main.schema_version" : "PRAGMA main.data_version")
                : (phase == "before" ? inventoryPrefix : "SELECT 1 FROM sqlite_master")
            failedTrace.fault(prefix: prefix, afterInventories: phase == "after" ? 1 : 0)
            failedTrace.enableProgressFault(failed.reader)
            var threw = false
            do { _ = try text(failed.bridge) } catch { threw = true }
            failedTrace.clearProgressFault(failed.reader)
            let before = failedTrace.inventories
            let retried = try text(failed.bridge)
            try check("actual SQLite failure \(phase) construction leaves no reusable failed snapshot",
                threw && retried == "original" && failedTrace.inventories == before + 1,
                details: ["faultSQLPrefix": prefix])
        }

        let cold = try fixture(out, "cold-drift")
        let coldTrace = NativeTrace(); try coldTrace.attach(cold.reader); defer { coldTrace.detach(cold.reader) }
        let other = try fixture(out, "parallel-owner", split: true, body: "other owner")
        let coldResult = try await gatedRead(cold.bridge, trace: coldTrace, prefix: inventoryPrefix) { _, gate in
            try split(cold.writer, body: "cold changed")
            let otherRead = Task.detached { try text(other.bridge) }
            let actual = try await otherRead.value
            try require(!gate.expired && actual == "other owner", "A cache mutex was held during another connection's SQL")
        }
        try check("cold snapshot drift retries without retaining SQL mutex or stale projection",
            try coldResult.get() == "cold changed" && (!warmReuse || coldTrace.inventories == 2),
            details: ["actualColdInventories": coldTrace.inventories])

        var owners: [(SQLiteDatabase, OtzariaMaktabahBridge, NativeTrace)] = []
        for index in 0..<5 {
            let item = try fixture(out, "bounded-\(index)", body: "owner \(index)")
            let observation = NativeTrace(); try observation.attach(item.reader)
            try require(try text(item.bridge) == "owner \(index)", "Connection identity was aliased")
            owners.append((item.reader, item.bridge, observation))
        }
        defer { owners.forEach { $0.2.detach($0.0) } }
        let beforeOldest = owners[0].2.inventories
        try check("bounded owner entries evict and reload original data", try text(owners[0].1) == "owner 0" && owners[0].2.inventories == beforeOldest + 1)


        let large = try fixture(out, "cost-bound")
        try large.writer.execute(query: "UPDATE db_meta SET value=?", parameters: [String(repeating: "x", count: 1_024 * 1_024)])
        let largeTrace = NativeTrace(); try largeTrace.attach(large.reader); defer { largeTrace.detach(large.reader) }
        _ = try text(large.bridge); _ = try text(large.bridge)
        try check("oversized capability metadata is read correctly without retention", largeTrace.inventories == 2)

        weak var released: SQLiteDatabase?
        do {
            var reader: SQLiteDatabase? = try SQLiteDatabase(path: out.appendingPathComponent("bounded-4.sqlite").path,
                flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX)
            released = reader
            var bridge: OtzariaMaktabahBridge? = OtzariaMaktabahBridge(database: reader!)
            _ = try text(bridge!)
            bridge = nil; reader = nil
        }
        try check("capability cache does not retain actual SQLite owner or file lifetime", released == nil)

        // Simultaneous first reads may duplicate reconstruction, but each uses
        // its original independent decoder and only a current snapshot is retained.
        let parallel = try fixture(out, "parallel", split: true)
        let parallelTrace = NativeTrace(); try parallelTrace.attach(parallel.reader); defer { parallelTrace.detach(parallel.reader) }
        let values = try await withThrowingTaskGroup(of: String.self) { group in
            for _ in 0..<6 { group.addTask { try text(parallel.bridge) } }
            var values: [String] = []
            for try await value in group { values.append(value) }
            return values
        }
        let coldCount = parallelTrace.inventories
        _ = try text(parallel.bridge)
        try check("parallel cold reads preserve independent decoder results", values == Array(repeating: "original", count: 6),
            details: ["observedDuplicateColdInventories": coldCount])
        try check("parallel completed snapshot is reused", parallelTrace.inventories == coldCount, optimization: true,
            details: ["coldInventories": coldCount, "afterWarm": parallelTrace.inventories])
        try write(["ordinary": trace.snapshot(), "hit": hitTrace.snapshot(), "temporary": tempTrace.snapshot(),
            "cancelled": cancelTrace.snapshot(), "coldDrift": coldTrace.snapshot(), "parallel": parallelTrace.snapshot()],
            to: out.appendingPathComponent("CONTROL-SQL.json"))
    }

    @MainActor private static func benchmark(_ input: Inputs, uri: String, out: URL) throws -> [[String: Any]] {
        try require(input.workloads.map(\.completeGraphLinks) == [100, 500, 2006]
            && input.workloads.map { $0.requests.count } == [99, 456, 1860], "Original unique complete target requests changed")
        var samples: [[String: Any]] = []
        for sample in 0..<3 {
            let database = try SQLiteDatabase(path: uri, flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_URI | SQLITE_OPEN_FULLMUTEX, queryOnly: true)
            let bridge = OtzariaMaktabahBridge(database: database)
            let trace = NativeTrace(); try trace.attach(database); defer { trace.detach(database) }
            var actualRecords: [[String: Any]] = []
            let start = Date()
            for workload in input.workloads {
                for request in workload.requests {
                    let rows = try bridge.fetchStudyText(bookID: request.bookID, lineIndices: request.lineIndices)
                    try require(rows.map(\.lineIndex) == request.lineIndices, "Original complete target span changed")
                    let actual = rows.map { row -> ExpectedSegment in
                        let segment = OtzariaInspectorDocumentMapper.studySegment(bookID: request.bookID,
                            lineIndex: row.lineIndex, heRef: row.heRef, content: row.content)
                        return ExpectedSegment(locator: segment.locator.persistenceKey, heRef: segment.heRef,
                            primaryUTF8Bytes: segment.primaryText.utf8.count, primaryUTF16: segment.primaryText.utf16.count,
                            primarySHA256: sha(Data(segment.primaryText.utf8)),
                            canonicalSHA256: sha(Data(segment.primaryText.readerPlainText.utf8)))
                    }
                    try require(actual == request.expected, "Original native complete-text oracle changed")
                    actualRecords.append(["bookID": request.bookID, "lineIndices": request.lineIndices,
                        "segments": try JSONSerialization.jsonObject(with: JSONEncoder().encode(actual))])
                }
            }
            let seconds = Date().timeIntervalSince(start)
            let proof = try json(actualRecords)
            let statements = trace.snapshot()
            if sample == 0 { try proof.write(to: out.appendingPathComponent("TEXT-PROOF.json"), options: .withoutOverwriting) }
            try write(statements, to: out.appendingPathComponent("BENCH-SQL-\(sample).json"))
            samples.append(["sample": sample, "seconds": seconds, "requests": actualRecords.count,
                "completeTextProofSHA256": sha(proof), "schemaInventories": trace.inventories,
                "statementExecutions": statements.values.reduce(0, +)])
        }
        try check("all complete native v40 target bodies match original retained oracle",
            Set(samples.compactMap { $0["completeTextProofSHA256"] as? String }).count == 1)
        return samples
    }

    @MainActor static func main() async {
        do {
            try require(CommandLine.arguments.count == 4, "Require original target input, immutable corpus URI and fresh output")
            let input = try JSONDecoder().decode(Inputs.self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
            let uri = CommandLine.arguments[2]
            try require(uri.hasPrefix("file:") && uri.contains("mode=ro") && uri.contains("immutable=1"), "Original immutable corpus URI is required")
            let out = URL(fileURLWithPath: CommandLine.arguments[3], isDirectory: true)
            let samples = try benchmark(input, uri: uri, out: out)
            let fixtures = out.appendingPathComponent("owned-sqlite-controls", isDirectory: true)
            try FileManager.default.createDirectory(at: fixtures, withIntermediateDirectories: false)
            try await lifecycle(fixtures)
            let times = samples.compactMap { $0["seconds"] as? Double }.sorted()
            let result: [String: Any] = ["status": "OBSERVED", "controls": controls, "samples": samples,
                "medianSeconds": times[times.count / 2], "failedControls": controls.filter { $0["passed"] as? Bool != true }.count,
                "scope": "original fetchStudyText and real owned SQLite lifecycle controls only",
                "fullV40GraphSuiteRerun": false, "nativeUIExecuted": false, "performanceAcceptance": false]
            try write(result, to: out.appendingPathComponent("OBSERVATION.json"))
            print(String(decoding: try json(result), as: UTF8.self))
        } catch {
            let result: [String: Any] = ["status": "ERROR", "error": String(describing: error), "controls": controls]
            print(String(decoding: (try? json(result)) ?? Data(), as: UTF8.self))
            exit(1)
        }
    }
}
