import Foundation
import CoreGraphics
import iTorahCommunicationKit

private enum CheckError: Error {
    case failed(String)
}

private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw CheckError.failed(message) }
}

private func sameBytes(_ left: String, _ right: String) -> Bool {
    left.utf8.elementsEqual(right.utf8)
}

private func requireIdentity(
    _ source: StudySharedSource, _ descriptor: OtzariaStudySourceDescriptor
) throws {
    for (actual, expected) in [
        (source.contentEngineID, descriptor.contentEngineID),
        (source.bookID, descriptor.bookID),
        (source.editionID, descriptor.editionID),
        (source.sourceVersion, descriptor.sourceVersion),
        (source.contentHash, descriptor.contentHash)
    ] {
        try require(sameBytes(actual, expected), "Original descriptor identity changed")
    }
}

private func snapshot(
    bookID: Int = 19, text: String = "מקור מדויק · e\u{301}",
    selectedRange: NSRange? = nil
) throws -> OtzariaReaderStudySnapshot {
    let locator = TextLocator(backend: .otzaria, workKey: "fixture/ספר-\(bookID).txt",
                              position: .legacyLine(7))
    let anchor = OtzariaReaderSourceAnchor(
        schemaVersion: 1,
        corpus: .init(repository: "fixture/repository", profileID: "fixture-profile",
                      profileVersion: 1, releaseID: 23, releaseTag: "v1.0.0",
                      archiveSHA256: String(repeating: "a", count: 64)),
        bookID: bookID, canonicalTitle: "Fixture title", sourceName: "Fixture source",
        lineID: 71, locator: locator, unitMode: "line", textVersion: nil,
        lineTextSHA256: OtzariaReaderSourceAnchor.fingerprint(text),
        displayedTextSHA256: OtzariaReaderSourceAnchor.fingerprint(text)
    )
    return try OtzariaReaderStudySnapshot.validatingDTO(
        anchor: anchor, bookID: bookID, locator: locator,
        contentText: text, renderModelText: text, version: nil,
        renderMode: .source, selectedRange: selectedRange
    )
}

@main
private enum AdapterChecks {
    static func main() throws {
        guard CommandLine.arguments.count == 2 else {
            throw CheckError.failed("Supply a new result path")
        }
        let descriptor = try OtzariaStudySourceDescriptor.validatingDTO(snapshot())
        let source = try OtzariaStudyCommunicationAdapter.sharedSource(from: descriptor)
        let anchor = try OtzariaStudyCommunicationAdapter.anchor(from: descriptor)
        let hint = try OtzariaStudySourceDescriptor.lookupHint(bookID: source.bookID, locationID: anchor.locationID)
        try require(hint.book == 19 && hint.ordinal == 7, "Original book and ordinal required")
        for (book, location) in [("otz-book-v1:20", anchor.locationID), (source.bookID, anchor.locationID + "="),
                                 (source.bookID, "otz-loc-v1:e30"), (source.bookID, String(repeating: "a", count: 513))] {
            let invalid = try? OtzariaStudySourceDescriptor.lookupHint(bookID: book, locationID: location)
            try require(invalid == nil, "Invalid navigation hint accepted")
        }
        try requireIdentity(source, descriptor)
        try requireIdentity(anchor.source, descriptor)
        try require(sameBytes(anchor.locationID, descriptor.locationID),
                    "Original location changed")
        try require(source.isValid && anchor.isValid && anchor.contentType == .text,
                    "Original SDK rejected the mapped text source")
        let event = StudyShareEvent(
            eventID: "adapter-fixture", roomID: "fixture-room",
            presenterID: "fixture-presenter", presenterEpoch: "2", sequence: "1", anchor: anchor
        )
        guard let encoded = StudyShareContract.encode(event),
              let decoded = StudyShareContract.decodeEvent(encoded) else {
            throw CheckError.failed("Original SDK wire round trip failed")
        }
        try requireIdentity(decoded.anchor.source, descriptor)
        try require(sameBytes(decoded.anchor.locationID, descriptor.locationID),
                    "Wire location changed")
        print("PASS: descriptor identity survives the adapter and original SDK wire contract")

        // This is deliberately a validated historical DTO, not a UIKit witness.
        // A selected snapshot must not silently become a sharing capability.
        let selected = try snapshot(selectedRange: NSRange(location: 0, length: 4))
        try require(selected.selection != nil, "The control snapshot must contain a range")
        let mapped = try OtzariaStudyCommunicationAdapter.selectionAnchor(from: selected)
        try require(mapped.selection?.startUTF16 == 0 && mapped.selection?.endUTF16 == 4 &&
                    mapped.selection?.quoteHash == selected.selection?.quoteSHA256 &&
                    mapped.contentHash == selected.anchor.displayedTextSHA256,
                    "Selection drifted from its exact rendered source")
        let decodedSelection = try JSONDecoder().decode(StudyShareAnchor.self, from: JSONEncoder().encode(mapped))
        try require(decodedSelection == mapped, "SDK wire round trip lost selection")
        do {
            _ = try OtzariaStudyCommunicationAdapter.selectionAnchor(from: snapshot())
            throw CheckError.failed("Missing selection accepted")
        } catch OtzariaStudyCommunicationAdapter.MappingError.invalidAnchor {}
        print("PASS: bound selection and exact quote hash survive SDK round trip, missing range rejected")
        let selectedDescriptor = try OtzariaStudySourceDescriptor.validatingDTO(selected)
        let selectedAnchor = try OtzariaStudyCommunicationAdapter.anchor(from: selectedDescriptor)
        try require(selectedAnchor.selection == nil && selectedAnchor.documentID == nil &&
                    selectedAnchor.fileID == nil && selectedAnchor.page == nil &&
                    selectedAnchor.commentaryIDs == nil && selectedAnchor.layoutID == nil &&
                    selectedAnchor.tabID == nil && selectedAnchor.scroll == nil &&
                    selectedAnchor.pointer == nil,
                    "Historical source data acquired an unproven capability")
        let serialized = try JSONEncoder().encode(selectedAnchor)
        let object = try JSONSerialization.jsonObject(with: serialized) as? [String: Any]
        try require(Set(object?.keys.map { $0 } ?? []) == [
            "contentEngineID", "bookID", "editionID", "sourceVersion",
            "contentHash", "locationID", "contentType"
        ], "Unexpected data was exported")
        print("PASS: historical selection and reader capabilities remain absent from the wire")

        let other = try OtzariaStudySourceDescriptor.validatingDTO(
            snapshot(bookID: 9_007_199_254_740_993, text: "Other exact source")
        )
        let otherAnchor = try OtzariaStudyCommunicationAdapter.anchor(from: other)
        let firstAgain = try OtzariaStudyCommunicationAdapter.anchor(from: descriptor)
        try requireIdentity(otherAnchor.source, other)
        try require(sameBytes(otherAnchor.locationID, other.locationID), "Other location changed")
        try requireIdentity(firstAgain.source, descriptor)
        try require(sameBytes(firstAgain.locationID, descriptor.locationID), "Previous location changed")
        try require(!sameBytes(firstAgain.bookID, otherAnchor.bookID),
                    "Distinct source identities were conflated")
        print("PASS: independent descriptors retain their identities without shared state")

        let result: [String: Any] = [
            "status": "PASS", "checks": 4, "adapterExecuted": true,
            "originalSDKContractExecuted": true, "descriptorVectorSuiteExecuted": false,
            "fullSDK": false, "liveReader": false, "nativeUI": false,
            "permissionsGranted": false, "navigationExecuted": false
        ]
        try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys, .prettyPrinted])
            .write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .withoutOverwriting)
    }
}
