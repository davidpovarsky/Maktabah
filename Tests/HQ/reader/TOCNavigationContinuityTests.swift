import Foundation
import SQLite3

@main @MainActor struct TOCNavigationContinuityControls {
    struct Check: Codable {
        let group: String
        let name: String
        let passed: Bool
        let expectedBaselineFailure: Bool
    }
    struct Evidence: Codable {
        let checks: [Check]
        let setupErrors: [String]
        let structureRequests: [String]
        let navigationRequests: [String]
        let sectionRequests: [TextLocator]
        let pendingStructures: Int
        let pendingNavigation: Int
        let sqliteVersion: String
        let registry: RegistryFixtureState?
        let qualification: String
    }
    enum SetupError: Error { case failed(String) }
    static var checks: [Check] = []
    static var setupErrors: [String] = []
    static var registry: RegistryFixtureState?
    static var backend: BackendCoordinator { .shared }
    static func check(_ group: String, _ name: String, _ value: Bool, red: Bool = false) {
        checks.append(.init(group: group, name: name, passed: value, expectedBaselineFailure: red))
    }
    static func settle() async {
        for _ in 0..<25 { await Task.yield() }
        try? await Task.sleep(for: .milliseconds(10))
    }
    static func wait(_ label: String, _ predicate: () -> Bool) async throws {
        for _ in 0..<1000 {
            if predicate() { await settle(); return }
            try await Task.sleep(for: .milliseconds(2))
        }
        throw SetupError.failed(label)
    }
    static func work(_ id: BackendID, other: Bool = false) -> String {
        id == .otzaria ? (other ? "book:702" : "book:701") : (other ? "Exodus" : "Genesis")
    }
    static func locator(_ id: BackendID, _ n: Int, other: Bool = false) -> TextLocator {
        let key = work(id, other: other)
        return .init(backend: id, workKey: key,
            position: id == .otzaria ? .legacyLine(n * 10) : .canonicalRef(n == 0 ? key : key + " " + String(n)))
    }
    static func book(_ id: BackendID, root: Bool = false, other: Bool = false) -> BooksData {
        .init(id: other ? 702 : 701, book: other ? "ספר אחר" : "ספר מקור", archive: 0, muallif: 0,
            backendLocator: locator(id, root ? 0 : 1, other: other))
    }
    static func items(_ id: BackendID, alternate: Bool = false, other: Bool = false) -> [LibraryNavigationItem] {
        (alternate ? [3, 1] : [1, 2, 3]).enumerated().map { index, n in
            .init(locator: locator(id, n, other: other), title: "פרק \(n)", index: index)
        }
    }
    static func configure(_ id: BackendID, other: Bool = false, onlyPrimary: Bool = false) {
        let primary = items(id, other: other)
        let alternate = items(id, alternate: true, other: other)
        func nodes(_ values: [LibraryNavigationItem]) -> [LibraryTOCNode] {
            values.map { .init(locator: $0.locator, title: $0.title, children: []) }
        }
        var structures = [LibraryNavigationStructure(id: "primary", title: "פרקים", nodes: nodes(primary))]
        if !onlyPrimary {
            structures += [.init(id: "alternate", title: "סדר חלופי", nodes: nodes(alternate)),
                           .init(id: "empty", title: "מבנה ריק", nodes: [])]
        }
        backend.configuration[BackendCoordinator.key(locator(id, 1, other: other))] =
            .init(structures: structures, navigation: primary, fallback: nodes(primary))
    }
    static func fresh(_ id: BackendID, root: Bool = false, other: Bool = false) -> ReaderViewModel {
        backend.activeBackendID = id
        backend.generation &+= 1
        configure(id, other: other)
        return ReaderViewModel(book: book(id, root: root, other: other))
    }
    static func loaded(_ reader: ReaderViewModel) async throws {
        try await wait("Original reader and TOC must finish") {
            reader.backendLoadTask == nil && reader.state == .loaded && !reader.tocViewModel.isLoading
        }
    }
    static func roots(_ model: BookTOCViewModel) -> [ObjectIdentifier] {
        model.tocNodes.map(ObjectIdentifier.init)
    }

    static func ordinary(_ id: BackendID) async throws {
        let g = id.rawValue + ".ordinary"
        let reader = fresh(id)
        reader.loadInitialContent()
        try await loaded(reader)
        let model = reader.tocViewModel
        let key = BackendCoordinator.key(locator(id, 1))
        check(g, "initial original structure", model.selectedStructureID == "primary")
        check(g, "initial actual navigation array", reader.navigationItems == items(id))
        check(g, "initial original content destination", reader.currentDestination?.sectionLocator == locator(id, 1))
        let body = reader.contentText
        model.selectStructure(id: "alternate")
        check(g, "picker selects original alternate", model.selectedStructureID == "alternate")
        check(g, "alternate reaches original slider items", reader.navigationItems == items(id, alternate: true), red: true)
        check(g, "structure selection does not navigate content", reader.contentText == body && reader.currentDestination?.sectionLocator == locator(id, 1))
        let savedRoots = roots(model)
        let calls = backend.structuresCount(key)
        for (name, target) in [("next", 2), ("previous", 1), ("slider", 3)] {
            if name == "next" { reader.goToNextPage() }
            else if name == "previous" { reader.goToPrevPage() }
            else { reader.navigateToNavigationItem(at: 0) }
            check(g + "." + name, "synchronous selected structure retained", model.selectedStructureID == "alternate", red: true)
            check(g + "." + name, "synchronous original nodes retained", roots(model) == savedRoots, red: true)
            try await loaded(reader)
            check(g + "." + name, "selected structure remains after content", model.selectedStructureID == "alternate", red: true)
            check(g + "." + name, "original node identity remains after content", roots(model) == savedRoots, red: true)
            check(g + "." + name, "original slider remains alternate", reader.navigationItems == items(id, alternate: true), red: true)
            check(g + "." + name, "no replacement TOC request", backend.structuresCount(key) == calls, red: true)
            check(g + "." + name, "original navigation destination", reader.currentDestination?.sectionLocator == locator(id, target), red: name == "slider")
        }
        model.selectStructure(id: "alternate")
        let tocTarget = model.tocNodes[0]
        reader.didSelectTOCNode(tocTarget)
        try await loaded(reader)
        check(g + ".toc", "original node action reaches its locator", reader.currentDestination?.sectionLocator == locator(id, 3))
        check(g + ".toc", "TOC action preserves the chosen structure", model.selectedStructureID == "alternate", red: true)
        check(g + ".toc", "TOC action preserves alternate navigation", reader.navigationItems == items(id, alternate: true), red: true)

        let beforeReload = roots(model)
        let reloadCalls = backend.structuresCount(key)
        let contentBeforeReload = reader.currentDestination
        configure(id, onlyPrimary: true)
        reader.loadTOC(book: reader.currentBook!)
        check(g + ".reload", "explicit reload clears original nodes synchronously", model.tocNodes.isEmpty && model.isLoading)
        try await wait("Explicit TOC reload finishes") { !model.isLoading }
        check(g + ".reload", "explicit reload makes one new request", backend.structuresCount(key) == reloadCalls + 1)
        check(g + ".reload", "removed alternate resolves to first original structure", model.selectedStructureID == "primary" && model.navigationStructures.count == 1)
        check(g + ".reload", "explicit reload replaces node identities", roots(model) != beforeReload)
        check(g + ".reload", "reload never changes content destination", reader.currentDestination == contentBeforeReload)
        check(g + ".reload", "reload publishes current original navigation", reader.navigationItems == items(id))
    }

    static func empty(_ id: BackendID) async throws {
        let g = id.rawValue + ".empty"
        let reader = fresh(id)
        reader.loadInitialContent()
        try await loaded(reader)
        reader.tocViewModel.selectStructure(id: "empty")
        check(g, "explicit empty structure clears slider", reader.navigationItems.isEmpty, red: true)
        let key = BackendCoordinator.key(locator(id, 1))
        let requests = backend.navigationCount(key)
        reader.goToNextPage()
        try await loaded(reader)
        check(g, "empty structure retained during section navigation", reader.tocViewModel.selectedStructureID == "empty", red: true)
        check(g, "empty original navigation remains empty", reader.navigationItems.isEmpty, red: true)
        check(g, "empty structure does not trigger default repopulation", backend.navigationCount(key) == requests)
        check(g, "empty structure still permits original explicit next page", reader.currentDestination?.sectionLocator == locator(id, 2))
    }

    static func inFlight(_ id: BackendID) async throws {
        let g = id.rawValue + ".inflight"
        let reader = fresh(id)
        let key = BackendCoordinator.key(locator(id, 1))
        backend.holdStructures.insert(key)
        reader.loadInitialContent()
        try await wait("First original TOC request held") { backend.heldStructures.values.contains { $0.key == key } }
        let count = backend.structuresCount(key)
        reader.loadBackendContent(locator(id, 2))
        await settle()
        check(g, "same owner keeps the in-flight original TOC", backend.structuresCount(key) == count, red: true)
        check(g, "only one held TOC remains", backend.heldStructures.values.filter { $0.key == key }.count == 1, red: true)
        backend.holdStructures.remove(key); backend.releaseStructures(key)
        try await loaded(reader)
        check(g, "latest content destination remains authoritative", reader.currentDestination?.sectionLocator == locator(id, 2))
        check(g, "held TOC finishes loaded", reader.tocViewModel.loadingStatus == .loaded && !reader.tocViewModel.isLoading)
    }

    static func lateDefault(_ id: BackendID, empty: Bool, initial: Bool) async throws {
        let g = id.rawValue + (initial ? ".initial-default" : (empty ? ".late-empty" : ".late-alternate"))
        let reader = fresh(id, root: initial)
        let key = BackendCoordinator.key(locator(id, 1))
        backend.holdNavigation.insert(key)
        if !initial { backend.holdStructures.insert(key) }
        reader.loadInitialContent()
        try await wait("Original default navigation is held") { backend.heldNavigation.values.contains { $0.key == key } }
        if !initial {
            backend.holdStructures.remove(key); backend.releaseStructures(key)
        }
        try await wait("Original TOC is loaded before structure change") { reader.tocViewModel.loadingStatus == .loaded }
        reader.tocViewModel.selectStructure(id: empty ? "empty" : "alternate")
        let selected = reader.tocViewModel.selectedStructureID
        let destination = reader.currentDestination
        backend.holdNavigation.remove(key); backend.releaseNavigation(key)
        try await loaded(reader)
        check(g, "late original default cannot replace chosen items", reader.navigationItems == (empty ? [] : items(id, alternate: true)), red: true)
        check(g, "late original default cannot reset the chosen tree", reader.tocViewModel.selectedStructureID == selected, red: initial)
        check(g, "original bounded content resolution preserved",
              initial ? reader.currentDestination?.sectionLocator == locator(id, 1) : reader.currentDestination == destination)
    }

    static func sourceChanges(_ id: BackendID) async throws {
        let g = id.rawValue + ".source"
        let reader = fresh(id)
        reader.loadInitialContent(); try await loaded(reader)
        reader.tocViewModel.selectStructure(id: "alternate")
        let originalBook = reader.currentBook!
        let originalRoots = roots(reader.tocViewModel)
        let key = BackendCoordinator.key(locator(id, 1))
        let count = backend.structuresCount(key)
        reader.currentBook = book(id)
        check(g, "replacement owner is a distinct actual book", reader.currentBook !== originalBook && reader.currentBook?.id == originalBook.id)
        reader.loadBackendContent(locator(id, 2)); try await loaded(reader)
        check(g, "equal-value new book reloads the original TOC", backend.structuresCount(key) == count + 1 && roots(reader.tocViewModel) != originalRoots)
        check(g, "new book uses its first structure", reader.tocViewModel.selectedStructureID == "primary")

        reader.tocViewModel.selectStructure(id: "alternate")
        let generationRoots = roots(reader.tocViewModel)
        let generationCount = backend.structuresCount(key)
        backend.generation &+= 1
        reader.loadBackendContent(locator(id, 1)); try await loaded(reader)
        check(g, "new provider generation reloads", backend.structuresCount(key) == generationCount + 1 && roots(reader.tocViewModel) != generationRoots)
        check(g, "new generation does not retain old alternate", reader.tocViewModel.selectedStructureID == "primary")

        reader.tocViewModel.selectStructure(id: "alternate")
        let retainedCallback = reader.tocViewModel.onStructureChanged
        let savedItems = reader.navigationItems
        reader.currentBook = book(id, other: true)
        retainedCallback?([])
        check(g, "old callback cannot clear another actual book", reader.navigationItems == savedItems)
        configure(id, other: true)
        reader.loadBackendContent(locator(id, 1, other: true)); try await loaded(reader)
        check(g, "changed work publishes original destination", reader.currentDestination?.sectionLocator == locator(id, 1, other: true))
        check(g, "changed work publishes its own navigation", reader.navigationItems == items(id, other: true), red: true)
        let cleanCount = backend.structuresCount(BackendCoordinator.key(locator(id, 1, other: true)))
        reader.tocViewModel.cleanUp()
        reader.loadBackendContent(locator(id, 2, other: true)); try await loaded(reader)
        check(g, "cleanup retires TOC reuse", backend.structuresCount(BackendCoordinator.key(locator(id, 1, other: true))) == cleanCount + 1)
    }

    static func failedRetry(_ id: BackendID, cancel: Bool) async throws {
        let g = id.rawValue + (cancel ? ".cancel-retry" : ".failure-retry")
        let reader = fresh(id)
        let key = BackendCoordinator.key(locator(id, 1))
        reader.loadInitialContent()
        try await loaded(reader)
        backend.failNext[key] = cancel ? .cancellation : .offline
        reader.loadTOC(book: reader.currentBook!)
        try await wait("Original explicit failed TOC load finishes") { !reader.tocViewModel.isLoading }
        check(g, "original failure state preserved", cancel ? reader.tocViewModel.loadingStatus == .loading : reader.tocViewModel.loadingStatus == .failed(.unavailableOffline))
        let before = backend.structuresCount(key)
        reader.loadBackendContent(locator(id, 2)); try await loaded(reader)
        check(g, "failed or cancelled load remains retryable", backend.structuresCount(key) == before + 1)
        check(g, "retry restores original loaded state", reader.tocViewModel.loadingStatus == .loaded && reader.tocViewModel.loadFailure == nil)
    }

    static func staleCompletion(_ id: BackendID) async throws {
        let g = id.rawValue + ".stale"
        let reader = fresh(id)
        let key = BackendCoordinator.key(locator(id, 1))
        backend.holdStructures.insert(key)
        reader.loadInitialContent()
        try await wait("Old original TOC held") { backend.heldStructures.values.contains { $0.key == key } }
        reader.currentBook = book(id, other: true)
        configure(id, other: true)
        reader.loadBackendContent(locator(id, 1, other: true)); try await loaded(reader)
        let currentRoots = roots(reader.tocViewModel)
        let currentItems = reader.navigationItems
        backend.holdStructures.remove(key); backend.releaseStructures(key)
        await settle()
        check(g, "cancelled original TOC completion cannot replace new tree", roots(reader.tocViewModel) == currentRoots)
        check(g, "cancelled callback cannot replace current navigation", reader.navigationItems == currentItems)
        check(g, "current destination remains in new work", reader.currentDestination?.sectionLocator == locator(id, 1, other: true))
    }

    static func main() async {
        let output = URL(fileURLWithPath: CommandLine.arguments[1])
        let database = URL(fileURLWithPath: CommandLine.arguments[2])
        do {
            guard RegressionStorage.suite.hasPrefix("org.otzaria.component.toc.continuity."),
                  !FileManager.default.fileExists(atPath: database.path) else { throw SetupError.failed("Fresh owned registry required") }
            try LegacyIdentityRegistry.shared.activateSharedStorage(at: database, mayMigrate: true)
            for id in BackendID.allCases {
                if CommandLine.arguments.contains("--retry-only") {
                    try await failedRetry(id, cancel: false)
                    try await failedRetry(id, cancel: true)
                } else {
                    try await ordinary(id)
                    try await empty(id)
                    try await inFlight(id)
                    try await lateDefault(id, empty: false, initial: false)
                    try await lateDefault(id, empty: true, initial: false)
                    try await lateDefault(id, empty: false, initial: true)
                    try await sourceChanges(id)
                    try await failedRetry(id, cancel: false)
                    try await failedRetry(id, cancel: true)
                    try await staleCompletion(id)
                }
            }
            registry = LegacyIdentityRegistry.shared.fixtureDrainAndObservePersistence()
            check("registry", "original shared SQLite storage is active and quiescent", registry?.sharedStorageActive == true && registry?.isQuiescent == true)
            check("provider", "all controlled original requests completed", backend.heldStructures.isEmpty && backend.heldNavigation.isEmpty)
            let defaults = UserDefaults(suiteName: RegressionStorage.suite)!
            check("registry", "no original user defaults fallback", (defaults.persistentDomain(forName: RegressionStorage.suite) ?? [:]).isEmpty)
            defaults.removePersistentDomain(forName: RegressionStorage.suite)
        } catch { setupErrors.append(String(reflecting: error)) }
        let evidence = Evidence(checks: checks, setupErrors: setupErrors,
            structureRequests: backend.structureRequests, navigationRequests: backend.navigationRequests,
            sectionRequests: backend.sectionRequests, pendingStructures: backend.heldStructures.count,
            pendingNavigation: backend.heldNavigation.count, sqliteVersion: String(cString: sqlite3_libversion()),
            registry: registry,
            qualification: "Original TOC owner, content extension, navigation methods, request coordinator and SQLite identity registry. Explicit provider/render/reader carrier boundaries; no app, mounted UI or live provider acceptance.")
        do {
            let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            try encoder.encode(evidence).write(to: output)
        } catch { print(error); exit(2) }
        let failures = checks.filter { !$0.passed }
        print("\(checks.count - failures.count) PASS / \(failures.count) FAIL; \(setupErrors.count) setup errors")
        for c in failures { print("FAIL \(c.group): \(c.name)") }
        for e in setupErrors { print("SETUP \(e)") }
        exit(failures.isEmpty && setupErrors.isEmpty && !checks.isEmpty ? 0 : 1)
    }
}
