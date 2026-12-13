import Foundation
import XCTest
@testable import iTorahCommunicationKit

private actor SelectedSourceLookup: StudyContentEngineLookup {
    private(set) var anchors: [StudyShareAnchor] = []
    func availability(for anchor: StudyShareAnchor) async throws -> StudySourceAvailability {
        anchors.append(anchor)
        return StudySourceAvailability(local: StudyLocalContent(source: anchor.source, locationID: anchor.locationID,
                                                               readable: true, handle: "fixture-original-reader"))
    }
    func count() -> Int { anchors.count }
}
private actor ExpiringSelectedSourceLookup: StudyContentEngineLookup {
    func availability(for anchor: StudyShareAnchor) async throws -> StudySourceAvailability {
        let expiresAt = Date()
        await Task.yield()
        return StudySourceAvailability(remote: StudyAuthorizedRemoteContent(source: anchor.source,
            locationID: anchor.locationID, url: URL(string: "https://api.itorah.pp.ua/meetings/selected-source")!,
            authorized: true, expiresAt: expiresAt))
    }
}
final class ContentAvailabilityTests: XCTestCase {
    private func anchor() throws -> StudyShareAnchor {
        let wire = try StudyFixtureResources.vectors()[0]["json"] as! String
        return try XCTUnwrap(StudyShareContract.decodeEvent(Data(wire.utf8))).anchor
    }
    private let policy = StudyContentResolutionPolicy(maxTransferBytes: 1024 * 1024,
                                                       allowedRemoteOrigins: ["https://api.itorah.pp.ua"])
    private let now = Date(timeIntervalSince1970: 1000)
    func testExactLocalSourceTransfersZeroBytes() throws {
        let anchor = try anchor()
        let local = StudyLocalContent(source: anchor.source, locationID: anchor.locationID, readable: true, handle: "native-handle")
        let result = StudyContentAvailabilityResolver.resolve(anchor, availability: .init(local: local), policy: policy, now: now)
        XCTAssertEqual(result, .local(local)); XCTAssertEqual(result.transferBytes, 0)
    }
    func testDifferentEditionNeverSilentlyOpensLocalBook() throws {
        let anchor = try anchor()
        let other = StudySharedSource(contentEngineID: anchor.contentEngineID, bookID: anchor.bookID,
            editionID: "different-edition", sourceVersion: anchor.sourceVersion, contentHash: anchor.contentHash)
        let local = StudyLocalContent(source: other, locationID: anchor.locationID, readable: true, handle: "different-edition")
        XCTAssertEqual(StudyContentAvailabilityResolver.resolve(anchor, availability: .init(local: local), policy: policy, now: now),
                       .unavailable(.noAuthorizedMatchingSource))
    }
    func testEditionSelectionRequiresVerifiedRangeMap() throws {
        let anchor = try anchor()
        let target = StudySharedSource(contentEngineID: anchor.contentEngineID, bookID: anchor.bookID,
            editionID: "verified-other-edition", sourceVersion: anchor.sourceVersion, contentHash: anchor.contentHash)
        let local = StudyLocalContent(source: target, locationID: "line:3", readable: true, handle: "mapped-native-handle")
        let noRange = StudyExactEditionMapping(from: anchor.source, fromLocationID: anchor.locationID,
                                               to: local, mappingID: "mapping-1", verifiedExact: true)
        XCTAssertEqual(StudyContentAvailabilityResolver.resolve(anchor, availability: .init(editionMapping: noRange), policy: policy, now: now),
                       .unavailable(.noAuthorizedMatchingSource))
        let selection = StudyShareSelection(startUTF16: 30, endUTF16: 47)
        let exact = StudyExactEditionMapping(from: anchor.source, fromLocationID: anchor.locationID,
            to: local, mappingID: "mapping-2", verifiedExact: true, fromSelection: anchor.selection, mappedSelection: selection)
        XCTAssertEqual(StudyContentAvailabilityResolver.resolve(anchor, availability: .init(editionMapping: exact), policy: policy, now: now),
                       .mapped(local, mappingID: "mapping-2", mappedSelection: selection))
    }
    func testRemoteSourceRequiresOriginAndUnexpiredAuthorization() throws {
        let anchor = try anchor()
        let valid = StudyAuthorizedRemoteContent(source: anchor.source, locationID: anchor.locationID,
            url: URL(string: "https://api.itorah.pp.ua/meetings/selected-source")!, authorized: true,
            expiresAt: now.addingTimeInterval(60))
        XCTAssertEqual(StudyContentAvailabilityResolver.resolve(anchor, availability: .init(remote: valid), policy: policy, now: now), .remote(valid))
        for url in ["https://not-authorized.example/source", "http://api.itorah.pp.ua/source"] {
            let wrong = StudyAuthorizedRemoteContent(source: anchor.source, locationID: anchor.locationID,
                url: URL(string: url)!, authorized: true, expiresAt: now.addingTimeInterval(60))
            XCTAssertEqual(StudyContentAvailabilityResolver.resolve(anchor, availability: .init(remote: wrong), policy: policy, now: now),
                           .unavailable(.noAuthorizedMatchingSource))
        }
        let expired = StudyAuthorizedRemoteContent(source: anchor.source, locationID: anchor.locationID,
            url: valid.url, authorized: true, expiresAt: now)
        XCTAssertEqual(StudyContentAvailabilityResolver.resolve(anchor, availability: .init(remote: expired), policy: policy, now: now),
                       .unavailable(.noAuthorizedMatchingSource))
    }
    func testTransferRequiresBothConsentsAndRightsWithinLimit() throws {
        let anchor = try anchor()
        for (sender, receiver, rights, size, accepted) in [
            (true, true, true, 878, true), (false, true, true, 878, false),
            (true, false, true, 878, false), (true, true, false, 878, false),
            (true, true, true, 2 * 1024 * 1024, false)
        ] {
            let plan = StudyConsentedContentTransfer(source: anchor.source, locationID: anchor.locationID,
                transferID: "selected-transfer", byteLength: size, expiresAt: now.addingTimeInterval(60),
                senderConsented: sender, receiverConsented: receiver, licenseAllowsTransfer: rights, scope: .file)
            let result = StudyContentAvailabilityResolver.resolve(anchor, availability: .init(transfer: plan), policy: policy, now: now)
            XCTAssertEqual(result, accepted ? .transfer(plan) : .unavailable(.noAuthorizedMatchingSource))
        }
    }
    func testLookupReceivesOnlyExplicitlyChosenAnchor() async throws {
        let lookup = SelectedSourceLookup()
        let anchor = try anchor()
        let resolver = StudyContentAvailabilityResolver(lookup: lookup, policy: policy)
        let result = try await resolver.resolve(anchor)
        XCTAssertEqual(result.transferBytes, 0)
        let count = await lookup.count(); XCTAssertEqual(count, 1)
    }
    func testAsyncLookupCannotReviveExpiredRemoteAuthorization() async throws {
        let resolver = StudyContentAvailabilityResolver(lookup: ExpiringSelectedSourceLookup(), policy: policy)
        let result = try await resolver.resolve(anchor())
        XCTAssertEqual(result, .unavailable(.noAuthorizedMatchingSource))
    }
    @MainActor
    func testCancellationDoesNotScanPrivateLibrary() async throws {
        let lookup = SelectedSourceLookup()
        let anchor = try anchor()
        let resolver = StudyContentAvailabilityResolver(lookup: lookup, policy: policy)
        let task = Task {
            try Task.checkCancellation()
            return try await resolver.resolve(anchor)
        }
        task.cancel()
        do { _ = try await task.value; XCTFail("Cancelled resolver must not complete") }
        catch is CancellationError {}
        let count = await lookup.count(); XCTAssertEqual(count, 0)
    }
}
