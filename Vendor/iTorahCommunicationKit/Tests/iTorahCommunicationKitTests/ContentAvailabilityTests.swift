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
    func testLocalSourceIdentityRequiresExactUTF8() throws {
        let base = try anchor()
        let composed = "selected-\u{00e9}"
        let decomposed = "selected-e\u{0301}"
        XCTAssertEqual(composed, decomposed, "Swift String equality is canonically equivalent")
        XCTAssertFalse(composed.utf8.elementsEqual(decomposed.utf8))
        for field in 0..<4 {
            func source(_ value: String) -> StudySharedSource {
                var fields = [base.contentEngineID, base.bookID, base.editionID, base.sourceVersion]
                fields[field] = value
                return StudySharedSource(contentEngineID: fields[0], bookID: fields[1],
                    editionID: fields[2], sourceVersion: fields[3], contentHash: base.contentHash)
            }
            let chosen = StudyShareAnchor(source: source(composed), locationID: base.locationID, contentType: .text)
            let normalized = StudyLocalContent(source: source(decomposed), locationID: chosen.locationID,
                readable: true, handle: "different-identity")
            XCTAssertEqual(StudyContentAvailabilityResolver.resolve(chosen, availability: .init(local: normalized),
                policy: policy, now: now), .unavailable(.noAuthorizedMatchingSource),
                "Source identity field \(field) has different UTF-8 bytes")
            let exact = StudyLocalContent(source: chosen.source, locationID: chosen.locationID,
                readable: true, handle: "exact-identity")
            XCTAssertEqual(StudyContentAvailabilityResolver.resolve(chosen, availability: .init(local: exact),
                policy: policy, now: now), .local(exact))
        }
    }

    func testAvailabilityLocationsRequireExactUTF8() throws {
        let base = try anchor()
        let chosen = StudyShareAnchor(source: base.source, locationID: "line-\u{00e9}", contentType: .text)
        let differentLocation = "line-e\u{0301}"
        XCTAssertEqual(chosen.locationID, differentLocation)
        XCTAssertFalse(chosen.locationID.utf8.elementsEqual(differentLocation.utf8))
        let local = StudyLocalContent(source: chosen.source, locationID: differentLocation,
            readable: true, handle: "local")
        let target = StudySharedSource(contentEngineID: chosen.contentEngineID, bookID: chosen.bookID,
            editionID: "mapped-edition", sourceVersion: chosen.sourceVersion, contentHash: chosen.contentHash)
        let mapped = StudyLocalContent(source: target, locationID: "mapped-line", readable: true, handle: "mapped")
        let mapping = StudyExactEditionMapping(from: chosen.source, fromLocationID: differentLocation,
            to: mapped, mappingID: "verified-map", verifiedExact: true)
        let remote = StudyAuthorizedRemoteContent(source: chosen.source, locationID: differentLocation,
            url: URL(string: "https://api.itorah.pp.ua/meetings/selected-source")!,
            authorized: true, expiresAt: now.addingTimeInterval(60))
        let transfer = StudyConsentedContentTransfer(source: chosen.source, locationID: differentLocation,
            transferID: "selected-transfer", byteLength: 878, expiresAt: now.addingTimeInterval(60),
            senderConsented: true, receiverConsented: true, licenseAllowsTransfer: true, scope: .file)
        let cases: [(String, StudySourceAvailability)] = [
            ("local", .init(local: local)), ("mapping", .init(editionMapping: mapping)),
            ("remote", .init(remote: remote)), ("transfer", .init(transfer: transfer))
        ]
        for (name, facts) in cases {
            XCTAssertEqual(StudyContentAvailabilityResolver.resolve(chosen, availability: facts,
                policy: policy, now: now), .unavailable(.noAuthorizedMatchingSource), name)
        }
    }

    func testEditionMappingRequiresExactEngineAndBookIDs() throws {
        let base = try anchor()
        for field in 0..<2 {
            func source(_ value: String, edition: String) -> StudySharedSource {
                var fields = [base.contentEngineID, base.bookID]
                fields[field] = value
                return StudySharedSource(contentEngineID: fields[0], bookID: fields[1],
                    editionID: edition, sourceVersion: base.sourceVersion, contentHash: base.contentHash)
            }
            let chosen = StudyShareAnchor(source: source("selected-\u{00e9}", edition: "original"),
                locationID: base.locationID, contentType: .text)
            let different = StudyLocalContent(source: source("selected-e\u{0301}", edition: "mapped"),
                locationID: chosen.locationID, readable: true, handle: "mapped")
            let mapping = StudyExactEditionMapping(from: chosen.source, fromLocationID: chosen.locationID,
                to: different, mappingID: "verified-map", verifiedExact: true)
            XCTAssertEqual(StudyContentAvailabilityResolver.resolve(chosen, availability: .init(editionMapping: mapping),
                policy: policy, now: now), .unavailable(.noAuthorizedMatchingSource),
                "Verified mapping cannot silently change engine or book UTF-8 identity")
        }
    }

    func testEditionMappingDistinguishesExactUTF8EditionIDs() throws {
        let base = try anchor()
        let source = StudySharedSource(contentEngineID: base.contentEngineID, bookID: base.bookID,
            editionID: "edition-\u{00e9}", sourceVersion: base.sourceVersion, contentHash: base.contentHash)
        let chosen = StudyShareAnchor(source: source, locationID: base.locationID, contentType: .text)
        let target = StudySharedSource(contentEngineID: chosen.contentEngineID, bookID: chosen.bookID,
            editionID: "edition-e\u{0301}", sourceVersion: chosen.sourceVersion, contentHash: chosen.contentHash)
        let local = StudyLocalContent(source: target, locationID: chosen.locationID, readable: true, handle: "mapped")
        let mapping = StudyExactEditionMapping(from: chosen.source, fromLocationID: chosen.locationID,
            to: local, mappingID: "explicit-map", verifiedExact: true)
        XCTAssertEqual(StudyContentAvailabilityResolver.resolve(chosen, availability: .init(editionMapping: mapping),
            policy: policy, now: now), .mapped(local, mappingID: "explicit-map", mappedSelection: nil))
    }

    func testLocalOnlyPolicyNeverFallsBackToRemoteOrTransfer() throws {
        let chosen = try anchor()
        let localOnly = StudyContentResolutionPolicy(maxTransferBytes: 0, allowedRemoteOrigins: [])
        let exact = StudyLocalContent(source: chosen.source, locationID: chosen.locationID,
            readable: true, handle: "current-local-reader")
        let remote = StudyAuthorizedRemoteContent(source: chosen.source, locationID: chosen.locationID,
            url: URL(string: "https://api.itorah.pp.ua/meetings/selected-source")!,
            authorized: true, expiresAt: now.addingTimeInterval(60))
        let unknownRights = StudyConsentedContentTransfer(source: chosen.source, locationID: chosen.locationID,
            transferID: "not-authorized", byteLength: 878, expiresAt: now.addingTimeInterval(60),
            senderConsented: true, receiverConsented: true, licenseAllowsTransfer: false, scope: .file)
        let local = StudyContentAvailabilityResolver.resolve(chosen,
            availability: .init(local: exact, remote: remote, transfer: unknownRights), policy: localOnly, now: now)
        XCTAssertEqual(local, .local(exact)); XCTAssertEqual(local.transferBytes, 0)
        XCTAssertEqual(StudyContentAvailabilityResolver.resolve(chosen,
            availability: .init(remote: remote, transfer: unknownRights), policy: localOnly, now: now),
            .unavailable(.noAuthorizedMatchingSource))
    }
    func testEditionMappingCannotInventSelectionForUnselectedAnchor() throws {
        let original = try anchor()
        let chosen = StudyShareAnchor(source: original.source, locationID: original.locationID,
            contentType: original.contentType)
        XCTAssertNil(chosen.selection)
        let target = StudySharedSource(contentEngineID: chosen.contentEngineID, bookID: chosen.bookID,
            editionID: "mapped-edition", sourceVersion: chosen.sourceVersion, contentHash: chosen.contentHash)
        let local = StudyLocalContent(source: target, locationID: "line:3", readable: true, handle: "mapped")
        for invented in [StudyShareSelection(startUTF16: 30, endUTF16: 47),
                         StudyShareSelection(startUTF16: -1, endUTF16: 0)] {
            let mapping = StudyExactEditionMapping(from: chosen.source, fromLocationID: chosen.locationID,
                to: local, mappingID: "verified-map", verifiedExact: true, mappedSelection: invented)
            XCTAssertEqual(StudyContentAvailabilityResolver.resolve(chosen,
                availability: .init(editionMapping: mapping), policy: policy, now: now),
                .unavailable(.noAuthorizedMatchingSource),
                "An absent source selection must not create a mapped range, valid or invalid")
        }
    }
}
