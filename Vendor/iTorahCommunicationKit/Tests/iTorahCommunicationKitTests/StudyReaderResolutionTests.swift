import Foundation
import XCTest
@testable import iTorahCommunicationKit

/// The real resolver calls this provider. Every suspended request has its own
/// continuation so cancellation of one task cannot release another request.
private actor ControlledReaderLookup: StudyContentEngineLookup {
    enum Behavior: Sendable { case cooperative, ignoresCancellation }
    struct Observation: Sendable {
        let count: Int
        let pendingIDs: [Int]
        let cancelledIDs: [Int]
        let finishedWhileCancelled: [Int: Bool]
    }
    private struct Pending {
        let anchor: StudyShareAnchor
        let continuation: CheckedContinuation<StudySourceAvailability, Error>
    }
    private let behavior: Behavior
    private let starts: [XCTestExpectation]
    private let cancellation: XCTestExpectation?
    private var count = 0
    private var pending: [Int: Pending] = [:]
    private var cancelledIDs: [Int] = []
    private var finishedWhileCancelled: [Int: Bool] = [:]

    init(_ behavior: Behavior, starts: [XCTestExpectation], cancellation: XCTestExpectation? = nil) {
        self.behavior = behavior; self.starts = starts; self.cancellation = cancellation
    }
    func availability(for anchor: StudyShareAnchor) async throws -> StudySourceAvailability {
        count += 1
        let id = count
        do {
            let facts: StudySourceAvailability = try await withTaskCancellationHandler {
                try await withCheckedThrowingContinuation { continuation in
                    pending[id] = Pending(anchor: anchor, continuation: continuation)
                    if starts.indices.contains(id - 1) { starts[id - 1].fulfill() }
                }
            } onCancel: {
                Task { await self.cancelRequest(id) }
            }
            finishedWhileCancelled[id] = Task.isCancelled
            return facts
        } catch {
            finishedWhileCancelled[id] = Task.isCancelled
            throw error
        }
    }
    private func cancelRequest(_ id: Int) {
        cancelledIDs.append(id)
        cancellation?.fulfill()
        if behavior == .cooperative {
            pending.removeValue(forKey: id)?.continuation.resume(throwing: CancellationError())
        }
    }
    func finish(_ id: Int) {
        guard let request = pending.removeValue(forKey: id) else { return }
        request.continuation.resume(returning: StudySourceAvailability(local:
            StudyLocalContent(source: request.anchor.source, locationID: request.anchor.locationID,
                readable: true, handle: "lookup-\(id)")))
    }
    func observation() -> Observation {
        Observation(count: count, pendingIDs: pending.keys.sorted(), cancelledIDs: cancelledIDs,
            finishedWhileCancelled: finishedWhileCancelled)
    }
}

final class StudyReaderResolutionTests: XCTestCase {
    private func anchor() throws -> StudyShareAnchor {
        let wire = try XCTUnwrap(StudyFixtureResources.vectors()[0]["json"] as? String)
        return try XCTUnwrap(StudyShareContract.decodeEvent(Data(wire.utf8))).anchor
    }
    private func resolver(_ lookup: ControlledReaderLookup) -> StudyContentAvailabilityResolver {
        StudyContentAvailabilityResolver(lookup: lookup,
            policy: StudyContentResolutionPolicy(maxTransferBytes: 0, allowedRemoteOrigins: []))
    }

    @MainActor
    func testCancelSignalsOnlyTheOwnedLookup() async throws {
        let first = expectation(description: "reader lookup started")
        let other = expectation(description: "unrelated lookup started")
        let cancelled = expectation(description: "owned lookup cancellation observed")
        let lookup = ControlledReaderLookup(.cooperative, starts: [first, other], cancellation: cancelled)
        let sourceResolver = resolver(lookup), selected = try anchor()
        let reader = StudyReaderResolution()
        var deliveries = 0
        let owned = Task {
            try await reader.perform(selected, using: sourceResolver, validate: { true },
                deliver: { _ in deliveries += 1 })
        }
        await fulfillment(of: [first], timeout: 2)
        let unrelated = Task { try await sourceResolver.resolve(selected) }
        await fulfillment(of: [other], timeout: 2)
        reader.cancel()
        await fulfillment(of: [cancelled], timeout: 2)
        await lookup.finish(1) // Drains the request even if a broken implementation did not cancel it.
        let ownedResult = await owned.result
        let beforeOtherFinishes = await lookup.observation()
        await lookup.finish(2)
        let unrelatedResult = await unrelated.result
        try ownedResult.get()
        XCTAssertEqual(try unrelatedResult.get().transferBytes, 0)
        let observation = await lookup.observation()
        XCTAssertEqual(beforeOtherFinishes.pendingIDs, [2])
        XCTAssertEqual(observation.count, 2)
        XCTAssertEqual(observation.cancelledIDs, [1])
        XCTAssertEqual(observation.finishedWhileCancelled[1], true)
        XCTAssertEqual(observation.finishedWhileCancelled[2], false)
        XCTAssertEqual(deliveries, 0)
    }

    @MainActor
    func testCancelledNoncooperativeLookupCannotDeliver() async throws {
        let started = expectation(description: "lookup started")
        let cancelled = expectation(description: "cancellation observed but ignored")
        let lookup = ControlledReaderLookup(.ignoresCancellation, starts: [started], cancellation: cancelled)
        let sourceResolver = resolver(lookup), selected = try anchor()
        let reader = StudyReaderResolution()
        var deliveries = 0
        let owned = Task {
            try await reader.perform(selected, using: sourceResolver, validate: { true },
                deliver: { _ in deliveries += 1 })
        }
        await fulfillment(of: [started], timeout: 2)
        reader.cancel()
        await fulfillment(of: [cancelled], timeout: 2)
        let pending = await lookup.observation()
        XCTAssertEqual(pending.pendingIDs, [1])
        await lookup.finish(1) // Provider deliberately returns a valid local result after cancellation.
        try await owned.value
        let observation = await lookup.observation()
        XCTAssertEqual(observation.cancelledIDs, [1])
        XCTAssertEqual(observation.finishedWhileCancelled[1], true)
        XCTAssertEqual(deliveries, 0)
    }

    @MainActor
    func testReplacementCancelsPreviousLookupAndDeliversOnlyLatest() async throws {
        let first = expectation(description: "first lookup started")
        let second = expectation(description: "replacement lookup started")
        let cancelled = expectation(description: "superseded lookup cancellation observed")
        let lookup = ControlledReaderLookup(.ignoresCancellation, starts: [first, second], cancellation: cancelled)
        let sourceResolver = resolver(lookup), selected = try anchor()
        let reader = StudyReaderResolution()
        var deliveries: [String] = []
        func deliver(_ resolution: StudyContentResolution) {
            if case let .local(content) = resolution { deliveries.append(content.handle) }
        }
        let old = Task {
            try await reader.perform(selected, using: sourceResolver, validate: { true }, deliver: { deliver($0) })
        }
        await fulfillment(of: [first], timeout: 2)
        let current = Task {
            try await reader.perform(selected, using: sourceResolver, validate: { true }, deliver: { deliver($0) })
        }
        await fulfillment(of: [second, cancelled], timeout: 2)
        await lookup.finish(2)
        let currentResult = await current.result
        XCTAssertEqual(deliveries, ["lookup-2"])
        await lookup.finish(1)
        let oldResult = await old.result
        try currentResult.get(); try oldResult.get()
        let observation = await lookup.observation()
        XCTAssertEqual(observation.cancelledIDs, [1])
        XCTAssertEqual(observation.finishedWhileCancelled[1], true)
        XCTAssertEqual(observation.finishedWhileCancelled[2], false)
        XCTAssertEqual(deliveries, ["lookup-2"])
    }

    @MainActor
    func testParentCancellationStillPropagatesToOwnedLookup() async throws {
        let started = expectation(description: "lookup started")
        let cancelled = expectation(description: "parent cancellation reached lookup")
        let lookup = ControlledReaderLookup(.cooperative, starts: [started], cancellation: cancelled)
        let sourceResolver = resolver(lookup), selected = try anchor()
        let reader = StudyReaderResolution()
        var deliveries = 0
        let parent = Task {
            try await reader.perform(selected, using: sourceResolver, validate: { true },
                deliver: { _ in deliveries += 1 })
        }
        await fulfillment(of: [started], timeout: 2)
        parent.cancel()
        await fulfillment(of: [cancelled], timeout: 2)
        await lookup.finish(1)
        do { try await parent.value; XCTFail("Parent cancellation must propagate") }
        catch is CancellationError {}
        let observation = await lookup.observation()
        XCTAssertEqual(observation.cancelledIDs, [1])
        XCTAssertEqual(observation.finishedWhileCancelled[1], true)
        XCTAssertEqual(deliveries, 0)
    }

    @MainActor
    func testCompletionStillRequiresCurrentContinuationContext() async throws {
        let started = expectation(description: "lookup started")
        let lookup = ControlledReaderLookup(.cooperative, starts: [started])
        let sourceResolver = resolver(lookup), selected = try anchor()
        let reader = StudyReaderResolution()
        var validations = 0, deliveries = 0
        let owned = Task {
            try await reader.perform(selected, using: sourceResolver,
                validate: { validations += 1; return false }, deliver: { _ in deliveries += 1 })
        }
        await fulfillment(of: [started], timeout: 2)
        await lookup.finish(1)
        try await owned.value
        let observation = await lookup.observation()
        XCTAssertEqual(observation.cancelledIDs, [])
        XCTAssertEqual(observation.finishedWhileCancelled[1], false)
        XCTAssertEqual(validations, 1)
        XCTAssertEqual(deliveries, 0)
    }
}
