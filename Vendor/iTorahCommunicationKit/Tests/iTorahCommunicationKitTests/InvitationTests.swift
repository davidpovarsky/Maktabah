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
    func testCentralITorahAPIPath() {
        let signaling = URL(string: "wss://api.itorah.pp.ua")!
        func accepts(_ broker: String, signal: URL? = nil) -> Bool {
            InvitationConfiguration(brokerURL: URL(string: broker)!,
                                    signalingURL: signal ?? signaling).isValid
        }
        XCTAssertTrue(accepts("https://api.itorah.pp.ua/meetings"))
        XCTAssertTrue(accepts("https://api.itorah.pp.ua:443/meetings"))
        XCTAssertFalse(accepts("https://example.org/meetings"))
        XCTAssertFalse(accepts("https://api.itorah.pp.ua:8445/meetings"))
        XCTAssertFalse(accepts("https://api.itorah.pp.ua/meetings/other"))
        XCTAssertFalse(accepts("https://api.itorah.pp.ua/%6deetings"))
        XCTAssertFalse(accepts("https://api.itorah.pp.ua/meetings?x=1"))
        XCTAssertFalse(accepts("https://api.itorah.pp.ua/meetings",
                               signal: URL(string: "wss://api.itorah.pp.ua/meetings")!))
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
