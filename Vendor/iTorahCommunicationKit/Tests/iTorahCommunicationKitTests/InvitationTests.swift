import Foundation
import XCTest
@testable import iTorahCommunicationKit

final class InvitationTests: XCTestCase {
    func testCodeFormat() {
        XCTAssertTrue(InvitationClient.isValidCode(String(repeating: "a", count: 43)))
        XCTAssertFalse(InvitationClient.isValidCode(String(repeating: "a", count: 42)))
        XCTAssertFalse(InvitationClient.isValidCode(String(repeating: "א", count: 43)))
        XCTAssertFalse(InvitationClient.isValidCode(String(repeating: "/", count: 43)))
    }
    func testInvitationTransport() {
        let secure = InvitationConfiguration(brokerURL: URL(string:"https://example.org:8445")!,
                                             signalingURL: URL(string:"wss://example.org:8444")!)
        XCTAssertTrue(secure.isValid)
        XCTAssertFalse(InvitationConfiguration(brokerURL:URL(string:"http://example.org")!,
                                                signalingURL:secure.signalingURL).isValid)
        XCTAssertFalse(InvitationConfiguration(brokerURL:secure.brokerURL,
                                                signalingURL:URL(string:"ws://example.org")!).isValid)
    }
}
