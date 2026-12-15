import Foundation
import XCTest
@testable import iTorahCommunicationKit

final class StudyCanonicalStateTests: XCTestCase {
    private func snapshot(eventID: String = "selected-event", presenter: String = "host",
                          epoch: String = "1", sequence: String = "10", shareID: String = "selected-share",
                          expiresAt: Double = 2_000_000) throws -> StudyCanonicalRoomState {
        let wire = try XCTUnwrap(StudyFixtureResources.vectors()[0]["json"] as? String)
        let anchor = try XCTUnwrap(StudyShareContract.decodeEvent(Data(wire.utf8))).anchor
        let event = StudyShareEvent(eventID: eventID, roomID: "room", presenterID: presenter,
            presenterEpoch: epoch, sequence: sequence, anchor: anchor)
        return StudyCanonicalRoomState(roomID: "room", presenterIdentity: presenter, presenterEpoch: epoch,
            studySequence: sequence, study: StudyPersistedShare(event: event, shareID: shareID),
            ended: false, expiresAt: expiresAt,
            member: StudyCanonicalMember(identity: "viewer", role: "participant", admission: "admitted"))
    }

    private func followedState(_ snapshot: StudyCanonicalRoomState) throws -> StudyShareSyncState {
        var state = try XCTUnwrap(StudyShareSyncState(roomID: snapshot.roomID, localIdentity: snapshot.member.identity,
            presenterID: snapshot.presenterIdentity, presenterEpoch: snapshot.presenterEpoch, following: true))
        XCTAssertTrue(state.receiveCanonical(try XCTUnwrap(snapshot.study).event,
            authenticatedSenderID: snapshot.presenterIdentity).applied)
        return state
    }

    func testCapabilityCompletionRejectsSupersededEventWithSameAnchor() throws {
        let captured = try snapshot()
        let next = try snapshot(eventID: "next-event", sequence: "11")
        XCTAssertEqual(captured.study?.event.anchor, next.study?.event.anchor)
        XCTAssertFalse(next.hasSameStudySelection(as: captured),
            "A capability result started for the previous event must not attach to its replacement")
        let changedEventID = try snapshot(eventID: "replacement-event")
        XCTAssertFalse(changedEventID.hasSameStudySelection(as: captured))
    }

    func testCapabilityCompletionRejectsPresenterEpochChanges() throws {
        let captured = try snapshot()
        let renewed = try snapshot(eventID: "renewed", epoch: "2", sequence: "1")
        XCTAssertEqual(captured.study?.event.anchor, renewed.study?.event.anchor)
        XCTAssertFalse(renewed.hasSameStudySelection(as: captured),
            "The same presenter and anchor do not preserve the original authority epoch")
        let reassigned = try snapshot(eventID: "reassigned", presenter: "next-host", epoch: "2", sequence: "1")
        XCTAssertFalse(reassigned.hasSameStudySelection(as: captured))
    }

    func testCapabilityCompletionRejectsShareReplacementAndRevocation() throws {
        let captured = try snapshot()
        XCTAssertFalse(try snapshot(shareID: "replacement-share").hasSameStudySelection(as: captured))
        let revoked = StudyCanonicalRoomState(roomID: captured.roomID, presenterIdentity: captured.presenterIdentity,
            presenterEpoch: captured.presenterEpoch, studySequence: captured.studySequence, study: nil,
            ended: false, expiresAt: captured.expiresAt, member: captured.member)
        XCTAssertFalse(revoked.hasSameStudySelection(as: captured))
        XCTAssertFalse(revoked.hasSameStudySelection(as: revoked))
    }

    func testReaderCompletionRejectsNewEventAtSameAnchor() throws {
        let captured = try snapshot()
        var state = try followedState(captured)
        let next = try snapshot(eventID: "next-event", sequence: "11")
        XCTAssertTrue(state.receiveCanonical(try XCTUnwrap(next.study).event,
            authenticatedSenderID: next.presenterIdentity).applied)
        XCTAssertEqual(state.visibleAnchor, captured.study?.event.anchor)
        XCTAssertFalse(next.permitsReaderResolution(from: captured, state: state),
            "A delayed reader resolution belongs to the exact selected event that started it")
        XCTAssertTrue(next.permitsReaderResolution(from: next, state: state))
    }

    func testReaderCompletionRejectsPresenterEpochChangeAtSameAnchor() throws {
        let captured = try snapshot()
        var state = try followedState(captured)
        let next = try snapshot(eventID: "next-epoch", epoch: "2", sequence: "1")
        XCTAssertTrue(state.applyPresenterGrant(roomID: next.roomID,
            presenterID: next.presenterIdentity, presenterEpoch: next.presenterEpoch))
        XCTAssertTrue(state.receiveCanonical(try XCTUnwrap(next.study).event,
            authenticatedSenderID: next.presenterIdentity).applied)
        XCTAssertFalse(next.permitsReaderResolution(from: captured, state: state))
        XCTAssertTrue(next.permitsReaderResolution(from: next, state: state))
    }

    func testReaderCompletionRespectsCurrentFollowAndPrivateReading() throws {
        let captured = try snapshot()
        var state = try followedState(captured)
        XCTAssertTrue(captured.permitsReaderResolution(from: captured, state: state))
        state.setFollowing(false)
        XCTAssertEqual(state.visibleAnchor, captured.study?.event.anchor)
        XCTAssertFalse(captured.permitsReaderResolution(from: captured, state: state))
        let anchor = try XCTUnwrap(captured.study).event.anchor
        XCTAssertTrue(state.setPrivateAnchor(StudyShareAnchor(source: anchor.source,
            locationID: "line:private", contentType: anchor.contentType)))
        XCTAssertFalse(captured.permitsReaderResolution(from: captured, state: state))
        XCTAssertFalse(captured.permitsReaderResolution(from: captured, state: nil))
    }

    func testIdenticalSelectionSurvivesCanonicalExpiryRefresh() throws {
        let captured = try snapshot()
        let refreshed = try snapshot(expiresAt: 3_000_000)
        XCTAssertTrue(refreshed.hasSameStudySelection(as: captured),
            "An ordinary server refresh must not invalidate an unchanged selection")
        XCTAssertTrue(refreshed.permitsReaderResolution(from: captured, state: try followedState(captured)))
    }

    func testCanonicalWireRoundTripAndAdmissionRemainUnchanged() throws {
        let state = try snapshot()
        let data = try JSONEncoder().encode(state)
        XCTAssertEqual(try JSONDecoder().decode(StudyCanonicalRoomState.self, from: data), state)
        let wire = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        let member = try XCTUnwrap(wire["self"] as? [String: Any])
        XCTAssertEqual(member["identity"] as? String, "viewer")
        XCTAssertNil(wire["member"])
        XCTAssertTrue(state.permits(roomID: "room", identity: "viewer", now: Date(timeIntervalSince1970: 1_000)))
        XCTAssertFalse(state.permits(roomID: "room", identity: "viewer", now: Date(timeIntervalSince1970: 2_000)))
        XCTAssertFalse(state.permits(roomID: "room", identity: "other", now: Date(timeIntervalSince1970: 1_000)))
    }
}
