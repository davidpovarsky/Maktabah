import Foundation
import TorahInspectorCore

/// Source metadata carried unchanged through the original Inspector's document
/// and per-segment transfer. This is data, not a grant or a signed receipt:
/// consumers must resolve the exact source again through their live registry.
public struct OtzariaCorpusProvenance: Codable, Sendable {
    public let schemaVersion: Int
    public let kind: String
    public let source: TorahSourceReference
    public let attribution: [TorahSourceAttribution]
    public let segmentReferences: [String]

    public enum ValidationError: Error, Equatable, Sendable {
        case invalidPayload
        case sourceNotInPayload
    }

    /// Preserve the exact provenance of an existing original-reader result.
    public init(read: OtzariaCorpusRead) throws {
        schemaVersion = 1
        kind = "otzaria.shared-source"
        source = read.source
        attribution = read.attribution
        segmentReferences = read.lines.map {
            OtzariaCorpusIdentity.lineReference(bookID: read.book.id, lineIndex: $0.lineIndex)
        }
        try validate()
    }

    /// Decode only this versioned, bounded original-provider envelope. Empty
    /// legacy payloads and unrelated providers cannot manufacture an identity.
    public static func decode(rawProviderPayload: String) throws -> Self {
        guard rawProviderPayload.utf8.count <= 262_144 else {
            throw ValidationError.invalidPayload
        }
        do {
            return try JSONDecoder().decode(Self.self, from: Data(rawProviderPayload.utf8))
        } catch {
            throw ValidationError.invalidPayload
        }
    }

    /// A range document's transfer contains one actual segment reference.
    /// Preserve that segment's exact source identity, including nil sectionRef
    /// for a point, so the existing concrete reader can reopen it without guesses.
    public func source(forCanonicalRef reference: String) throws -> TorahSourceReference {
        if reference.utf8.elementsEqual(source.canonicalRef.utf8) { return source }
        guard segmentReferences.contains(where: { $0.utf8.elementsEqual(reference.utf8) }) else {
            throw ValidationError.sourceNotInPayload
        }
        let address = try OtzariaCorpusAddress(reference: reference)
        return TorahSourceReference(
            providerID: source.providerID, stableBookID: source.stableBookID,
            editionID: source.editionID, profileID: source.profileID,
            generationID: source.generationID, canonicalRef: reference,
            startLine: address.startLine, endLine: address.endLine
        )
    }

    /// Encode that result for the original Inspector transfer without another read.
    public func encodedPayload() throws -> String {
        try validate()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(self)
        guard data.count <= 262_144 else { throw ValidationError.invalidPayload }
        return String(decoding: data, as: UTF8.self)
    }

    private enum CodingKeys: String, CodingKey {
        case schemaVersion, kind, source, attribution, segmentReferences
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try values.decode(Int.self, forKey: .schemaVersion)
        kind = try values.decode(String.self, forKey: .kind)
        source = try values.decode(TorahSourceReference.self, forKey: .source)
        attribution = try values.decode([TorahSourceAttribution].self, forKey: .attribution)
        segmentReferences = try values.decode([String].self, forKey: .segmentReferences)
        try validate()
    }

    private func validate() throws {
        try source.validate()
        guard schemaVersion == 1, kind.utf8.elementsEqual("otzaria.shared-source".utf8),
              source.providerID.utf8.elementsEqual(OtzariaCorpusIdentity.providerID.utf8),
              source.editionID.utf8.elementsEqual(OtzariaCorpusEdition.baseLineContent.rawValue.utf8),
              source.profileID != nil, source.generationID != nil,
              (1...8).contains(attribution.count), (1...1_000).contains(segmentReferences.count),
              attribution.allSatisfy({
                  !$0.title.isEmpty && $0.title.utf8.count <= 512
                    && ($0.license?.utf8.count ?? 0) <= 4_096
                    && ($0.sourceURL?.absoluteString.utf8.count ?? 0) <= 4_096
              }) else { throw ValidationError.invalidPayload }
        let address = try OtzariaCorpusAddress(reference: source.canonicalRef)
        let sectionMatches = address.startLine == address.endLine
            ? source.sectionRef == nil
            : source.sectionRef?.utf8.elementsEqual(source.canonicalRef.utf8) == true
        guard source.startLine == address.startLine, source.endLine == address.endLine,
              sectionMatches else {
            throw ValidationError.invalidPayload
        }
        var previous: Int?
        for reference in segmentReferences {
            let segment = try OtzariaCorpusAddress(reference: reference)
            guard segment.bookID == address.bookID, segment.startLine == segment.endLine,
                  segment.startLine >= address.startLine, segment.endLine <= address.endLine,
                  previous.map({ segment.startLine > $0 }) ?? true else {
                throw ValidationError.invalidPayload
            }
            previous = segment.startLine
        }
        guard let first = segmentReferences.first, let last = segmentReferences.last,
              try OtzariaCorpusAddress(reference: first).startLine == address.startLine,
              try OtzariaCorpusAddress(reference: last).endLine == address.endLine else {
            throw ValidationError.invalidPayload
        }
    }
}
