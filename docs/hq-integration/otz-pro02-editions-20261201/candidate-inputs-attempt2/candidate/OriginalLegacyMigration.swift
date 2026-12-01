import Foundation
@MainActor
extension iOSReaderSessionManager {
    private func loadLegacyViewerState() -> iOSReaderSession? {
        guard fileManager.fileExists(atPath: legacyViewerStateURL.path),
              let data = try? Data(contentsOf: legacyViewerStateURL),
              let legacyState = try? JSONDecoder().decode(ReaderState.self, from: data),
              let book = legacyState.currentBook else {
            return nil
        }

        let tabSession = iOSReaderTabSession(
            id: UUID(),
            bookId: book.id,
            bookTitle: book.title,
            backendLocator: book.backendLocator ?? legacyState.currentLocator,
            contentId: legacyState.currentID,
            locator: legacyState.currentLocator,
            page: legacyState.currentPage,
            part: legacyState.currentPart,
            scrollPosition: legacyState.scrollPosition,
            selectedRange: legacyState.selectedRange,
            expandedNodeIDs: legacyState.expandedNodeIDs,
            sidebarScrollPosition: legacyState.sidebarScrollPosition,
            isSidebarCollapsed: legacyState.isSidebarCollapsed,
            searchText: legacyState.searchQuery,
            searchModeRaw: legacyState.searchModeRaw,
            nearDistance: legacyState.searchNearDistance,
            highlightTerms: nil,
            studyLayout: legacyState.studyLayout,
            selectedTextVersion: legacyState.selectedTextVersion
        )

        return iOSReaderSession(
            schemaVersion: iOSReaderSession.currentSchemaVersion,
            savedAt: Date(),
            activeTabId: tabSession.id,
            selectedTabModeRaw: AppMode.viewer.rawValue,
            tabs: [tabSession]
        )
    }

    func regressionMigrate() -> iOSReaderSession? { loadLegacyViewerState() }
}
