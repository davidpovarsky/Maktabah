import Foundation
#if canImport(Glibc)
import Glibc
#else
import Darwin
#endif

@main @MainActor struct BackendTransitionSelectionControls {
    struct Check: Codable {
        let name: String
        let passed: Bool
        let actual: String
        let expected: String
    }
    struct Result: Codable {
        let scenario: String
        let checks: [Check]
        let setupError: String?
    }
    static var checks: [Check] = []
    static let scenario = CommandLine.arguments[2]
    static func check<T: Equatable>(_ name: String, _ actual: T, _ expected: T) {
        checks.append(.init(name: name, passed: actual == expected,
                            actual: String(describing: actual), expected: String(describing: expected)))
    }
    static func bytes(_ session: iOSReaderSession) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(session)
    }
    static func file(_ backend: BackendID) -> URL {
        FixtureEnvironment.backendSnapshots.appendingPathComponent(backend.rawValue + ".session.json")
    }
    static func id(_ n: Int) -> UUID {
        UUID(uuidString: String(format: "00000000-0000-4000-8000-%012d", n))!
    }
    static func session(_ backend: BackendID, base: Int, mode: Int,
                        active: UUID? = nil, empty: Bool = false) -> iOSReaderSession {
        let tabs: [iOSReaderTabSession] = empty ? [] : (0..<2).map { offset in
            let n = base + offset
            let locator = TextLocator(backend: backend, workKey: "fixture-\(n)", position: .canonicalRef("Fixture \(n) 1:1"))
            return iOSReaderTabSession(
                id: id(n), bookId: n, bookTitle: "Fixture \(n)", backendLocator: locator,
                contentId: n * 10, locator: locator, page: 1, part: 1,
                scrollPosition: CGPoint(x: 0, y: CGFloat(n * 3)), selectedRange: NSRange(location: n, length: 3),
                expandedNodeIDs: [n], sidebarScrollPosition: CGPoint(x: 0, y: CGFloat(n)),
                isSidebarCollapsed: false, searchText: "fixture-query-\(n)", searchModeRaw: 0,
                nearDistance: 5, highlightTerms: ["fixture-\(n)"],
                studyLayout: .init(mode: .parallel, activeSourceLocator: locator),
                selectedTextVersion: .init(title: "Fixture edition", language: "he")
            )
        }
        return iOSReaderSession(savedAt: Date(timeIntervalSince1970: 100),
            activeTabId: active ?? tabs.last?.id, selectedTabModeRaw: mode, tabs: tabs, backend: backend.rawValue)
    }
    static func register(_ session: iOSReaderSession, backend: BackendID) {
        DefaultTargetBackendBookResolver.shared.books[backend] = Dictionary(uniqueKeysWithValues:
            session.tabs.map { item in
                (item.bookId, BooksData(id: item.bookId, title: item.bookTitle ?? "", backendLocator: item.backendLocator))
            })
    }
    // Explicit initial UI input, not a second restore algorithm. All transitions below use
    // the actual original coordinator -> prepare -> adapter -> publish -> session-output path.
    static func seedUI(_ manager: iOSNavigationManager, _ session: iOSReaderSession, backend: BackendID) {
        manager.currentMode = AppMode(rawValue: session.selectedTabModeRaw) ?? .viewer
        manager.openTabs = session.tabs.map { item in
            let book = DefaultTargetBackendBookResolver.shared.books[backend]![item.bookId]!
            let vm = ReaderViewModel(book: book)
            vm.currentID = item.contentId
            vm.currentLocator = item.locator
            vm.currentPage = item.page
            vm.currentPart = item.part
            vm.readerState.scrollPosition = item.scrollPosition
            vm.readerState.selectedRange = item.selectedRange
            vm.readerState.expandedNodeIDs = item.expandedNodeIDs ?? []
            vm.readerState.sidebarScrollPosition = item.sidebarScrollPosition
            vm.readerState.isSidebarCollapsed = item.isSidebarCollapsed ?? false
            vm.readerState.studyLayout = item.studyLayout
            vm.searchText = item.searchText ?? ""
            vm.searchMode = item.searchModeRaw.flatMap(SearchMode.init(rawValue:))
            vm.nearDistance = item.nearDistance ?? 5
            vm.highlightTerms = item.highlightTerms ?? []
            vm.selectedTextVersion = item.selectedTextVersion
            vm.selectedTOCStructure = item.selectedTOCStructure
            return .init(id: item.id, book: book, initialContentId: item.contentId, viewModel: vm)
        }
        manager.activeTabId = session.activeTabId
        manager.selectedBook = manager.activeTab?.book
        manager.selectedContentId = manager.activeTab?.initialContentId
    }
    static func assertSelected(_ label: String, _ manager: iOSNavigationManager,
                               expected: iOSReaderSession, active: UUID?, mode: AppMode) {
        check(label + ".tab-order", manager.openTabs.map(\.id), expected.tabs.map(\.id))
        check(label + ".active-tab", manager.activeTabId, active)
        check(label + ".selected-book", manager.selectedBook?.id, expected.tabs.first(where: { $0.id == active })?.bookId)
        check(label + ".mode", manager.currentMode.rawValue, mode.rawValue)
        check(label + ".session-output-active", iOSReaderSessionManager.shared.published.last?.activeTabId, active)
        check(label + ".session-output-mode", iOSReaderSessionManager.shared.published.last?.selectedTabModeRaw, mode.rawValue)
        check(label + ".session-output-backend", iOSReaderSessionManager.shared.published.last?.backend, expected.backend)
        check(label + ".switch-finished", manager.observedSwitching, false)
        check(label + ".staging-cleared", manager.observedStaged == nil, true)
        for (index, tab) in manager.openTabs.enumerated() {
            let input = expected.tabs[index]
            check(label + ".tab\(index).scroll", tab.viewModel.readerState.scrollPosition, input.scrollPosition)
            check(label + ".tab\(index).selection", tab.viewModel.readerState.selectedRange, input.selectedRange)
            check(label + ".tab\(index).search", tab.viewModel.searchText, input.searchText ?? "")
            check(label + ".tab\(index).version", tab.viewModel.selectedTextVersion, input.selectedTextVersion)
            check(label + ".tab\(index).layout", tab.viewModel.readerState.studyLayout, input.studyLayout)
            check(label + ".tab\(index).original-load-request", tab.viewModel.loadCalls, 1)
            check(label + ".tab\(index).original-toc-request", tab.viewModel.tocCalls, 1)
        }
    }
    static func run() async throws {
        let fm = FileManager.default
        try fm.createDirectory(at: FixtureEnvironment.root, withIntermediateDirectories: true)
        let outgoing: BackendID = scenario == "roundtrip-reverse" ? .sefaria : .otzaria
        let target: BackendID = scenario == "roundtrip-reverse" ? .otzaria :
            (scenario == "roundtrip-embedded" ? .sefariaEmbedded : .sefaria)
        FixtureEnvironment.defaults.set(outgoing.rawValue, forKey: BackendCoordinator.selectionDefaultsKey)
        let original = session(outgoing, base: 101, mode: AppMode.narrator.rawValue)
        var incoming = session(target, base: 201, mode: AppMode.search.rawValue)
        if scenario == "missing-active" { incoming.activeTabId = nil }
        if scenario == "stale-active" { incoming.activeTabId = id(999) }
        if scenario == "empty-target" { incoming = session(target, base: 201, mode: AppMode.search.rawValue, empty: true) }
        if scenario == "invalid-mode" { incoming.selectedTabModeRaw = 999 }
        register(original, backend: outgoing)
        register(incoming, backend: target)
        let adapter = BackendNavigationAdapter.shared
        let outgoingBytes = try bytes(original)
        let incomingBytes = try bytes(incoming)
        try adapter.saveBackendSessionSnapshot(backend: outgoing, sessionData: outgoingBytes)
        if scenario != "clean-target" {
            try adapter.saveBackendSessionSnapshot(backend: target, sessionData: incomingBytes)
        }
        let coordinator = BackendCoordinator.shared
        let manager = iOSNavigationManager()
        seedUI(manager, original, backend: outgoing)
        let oldViewModels = manager.openTabs.map(\.viewModel)
        let oldTabs = manager.observedTabs
        let oldGeneration = coordinator.generation
        let oldSelection = FixtureEnvironment.defaults.string(forKey: BackendCoordinator.selectionDefaultsKey)

        if scenario == "default-adapter-contract" {
            let prepared = try adapter.prepareTransition(
                outgoingBackend: outgoing, outgoingSession: { outgoingBytes }, incomingBackend: target,
                incomingValidator: { data in
                    let value = try JSONDecoder().decode(iOSReaderSession.self, from: data)
                    return value.tabs.map { .init(id: $0.id, bookId: $0.bookId, bookTitle: $0.bookTitle ?? "",
                                                 backendLocator: $0.backendLocator?.workKey) }
                }, token: 42)
            check("compatibility.first-tab-fallback", prepared.targetActiveTabId, incoming.tabs.first?.id)
            check("compatibility.absent-mode", prepared.targetModeRaw, nil)
            check("compatibility.token", prepared.transitionToken, UInt64(42))
            check("compatibility.original-incoming-bytes", prepared.incomingSnapshotData, incomingBytes)
            check("compatibility.no-ui-publication", iOSReaderSessionManager.shared.published.count, 0)
            return
        }
        let failureCase = ["late-resolve", "participant-failure", "third-participant-failure", "cancelled", "flush-rollback"].contains(scenario)
        if failureCase {
            if scenario == "late-resolve" { DefaultTargetBackendBookResolver.shared.failBookID = incoming.tabs.last?.bookId }
            var participants: [FixtureParticipant] = []
            if scenario == "third-participant-failure" { participants.append(FixtureParticipant(.succeed)) }
            if scenario == "participant-failure" || scenario == "third-participant-failure" { participants.append(FixtureParticipant(.fail)) }
            if scenario == "cancelled" { participants.append(FixtureParticipant(.cancel)) }
            participants.forEach(coordinator.addSwitchParticipant)
            var caught = false
            var caughtCancellation = false
            var sawFlushedOutgoing = false
            do {
                try await coordinator.commitCheckedAsync(target, beforeCommit: {
                    if scenario == "flush-rollback" {
                        let actual = try Data(contentsOf: file(outgoing))
                        sawFlushedOutgoing = actual != outgoingBytes
                        throw FixtureFailure.requested
                    }
                })
            } catch {
                caught = true
                caughtCancellation = error is CancellationError
            }
            check("failure.was-propagated", caught, true)
            if scenario == "cancelled" { check("cancel.original-error", caughtCancellation, true) }
            if scenario == "flush-rollback" { check("rollback.after-real-flush", sawFlushedOutgoing, true) }
            if scenario == "late-resolve" {
                check("late.second-book-was-requested", DefaultTargetBackendBookResolver.shared.requestedIDs, incoming.tabs.map(\.bookId))
            }
            check("failure.active-backend", coordinator.activeBackendID, outgoing)
            check("failure.generation", coordinator.generation, oldGeneration)
            check("failure.defaults", FixtureEnvironment.defaults.string(forKey: BackendCoordinator.selectionDefaultsKey), oldSelection)
            check("failure.active-tab", manager.activeTabId, original.activeTabId)
            check("failure.selected-book", manager.selectedBook?.id, original.tabs.last?.bookId)
            check("failure.mode", manager.currentMode.rawValue, original.selectedTabModeRaw)
            check("failure.complete-tab-state", manager.observedTabs, oldTabs)
            check("failure.same-view-models", manager.openTabs.map { ObjectIdentifier($0.viewModel) }, oldViewModels.map(ObjectIdentifier.init))
            check("failure.no-session-output", iOSReaderSessionManager.shared.published.count, 0)
            check("failure.no-search-retirement", manager.unifiedSearchSession.backendChangeCalls, 0)
            check("failure.no-reader-retirement", oldViewModels.map(\.closeCalls), [0, 0])
            check("failure.no-highlight-retirement", oldViewModels.map(\.clearHighlightCalls), [0, 0])
            check("failure.no-pending-retirement", manager.clearedPendingCalls, 0)
            check("failure.outgoing-file-exact", try Data(contentsOf: file(outgoing)), outgoingBytes)
            check("failure.incoming-file-exact", try Data(contentsOf: file(target)), incomingBytes)
            check("failure.outgoing-cache-exact", adapter.retrieveBackendSessionSnapshot(backend: outgoing), outgoingBytes)
            check("failure.incoming-cache-exact", adapter.retrieveBackendSessionSnapshot(backend: target), incomingBytes)
            check("failure.staging-cleared", manager.observedStaged == nil, true)
            check("failure.switch-finished", manager.observedSwitching, false)
            check("failure.error-presented", manager.alertMessage != nil, true)
            for (index, participant) in participants.enumerated() {
                check("failure.participant\(index).abort", participant.abortCalls, 1)
                check("failure.participant\(index).no-publish", participant.publishCalls, 0)
            }
            return
        }

        try await coordinator.commitCheckedAsync(target)
        check("switch.active-backend", coordinator.activeBackendID, target)
        check("switch.defaults", FixtureEnvironment.defaults.string(forKey: BackendCoordinator.selectionDefaultsKey), target.rawValue)
        check("switch.generation-once", coordinator.generation, oldGeneration + 1)
        if scenario == "clean-target" {
            check("clean.no-tabs", manager.openTabs.count, 0)
            check("clean.no-selection", manager.activeTabId, nil)
            check("clean.preserved-mode-without-snapshot", manager.currentMode.rawValue, original.selectedTabModeRaw)
            check("clean.output-empty", iOSReaderSessionManager.shared.published.last?.tabs.count, 0)
            return
        }
        let expectedActive = (scenario == "missing-active" || scenario == "stale-active") ? incoming.tabs.first?.id : incoming.activeTabId
        let expectedMode = AppMode(rawValue: incoming.selectedTabModeRaw) ?? .viewer
        assertSelected("target", manager, expected: incoming, active: expectedActive, mode: expectedMode)
        if scenario.hasPrefix("roundtrip-") {
            try await coordinator.commitCheckedAsync(outgoing)
            check("roundtrip.active-backend", coordinator.activeBackendID, outgoing)
            check("roundtrip.generation-twice", coordinator.generation, oldGeneration + 2)
            assertSelected("outgoing-return", manager, expected: original, active: original.activeTabId, mode: .narrator)
            let savedTarget = try JSONDecoder().decode(iOSReaderSession.self, from: Data(contentsOf: file(target)))
            check("roundtrip.target-file-active", savedTarget.activeTabId, incoming.activeTabId)
            check("roundtrip.target-file-mode", savedTarget.selectedTabModeRaw, incoming.selectedTabModeRaw)
            check("roundtrip.target-file-order", savedTarget.tabs.map(\.id), incoming.tabs.map(\.id))
            check("roundtrip.two-publications", iOSReaderSessionManager.shared.published.count, 2)
        }
    }
    static func main() async {
        var setupError: String?
        do { try await run() } catch { setupError = String(describing: error) }
        let result = Result(scenario: scenario, checks: checks, setupError: setupError)
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(result).write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
        } catch { print("EVIDENCE_WRITE_ERROR \(error)"); exit(2) }
        FixtureEnvironment.clearDefaults()
        let passed = checks.filter(\.passed).count
        print("CASE \(scenario) PASS \(passed) FAIL \(checks.count - passed) SETUP \(setupError ?? "none")")
        exit(setupError == nil && passed == checks.count ? 0 : 1)
    }
}
