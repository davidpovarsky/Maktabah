import Foundation

// The production import history and attempt (except unrelated prepare factory)
// are inserted unchanged. These explicit doubles stand only for SDK and SQLite.
enum ProbeError: Error { case transition, nativeAwait, persistence }
enum AnnotationLocalEditorError: Error { case busy, retired }
enum AnnotationOriginalEditorReceiptError: Error { case wrongAttempt, unverifiedNativeResult }
struct AnnotationLocalEditorNativeAttemptObservation: Sendable {
    enum State: Sendable { case prepared, dispatchMayHaveOccurred }
    var state: State = .prepared
    let attemptID = UUID(), preparedSessionID = UUID(), annotationUUID = UUID()
    let savedRevision: Int64 = 8
    let sourceDigest = "source-digest", payloadDigest = "payload-digest", bodyDigest = "body-digest"
}
struct AnnotationLocalEditorNativeComparison: Sendable {
    let accountID = "captured-account", spaceID = "captured-space"
}
struct ProbeSnapshot: Sendable { let databaseURL = URL(fileURLWithPath: "/captured/profile.sqlite") }
struct AnnotationLocalEditorNativePreparation: Sendable {
    let observation = AnnotationLocalEditorNativeAttemptObservation()
    let snapshot = ProbeSnapshot()
    let comparison = AnnotationLocalEditorNativeComparison()
}
enum AnnotationLocalEditorNativeTransitionOutcome {
    case recorded(AnnotationLocalEditorNativeAttemptObservation)
    case recordedWithoutOwnership(AnnotationLocalEditorNativeAttemptObservation)
}
enum AnnotationOriginalEditorImportInvocationOutcome {
    case nativeAwaitReturned(AnnotationLocalEditorNativeAttemptObservation)
    case recordedWithoutOwnership(AnnotationLocalEditorNativeAttemptObservation)
}
struct AnnotationOriginalEditorImportFailure: Error {
    enum Stage: Sendable { case sdkPreparation, dispatchTransition, nativeAwait }
    let stage: Stage
    let prepared: AnnotationLocalEditorNativeAttemptObservation
    let dispatch: AnnotationLocalEditorNativeAttemptObservation?
    let underlying: any Error
}
struct AnytypeOriginalAnnotationImportSource: Sendable, Equatable {
    let namespace: String
    let annotationUUID: UUID
    let preparedSessionID: UUID
    let attemptID: UUID
    let savedRevision: Int64
    let sourceDigest: String
    let payloadDigest: String
    let bodyDigest: String
    let accountID: String
    let spaceID: String
}
final class ProbeLifetime: @unchecked Sendable {
    private let lock = NSLock()
    private var current = true
    var isCurrent: Bool { lock.lock(); defer { lock.unlock() }; return current }
    func retire() { lock.lock(); current = false; lock.unlock() }
}
final class AnytypeOriginalAnnotationImportSourceLifetime: @unchecked Sendable {
    let source: AnytypeOriginalAnnotationImportSource
    private let owner = ProbeLifetime()
    init(_ source: AnytypeOriginalAnnotationImportSource) { self.source = source }
    var isCurrent: Bool { owner.isCurrent }
    func retire() { owner.retire() }
}
@MainActor final class ProbeGate {
    var open = true
    var failure: (any Error)?
    private var waiters: [CheckedContinuation<Void, Error>] = []
    private var entryWaiters: [CheckedContinuation<Void, Never>] = []
    private(set) var entered = false
    func wait() async throws {
        entered = true
        let entry = entryWaiters; entryWaiters.removeAll()
        for waiter in entry { waiter.resume() }
        if !open { try await withCheckedThrowingContinuation { waiters.append($0) } }
        if let failure { throw failure }
    }
    func waitForEntry() async {
        if entered { return }
        await withCheckedContinuation { entryWaiters.append($0) }
    }
    func release() {
        open = true
        let pending = waiters; waiters.removeAll()
        for waiter in pending { waiter.resume() }
    }
}
@MainActor final class AnnotationLocalEditorSession {
    enum Transition { case recorded, rejected }
    let gate = ProbeGate()
    var transition: Transition = .recorded
    private nonisolated let owner = ProbeLifetime()
    nonisolated func retire() { owner.retire() }
    func ownsNativePreparation(_ prepared: AnnotationLocalEditorNativePreparation) -> Bool { owner.isCurrent }
    func markNativeAttemptMayHaveDispatched(_ prepared: AnnotationLocalEditorNativePreparation) async throws -> AnnotationLocalEditorNativeTransitionOutcome {
        try await gate.wait()
        var receipt = prepared.observation; receipt.state = .dispatchMayHaveOccurred
        return transition == .recorded ? .recorded(receipt) : .recordedWithoutOwnership(receipt)
    }
}
@MainActor final class AnnotationOriginalEditorSourceObservation {
    private(set) var isCurrent = true
    func retire() { isCurrent = false }
}
final class ProbeFileIO: @unchecked Sendable {
    private let condition = NSCondition()
    private var open: Bool
    private var failure: Bool
    private var entered = false
    private var entries: [CheckedContinuation<Void, Never>] = []
    private var writes = 0
    init(open: Bool = true, failure: Bool = false) { self.open = open; self.failure = failure }
    var writeCount: Int { condition.lock(); defer { condition.unlock() }; return writes }
    func waitForEntry() async {
        await withCheckedContinuation { continuation in
            condition.lock()
            let immediate = entered
            if !immediate { entries.append(continuation) }
            condition.unlock()
            if immediate { continuation.resume() }
        }
    }
    func persist() throws -> URL {
        condition.lock(); entered = true; writes += 1
        let pending = entries; entries.removeAll()
        condition.unlock()
        for waiter in pending { waiter.resume() }
        condition.lock()
        while !open { condition.wait() }
        let failed = failure
        condition.unlock()
        if failed { throw ProbeError.persistence }
        return URL(fileURLWithPath: "/captured/verified-native-receipt.json")
    }
    func release() { condition.lock(); open = true; condition.broadcast(); condition.unlock() }
}
struct ProbeVerifiedNativeReceipt: Sendable {
    let source: AnytypeOriginalAnnotationImportSource
    let io: ProbeFileIO
}
struct AnytypeOriginalAnnotationImportHistory: Sendable {
    let verifiedNativeReceipt: ProbeVerifiedNativeReceipt?
}
enum AnnotationOriginalEditorNativeReceiptFile {
    static func persist(_ verified: ProbeVerifiedNativeReceipt, capturedDatabaseURL: URL) throws -> URL {
        try verified.io.persist()
    }
}
@MainActor final class AnytypeOriginalAnnotationImportAttempt {
    enum CancellationScheduling { case requested }
    let gate = ProbeGate()
    let source: AnytypeOriginalAnnotationImportSource
    let onDrained: (AnytypeOriginalAnnotationImportHistory) -> Void
    private(set) var calls = 0
    init(source: AnytypeOriginalAnnotationImportSource, onDrained: @escaping (AnytypeOriginalAnnotationImportHistory) -> Void) {
        self.source = source; self.onDrained = onDrained
    }
    func invoke() async throws { calls += 1; try await gate.wait() }
    func requestCancellation() -> CancellationScheduling? { .requested }
    func deliver(_ receipt: ProbeVerifiedNativeReceipt?) { onDrained(.init(verifiedNativeReceipt: receipt)) }
}

// __PRODUCTION_HISTORY__
// __PRODUCTION_ATTEMPT__

extension AnnotationOriginalEditorImportAttempt {
    static func probe() -> (AnnotationOriginalEditorImportAttempt, AnnotationLocalEditorSession, AnytypeOriginalAnnotationImportAttempt) {
        let local = AnnotationLocalEditorSession()
        let prepared = AnnotationLocalEditorNativePreparation()
        let p = prepared.observation, c = prepared.comparison
        let source = AnytypeOriginalAnnotationImportSource(namespace: "otzaria.local.annotation",
            annotationUUID: p.annotationUUID, preparedSessionID: p.preparedSessionID, attemptID: p.attemptID,
            savedRevision: p.savedRevision, sourceDigest: p.sourceDigest, payloadDigest: p.payloadDigest,
            bodyDigest: p.bodyDigest, accountID: c.accountID, spaceID: c.spaceID)
        let attempt = AnnotationOriginalEditorImportAttempt(local: local, prepared: prepared,
            observation: AnnotationOriginalEditorSourceObservation(), sourceLifetime: .init(source))
        let history = attempt.history
        let native = AnytypeOriginalAnnotationImportAttempt(source: source) { actual in history.recordNative(actual) }
        attempt.native = native
        return (attempt, local, native)
    }
}
struct ProbeCheck: Codable { let name: String; let passed: Bool; let nativeCalls: Int }
@main struct ImportDrainChecks {
    @MainActor static func main() async {
        var checks: [ProbeCheck] = []
        func record(_ name: String, _ pass: Bool, _ native: AnytypeOriginalAnnotationImportAttempt) {
            checks.append(.init(name: name, passed: pass, nativeCalls: native.calls))
        }
        func settle() async { for _ in 0..<16 { await Task.yield() } }
        do {
            let (attempt, _, native) = AnnotationOriginalEditorImportAttempt.probe()
            let value = try! await attempt.drainAdmittedOutcome()
            record("prepared-without-invoke-does-not-wait", value == nil && native.calls == 0, native)
        }
        do {
            let (attempt, local, native) = AnnotationOriginalEditorImportAttempt.probe()
            local.gate.failure = ProbeError.transition
            var threw = false
            do { _ = try await attempt.invoke() } catch { threw = true }
            let value = try! await attempt.drainAdmittedOutcome()
            record("dispatch-transition-error-never-waits-for-native", threw && value == nil && native.calls == 0, native)
        }
        do {
            let (attempt, local, native) = AnnotationOriginalEditorImportAttempt.probe()
            local.gate.open = false
            local.transition = .rejected
            let invocation = Task { try await attempt.invoke() }
            await local.gate.waitForEntry()
            invocation.cancel()
            local.gate.release()
            _ = try! await invocation.value
            let value = try! await attempt.drainAdmittedOutcome()
            record("cancelled-local-transition-has-no-native-callback", value == nil && native.calls == 0, native)
        }
        do {
            let (attempt, _, native) = AnnotationOriginalEditorImportAttempt.probe()
            native.gate.failure = ProbeError.nativeAwait
            do { _ = try await attempt.invoke() } catch {}
            var completed = false
            let draining = Task { () -> URL? in
                let value = try! await attempt.drainAdmittedOutcome(); completed = true; return value
            }
            await settle()
            let waited = !completed
            native.deliver(nil)
            let value = await draining.value
            record("thrown-native-await-joins-unverified-callback", waited && completed && value == nil && native.calls == 1, native)
        }
        do {
            let (attempt, _, native) = AnnotationOriginalEditorImportAttempt.probe()
            _ = try! await attempt.invoke()
            let io = ProbeFileIO(open: false)
            native.deliver(.init(source: native.source, io: io))
            await io.waitForEntry()
            var completed = false
            let draining = Task { () -> URL? in
                let value = try! await attempt.drainAdmittedOutcome(); completed = true; return value
            }
            await settle()
            let waited = !completed
            io.release()
            let value = await draining.value
            record("verified-callback-joins-independent-durable-write", waited && completed
                && value != nil && io.writeCount == 1 && native.calls == 1, native)
        }
        do {
            let (attempt, _, native) = AnnotationOriginalEditorImportAttempt.probe()
            _ = try! await attempt.invoke()
            let io = ProbeFileIO(failure: true)
            native.deliver(.init(source: native.source, io: io))
            var failure = false
            do { _ = try await attempt.drainAdmittedOutcome() } catch ProbeError.persistence { failure = true } catch {}
            record("durable-write-error-is-not-a-successful-drain", failure && io.writeCount == 1 && native.calls == 1, native)
        }
        do {
            let (attempt, _, native) = AnnotationOriginalEditorImportAttempt.probe()
            _ = try! await attempt.invoke()
            let s = native.source, io = ProbeFileIO()
            let other = AnytypeOriginalAnnotationImportSource(namespace: s.namespace,
                annotationUUID: s.annotationUUID, preparedSessionID: s.preparedSessionID, attemptID: UUID(),
                savedRevision: s.savedRevision, sourceDigest: s.sourceDigest, payloadDigest: s.payloadDigest,
                bodyDigest: s.bodyDigest, accountID: s.accountID, spaceID: s.spaceID)
            native.deliver(.init(source: other, io: io))
            var refused = false
            do { _ = try await attempt.drainAdmittedOutcome() } catch AnnotationOriginalEditorReceiptError.wrongAttempt { refused = true } catch {}
            record("wrong-attempt-receipt-never-persists", refused && io.writeCount == 0, native)
        }
        do {
            let (attempt, _, native) = AnnotationOriginalEditorImportAttempt.probe()
            _ = try! await attempt.invoke()
            native.deliver(nil)
            let io = ProbeFileIO()
            native.deliver(.init(source: native.source, io: io))
            var refused = false
            do { _ = try await attempt.history.durableNativeReceipt() } catch AnnotationOriginalEditorReceiptError.unverifiedNativeResult { refused = true } catch {}
            let value = try! await attempt.drainAdmittedOutcome()
            record("unverified-outcome-stays-unverified-and-single-shot", refused && value == nil
                && io.writeCount == 0 && native.calls == 1, native)
        }
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        print(String(decoding: try! encoder.encode(checks), as: UTF8.self))
        exit(checks.allSatisfy(\.passed) ? 0 : 1)
    }
}
