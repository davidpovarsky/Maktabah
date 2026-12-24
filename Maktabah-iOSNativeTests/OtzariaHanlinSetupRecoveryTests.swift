import XCTest
import HanlinHostContracts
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

    /// Like the real host: it refuses a chat with book access until the connection is recorded.
    func testTheHostIsAskedOnlyAfterTheConnectionIsRecorded() async throws {
        var recorded = false
        var asked = false
        try await OtzariaHanlinConnectionActivation.run(checkOwner: { XCTAssertFalse(recorded) },
            recordConnection: { recorded = true },
            checkHost: {
                guard recorded else { throw HanlinHostError.denied }
                asked = true
            })
        XCTAssertTrue(asked)
    }

    func testAClosedChatRecordsNothing() async {
        var recorded = false
        do {
            try await OtzariaHanlinConnectionActivation.run(checkOwner: { throw HanlinHostError.staleContext },
                recordConnection: { recorded = true }, checkHost: {})
            XCTFail("A closed chat must not connect")
        } catch { XCTAssertFalse(recorded) }
    }
}
