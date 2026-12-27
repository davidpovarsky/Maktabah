//
//  Reader+Annotation.swift
//  Maktabah
//

import Foundation


#if os(iOS)
import Combine

/// A native menu retains the original Reader and annotation connection. It may
/// dispatch one original action, never whichever callback a later redraw owns.
@MainActor
final class ReaderAnnotationMenuSource {
    private let reader: ReaderViewModel
    private let store: AnnotationStore
    private let connection: AnnotationLocalEditorConnection
    private let sourceText: String
    private let original: Annotation?
    private let observation: MaayanotNativeComponentSourceObservation
    private let lifetime: AnnotationLocalEditorLifetime
    private let storeChanges: AnyCancellable
    private let validatePresentation: () throws -> Void
    private var retirementSubscriptions: [AnyCancellable] = []
    private var consumed = false

    init(reader: ReaderViewModel, sourceText: String, existing: Annotation?,
         validatePresentation: @escaping () throws -> Void) throws {
        let store = reader.annotationStore
        let lifetime = AnnotationLocalEditorLifetime()
        // Subscribe before reading the original row. A -> B -> A publications
        // cannot restore a retained menu, even when the final values compare equal.
        // The store sends on the writer's thread, so the sink is @Sendable.
        let storeChanges = store.events.sink { @Sendable _ in lifetime.retire() }
        let observation = MaayanotNativeComponentSourceObservation {
            _ = reader.currentBook; _ = reader.currentContentId; _ = reader.contentText
            _ = reader.currentPage; _ = reader.currentPart; _ = reader.currentDestination
            _ = reader.currentLocator; _ = reader.selectedTextVersion; _ = reader.backendSection
            _ = reader.backendRenderModel; _ = reader.currentAnnotations; _ = reader.state
            _ = TextViewState.shared.showHarakat; _ = TextViewState.shared.readerTextMode
        }
        let connection = try store.repository.captureLocalEditorConnection()
        let original: Annotation? = try connection.database.withSerializedAccess {
            try connection.lifetime.requireCurrent()
            guard let existing else { return nil }
            guard let id = existing.id,
                  let stored = try store.repository.loadAnnotationById(id) else { throw Self.stale() }
            // The original Reader may display a coordinate-only projection of a
            // Study annotation. Its durable record and all other bytes stay intact.
            var visible = existing
            visible.range = stored.range
            visible.rangeDiacritics = stored.rangeDiacritics
            guard Self.sameRecord(visible, stored) else { throw Self.stale() }
            return stored
        }
        self.reader = reader; self.store = store; self.connection = connection
        self.sourceText = sourceText; self.original = original
        self.observation = observation; self.lifetime = lifetime
        self.storeChanges = storeChanges; self.validatePresentation = validatePresentation
        try requireCurrent()
    }

    func retire() {
        lifetime.retire()
        observation.invalidate()
    }

    func retire(on name: Notification.Name, object: AnyObject) {
        let lifetime = lifetime
        retirementSubscriptions.append(
            NotificationCenter.default.publisher(for: name, object: object).sink { _ in lifetime.retire() }
        )
    }

    func perform(_ originalAction: () throws -> Void) throws {
        guard !consumed else { retire(); throw Self.stale() }
        consumed = true
        do {
            try requireCurrent()
            try connection.database.withSerializedAccess {
                // Profile disconnect uses this SAME original SQLite lock. Do
                // not hold lifetime.withCurrent across Store/observer callbacks.
                try requireCurrent()
                try originalAction()
            }
            // The original write may publish its own retirement after COMMIT.
            // Do not turn that completed original effect into a synthetic failure.
        } catch {
            retire()
            throw error
        }
    }

    private func requireCurrent() throws {
        try lifetime.requireCurrent()
        try observation.validate()
        try connection.lifetime.requireCurrent()
        guard reader.annotationStore === store,
              SourceTextIdentity.sameBytes(reader.contentText, sourceText) else { throw Self.stale() }
        try validatePresentation()
        let actual = try store.repository.captureLocalEditorConnection()
        guard actual.database === connection.database, actual.lifetime === connection.lifetime,
              actual.databaseURL == connection.databaseURL else { throw Self.stale() }
        if let original {
            guard let id = original.id, let current = try store.repository.loadAnnotationById(id),
                  Self.sameRecord(current, original) else { throw Self.stale() }
        }
        // Getters may reenter the original owners. Recheck the one-way witnesses
        // after all reads; neither a callback nor an equal final value rearms them.
        try connection.lifetime.requireCurrent()
        try observation.validate()
        try lifetime.requireCurrent()
    }

    private static func sameRecord(_ lhs: Annotation, _ rhs: Annotation) -> Bool {
        func same(_ left: String?, _ right: String?) -> Bool {
            switch (left, right) {
            case (nil, nil): return true
            case let (.some(left), .some(right)): return SourceTextIdentity.sameBytes(left, right)
            default: return false
            }
        }
        return lhs == rhs
            && same(lhs.context, rhs.context) && same(lhs.note, rhs.note)
            && same(lhs.ckRecordId, rhs.ckRecordId) && same(lhs.colorHex, rhs.colorHex)
            && same(lhs.pageArb, rhs.pageArb) && same(lhs.partArb, rhs.partArb)
            && same(lhs.backendLocator?.persistenceKey, rhs.backendLocator?.persistenceKey)
            && lhs.tags.count == rhs.tags.count
            && zip(lhs.tags, rhs.tags).allSatisfy { SourceTextIdentity.sameBytes($0.0, $0.1) }
    }

    static func stale() -> AnnotationCreationError {
        .invalidRange(location: 0, length: 0, sourceLength: 0)
    }
}
#endif

extension ReaderViewModel {
    // MARK: - Shared: Annotations

    func loadAnnotations() {
        #if os(iOS)
        guard let book = currentBook else { return }
        let resolution = CrossBackendAnnotationResolver.resolution(
            forBookID: book.id,
            contentID: currentContentId,
            text: contentText,
            locator: annotationLocator(for: book),
            renderedSegments: CrossBackendAnnotationResolver.renderedSegments(for: self),
            renderModel: backendRenderModel,
            repository: annotationStore.repository
        )

        unplacedAnnotations = resolution.unplaced
        currentAnnotations = LibraryStudyAnnotationActions.mergedReaderAnnotations(resolution.placed, reader: self)
        #elseif os(macOS)
        // Resolve lazily when TextKit first needs the newly published page.
        macAnnotationCache = nil
        #endif
    }

    /// TextKit reverses vowel removal before passing a selection to the reader.
    private var selectsInFullText: Bool {
        #if os(iOS)
        true
        #else
        showHarakat || usesSegmentAnnotations
        #endif
    }

    func findBestAnnotation(for range: NSRange) -> Annotation? {
        guard currentBook != nil else { return nil }
        return annotationCoordinator.findBestAnnotation(
            overlapping: range,
            in: currentAnnotations,
            showHarakat: selectsInFullText
        )
    }

    private func markLocator(at offset: Int, in book: BooksData) -> TextLocator? {
        if let model = backendRenderModel {
            return model.renderedSegment(at: offset)?.locator ?? annotationLocator(for: book)
        }
        #if os(iOS)
        let lines = CrossBackendAnnotationResolver.renderedSegments(for: self)
        if CrossBackendAnnotationResolver.usesSegmentMatching(nil, lines),
           let line = lines.first(where: { $0.contains(characterIndex: offset) }) {
            return line.locator
        }
        #endif
        return annotationLocator(for: book)
    }

    func addAnnotation(
        in range: NSRange,
        mode: AnnotationMode,
        sourceText: String,
        color: PlatformColor
    ) throws {
        guard let book = currentBook else { throw AnnotationCreationError.missingBook }
        let locator = markLocator(at: range.location, in: book)
        if let locator {
            LegacyIdentityRegistry.shared.register(title: book.book, for: locator)
        }
        let params = SaveHighlightParams(
            text: sourceText,
            range: range,
            color: color,
            bkId: book.id,
            contentId: currentContentId,
            page: currentPage ?? 0,
            part: currentPart ?? 0,
            diacriticsText: diacriticsText,
            showHarakat: selectsInFullText,
            mode: mode,
            backendLocator: locator
        )
        _ = try annotationCoordinator.saveHighlight(params)
        loadAnnotations()
        ReaderAnnotationRefreshCoordinator.shared.notifyAnnotationMutated()
    }

    func makeAnnotationDraft(
        in range: NSRange,
        mode: AnnotationMode,
        sourceText: String,
        color: PlatformColor
    ) throws -> Annotation {
        guard let book = currentBook else { throw AnnotationCreationError.missingBook }
        let locator = markLocator(at: range.location, in: book)
        if let locator {
            LegacyIdentityRegistry.shared.register(title: book.book, for: locator)
        }
        return try annotationCoordinator.makeAnnotation(
            text: sourceText,
            range: range,
            color: color,
            bkId: book.id,
            contentId: currentContentId,
            page: currentPage ?? 0,
            part: currentPart ?? 0,
            diacriticsText: diacriticsText,
            showHarakat: selectsInFullText,
            mode: mode,
            backendLocator: locator
        )
    }

    func persistNewAnnotation(_ annotation: Annotation) throws {
        precondition(annotation.id == nil, "Only unsaved annotation drafts may be inserted")
        try validateAnnotationTarget(annotation)
        _ = try annotationStore.addAnnotation(annotation)
        loadAnnotations()
        ReaderAnnotationRefreshCoordinator.shared.notifyAnnotationMutated()
    }

    func annotationLocator(for book: BooksData) -> TextLocator? {
        if let locator = backendSection?.locator ?? book.backendLocator { return locator }
        guard currentContentId >= 0 else { return nil }
        return try? BackendAnnotationBridge.shared.resolveLocator(
            bookId: book.id,
            workKey: nil,
            backendID: BackendID.otzaria.rawValue,
            contentId: currentContentId
        )
    }

    func deleteAnnotation(id: Int64) throws {
        try annotationStore.deleteAnnotation(id: id)
        loadAnnotations()
        ReaderAnnotationRefreshCoordinator.shared.notifyAnnotationMutated()
    }

    func updateAnnotation(_ annotation: Annotation) throws {
        #if os(iOS)
        if try LibraryStudyAnnotationActions.updateProjected(annotation, reader: self) {
            loadAnnotations()
            return
        }
        #endif
        guard let id = annotation.id, let stored = try annotationStore.repository.loadAnnotationById(id),
              stored.bkId == currentBook?.id else { throw LibraryBackendError.staleRequest }
        let value: Annotation
        if let model = backendRenderModel, let unit = backendSection?.locator,
           model.commentaryPage == unit || model.cachedGroup == unit {
            guard let edit = CrossBackendAnnotationResolver.commentaryEdit(annotation, original: stored)
            else { throw LibraryBackendError.staleRequest }
            value = edit
        } else {
            try validateAnnotationTarget(annotation)
            guard stored.backendLocator == annotation.backendLocator, stored.contentId == annotation.contentId,
                  stored.context.utf8.elementsEqual(annotation.context.utf8) else { throw LibraryBackendError.staleRequest }
            value = CrossBackendAnnotationResolver.preservingCoordinates(of: stored, in: annotation)
        }
        try annotationStore.updateAnnotation(value)
        loadAnnotations()
        ReaderAnnotationRefreshCoordinator.shared.notifyAnnotationMutated()
    }

    private func validateAnnotationTarget(_ annotation: Annotation) throws {
        guard let book = currentBook,
              book.id == annotation.bkId,
              currentContentId == annotation.contentId else {
            throw AnnotationCreationError.invalidRange(
                location: annotation.range.location,
                length: annotation.range.length,
                sourceLength: (contentText as NSString).length
            )
        }

        let source = contentText as NSString
        let range = selectsInFullText ? annotation.rangeDiacritics : annotation.range
        guard range.location != NSNotFound,
              range.length > 0,
              range.location <= source.length,
              range.length <= source.length - range.location else {
            throw AnnotationCreationError.invalidRange(
                location: range.location,
                length: range.length,
                sourceLength: source.length
            )
        }
    }
}
