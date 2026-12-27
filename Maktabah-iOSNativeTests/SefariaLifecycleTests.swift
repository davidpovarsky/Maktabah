import XCTest
@testable import Maayanot

@MainActor
final class SefariaLifecycleTests: XCTestCase {
    private final class Host: SefariaJSTransport, Sendable {
        let requests = AsyncStream.makeStream(of: SefariaRPCEnvelope.self)

        func sendToJS(jsonString: String) async throws {
            requests.continuation.yield(try JSONDecoder().decode(SefariaRPCEnvelope.self, from: Data(jsonString.utf8)))
        }
    }

    private func json<T: Encodable>(_ value: T) throws -> String {
        String(decoding: try JSONEncoder().encode(value), as: UTF8.self)
    }

    func testListenerAndReadyWaitForDelayedRegistration() async throws {
        let queue = SefariaHostQueue()
        let bridge = SefariaJSRPCBridge(hostQueue: queue)
        let host = Host()
        let gate = AsyncStream.makeStream(of: Void.self)
        queue.enqueue { for await _ in gate.stream {} }
        bridge.enqueue(.attach, from: host)
        bridge.enqueue(.listeners(true), from: host)
        let ready = bridge.enqueue(.event(try json(SefariaRPCEvent(event: "ready", sequence: 1))), from: host)
        let attached = await bridge.hasTransport
        gate.continuation.finish()
        await ready.value
        XCTAssertFalse(attached)
        let usable = await bridge.isTransportReady
        XCTAssertTrue(usable)
    }

    func testReplacedHostCannotPublishOrClearReadiness() async throws {
        let bridge = SefariaJSRPCBridge()
        let old = Host(), current = Host()
        let ready = try json(SefariaRPCEvent(event: "ready", sequence: 1))
        await bridge.enqueue(.attach, from: old).value
        let epoch = await bridge.sessionEpoch
        bridge.enqueue(.attach, from: current)
        bridge.enqueue(.listeners(true), from: old)
        await bridge.enqueue(.event(ready), from: old).value
        let replaced = bridge.currentSurfaceRuntimeObservation
        XCTAssertFalse(replaced.listeners)
        XCTAssertFalse(replaced.ready)
        do {
            try await bridge.waitForReady(timeoutSeconds: 5, expectedGeneration: epoch)
            XCTFail("An old epoch cannot be used")
        } catch let error as SefariaRPCError {
            XCTAssertEqual(error.code, "SESSION_REPLACED")
        }
        bridge.enqueue(.listeners(true), from: current)
        bridge.enqueue(.event(ready), from: current)
        bridge.enqueue(.event(try json(SefariaRPCEvent(event: "bootstrapError", sequence: 2))), from: old)
        bridge.enqueue(.listeners(false), from: old)
        await bridge.enqueue(.detach, from: old).value
        let usable = await bridge.isTransportReady
        XCTAssertTrue(usable)
    }

    private struct Snapshots: BackendSnapshotStaging {
        func withSnapshotRollback(_ operation: () async throws -> Void) async throws { try await operation() }
        func withSynchronousSnapshotRollback(_ operation: () throws -> Void) throws { try operation() }
        func flushStagedSnapshots() throws {}
    }

    func testImmediateRequestSurvivesSyncSwitch() async throws {
        try await checkSwitch(asyncSwitch: false)
    }

    func testImmediateRequestSurvivesAsyncSwitch() async throws {
        try await checkSwitch(asyncSwitch: true)
    }

    private func checkSwitch(asyncSwitch: Bool) async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let coordinator = BackendCoordinator(defaults: defaults, sessionSnapshots: Snapshots(), initialBackend: .sefariaEmbedded)
        let queue = SefariaHostQueue()
        let bridge = SefariaJSRPCBridge(hostQueue: queue)
        let host = Host()
        await bridge.enqueue(.attach, from: host).value
        var sent = host.requests.stream.makeAsyncIterator()
        var retirements = [Task<Void, Never>]()
        var targetRetired = false
        coordinator.register(.init(id: .sefariaEmbedded, sourceDescription: "", capabilities: [],
            usesNativeMaayanotDataPath: false, invalidateTransientState: { retirements.append(bridge.retireRequests()) }))
        coordinator.register(.init(id: .otzaria, sourceDescription: "", capabilities: [],
            usesNativeMaayanotDataPath: true, invalidateTransientState: { targetRetired = true }))

        let old = Task { try await bridge.call(method: "old", paramsJson: nil) }
        _ = await sent.next()
        let gate = AsyncStream.makeStream(of: Void.self)
        queue.enqueue { for await _ in gate.stream {} }
        defer { gate.continuation.finish() }
        if asyncSwitch {
            struct Rejected: Error {}
            do {
                try await coordinator.commitCheckedAsync(.otzaria, beforeCommit: { throw Rejected() })
                XCTFail("The switch should have failed")
            } catch is Rejected {}
            XCTAssertTrue(retirements.isEmpty)
            XCTAssertEqual(coordinator.activeBackendID, .sefariaEmbedded)
            try await coordinator.commitCheckedAsync(.otzaria)
        } else {
            try coordinator.commitChecked(.otzaria)
        }
        XCTAssertFalse(targetRetired)
        XCTAssertEqual(retirements.count, 1)

        // Return before old cleanup runs. Both RPCs use the same Hermes host and session.
        try coordinator.commitChecked(.sefariaEmbedded)
        XCTAssertTrue(targetRetired)
        XCTAssertEqual(retirements.count, 1)
        let fresh = Task { try await bridge.call(method: "new", paramsJson: nil) }
        let next = await sent.next()
        let request = try XCTUnwrap(next)
        gate.continuation.finish()
        for task in retirements { await task.value }
        let reply = SefariaRPCResponse(requestID: request.requestID, status: "success",
                                       sessionGeneration: request.sessionGeneration)
        await bridge.enqueue(.response(try json(reply)), from: host).value
        let response = try await fresh.value
        XCTAssertEqual(response, reply)
        do {
            _ = try await old.value
            XCTFail("The retiring request completed")
        } catch let error as SefariaRPCError {
            XCTAssertEqual(error.code, "CANCELLED")
        }
    }
}
