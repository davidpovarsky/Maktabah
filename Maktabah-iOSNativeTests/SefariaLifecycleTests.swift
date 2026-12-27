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

    private func nextRequest(_ host: Host) async throws -> SefariaRPCEnvelope {
        let arrived = expectation(description: "RPC dispatched to host")
        let receive = Task {
            var sent = host.requests.stream.makeAsyncIterator()
            let request = await sent.next()
            arrived.fulfill()
            return request
        }
        await fulfillment(of: [arrived], timeout: 10)
        receive.cancel()
        let request = await receive.value
        return try XCTUnwrap(request)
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

    func testQueuedReplacementCannotBorrowOldReadiness() async throws {
        let queue = SefariaHostQueue()
        let bridge = SefariaJSRPCBridge(hostQueue: queue)
        let host = Host()
        bridge.enqueue(.attach, from: host)
        bridge.enqueue(.listeners(true), from: host)
        await bridge.enqueue(.event(try json(SefariaRPCEvent(event: "ready", sequence: 1))), from: host).value
        let ready = await bridge.isTransportReady
        XCTAssertTrue(ready)
        let gate = AsyncStream.makeStream(of: Void.self)
        queue.enqueue { for await _ in gate.stream {} }
        let attached = bridge.enqueue(.attach, from: Host())
        let borrowed = await bridge.isTransportReady
        gate.continuation.finish()
        await attached.value
        XCTAssertFalse(borrowed)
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
        // This target reads a plain async closure as nonisolated(nonsending); the app's protocol means @concurrent.
        func withSnapshotRollback(_ operation: @concurrent () async throws -> Void) async throws { try await operation() }
        func withSynchronousSnapshotRollback(_ operation: () throws -> Void) throws { try operation() }
        func flushStagedSnapshots() throws {}
    }

    func testImmediateRequestSurvivesSyncSwitch() async throws {
        try await checkSwitch(asyncSwitch: false)
    }

    func testImmediateRequestSurvivesAsyncSwitch() async throws {
        try await checkSwitch(asyncSwitch: true)
    }

    func testRetiredMutationCannotCancelFreshRequest() async throws {
        try await checkSwitch(asyncSwitch: false, method: "downloads.remove")
    }

    private func checkSwitch(asyncSwitch: Bool, method: String = "old") async throws {
        let suite = UUID().uuidString
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let coordinator = BackendCoordinator(defaults: defaults, sessionSnapshots: Snapshots(), initialBackend: .sefariaEmbedded)
        let queue = SefariaHostQueue()
        let bridge = SefariaJSRPCBridge(hostQueue: queue)
        let host = Host()
        await bridge.enqueue(.attach, from: host).value
        var targetRetired = false
        SefariaMobileEmbeddedBackend.shared.register(with: coordinator, bridge: bridge)
        coordinator.register(.init(id: .otzaria, sourceDescription: "", capabilities: [],
            usesNativeMaayanotDataPath: true, invalidateTransientState: { targetRetired = true }))

        let old = Task { try await bridge.call(method: method, paramsJson: nil) }
        defer { old.cancel() }
        _ = try await nextRequest(host)
        let gate = AsyncStream.makeStream(of: Void.self)
        queue.enqueue { for await _ in gate.stream {} }
        defer { gate.continuation.finish() }
        if asyncSwitch {
            struct Rejected: Error {}
            do {
                try await coordinator.commitCheckedAsync(.otzaria, beforeCommit: { throw Rejected() })
                XCTFail("The switch should have failed")
            } catch is Rejected {}
            XCTAssertFalse(targetRetired)
            XCTAssertEqual(coordinator.activeBackendID, .sefariaEmbedded)
            try await coordinator.commitCheckedAsync(.otzaria)
        } else {
            try coordinator.commitChecked(.otzaria)
        }
        XCTAssertFalse(targetRetired)

        // Return before old cleanup runs. Both RPCs use the same Hermes host and session.
        try coordinator.commitChecked(.sefariaEmbedded)
        XCTAssertTrue(targetRetired)
        let fresh = Task { try await bridge.call(method: "new", paramsJson: nil) }
        defer { fresh.cancel() }
        let request = try await nextRequest(host)
        gate.continuation.finish()
        await queue.enqueue {}.value
        do {
            _ = try await old.value
            XCTFail("The retiring request completed")
        } catch let error as SefariaRPCError {
            XCTAssertEqual(error.code, "CANCELLED")
        }
        let reply = SefariaRPCResponse(requestID: request.requestID, status: "success",
                                       sessionGeneration: request.sessionGeneration)
        await bridge.enqueue(.response(try json(reply)), from: host).value
        let response = try await fresh.value
        XCTAssertEqual(response, reply)
    }
}
