import Dispatch
import Foundation

/// Boundary for the bridge connection lock, held across a simulated cold open.
/// A bounded release lets the original blocking implementation fail normally.
private final class ConnectionHold: @unchecked Sendable {
    let entered = Signal()
    let readAttempt = Signal()
    let finished = Signal()
    let release = DispatchSemaphore(value: 0)
    private let stateLock = NSLock()
    private var holding = true

    var isHolding: Bool { stateLock.withLock { holding } }

    func markReleased() {
        stateLock.withLock { holding = false }
    }
}

private final class Signal: @unchecked Sendable {
    private let lock = NSLock()
    private var fired = false
    private var waiter: CheckedContinuation<Void, Never>?

    func wait() async {
        await withCheckedContinuation { continuation in
            lock.withLock {
                if fired { continuation.resume() }
                else { waiter = continuation }
            }
        }
    }

    func fire() {
        lock.withLock {
            guard !fired else { return }
            fired = true
            waiter?.resume()
            waiter = nil
        }
    }
}

final class OtzariaMaktabahBridge: @unchecked Sendable {
    static let shared = OtzariaMaktabahBridge()
    private let connectionLock = NSRecursiveLock()
    private let stateLock = NSLock()
    private var activeHold: ConnectionHold?
    private var generation: UInt64 = 0
    var currentReadingUnitMode: Mode { Mode() }

    struct Mode { let storageValue = "paragraph" }

    func generationSnapshot() -> UInt64 {
        stateLock.withLock { activeHold?.readAttempt.fire() }
        return connectionLock.withLock { generation }
    }

    func tryGenerationSnapshot() -> UInt64? {
        stateLock.withLock { activeHold?.readAttempt.fire() }
        guard connectionLock.try() else { return nil }
        defer { connectionLock.unlock() }
        return generation
    }

    func incrementGeneration() {
        connectionLock.withLock { generation &+= 1 }
    }

    fileprivate func holdDuringOpen() async -> ConnectionHold {
        let hold = ConnectionHold()
        stateLock.withLock { activeHold = hold }
        Thread.detachNewThread { [self] in
            connectionLock.lock()
            hold.entered.fire()
            _ = hold.release.wait(timeout: .now() + .seconds(1))
            hold.markReleased()
            connectionLock.unlock()
            stateLock.withLock { activeHold = nil }
            hold.finished.fire()
        }
        await hold.entered.wait()
        return hold
    }
}

actor SefariaJSRPCBridge {
    static let shared = SefariaJSRPCBridge()
    var sessionEpoch: UInt64 = 0
    var resourcesAreStable = true
}

@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var activeBackendID = BackendID.otzaria
    var generation: UInt64 = 0
    var graphCalls = 0

    func studyGraph(for section: LibraryTextSection) async throws -> LibraryStudyGraph {
        graphCalls += 1
        return .init(sectionLocator: section.locator, links: [], unanchoredSources: [])
    }

    func studyText(for link: LibraryStudyLink, version: LibraryTextVersionSelection?) async throws -> [LibraryTextSegment] {
        []
    }
}

@main struct StudyResourceClockContentionChecks {
    @MainActor static func main() async throws {
        let bridge = OtzariaMaktabahBridge.shared
        let coordinator = BackendCoordinator()
        let locator = TextLocator(backend: .otzaria, workKey: "book:28", position: .legacyLine(100))
        let section = LibraryTextSection(locator: locator, displayRef: "Fixture", heRef: nil,
            segments: [.init(locator: locator, heRef: nil, primaryText: "מקור", translation: nil)],
            previous: nil, next: nil, versions: [], links: [], origin: .offline)
        let repository = LibraryStudyRepository(coordinator: coordinator)
        var failures: [String] = []

        let coldOpen = await bridge.holdDuringOpen()
        let reading = Task { try await repository.graph(for: section) }
        await coldOpen.readAttempt.wait()
        if !coldOpen.isHolding { failures.append("MainActor was blocked until the cold database open released its lock") }
        coldOpen.release.signal()
        await coldOpen.finished.wait()
        _ = try await reading.value
        if coordinator.graphCalls != 1 { failures.append("The graph must load once after cold open") }

        let cancelledOpen = await bridge.holdDuringOpen()
        let cancelledRead = Task { try await repository.graph(for: section) }
        await cancelledOpen.readAttempt.wait()
        cancelledRead.cancel()
        do {
            _ = try await cancelledRead.value
            failures.append("The cancelled commentary request returned data")
        } catch is CancellationError {}
        if !cancelledOpen.isHolding { failures.append("Cancellation waited for the cold database open lock") }
        cancelledOpen.release.signal()
        await cancelledOpen.finished.wait()
        if coordinator.graphCalls != 1 { failures.append("The cancelled request must not start a graph load") }

        bridge.incrementGeneration()
        _ = try await repository.graph(for: section)
        if coordinator.graphCalls != 2 { failures.append("A new database generation must bypass the old graph cache") }
        if failures.isEmpty {
            print("PASS: responsive cold open, prompt cancellation, and database revision invalidation")
        } else {
            failures.forEach { print("FAIL: \($0)") }
            exit(1)
        }
    }
}
