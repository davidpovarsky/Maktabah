//
//  Reader+Annotation.swift
//  Maktabah
//

import Foundation

extension ReaderViewModel {
    // MARK: - Shared: Annotations

    func loadAnnotations() {
        #if os(iOS)
        guard let book = currentBook else { return }
        let anns = CrossBackendAnnotationResolver.annotations(
            forBookID: book.id,
            contentID: currentContentId,
            text: contentText,
            locator: annotationLocator(for: book),
            repository: annotationStore.repository
        )

        currentAnnotations = LibraryStudyAnnotationActions.mergedReaderAnnotations(anns, reader: self)
        #endif
    }

    func findBestAnnotation(for range: NSRange) -> Annotation? {
        guard currentBook != nil else { return nil }
        return annotationCoordinator.findBestAnnotation(
            overlapping: range,
            in: currentAnnotations,
            showHarakat: TextViewState.shared.showHarakat
        )
    }

    func addAnnotation(
        in range: NSRange,
        mode: AnnotationMode,
        sourceText: String,
        color: PlatformColor
    ) throws {
        guard let book = currentBook else { throw AnnotationCreationError.missingBook }
        let locator = backendRenderModel?.renderedSegment(at: range.location)?.locator
            ?? annotationLocator(for: book)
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
            showHarakat: showHarakat,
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
        let locator = backendRenderModel?.renderedSegment(at: range.location)?.locator
            ?? annotationLocator(for: book)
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
            showHarakat: showHarakat,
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
        try validateAnnotationTarget(annotation)
        try annotationStore.updateAnnotation(annotation)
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
        let range = showHarakat ? annotation.rangeDiacritics : annotation.range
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
