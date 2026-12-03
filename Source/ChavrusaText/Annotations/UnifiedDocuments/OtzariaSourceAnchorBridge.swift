import Foundation
import OtzariaActionCore

/// A read-only view of the existing Annotation Exchange source metadata.
/// This is deliberately not a new Codable source contract or a local CAS witness.
/// Keep `originalMetadata` when transporting it; the projection is not lossless
/// by itself, and neither imported identifiers nor the snapshot hash grant access.
struct OtzariaSourceAnchor: Sendable, Equatable {
    enum Location: Sendable, Equatable {
        /// A candidate from stored metadata, not proof of a current book/segment.
        case candidate(Selection)
        case unavailable(OtzariaSourceAnchorIssue)
    }

    struct Selection: Sendable, Equatable {
        let locator: TextLocator
        let range: NSRange
        let rangeDiacritics: NSRange
        /// The original SQLite TEXT bytes of Annotation.context (selected quote).
        let quoteUTF8: Data
        let legacyBookID: Int64
        let legacyContentID: Int64
        let page: Int64
        let part: Int64

        var quote: String? { String(data: quoteUTF8, encoding: .utf8) }
    }

    let annotationUUID: UUID
    /// Includes original tags, unknown columns, raw locator JSON and extensions.
    /// `snapshotSHA256` is an annotation-row snapshot, not a source-text revision.
    let originalMetadata: ActionObject
    let location: Location
}

enum OtzariaSourceAnchorIssue: Error, Sendable, Equatable {
    case sourceAbsent
    case legacyLocatorMissing
    case invalidOriginalField(String)
    case sourceIdentityMismatch
    case quoteMismatch
    case invalidUTF16Boundary
    case destinationMismatch
}

/// Exact original bytes survive unsupported envelope versions and fields that
/// cannot currently be projected. Import never constructs a local source witness.
struct OtzariaSourceAnchorImport: Sendable, Equatable {
    let document: TorahAnnotationEnvelopeDocument
    let anchor: OtzariaSourceAnchor?

    var originalBytes: Data { document.originalBytes }
}

enum OtzariaSourceAnchorRangeVariant: Sendable {
    case withoutDiacritics, withDiacritics
}

/// Result of comparing an existing anchor with a caller-supplied native source
/// segment. Not Codable, not an authorization, and not a durable source lease.
/// The caller must obtain the segment from the original admitted backend path
/// and repeat the native source/rights checks at navigation or annotation apply.
struct OtzariaSourceAnchorMatch: Sendable, Equatable {
    let annotationUUID: UUID
    let reference: ActionTextRef
    let range: NSRange
    let quote: String

    fileprivate init(annotationUUID: UUID, reference: ActionTextRef,
                     range: NSRange, quote: String) {
        self.annotationUUID = annotationUUID
        self.reference = reference
        self.range = range
        self.quote = quote
    }
}

enum OtzariaSourceAnchorBridge {
    /// Use only the original ledger's captureSource result. Its `note` column is
    /// already excluded from metadata by the original implementation. The full
    /// canonical snapshot stays local for the existing ledger/CAS checks.
    static func exportSource(from witness: AnnotationExchangeSourceWitness) throws -> OtzariaSourceAnchor {
        guard witness.metadata["state"]?.string == (witness.exists ? "present" : "absent"),
              witness.metadata["snapshotSHA256"]?.string == witness.digest,
              AnnotationExchangeValidation.digest(witness.digest) else {
            throw AnnotationExchangeError.corruptRecord
        }
        return project(annotationUUID: witness.annotationUUID, metadata: witness.metadata)
    }

    /// Reuses the original strict envelope parser, byte budgets and version gate.
    /// Retain `originalBytes` to forward/store an untouched imported envelope;
    /// re-encoding its typed projection would lose unknown envelope-level keys.
    static func importEnvelope(_ bytes: Data) throws -> OtzariaSourceAnchorImport {
        let document = try TorahAnnotationEnvelopeCodec.decode(bytes)
        switch document {
        case .supported(let envelope, _):
            return .init(document: document,
                         anchor: project(annotationUUID: envelope.annotationUUID, metadata: envelope.source))
        case .unsupported:
            return .init(document: document, anchor: nil)
        }
    }

    /// Projection failure preserves the complete source object. It never
    /// substitutes a title, URL, legacy row ID or invented first line for identity.
    static func project(annotationUUID: UUID, metadata: ActionObject) -> OtzariaSourceAnchor {
        let location: OtzariaSourceAnchor.Location
        do {
            guard let digest = metadata["snapshotSHA256"]?.string,
                  AnnotationExchangeValidation.digest(digest) else {
                throw OtzariaSourceAnchorIssue.invalidOriginalField("snapshotSHA256")
            }
            guard metadata["state"]?.string == "present" else {
                if metadata["state"]?.string == "absent" {
                    throw OtzariaSourceAnchorIssue.sourceAbsent
                }
                throw OtzariaSourceAnchorIssue.invalidOriginalField("state")
            }
            guard let fields = metadata["fields"]?.object else {
                throw OtzariaSourceAnchorIssue.invalidOriginalField("fields")
            }
            // Old annotations may predate backendLocator. They remain intact,
            // but need the original identity registry/resolver before navigation.
            guard let locatorCell = fields["backendLocator"],
                  locatorCell.object?["type"]?.string != "null" else {
                throw OtzariaSourceAnchorIssue.legacyLocatorMissing
            }
            let locatorBytes = try textBytes("backendLocator", in: fields)
            let locator = try decodeOriginalLocator(locatorBytes)
            let range = try originalRange(location: "startIndex", length: "length", in: fields)
            let diacriticsRange = try originalRange(location: "startIndexDiac", length: "lengthDiac", in: fields)
            let quote = try textBytes("context", in: fields)
            // Preserve invalid raw TEXT too, but never present replacement text
            // as if it were the original selected quotation.
            guard !quote.isEmpty, String(data: quote, encoding: .utf8) != nil else {
                throw OtzariaSourceAnchorIssue.invalidOriginalField("context")
            }
            location = .candidate(.init(locator: locator, range: range, rangeDiacritics: diacriticsRange,
                quoteUTF8: quote, legacyBookID: try integer("bkId", in: fields),
                legacyContentID: try integer("contentId", in: fields),
                page: try integer("page", in: fields), part: try integer("part", in: fields)))
        } catch let issue as OtzariaSourceAnchorIssue {
            location = .unavailable(issue)
        } catch {
            location = .unavailable(.invalidOriginalField("backendLocator"))
        }
        return .init(annotationUUID: annotationUUID, originalMetadata: metadata, location: location)
    }

    /// Compare against a segment read through the original source provider.
    /// Choose the native text variant corresponding to the original selection;
    /// never reuse a diacritized range against stripped text or search for the
    /// first occurrence of the quote. The original snapshot cannot prove that
    /// today's book text still matches, so a mismatch is explicit.
    static func match(_ anchor: OtzariaSourceAnchor, against source: ActionSourceTextSegment,
                      variant: OtzariaSourceAnchorRangeVariant) throws -> OtzariaSourceAnchorMatch {
        let selection: OtzariaSourceAnchor.Selection
        switch anchor.location {
        case .candidate(let value): selection = value
        case .unavailable(let issue): throw issue
        }
        let originalReference = try ActionAppIdentityBridge.actionRef(selection.locator)
        guard sameSourceIdentity(originalReference, source.locator) else {
            throw OtzariaSourceAnchorIssue.sourceIdentityMismatch
        }
        let range: NSRange
        switch variant {
        case .withoutDiacritics: range = selection.range
        case .withDiacritics: range = selection.rangeDiacritics
        }
        let text = source.sourceText as NSString
        guard range.location <= text.length, range.length <= text.length - range.location else {
            throw OtzariaSourceAnchorIssue.invalidOriginalField("range")
        }
        let end = range.location + range.length // bounded by the checks above
        guard isUTF16Boundary(range.location, in: text), isUTF16Boundary(end, in: text) else {
            throw OtzariaSourceAnchorIssue.invalidUTF16Boundary
        }
        let selected = text.substring(with: range)
        // Swift String equality is canonically equivalent; source fidelity here
        // requires the exact UTF-8 bytes originally captured by Annotation.
        guard Data(selected.utf8) == selection.quoteUTF8 else {
            throw OtzariaSourceAnchorIssue.quoteMismatch
        }
        return .init(annotationUUID: anchor.annotationUUID, reference: source.locator,
                     range: range, quote: selected)
    }

    /// Revision fields belong to the current provider, not the old TextLocator
    /// persistence format. Identity comparison must not discard provider revisions
    /// from the returned reference or turn the annotation digest into a revision.
    static func sameSourceIdentity(_ lhs: ActionTextRef, _ rhs: ActionTextRef) -> Bool {
        guard lhs.backend == rhs.backend, lhs.workKey.utf8.elementsEqual(rhs.workKey.utf8) else { return false }
        switch (lhs.position, rhs.position) {
        case (.legacyLine(let lhs), .legacyLine(let rhs)): return lhs == rhs
        case (.canonicalRef(let lhs), .canonicalRef(let rhs)): return lhs.utf8.elementsEqual(rhs.utf8)
        default: return false
        }
    }

    /// Provider-owned revision tokens are opaque too. Synthesized String
    /// equality must not fold a distinct UTF-8 token into a current source.
    static func sameNativeReference(_ lhs: ActionTextRef, _ rhs: ActionTextRef) -> Bool {
        sameSourceIdentity(lhs, rhs)
            && sameOptionalToken(lhs.catalogRevision, rhs.catalogRevision)
            && sameOptionalToken(lhs.dataRevision, rhs.dataRevision)
    }

    private static func sameOptionalToken(_ lhs: String?, _ rhs: String?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil): return true
        case (.some(let lhs), .some(let rhs)): return lhs.utf8.elementsEqual(rhs.utf8)
        default: return false
        }
    }

    private static func integer(_ key: String, in fields: ActionObject) throws -> Int64 {
        guard let cell = fields[key]?.object, cell["type"]?.string == "integer",
              let text = cell["value"]?.string, let value = Int64(text), String(value) == text else {
            throw OtzariaSourceAnchorIssue.invalidOriginalField(key)
        }
        return value
    }

    private static func textBytes(_ key: String, in fields: ActionObject) throws -> Data {
        guard let cell = fields[key]?.object, cell["type"]?.string == "textBytesBase64",
              let text = cell["value"]?.string, let bytes = Data(base64Encoded: text),
              bytes.base64EncodedString() == text else {
            throw OtzariaSourceAnchorIssue.invalidOriginalField(key)
        }
        return bytes
    }

    private static func originalRange(location: String, length: String, in fields: ActionObject) throws -> NSRange {
        let rawLocation = try integer(location, in: fields)
        let rawLength = try integer(length, in: fields)
        guard let start = Int(exactly: rawLocation), let count = Int(exactly: rawLength),
              start >= 0, start != NSNotFound, count > 0,
              !start.addingReportingOverflow(count).overflow else {
            throw OtzariaSourceAnchorIssue.invalidOriginalField(location + "/" + length)
        }
        return NSRange(location: start, length: count)
    }

    private static func decodeOriginalLocator(_ bytes: Data) throws -> TextLocator {
        // Validate the exact original JSON tree before Foundation's typed decode.
        // This rejects duplicate keys and mathematically fractional values.
        // The core parser deliberately treats 43.0/4.3e1 as integer values, so
        // the original persistence field needs an additional token check below.
        let fields = try ActionWireCodec.decodeObject(bytes)
        guard let position = fields["position"]?.object, let kind = position["kind"]?.string else {
            throw OtzariaSourceAnchorIssue.invalidOriginalField("backendLocator")
        }
        switch kind {
        case "legacyLine":
            guard let line = position["integer"]?.integer, line >= 0,
                  let rawPosition = originalFieldToken("position", in: Array(bytes)[...]),
                  let rawLine = originalFieldToken("integer", in: rawPosition),
                  rawLine.elementsEqual(String(line).utf8) else {
                throw OtzariaSourceAnchorIssue.invalidOriginalField("backendLocator.position")
            }
        case "canonicalRef":
            guard position["string"]?.string != nil else {
                throw OtzariaSourceAnchorIssue.invalidOriginalField("backendLocator.position")
            }
        default:
            throw OtzariaSourceAnchorIssue.invalidOriginalField("backendLocator.position")
        }
        let locator = try JSONDecoder().decode(TextLocator.self, from: bytes)
        guard !locator.workKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              locator.workKey.count <= 512 else {
            throw OtzariaSourceAnchorIssue.invalidOriginalField("backendLocator.workKey")
        }
        _ = try ActionAppIdentityBridge.actionRef(locator)
        return locator
    }

    /// Locates one value token in JSON that the original bounded strict parser
    /// has ALREADY validated. It does not parse or normalize an alternative JSON
    /// model. Only the native position.integer token is interpreted; unknown
    /// fields, their numeric spellings and the complete original bytes survive.
    private static func originalFieldToken(_ name: String, in bytes: ArraySlice<UInt8>) -> ArraySlice<UInt8>? {
        var index = bytes.startIndex
        func whitespace() {
            while index < bytes.endIndex, [UInt8(32), 9, 10, 13].contains(bytes[index]) { index += 1 }
        }
        func string() -> Bool {
            guard index < bytes.endIndex, bytes[index] == 34 else { return false }
            index += 1
            while index < bytes.endIndex {
                let byte = bytes[index]
                index += 1
                if byte == 34 { return true }
                if byte == 92 {
                    guard index < bytes.endIndex else { return false }
                    index += 1
                }
            }
            return false
        }
        func value() -> Bool {
            guard index < bytes.endIndex else { return false }
            if bytes[index] == 34 { return string() }
            if bytes[index] == 123 || bytes[index] == 91 {
                var depth = 0
                repeat {
                    guard index < bytes.endIndex else { return false }
                    let byte = bytes[index]
                    if byte == 34 {
                        guard string() else { return false }
                        continue
                    }
                    if byte == 123 || byte == 91 { depth += 1 }
                    if byte == 125 || byte == 93 { depth -= 1 }
                    index += 1
                } while depth > 0
                return true
            }
            let start = index
            while index < bytes.endIndex, ![UInt8(32), 9, 10, 13, 44, 93, 125].contains(bytes[index]) { index += 1 }
            return index > start
        }
        whitespace()
        guard index < bytes.endIndex, bytes[index] == 123 else { return nil }
        index += 1
        while index < bytes.endIndex {
            whitespace()
            let keyStart = index
            guard string(), let key = try? JSONDecoder().decode(String.self, from: Data(bytes[keyStart..<index])) else { return nil }
            whitespace()
            guard index < bytes.endIndex, bytes[index] == 58 else { return nil }
            index += 1
            whitespace()
            let start = index
            guard value() else { return nil }
            if key == name { return bytes[start..<index] }
            whitespace()
            guard index < bytes.endIndex, bytes[index] == 44 else { return nil }
            index += 1
        }
        return nil
    }

    private static func isUTF16Boundary(_ index: Int, in text: NSString) -> Bool {
        guard index > 0, index < text.length else { return true }
        return !((0xD800...0xDBFF).contains(text.character(at: index - 1)) &&
                 (0xDC00...0xDFFF).contains(text.character(at: index)))
    }
}
