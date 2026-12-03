#if os(iOS)
import CryptoKit
import Foundation
import OtzariaActionCore

/// A source-qualified passage, optionally fenced to the exact original reader
/// bytes and UTF-16 selection. Repeated text is never located by text search.
struct MaktabahHanlinPassageSelection: Sendable {
    let locator: TextLocator
    let mode: LibraryReaderTextMode
    let expectedDigest: String?
    let range: NSRange?
    let selectedText: String?

    init(locator: TextLocator, mode: LibraryReaderTextMode = .source,
         expectedDigest: String? = nil, range: NSRange? = nil, selectedText: String? = nil) {
        self.locator = locator
        self.mode = mode
        self.expectedDigest = expectedDigest
        self.range = range
        self.selectedText = selectedText
    }

    struct Prepared: Sendable {
        let reference: ActionTextRef
        let title: String
        let text: String
    }

    @MainActor func prepare() async throws -> Prepared {
        // The existing service resolves work/section roots and returns a window
        // starting at the requested original segment. Only that one passage is
        // sent; the returned result identifies the actual resolved segment.
        let preview = try await MaktabahBackgroundLibraryService.shared.textPreview(at: locator, maximumSegments: 1)
        try Task.checkCancellation()
        guard let segment = preview.section.segments.first,
              segment.locator.backend == locator.backend, segment.locator.workKey == locator.workKey,
              segment.locator == locator || LibraryReadingUnitPolicy.isWorkRoot(locator)
                || preview.section.locator == locator else { throw MaktabahHanlinFailure.changedPassage }
        let whole = LibraryPresentationPolicy.text(source: segment.sourceText, translation: segment.translation, mode: mode)
        if let expectedDigest {
            guard Self.digest(whole) == expectedDigest, segment.locator == locator else {
                throw MaktabahHanlinFailure.changedPassage
            }
        }
        let text: String
        if let range {
            guard let selectedText, let actual = LibraryStudyTextRanges.substring(whole, range: range),
                  LibraryStudyTextRanges.sameBytes(actual, selectedText) else { throw MaktabahHanlinFailure.changedPassage }
            text = actual
        } else { text = whole }
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              text.utf8.count <= MaktabahHanlinRequestPolicy.maximumPassageBytes else { throw MaktabahHanlinFailure.passageLimit }
        let fallback: String
        if case .canonicalRef(let ref) = segment.locator.position { fallback = ref }
        else { fallback = preview.section.displayRef }
        let title = LibraryPresentationPolicy.prefersHebrew() ? segment.heRef ?? preview.section.heRef ?? fallback : fallback
        guard !title.isEmpty, title.utf8.count <= MaktabahHanlinRequestPolicy.maximumReferenceBytes else {
            throw MaktabahHanlinFailure.passageLimit
        }
        return try .init(reference: ActionAppIdentityBridge.actionRef(segment.locator), title: title, text: text)
    }

    static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
}
#endif
