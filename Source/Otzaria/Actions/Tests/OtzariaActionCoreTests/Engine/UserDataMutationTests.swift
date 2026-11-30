import Foundation
import XCTest
@testable import OtzariaActionCore

@MainActor
private final class MutationSource: ActionSynchronousBackendStatePort, ActionResolverPort, ActionSearchPort {
    var current = ActionBackendSnapshot(backend: .otzaria, generation: 1)
    var snapshots = 0
    var resolutions = 0
    var destinationValidations = 0
    func snapshot() async throws -> ActionBackendSnapshot { snapshots += 1; return current }
    func currentBackendSnapshot() throws -> ActionBackendSnapshot { current }
    func report(for backend: ActionBackendID) async throws -> ActionBackendReport { throw ActionPortError.notSupported }
    func assess(action: String, arguments: ActionObject, invocation: ActionPortInvocation) async throws -> ActionCapabilityAssessment {
        .init(registered: true, supported: true, availableNow: true)
    }
    func resolveWork(_ query: ActionResolveWorkQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionWorkRef> {
        resolutions += 1
        guard let reference = query.workRef else { return .notFound }
        return .unique(reference)
    }
    func resolveReference(_ query: ActionResolveReferenceQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionTextRef> { throw ActionPortError.notSupported }
    func validateDestination(_ destination: ActionReaderDestination, invocation: ActionPortInvocation) async throws -> ActionReaderDestination {
        resolutions += 1; destinationValidations += 1; return destination
    }
    func search(_ query: ActionSearchQuery, invocation: ActionPortInvocation) async throws -> ActionSearchPage { throw ActionPortError.notSupported }
    func changeGeneration() { current = .init(backend: current.backend, generation: current.generation + 1, rpcEpoch: current.rpcEpoch) }
}

@MainActor
private final class MutationStore: ActionUserDataMutationPort {
    var preparations = 0
    var writes = 0
    var authorized = 0
    var pause = false
    var waiter: CheckedContinuation<Void, Never>?
    var beforeCommit: (() -> Void)?
    var afterCommit: (() -> Void)?
    var replacePreparedRequest = false

    func prepare(_ request: ActionUserDataMutationRequest, invocation: ActionPortInvocation) async throws -> any ActionUserDataPreparedCommit {
        preparations += 1
        if pause { await withCheckedContinuation { waiter = $0 } }
        let actual = replacePreparedRequest
            ? ActionUserDataMutationRequest(locator: request.locator, note: "different request") : request
        return Prepared(request: actual, store: self)
    }
    func release() { let captured = waiter; waiter = nil; captured?.resume() }

    @MainActor
    private final class Prepared: ActionUserDataPreparedCommit {
        nonisolated let request: ActionUserDataMutationRequest
        let store: MutationStore
        init(request: ActionUserDataMutationRequest, store: MutationStore) { self.request = request; self.store = store }
        func commit(authorizing: @MainActor () throws -> Void) throws -> ActionUserDataMutationReceipt {
            store.beforeCommit?()
            try authorizing()
            store.authorized += 1; store.writes += 1
            store.afterCommit?()
            return .init(requestID: request.requestID, operation: request.operation, locator: request.locator,
                persistentIdentifier: "original-row-\(store.writes)", replayed: false)
        }
    }
}

private final class MutationClock: ActionClock, @unchecked Sendable {
    private let lock = NSLock()
    private var time: UInt64 = 1
    private var sleepers: [CheckedContinuation<Void, Never>] = []
    func now() -> UInt64 { lock.withLock { time } }
    func sleep(until deadline: UInt64) async throws {
        await withCheckedContinuation { continuation in
            lock.withLock {
                if time >= deadline { continuation.resume() }
                else { sleepers.append(continuation) }
            }
        }
    }
    func advance() {
        let pending = lock.withLock {
            time += 30_000_000_000
            let result = sleepers; sleepers.removeAll(); return result
        }
        for sleeper in pending { sleeper.resume() }
    }
}

@MainActor
final class UserDataMutationTests: XCTestCase {
    private let ref = ActionTextRef(backend: .otzaria, workKey: "fixture:work", position: .legacyLine(42))
    private func context(origin: ActionOrigin = .appIntent,
                         scopes: Set<ActionScope> = [.contentRead, .userDataWrite],
                         rights: Set<ActionBackendID> = [.otzaria], maxActions: Int = 10) -> ActionExecutionContext {
        .init(subjectID: "trusted-native-fixture", origin: origin, allowedBackends: [.otzaria],
              contentRights: rights, scopes: scopes, maxActions: maxActions)
    }

    func testTrustedNativeWriteNeedsNoForegroundSceneOrUISink() async throws {
        let source = MutationSource(), store = MutationStore()
        let executor = try ActionExecutor(state: source, resolver: source, search: source)
        let request = ActionUserDataMutationRequest(locator: ref, note: "הערה")
        let receipt = try await executor.executeUserDataMutation(request, context: context(), port: store)
        XCTAssertEqual(receipt.requestID, request.requestID)
        XCTAssertEqual(receipt.locator, ref)
        XCTAssertEqual(store.writes, 1); XCTAssertEqual(store.authorized, 1)
        XCTAssertEqual(source.resolutions, 1)
    }

    func testTransportOriginsNeverAcquireTypedMutationAuthority() async throws {
        for origin in [ActionOrigin.deepLink, .internalAI, .guide, .mcp] {
            let source = MutationSource(), store = MutationStore()
            let executor = try ActionExecutor(state: source, resolver: source, search: source)
            do {
                _ = try await executor.executeUserDataMutation(.init(locator: ref, favorite: true), context: context(origin: origin), port: store)
                XCTFail("Untrusted origin admitted: \(origin)")
            } catch {}
            XCTAssertEqual(source.snapshots, 0); XCTAssertEqual(store.preparations, 0); XCTAssertEqual(store.writes, 0)
        }
    }

    func testExplicitWriteScopeAndContentRightsRequiredBeforeSourceCalls() async throws {
        for denied in [context(scopes: [.contentRead]), context(scopes: [.userDataWrite]), context(rights: [])] {
            let source = MutationSource(), store = MutationStore()
            let executor = try ActionExecutor(state: source, resolver: source, search: source)
            do {
                _ = try await executor.executeUserDataMutation(.init(locator: ref, note: "note"), context: denied, port: store)
                XCTFail("Missing authorization admitted")
            } catch {}
            XCTAssertEqual(source.snapshots, 0); XCTAssertEqual(store.preparations, 0)
        }
    }

    func testMalformedNoteFailsBeforeEngineOrStorePreparation() async throws {
        let source = MutationSource(), store = MutationStore()
        let executor = try ActionExecutor(state: source, resolver: source, search: source)
        for note in ["   ", String(repeating: "x", count: 65_537)] {
            do {
                _ = try await executor.executeUserDataMutation(.init(locator: ref, note: note), context: context(), port: store)
                XCTFail("Malformed note admitted")
            } catch {}
        }
        XCTAssertEqual(source.snapshots, 0); XCTAssertEqual(store.preparations, 0)
    }

    func testFinalOriginalStoreGuardRejectsGenerationChange() async throws {
        let source = MutationSource(), store = MutationStore()
        let executor = try ActionExecutor(state: source, resolver: source, search: source)
        store.beforeCommit = { source.changeGeneration() }
        do {
            _ = try await executor.executeUserDataMutation(.init(locator: ref, note: "note"), context: context(), port: store)
            XCTFail("Stale source committed")
        } catch let error as ActionPortError { XCTAssertEqual(error, .staleState) }
        XCTAssertEqual(store.preparations, 1); XCTAssertEqual(store.writes, 0)
    }

    func testLaterSourceChangeDoesNotRelabelCommittedWriteAsFailure() async throws {
        let source = MutationSource(), store = MutationStore()
        let executor = try ActionExecutor(state: source, resolver: source, search: source)
        store.afterCommit = { source.changeGeneration() }
        let result = try await executor.executeUserDataMutation(.init(locator: ref, note: "note"), context: context(), port: store)
        XCTAssertEqual(result.persistentIdentifier, "original-row-1"); XCTAssertEqual(store.writes, 1)
    }

    func testCancellationAfterActualCommitRetainsSuccessfulReceipt() async throws {
        let source = MutationSource(), store = MutationStore()
        let executor = try ActionExecutor(state: source, resolver: source, search: source)
        store.afterCommit = { withUnsafeCurrentTask { $0?.cancel() } }
        let request = ActionUserDataMutationRequest(locator: ref, note: "note"), ctx = context()
        let task = Task { try await executor.executeUserDataMutation(request, context: ctx, port: store) }
        let result = try await task.value
        XCTAssertEqual(result.persistentIdentifier, "original-row-1"); XCTAssertEqual(store.writes, 1)
    }

    func testBookFavoriteResolvesOriginalWorkWithoutReadingWholeWorkSection() async throws {
        let source = MutationSource(), store = MutationStore()
        let executor = try ActionExecutor(state: source, resolver: source, search: source)
        let root = ActionTextRef(backend: .otzaria, workKey: "fixture:work", position: .canonicalRef("fixture:work"))
        _ = try await executor.executeUserDataMutation(.init(locator: root, favorite: true), context: context(), port: store)
        XCTAssertEqual(source.resolutions, 1); XCTAssertEqual(source.destinationValidations, 0)
        XCTAssertEqual(store.writes, 1)
    }

    func testEmbeddedEpochIsRequiredAndCannotChangeBeforeCommit() async throws {
        let ref = ActionTextRef(backend: .sefariaEmbedded, workKey: "Genesis", position: .canonicalRef("Genesis 1:3"))
        let ctx = ActionExecutionContext(subjectID: "trusted-embedded", origin: .appIntent,
            allowedBackends: [.sefariaEmbedded], contentRights: [.sefariaEmbedded], scopes: [.contentRead, .userDataWrite])
        for epoch in [UInt64?.none, UInt64(1)] {
            let source = MutationSource(), store = MutationStore()
            source.current = .init(backend: .sefariaEmbedded, generation: 1, rpcEpoch: epoch)
            let executor = try ActionExecutor(state: source, resolver: source, search: source)
            store.beforeCommit = { source.current = .init(backend: .sefariaEmbedded, generation: 1, rpcEpoch: 2) }
            do {
                _ = try await executor.executeUserDataMutation(.init(locator: ref, note: "note"), context: ctx, port: store)
                XCTFail("Unavailable/changed embedded epoch committed")
            } catch let error as ActionPortError { XCTAssertEqual(error, epoch == nil ? .unavailable : .staleState) }
            XCTAssertEqual(store.writes, 0)
        }
    }

    func testPreparedRequestCannotBeSubstituted() async throws {
        let source = MutationSource(), store = MutationStore(); store.replacePreparedRequest = true
        let executor = try ActionExecutor(state: source, resolver: source, search: source)
        do {
            _ = try await executor.executeUserDataMutation(.init(locator: ref, note: "note"), context: context(), port: store)
            XCTFail("Substituted prepared request admitted")
        } catch let error as ActionPortError { XCTAssertEqual(error, .invalidResponse) }
        XCTAssertEqual(store.writes, 0)
    }

    func testCancellationDuringPreparationHasNoLateWrite() async throws {
        let source = MutationSource(), store = MutationStore(); store.pause = true
        let executor = try ActionExecutor(state: source, resolver: source, search: source)
        let ctx = context(), request = ActionUserDataMutationRequest(locator: ref, note: "note")
        let task = Task { try await executor.executeUserDataMutation(request, context: ctx, port: store) }
        while store.waiter == nil { await Task.yield() }
        task.cancel()
        do { _ = try await task.value; XCTFail("Cancelled preparation completed") } catch is CancellationError {}
        store.release()
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(store.writes, 0)
    }

    func testDeadlineRacesOnlyEffectFreePreparation() async throws {
        let source = MutationSource(), store = MutationStore(); store.pause = true
        let clock = MutationClock()
        let executor = try ActionExecutor(state: source, resolver: source, search: source, clock: clock)
        let ctx = context(), request = ActionUserDataMutationRequest(locator: ref, note: "note")
        let task = Task { try await executor.executeUserDataMutation(request, context: ctx, port: store) }
        while store.waiter == nil { await Task.yield() }
        clock.advance()
        do { _ = try await task.value; XCTFail("Expired preparation completed") } catch {}
        store.release()
        for _ in 0..<20 { await Task.yield() }
        XCTAssertEqual(store.writes, 0)
    }

    func testTypedMutationUsesExistingExecutorActionBudget() async throws {
        let source = MutationSource(), store = MutationStore()
        let executor = try ActionExecutor(state: source, resolver: source, search: source)
        let ctx = context(maxActions: 1)
        _ = try await executor.executeUserDataMutation(.init(locator: ref, favorite: true), context: ctx, port: store)
        do {
            _ = try await executor.executeUserDataMutation(.init(locator: ref, favorite: false), context: ctx, port: store)
            XCTFail("Shared action budget exceeded")
        } catch let error as ActionEngineFailure { XCTAssertEqual(error.code, "action_budget_exceeded") }
        XCTAssertEqual(store.writes, 1)
    }

    func testGenericMutationAdmissionRemainsClosedWithNewScope() async throws {
        let source = MutationSource(), store = MutationStore()
        let executor = try ActionExecutor(state: source, resolver: source, search: source)
        let result = await executor.execute(.init(action: "notes.saveDraft", arguments: [
            "draftRef": .string("transport-value"), "confirmationToken": .string("not-authority")]), context: context())
        XCTAssertNotEqual(result.status, .completed)
        XCTAssertFalse(ActionRegistry.implemented.contains("notes.saveDraft"))
        XCTAssertEqual(try ActionRegistry().descriptors.count, 29)
        XCTAssertEqual(store.preparations, 0)
    }
}
