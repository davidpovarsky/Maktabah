import XCTest
@testable import iTorahCommunicationKit

@MainActor
private final class SuspendedCredentials {
    var continuation: CheckedContinuation<CommunicationCredentials, Error>?
    func get() async throws -> CommunicationCredentials {
        try await withCheckedThrowingContinuation { continuation = $0 }
    }
    func release() {
        continuation?.resume(returning: CommunicationCredentials(
            serverURL: URL(string: "https://invalid.example")!, token: "unused"))
        continuation = nil
    }
}

final class ConnectionLifecycleTests: XCTestCase {
    @MainActor
    func testHostedPanelLeaveAwaitsOwnerAndCancelsPendingCredentials() async {
        let session = CommunicationSession()
        let provider = SuspendedCredentials()
        let joining = Task { await session.join(using: provider.get) }
        await waitForProvider(provider)
        var exits = 0
        let panel = CommunicationRoomPanel(hostedSession: session, hostedLeave: {
            await session.leave()
            exits += 1
        })
        await panel.leaveRoom()
        XCTAssertEqual(exits, 1)
        XCTAssertFalse(session.busy)
        provider.release()
        await joining.value
        XCTAssertFalse(session.connectionFailed)
        XCTAssertEqual(session.room.connectionState, .disconnected)
    }

    @MainActor
    func testStandalonePanelLeavePreservesCredentialCancellation() async {
        let session = CommunicationSession()
        let provider = SuspendedCredentials()
        let joining = Task { await session.join(using: provider.get) }
        await waitForProvider(provider)
        let panel = CommunicationRoomPanel(session: session, tokenProvider: provider.get)
        await panel.leaveRoom()
        XCTAssertFalse(session.busy)
        provider.release()
        await joining.value
        XCTAssertFalse(session.connectionFailed)
        XCTAssertEqual(session.room.connectionState, .disconnected)
    }

    @MainActor
    private func waitForProvider(_ provider: SuspendedCredentials) async {
        for _ in 0..<100 {
            if provider.continuation != nil { return }
            await Task.yield()
        }
        XCTFail("Credential provider did not suspend")
    }

    @MainActor
    func testLeaveCancelsPendingCredentialRequest() async {
        let session = CommunicationSession()
        let provider = SuspendedCredentials()
        let joining = Task { await session.join(using: provider.get) }
        await waitForProvider(provider)
        XCTAssertTrue(session.busy)
        await session.leave()
        XCTAssertFalse(session.busy, "Leave must finish even while credentials are pending")
        provider.release()
        await joining.value
        XCTAssertFalse(session.connectionFailed, "A canceled attempt must not report a connection failure")
        XCTAssertFalse(session.busy)
        XCTAssertEqual(session.room.connectionState, .disconnected)
    }

    @MainActor
    func testCancellationDoesNotBecomeConnectionFailure() async {
        let session = CommunicationSession()
        let provider = SuspendedCredentials()
        let joining = Task { await session.join(using: provider.get) }
        await waitForProvider(provider)
        joining.cancel()
        provider.release()
        await joining.value
        XCTAssertFalse(session.connectionFailed, "Task cancellation is not a failed connection")
        XCTAssertFalse(session.busy)
        XCTAssertEqual(session.room.connectionState, .disconnected)
    }

    @MainActor
    func testCanceledAttemptCannotResetReplacementAttempt() async {
        let session = CommunicationSession()
        let first = SuspendedCredentials()
        let firstJoin = Task { await session.join(using: first.get) }
        await waitForProvider(first)
        await session.leave()

        let second = SuspendedCredentials()
        let secondJoin = Task { await session.join(using: second.get) }
        await waitForProvider(second)
        first.release()
        await firstJoin.value
        XCTAssertTrue(session.busy, "Old completion must not clear the current attempt")
        XCTAssertFalse(session.connectionFailed, "Old completion must not fail the current attempt")
        await session.leave()
        second.release()
        await secondJoin.value
        XCTAssertFalse(session.busy)
        XCTAssertFalse(session.connectionFailed)
        XCTAssertEqual(session.room.connectionState, .disconnected)
    }
}
