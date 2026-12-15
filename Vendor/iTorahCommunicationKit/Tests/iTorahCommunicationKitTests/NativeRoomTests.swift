import Foundation
import XCTest
@preconcurrency import LiveKit
@testable import iTorahCommunicationKit

final class NativeRoomTests: XCTestCase {
    @MainActor
    private func eventually(_ condition: @MainActor () -> Bool) async -> Bool {
        for _ in 0..<60 {
            if condition() { return true }
            try? await Task.sleep(nanoseconds: 200_000_000)
        }
        return condition()
    }

    @MainActor
    func testNativeRoomStudyAnchorAndMedia() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let address = env["ITC_TEST_URL"], let url = URL(string: address),
              let tokenA = env["ITC_TEST_TOKEN_A"], let tokenB = env["ITC_TEST_TOKEN_B"]
        else { throw XCTSkip("Requires isolated LiveKit pilot server") }

        let a = CommunicationSession()
        let b = CommunicationSession()
        await a.join { CommunicationCredentials(serverURL: url, token: tokenA) }
        await b.join { CommunicationCredentials(serverURL: url, token: tokenB) }
        do {
            XCTAssertEqual(a.room.connectionState, .connected)
            XCTAssertEqual(b.room.connectionState, .connected)
            let participantsReady = await eventually {
                a.room.remoteParticipants.values.contains { $0.identity?.stringValue == "native-b" } &&
                b.room.remoteParticipants.values.contains { $0.identity?.stringValue == "native-a" }
            }
            XCTAssertTrue(participantsReady, "Both native Swift clients see each other")
            XCTAssertFalse(a.room.localParticipant.isCameraEnabled())
            XCTAssertFalse(a.room.localParticipant.isMicrophoneEnabled())

            let first = StudyAnchor(bookID: "ברכות", locationID: "ב ע״א", sequence: 2)
            try await a.publish(first)
            let receivedFirst = await eventually { b.lastRemoteAnchor == first }
            XCTAssertTrue(receivedFirst, "A → B Hebrew anchor")
            let reply = StudyAnchor(bookID: "שבת", locationID: "כא ע״ב", sequence: 1)
            try await b.publish(reply)
            let receivedReply = await eventually { a.lastRemoteAnchor == reply }
            XCTAssertTrue(receivedReply, "B → A Hebrew anchor")

            try await a.publish(StudyAnchor(bookID: "ברכות", locationID: "stale", sequence: 1))
            try? await Task.sleep(nanoseconds: 600_000_000)
            XCTAssertEqual(b.lastRemoteAnchor, first, "Older anchor must not overwrite newer one")

            let videoReceived = await eventually {
                [a, b].allSatisfy { session in
                    session.room.remoteParticipants.values
                        .filter { $0.identity?.stringValue == "demo-publisher" }
                        .contains { participant in
                            participant.trackPublications.values.contains {
                                $0.kind == .video && $0.isSubscribed && $0.track != nil
                            }
                        }
                }
            }
            XCTAssertTrue(videoReceived, "Both native Swift clients subscribe to real demo video")
        } catch {
            await a.leave()
            await b.leave()
            throw error
        }
        await a.leave()
        await b.leave()
        XCTAssertEqual(a.room.connectionState, .disconnected)
        XCTAssertEqual(b.room.connectionState, .disconnected)
    }
    @MainActor
    func testCancelInFlightJoinDrainsOriginalRoom() async throws {
        let env = ProcessInfo.processInfo.environment
        guard let address = env["ITC_TEST_URL"], let url = URL(string: address),
              let token = env["ITC_TEST_TOKEN_A"] else {
            throw XCTSkip("Requires isolated LiveKit pilot server")
        }
        let session = CommunicationSession()
        let joining = Task {
            await session.join { CommunicationCredentials(serverURL: url, token: token) }
        }
        var observedConnecting = false
        for _ in 0..<500 {
            if session.room.connectionState == .connecting {
                observedConnecting = true
                break
            }
            if session.room.connectionState == .connected { break }
            try? await Task.sleep(nanoseconds: 1_000_000)
        }
        XCTAssertTrue(observedConnecting, "The actual SDK must enter connecting before cancellation")
        await session.leave()
        await joining.value
        XCTAssertEqual(session.room.connectionState, .disconnected)
        XCTAssertFalse(session.busy)
        XCTAssertFalse(session.connectionFailed)
        // Reuse only after the canceled SDK operation and cleanup have both drained.
        await session.join { CommunicationCredentials(serverURL: url, token: token) }
        XCTAssertEqual(session.room.connectionState, .connected)
        await session.leave()
        XCTAssertEqual(session.room.connectionState, .disconnected)
    }

}
