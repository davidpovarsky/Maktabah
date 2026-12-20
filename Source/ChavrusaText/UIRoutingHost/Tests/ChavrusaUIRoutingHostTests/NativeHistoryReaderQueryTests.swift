import Foundation
import XCTest
import OtzariaActionCore
import OtzariaUIRouting
@testable import ChavrusaUIRoutingHost

@MainActor final class NativeHistoryReaderQueryTests: XCTestCase, @unchecked Sendable {
    func testQualifiedAndOriginalWorksAreNotRejectedAtTheSidecarRetentionBoundary() throws {
        let records = (0...500).map { index in
            NativeHistoryReaderIntentService.Record(
                reference: .init(backend: .otzaria, metadataID: UUID()),
                title: "Work \(index)",
                locator: .init(backend: .otzaria, workKey: "book:\(index + 1)", position: .legacyLine(0)))
        }
        let service = NativeHistoryReaderIntentService(
            snapshot: { .init(backend: .otzaria, generation: 9) },
            catalog: { _ in records }, windows: { [] },
            navigate: { _ in XCTFail("No execution from discovery"); throw CancellationError() })
        XCTAssertEqual(try service.records(matching: "Work 500"), [records[500]])
    }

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

#if os(iOS)
import AppIntents

extension NativeHistoryReaderQueryTests {
    func testResumeIntentUsesSelectedRecordAndWindowAndRefusesQueuedNavigation() async throws {
        let records = (0..<70).map { index in
            NativeHistoryReaderIntentService.Record(
                reference: .init(backend: .otzaria, metadataID: UUID()),
                title: "הלכות \(index)",
                locator: .init(backend: .otzaria, workKey: "book:7", position: .legacyLine(Int64(index))))
        }
        let window = NativeIntentService.Destination(
            backend: .otzaria, destination: .init(rawValue: "native.library")!,
            title: "Reader", sceneID: .init(rawValue: "scene.reader")!)
        let service = NativeHistoryReaderIntentService(
            snapshot: { .init(backend: .otzaria, generation: 9) },
            catalog: { _ in records }, windows: { [window] },
            navigate: { request in
                XCTAssertEqual(request.record, records[69])
                XCTAssertEqual(request.window, window)
                XCTAssertFalse(request.newTab)
                return .init(coreResult: nil, acknowledgement: .queued(handle: "test-only"))
            })
        // A direct XCTest invocation has no system dependency-resolution phase.
        let entryQuery = NativeHistoryReadingEntityQuery()
        entryQuery.service = service
        let windowQuery = NativeHistoryReadingWindowQuery()
        windowQuery.service = service
        let entries = try await entryQuery.entities(matching: "הלכות")
        let windows = try await windowQuery.entities(for: [window.id])
        var intent = ResumeHistoryReadingIntent()
        intent.service = service
        intent.entry = try XCTUnwrap(entries.last)
        intent.window = try XCTUnwrap(windows.first)
        intent.newTab = false
        do {
            _ = try await intent.perform()
            XCTFail("A queued navigation cannot report a visible reader")
        } catch let outcome as NativeIntentOutcome {
            XCTAssertEqual(outcome.status, .uiQueued)
        }
    }
}
#endif
