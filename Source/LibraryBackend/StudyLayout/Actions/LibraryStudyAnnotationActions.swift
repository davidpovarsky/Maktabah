#if os(iOS)
import Combine
import CryptoKit
import Foundation
import Observation
import UIKit

private func sameStudyWork(_ lhs: TextLocator, _ rhs: TextLocator?) -> Bool {
    guard let rhs else { return false }
    // Provider work keys are opaque even when Swift considers their titles equivalent.
    return lhs.backend == rhs.backend && LibraryStudyTextRanges.sameBytes(lhs.workKey, rhs.workKey)
}

private func sameStudyLocator(_ lhs: TextLocator?, _ rhs: TextLocator?) -> Bool {
    guard let lhs, let rhs else { return lhs == nil && rhs == nil }
    return sameStudyWork(lhs, rhs) && lhs.position == rhs.position
}

@MainActor
@Observable
final class LibraryStudyAnnotationCatalog {
    static let shared = LibraryStudyAnnotationCatalog()
    private(set) var revision: UInt64 = 0
    @ObservationIgnored private var books: [Int: [Annotation]] = [:]
    @ObservationIgnored private var order: [Int] = []
    @ObservationIgnored private var generation: UInt64?
    @ObservationIgnored private var subscription: AnyCancellable?
    @ObservationIgnored private var projections: [Projection] = []
    @ObservationIgnored private var projectionBytes = 0

    private struct Projection {
        let owner: ObjectIdentifier
        let bookID: Int
        let contentID: Int
        let section: TextLocator?
        let mode: String
        let source: String
        let witness: String
        let annotations: [Annotation]
        let cost: Int
    }

    private init() {
        subscription = AnnotationStore.shared.events.sink { [weak self] _ in
            Task { @MainActor in self?.invalidate() }
        }
    }

    func invalidate() {
        books.removeAll(); order.removeAll(); projections.removeAll(); projectionBytes = 0
        revision &+= 1
    }

    /// Four reader documents / 2 MiB, without retaining a reader owner. Exact
    /// source bytes, semantic identity, mode and engine witness gate every hit.
    func projected(reader: ReaderViewModel, make: () -> [Annotation]) -> [Annotation] {
        _ = revision
        guard let bookID = reader.currentBook?.id else { return [] }
        let coordinator = BackendCoordinator.shared
        let backend = coordinator.activeBackendID
        let resource = backend == .otzaria
            ? "\(OtzariaMaktabahBridge.shared.generationSnapshot())|\(OtzariaMaktabahBridge.shared.currentReadingUnitMode.storageValue)" : ""
        let witness = "\(backend.rawValue)|\(coordinator.generation)|\(resource)"
        let owner = ObjectIdentifier(reader)
        let activeLocator = reader.currentLocator ?? reader.currentBook?.backendLocator
        let section = reader.backendSection?.locator ?? reader.currentLocator
        if let activeLocator, let section, !sameStudyWork(activeLocator, section) { return [] }
        let mode = reader.backendRenderModel?.mode.rawValue ?? "native"
        if let index = projections.firstIndex(where: {
            $0.owner == owner && $0.bookID == bookID && $0.contentID == reader.currentContentId
                && sameStudyLocator($0.section, section) && $0.mode == mode && $0.witness == witness
                && LibraryStudyTextRanges.sameBytes($0.source, reader.contentText)
        }) {
            let value = projections.remove(at: index); projections.append(value)
            return value.annotations
        }
        let result = make()
        let cost = reader.contentText.utf8.count + result.reduce(0) { $0 + $1.context.utf8.count + 256 }
        let prior = projections.filter { $0.owner == owner }
        projectionBytes -= prior.reduce(0) { $0 + $1.cost }
        projections.removeAll { $0.owner == owner }
        if cost <= 2 * 1_024 * 1_024 {
            projections.append(.init(owner: owner, bookID: bookID, contentID: reader.currentContentId,
                section: section, mode: mode, source: reader.contentText, witness: witness, annotations: result, cost: cost))
            projectionBytes += cost
            while projections.count > 4 || projectionBytes > 2 * 1_024 * 1_024 {
                projectionBytes -= projections.removeFirst().cost
            }
        }
        return result
    }

    func annotations(bookID: Int) -> [Annotation] {
        _ = revision
        let current = BackendCoordinator.shared.generation
        if generation != current {
            books.removeAll(); order.removeAll(); projections.removeAll(); projectionBytes = 0; generation = current
        }
        if let saved = books[bookID] { return saved }
        let result = AnnotationStore.shared.loadAnnotations(bkId: bookID)
        books[bookID] = result; order.append(bookID)
        while order.count > 8 { books.removeValue(forKey: order.removeFirst()) }
        return result
    }
}

/// The original database, editor and CloudKit owners remain authoritative.
/// Copies supplied to a renderer have raw source coordinates; stored records
/// retain their original whole-reader or canonical-segment coordinates.
@MainActor
enum LibraryStudyAnnotationActions {
    static func digest(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    static func bookID(for context: LibraryStudyTextContext) -> Int? {
        if context.locator.backend == .otzaria {
            guard let id = Annotation.extractOtzariaBookId(from: context.locator.workKey), id > 0 else { return nil }
            return id
        }
        let work = TextLocator(backend: context.locator.backend, workKey: context.locator.workKey,
                               position: .canonicalRef(context.locator.workKey))
        return CrossBackendBookIdentityIndex.shared.canonicalID(for: work)
            ?? (try? LegacyIdentityRegistry.shared.id(for: work, title: context.title))
    }

    static func draft(context: LibraryStudyTextContext, fragmentRange: NSRange,
                      reader: ReaderViewModel, mode: AnnotationMode, color: UIColor) throws -> Annotation {
        guard let local = context.documentRange(forFragmentRange: fragmentRange),
              context.locator.backend == BackendCoordinator.shared.activeBackendID else { throw stale(context) }
        let origin = context.verifiedReaderRange(in: reader.contentText)
        if context.readerRange != nil {
            let readerLocator = reader.currentLocator ?? reader.currentBook?.backendLocator
                ?? (context.locator.backend == .otzaria ? reader.currentBook.map {
                    TextLocator(backend: .otzaria, workKey: "book:\($0.id)", position: .legacyLine(reader.currentContentId))
                } : nil)
            guard origin != nil, sameStudyWork(context.locator, readerLocator) else { throw stale(context) }
        }
        guard let bookID = bookID(for: context), origin == nil || reader.currentBook?.id == bookID else {
            throw stale(context)
        }
        LegacyIdentityRegistry.shared.register(title: context.title, for: context.locator)
        if let origin {
            return try reader.annotationCoordinator.makeAnnotation(text: reader.contentText,
                range: NSRange(location: origin.location + local.location, length: local.length), color: color,
                bkId: bookID, contentId: reader.currentContentId,
                page: reader.currentPage ?? 0, part: reader.currentPart ?? 0,
                diacriticsText: reader.contentText, showHarakat: true, mode: mode, backendLocator: context.locator)
        }
        var value = try reader.annotationCoordinator.makeAnnotation(text: context.documentText, range: local,
            color: color, bkId: bookID, contentId: try LegacyIdentityRegistry.shared.id(for: context.locator),
            page: nativeLine(context.locator) ?? 1, part: 1, diacriticsText: context.documentText,
            showHarakat: true, mode: mode, backendLocator: context.locator)
        guard let scope = LibraryStudyAnnotationScope(digest: digest(context.documentText)) else { throw stale(context) }
        value.ckRecordId = scope.recordID
        return value
    }

    @discardableResult
    static func save(_ draft: Annotation) throws -> Int64 {
        guard draft.id == nil else { throw stale() }
        let store = AnnotationStore.shared
        let connection = try store.repository.captureLocalEditorConnection()
        try connection.lifetime.requireCurrent()
        var id: Int64 = 0
        do {
            try store.repository.transaction {
                id = try store.addAnnotation(draft)
                if let record = draft.ckRecordId, LibraryStudyAnnotationScope(recordID: record) != nil {
                    _ = try AnnotationExchangeIdentity.registerLegacy(database: connection.database,
                        annotationID: id, originalRecordID: record)
                }
                try connection.lifetime.requireCurrent()
            }
        } catch { store.clearAllCaches(); LibraryStudyAnnotationCatalog.shared.invalidate(); throw error }
        changed()
        return id
    }

    static func annotations(context: LibraryStudyTextContext, reader: ReaderViewModel) -> [Annotation] {
        guard context.isValid, let bookID = bookID(for: context) else { return [] }
        var result: [Annotation] = []
        if let origin = context.verifiedReaderRange(in: reader.contentText) {
            let global = reader.currentAnnotations.filter { !LibraryStudyAnnotationScope.isStudyRecord($0.ckRecordId) }
                + projectedSegmentAnnotations(reader: reader)
            for annotation in global {
                guard sameStudyWork(context.locator, annotation.backendLocator)
                        || (annotation.backendLocator == nil && context.locator.backend == .otzaria
                            && annotation.bkId == bookID && annotation.contentId == reader.currentContentId),
                      let raw = checkedRawRange(annotation, in: reader.contentText),
                      let document = LibraryStudyTextRanges.clipped(raw, to: origin),
                      let fragment = LibraryStudyTextRanges.clipped(document, to: context.fragmentRange) else { continue }
                result.append(renderCopy(annotation, range: fragment))
            }
        }
        // Local records are distinct even when the section and segment share a
        // content surrogate. The complete text hash is the coordinate witness.
        let expectedDigest = digest(context.documentText)
        for annotation in LibraryStudyAnnotationCatalog.shared.annotations(bookID: bookID) {
            guard sameStudyLocator(annotation.backendLocator, context.locator),
                  let record = annotation.ckRecordId, let scope = LibraryStudyAnnotationScope(recordID: record),
                  scope.digest == expectedDigest,
                  let raw = checkedRawRange(annotation, in: context.documentText),
                  let fragment = LibraryStudyTextRanges.clipped(raw, to: context.fragmentRange),
                  !result.contains(where: { $0.id == annotation.id }) else { continue }
            result.append(renderCopy(annotation, range: fragment))
        }
        return result
    }

    static func mergedReaderAnnotations(_ original: [Annotation], reader: ReaderViewModel) -> [Annotation] {
        // A malformed/newer scope never falls through to the legacy global
        // offset path. Its durable note remains available in the notes list.
        original.filter { !LibraryStudyAnnotationScope.isStudyRecord($0.ckRecordId) }
            + projectedSegmentAnnotations(reader: reader)
    }

    static func projectedSegmentAnnotations(reader: ReaderViewModel) -> [Annotation] {
        LibraryStudyAnnotationCatalog.shared.projected(reader: reader) { buildSegmentAnnotations(reader: reader) }
    }

    private static func buildSegmentAnnotations(reader: ReaderViewModel) -> [Annotation] {
        guard let book = reader.currentBook else { return [] }
        let documents = readerDocuments(reader)
        guard !documents.isEmpty else { return [] }
        let records = LibraryStudyAnnotationCatalog.shared.annotations(bookID: book.id)
        var result: [Annotation] = []
        for document in documents {
            let projection = LibraryStudyTextRanges.DirectionalProjection(document.text)
            let expected = digest(projection.text)
            for annotation in records {
                guard sameStudyLocator(annotation.backendLocator, document.locator),
                      let record = annotation.ckRecordId, let scope = LibraryStudyAnnotationScope(recordID: record),
                      scope.digest == expected,
                      let local = checkedRawRange(annotation, in: projection.text),
                      let mapped = projection.sourceRange(for: local) else { continue }
                result.append(renderCopy(annotation,
                    range: NSRange(location: document.range.location + mapped.location, length: mapped.length)))
            }
        }
        return result
    }

    /// Original reader editors receive a projected copy. Only editable fields
    /// return to the saved local record; rebased offsets are never persisted.
    static func updateProjected(_ edited: Annotation, reader: ReaderViewModel) throws -> Bool {
        guard LibraryStudyAnnotationScope.isStudyRecord(edited.ckRecordId) else { return false }
        guard let id = edited.id, var stored = AnnotationStore.shared.loadAnnotationById(id),
              stored.ckRecordId == edited.ckRecordId, sameStudyLocator(stored.backendLocator, edited.backendLocator),
              let visible = projectedSegmentAnnotations(reader: reader).first(where: { $0.id == id }),
              edited.rangeDiacritics == visible.rangeDiacritics || edited.rangeDiacritics == stored.rangeDiacritics else { throw stale() }
        stored.note = edited.note; stored.tags = edited.tags; stored.colorHex = edited.colorHex; stored.type = edited.type
        try AnnotationStore.shared.updateAnnotation(stored)
        changed()
        return true
    }

    static func update(_ edited: Annotation, original: Annotation) throws {
        guard let id = original.id, let fresh = AnnotationStore.shared.loadAnnotationById(id), fresh == original,
              sameStudyLocator(fresh.backendLocator, original.backendLocator),
              edited.id == original.id, edited.bkId == original.bkId, edited.contentId == original.contentId,
              sameStudyLocator(edited.backendLocator, original.backendLocator), edited.ckRecordId == original.ckRecordId,
              edited.range == original.range, edited.rangeDiacritics == original.rangeDiacritics else { throw stale() }
        try AnnotationStore.shared.updateAnnotation(edited)
        changed()
    }

    static func changed() {
        LibraryStudyAnnotationCatalog.shared.invalidate()
        ReaderAnnotationRefreshCoordinator.shared.notifyAnnotationMutated()
        NotificationCenter.default.post(name: .torahInspectorNotesDidChange, object: nil)
    }

    static func stale(_ context: LibraryStudyTextContext? = nil) -> AnnotationCreationError {
        .invalidRange(location: context?.fragmentRange.location ?? NSNotFound,
                      length: context?.fragmentRange.length ?? 0, sourceLength: context?.documentText.utf16.count ?? 0)
    }

    private static func nativeLine(_ locator: TextLocator) -> Int? {
        if case .legacyLine(let line) = locator.position { return line }
        return nil
    }

    private static func checkedRawRange(_ annotation: Annotation, in text: String) -> NSRange? {
        let range = annotation.rangeDiacritics
        guard range.length > 0, let selected = LibraryStudyTextRanges.substring(text, range: range) else { return nil }
        let actual = LibraryStudyTextRanges.DirectionalProjection(selected).text
        let expected = LibraryStudyTextRanges.DirectionalProjection(annotation.context).text
        return LibraryStudyTextRanges.sameBytes(actual, expected) ? range : nil
    }

    private static func renderCopy(_ annotation: Annotation, range: NSRange) -> Annotation {
        var value = annotation
        // ArabicTextRenderer owns the raw-to-visible harakat/cleaning mapping.
        // Supplying already stripped offsets would remove diacritics twice.
        value.range = range; value.rangeDiacritics = range
        return value
    }

    private struct ReaderDocument { let locator: TextLocator; let text: String; let range: NSRange }

    private static func readerDocuments(_ reader: ReaderViewModel) -> [ReaderDocument] {
        if let model = reader.backendRenderModel, LibraryStudyTextRanges.sameBytes(model.text, reader.contentText) {
            let owner = reader.currentLocator ?? reader.currentBook?.backendLocator ?? reader.backendSection?.locator
            return model.renderedSegments.compactMap { segment in
                if let owner, !sameStudyWork(owner, segment.locator) { return nil }
                guard let text = LibraryStudyTextRanges.substring(reader.contentText, range: segment.range) else { return nil }
                return .init(locator: segment.locator, text: text, range: segment.range)
            }
        }
        guard BackendCoordinator.shared.activeBackendID == .otzaria, let book = reader.currentBook,
              let unit = OtzariaMaktabahBridge.shared.cachedReadingUnit(bookId: book.id, contentId: reader.currentContentId),
              LibraryStudyTextRanges.sameBytes(unit.plainText, reader.contentText) else { return [] }
        let workKey = book.backendLocator?.workKey ?? "book:\(book.id)"
        return unit.lineAnchors.compactMap { anchor in
            guard let text = LibraryStudyTextRanges.substring(reader.contentText, range: anchor.range) else { return nil }
            return .init(locator: TextLocator(backend: .otzaria, workKey: workKey, position: .legacyLine(anchor.lineIndex)),
                         text: text, range: anchor.range)
        }
    }
}
#endif
