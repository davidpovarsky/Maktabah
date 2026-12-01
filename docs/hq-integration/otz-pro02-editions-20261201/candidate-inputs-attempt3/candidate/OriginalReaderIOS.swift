import Foundation
extension ReaderViewModel {
    func saveCurrentState() {
        readerState.selectedTextVersion = selectedTextVersion
        if let scroll = fetchScrollPosition?() {
            readerState.scrollPosition = scroll
        }
        if let range = fetchSelectedRange?() {
            readerState.selectedRange = range
        }
        annotationEvent = nil
        searchEvent = nil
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
        applyTextVersion(.init(searchBackend: result.backendLocator?.backend,
            title: result.versionTitle, language: result.resultLanguage))
        if let locator = result.backendLocator {
            let resolved = ReaderDestinationResolver.resolve(locator: locator)
            loadBackendContent(resolved.destination)
        } else {
            fetchContentById(result.bookId)
        }
    }
}
