import Foundation
import CryptoKit
import Dispatch

// Explicit SDK/prepared-session/UI boundary. This fixture does not import,
// invoke or qualify Anytype. Production History and RevisionFile declarations
// are inserted byte-exact below; filesystem writes and immutable readback are real.
struct AnytypeOriginalAnnotationImportSource: Sendable {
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
struct NativeObjectMapping: Sendable {
    let sourceSpaceID: String
    let sourceObjectID: String
    let objectID: String
}
struct NativeReceiptBoundary: Sendable {
    let source: AnytypeOriginalAnnotationImportSource
    let objectID: String
    let nativeResponseBytes: Data
    let nativeResponseSHA256: String
    let nativeHeads: [String]
    let nativeRootSHA256: String
    let nativeArchiveSHA256: String
    let objectMappings: [NativeObjectMapping]
}
struct AnytypeOriginalAnnotationRevisionHistory: Sendable {
    let verifiedNativeReceipt: NativeReceiptBoundary?
    let conflictObserved: Bool
    let nativeResponseBytes: Data?
    let nativeResponseCopyError: (any Error)?
    let cancellationResponseBytes: Data?
    let cancellationResponseCopyError: (any Error)?
    let cancellationWasScheduled: Bool
    let cancellationAwaitFailed: Bool
    let nativeApplyAttempted: Bool?
    let nativeWriteObserved: Bool?
}
@MainActor
struct AnytypeOriginalAnnotationRevisionAttempt {
    let source: AnytypeOriginalAnnotationImportSource
    let objectID: String
    let expectedNativeHeads: [String]
    let expectedNativeRootSHA256: String
    let requestBytes: Data
    let requestSHA256: String
}
struct NativeRevisionTokenBoundary: Sendable {
    let objectID: String
    let nativeHeads: [String]
    let nativeRootSHA256: String
}
struct AnytypeOriginalAnnotationReadReceipt: Sendable {
    let revisionToken: NativeRevisionTokenBoundary
    let nativeResponseBytes: Data
    let nativeResponseSHA256: String
}
struct AnnotationLocalEditorNativeAttemptObservation: Sendable {
    enum State: Sendable { case prepared, dispatchMayHaveOccurred }
    let state: State
}
struct PreparedSnapshotBoundary: Sendable { let databaseURL: URL }
struct AnnotationLocalEditorNativeRevisionPreparation: Sendable {
    let observation: AnnotationLocalEditorNativeAttemptObservation
    let snapshot: PreparedSnapshotBoundary
}
enum AnnotationOriginalEditorNativeReceiptFile {
    struct HistoricalMapping: Sendable {
        let accountID: String
        let spaceID: String
        let objectID: String
        let savedRevision: Int64
        let bodyDigest: String
        let receiptURL: URL
    }
}
enum FixtureError: Error { case transientCompletion, retiredCompletion, originalStop, deadline }
actor Signal {
    private var fired = false
    private var waiters: [CheckedContinuation<Void, Never>] = []
    func fire() {
        fired = true
        let pending = waiters; waiters.removeAll()
        for waiter in pending { waiter.resume() }
    }
    func wait() async {
        if fired { return }
        await withCheckedContinuation { waiters.append($0) }
    }
}

/// Observation/failure boundary for the unchanged original linked-completion
/// closure. Its counters are not an SQLite ACK or a remote/native receipt.
final class CompletionProbe: @unchecked Sendable {
    struct Snapshot: Sendable {
        let calls: Int
        let effects: Int
        let digests: [String]
    }
    private let lock = NSLock()
    private var calls = 0
    private var effects = Set<String>()
    private var digests: [String] = []
    private var failures = 0
    private var uncertain = false
    private var retired = false
    private var shouldBlock = false
    let progressed = Signal()
    private let release = DispatchSemaphore(value: 0)

    init(failures: Int = 0, uncertain: Bool = false) {
        self.failures = failures; self.uncertain = uncertain
    }
    func setRetired() { lock.lock(); retired = true; lock.unlock() }
    func blockNext() { lock.lock(); shouldBlock = true; lock.unlock() }
    func unblock() { release.signal() }
    func snapshot() -> Snapshot {
        lock.lock(); defer { lock.unlock() }
        return .init(calls: calls, effects: effects.count, digests: digests)
    }
    func complete(_ actual: AnytypeOriginalAnnotationRevisionHistory) throws {
        let digest = actual.nativeResponseBytes.map(fixtureSHA) ?? "no-response"
        lock.lock()
        calls += 1; digests.append(digest)
        let rejected = retired
        let blocked = shouldBlock
        shouldBlock = false
        let failed = failures > 0
        if failed { failures -= 1 }
        if !rejected && (!failed || uncertain) { effects.insert(digest) }
        lock.unlock()
        if blocked {
            Task { await progressed.fire() }
            guard release.wait(timeout: .now() + 5) == .success else { throw FixtureError.deadline }
        }
        if rejected { throw FixtureError.retiredCompletion }
        if failed { throw FixtureError.transientCompletion }
    }
}
@MainActor
final class LifetimeBoundary {
    var retirements = 0
    func retire() { retirements += 1 }
}
@MainActor
final class PresentationBoundary {
    var closes = 0
    var retries = 0
    var failFirst = false
    func close() async throws {
        closes += 1
        if failFirst { throw FixtureError.originalStop }
    }
    func retryClose() async throws { retries += 1 }
}
func fixtureSHA(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}
