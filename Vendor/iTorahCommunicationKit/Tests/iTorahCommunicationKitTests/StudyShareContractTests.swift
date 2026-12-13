import Foundation
import XCTest
@testable import iTorahCommunicationKit

final class StudyShareContractTests: XCTestCase {
    private func vectors() throws -> [[String: Any]] {
        try StudyFixtureResources.vectors()
    }
    private func base() throws -> StudyShareEvent {
        let vector = try vectors()[0]
        return try XCTUnwrap(StudyShareContract.decodeEvent(Data((vector["json"] as! String).utf8)))
    }
    func testSharedTypeScriptSwiftWireFixtures() throws {
        for vector in try vectors() {
            let name = vector["name"] as! String
            let decoded = StudyShareContract.decodeEvent(Data((vector["json"] as! String).utf8))
            XCTAssertEqual(decoded != nil, vector["valid"] as! Bool, name)
            if let decoded {
                let bytes = try XCTUnwrap(StudyShareContract.encode(decoded), name)
                XCTAssertEqual(StudyShareContract.decodeEvent(bytes), decoded, name)
            }
        }
    }
    func testUInt64DoesNotCrossThroughFloatingPoint() {
        XCTAssertTrue(StudyShareContract.isUInt64Decimal("18446744073709551615"))
        XCTAssertTrue(StudyShareContract.isUInt64Decimal("9007199254740993"))
        for value in ["18446744073709551616", "-1", "+1", "00", "01", "1.0", "1e5"] {
            XCTAssertFalse(StudyShareContract.isUInt64Decimal(value), value)
        }
    }
    func testOriginalV1RemainsIndependent() throws {
        let anchor = StudyAnchor(bookID: "fixture-book", locationID: "1", sequence: 1)
        let data = try JSONEncoder().encode(anchor)
        XCTAssertEqual(StudyAnchor.decode(data), anchor)
        XCTAssertNil(StudyShareContract.decodeEvent(data))
        XCTAssertEqual(StudyAnchor.topic, "itorah.study.anchor.v1")
    }
    func testFollowOptOutPresenterEpochAndDuplicateProtection() throws {
        let original = try base()
        func event(_ id: String, _ sequence: String, presenter: String? = nil, epoch: String = "1") -> StudyShareEvent {
            StudyShareEvent(eventID: id, roomID: original.roomID, presenterID: presenter ?? original.presenterID,
                            presenterEpoch: epoch, sequence: sequence, anchor: original.anchor)
        }
        var state = try XCTUnwrap(StudyShareSyncState(roomID: original.roomID, localIdentity: "viewer",
                                                       presenterID: original.presenterID, presenterEpoch: "1"))
        XCTAssertTrue(state.receive(event("first", "9007199254740993"), authenticatedSenderID: original.presenterID).accepted)
        XCTAssertNil(state.visibleAnchor)
        state.setFollowing(true)
        XCTAssertEqual(state.visibleAnchor, original.anchor)
        XCTAssertFalse(state.receive(event("first", "9007199254740994"), authenticatedSenderID: original.presenterID).accepted)
        XCTAssertFalse(state.receive(event("old", "9007199254740992"), authenticatedSenderID: original.presenterID).accepted)
        XCTAssertFalse(state.receive(event("wrong-epoch", "1", epoch: "2"), authenticatedSenderID: original.presenterID).accepted)
        state.setFollowing(false)
        XCTAssertTrue(state.applyPresenterGrant(roomID: original.roomID, presenterID: "next", presenterEpoch: "2"))
        let next = state.receive(event("next", "0", presenter: "next", epoch: "2"), authenticatedSenderID: "next")
        XCTAssertTrue(next.accepted)
        XCTAssertFalse(next.applied)
        XCTAssertFalse(state.following)
    }
    func testCapabilityQueryDoesNotIncludePrivateInventory() throws {
        let event = try base()
        let request = StudyShareCapabilityRequest(requestID: "request-1", anchor: event.anchor)
        let data = try JSONEncoder().encode(request)
        XCTAssertEqual(StudyShareContract.decodeCapabilityRequest(data), request)
        var value = try JSONSerialization.jsonObject(with: data) as! [String: Any]
        value["library"] = ["not-for-sharing"]
        XCTAssertNil(StudyShareContract.decodeCapabilityRequest(try JSONSerialization.data(withJSONObject: value)))
        let declined = StudyShareCapabilityResponse(requestID: "request-1", status: .declined)
        let bytes = try JSONEncoder().encode(declined)
        XCTAssertEqual(StudyShareContract.decodeCapabilityResponse(bytes, requestID: "request-1"), declined)
        XCTAssertNil(StudyShareContract.decodeCapabilityResponse(bytes, requestID: "another-request"))
    }
}
