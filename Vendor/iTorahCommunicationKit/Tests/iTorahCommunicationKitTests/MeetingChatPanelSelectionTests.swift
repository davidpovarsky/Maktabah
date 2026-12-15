import Foundation
import XCTest
@testable import iTorahCommunicationKit

/// Selection-boundary tests only. Canonical chat/API/RTC behavior is tested by MeetingChatTests.
final class MeetingChatPanelSelectionTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1000)
    private let room = MeetingChatAudience(roomID: "acceptance-room")
    private var privateAudience: MeetingChatAudience {
        .init(roomID: room.roomID, recipientIdentity: "chosen-recipient")
    }
    private func file(_ id: String = "chosen-upload", audience: MeetingChatAudience? = nil,
                      expiresAt: Date? = nil, title: String = "Chosen acceptance PDF") -> MeetingChatFileSelection {
        .init(fileID: id, title: title, audience: audience ?? room,
              expiresAt: expiresAt ?? now.addingTimeInterval(60))
    }
    private func source(audience: MeetingChatAudience? = nil, expiresAt: Date? = nil) throws -> MeetingChatSourceSelection {
        let wire = try XCTUnwrap(StudyFixtureResources.vectors()[0]["json"] as? String)
        let event = try XCTUnwrap(StudyShareContract.decodeEvent(Data(wire.utf8)))
        return .init(source: .init(shareID: "chosen-source", anchor: event.anchor),
                     title: "Selected contract fixture", audience: audience ?? room,
                     expiresAt: expiresAt ?? now.addingTimeInterval(60))
    }
    private func assertFailure<T>(_ expected: MeetingChatSelectionFailure,
                                  _ action: @autoclosure () throws -> T,
                                  file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertThrowsError(try action(), file: file, line: line) { error in
            XCTAssertEqual(error as? MeetingChatSelectionFailure, expected, file: file, line: line)
        }
    }

    func testChosenFilesPreserveCanonicalIDsAndOrdering() throws {
        let chosen = [file("second-selected"), file("first-selected")]
        XCTAssertEqual(try MeetingChatSelectionPolicy.fileIDs(chosen, for: room, now: now),
                       ["second-selected", "first-selected"])
    }
    func testPrivateFileCannotSilentlyBecomeRoomWide() {
        assertFailure(.wrongRecipient,
            try MeetingChatSelectionPolicy.fileIDs([file(audience: privateAudience)], for: room, now: now))
    }
    func testPrivateSelectionCannotMoveToAnotherRecipient() {
        let other = MeetingChatAudience(roomID: room.roomID, recipientIdentity: "another-recipient")
        assertFailure(.wrongRecipient,
            try MeetingChatSelectionPolicy.fileIDs([file(audience: privateAudience)], for: other, now: now))
    }
    func testSelectionsCannotCrossRoomsEvenWithSameRecipient() {
        let other = MeetingChatAudience(roomID: "another-room", recipientIdentity: privateAudience.recipientIdentity)
        assertFailure(.wrongRoom,
            try MeetingChatSelectionPolicy.fileIDs([file(audience: privateAudience)], for: other, now: now))
    }
    func testSelectionIsRevalidatedAfterTimeSpentInPicker() throws {
        let chosen = file(expiresAt: now.addingTimeInterval(1))
        XCTAssertEqual(try MeetingChatSelectionPolicy.fileIDs([chosen], for: room, now: now), ["chosen-upload"])
        assertFailure(.expired,
            try MeetingChatSelectionPolicy.fileIDs([chosen], for: room, now: now.addingTimeInterval(1)))
    }
    func testFileBoundsRejectExcessAndDuplicateSelections() throws {
        let eight = (0..<8).map { file("selected-\($0)") }
        XCTAssertEqual(try MeetingChatSelectionPolicy.fileIDs(eight, for: room, now: now).count, 8)
        assertFailure(.tooManyFiles,
            try MeetingChatSelectionPolicy.fileIDs(eight + [file("ninth")], for: room, now: now))
        assertFailure(.duplicateFile,
            try MeetingChatSelectionPolicy.fileIDs([file(), file()], for: room, now: now))
    }
    func testInvalidIDsDisplayMetadataAndNonfiniteExpiryAreRefused() {
        for selected in [file(""), file("line\nbreak"), file(title: ""),
                         file(title: "line\nbreak"),
                         file(expiresAt: Date(timeIntervalSince1970: .infinity))] {
            assertFailure(.invalidReference,
                try MeetingChatSelectionPolicy.fileIDs([selected], for: room, now: now))
        }
        assertFailure(.invalidReference,
            try MeetingChatSelectionPolicy.fileIDs([file()], for: .init(roomID: ""), now: now))
    }
    func testSourceMustKeepSameAudienceAndCanonicalAnchor() throws {
        let chosen = try source(audience: privateAudience)
        XCTAssertEqual(try MeetingChatSelectionPolicy.source(chosen, for: privateAudience, now: now), chosen.source)
        assertFailure(.wrongRecipient,
            try MeetingChatSelectionPolicy.source(chosen, for: room, now: now))
        assertFailure(.wrongRoom,
            try MeetingChatSelectionPolicy.source(chosen,
                for: .init(roomID: "another-room", recipientIdentity: privateAudience.recipientIdentity), now: now))
    }
    func testSourceExpiryAndInvalidShareReferenceAreRefused() throws {
        let chosen = try source(expiresAt: now)
        assertFailure(.expired, try MeetingChatSelectionPolicy.source(chosen, for: room, now: now))
        let invalid = MeetingChatSourceSelection(source: .init(shareID: "", anchor: chosen.source.anchor),
            title: chosen.title, audience: room, expiresAt: now.addingTimeInterval(60))
        assertFailure(.invalidReference, try MeetingChatSelectionPolicy.source(invalid, for: room, now: now))
    }
    func testNoSelectionDoesNotInventAnAttachmentOrSource() throws {
        XCTAssertEqual(try MeetingChatSelectionPolicy.fileIDs([], for: room, now: now), [])
        XCTAssertNil(try MeetingChatSelectionPolicy.source(nil, for: room, now: now))
    }
}
