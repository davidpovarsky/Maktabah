#if DEBUG
import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

/// The main view keeps ownership of its original state and publication bindings.
@MainActor
struct iOSMainViewSmokeAutomation {
    private let navigationManager: iOSNavigationManager
    private let originalSelectedTab: Binding<iOSTab>
    private let originalSettingsPresentation: Binding<Bool>
    @Binding private var columnVisibility: NavigationSplitViewVisibility
    @Binding private var sefariaEmbeddedAcceptanceResult: String?

    init(
        navigationManager: iOSNavigationManager,
        originalSelectedTab: Binding<iOSTab>,
        originalSettingsPresentation: Binding<Bool>,
        columnVisibility: Binding<NavigationSplitViewVisibility>,
        sefariaEmbeddedAcceptanceResult: Binding<String?>
    ) {
        self.navigationManager = navigationManager
        self.originalSelectedTab = originalSelectedTab
        self.originalSettingsPresentation = originalSettingsPresentation
        self._columnVisibility = columnVisibility
        self._sefariaEmbeddedAcceptanceResult = sefariaEmbeddedAcceptanceResult
    }

    private enum SmokeInspectorMode {
        case none
        case inspector
        case commentatorTab
    }

    func performSmokeAutomationIfNeeded() async {
        let args = ProcessInfo.processInfo.arguments
        if args.contains("-runSefariaEmbeddedAcceptance") {
            await runSefariaEmbeddedComprehensiveAcceptance()
            return
        }
        guard let scenarioIndex = args.firstIndex(of: "-smokeScenario"),
              scenarioIndex + 1 < args.count else {
            return
        }
        let scenario = args[scenarioIndex + 1]
        if scenario == "embeddedAcceptance" {
            await runSefariaEmbeddedComprehensiveAcceptance()
            return
        }
        var smokeSucceeded = true
        var smokeFailureDetail: String?
        defer {
            writeSmokeAutomationResult(
                scenario: scenario,
                succeeded: smokeSucceeded,
                failureDetail: smokeFailureDetail
            )
        }

        if let backendArgIndex = args.firstIndex(of: "-smokeBackend"),
           backendArgIndex + 1 < args.count,
           let requestedBackend = BackendID(rawValue: args[backendArgIndex + 1]) {
            BackendCoordinator.shared.commit(requestedBackend)
        }

        if BackendCoordinator.shared.activeBackendID == .otzaria {
            _ = try? await OtzariaBootstrapAdapter.restoreForAppLaunch()
        }

        // Allow SwiftUI initial layout to finish
        try? await Task.sleep(for: .milliseconds(700))

        let backend = BackendCoordinator.shared.activeBackendID

        switch scenario {
        case "catalog":
            originalSelectedTab.wrappedValue = .viewer
            navigationManager.switchToMode(.viewer)
            columnVisibility = .all
            await navigationManager.libraryViewModel.refreshLibrary()
            smokeSucceeded = await validateLibrarySnapshotUsingUIKit(
                navigationManager.libraryViewModel.rootCategories
            ) && validateCanonicalBookIndex(navigationManager.libraryViewModel.rootCategories)

        case "librarySnapshotRegression":
            smokeSucceeded = await runSyntheticLibrarySnapshotRegression()

        case "backendSwitchRegression":
            let result = await runBackendSwitchSnapshotRegression()
            smokeSucceeded = result.succeeded
            smokeFailureDetail = result.failureDetail

        case "reader", "readerTOC", "readerDetail":
            originalSelectedTab.wrappedValue = .viewer
            columnVisibility = scenario == "readerDetail" ? .detailOnly : .all
            await openSmokeBook(for: backend, inspectorMode: .none)

        case "inspector", "studyCommentaries", "studyFloating", "studyFloatingFull", "studyLinks", "studyNotes", "studyCompactLarge", "compactStudyToTOC":
            originalSelectedTab.wrappedValue = .viewer
            columnVisibility = ["studyCommentaries", "studyLinks", "studyNotes"].contains(scenario) ? .detailOnly : .all
            await openSmokeBook(for: backend, inspectorMode: .inspector)

        case "commentator":
            originalSelectedTab.wrappedValue = .viewer
            columnVisibility = .all
            await openSmokeBook(for: backend, inspectorMode: .commentatorTab)

        case "search":
            originalSelectedTab.wrappedValue = .search
            navigationManager.switchToMode(.search)

        case "searchResults":
            let query = "בראשית"
            originalSelectedTab.wrappedValue = .search
            navigationManager.switchToMode(.search)
            columnVisibility = .all
            try? await Task.sleep(for: .milliseconds(500))
            smokeSucceeded = await prepareSmokeSearch(query: query) != nil

        case "searchPreview":
            let query = "בראשית"
            originalSelectedTab.wrappedValue = .search
            navigationManager.switchToMode(.search)
            columnVisibility = .all
            TextViewState.shared.setReaderTextMode(.both)
            try? await Task.sleep(for: .milliseconds(500))
            // Prepare the real result list only. Acceptance automation must tap
            // an actual row to expand its preview; no overlay is injected here.
            smokeSucceeded = await prepareSmokeSearch(query: query) != nil

        case "searchOpen":
            let query = "בראשית"
            originalSelectedTab.wrappedValue = .search
            navigationManager.switchToMode(.search)
            columnVisibility = .all
            try? await Task.sleep(for: .milliseconds(500))
            if let first = await prepareSmokeSearch(query: query) {
                navigationManager.unifiedSearchSession.openResult(first, using: navigationManager)
                originalSelectedTab.wrappedValue = .viewer
                navigationManager.switchToMode(.viewer)
            } else {
                smokeSucceeded = false
            }

        case "annotationsList":
            _ = await prepareSmokeAnnotation(for: backend)
            originalSelectedTab.wrappedValue = .annotations
            navigationManager.switchToMode(.annotations)
            columnVisibility = .all
            await navigationManager.annotationViewModel.loadAnnotations()

        case "annotationsSearch":
            _ = await prepareSmokeAnnotation(for: backend)
            originalSelectedTab.wrappedValue = .annotations
            navigationManager.switchToMode(.annotations)
            columnVisibility = .all
            await navigationManager.annotationViewModel.loadAnnotations()
            navigationManager.annotationViewModel.searchText = "בדיקת סימולטור"
            navigationManager.annotationViewModel.applyFilter()

        case "annotationsOpen":
            if let target = await prepareSmokeAnnotation(for: backend) {
                originalSelectedTab.wrappedValue = .viewer
                navigationManager.switchToMode(.viewer)
                columnVisibility = .all
                navigationManager.openBook(target.0, initialContentId: target.1, targetAnnotation: target.2, recordHistory: false)
            }

        case "settings":
            originalSelectedTab.wrappedValue = .viewer
            navigationManager.switchToMode(.viewer)
            originalSettingsPresentation.wrappedValue = true

        case "engineSwitch":
            let otherBackend: BackendID = (backend == .otzaria) ? .sefaria : .otzaria
            BackendCoordinator.shared.commit(otherBackend)
            originalSelectedTab.wrappedValue = .viewer
            navigationManager.switchToMode(.viewer)
            columnVisibility = .all

        default:
            break
        }
    }


    @MainActor
    private func runSefariaEmbeddedComprehensiveAcceptance() async {
        let report = await SefariaEmbeddedAcceptanceDiagnosticRunner.run(visibleSurfaceProvider: {
            try await MaayanotNativeRoutingComposition.shared.performOriginalSefariaSurfaceAcceptance(manager: navigationManager)
        }, nativeReaderProvider: { locator, epoch in
            try await MaayanotNativeRoutingComposition.shared.performOriginalSefariaSearchResultAcceptance(
                locator: locator, epoch: epoch, manager: navigationManager)
        }) {
            await self.runBackendSwitchSnapshotRegression()
        }

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(report), let jsonStr = String(data: data, encoding: .utf8) {
            self.sefariaEmbeddedAcceptanceResult = jsonStr
            #if canImport(UIKit)
            UIAccessibility.post(notification: .layoutChanged, argument: nil)
            #endif
            writeSmokeAutomationResult(
                scenario: "embeddedAcceptance",
                succeeded: report.status == "SUCCESS",
                failureDetail: report.errorMessage
            )
            if let docsURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
                let fileURL = docsURL.appendingPathComponent("sefaria-acceptance-result.json")
                try? data.write(to: fileURL)
            }
            NSLog("=== SefariaEmbedded Acceptance Result ===\n%@", jsonStr)
            print("=== SefariaEmbedded Acceptance Result ===")
            print(jsonStr)
            print("=========================================")
        }
    }

    private func writeSmokeAutomationResult(
        scenario: String,
        succeeded: Bool,
        failureDetail: String? = nil
    ) {
        guard let path = ProcessInfo.processInfo.environment["MAKTABAH_SMOKE_READY_FILE"],
              !path.isEmpty else { return }
        let detail = failureDetail.map { "\($0)\n" } ?? ""
        let value = succeeded ? "success\n\(scenario)\n" : "failure\n\(scenario)\n\(detail)"
        try? Data(value.utf8).write(to: URL(fileURLWithPath: path), options: .atomic)
    }

    @MainActor
    private func validateLibrarySnapshotUsingUIKit(
        _ categories: [CategoryData],
        showLoadMore: Bool = false
    ) -> Bool {
        let controller = iOSLibraryViewController()
        controller.showLoadMore = showLoadMore
        controller.loadViewIfNeeded()
        controller.applyCategories(categories)

        let snapshot = controller.dataSource.snapshot(for: 0)
        let expected = countLibraryItems(in: categories) + (showLoadMore ? 1 : 0)
        return controller.lastSnapshotError == nil
            && controller.lastAppliedItemCount == expected
            && snapshot.items.count == expected
            && Set(snapshot.items).count == expected
    }

    @MainActor
    private func runSyntheticLibrarySnapshotRegression() -> Bool {
        let sharedLocator = TextLocator(
            backend: .sefaria,
            workKey: "Shared Work",
            position: .canonicalRef("Shared Work")
        )
        let shared = BooksData(
            id: 42,
            book: "Shared Title",
            archive: 0,
            muallif: 0,
            backendLocator: sharedLocator
        )
        let colliding = BooksData(
            id: 42,
            book: "Shared Title",
            archive: 0,
            muallif: 0,
            backendLocator: TextLocator(
                backend: .sefaria,
                workKey: "Distinct Work",
                position: .canonicalRef("Distinct Work")
            )
        )
        let first = CategoryData(id: 7, name: "First Path", level: 1, order: 0)
        first.children = [shared, colliding]
        let second = CategoryData(id: 7, name: "Second Path", level: 1, order: 1)
        second.children = [shared]

        guard validateLibrarySnapshotUsingUIKit([first, second], showLoadMore: true),
              validateLibrarySnapshotUsingUIKit([first]) else { return false }

        let controller = iOSLibraryViewController()
        controller.loadViewIfNeeded()
        controller.applyCategories([first, second])
        guard let firstCategory = controller.dataSource.snapshot(for: 0).rootItems.first else { return false }
        controller.toggleCategory(firstCategory)
        guard controller.dataSource.snapshot(for: 0).isExpanded(firstCategory) else { return false }

        let invalid = CategoryData(id: 8, name: "Invalid", level: 1, order: 0)
        invalid.children = [NSObject()]
        controller.applyCategories([invalid])
        return controller.lastSnapshotError != nil
            && controller.collectionView.backgroundView?.accessibilityIdentifier == "library-catalog-recovery"
    }

    @MainActor
    private func runBackendSwitchSnapshotRegression() async -> (succeeded: Bool, failureDetail: String?) {
        let model = navigationManager.libraryViewModel
        let backendsToTest: [BackendID] = OtzariaMaayanotBridge.shared.isEnabled
            ? [.otzaria, .sefaria, .sefariaEmbedded, .sefaria]
            : [.sefaria, .sefariaEmbedded, .sefaria, .sefariaEmbedded]
        for backend in backendsToTest {
            BackendCoordinator.shared.commit(backend)
            let taskToAwait = model.reloadTask.withLock { $0 }
            if let taskToAwait {
                await taskToAwait.value
            }
            if model.loadedBackendID != backend
                || model.loadedBackendGeneration != BackendCoordinator.shared.generation {
                await model.refreshLibrary()
            }

            let contextIsValid = model.loadedBackendID == backend
                && model.loadedBackendGeneration == BackendCoordinator.shared.generation
            guard contextIsValid else {
                return (false, "backend=\(backend.rawValue) context=\(String(describing: model.loadedBackendID))/\(String(describing: model.loadedBackendGeneration)) expectedGeneration=\(BackendCoordinator.shared.generation)")
            }
            guard validateLibrarySnapshotUsingUIKit(model.rootCategories) else {
                return (false, "backend=\(backend.rawValue) UIKitSnapshot roots=\(model.rootCategories.count)")
            }
            guard validateCanonicalBookIndex(model.rootCategories) else {
                return (false, "backend=\(backend.rawValue) canonicalIndex roots=\(model.rootCategories.count) indexedBooks=\(LibraryCatalogStore.shared.booksById.count)")
            }
        }
        return (true, nil)
    }

    private func countLibraryItems(in categories: [CategoryData]) -> Int {
        categories.reduce(into: 0) { count, category in
            count += 1
            for child in category.children {
                if let subcategory = child as? CategoryData {
                    count += countLibraryItems(in: [subcategory])
                } else if child is BooksData {
                    count += 1
                }
            }
        }
    }

    private func validateCanonicalBookIndex(_ categories: [CategoryData]) -> Bool {
        var occurrences: [BooksData] = []
        func collect(_ categories: [CategoryData]) {
            for category in categories {
                for child in category.children {
                    if let subcategory = child as? CategoryData {
                        collect([subcategory])
                    } else if let book = child as? BooksData {
                        occurrences.append(book)
                    }
                }
            }
        }
        collect(categories)

        let located = occurrences.compactMap(\.backendLocator)
        guard !located.isEmpty else {
            return Set(occurrences.map(\.id)).count == LibraryCatalogStore.shared.booksById.count
        }
        let uniqueLocators = Set(located.map { "\($0.backend.rawValue)|\($0.workKey)" })
        let indexedLocators = Set(LibraryCatalogStore.shared.booksById.values.compactMap { book in
            book.backendLocator.map { "\($0.backend.rawValue)|\($0.workKey)" }
        })
        return uniqueLocators == indexedLocators
            && Set(LibraryCatalogStore.shared.booksById.keys).count == LibraryCatalogStore.shared.booksById.count
    }

    private func prepareSmokeSearch(query: String) async -> SearchResultItem? {
        let session = navigationManager.unifiedSearchSession
        session.searchViewModel = navigationManager.searchViewModel
        session.handleBackendChanged()
        session.scope = .advanced
        session.query = query
        session.runSearch()

        for _ in 0..<80 {
            if let first = session.results.first {
                return first
            }
            if session.hasSubmitted, !session.isSearching, session.errorMessage != nil {
                return nil
            }
            try? await Task.sleep(for: .milliseconds(250))
        }
        return session.results.first
    }

    private func openSmokeBook(for backend: BackendID, inspectorMode: SmokeInspectorMode) async {
        switch backend {
        case .sefaria, .sefariaEmbedded:
            let genesisLocator = TextLocator(
                backend: backend,
                workKey: "Genesis",
                position: .canonicalRef("Genesis 1:1")
            )
            let canonicalID = CrossBackendBookIdentityIndex.shared.canonicalID(for: genesisLocator) ?? 1
            guard let targetID = try? LegacyIdentityRegistry.shared.id(for: genesisLocator) else { return }
            let book = BooksData(
                id: canonicalID,
                book: "Genesis",
                archive: 0,
                muallif: 0,
                backendLocator: genesisLocator
            )
            navigationManager.openBook(book, initialContentId: targetID, recordHistory: false)

            var loadedTab: iOSNavigationManager.ReaderTab?
            for _ in 0..<60 {
                if let tab = navigationManager.openTabs.first(where: { $0.id == navigationManager.activeTabId }),
                   tab.viewModel.backendRenderModel != nil || !tab.viewModel.contentText.isEmpty {
                    loadedTab = tab
                    break
                }
                try? await Task.sleep(for: .milliseconds(100))
            }

            guard let activeTab = loadedTab else { return }

            if inspectorMode != .none {
                try? await Task.sleep(for: .milliseconds(500))
                activeTab.viewModel.selectedSegmentLocator = genesisLocator
                activeTab.viewModel.readerInspectorVisible = true

                if inspectorMode == .commentatorTab {
                    try? await Task.sleep(for: .milliseconds(1000))
                    if let sources = try? await BackendCoordinator.shared.links(for: genesisLocator),
                       let firstSource = sources.first {
                        navigationManager.openTorahInspectorLocationInNewTab(firstSource.locator)
                    }
                }
            }

        case .otzaria:
            _ = try? await OtzariaBootstrapAdapter.restoreForAppLaunch()
            let linked = try? OtzariaMaayanotBridge.shared.withDatabase { database in
                try database.fetch(query: """
                    SELECT l.sourceBookId, sourceLine.lineIndex
                    FROM link l
                    JOIN line sourceLine ON sourceLine.id = l.sourceLineId
                    ORDER BY l.id
                    LIMIT 1
                """) { row in
                    (row.int(at: 0), row.int(at: 1))
                }.first
            }

            let bookId = linked?.0 ?? 1
            let lineIndex = linked?.1 ?? 1
            let bookTitle: String = (try? OtzariaMaayanotBridge.shared.withDatabase { database -> String in
                let rows = try database.fetch(query: "SELECT title FROM book WHERE id = \(bookId) LIMIT 1") { row in
                    row.string(at: 0) ?? "ספר"
                }
                return rows.first ?? "ספר"
            }) ?? "ספר"

            let locator = TextLocator(
                backend: .otzaria,
                workKey: "book:\(bookId)",
                position: .legacyLine(lineIndex)
            )

            let book = BooksData(
                id: bookId,
                book: bookTitle,
                archive: 0,
                muallif: 0,
                backendLocator: locator
            )

            navigationManager.openBook(book, initialContentId: lineIndex, recordHistory: false)

            var loadedTab: iOSNavigationManager.ReaderTab?
            for _ in 0..<60 {
                if let tab = navigationManager.openTabs.first(where: { $0.id == navigationManager.activeTabId }),
                   tab.viewModel.backendRenderModel != nil || !tab.viewModel.contentText.isEmpty {
                    loadedTab = tab
                    break
                }
                try? await Task.sleep(for: .milliseconds(100))
            }

            guard let activeTab = loadedTab else { return }

            if inspectorMode != .none {
                try? await Task.sleep(for: .milliseconds(500))
                activeTab.viewModel.selectedSegmentLocator = locator
                if let anchor = await OtzariaMaayanotBridge.shared.lineAnchorAsync(
                    bookId: bookId,
                    contentId: lineIndex,
                    characterIndex: 0
                ) {
                    activeTab.viewModel.otzariaSelectedLineAnchor = anchor
                }
                activeTab.viewModel.readerInspectorVisible = true

                if inspectorMode == .commentatorTab {
                    try? await Task.sleep(for: .milliseconds(1000))
                    if let sources = try? await BackendCoordinator.shared.links(for: locator),
                       let firstSource = sources.first {
                        navigationManager.openTorahInspectorLocationInNewTab(firstSource.locator)
                    }
                }
            }
        }
    }

    @discardableResult
    private func prepareSmokeAnnotation(for backend: BackendID) async -> (BooksData, Int, Annotation)? {
        if backend == .otzaria {
            _ = try? await OtzariaBootstrapAdapter.restoreForAppLaunch()
        }
        let locator: TextLocator
        let bkId: Int
        let contentId: Int
        let bookTitle: String

        if backend == .otzaria {
            bkId = 103
            contentId = 2034
            locator = TextLocator(backend: .otzaria, workKey: "book:103", position: .legacyLine(2034))
            bookTitle = "ברכות"
        } else {
            bkId = 1
            contentId = -53
            locator = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:1"))
            bookTitle = "Genesis"
        }

        let coordinator = AnnotationCoordinator()
        let manager = AnnotationManager.shared
        let noteText = "בדיקת סימולטור: הערה ב\(bookTitle)"
        let targetText = backend == .otzaria ? "השותה מים לצמאו" : "בראשית ברא אלהים"

        do {
            var highlight = try coordinator.saveHighlight(
                text: targetText,
                range: NSRange(location: 0, length: min(targetText.utf16.count, 10)),
                color: .systemYellow,
                bkId: bkId,
                contentId: contentId,
                page: 1,
                part: 1,
                diacriticsText: nil,
                showHarakat: true,
                mode: .highlight,
                backendLocator: locator
            )
            highlight.note = noteText
            highlight.tags = ["בדיקות סימולטור"]
            try manager.updateAnnotation(highlight)
            let book = BooksData(id: bkId, book: bookTitle, archive: 0, muallif: 0, backendLocator: locator)
            return (book, contentId, highlight)
        } catch {
            return nil
        }
    }
}
#endif
