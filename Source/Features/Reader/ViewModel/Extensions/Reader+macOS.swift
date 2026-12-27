//
//  Reader+macOS.swift
//  Maktabah
//

import Foundation

struct ContentRenderPayload: Equatable, Sendable {
    let bookId: Int?
    let text: String
    let content: BookContent?
    let keepScrollPosition: Bool

    init(bookId: Int? = nil, text: String, content: BookContent? = nil, keepScrollPosition: Bool = false) {
        self.bookId = bookId
        self.text = text
        self.content = content
        self.keepScrollPosition = keepScrollPosition
    }

    static func == (lhs: ContentRenderPayload, rhs: ContentRenderPayload) -> Bool {
        lhs.bookId == rhs.bookId &&
            lhs.content?.id == rhs.content?.id &&
            lhs.keepScrollPosition == rhs.keepScrollPosition &&
            lhs.text == rhs.text
    }
}

// A search can set the same exact version tuple as a tab restore.
struct MacReaderSearchEdition {
    let intent: LibraryTextVersionIntent
    let hitVersion: LibraryTextVersionSelection?

    init(current: TextLocator?, selected: LibraryTextVersionSelection?, previousHit: LibraryTextVersionSelection?,
         hit: TextLocator, title: String?, language: String?) {
        if current?.backend == hit.backend, current?.workKey == hit.workKey,
           let selected, selected != previousHit {
            intent = .exact(selected)
            hitVersion = nil
        } else {
            intent = .init(searchBackend: hit.backend, title: title, language: language, workKey: hit.workKey)
            hitVersion = intent.resolved(preserving: nil)
        }
    }
}

/// A retained original invocation, including its existing resolver handoff.
/// The selected tuple is captured before any suspension.
struct MacReaderContentLoad: Sendable {
    let invocation: ReaderInitialContentRequest
    let version: LibraryTextVersionSelection?
    var coordinateOwner: Int?
    var unownedCoordinateGroup: TextLocator?

    @MainActor
    func isCurrent(in reader: ReaderViewModel) -> Bool {
        guard let book = reader.currentBook else { return false }
        return invocation.isCurrent
            && invocation.source.reader == ObjectIdentifier(reader)
            && invocation.source.book == ObjectIdentifier(book)
            && invocation.source.bookLocator == book.backendLocator
            && invocation.source.backendGeneration == BackendCoordinator.shared.generation
            && reader.selectedTextVersion == version
    }

    @MainActor
    func cancel(in reader: ReaderViewModel) {
        let task = isCurrent(in: reader) ? reader.backendLoadTask : nil
        invocation.invalidate()
        task?.cancel()
    }
}

/// Actual published content, not the desired edition or a sampled current token.
/// The native renderer captures this at the original payload callback.
struct MacReaderContentPublication: Sendable {
    let token: ReaderContentRequestToken
    let version: LibraryTextVersionSelection?
    let content: BookContent
    private let readerID: ObjectIdentifier
    private let bookID: ObjectIdentifier
    private let backendGeneration: UInt64
    private let destination: LibraryReaderDestination?
    var focusLocator: TextLocator? { destination?.focusLocator }

    @MainActor
    init?(reader: ReaderViewModel, token: ReaderContentRequestToken,
          version: LibraryTextVersionSelection?, content: BookContent) {
        guard let book = reader.currentBook, book.backendLocator != nil else { return nil }
        self.token = token; self.version = version; self.content = content
        readerID = ObjectIdentifier(reader); bookID = ObjectIdentifier(book)
        backendGeneration = BackendCoordinator.shared.generation
        destination = reader.currentDestination
        // updateContentState emits its payload before updating numeric IDs/state.
        guard isCurrent(in: reader, requiresCompletedContent: false) else { return nil }
    }

    @MainActor
    func isCurrent(in reader: ReaderViewModel, requiresCompletedContent: Bool = true) -> Bool {
        guard let book = reader.currentBook,
              readerID == ObjectIdentifier(reader), bookID == ObjectIdentifier(book),
              backendGeneration == BackendCoordinator.shared.generation,
              BackendCoordinator.shared.activeBackendID == token.backend,
              reader.selectedTextVersion == version, reader.loadedBackendTextVersion == version,
              reader.loadedBackendContentToken == token,
              reader.currentDestination == destination,
              reader.contentLoadCoordinator.canApplyContent(token: token, currentBookLocator: book.backendLocator),
              let section = reader.backendSection, content.backendLocator == section.locator,
              section.locator == token.sectionLocator ||
                  ReaderDestinationResolver.verifiedFallback(section, requested: token.sectionLocator, destination: destination),
              content.nash.utf8.elementsEqual(reader.contentText.utf8) else { return false }
        return !requiresCompletedContent
            || (reader.hasCurrentBackendContent && reader.currentContentId == content.id)
    }
}

extension ReaderViewModel {
    /// Backend-only entry point. The existing synchronous archive restore below
    /// remains the owner for legacy books.
    @MainActor
    func beginMacBackendContent(book: BooksData, locator: TextLocator? = nil,
                                initialContentID: Int? = nil,
                                versionIntent: LibraryTextVersionIntent) -> MacReaderContentLoad? {
        guard let work = book.backendLocator,
              locator.map({ $0.backend == work.backend && $0.workKey == work.workKey }) ?? true else { return nil }
        currentBook = book
        applyTextVersion(versionIntent)
        let request = locator.map { makeBackendContentRequest(locator: $0) }
            ?? makeInitialContentRequest(initialContentId: initialContentID)
        guard let request else { return nil }
        let load = MacReaderContentLoad(invocation: request, version: selectedTextVersion)
        if let locator { loadBackendContent(locator, continuing: request) }
        else { loadInitialContent(initialContentId: initialContentID, continuing: request) }
        return load.isCurrent(in: self) ? load : nil
    }

    @MainActor
    func beginMacBackendRestore(from state: ReaderState) -> MacReaderContentLoad? {
        guard state.hasContent, let book = state.currentBook else { return nil }
        guard let work = book.backendLocator,
              state.currentLocator.map({ $0.backend == work.backend && $0.workKey == work.workKey }) ?? true else { return nil }
        restoreTOCStructureSelection(state.selectedTOCStructure, for: book)
        var load = beginMacBackendContent(book: book, locator: state.currentLocator,
            initialContentID: state.currentID, versionIntent: .init(selection: state.selectedTextVersion))
        load?.coordinateOwner = state.coordinateOwner
        load?.unownedCoordinateGroup = state.unownedCoordinateGroup
        return load
    }

    @MainActor
    func completeMacBackendContent(_ load: MacReaderContentLoad) async -> MacReaderContentPublication? {
        // The original initial resolver may hand off once to its section task.
        // Await those actual tasks; never poll, renew the invocation or adopt a
        // different request's subsequently current token.
        for _ in 0..<2 {
            guard !Task.isCancelled, load.isCurrent(in: self),
                  let state = load.invocation.state else { return nil }
            if state.phase == .completed { break }
            guard let task = backendLoadTask else { return nil }
            await withTaskCancellationHandler {
                await task.value
            } onCancel: {
                load.invocation.invalidate()
                task.cancel()
            }
        }
        guard !Task.isCancelled, load.isCurrent(in: self),
              let state = load.invocation.state, state.phase == .completed,
              let issuedToken = state.token, let content = contentPayload.content,
              let publication = MacReaderContentPublication(reader: self, token: issuedToken,
                  version: load.version, content: content),
              publication.isCurrent(in: self) else { return nil }
        // The controller captured the old offsets before loading. Never
        // authorize that pending selection/scroll against different content.
        if let owner = load.coordinateOwner, content.id != owner { return nil }
        if backendSection?.replacesSavedGroup(load.unownedCoordinateGroup) == true { return nil }
        return publication
    }

    // MARK: - State Management

    func updateState(_ state: inout ReaderState) {
        state.edit {
            $0.currentBook = currentBook
            $0.selectedTextVersion = selectedTextVersion
            $0.selectedTOCStructure = selectedTOCStructure?.normalized(for: currentBook?.backendLocator)
            $0.currentLocator = currentBook?.backendLocator == nil ? nil
                : (currentDestination?.focusLocator ?? currentDestination?.sectionLocator
                    ?? backendSection?.locator ?? currentBook?.backendLocator)
            $0.currentPage = currentPage
            $0.currentID = currentID
            $0.currentPart = currentPart
        }
    }

    @discardableResult
    func restore(from state: ReaderState) -> BookContent? {
        guard state.hasContent else {
            cleanUpState()
            return nil
        }

        guard let stateBook = state.currentBook,
              let book = LibraryCatalogStore.shared.booksById[stateBook.id]
        else {
            cleanUpState()
            return nil
        }

        do {
            try bookConnection.connect(archive: book.archive)
            if AppConfig.isUsingBundleMode,
               !IntegrationCache.shared.isBookIntegrated(book)
            {
                cleanUpState()
                return nil
            } else if currentBook !== book {
                currentBook = book
            }

            loadTOC(book: book)

            if let id = state.currentID,
               let content = bookConnection.getContent(bkid: String(book.id), contentId: id)
            {
                updateContentState(with: content)
                return content
            }
        } catch {
            onError?(error)
        }

        return nil
    }

    func resetContentState() {
        resetNavigationLimits()
        contentText = ""
        currentPage = nil
        currentPart = nil
        currentID = nil
        currentContentId = 0
    }

    func cleanUpState() {
        resetContentState()
        currentBook = nil
        windowTitle = ""
        windowSubtitle = ""
        bookConnectionMutex.withLock { c in
            c = .init()
        }
    }

    func refreshCurrentPage(keepScrollPosition: Bool = true) {
        if currentBook?.backendLocator != nil {
            guard let token = loadedBackendContentToken, let content = contentPayload.content,
                  let publication = MacReaderContentPublication(reader: self, token: token,
                      version: loadedBackendTextVersion, content: content),
                  publication.isCurrent(in: self) else { return }
            contentPayload = ContentRenderPayload(bookId: currentBook?.id, text: content.nash,
                content: content, keepScrollPosition: keepScrollPosition)
            onPayloadChanged?(contentPayload)
            guard publication.isCurrent(in: self) else { return }
            onContentChanged?(content)
            return
        }
        guard let currentBook, let currentID,
              let content = bookConnection.getContent(
                  bkid: "\(currentBook.id)",
                  contentId: currentID
              )
        else { return }

        contentPayload = ContentRenderPayload(bookId: currentBook.id, text: content.nash, content: content, keepScrollPosition: keepScrollPosition)
        onPayloadChanged?(contentPayload)
        onContentChanged?(content)
    }

    // MARK: - macOS: Window Title

    func updateWindowTitle(book: BooksData?, page: Int?, part: Int?) {
        guard let book else {
            windowTitle = ""
            windowSubtitle = ""
            onWindowTitleChanged?("", "")
            return
        }

        let title = book.book
        let muallif = LibraryCatalogStore.shared.getAuthor(book.muallif)

        if let page {
            let pageArb = String(page).convertToArabicDigits()
            if let part {
                let partArb = String(part).convertToArabicDigits()
                let subtitle = "\(muallif?.nama ?? "") ・ الصفحة \(pageArb) ・ الجزء \(partArb)"
                windowTitle = title
                windowSubtitle = subtitle
                onWindowTitleChanged?(title, subtitle)
            } else {
                let subtitle = "\(muallif?.nama ?? "") ・ الصفحة \(pageArb)"
                windowTitle = title
                windowSubtitle = subtitle
                onWindowTitleChanged?(title, subtitle)
            }
        } else {
            windowTitle = title
            windowSubtitle = muallif?.nama ?? ""
            onWindowTitleChanged?(title, muallif?.nama ?? "")
        }
    }

    /// Connects to book archive with bundle fallback (macOS only)
    func connectBookWithBundleFallback(_ book: BooksData) async throws {
        try await BookIntegrateModalCenter.shared.ensureIntegrated(book: book)
        try bookConnection.connect(archive: book.archive)
    }

    func handleLibraryFolderChanged() {
        cleanUpState()
    }
}

struct MacAnnotationSnapshot {
    let revision: UInt64
    let resolution: CrossBackendAnnotationResolver.Resolution
}

extension ReaderViewModel {
    var usesSegmentAnnotations: Bool {
        guard let book = currentBook, !book.isImported, let owner = book.backendLocator else { return false }
        return CrossBackendAnnotationResolver.usesSegmentMatching(owner, backendRenderModel?.renderedSegments ?? [])
    }

    // A content ID is shared by editions. Only the reader that published this
    // model can reuse its placements, including after a tab restore.
    var macAnnotationSnapshot: MacAnnotationSnapshot? {
        guard let book = currentBook, !book.isImported, let owner = book.backendLocator else { return nil }
        let segmented = usesSegmentAnnotations
        guard segmented || backendSection?.isCommentaryPage == true || backendSection?.isCommentaryGroup == true
        else { return nil }
        let revision = annotationStore.events.revision
        guard let section = backendSection, let model = backendRenderModel, let content = contentPayload.content,
              contentPayload.bookId == book.id, content.id == currentContentId,
              owner.backend == section.locator.backend, owner.workKey == section.locator.workKey,
              content.backendLocator == section.locator, loadedBackendTextVersion == selectedTextVersion,
              model.text.utf8.elementsEqual(contentText.utf8) else {
            return MacAnnotationSnapshot(revision: revision, resolution: ([], []))
        }
        if let cached = macAnnotationCache, cached.revision == revision { return cached }
        var result = CrossBackendAnnotationResolver.resolution(
            forBookID: book.id, contentID: content.id, text: model.text, locator: section.locator,
            renderedSegments: model.renderedSegments, renderModel: model, repository: annotationStore.repository)
        if segmented {
            // The resolver works in full UTF-16. Mac drawing chooses the stripped
            // range when vowels are hidden, before cleaning and ligature mapping.
            for index in result.placed.indices {
                let full = result.placed[index].rangeDiacritics
                result.placed[index].range = model.text.calculateRangeWithoutHarakat(from: full, in: model.text)
            }
        }
        let snapshot = MacAnnotationSnapshot(revision: revision, resolution: result)
        macAnnotationCache = snapshot
        return snapshot
    }

    func annotationForJump(_ saved: Annotation) -> Annotation? {
        guard usesSegmentAnnotations else { return saved }
        guard let id = saved.id else { return nil }
        return currentAnnotations.first { $0.id == id && $0.bkId == saved.bkId && $0.contentId == saved.contentId }
    }
}
