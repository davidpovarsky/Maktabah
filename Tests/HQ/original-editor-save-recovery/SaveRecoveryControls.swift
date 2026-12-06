import Foundation
import Combine
import SQLite3

// New recovery controls only. LocalFixture is the unchanged retained fixture
// prefix from LocalAnnotationEditorAcceptance.swift; none of its 43 accepted
// cases is selected or replayed. Native capture is an explicit opaque boundary.
typealias RecoveryAttempt = AnnotationOriginalEditorSaveAttempt<AnnotationLocalEditorIntent, AnnotationLocalEditorOutcome>

@MainActor
final class RecoveryGate<Value: Sendable> {
    private var continuation: CheckedContinuation<Value, Never>?
    private var entered = false
    private var observers: [CheckedContinuation<Void, Never>] = []
    func wait() async -> Value {
        entered = true
        let waiting = observers
        observers.removeAll()
        waiting.forEach { $0.resume() }
        return await withCheckedContinuation { continuation = $0 }
    }
    func waitUntilEntered() async {
        if entered { return }
        await withCheckedContinuation { observers.append($0) }
    }
    func resume(_ value: Value) {
        let next = continuation
        continuation = nil
        precondition(next != nil)
        next!.resume(returning: value)
    }
}

private struct RecoveryBoundaryFailure: Error {}

@MainActor
final class SaveRecoveryCases {
    struct Row: Codable { let name: String; let status: String; let error: String? }
    let root: URL
    var rows: [Row] = []
    var assertions = 0
    init(root: URL) { self.root = root }

    func expect(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
        assertions += 1
        guard try value() else { throw LocalCheckFailure(message) }
    }
    func run(_ name: String, _ work: @MainActor () async throws -> Void) async {
        do {
            try await work()
            rows.append(.init(name: name, status: "PASS", error: nil))
            print("PASS \(name)")
        } catch {
            rows.append(.init(name: name, status: "FAIL", error: String(describing: error)))
            print("FAIL \(name): \(error)")
        }
    }
    func fixture(_ name: String) throws -> LocalFixture { try .init(root: root, name: name) }

    func bytes(_ suffix: String = "original") -> Data {
        Data((0..<8192).map { UInt8(truncatingIfNeeded: $0) })
            + Data("opaque rich body; attachments; שלום; \(suffix)".utf8)
    }
    func intent(_ session: AnnotationLocalEditorSession,
                snapshot: AnnotationLocalEditorSnapshot, suffix: String = "original",
                mutation: UUID = UUID()) throws -> AnnotationLocalEditorIntent {
        try session.prepareSave(snapshot: snapshot, mutationID: mutation,
            body: .init(format: fixtureFormat.identifier, formatVersion: fixtureFormat.version, bytes: bytes(suffix)),
            textPreview: "תצוגה משנית \(suffix)", editorRevision: "opaque-original-\(suffix)")
    }
    func receipt(_ outcome: AnnotationLocalEditorOutcome) -> AnnotationExchangeCommit {
        switch outcome {
        case .committed(let saved): return saved.receipt
        case .completedWithoutOwnership(let receipt): return receipt
        }
    }
    func retainedExactly(_ actual: AnnotationLocalEditorIntent?, _ expected: AnnotationLocalEditorIntent) throws {
        try expect(actual?.mutationID == expected.mutationID, "mutation ID changed")
        try expect(actual?.intentDigest == expected.intentDigest, "intent digest changed")
        try expect(actual?.snapshot.sessionID == expected.snapshot.sessionID, "captured session changed")
        try expect(actual?.snapshot.databaseURL == expected.snapshot.databaseURL, "captured database changed")
        try expect(actual?.snapshot.source == expected.snapshot.source, "source witness changed")
        try expect(actual?.snapshot.revision == expected.snapshot.revision, "expected revision changed")
        try expect(actual?.body.bytes == expected.body.bytes, "opaque rich/attachment bytes changed")
        try expect(actual?.textPreview.utf8.elementsEqual(expected.textPreview.utf8) == true, "secondary preview changed")
        try expect(actual?.editorRevision == expected.editorRevision, "original archive witness changed")
    }
    func busy() -> SQLiteError { .executionFailed(String(cString: sqlite3_errstr(SQLITE_BUSY))) }
    func ioFailure() -> SQLiteError { .executionFailed(String(cString: sqlite3_errstr(SQLITE_IOERR))) }

    func execute() async {
        await run("actual_sqlite_busy_retains_one_capture_and_retries_original_intent") {
            let f = try fixture("actual-busy")
            let s = try f.session()
            let prepared = try intent(s, snapshot: await s.read())
            let before = try f.databaseImage()
            let attempt = RecoveryAttempt()
            var captures = 0
            var writer: OpaquePointer?
            try expect(sqlite3_open_v2(prepared.snapshot.databaseURL.path, &writer,
                SQLITE_OPEN_READWRITE | SQLITE_OPEN_FULLMUTEX, nil) == SQLITE_OK, "fixture second writer")
            defer {
                if let writer {
                    sqlite3_exec(writer, "ROLLBACK;", nil, nil, nil)
                    sqlite3_close(writer)
                }
            }
            try expect(sqlite3_exec(writer, "BEGIN IMMEDIATE;", nil, nil, nil) == SQLITE_OK, "real writer lock")
            // Only this owned failure fixture changes its wait duration. No
            // production timeout, accepted workload or guard is changed.
            sqlite3_busy_timeout(f.db.dbPointer, 20)
            do {
                _ = try await attempt.perform(preparing: { captures += 1; return prepared },
                    committing: { try await s.save($0) })
                throw LocalCheckFailure("real SQLite contention unexpectedly committed")
            } catch let error as SQLiteError {
                try expect(AnnotationOriginalEditorSaveFailure.isRetryable(error), "actual SQLite busy rejected")
            }
            try expect(attempt.canRetry && attempt.completedOutcome == nil, "failed call became success")
            try expect(try f.databaseImage() == before, "busy attempt changed original SQLite image")
            try retainedExactly(attempt.retainedIntent, prepared)
            try expect(sqlite3_exec(writer, "ROLLBACK;", nil, nil, nil) == SQLITE_OK, "unlock original fixture")
            let saved = try await attempt.retry(validatingOwner: {
                guard s.isCurrent else { throw AnnotationLocalEditorError.retired }
            }, committing: { try await s.save($0) })
            try expect(captures == 1, "retry recaptured editor")
            try expect(receipt(saved).mutationID == prepared.mutationID && receipt(saved).revision == 1, "wrong original receipt")
            try expect(!attempt.canRetry && attempt.completedOutcome != nil, "success remained retryable")
            let stored = try await s.read()
            guard case .supported(let envelope, _)? = stored.document else { throw LocalCheckFailure("missing stored original envelope") }
            try expect(envelope.richBody?.bytes == prepared.body.bytes, "stored original opaque rich/attachment bytes changed")
            try expect(try f.scalar("SELECT COUNT(*) FROM otzaria_annotation_exchange_versions;") == 1, "duplicate version")
            try expect(CloudKitSyncManager.shared.observation.uploads.count == 1, "duplicate original publication")
        }

        await run("uncertain_ack_replays_actual_durable_commit_without_duplicate_version") {
            let f = try fixture("uncertain-ack"), s = try f.session()
            let prepared = try intent(s, snapshot: await s.read())
            let attempt = RecoveryAttempt()
            var firstReceipt: AnnotationExchangeCommit?
            do {
                _ = try await attempt.perform(preparing: { prepared }, committing: {
                    let actual = try await s.save($0)
                    firstReceipt = receipt(actual)
                    // Explicit delivery-loss boundary AFTER a real fixture commit.
                    // The production Session itself has no postcommit throwing check.
                    throw ioFailure()
                })
                throw LocalCheckFailure("uncertain boundary reported success")
            } catch is SQLiteError {}
            try expect(firstReceipt != nil && attempt.completedOutcome == nil && attempt.canRetry,
                "uncertain throw was treated as an acknowledgement")
            try retainedExactly(attempt.retainedIntent, prepared)
            let retried = try await attempt.retry(validatingOwner: {
                guard s.isCurrent else { throw AnnotationLocalEditorError.retired }
            }, committing: { try await s.save($0) })
            let ack = receipt(retried)
            try expect(ack.replayed && ack.mutationID == firstReceipt?.mutationID &&
                ack.revision == firstReceipt?.revision && ack.payloadDigest == firstReceipt?.payloadDigest,
                "retry did not return the exact original durable receipt")
            try expect(try f.scalar("SELECT COUNT(*) FROM otzaria_annotation_exchange_versions;") == 1, "replay duplicated rich version")
            try expect(try f.scalar("SELECT COUNT(*) FROM sync_pending WHERE ck_record_id=? AND operation='upload';",
                [f.uuid.uuidString]) == 1, "replay duplicated original outbox")
            try expect(CloudKitSyncManager.shared.observation.uploads.count == 1, "replay published twice")
            let stored = try await s.read()
            guard case .supported(let envelope, _)? = stored.document else { throw LocalCheckFailure("missing replayed envelope") }
            try expect(envelope.richBody?.bytes == prepared.body.bytes, "replay changed original opaque body")
        }

        await run("same_source_conflict_stops_retry_and_preserves_current_saved_note") {
            let f = try fixture("source-conflict"), s = try f.session()
            let prepared = try intent(s, snapshot: await s.read()), attempt = RecoveryAttempt()
            do {
                _ = try await attempt.perform(preparing: { prepared }, committing: { _ in throw busy() })
            } catch is SQLiteError {}
            var edited = f.annotation
            edited.note = "newer original plain note"
            try f.store.updateAnnotation(edited)
            let afterNewerSave = try f.databaseImage()
            do {
                _ = try await attempt.retry(validatingOwner: {}, committing: { try await s.save($0) })
                throw LocalCheckFailure("stale source overwrote original note")
            } catch let error as AnnotationExchangeError {
                try expect(error == .staleSource, "unexpected source rejection: \(error)")
            }
            try expect(!attempt.canRetry, "permanent source conflict offered endless retry")
            try expect(try f.databaseImage() == afterNewerSave, "stale retry changed newer saved note")
            try retainedExactly(attempt.retainedIntent, prepared)
        }

        await run("newer_rich_head_is_never_rebased_by_retry") {
            let f = try fixture("rich-head"), s = try f.session()
            let prepared = try intent(s, snapshot: await s.read()), attempt = RecoveryAttempt()
            do {
                _ = try await attempt.perform(preparing: { prepared }, committing: { _ in throw busy() })
            } catch is SQLiteError {}
            let other = try f.session()
            let newer = try intent(other, snapshot: await other.read(), suffix: "winner")
            let actual = try await other.save(newer)
            let winner = try f.databaseImage()
            do {
                _ = try await attempt.retry(validatingOwner: {}, committing: { try await s.save($0) })
                throw LocalCheckFailure("newer rich head was replaced")
            } catch let error as AnnotationExchangeError {
                try expect(error == .staleSource || error == .staleRevision, "unexpected rich conflict")
            }
            try expect(!attempt.canRetry && attempt.completedOutcome == nil, "permanent rich conflict accepted")
            try expect(try f.databaseImage() == winner && receipt(actual).revision == 1, "winner rich bytes changed")
            try retainedExactly(attempt.retainedIntent, prepared)
        }

        await run("retired_original_owner_cannot_adopt_fresh_session_for_retry") {
            let f = try fixture("retired-owner"), s = try f.session()
            let prepared = try intent(s, snapshot: await s.read()), attempt = RecoveryAttempt()
            do {
                _ = try await attempt.perform(preparing: { prepared }, committing: { _ in throw busy() })
            } catch is SQLiteError {}
            s.retire()
            let fresh = try f.session()
            try expect(fresh.id != s.id && fresh.isCurrent, "fixture did not create independent owner")
            var dispatches = 0
            do {
                _ = try await attempt.retry(validatingOwner: {
                    guard s.isCurrent else { throw AnnotationLocalEditorError.retired }
                }, committing: { dispatches += 1; return try await fresh.save($0) })
                throw LocalCheckFailure("retired owner adopted replacement")
            } catch let error as AnnotationLocalEditorError {
                try expect(error == .retired, "wrong retirement rejection")
            }
            try expect(dispatches == 0 && !attempt.canRetry, "replacement owner received old intent")
            try expect(try !f.ledger.hasInstalledSchema(), "retirement retry wrote schema")
            try retainedExactly(attempt.retainedIntent, prepared)
        }

        await run("repeated_transient_failures_keep_one_prepared_intent") {
            let f = try fixture("repeated-failure"), s = try f.session()
            let prepared = try intent(s, snapshot: await s.read()), attempt = RecoveryAttempt()
            var captures = 0
            var attemptedIDs: [UUID] = []
            do {
                _ = try await attempt.perform(preparing: { captures += 1; return prepared },
                    committing: { attemptedIDs.append($0.mutationID); throw busy() })
            } catch is SQLiteError {}
            do {
                _ = try await attempt.retry(validatingOwner: {},
                    committing: { attemptedIDs.append($0.mutationID); throw ioFailure() })
            } catch is SQLiteError {}
            try expect(attempt.canRetry && attempt.completedOutcome == nil, "second transient failure lost draft")
            let outcome = try await attempt.retry(validatingOwner: {}, committing: {
                attemptedIDs.append($0.mutationID); return try await s.save($0)
            })
            try expect(captures == 1 && attemptedIDs == Array(repeating: prepared.mutationID, count: 3),
                "retry recaptured, changed ID or lost attempted identity")
            try expect(receipt(outcome).revision == 1, "retry created extra revision")
            try retainedExactly(attempt.retainedIntent, prepared)
        }

        await run("incomplete_capture_has_no_retry_or_canonical_write") {
            let attempt = RecoveryAttempt()
            var commits = 0
            do {
                _ = try await attempt.perform(preparing: { throw RecoveryBoundaryFailure() },
                    committing: { _ in commits += 1; throw RecoveryBoundaryFailure() })
                throw LocalCheckFailure("failed capture accepted")
            } catch is RecoveryBoundaryFailure {}
            try expect(commits == 0 && attempt.retainedIntent == nil && attempt.completedOutcome == nil,
                "incomplete export became a canonical save")
            try expect(!attempt.canRetry, "incomplete export offered storage retry")
        }

        await run("cancellation_after_capture_retains_exact_bytes_without_write") {
            let f = try fixture("cancel-capture"), s = try f.session()
            let prepared = try intent(s, snapshot: await s.read()), attempt = RecoveryAttempt()
            let gate = RecoveryGate<AnnotationLocalEditorIntent>()
            var commits = 0
            let task = Task { @MainActor in
                try await attempt.perform(preparing: { await gate.wait() },
                    committing: { commits += 1; return try await s.save($0) })
            }
            await gate.waitUntilEntered()
            task.cancel()
            gate.resume(prepared)
            do { _ = try await task.value; throw LocalCheckFailure("cancelled capture committed") }
            catch is CancellationError {}
            try expect(commits == 0 && !attempt.canRetry && attempt.completedOutcome == nil, "cancelled write admitted")
            try retainedExactly(attempt.retainedIntent, prepared)
            try expect(try !f.ledger.hasInstalledSchema(), "cancelled capture changed storage")
        }

        await run("retirement_while_capture_suspends_retains_late_capture_without_commit") {
            let f = try fixture("retire-capture"), s = try f.session()
            let prepared = try intent(s, snapshot: await s.read()), attempt = RecoveryAttempt()
            let gate = RecoveryGate<AnnotationLocalEditorIntent>()
            var commits = 0
            let task = Task { @MainActor in
                try await attempt.perform(preparing: { await gate.wait() },
                    committing: { commits += 1; return try await s.save($0) })
            }
            await gate.waitUntilEntered()
            attempt.retire()
            gate.resume(prepared)
            do { _ = try await task.value; throw LocalCheckFailure("retired capture committed") }
            catch let error as AnnotationOriginalEditorSaveAttemptError {
                try expect(error == .unavailable, "wrong retired attempt rejection")
            }
            try expect(commits == 0 && !attempt.canRetry, "retired capture dispatched")
            try retainedExactly(attempt.retainedIntent, prepared)
        }

        await run("late_real_receipt_wins_after_cancellation_and_retirement") {
            let f = try fixture("late-receipt"), s = try f.session()
            let prepared = try intent(s, snapshot: await s.read()), attempt = RecoveryAttempt()
            let gate = RecoveryGate<Bool>()
            let task = Task { @MainActor in
                try await attempt.perform(preparing: { prepared }, committing: {
                    let actual = try await s.save($0)
                    _ = await gate.wait()
                    return actual
                })
            }
            await gate.waitUntilEntered()
            attempt.retire()
            s.retire()
            task.cancel()
            gate.resume(true)
            let actual = try await task.value
            try expect(receipt(actual).mutationID == prepared.mutationID && receipt(actual).revision == 1,
                "late real receipt was lost")
            try expect(attempt.completedOutcome != nil && !attempt.canRetry, "commit became unacknowledged failure")
            try expect(try f.scalar("SELECT COUNT(*) FROM otzaria_annotation_exchange_versions;") == 1, "late commit disappeared")
        }

        await run("overlapping_retry_calls_dispatch_one_original_write") {
            let f = try fixture("concurrent-retry"), s = try f.session()
            let prepared = try intent(s, snapshot: await s.read()), attempt = RecoveryAttempt()
            do {
                _ = try await attempt.perform(preparing: { prepared }, committing: { _ in throw busy() })
            } catch is SQLiteError {}
            let gate = RecoveryGate<Bool>()
            var commits = 0
            let first = Task { @MainActor in
                try await attempt.retry(validatingOwner: {}, committing: {
                    commits += 1
                    _ = await gate.wait()
                    return try await s.save($0)
                })
            }
            await gate.waitUntilEntered()
            do {
                _ = try await attempt.retry(validatingOwner: {}, committing: {
                    commits += 1; return try await s.save($0)
                })
                throw LocalCheckFailure("overlapping retry was admitted")
            } catch let error as AnnotationOriginalEditorSaveAttemptError {
                try expect(error == .unavailable, "wrong overlapping retry rejection")
            }
            gate.resume(true)
            _ = try await first.value
            try expect(commits == 1, "overlap dispatched duplicate commit")
            try expect(try f.scalar("SELECT COUNT(*) FROM otzaria_annotation_exchange_versions;") == 1, "overlap duplicated version")
        }

        await run("retry_classifier_accepts_only_exact_supported_sqlite_storage_errors") {
            for code in [SQLITE_BUSY, SQLITE_LOCKED, SQLITE_IOERR, SQLITE_FULL] {
                let message = String(cString: sqlite3_errstr(code))
                try expect(AnnotationOriginalEditorSaveFailure.isRetryable(SQLiteError.executionFailed(message)), "eligible execution failure")
                try expect(AnnotationOriginalEditorSaveFailure.isRetryable(SQLiteError.prepareFailed(message)), "eligible preparation failure")
                try expect(!AnnotationOriginalEditorSaveFailure.isRetryable(SQLiteError.bindFailed(message)), "binding failure accepted")
                try expect(!AnnotationOriginalEditorSaveFailure.isRetryable(SQLiteError.connectionFailed(message)), "new connection accepted")
                try expect(!AnnotationOriginalEditorSaveFailure.isRetryable(SQLiteError.executionFailed(message + " altered")), "fuzzy message accepted")
            }
            for code in [SQLITE_CORRUPT, SQLITE_NOTADB, SQLITE_CONSTRAINT, SQLITE_READONLY, SQLITE_SCHEMA, SQLITE_MISUSE] {
                try expect(!AnnotationOriginalEditorSaveFailure.isRetryable(
                    SQLiteError.executionFailed(String(cString: sqlite3_errstr(code)))), "permanent SQLite error accepted")
            }
            let refusals: [any Error] = [AnnotationExchangeError.staleRevision, AnnotationExchangeError.staleSource,
                AnnotationExchangeError.idempotencyConflict, AnnotationLocalEditorError.retired,
                AnnotationLocalEditorError.wrongOwner, AnnotationLocalEditorError.invalidIntent,
                CancellationError(), RecoveryBoundaryFailure(), SQLiteError.notFound]
            for error in refusals {
                try expect(!AnnotationOriginalEditorSaveFailure.isRetryable(error), "guard/unknown error accepted: \(error)")
            }
        }

        await run("cancelled_retry_does_not_dispatch_retained_intent") {
            let f = try fixture("cancel-retry"), s = try f.session()
            let prepared = try intent(s, snapshot: await s.read()), attempt = RecoveryAttempt()
            do {
                _ = try await attempt.perform(preparing: { prepared }, committing: { _ in throw busy() })
            } catch is SQLiteError {}
            let gate = RecoveryGate<Bool>()
            var commits = 0
            let task = Task { @MainActor in
                _ = await gate.wait()
                return try await attempt.retry(validatingOwner: {},
                    committing: { commits += 1; return try await s.save($0) })
            }
            await gate.waitUntilEntered()
            task.cancel()
            gate.resume(true)
            do { _ = try await task.value; throw LocalCheckFailure("cancelled retry committed") }
            catch is CancellationError {}
            try expect(commits == 0 && !attempt.canRetry && attempt.completedOutcome == nil, "cancelled retry wrote")
            try retainedExactly(attempt.retainedIntent, prepared)
        }

        await run("actual_completed_without_ownership_is_success_and_never_retryable") {
            let f = try fixture("committed-without-owner"), s = try f.session()
            let prepared = try intent(s, snapshot: await s.read()), attempt = RecoveryAttempt()
            let subscription = f.store.events.sink { event in
                if case .localEditorCommitted(let id) = event, id == s.id { s.retire() }
            }
            defer { subscription.cancel() }
            let outcome = try await attempt.perform(preparing: { prepared }, committing: { try await s.save($0) })
            guard case .completedWithoutOwnership(let receipt) = outcome else {
                throw LocalCheckFailure("original Session did not retain actual postcommit retirement outcome")
            }
            try expect(receipt.mutationID == prepared.mutationID && receipt.revision == 1 && !receipt.replayed, "wrong durable ownerless receipt")
            try expect(attempt.completedOutcome != nil && !attempt.canRetry, "ownerless commit offered retry")
            try expect(try f.scalar("SELECT COUNT(*) FROM otzaria_annotation_exchange_versions;") == 1, "ownerless commit missing")
        }
    }
}

@main
struct OriginalEditorSaveRecoveryMain {
    @MainActor
    static func main() async throws {
        guard CommandLine.arguments.count == 2 else { fatalError("owned fixture directory required") }
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true).standardizedFileURL
        // Platform group resolution is an explicit boundary. The original
        // storage and lease must use this owned root before any fixture write.
        let sharedRoot = root.appendingPathComponent("SharedUserData", isDirectory: true)
        guard root.resolvingSymlinksInPath() == root,
              MaktabahUserDataEnvironment.storage?.root == sharedRoot,
              !MaktabahUserDataEnvironment.isExtension else {
            throw LocalCheckFailure("G4 component escaped its explicit owned data namespace")
        }
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        let cases = SaveRecoveryCases(root: root)
        await cases.execute()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(cases.rows).write(to: root.appendingPathComponent("CASES.json"), options: .atomic)
        let summary: [String: Int] = ["cases": cases.rows.count, "assertions": cases.assertions,
            "passed": cases.rows.filter { $0.status == "PASS" }.count,
            "failed": cases.rows.filter { $0.status != "PASS" }.count]
        try JSONSerialization.data(withJSONObject: summary, options: [.prettyPrinted, .sortedKeys])
            .write(to: root.appendingPathComponent("SUMMARY.json"), options: .atomic)
        let scope: [String: Any] = [
            "owned_shared_root": sharedRoot.path,
            "original_file_lease_created": FileManager.default.fileExists(
                atPath: sharedRoot.appendingPathComponent("connections.lock").path),
            "live_platform_group_resolved": false,
            "signed_app_group_acceptance": false,
        ]
        try JSONSerialization.data(withJSONObject: scope, options: [.prettyPrinted, .sortedKeys])
            .write(to: root.appendingPathComponent("SCOPED-STORAGE.json"), options: .atomic)
        guard scope["original_file_lease_created"] as? Bool == true else {
            throw LocalCheckFailure("original scoped connection lease was not exercised")
        }
        guard summary["failed"] == 0 else { throw LocalCheckFailure("recovery component failures") }
    }
}
