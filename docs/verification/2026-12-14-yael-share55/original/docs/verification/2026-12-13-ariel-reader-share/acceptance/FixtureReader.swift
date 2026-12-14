import Foundation
import Observation

// Controlled app shell only. The three predicates below are extracted without
// edits from the original ReaderViewModel. The load coordinator is original.
struct BookContent {
    let id: Int
    let nash: String
    let backendLocator: TextLocator?
}

@MainActor @Observable final class ReaderViewModel {
    let tocViewModel = FixtureTOC()
    var currentPage: Int? = 3
    var currentPart: Int? = 1
    var currentLocator: TextLocator?
    var currentBook: BooksData?
    var currentContentId = 0
    var contentText = ""
    var state = ViewModelState.idle
    var backendSection: LibraryTextSection?
    var currentDestination: LibraryReaderDestination?
    var backendRenderModel: LibraryReaderRenderModel?
    var selectedTextVersion: LibraryTextVersionSelection?
    var loadedBackendTextVersion: LibraryTextVersionSelection?
    var loadedBackendContentToken: ReaderContentRequestToken?
    @ObservationIgnored private var loadedBackendBookContent: BookContent?
    let contentLoadCoordinator = ReaderContentLoadCoordinator()

    private func canRetainBackendContent(version: LibraryTextVersionSelection?,
                                         token: ReaderContentRequestToken) -> Bool {
        selectedTextVersion == version
            && contentLoadCoordinator.canApplyContent(token: token, currentBookLocator: currentBook?.backendLocator)
    }

    private var matchingBackendBookContent: BookContent? {
        guard let token = loadedBackendContentToken, let content = loadedBackendBookContent,
              canRetainBackendContent(version: loadedBackendTextVersion, token: token),
              let section = backendSection,
              content.backendLocator == section.locator,
              section.locator.backend == token.backend,
              section.locator.workKey == token.workKey,
              (section.locator == token.sectionLocator
                || (token.backend == .otzaria
                    && section.segments.contains { $0.locator == token.sectionLocator })),
              content.id == currentContentId, content.nash == contentText else { return nil }
        return content
    }

    var hasCurrentBackendContent: Bool {
        guard case .loaded = state else { return false }
        return matchingBackendBookContent != nil
    }

    // A declared publication boundary, not a claim to exercise Reader+Content.
    func fixturePublish(book: BooksData, section: LibraryTextSection,
                        destination: LibraryReaderDestination?, tokenLocator: TextLocator,
                        version: LibraryTextVersionSelection? = nil) {
        currentBook = book
        let model = LibraryReaderRenderModel(section: section, preferredMode: TextViewState.shared.readerTextMode)
        currentDestination = destination; backendSection = section; backendRenderModel = model
        selectedTextVersion = version; loadedBackendTextVersion = version
        let token = contentLoadCoordinator.beginRequest(backend: tokenLocator.backend,
            workKey: tokenLocator.workKey, sectionLocator: tokenLocator)
        loadedBackendContentToken = token
        guard case .legacyLine(let index) = section.locator.position else { preconditionFailure("fixture locator") }
        currentContentId = index; contentText = model.text
        loadedBackendBookContent = BookContent(id: index, nash: model.text, backendLocator: section.locator)
        state = .loaded
    }

    func fixtureBeginPendingInitialRequest() throws -> ReaderInitialContentRequest {
        guard let book = currentBook, let locator = book.backendLocator else { throw FixtureError.invalidSetup }
        let source = ReaderInitialContentRequest.Source(reader: ObjectIdentifier(self), book: ObjectIdentifier(book),
            bookID: book.id, bookLocator: locator, input: .initial(nil), backend: locator.backend,
            backendGeneration: BackendCoordinator.shared.generation, originalDestination: currentDestination)
        guard let request = contentLoadCoordinator.beginInitialContentRequest(source: source) else { throw FixtureError.invalidSetup }
        return request
    }
}
