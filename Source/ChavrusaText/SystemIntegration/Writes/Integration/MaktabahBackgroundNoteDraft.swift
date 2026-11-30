#if os(iOS)
import CryptoKit
import Foundation
import OtzariaActionCore
import UIKit

/// An unsaved original Annotation, with the exact source document witness.
/// The original editor may change only its note/style/tags. The source is
/// reloaded and checked before the original repository transaction is admitted.
struct MaktabahBackgroundNoteDraft: Identifiable, Sendable {
    let id: UUID
    let reference: ActionTextRef
    let title: String
    let annotation: Annotation
    let sourceDigest: String
    let textMode: LibraryReaderTextMode
}

@MainActor
enum MaktabahBackgroundNoteDraftFactory {
    static func make(segment: LibraryTextSegment, work: LibraryWork, requestID: UUID,
                     note: String?, selectedText: String?, selectedRange: NSRange? = nil,
                     textMode: LibraryReaderTextMode = .source) throws
        -> MaktabahBackgroundNoteDraft {
        guard segment.locator.backend == work.locator.backend,
              segment.locator.workKey == work.locator.workKey else {
            throw MaktabahUserDataWriteError.changedSource
        }
        // Use the SAME plain-text conversion and bidi coordinate projection as
        // the original neutral reader and its segment-scoped annotation owner.
        let displayed = LibraryPresentationPolicy.text(source: segment.sourceText,
            translation: segment.translation, mode: textMode)
        let document = LibraryStudyTextRanges.DirectionalProjection(displayed).text
        guard !document.isEmpty, document.utf8.count <= 65_536 else {
            throw MaktabahUserDataWriteError.missingSource
        }
        let range = try selection(in: document, text: selectedText, range: selectedRange)
        let title = LibraryPresentationPolicy.prefersHebrew() ? work.heTitle ?? work.title : work.title
        let workRoot = TextLocator(backend: segment.locator.backend, workKey: segment.locator.workKey,
            position: .canonicalRef(segment.locator.workKey))
        let bookID: Int
        if segment.locator.backend == .otzaria {
            guard let id = Annotation.extractOtzariaBookId(from: segment.locator.workKey), id > 0 else {
                throw MaktabahUserDataWriteError.missingSource
            }
            bookID = id
        } else {
            bookID = try CrossBackendBookIdentityIndex.shared.canonicalID(for: workRoot)
                ?? LegacyIdentityRegistry.shared.id(for: workRoot, title: title)
        }
        let contentID = try LegacyIdentityRegistry.shared.id(for: segment.locator, title: title)
        let page: Int
        switch segment.locator.position { case .legacyLine(let value): page = value; case .canonicalRef: page = 1 }
        var annotation = try AnnotationCoordinator().makeAnnotation(text: document, range: range, color: .yellow,
            bkId: bookID, contentId: contentID, page: page, part: 1, diacriticsText: document,
            showHarakat: true, mode: .highlight, backendLocator: segment.locator)
        let digest = SHA256.hash(data: Data(document.utf8)).map { String(format: "%02x", $0) }.joined()
        guard let scope = LibraryStudyAnnotationScope(digest: digest, uuid: requestID) else {
            throw MaktabahUserDataWriteError.changedSource
        }
        annotation.ckRecordId = scope.recordID
        annotation.note = note
        return .init(id: requestID, reference: try ActionAppIdentityBridge.actionRef(segment.locator),
            title: title, annotation: annotation, sourceDigest: digest, textMode: textMode)
    }

    static func edited(_ annotation: Annotation, from draft: MaktabahBackgroundNoteDraft,
                       fresh: MaktabahBackgroundNoteDraft) throws -> Annotation {
        guard draft.id == fresh.id, draft.reference == fresh.reference, draft.textMode == fresh.textMode,
              draft.sourceDigest == fresh.sourceDigest,
              draft.annotation.bkId == fresh.annotation.bkId,
              draft.annotation.contentId == fresh.annotation.contentId,
              draft.annotation.range == fresh.annotation.range,
              draft.annotation.rangeDiacritics == fresh.annotation.rangeDiacritics,
              LibraryStudyTextRanges.sameBytes(draft.annotation.context, fresh.annotation.context) else {
            throw MaktabahUserDataWriteError.changedSource
        }
        var allowed = draft.annotation
        allowed.note = annotation.note; allowed.colorHex = annotation.colorHex
        allowed.type = annotation.type; allowed.tags = annotation.tags
        guard allowed == annotation else { throw MaktabahUserDataWriteError.changedSource }
        try validateEditableFields(annotation)
        return annotation
    }

    static func validateEditableFields(_ annotation: Annotation) throws {
        guard let note = annotation.note, !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              note.utf8.count <= 65_536 else { throw MaktabahUserDataWriteError.invalidNote }
        guard UIColor(hex: annotation.colorHex) != nil, annotation.tags.count <= 100,
              annotation.tags.allSatisfy({ !$0.isEmpty && $0.utf8.count <= 256 }) else {
            throw MaktabahUserDataWriteError.invalidStyle
        }
    }

    private static func selection(in document: String, text: String?, range: NSRange?) throws -> NSRange {
        if let range {
            guard range.length > 0,
                  let actual = LibraryStudyTextRanges.substring(document, range: range),
                  text.map({ LibraryStudyTextRanges.sameBytes(actual, $0) }) ?? true else {
                throw MaktabahUserDataWriteError.changedSource
            }
            return range
        }
        guard let text else { return NSRange(location: 0, length: document.utf16.count) }
        guard !text.isEmpty, text.utf8.count <= 32_768 else { throw MaktabahUserDataWriteError.missingSource }
        let source = document as NSString
        let found = source.range(of: text, options: .literal)
        guard found.location != NSNotFound,
              let actual = LibraryStudyTextRanges.substring(document, range: found),
              LibraryStudyTextRanges.sameBytes(actual, text) else {
            throw MaktabahUserDataWriteError.changedSource
        }
        // Include overlapping occurrences ("aa" in "aaa") in ambiguity.
        let after = found.location + 1
        let second = source.range(of: text, options: .literal,
            range: NSRange(location: after, length: source.length - after))
        guard second.location == NSNotFound else { throw MaktabahUserDataWriteError.ambiguousSelection }
        return found
    }
}
#endif
