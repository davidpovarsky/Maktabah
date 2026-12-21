import Foundation
import CoreGraphics

private struct FixtureFile: Decodable {
    let cases: [Fixture]
}

private struct Fixture: Decodable {
    struct Input: Decodable {
        let repository: String
        let profileID: String
        let profileVersion: String
        let releaseID: String
        let releaseTag: String
        let archiveSHA256: String
        let bookID: String
        let workKey: String
        let canonicalTitle: String
        let sourceName: String
        let lineID: String
        let ordinalHint: String
        let unitMode: String
        let renderMode: String
        let version: LibraryTextVersionSelection?
        let text: String
    }
    let name: String
    let input: Input
    let expected: [String: String]
    let canonicalLocationJSON: String
}

private enum FixtureError: Error {
    case failed(String)
}

private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw FixtureError.failed(message) }
}

private func descriptorFields(_ value: OtzariaStudySourceDescriptor) -> [String: String] {
    ["contentEngineID": value.contentEngineID, "bookID": value.bookID,
     "editionID": value.editionID, "sourceVersion": value.sourceVersion,
     "contentHash": value.contentHash, "locationID": value.locationID]
}

@main
private enum DescriptorChecks {
    static func main() throws {
        guard CommandLine.arguments.count == 3 else {
            throw FixtureError.failed("Supply vectors and a new output path")
        }
        let fixtures = try JSONDecoder().decode(FixtureFile.self,
            from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
        try require(fixtures.cases.count == 18, "Original 18-vector oracle")
        var output: [[String: Any]] = []
        var descriptors: [String: OtzariaStudySourceDescriptor] = [:]
        for (index, fixture) in fixtures.cases.enumerated() {
            let input = fixture.input
            guard let book = Int(input.bookID), let line = Int(input.lineID),
                  let ordinal = Int(input.ordinalHint), let profile = Int(input.profileVersion),
                  let release = Int64(input.releaseID),
                  let render = LibraryReaderTextMode(rawValue: input.renderMode) else {
                throw FixtureError.failed("Invalid fixture identity: " + fixture.name)
            }
            let locator = TextLocator(backend: .otzaria, workKey: input.workKey,
                                      position: .legacyLine(ordinal))
            let anchor = OtzariaReaderSourceAnchor(
                schemaVersion: 1,
                corpus: .init(repository: input.repository, profileID: input.profileID,
                              profileVersion: profile, releaseID: release,
                              releaseTag: input.releaseTag, archiveSHA256: input.archiveSHA256),
                bookID: book, canonicalTitle: input.canonicalTitle, sourceName: input.sourceName,
                lineID: line, locator: locator, unitMode: input.unitMode,
                textVersion: input.version,
                lineTextSHA256: OtzariaReaderSourceAnchor.fingerprint(input.text),
                displayedTextSHA256: OtzariaReaderSourceAnchor.fingerprint(input.text)
            )
            // Exercise the complete original snapshot validator and source hash.
            let snapshot = try OtzariaReaderStudySnapshot.validatingDTO(
                anchor: anchor, bookID: book, locator: locator,
                contentText: input.text, renderModelText: input.text,
                version: input.version, renderMode: render, selectedRange: nil
            )
            let value = try OtzariaStudySourceDescriptor.validatingDTO(snapshot)
            let fields = descriptorFields(value)
            try require(fields == fixture.expected, "Byte-exact fixed vector: " + fixture.name)
            let repeated = try OtzariaStudySourceDescriptor.validatingDTO(snapshot)
            try require(repeated == value,
                        "Deterministic repeat: " + fixture.name)
            let source = StudySharedSource(
                contentEngineID: value.contentEngineID, bookID: value.bookID,
                editionID: value.editionID, sourceVersion: value.sourceVersion,
                contentHash: value.contentHash
            )
            let wireAnchor = StudyShareAnchor(source: source, locationID: value.locationID,
                                             contentType: .text)
            try require(source.isValid && wireAnchor.isValid, "Original SDK validation: " + fixture.name)
            try require(wireAnchor.selection == nil && wireAnchor.documentID == nil &&
                        wireAnchor.fileID == nil && wireAnchor.page == nil &&
                        wireAnchor.commentaryIDs == nil && wireAnchor.layoutID == nil &&
                        wireAnchor.tabID == nil && wireAnchor.scroll == nil && wireAnchor.pointer == nil,
                        "No invented reader/selection capabilities: " + fixture.name)
            let event = StudyShareEvent(
                eventID: "fixture-\(index)", roomID: "fixture-room", presenterID: "fixture-presenter",
                presenterEpoch: "18446744073709551615", sequence: String(index), anchor: wireAnchor
            )
            guard let encoded = StudyShareContract.encode(event),
                  let decoded = StudyShareContract.decodeEvent(encoded),
                  let eventJSON = String(data: encoded, encoding: .utf8) else {
                throw FixtureError.failed("Original SDK round trip: " + fixture.name)
            }
            try require(decoded == event, "Original SDK event identity: " + fixture.name)
            var location = String(value.locationID.dropFirst("otz-loc-v1:".count))
                .replacingOccurrences(of: "-", with: "+")
                .replacingOccurrences(of: "_", with: "/")
            location += String(repeating: "=", count: (4 - location.utf8.count % 4) % 4)
            guard let locationData = Data(base64Encoded: location) else {
                throw FixtureError.failed("Location encoding: " + fixture.name)
            }
            try require(locationData == Data(fixture.canonicalLocationJSON.utf8),
                        "Canonical location JSON: " + fixture.name)
            descriptors[fixture.name] = value
            output.append(["name": fixture.name, "descriptor": fields,
                           "originalSDKEvent": eventJSON, "status": "PASS"])
        }
        func different(_ left: String, _ right: String, _ field: KeyPath<OtzariaStudySourceDescriptor, String>) throws {
            guard let lhs = descriptors[left], let rhs = descriptors[right] else {
                throw FixtureError.failed("Missing comparison fixture")
            }
            try require(lhs[keyPath: field] != rhs[keyPath: field], "Distinct identity: \(left) / \(right)")
        }
        try different("unicode_composed", "unicode_decomposed", \.editionID)
        try different("version_composed", "version_decomposed", \.editionID)
        try different("version_composed", "version_decomposed", \.sourceVersion)
        try different("delimiters_a", "delimiters_b", \.editionID)
        try different("base", "exact_empty_version", \.editionID)
        try different("base", "exact_empty_version", \.sourceVersion)
        try different("base", "other_render", \.sourceVersion)
        try different("base", "other_unit", \.sourceVersion)
        try different("base", "different_text", \.contentHash)
        try different("base", "different_line", \.locationID)
        try require(descriptors["base"]?.editionID == descriptors["different_line"]?.editionID,
                    "A line/ordinal change does not invent another edition")
        try require(descriptors["base"]?.editionID == descriptors["different_text"]?.editionID,
                    "Text hash remains separate from corpus edition")
        let destination = URL(fileURLWithPath: CommandLine.arguments[2])
        try require(!FileManager.default.fileExists(atPath: destination.path), "Preserve previous outputs")
        let result: [String: Any] = [
            "status": "PASS", "cases": output, "vectors": output.count,
            "identityComparisons": 12, "swiftProductExecuted": true,
            "originalSDKContractExecuted": true, "liveReader": false, "nativeUI": false,
            "permissionsGranted": false
        ]
        try JSONSerialization.data(withJSONObject: result, options: [.sortedKeys, .prettyPrinted])
            .write(to: destination, options: .withoutOverwriting)
        print("PASS: \(output.count) fixed vectors; 12 identity comparisons; original Swift contract round trips")
    }
}
