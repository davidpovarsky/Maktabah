
extension OtzariaHanlinHostAdapterTests {
    func testSavedSourceNativeButtonRemainsAvailableWithoutSDK() async throws {
        let (_, _, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let boundary = ExtractedSavedSourceBoundary()
        let link = OtzariaHanlinSourceLink(id: event.resultID, messageID: UUID(), destination: URL(string: "maktabah://action/source-fixture")!)
        boundary.installSaved(link, receipt: try savedSource(event))
        XCTAssertTrue(boundary.canOpenSource(link), "An explicit native catalog button must survive metadata-only reopen without a live SDK")
    }

    func testSavedSourceProseCannotActivateHistoricalCatalog() async throws {
        let (_, _, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let boundary = ExtractedSavedSourceBoundary()
        let link = OtzariaHanlinSourceLink(id: event.resultID, messageID: UUID(), destination: URL(string: "maktabah://action/source-fixture")!)
        boundary.installSaved(link, receipt: try savedSource(event))
        XCTAssertFalse(boundary.requestNavigation(link.destination, messageID: link.messageID))
        XCTAssertTrue(boundary.nativeRequests.isEmpty)
    }

    func testSavedSourceButtonStopsDuringOperationsAndOwnerRevocation() async throws {
        let (_, _, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let boundary = ExtractedSavedSourceBoundary()
        let link = OtzariaHanlinSourceLink(id: event.resultID, messageID: UUID(), destination: URL(string: "maktabah://action/source-fixture")!)
        boundary.installSaved(link, receipt: try savedSource(event))
        XCTAssertFalse(boundary.canOpenSource(.init(id: link.id, messageID: UUID(), destination: link.destination)))
        boundary.isStreaming = true; XCTAssertFalse(boundary.canOpenSource(link)); boundary.isStreaming = false
        boundary.isConnecting = true; XCTAssertFalse(boundary.canOpenSource(link)); boundary.isConnecting = false
        boundary.isNavigating = true; XCTAssertFalse(boundary.canOpenSource(link)); boundary.isNavigating = false
        boundary.storageFailed = true; XCTAssertFalse(boundary.canOpenSource(link)); boundary.storageFailed = false
        boundary.operation = Task {}; XCTAssertFalse(boundary.canOpenSource(link)); boundary.operation = nil
        boundary.sourceNavigation = Task {}; XCTAssertFalse(boundary.canOpenSource(link)); boundary.sourceNavigation = nil
        boundary.closed = true; XCTAssertFalse(boundary.canOpenSource(link)); boundary.closed = false
        boundary.sources.removeAll(); XCTAssertFalse(boundary.canOpenSource(link))
    }

    func testSavedSourceLiveProseStillRequiresExactMessageAndURL() async throws {
        let (_, _, event) = try await sourceReceiptFixture(wire: "catalog.resolve-reference", grant: false)
        let boundary = ExtractedSavedSourceBoundary()
        let link = OtzariaHanlinSourceLink(id: event.resultID, messageID: UUID(), destination: URL(string: "maktabah://action/source-fixture")!)
        boundary.installLive(link, event: event)
        XCTAssertFalse(boundary.requestNavigation(link.destination, messageID: UUID()))
        XCTAssertFalse(boundary.requestNavigation(URL(string: "maktabah://action/forged")!, messageID: link.messageID))
        XCTAssertTrue(boundary.requestNavigation(link.destination, messageID: link.messageID))
        XCTAssertEqual(boundary.nativeRequests, [link])
    }
}
