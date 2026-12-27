//
//  Reader+Content.swift
//  Maktabah
//

import Foundation
import Observation
import OSLog

extension ReaderViewModel {
    // MARK: - Book Loading

    /// Only here does a 404 mean that the text is missing. In a search it is a fault of the service, so the shared
    /// error keeps its status. The embedded library reports its failures in technical English.
    static func failureText(_ error: any Error) -> String {
        if error as? LibraryBackendError == .httpStatus(404) {
            return NSLocalizedString("This text was not found in the library.", comment: "")
        }
        #if os(iOS)
        if error is SefariaRPCError {
            return NSLocalizedString("The server could not answer right now. Try again.", comment: "")
        }
        #endif
        return error.localizedDescription
    }

    /// Retain the exact original invocation before callbacks or suspension.
    /// Ordinary UI calls have no native deadline. Native selection supplies its
    /// already-existing absolute deadline only during canonical apply.
    func makeInitialContentRequest(initialContentId: Int? = nil,
                                   deadlineUptimeNanoseconds: UInt64? = nil) -> ReaderInitialContentRequest? {
        makeContentRequest(input: .initial(initialContentId), deadlineUptimeNanoseconds: deadlineUptimeNanoseconds)
    }

    func makeBackendContentRequest(locator: TextLocator,
                                   deadlineUptimeNanoseconds: UInt64? = nil) -> ReaderInitialContentRequest? {
        makeContentRequest(input: .locator(locator), deadlineUptimeNanoseconds: deadlineUptimeNanoseconds)
    }

    private func contentRequestSource(book: BooksData, input: ReaderInitialContentRequest.Input,
                                      originalDestination: LibraryReaderDestination?) -> ReaderInitialContentRequest.Source {
        .init(reader: ObjectIdentifier(self), book: ObjectIdentifier(book), bookID: book.id,
            bookLocator: book.backendLocator, input: input,
            backend: BackendCoordinator.shared.activeBackendID,
            backendGeneration: BackendCoordinator.shared.generation, originalDestination: originalDestination)
    }

    private func makeContentRequest(input: ReaderInitialContentRequest.Input,
                                    deadlineUptimeNanoseconds: UInt64? = nil) -> ReaderInitialContentRequest? {
        guard let book = currentBook else { return nil }
        return contentLoadCoordinator.beginInitialContentRequest(source: contentRequestSource(book: book,
            input: input, originalDestination: currentDestination), deadlineUptimeNanoseconds: deadlineUptimeNanoseconds)
    }

    private func claimContentRequest(_ supplied: ReaderInitialContentRequest?,
                                      input: ReaderInitialContentRequest.Input, book: BooksData) -> ReaderInitialContentRequest? {
        guard let request = supplied ?? makeContentRequest(input: input),
              contentLoadCoordinator.claimInitialContentRequest(request,
                source: contentRequestSource(book: book, input: input, originalDestination: currentDestination)) else { return nil }
        // The actual book owner is @Observable. One-way invalidation detects a
        // book A→B→A even before the first original section token is issued.
        withObservationTracking {
            _ = self.currentBook
            _ = self.selectedTextVersion
        } onChange: { [weak request] in request?.invalidate() }
        guard contentRequestIsCurrent(request, book: book) else { return nil }
        return request
    }

    /// Legacy detached jumps use the same invocation owner as original loads.
    func beginLegacyNavigationContentRequest(for book: BooksData) -> ReaderInitialContentRequest? {
        guard currentBook === book, book.backendLocator == nil else { return nil }
        return claimContentRequest(nil, input: .initial(nil), book: book)
    }

    func contentRequestIsCurrent(_ request: ReaderInitialContentRequest, book: BooksData) -> Bool {
        guard let actual = request.state, currentBook === book,
              request.source == contentRequestSource(book: book, input: request.source.input,
                originalDestination: request.source.originalDestination),
              currentDestination == actual.destination else {
            request.invalidate()
            return false
        }
        return true
    }

    /// Loads initial content, optionally restoring a specific contentId.
    func loadInitialContent(initialContentId: Int? = nil,
                            continuing initialRequest: ReaderInitialContentRequest? = nil) {
        guard let book = currentBook,
              let request = claimContentRequest(initialRequest, input: .initial(initialContentId), book: book) else { return }
        tocViewModel.ensureTOC(book: book)
        guard contentRequestIsCurrent(request, book: book) else { return }
        if let locator = book.backendLocator {
            loadBackendInitialContent(book: book, locator: locator, initialContentId: initialContentId, request: request)
            return
        }

        do {
            try bookConnection.connect(archive: book.archive)
        } catch {
            guard contentRequestIsCurrent(request, book: book) else { return }
            contentText = DatabaseError.bookNotFound(book.archive).localizedDescription
        }
        guard contentRequestIsCurrent(request, book: book) else { return }

        guard let initialContentId else {
            loadFromHistory(for: book, validating: { self.contentRequestIsCurrent(request, book: book) })
            if contentRequestIsCurrent(request, book: book) { contentLoadCoordinator.finishInitialContentRequest(request) }
            return
        }

        if let content = getContent(
            bkId: book.id,
            contentId: initialContentId
        ) {
            guard contentRequestIsCurrent(request, book: book) else { return }
            updateContentState(with: content, validating: { self.contentRequestIsCurrent(request, book: book) })
        } else {
            guard contentRequestIsCurrent(request, book: book) else { return }
            contentText = "Content ID not found."
        }
        if contentRequestIsCurrent(request, book: book) { contentLoadCoordinator.finishInitialContentRequest(request) }
    }

    private func loadBackendInitialContent(book: BooksData, locator: TextLocator,
                                           initialContentId: Int? = nil, request: ReaderInitialContentRequest) {
        guard contentRequestIsCurrent(request, book: book) else { return }
        backendLoadTask?.cancel()
        guard contentRequestIsCurrent(request, book: book) else { return }
        #if os(macOS)
        // Retire the previous native body before this original invocation suspends.
        contentPayload = ContentRenderPayload(bookId: book.id, text: "")
        guard contentRequestIsCurrent(request, book: book) else { return }
        onPayloadChanged?(contentPayload)
        guard contentRequestIsCurrent(request, book: book) else { return }
        #endif
        backendLoadTask = Task { @MainActor [weak self] in
            defer { if Task.isCancelled { request.invalidate() } }
            guard let self, !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
            var target = locator
            var targetFocus: TextLocator? = nil
            var hasExplicitLocator = false
            if let initialContentId {
                if let initialLocator = LegacyIdentityRegistry.shared.locator(for: initialContentId) {
                    // Keep the original registry lookup/resolver order and IDs.
                    // Its result must still belong to this exact original book.
                    guard initialLocator.backend == locator.backend, initialLocator.workKey == locator.workKey else {
                        request.invalidate(); return
                    }
                    let resolved = ReaderDestinationResolver.resolve(locator: self.annotationPassage(
                        initialLocator, contentID: initialContentId))
                    target = resolved.sectionLocator
                    targetFocus = resolved.focusLocator
                    if let focus = resolved.focusLocator {
                        self.selectedSegmentLocator = focus
                        guard self.contentRequestIsCurrent(request, book: book),
                              self.contentLoadCoordinator.recordInitialContentDestination(resolved.destination, request: request) else { return }
                        self.currentDestination = resolved.destination
                        guard self.contentRequestIsCurrent(request, book: book) else { return }
                    }
                    hasExplicitLocator = true
                } else if locator.backend == .otzaria {
                    target = TextLocator(backend: locator.backend, workKey: locator.workKey, position: .legacyLine(initialContentId))
                    // The original database uses zero-based line indices. An
                    // explicit search/TOC line 0 is content, not an unspecified
                    // work root to replace with the first navigation heading.
                    hasExplicitLocator = true
                }
            } else {
                if LibraryReadingUnitPolicy.isWorkRoot(locator) {
                    let entries = await QualifiedLocatorStore.shared.entries()
                    guard !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
                    if let recent = entries.first(where: {
                        $0.locator.backend == locator.backend && $0.locator.workKey == locator.workKey
                    }) {
                        target = LibraryReadingUnitPolicy.preferringRecent(target, recentLocator: recent.locator)
                    }
                }
            }
            guard !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
            if LibraryReadingUnitPolicy.requiresBoundedResolution(
                target,
                hasExplicitLocator: hasExplicitLocator
            ) {
                let work = LibraryWork(
                    locator: locator,
                    title: locator.workKey,
                    heTitle: book.book,
                    categories: [],
                    description: nil
                )
                do {
                    // Only where the book begins. Its complete contents load on
                    // their own and must not hold the text back.
                    target = try await BackendCoordinator.shared.firstReadingUnit(for: work)
                    guard !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
                } catch is CancellationError {
                    request.invalidate()
                    return
                } catch {
                    guard !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
                    self.backendLoadTask = nil
                    guard self.contentRequestIsCurrent(request, book: book) else { return }
                    let message = Self.failureText(error)
                    self.contentText = message
                    guard self.contentRequestIsCurrent(request, book: book) else { return }
                    #if os(iOS)
                    self.noteSavedBookFailure(error)
                    #endif
                    self.state = .error(message)
                    #if os(macOS)
                    guard !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
                    self.onError?(error)
                    guard !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
                    #endif
                    request.invalidate()
                    return
                }
            }
            guard !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
            self.backendLoadTask = nil
            guard !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
            self.loadBackendContent(LibraryReaderDestination(sectionLocator: target, focusLocator: targetFocus), continuing: request)
        }
    }

    func loadBackendContent(_ destination: LibraryReaderDestination,
                            continuing initialRequest: ReaderInitialContentRequest? = nil) {
        guard let book = currentBook else { return }
        let request: ReaderInitialContentRequest
        if let initialRequest {
            // Only the original initial resolver can continue its already
            // consumed invocation; it cannot claim or issue another request.
            guard case .initial = initialRequest.source.input,
                  contentRequestIsCurrent(initialRequest, book: book) else { return }
            request = initialRequest
        } else {
            guard let created = claimContentRequest(nil, input: .destination(destination), book: book) else { return }
            request = created
        }
        guard contentLoadCoordinator.beginInitialContentHandoff(request, destination: destination),
              contentLoadCoordinator.recordInitialContentDestination(destination, request: request) else { return }
        currentDestination = destination
        guard contentRequestIsCurrent(request, book: book) else { return }
        loadBackendContentInternal(locator: destination.sectionLocator, focusLocator: destination.focusLocator, request: request, book: book)
    }

    func loadBackendContent(_ locator: TextLocator,
                            continuing initialRequest: ReaderInitialContentRequest? = nil) {
        guard let book = currentBook,
              let request = claimContentRequest(initialRequest, input: .locator(locator), book: book) else { return }
        tocViewModel.ensureTOC(book: book)
        guard contentRequestIsCurrent(request, book: book) else { return }
        let focus = ReaderDestinationResolver.inheritedFocus(for: locator, current: currentDestination,
            model: backendRenderModel)
        guard contentLoadCoordinator.beginInitialContentHandoff(request,
            destination: LibraryReaderDestination(sectionLocator: locator, focusLocator: focus)) else { return }
        loadBackendContentInternal(locator: locator, focusLocator: focus, request: request, book: book)
    }


    #if os(iOS)
    /// Restore a saved native position under the same original request owner.
    /// A legacy ordinal without source evidence is retained, never recaptured.
    func restoreSavedContent(locator: TextLocator?, initialContentId: Int?,
                             savedBook: OtzariaReaderRestorationIdentity,
                             continuing initialRequest: ReaderInitialContentRequest? = nil) {
        guard let book = currentBook else { return }
        guard book.backendLocator?.backend == .otzaria else {
            if let locator { loadBackendContent(locator, continuing: initialRequest) }
            else { loadInitialContent(initialContentId: initialContentId, continuing: initialRequest) }
            return
        }
        let input: ReaderInitialContentRequest.Input = locator.map { .locator($0) } ?? .initial(initialContentId)
        guard let request = claimContentRequest(initialRequest, input: input, book: book) else { return }
        let anchor = readerState.otzariaSourceAnchor
        let position = readerState.otzariaRestorationPosition ?? OtzariaReaderRestorationPosition(book: savedBook, locator: locator, contentID: initialContentId,
            page: readerState.currentPage ?? currentPage, part: readerState.currentPart ?? currentPart,
            scrollPosition: readerState.scrollPosition, selectedRange: readerState.selectedRange)
        readerState.otzariaRestorationPosition = position
        guard contentRequestIsCurrent(request, book: book) else { return }
        tocViewModel.ensureTOC(book: book)
        guard contentRequestIsCurrent(request, book: book) else { return }
        backendLoadTask?.cancel()
        guard contentRequestIsCurrent(request, book: book) else { return }
        state = .loading
        guard contentRequestIsCurrent(request, book: book) else { return }
        let version = selectedTextVersion
        let bookID = book.id
        let bookLocator = book.backendLocator
        backendLoadTask = Task { @MainActor [weak self] in
            defer { if Task.isCancelled { request.invalidate() } }
            guard let self, !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
            do {
                guard let anchor, savedBook.bookID == bookID else { throw OtzariaReaderSourceAnchorError.unresolved }
                let resolution = try await OtzariaReaderSourceAnchorService.offMain {
                    try OtzariaReaderSourceAnchorService.resolve(anchor, savedLocator: locator,
                        bookID: bookID, bookLocator: bookLocator, version: version)
                }
                try Task.checkCancellation()
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                let destination = LibraryReaderDestination(sectionLocator: resolution.locator, focusLocator: nil)
                guard self.contentLoadCoordinator.beginInitialContentHandoff(request, destination: destination) else { return }
                // This is a proof-bound handoff inside the original loader.
                // Its source.input and absolute native deadline remain unchanged.
                self.backendLoadTask = nil
                self.loadBackendContentInternal(locator: resolution.locator, focusLocator: nil,
                    request: request, book: book, restoringAnchor: anchor,
                    restoringSourceIsCurrent: { try OtzariaReaderSourceAnchorService.requireCurrent(resolution.observation) })
            } catch is CancellationError {
                request.invalidate()
            } catch {
                guard !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
                self.contentText = OtzariaReaderSourceAnchorError.unresolved.localizedDescription
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                self.state = .error(OtzariaReaderSourceAnchorError.unresolved.localizedDescription)
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                self.backendLoadTask = nil
                request.invalidate()
            }
        }
    }
    #endif

    private func loadBackendContentInternal(locator: TextLocator, focusLocator: TextLocator?,
                                            request: ReaderInitialContentRequest, book: BooksData,
                                            restoringAnchor: OtzariaReaderSourceAnchor? = nil,
                                            restoringSourceIsCurrent: (@Sendable () throws -> Void)? = nil) {
        tocViewModel.ensureTOC(book: book)
        guard contentRequestIsCurrent(request, book: book) else { return }
        // A section that comes with its passage was already resolved; "2a:7"
        // alone would be cut again to its page.
        let resolved = ReaderDestinationResolver.resolve(locator: locator)
        let effectiveSection = focusLocator == nil ? resolved.sectionLocator : locator
        let effectiveFocus = focusLocator ?? resolved.focusLocator
        let destination = LibraryReaderDestination(sectionLocator: effectiveSection, focusLocator: effectiveFocus)
        guard contentLoadCoordinator.recordInitialContentDestination(destination, request: request) else { return }
        currentDestination = destination
        guard contentRequestIsCurrent(request, book: book) else { return }
        selectedSegmentLocator = effectiveFocus
        guard contentRequestIsCurrent(request, book: book) else { return }
        backendLoadTask?.cancel()
        guard contentRequestIsCurrent(request, book: book) else { return }
        state = .loading
        guard contentRequestIsCurrent(request, book: book) else { return }
        #if os(macOS)
        contentPayload = ContentRenderPayload(bookId: book.id, text: "")
        guard contentRequestIsCurrent(request, book: book) else { return }
        onPayloadChanged?(contentPayload)
        guard contentRequestIsCurrent(request, book: book) else { return }
        #endif
        let scrollTarget: ReaderScrollTarget? = pendingReaderScrollTarget == .top ? .top : (pendingReaderScrollTarget == .bottom ? .bottom : nil)
        guard let token = contentLoadCoordinator.beginRequest(continuing: request,
            backend: effectiveSection.backend,
            workKey: effectiveSection.workKey,
            sectionLocator: effectiveSection,
            scrollTarget: scrollTarget
        ), contentRequestIsCurrent(request, book: book) else { return }
        let version = selectedTextVersion
        backendLoadTask = Task { @MainActor [weak self] in
            defer { if Task.isCancelled { request.invalidate() } }
            guard let self, !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
            do {
                #if os(iOS)
                let sourceObservation: OtzariaReaderSourceAnchorService.Observation?
                if effectiveSection.backend == .otzaria {
                    sourceObservation = try? await OtzariaReaderSourceAnchorService.offMain {
                        try OtzariaReaderSourceAnchorService.observe()
                    }
                } else { sourceObservation = nil }
                try Task.checkCancellation()
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                let sourceUnitMode = OtzariaMaayanotBridge.shared.currentReadingUnitMode
                #endif
                let section = try await ReaderDestinationResolver.loadSection(for: destination) { target in
                    if let version {
                        return try await BackendCoordinator.shared.section(at: target, version: version)
                    }
                    return try await BackendCoordinator.shared.section(at: target)
                }
                try Task.checkCancellation()
                guard self.contentRequestIsCurrent(request, book: book),
                      self.contentLoadCoordinator.canApplyContent(token: token, currentBookLocator: self.currentBook?.backendLocator) else { return }
                let renderModel = try await MaayanotBackendAdapter.preparedRenderModel(from: section, focus: effectiveFocus)
                try Task.checkCancellation()
                guard self.contentRequestIsCurrent(request, book: book),
                      self.contentLoadCoordinator.canApplyContent(token: token, currentBookLocator: self.currentBook?.backendLocator) else { return }
                let content = try MaayanotBackendAdapter.content(from: section, renderModel: renderModel)
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                #if os(iOS)
                let sourceAnchor: OtzariaReaderSourceAnchor?
                if let sourceObservation {
                    let savedLocator = effectiveFocus ?? content.backendLocator ?? section.locator
                    let bookID = book.id
                    let text = content.nash
                    let renderedLocator = content.backendLocator ?? section.locator
                    sourceAnchor = try? await OtzariaReaderSourceAnchorService.offMain {
                        let captured = try OtzariaReaderSourceAnchorService.capture(observation: sourceObservation,
                            bookID: bookID, locator: savedLocator, renderedLocator: renderedLocator,
                            text: text, version: version, mode: sourceUnitMode)
                        // Keep the resolver's exact selected source across the
                        // second original load, including a selection A→B→A.
                        try restoringSourceIsCurrent?()
                        return captured
                    }
                } else { sourceAnchor = nil }
                try Task.checkCancellation()
                guard self.contentRequestIsCurrent(request, book: book),
                      self.contentLoadCoordinator.canApplyContent(token: token, currentBookLocator: self.currentBook?.backendLocator) else { return }
                var editionChanged = false
                if let restoringAnchor {
                    if !restoringAnchor.verifiesDisplayedText(content.nash, version: version),
                       case .legacyLine(let line) = locator.position {
                        editionChanged = OtzariaReaderSourceAnchorService.verifiesPreviousRendering(
                            restoringAnchor, lineIndex: line, version: version)
                    }
                    guard let sourceAnchor, sourceAnchor.lineID == restoringAnchor.lineID,
                          sourceAnchor.bookID == restoringAnchor.bookID,
                          sourceAnchor.canonicalTitle == restoringAnchor.canonicalTitle,
                          sourceAnchor.sourceName == restoringAnchor.sourceName,
                          sourceAnchor.corpus.profileID == restoringAnchor.corpus.profileID,
                          sourceAnchor.corpus.profileVersion == restoringAnchor.corpus.profileVersion,
                          sourceAnchor.corpus.repository == restoringAnchor.corpus.repository,
                          sourceAnchor.lineTextSHA256 == restoringAnchor.lineTextSHA256,
                          editionChanged || restoringAnchor.verifiesDisplayedText(content.nash, version: version) else {
                        throw OtzariaReaderSourceAnchorError.unresolved
                    }
                }
                let restoredPosition = restoringAnchor == nil || editionChanged ? nil : self.readerState.otzariaRestorationPosition
                #endif
                self.backendSection = section
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                self.backendRenderModel = renderModel
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                guard self.retainBackendContent(content, version: version, token: token) else { return }
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                // The original publisher checks this same retained source
                // between its existing fields/callbacks. A replacement cannot
                // let the outer publication continue or clear its new Task.
                self.updateContentState(with: content, validating: { self.contentRequestIsCurrent(request, book: book) })
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                #if os(iOS)
                // Observation may synchronously replace this invocation before
                // its mutation begins. Validate inside the original inout edit,
                // so a stale whole-state copy cannot erase the successor's save.
                self.readerState.edit { state in
                    guard self.contentRequestIsCurrent(request, book: book) else { return }
                    state.otzariaSourceAnchor = sourceAnchor
                    if editionChanged {
                        state.scrollPosition = nil
                        state.selectedRange = nil
                    } else if let restoredPosition {
                        state.scrollPosition = restoredPosition.scrollPosition
                        state.selectedRange = restoredPosition.selectedRange
                    }
                    state.otzariaRestorationPosition = nil
                }
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                if restoredPosition != nil {
                    self.needsScrollRestore = true
                    guard self.contentRequestIsCurrent(request, book: book) else { return }
                }
                #endif
                self.selectedSegmentLocator = Self.displayedFocus(
                    of: self.currentDestination, in: section, renderModel: renderModel)
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                self.state = .loaded
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                if let workLocator = self.currentBook?.backendLocator, self.navigationItems.isEmpty,
                   !self.tocViewModel.hasCurrentNavigationStructure(for: book) {
                    let work = LibraryWork(
                        locator: workLocator,
                        title: workLocator.workKey,
                        heTitle: self.currentBook?.book,
                        categories: [],
                        description: nil
                    )
                    let navGen = self.contentLoadCoordinator.beginNavigationItemsRequest(for: workLocator.workKey)
                    Task { [weak self] in
                        guard let self else { return }
                        if let items = try? await BackendCoordinator.shared.navigationItems(for: work) {
                            await MainActor.run {
                                guard self.contentRequestIsCurrent(request, book: book),
                                      self.contentLoadCoordinator.isNavigationItemsRequestActive(generation: navGen, workKey: workLocator.workKey) else { return }
                                self.navigationItems = items
                            }
                        }
                    }
                }
            } catch is CancellationError {
                request.invalidate()
                return
            } catch LibraryBackendError.staleRequest {
                request.invalidate()
                return
            } catch {
                guard !Task.isCancelled, self.contentRequestIsCurrent(request, book: book),
                      self.contentLoadCoordinator.isTokenActive(token) else { return }
                let message = restoringAnchor == nil ? Self.failureText(error)
                    : OtzariaReaderSourceAnchorError.unresolved.localizedDescription
                self.contentText = message
                guard self.contentRequestIsCurrent(request, book: book) else { return }
                #if os(iOS)
                self.noteSavedBookFailure(error)
                #endif
                self.state = .error(message)
                #if os(macOS)
                guard !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
                self.onError?(error)
                guard !Task.isCancelled, self.contentRequestIsCurrent(request, book: book) else { return }
                #endif
                if self.contentRequestIsCurrent(request, book: book) { self.backendLoadTask = nil }
                request.invalidate()
                return
            }
            if self.contentRequestIsCurrent(request, book: book), self.contentLoadCoordinator.isTokenActive(token) {
                self.backendLoadTask = nil
                if self.contentRequestIsCurrent(request, book: book) { self.contentLoadCoordinator.finishInitialContentRequest(request) }
            }
        }
    }

    /// The displayed line of the requested passage: a range is marked at its
    /// first line, and a request that turned out to be the section itself is
    /// simply shown from its start.
    private static func displayedFocus(of destination: LibraryReaderDestination?, in section: LibraryTextSection,
                                       renderModel: LibraryReaderRenderModel) -> TextLocator? {
        guard let destination else { return nil }
        guard section.locator.backend != .otzaria else { return destination.focusLocator }
        if let focus = destination.focusLocator {
            return focus == section.locator ? nil : renderModel.renderedSegment(for: focus)?.locator ?? focus
        }
        // A book without chapters opens whole, also when one paragraph was chosen.
        guard destination.sectionLocator != section.locator,
              let line = renderModel.renderedSegment(for: destination.sectionLocator),
              line.locator != renderModel.renderedSegments.first?.locator else { return nil }
        return line.locator
    }

    func loadTOC(book: BooksData) {
        tocViewModel.loadTOC(book: book)
    }

    func getContent(bkId: Int, contentId: Int) -> BookContent? {
        bookConnection.getContent(bkid: String(bkId), contentId: contentId)
    }

    func loadFromHistory(for book: BooksData, validating isCurrent: (() -> Bool)? = nil) {
        guard isCurrent?() ?? true else { return }
        // Try to restore from history first
        guard let lastContentId = historyVM.entriesByBookId[book.id]?.lastContentId,
              let content = bookConnection.getContent(bkid: String(book.id), contentId: lastContentId)
        else {
            getFirstBookContent(for: book, validating: isCurrent)
            return
        }

        updateContentState(with: content, validating: isCurrent)
    }

    func getFirstBookContent(for book: BooksData, validating isCurrent: (() -> Bool)? = nil) {
        guard isCurrent?() ?? true else { return }
        if let content = bookConnection.getFirstContent(bkid: String(book.id)) {
            updateContentState(with: content, validating: isCurrent)
        } else {
            guard isCurrent?() ?? true else { return }
            contentText = "No content found for this book."
        }
    }

    func fetchBookInfo(completion: @escaping (BooksData?) -> Void) {
        guard let currentBook else {
            completion(nil)
            return
        }
        let dm = LibraryCatalogStore.shared
        guard let bookOnLibrary = dm.getBook([currentBook.id]).first else {
            completion(nil)
            return
        }
        self.currentBook = bookOnLibrary
        dm.loadBookInfo(bookOnLibrary.id) {
            completion(bookOnLibrary)
        }
    }

}
