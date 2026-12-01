import Foundation
import XCTest
@testable import OtzariaActionCore

@MainActor
private final class NativeLifetimeSource: ActionBackendStatePort, ActionResolverPort, ActionSearchPort {
    var pause = false
    var waiter: CheckedContinuation<Void, Never>?
    func snapshot() async throws -> ActionBackendSnapshot { .init(backend: .otzaria, generation: 1) }
    func report(for backend: ActionBackendID) async throws -> ActionBackendReport { throw ActionPortError.notSupported }
    func assess(action: String, arguments: ActionObject, invocation: ActionPortInvocation) async throws -> ActionCapabilityAssessment {
        .init(registered: true, supported: true, availableNow: true)
    }
    func resolveWork(_ query: ActionResolveWorkQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionWorkRef> {
        if pause { await withCheckedContinuation { waiter = $0 } }
        return .unique(.init(backend: query.backend, workKey: "fixture:work"))
    }
    func release() { pause = false; let captured = waiter; waiter = nil; captured?.resume() }
    func resolveReference(_ query: ActionResolveReferenceQuery, invocation: ActionPortInvocation) async throws -> ActionResolution<ActionTextRef> { throw ActionPortError.notSupported }
    func validateDestination(_ destination: ActionReaderDestination, invocation: ActionPortInvocation) async throws -> ActionReaderDestination { destination }
    func search(_ query: ActionSearchQuery, invocation: ActionPortInvocation) async throws -> ActionSearchPage { throw ActionPortError.notSupported }
}

private final class NativeLifetimeClock: ActionClock, @unchecked Sendable {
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
    func expire() {
        let pending = lock.withLock {
            time += 30_000_000_000
            let pending = sleepers; sleepers.removeAll(); return pending
        }
        for continuation in pending { continuation.resume() }
    }
}

@MainActor
final class NativeInvocationLifetimeTests: XCTestCase {
    private func context(origin: ActionOrigin = .appIntent, correlation: UUID = UUID(),
                         rights: Set<ActionBackendID> = [.otzaria]) -> ActionExecutionContext {
        .init(subjectID: "native-lifetime-test", correlationID: correlation, origin: origin,
            allowedBackends: [.otzaria], contentRights: rights, scopes: [.discovery, .contentRead], pairedDeviceAvailable: true, maxActions: 1)
    }
    private func request() -> ActionRequest {
        .init(action: "catalog.resolveWork", arguments: ["backend": .string("otzaria"), "query": .string("fixture")],
            expectedBackend: .otzaria, requestedPresentation: .headless)
    }

    func testRetainedNativeExecutorReleasesOnlyItsCompletedInvocations() async throws {
        let source = NativeLifetimeSource()
        let executor = try ActionExecutor(state: source, resolver: source, search: source, ledgerCapacity: 1)
        for _ in 0..<12 {
            let context = context()
            let result = await executor.execute(request(), context: context)
            XCTAssertEqual(result.status, .completed)
            await executor.finishNativeInvocation(context)
        }
    }

    func testGenericOriginAndChangedAuthorityCannotRetireOriginalBudget() async throws {
        for origin in [ActionOrigin.inApp, .mcp, .appIntent] {
            let source = NativeLifetimeSource()
            let executor = try ActionExecutor(state: source, resolver: source, search: source, ledgerCapacity: 1)
            let original = context(origin: origin)
            let result = await executor.execute(request(), context: original)
            XCTAssertEqual(result.status, .completed)
            let attempted = origin == .appIntent
                ? context(correlation: original.correlationID, rights: []) : original
            await executor.finishNativeInvocation(attempted)
            let next = await executor.execute(request(), context: context())
            XCTAssertNotEqual(next.status, .completed)
            XCTAssertEqual(next.error?.code, "request_ledger_full")
        }
    }

    func testRequestedRetirementWaitsForActualActiveCallAndWorker() async throws {
        let source = NativeLifetimeSource(); source.pause = true
        let executor = try ActionExecutor(state: source, resolver: source, search: source, ledgerCapacity: 1)
        let original = context(), request = request()
        let task = Task { await executor.execute(request, context: original) }
        while source.waiter == nil { await Task.yield() }
        await executor.finishNativeInvocation(original)
        let blocked = await executor.execute(self.request(), context: context())
        XCTAssertEqual(blocked.error?.code, "request_ledger_full")
        source.release()
        let finished = await task.value
        XCTAssertEqual(finished.status, .completed)
        let next = await executor.execute(self.request(), context: context())
        XCTAssertEqual(next.status, .completed)
    }

    func testTimedOutWorkerKeepsCapacityUntilOriginalWorkerActuallyFinishes() async throws {
        let source = NativeLifetimeSource(); source.pause = true
        let clock = NativeLifetimeClock()
        let executor = try ActionExecutor(state: source, resolver: source, search: source, clock: clock, ledgerCapacity: 1)
        let original = context(), request = request()
        let task = Task { await executor.execute(request, context: original) }
        while source.waiter == nil { await Task.yield() }
        clock.expire()
        let timedOut = await task.value
        XCTAssertNotEqual(timedOut.status, .completed)
        await executor.finishNativeInvocation(original)
        let blocked = await executor.execute(self.request(), context: context())
        XCTAssertEqual(blocked.error?.code, "request_ledger_full")
        source.release()
        var completed = false
        for _ in 0..<100 {
            let next = await executor.execute(self.request(), context: context())
            if next.status == .completed { completed = true; break }
            await Task.yield()
        }
        XCTAssertTrue(completed, "Original worker completion releases the retired native context")
    }
}
