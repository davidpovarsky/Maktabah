import Foundation

@MainActor
enum MaayanotBackendAdapter {

    /// Resolve the whole selected set through the original, current catalog.
    /// Dropping an unresolved ID would silently turn a book search into a
    /// broader request, especially while the catalog is loading or replacing.
    static func genericSearchScope(bookIDs: Set<Int>, in manager: LibraryCatalogStore)
        throws -> (workKeys: [String], filters: [String]) {
        guard !bookIDs.isEmpty else { return ([], []) }
        let coordinator = BackendCoordinator.shared
        let backend = coordinator.activeBackendID
        guard !coordinator.usesNativeMaayanotDataPath,
              manager.isDataLoaded, manager.loadedBackendID == backend,
              manager.loadedBackendGeneration == coordinator.generation else {
            throw LibraryBackendError.staleRequest
        }
        let books = manager.booksById
        var workKeys: [String] = []
        var filters: [String] = []
        var everyBookHasFilter = true
        for id in bookIDs.sorted() {
            guard let book = books[id], let locator = book.backendLocator,
                  locator.backend == backend, !locator.workKey.isEmpty else {
                throw LibraryBackendError.invalidLocator
            }
            workKeys.append(locator.workKey)
            if let path = book.backendSearchPath, !path.isEmpty {
                filters.append(path)
            } else {
                everyBookHasFilter = false
            }
        }
        // Embedded resolves these exact work keys against the original
        // engine's search_toc inside its RPC. Legacy keeps its original
        // complete-filter or work-key fallback route.
        return (workKeys, everyBookHasFilter ? filters : [])
    }
    /// Whether the active backend provides its own catalog/text path instead of
    /// Maktabah's native SQLite data.  Replaces the former ``usesGenericModels``
    /// which hard-coded ``selected == .sefaria``.
    nonisolated static var usesGenericModels: Bool {
        if Thread.isMainThread {
            return MainActor.assumeIsolated {
                !BackendCoordinator.shared.usesNativeMaayanotDataPath
            }
        } else {
            return DispatchQueue.main.sync {
                MainActor.assumeIsolated {
                    !BackendCoordinator.shared.usesNativeMaayanotDataPath
                }
            }
        }
    }

    static func loadLibraryIfNeeded() async throws -> (roots: [CategoryData], books: [Int: BooksData])? {
        guard !BackendCoordinator.shared.usesNativeMaayanotDataPath else { return nil }
        let otzariaBooks: [BooksData]
        #if os(iOS)
        if (try? OtzariaMaayanotBridge.shared.restoreDatabaseIfPossible()) == true {
            otzariaBooks = (try? OtzariaMaayanotBridge.shared.fetchAllBooks()) ?? []
        } else {
            otzariaBooks = []
        }
        #else
        otzariaBooks = []
        #endif
        CrossBackendBookIdentityIndex.shared.prepare(
            otzariaBooks: otzariaBooks.map { (id: $0.id, title: $0.book) }
        )
        let nodes = try await BackendCoordinator.shared.catalog()
        let backendID = BackendCoordinator.shared.activeBackendID
        let catalogWorks = nodes.flatMap(Self.catalogWorks)
        CrossBackendBookIdentityIndex.shared.prepare(catalogWorks: catalogWorks)
        var books: [Int: BooksData] = [:]

        #if DEBUG
        for collision in LibraryCatalogIntegrityAudit.collisions(in: nodes) {
            let paths = collision.paths.map { $0.joined(separator: "/") }.joined(separator: " | ")
            print("Catalog identity collision [\(collision.kind.rawValue)] \(collision.identifier) \(collision.title): \(paths)")
        }
        #endif

        func convert(_ node: LibraryCatalogNode, level: Int, parentID: Int?) throws -> Any {
            if let work = node.work {
                let title = LibraryPresentationPolicy.workTitle(title: work.title, heTitle: work.heTitle)
                var id = try CrossBackendBookIdentityIndex.shared.canonicalID(for: work)
                    ?? LegacyIdentityRegistry.shared.id(for: work.locator, title: title)
                if let existing = books[id], !Self.isSameCanonicalWork(existing, work) {
                    id = try LegacyIdentityRegistry.shared.id(for: work.locator, title: title)
                }
                CrossBackendBookIdentityIndex.shared.register(work, canonicalID: id)
                // A book that shares another library's number skips the line above
                // that stores its title, and kept the one of an earlier language.
                LegacyIdentityRegistry.shared.register(title: title, for: work.locator)
                let book = BooksData(id: id, book: title, archive: 0, muallif: 0,
                    bithoqoh: work.description ?? "", info: work.title)
                book.backendLocator = work.locator
                book.backendSearchPath = work.searchPath
                book.catId = parentID
                if books[id] == nil { books[id] = book }
                return book
            }
            let categoryLocator = TextLocator(backend: backendID,
                workKey: "category:\(node.id)", position: .legacyLine(0))
            let id = try LegacyIdentityRegistry.shared.id(for: categoryLocator)
            let category = CategoryData(
                id: id,
                name: LibraryPresentationPolicy.categoryTitle(title: node.title, heTitle: node.heTitle),
                level: level,
                order: 0,
                parentId: parentID
            )
            category.children = try node.children.map { try convert($0, level: level + 1, parentID: id) }
            return category
        }
        let roots = try nodes.compactMap { try convert($0, level: 1, parentID: nil) as? CategoryData }
        return (roots, books)
    }

    private static func catalogWorks(_ node: LibraryCatalogNode) -> [LibraryWork] {
        (node.work.map { [$0] } ?? []) + node.children.flatMap(catalogWorks)
    }

    private static func isSameCanonicalWork(_ book: BooksData, _ work: LibraryWork) -> Bool {
        guard let locator = book.backendLocator else { return false }
        return locator.backend == work.locator.backend && locator.workKey == work.locator.workKey
    }

    static func renderModel(
        from section: LibraryTextSection,
        preferredMode: LibraryReaderTextMode
    ) -> LibraryReaderRenderModel {
        LibraryReaderRenderModel(section: section, preferredMode: preferredMode)
    }

    /// Re-read the existing preference after suspension: a mode changed while
    /// a large chapter was preparing must not publish an obsolete rendering.
    static func preparedRenderModel(from section: LibraryTextSection, focus: TextLocator? = nil) async throws -> LibraryReaderRenderModel {
        while true {
            try Task.checkCancellation()
            let mode = TextViewState.shared.readerTextMode
            let model = try await LibraryReaderRenderModel.prepare(section: section, preferredMode: mode, focus: focus)
            if TextViewState.shared.readerTextMode == mode { return model }
        }
    }

    #if os(iOS)
    static func setReaderTextMode(_ mode: LibraryReaderTextMode, reader: ReaderViewModel) {
        TextViewState.shared.setReaderTextMode(mode)
        // The in-flight section load observes this preference before publishing.
        // Never replace its destination with the previously displayed section.
        if case .loading = reader.state { return }
        guard reader.hasCurrentBackendContent, let section = reader.backendSection else { return }
        let version = reader.loadedBackendTextVersion
        reader.backendLoadTask?.cancel()
        let token = reader.contentLoadCoordinator.beginRequest(
            backend: section.locator.backend, workKey: section.locator.workKey,
            sectionLocator: section.locator)
        reader.backendLoadTask = Task { @MainActor [weak reader] in
            guard let reader else { return }
            defer {
                if reader.contentLoadCoordinator.isTokenActive(token) { reader.backendLoadTask = nil }
            }
            do {
                let model = try await preparedRenderModel(from: section, focus: reader.currentDestination?.focusLocator)
                try Task.checkCancellation()
                guard reader.contentLoadCoordinator.canApplyContent(
                    token: token, currentBookLocator: reader.currentBook?.backendLocator) else { return }
                reader.backendRenderModel = model
                reader.selectedSegmentLocator = model.commentaryFocus(in: section.locator,
                    requested: reader.currentDestination?.focusLocator)
                let content = try content(from: section, renderModel: model)
                guard reader.retainBackendContent(content, version: version, token: token) else { return }
                reader.updateContentState(with: content)
            } catch is CancellationError {
                return
            } catch {
                guard reader.contentLoadCoordinator.isTokenActive(token) else { return }
                reader.state = .error(error.localizedDescription)
            }
        }
    }
    #endif

    static func content(from section: LibraryTextSection, renderModel: LibraryReaderRenderModel) throws -> BookContent {
        let id = try LegacyIdentityRegistry.shared.id(for: section.locator)
        let displayRef = renderModel.mode == .translation
            ? section.displayRef
            : (section.heRef ?? section.displayRef)
        return BookContent(id: id, nash: renderModel.text, page: 1, part: 1,
            heRef: displayRef, backendLocator: section.locator)
    }

    static func searchItem(from hit: LibrarySearchHit) throws -> SearchResultItem {
        let workPosition: TextPosition = switch hit.locator.position {
        case .canonicalRef: .canonicalRef(hit.locator.workKey)
        case .legacyLine:   .legacyLine(0)
        }
        let workLocator = TextLocator(backend: hit.locator.backend, workKey: hit.locator.workKey,
            position: workPosition)
        let id = try CrossBackendBookIdentityIndex.shared.canonicalID(for: workLocator)
            ?? LegacyIdentityRegistry.shared.id(for: workLocator)
        let resultID = try LegacyIdentityRegistry.shared.id(for: hit.locator)

        var bookTitle: String
        var locationDisplayText: String? = nil
        var page = 0
        var part = 0

        if hit.locator.backend != .otzaria {
            // Both Sefaria engines name a passage by its reference, not by a page.
            // "ספרא, קדושים, פרק ד י״ב" is the book, then ", קדושים…".
            let separators = CharacterSet.whitespaces.union(CharacterSet(charactersIn: ","))
            let engWork = hit.locator.workKey
            let engLocation: String? = if hit.displayRef.hasPrefix(engWork) {
                hit.displayRef.dropFirst(engWork.count).trimmingCharacters(in: separators)
            } else {
                nil
            }

            if LibraryPresentationPolicy.prefersHebrew(), let heRef = hit.heRef {
                if let registeredTitle = LegacyIdentityRegistry.shared.title(for: workLocator),
                   heRef.hasPrefix(registeredTitle) {
                    bookTitle = registeredTitle
                    let loc = heRef.dropFirst(registeredTitle.count).trimmingCharacters(in: separators)
                    locationDisplayText = loc.isEmpty ? engLocation : loc
                } else if let colonIndex = heRef.lastIndex(of: ":") {
                    let isTalmud = (engLocation?.contains("a") == true || engLocation?.contains("b") == true)
                    let prefixBeforeColon = heRef[..<colonIndex]
                    if let lastSpace = prefixBeforeColon.lastIndex(of: " ") {
                        let potentialTitleIndex: String.Index
                        if isTalmud {
                            let beforeLast = prefixBeforeColon[..<lastSpace]
                            potentialTitleIndex = beforeLast.lastIndex(of: " ") ?? lastSpace
                        } else {
                            potentialTitleIndex = lastSpace
                        }
                        let titleCandidate = String(heRef[..<potentialTitleIndex]).trimmingCharacters(in: .whitespaces)
                        let locCandidate = String(heRef[potentialTitleIndex...]).trimmingCharacters(in: .whitespaces)
                        if !titleCandidate.isEmpty {
                            bookTitle = titleCandidate
                            locationDisplayText = locCandidate
                        } else {
                            bookTitle = heRef
                            locationDisplayText = engLocation
                        }
                    } else {
                        bookTitle = heRef
                        locationDisplayText = engLocation
                    }
                } else {
                    bookTitle = heRef
                    locationDisplayText = engLocation
                }
            } else {
                bookTitle = engWork
                locationDisplayText = (engLocation?.isEmpty == false) ? engLocation : nil
            }
            page = 0
            part = 0
        } else {
            // The hit has no printed page; its reference is the book, then the place.
            let reference = LibraryPresentationPolicy.prefersHebrew()
                ? (hit.heRef ?? hit.displayRef)
                : hit.displayRef
            bookTitle = reference
            if let title = LegacyIdentityRegistry.shared.title(for: workLocator)
                ?? resolveBook(for: workLocator, in: LibraryCatalogStore.shared)?.book,
               !title.isEmpty, reference.hasPrefix(title) {
                let place = reference.dropFirst(title.count)
                    .trimmingCharacters(in: .whitespaces.union(CharacterSet(charactersIn: ",")))
                bookTitle = title
                locationDisplayText = place.isEmpty ? nil : place
            }
        }

        let (formattedSnippet, highlightTerms) = MaayanotSearchSnippetFormatter.formatSnippet(hit.snippet)

        return SearchResultItem(
            archive: hit.locator.backend.displayName,
            tableName: "qualified:\(id)",
            bookId: resultID,
            bookTitle: bookTitle,
            page: page,
            part: part,
            attributedText: formattedSnippet,
            backendLocator: hit.locator,
            locationDisplayText: locationDisplayText,
            highlightTerms: highlightTerms.isEmpty ? nil : highlightTerms,
            versionTitle: hit.versionTitle,
            resultLanguage: hit.language,
            isTranslation: hit.isTranslation
        )
    }

    static func resolveBook(for locator: TextLocator, in manager: LibraryCatalogStore) -> BooksData? {
        if locator.backend == .otzaria {
            let numericId = locator.workKey.hasPrefix("book:")
                ? Int(locator.workKey.dropFirst("book:".count))
                : Int(locator.workKey)
            #if os(iOS)
            if let resolved = try? OtzariaMaayanotBridge.shared.resolveBook(
                stableKey: locator.workKey,
                expectedBookId: numericId ?? 0
            ) {
                let copy = BooksData(
                    id: resolved.id, book: resolved.book, archive: resolved.archive,
                    muallif: resolved.muallif, bithoqoh: resolved.bithoqoh, info: resolved.info,
                    backendLocator: locator, backendSearchPath: resolved.backendSearchPath
                )
                copy.catId = resolved.catId
                copy.pdfCs = resolved.pdfCs
                copy.orderIndex = resolved.orderIndex
                copy.totalLines = resolved.totalLines
                return copy
            }
            #endif
            if let numericId, let direct = manager.getBook([numericId]).first {
                let copy = BooksData(
                    id: direct.id, book: direct.book, archive: direct.archive,
                    muallif: direct.muallif, bithoqoh: direct.bithoqoh, info: direct.info,
                    backendLocator: locator, backendSearchPath: direct.backendSearchPath
                )
                copy.catId = direct.catId
                copy.pdfCs = direct.pdfCs
                copy.orderIndex = direct.orderIndex
                copy.totalLines = direct.totalLines
                return copy
            }
        }
        let workPosition: TextPosition = switch locator.position {
        case .canonicalRef: .canonicalRef(locator.workKey)
        case .legacyLine:   .legacyLine(0)
        }
        let workLocator = TextLocator(backend: locator.backend, workKey: locator.workKey,
            position: workPosition)
        guard let id = CrossBackendBookIdentityIndex.shared.canonicalID(for: workLocator)
            ?? (try? LegacyIdentityRegistry.shared.id(for: workLocator)) else { return nil }
        if let original = manager.getBook([id]).first {
            let copy = BooksData(id: original.id, book: original.book, archive: original.archive,
                muallif: original.muallif, bithoqoh: original.bithoqoh, info: original.info,
                backendLocator: locator)
            copy.catId = original.catId
            copy.backendSearchPath = original.backendSearchPath
            copy.pdfCs = original.pdfCs
            copy.orderIndex = original.orderIndex
            copy.totalLines = original.totalLines
            return copy
        }
        // Cold catalog miss: Library catalog hasn't been loaded yet (e.g. user
        // went to Search before opening Library tab).  Synthesise a minimal
        // BooksData so the reader can still open the locator.
        // The catalogue's current name first: the stored one keeps the language
        // of the run that saved it.
        let title = manager.currentTitle(forWorkKey: locator.workKey, backend: locator.backend)
            ?? LegacyIdentityRegistry.shared.title(for: workLocator) ?? locator.workKey
        let synthetic = BooksData(id: id, book: title, archive: 0, muallif: 0,
            bithoqoh: "", info: locator.workKey, backendLocator: locator)
        return synthetic
    }
}

#if !MAKTABAH_EXTENSION
@MainActor
extension ReaderViewModel {
    var displayedCreditPage: (section: LibraryTextSection, mode: LibraryReaderTextMode)? {
        if hasCurrentBackendContent, let section = backendSection, let model = backendRenderModel,
           model.text.utf8.elementsEqual(contentText.utf8) {
            return (section, model.mode)
        }
        #if os(iOS)
        // A legacy SQLite page may use BookContent directly, without a render model.
        if case .loaded = state, backendRenderModel == nil, let book = currentBook, book.backendLocator == nil,
           BackendCoordinator.shared.activeBackendID == .otzaria,
           let unit = OtzariaMaayanotBridge.shared.cachedReadingUnit(bookId: book.id, contentId: currentContentId),
           unit.plainText.utf8.elementsEqual(contentText.utf8) {
            return (OtzariaInspectorDocumentMapper.section(from: unit,
                previousStartLineIndex: nil, nextStartLineIndex: nil), .source)
        }
        #endif
        return nil
    }

    func displayedTextVersion(for locator: TextLocator) -> LibraryDisplayedTextVersion? {
        guard let page = displayedCreditPage else { return nil }
        let model = backendRenderModel ?? LibraryReaderRenderModel(section: page.section, preferredMode: page.mode)
        return page.section.displayedTextVersion(for: locator, in: model)
    }

    func displayedTextVersion(for contentID: Int) -> LibraryDisplayedTextVersion? {
        if let locator = LegacyIdentityRegistry.shared.locator(for: contentID) {
            return displayedTextVersion(for: locator)
        }
        guard let section = displayedCreditPage?.section, section.locator.backend == .otzaria else { return nil }
        return displayedTextVersion(for: TextLocator(backend: .otzaria, workKey: section.locator.workKey,
                                                     position: .legacyLine(contentID)))
    }
}
#endif
