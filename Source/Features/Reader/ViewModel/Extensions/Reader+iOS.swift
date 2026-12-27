//
//  Reader+iOS.swift
//  Maktabah
//

import Foundation

extension ReaderViewModel {
    func saveCurrentState() {
        readerState.selectedTextVersion = selectedTextVersion
        // The page of a book that has not opened is empty: its scroll place would erase the saved one.
        if unopenedTab == nil {
            if let scroll = fetchScrollPosition?() {
                readerState.scrollPosition = scroll
            }
            if let range = fetchSelectedRange?() {
                readerState.selectedRange = range
            }
        }
        annotationEvent = nil
        targetAnnotation = nil
        searchEvent = nil
    }

    /// For an open book asked for at another place while it is out of sight. Its last page stayed until the new one
    /// arrived, so the reader opened at the old place and then jumped. It now waits as a newly opened book does.
    func hidePlaceLeftBehind() {
        guard state == .loading, let shown = backendSection?.locator,
              shown != currentDestination?.sectionLocator else { return }
        contentText = ""
        backendSection = nil
        backendRenderModel = nil
        currentAnnotations = []
        unplacedAnnotations = []
    }

    /// A chosen heading is shown from its beginning, also when it is the
    /// section already open.
    private func showFromTop(_ locator: TextLocator) {
        if ReaderDestinationResolver.resolve(locator: locator).focusLocator == nil {
            setPendingReaderScrollTarget(.top, for: locator)
        }
    }

    func didSelectTOCNode(id: Int) {
        clearSearchHighlight()
        targetAnnotation = nil
        annotationEvent = nil
        if let node = tocViewModel.findNodeById(id), let locator = node.backendLocator {
            showFromTop(locator)
            loadBackendContent(locator)
            return
        }
        fetchContentById(id)
    }

    func didSelectTOCNode(_ node: TOCNode) {
        clearSearchHighlight()
        targetAnnotation = nil
        annotationEvent = nil
        if let locator = node.backendLocator {
            showFromTop(locator)
            loadBackendContent(locator)
            return
        }
        fetchContentById(node.id)
    }

    func didSelectTOCNode(id: Int, title: String = "") {
        didSelectTOCNode(id: id)
        searchEvent = title.isEmpty ? nil : ReaderHighlightEvent(
            query: title,
            contentId: id,
            isTOC: true
        )
    }

    func didSelectSearch(query: String, contentId: Int) {
        targetAnnotation = nil
        searchText = query
        highlightTerms = nil
        searchHighlightFocusLocator = nil
        searchMode = searchViewModel.searchMode
        nearDistance = searchViewModel.nearDistance
        searchEvent = ReaderHighlightEvent(
            query: query,
            contentId: contentId,
            mode: searchViewModel.searchMode,
            nearDistance: searchViewModel.nearDistance
        )
        annotationEvent = nil
        fetchContentById(contentId)
    }

    func didSelectSearch(result: SearchResultItem, query: String) {
        searchText = query
        highlightTerms = result.highlightTerms
        searchMode = searchViewModel.searchMode
        nearDistance = searchViewModel.nearDistance
        targetAnnotation = nil
        searchHighlightFocusLocator = result.backendLocator
        searchEvent = ReaderHighlightEvent(
            query: query,
            contentId: result.bookId,
            mode: searchViewModel.searchMode,
            nearDistance: searchViewModel.nearDistance
        )
        annotationEvent = nil
        applyTextVersion(searchTextVersion(for: result.backendLocator, title: result.versionTitle, language: result.resultLanguage))
        if let locator = result.backendLocator {
            let resolved = ReaderDestinationResolver.resolve(locator: locator)
            loadBackendContent(resolved.destination)
        } else {
            fetchContentById(result.bookId)
        }
    }

    func searchTextVersion(for hit: TextLocator?, title: String?, language: String?) -> LibraryTextVersionIntent {
        if selectedTextVersion != nil, let hit, let current = currentBook?.backendLocator,
           current.backend == hit.backend, current.workKey == hit.workKey, DefaultEditionPolicy.contains(hit.workKey) {
            return .preserve
        }
        return .init(searchBackend: hit?.backend, title: title, language: language, workKey: hit?.workKey)
    }

    var hasActiveSearchHighlight: Bool {
        ReaderSearchContextCoordinator.hasActiveSearchHighlight(
            searchText: searchText,
            highlightTerms: highlightTerms,
            focusLocator: searchHighlightFocusLocator,
            selectedSegmentLocator: selectedSegmentLocator
        )
    }

    func clearSearchHighlight() {
        var mode = searchMode?.librarySearchMode
        ReaderSearchContextCoordinator.clearTransientSearchState(
            searchText: &searchText,
            highlightTerms: &highlightTerms,
            focusLocator: &searchHighlightFocusLocator,
            selectedSegmentLocator: &selectedSegmentLocator,
            searchMode: &mode
        )
        searchMode = nil
        searchEvent = nil
    }

    func didSelectAnnotation(_ ann: Annotation) {
        // A stored group ID cannot be used as a page scroll target. Let the
        // normal segment-focus path land on the original comment instead.
        if let anchor = ann.backendLocator ?? LegacyIdentityRegistry.shared.locator(for: ann.contentId),
           let group = anchor.commentaryGroup, group != anchor || backendRenderModel?.commentaryPage != nil,
           currentBook?.backendLocator?.workKey == anchor.workKey,
           currentBook?.backendLocator?.backend == anchor.backend, currentBook?.id == ann.bkId {
            targetAnnotation = nil
            annotationEvent = ReaderAnnotationEvent(annotation: ann)
            searchEvent = nil
            loadBackendContent(ReaderDestinationResolver.resolve(locator: anchor).destination)
            return
        }
        targetAnnotation = ann
        annotationEvent = ReaderAnnotationEvent(annotation: ann)
        searchEvent = nil
        let targetContentId = Int(ann.contentId)
        if targetContentId != currentContentId {
            fetchContentById(targetContentId)
        }
    }
}
