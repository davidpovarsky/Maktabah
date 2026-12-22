import XCTest
@testable import Maktabah

/// After connecting with book access fails, the chat offers a retry and a way
/// to continue without the book. It must not just disappear.
@MainActor
final class OtzariaHanlinSetupRecoveryTests: XCTestCase {
    private func failedSetup() throws -> OtzariaHanlinSetupRecovery {
        .init(request: try OtzariaHanlinConnectionRequest(endpoint: "https://example.invalid/v1",
            modelID: "test-model", credential: "unused-test-value"))
    }

    func testBothChoicesAreOfferedWhileTheBookIsOpen() throws {
        XCTAssertEqual(try failedSetup().choices(hasOpenBook: true), [.retryWithBook, .continueWithoutBook])
    }

    func testWithoutAReadableBookThereIsStillAWayOn() throws {
        XCTAssertEqual(try failedSetup().choices(hasOpenBook: false), [.continueWithoutBook])
    }

    func testRetryAsksForTheBookAgainWithTheSameConnection() throws {
        let recovery = try failedSetup()
        guard case .requestBook(let request) = recovery.action(for: .retryWithBook) else {
            return XCTFail("A retry must request a new book permission")
        }
        XCTAssertTrue(request === recovery.request)
    }

    func testContinuingConnectsWithoutAskingForTheBook() throws {
        let recovery = try failedSetup()
        guard case .connect(let request) = recovery.action(for: .continueWithoutBook) else {
            return XCTFail("Continuing must not request the book")
        }
        XCTAssertTrue(request === recovery.request)
    }
}
