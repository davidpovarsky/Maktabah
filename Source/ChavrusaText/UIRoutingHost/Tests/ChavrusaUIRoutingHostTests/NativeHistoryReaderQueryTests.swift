import Foundation
import XCTest
import OtzariaActionCore
import OtzariaUIRouting
@testable import ChavrusaUIRoutingHost

@MainActor final class NativeHistoryReaderQueryTests: XCTestCase, @unchecked Sendable {
    func testExplicitQueriesReachEveryMatchingPositionWithoutExpandingSuggestions() async throws {
        let records = (0..<70).map { index in
            NativeHistoryReaderIntentService.Record(
                reference: .init(backend: .otzaria, metadataID: UUID()),
                title: "הלכות \(index)",
                locator: .init(backend: .otzaria, workKey: "book:7", position: .legacyLine(Int64(index))))
        }
        let windows = (0..<70).map { index in
            NativeIntentService.Destination(
                backend: .otzaria, destination: .init(rawValue: "native.library")!,
                title: "Window \(index)", sceneID: .init(rawValue: "scene.\(index)")!)
        }
        let service = NativeHistoryReaderIntentService(
            snapshot: { .init(backend: .otzaria, generation: 9) },
            catalog: { _ in records }, windows: { windows },
            navigate: { _ in XCTFail("Discovery must not navigate"); throw CancellationError() })
        XCTAssertEqual(try service.records(), Array(records.prefix(64)))
        XCTAssertEqual(try service.records(matching: "הלכות"), records)
        XCTAssertEqual(try service.records(identifiers: records.map(\.id)), records)
        XCTAssertEqual(try service.records(identifiers: [records[69].id]), [records[69]])
        XCTAssertEqual(try service.windows(identifiers: windows.map(\.id)), windows)
        XCTAssertThrowsError(try service.windows(identifiers: Array(repeating: windows[0].id, count: 129)))
        let retired = NativeHistoryReaderIntentService.Reference(backend: .otzaria, metadataID: UUID())
        XCTAssertTrue(try service.records(identifiers: [retired.identifier]).isEmpty)
        XCTAssertThrowsError(try service.records(identifiers: Array(repeating: records[0].id, count: 501)))
    }
}
