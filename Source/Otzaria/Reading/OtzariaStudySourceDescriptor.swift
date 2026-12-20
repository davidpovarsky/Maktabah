import CryptoKit
import Foundation

/// Deterministic identifiers for the original reader's validated value snapshot.
/// This value is neither a wire anchor nor proof of a live source, permission,
/// local availability, a selection mapping, or successful navigation.
///
/// The host must separately revalidate the original reader capture and view
/// witness before using these fields with the original CommunicationKit contract.
/// No text, title, path, bookmark, or sharing capability is exported here.
struct OtzariaStudySourceDescriptor: Equatable, Sendable {
    let contentEngineID: String
    let bookID: String
    let editionID: String
    let sourceVersion: String
    let contentHash: String
    let locationID: String

    enum MappingError: Error, Equatable {
        case invalidSnapshot
        case invalidIdentifier
    }

    private struct Location: Codable {
        let v: Int
        let bookID: String
        let lineID: String
        let ordinalHint: String
        let unitMode: String
        let renderMode: String
    }

    /// Only a bounded hint for a private local read. The original reader must
    /// still regenerate all six descriptor fields before any tab is presented.
    static func lookupHint(bookID: String, locationID: String) throws -> (book: Int, ordinal: Int) {
        let prefix = "otz-loc-v1:"
        guard locationID.hasPrefix(prefix), locationID.utf8.count <= 512 else { throw MappingError.invalidIdentifier }
        let encoded = String(locationID.dropFirst(prefix.count))
        let base64 = encoded.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let padded = base64 + String(repeating: "=", count: (4 - base64.utf8.count % 4) % 4)
        guard let data = Data(base64Encoded: padded), let hint = try? JSONDecoder().decode(Location.self, from: data),
              hint.v == 1, let book = Int(hint.bookID), book > 0, String(book) == hint.bookID,
              bookID == "otz-book-v1:" + hint.bookID,
              let line = Int(hint.lineID), line > 0, String(line) == hint.lineID,
              let ordinal = Int(hint.ordinalHint), ordinal >= 0, ordinal <= Int(Int32.max),
              String(ordinal) == hint.ordinalHint else { throw MappingError.invalidIdentifier }
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        guard try encoder.encode(hint) == data, data.base64EncodedString() == padded,
              !encoded.contains("="), !encoded.contains("/"), !encoded.contains("+") else {
            throw MappingError.invalidIdentifier
        }
        return (book, ordinal)
    }

    private init(bookID: String, editionID: String, sourceVersion: String,
                 contentHash: String, locationID: String) {
        contentEngineID = "otzaria.reader.v1"
        self.bookID = bookID
        self.editionID = editionID
        self.sourceVersion = sourceVersion
        self.contentHash = contentHash
        self.locationID = locationID
    }

    /// Consumes copies only. In particular, this must not turn a decoded saved
    /// SourceAnchor into permission to share, restore, or navigate a live reader.
    static func validatingDTO(_ snapshot: OtzariaReaderStudySnapshot) throws -> Self {
        let anchor = snapshot.anchor
        guard case .legacyLine(let ordinal) = anchor.locator.position,
              ordinal >= 0, anchor.bookID > 0, anchor.lineID > 0,
              anchor.verifiesDisplayedText(snapshot.renderedText, version: anchor.textVersion) else {
            throw MappingError.invalidSnapshot
        }

        let versionKind = anchor.textVersion == nil ? "none" : "exact"
        let versionTitle = anchor.textVersion?.title ?? ""
        let versionLanguage = anchor.textVersion?.language ?? ""
        // Lengths count UTF-8 bytes. Preserve exact Unicode, whitespace, casing,
        // and separators; concatenation or normalization would change identity.
        let edition = fingerprint([
            "otz-edition-v1", anchor.corpus.repository, anchor.corpus.profileID,
            String(anchor.corpus.profileVersion), String(anchor.corpus.releaseID),
            anchor.corpus.releaseTag, anchor.corpus.archiveSHA256,
            String(anchor.bookID), anchor.locator.workKey, anchor.canonicalTitle,
            anchor.sourceName, versionKind, versionTitle, versionLanguage
        ])
        let renderer = fingerprint([
            "otz-render-v1", "library-reader-render-model-v1", anchor.unitMode,
            snapshot.renderMode.rawValue, versionKind, versionTitle, versionLanguage
        ])
        let location = Location(
            v: 1, bookID: String(anchor.bookID), lineID: String(anchor.lineID),
            ordinalHint: String(ordinal), unitMode: anchor.unitMode,
            renderMode: snapshot.renderMode.rawValue
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys, .withoutEscapingSlashes]
        let locationBytes = try encoder.encode(location)
        let encodedLocation = locationBytes.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        let descriptor = Self(
            bookID: "otz-book-v1:" + String(anchor.bookID),
            editionID: "otz-edition-v1:" + edition,
            sourceVersion: "otz-render-v1:" + renderer,
            contentHash: anchor.displayedTextSHA256,
            locationID: "otz-loc-v1:" + encodedLocation
        )
        // Match the original StudySharedSource / StudyShareAnchor byte limits.
        // Reject rather than truncate any identity. These namespaced outputs
        // are ASCII; source metadata remains inside the exact framed digest.
        guard bounded(descriptor.contentEngineID, 64),
              bounded(descriptor.bookID, 256), bounded(descriptor.editionID, 128),
              bounded(descriptor.sourceVersion, 128), bounded(descriptor.locationID, 512),
              descriptor.contentHash.utf8.count == 64,
              descriptor.contentHash.utf8.allSatisfy({
                  (48...57).contains($0) || (97...102).contains($0)
              }) else { throw MappingError.invalidIdentifier }
        return descriptor
    }

    private static func bounded(_ value: String, _ maximumBytes: Int) -> Bool {
        !value.isEmpty && value.utf8.count <= maximumBytes &&
        !value.unicodeScalars.contains(where: { $0.value < 32 || $0.value == 127 })
    }

    private static func fingerprint(_ parts: [String]) -> String {
        var framed = Data()
        for part in parts {
            let bytes = Data(part.utf8)
            framed.append(contentsOf: String(bytes.count).utf8)
            framed.append(0x3A)
            framed.append(bytes)
        }
        return SHA256.hash(data: framed).map { String(format: "%02x", $0) }.joined()
    }
}
