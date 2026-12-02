import Foundation
import XCTest
@testable import ChavrusaUIRoutingHost

/// These exercise the SAME owner used by MaktabahNativeRoutingHost. The carrier
/// below provides a retained completion task, not a chat, dispatcher or engine.
/// UIKit scene construction and the genuine Hanlin drain remain separate gates.
@MainActor final class NativeRoutingRootRetirementTests: XCTestCase, @unchecked Sendable {
    private enum Failure: Error { case originalDrain }

    @MainActor private final class Gate {
        private var entered = false
        private var enteredWaiters: [CheckedContinuation<Void, Never>] = []
        private var continuation: CheckedContinuation<Void, any Error>?

        func wait() async throws {
            try await withCheckedThrowingContinuation { continuation in
                self.continuation = continuation
                markEntered()
            }
        }
        func markEntered() {
            entered = true
            let waiters = enteredWaiters
            enteredWaiters.removeAll()
            for waiter in waiters { waiter.resume() }
        }
        func waitUntilEntered() async {
            if entered { return }
            await withCheckedContinuation { enteredWaiters.append($0) }
        }
        func finish(_ result: Result<Void, any Error> = .success(())) {
            let waiting = continuation
            continuation = nil
            waiting?.resume(with: result)
        }
    }

    @MainActor private final class Carrier {
        let id: String
        private let task: Task<Void, any Error>
        private(set) var retirementRequests = 0
        init(_ id: String, completion: Task<Void, any Error>) { self.id = id; task = completion }
        func retire() -> Task<Void, any Error> { retirementRequests += 1; return task }
    }

    private typealias Root = NativeRoutingRootRetirement<Carrier>

    func testHeldOriginalDrainBlocksReplacementButNotAnotherWindow() async throws {
        let windows = NativeRoutingRootRetirements<Carrier>()
        let originalWindow = NSObject(), otherWindow = NSObject()
        let root = windows.owner(for: originalWindow)
        let gate = Gate()
        let actualClosing = Task { @MainActor in try await gate.wait() }
        let first = Carrier("original", completion: actualClosing)
        let initial = try root.replace()
        _ = try await root.mount(initial, makeOwner: { first }, retireOwner: { $0.retire() })

        // A structurally new root gets the old window's exact retained owner.
        let replacementRoot = windows.owner(for: originalWindow)
        XCTAssertTrue(replacementRoot === root)
        let request = try replacementRoot.replace()
        XCTAssertNil(root.owner)
        XCTAssertEqual(first.retirementRequests, 1)
        await gate.waitUntilEntered()
        var replacementFactories = 0
        let started = Gate()
        let replacement = Task { @MainActor in
            started.markEntered()
            return try await replacementRoot.mount(request, makeOwner: {
                replacementFactories += 1
                return Carrier("replacement", completion: Task { @MainActor in })
            }, retireOwner: { $0.retire() })
        }
        await started.waitUntilEntered()
        XCTAssertEqual(replacementFactories, 0)

        let independent = windows.owner(for: otherWindow)
        XCTAssertFalse(independent === root)
        let otherRequest = try independent.replace()
        let other = try await independent.mount(otherRequest, makeOwner: {
            Carrier("other-window", completion: Task { @MainActor in })
        }, retireOwner: { $0.retire() })
        XCTAssertEqual(other.id, "other-window")
        XCTAssertEqual(replacementFactories, 0)

        gate.finish()
        let completed = try await replacement.value
        XCTAssertEqual(completed.id, "replacement")
        XCTAssertEqual(replacementFactories, 1)
        XCTAssertTrue(root.isCurrent(request))
        XCTAssertFalse(actualClosing.isCancelled)
    }

    func testFailedOriginalDrainStaysBlockingAcrossRepeatedRootReplacement() async throws {
        let windows = NativeRoutingRootRetirements<Carrier>(), window = NSObject()
        let root = windows.owner(for: window), gate = Gate()
        let first = Carrier("original", completion: Task { @MainActor in try await gate.wait() })
        let initial = try root.replace()
        _ = try await root.mount(initial, makeOwner: { first }, retireOwner: { $0.retire() })
        let closing = root.retire(initial)
        await gate.waitUntilEntered()
        gate.finish(.failure(Failure.originalDrain))
        do { try await closing?.value; XCTFail("Original failure must be retained") }
        catch { XCTAssertTrue(error is Failure) }

        var factories = 0
        for _ in 0..<3 {
            let current = windows.owner(for: window)
            XCTAssertTrue(current === root)
            let request = try current.replace()
            do {
                _ = try await current.mount(request, makeOwner: {
                    factories += 1
                    return Carrier("forbidden", completion: Task { @MainActor in })
                }, retireOwner: { $0.retire() })
                XCTFail("Recomposition cannot turn a failed drain into success")
            } catch { XCTAssertTrue(error is Failure) }
            XCTAssertNil(current.owner)
        }
        XCTAssertEqual(factories, 0)
        XCTAssertEqual(first.retirementRequests, 1)
    }

    func testStaleCompletionAndDisappearanceCannotPublishOrRetireSuccessor() async throws {
        let root = Root(), gate = Gate()
        let first = Carrier("original", completion: Task { @MainActor in try await gate.wait() })
        let initial = try root.replace()
        _ = try await root.mount(initial, makeOwner: { first }, retireOwner: { $0.retire() })
        let oldRequest = try root.replace()
        await gate.waitUntilEntered()
        var oldFactories = 0, newFactories = 0
        let old = Task { @MainActor in
            try await root.mount(oldRequest, makeOwner: {
                oldFactories += 1
                return Carrier("stale", completion: Task { @MainActor in })
            }, retireOwner: { $0.retire() })
        }
        let latest = try root.replace()
        let successor = Task { @MainActor in
            try await root.mount(latest, makeOwner: {
                newFactories += 1
                return Carrier("latest", completion: Task { @MainActor in })
            }, retireOwner: { $0.retire() })
        }
        XCTAssertNil(root.retire(oldRequest), "An old onDisappear owns no newer request")
        gate.finish()
        do { _ = try await old.value; XCTFail("Stale completion must not construct an owner") }
        catch { XCTAssertTrue(error is Root.Failure) }
        let mounted = try await successor.value
        XCTAssertEqual(oldFactories, 0)
        XCTAssertEqual(newFactories, 1)
        XCTAssertEqual(mounted.id, "latest")
        XCTAssertNil(root.retire(initial))
        XCTAssertNil(root.retire(oldRequest))
        XCTAssertTrue(root.owner === mounted)
        XCTAssertTrue(root.isCurrent(latest))
        XCTAssertEqual(mounted.retirementRequests, 0)
    }
}
