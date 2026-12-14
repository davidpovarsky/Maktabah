import Foundation

/// A locally validated value snapshot, not evidence of a live reader, source
/// observation, sharing permission, or successful navigation. It has no wire
/// representation and is intentionally not Codable.
///
/// Only the original reader publication and managed-source observation can
/// supply those lifetime guarantees. A decoded SourceAnchor may pass these DTO
/// checks; this type must never turn that into authority to share or navigate.
struct OtzariaReaderStudySnapshot: Sendable {
    struct Selection: Equatable, Sendable {
        let startUTF16: Int
        let endUTF16: Int
        let quoteSHA256: String
    }

    let anchor: OtzariaReaderSourceAnchor
    let renderedText: String
    let renderMode: LibraryReaderTextMode
    let selection: Selection?

    enum ValidationError: Error, Equatable {
        case invalidAnchor
        case bookMismatch
        case locatorMismatch
        case versionMismatch
        case renderTextMismatch
        case displayedTextMismatch
        case invalidSelection
    }

    private init(anchor: OtzariaReaderSourceAnchor, renderedText: String,
                 renderMode: LibraryReaderTextMode, selection: Selection?) {
        self.anchor = anchor
        self.renderedText = renderedText
        self.renderMode = renderMode
        self.selection = selection
    }

    /// Pure validation of copies supplied by a caller. The caller must separately
    /// bind them to the original completed publication and current source
    /// observation; passing caller-supplied text is not a live capture API.
    static func validatingDTO(
        anchor: OtzariaReaderSourceAnchor,
        bookID: Int,
        locator: TextLocator,
        contentText: String,
        renderModelText: String,
        version: LibraryTextVersionSelection?,
        renderMode: LibraryReaderTextMode,
        selectedRange: NSRange?
    ) throws -> Self {
        guard anchor.schemaVersion == 1,
              anchor.bookID > 0, anchor.lineID > 0,
              anchor.corpus.profileVersion > 0, anchor.corpus.releaseID > 0,
              !anchor.corpus.repository.isEmpty, !anchor.corpus.profileID.isEmpty,
              !anchor.corpus.releaseTag.isEmpty,
              !anchor.canonicalTitle.isEmpty, !anchor.sourceName.isEmpty,
              anchor.locator.backend == .otzaria, !anchor.locator.workKey.isEmpty,
              case .legacyLine(let anchorOrdinal) = anchor.locator.position, anchorOrdinal >= 0,
              // These are the original OtzariaUnitMode raw values. The native
              // enum is not a common macOS/extension dependency. Unknown future
              // modes must receive an explicit adapter update.
              ["line", "paragraph", "chapter"].contains(anchor.unitMode),
              isSHA256(anchor.corpus.archiveSHA256),
              isSHA256(anchor.lineTextSHA256), isSHA256(anchor.displayedTextSHA256) else {
            throw ValidationError.invalidAnchor
        }
        guard bookID == anchor.bookID else { throw ValidationError.bookMismatch }
        guard locator.backend == .otzaria,
              case .legacyLine(let ordinal) = locator.position, ordinal == anchorOrdinal,
              sameBytes(locator.workKey, anchor.locator.workKey) else {
            throw ValidationError.locatorMismatch
        }
        guard sameVersionBytes(version, anchor.textVersion) else {
            throw ValidationError.versionMismatch
        }
        // Swift String equality accepts canonically equivalent Unicode. Offsets
        // and hashes require the actual UTF-8 representation, not that equality.
        guard sameBytes(contentText, renderModelText) else {
            throw ValidationError.renderTextMismatch
        }
        guard anchor.verifiesDisplayedText(contentText, version: version) else {
            throw ValidationError.displayedTextMismatch
        }

        let selection = try selectedRange.map { range -> Selection in
            let units = contentText.utf16
            let count = units.count
            guard range.location >= 0, range.length >= 0,
                  range.location != NSNotFound,
                  range.location <= count, range.length <= count - range.location else {
                throw ValidationError.invalidSelection
            }
            // Addition is safe only after the subtraction-based bounds check.
            let end = range.location + range.length
            // Existing StudyShareSelection contract limit, not a transfer grant.
            guard end <= 10_000_000,
                  scalarBoundary(range.location, in: units),
                  scalarBoundary(end, in: units) else {
                throw ValidationError.invalidSelection
            }
            // Scalar-boundary checks prevent NSString from returning an isolated
            // surrogate. Combining marks remain selectable as exact source bytes.
            let quote = (contentText as NSString).substring(with: range)
            return Selection(startUTF16: range.location, endUTF16: end,
                             quoteSHA256: OtzariaReaderSourceAnchor.fingerprint(quote))
        }
        return Self(anchor: anchor, renderedText: contentText,
                    renderMode: renderMode, selection: selection)
    }

    private static func sameBytes(_ lhs: String, _ rhs: String) -> Bool {
        lhs.utf8.elementsEqual(rhs.utf8)
    }

    private static func sameVersionBytes(_ lhs: LibraryTextVersionSelection?,
                                         _ rhs: LibraryTextVersionSelection?) -> Bool {
        switch (lhs, rhs) {
        case (nil, nil):
            return true
        case let (left?, right?):
            return sameBytes(left.title, right.title) && sameBytes(left.language, right.language)
        default:
            return false
        }
    }

    private static func isSHA256(_ value: String) -> Bool {
        value.utf8.count == 64 && value.utf8.allSatisfy {
            (48...57).contains($0) || (97...102).contains($0)
        }
    }

    private static func scalarBoundary(_ offset: Int, in units: String.UTF16View) -> Bool {
        guard offset > 0 && offset < units.count else { return true }
        let next = units.index(units.startIndex, offsetBy: offset)
        let previous = units.index(before: next)
        return !((0xD800...0xDBFF).contains(units[previous])
                 && (0xDC00...0xDFFF).contains(units[next]))
    }
}
