import Foundation
import XCTest
@testable import iTorahCommunicationKit

final class CommunicationTests: XCTestCase {
    func testHebrewAnchorRoundTrip() throws {
        let value = StudyAnchor(bookID: "ברכות", locationID: "ב ע״א", sequence: 1)
        XCTAssertEqual(StudyAnchor.decode(try JSONEncoder().encode(value)), value)
    }
    func testRejectsEmptyInvalidAndOversizedAnchor() throws {
        let invalid = StudyAnchor(bookID: "", locationID: "2a", sequence: 1)
        XCTAssertNil(StudyAnchor.decode(try JSONEncoder().encode(invalid)))
        XCTAssertNil(StudyAnchor.decode(Data(repeating: 65, count: 2049)))
        XCTAssertNil(StudyAnchor.decode(Data("{}".utf8)))
        let future = Data(#"{"version":2,"bookID":"x","locationID":"y","sequence":1}"#.utf8)
        XCTAssertNil(StudyAnchor.decode(future))
    }
    func testTokenTransportPolicy() {
        func valid(_ s: String, _ token: String = "opaque") -> Bool {
            CommunicationCredentials(serverURL: URL(string: s)!, token: token).isValid
        }
        XCTAssertTrue(valid("wss://example.org"))
        XCTAssertTrue(valid("ws://127.0.0.1:7880"))
        XCTAssertFalse(valid("ws://example.org"))
        XCTAssertFalse(valid("http://example.org"))
        XCTAssertFalse(valid("wss://example.org", ""))
        XCTAssertFalse(valid("wss://user:password@example.org"))
    }
}
