import Foundation

struct Outcome: Codable {
    let name: String
    let failures: [String]
    let observations: [String]
    var passed: Bool { failures.isEmpty }
}
@MainActor @main struct BookPageOwnershipControls {
    static var failures: [String] = []
    static var observations: [String] = []
    static var outcomes: [Outcome] = []
    static var assertionCount = 0
    static let provider = HeldProvider.shared
    static let coordinator = BackendCoordinator.shared

    static func check(_ condition: @autoclosure () -> Bool, _ message: String) {
        assertionCount += 1
        if !condition() { failures.append(message) }
    }
    static func wait(_ message: String, until predicate: () -> Bool) async throws {
        for _ in 0..<2000 {
            if predicate() { return }
            try await Task.sleep(for: .milliseconds(1))
        }
        throw FixtureFailure.timeout(message)
    }
    static func yieldPending() async {
        for _ in 0..<20 { await Task.yield() }
    }
    static func makeModel(mode: SearchMode = .phrase) -> SearchViewModel {
        provider.reset()
        coordinator.usesNativeMaktabahDataPath = false
        let library = LibraryDataManager.shared
        library.isDataLoaded = true
        library.loadedBackendID = coordinator.activeBackendID
        library.loadedBackendGeneration = coordinator.generation
        library.booksById = [1: .init(backendLocator: .init(backend: .otzaria,
            workKey: "controlled-book-A", position: ""), backendSearchPath: "source-A"),
            2: .init(backendLocator: .init(backend: .otzaria,
            workKey: "controlled-book-B", position: ""), backendSearchPath: "source-B")]
        let model = SearchViewModel()
        model.query = "שאילתה א"
        model.searchMode = mode
        model.setSelectedBooks([1])
        return model
    }
    static func initial(_ model: SearchViewModel) async throws {
        let index = provider.requests.count
        let task = Task { await model.startSearch() }
        try await wait("initial source request") { provider.requests.count == index + 1 }
        check(provider.requests[index].offset == 0, "initial request starts at original offset zero")
        provider.succeed(index)
        await task.value
        check(model.results.count == 100 && model.paginationState.nextOffset == 100,
              "original initial page commits 100 rows and cursor 100")
    }
    static func drainUnexpected(_ model: SearchViewModel) async {
        await yieldPending()
        let task = model.loadMoreBackendWork.withLock { $0 }
        for index in provider.pending.keys.sorted() { provider.succeed(index, start: 100, next: 200) }
        await task?.value
    }
    static func run(_ name: String, _ body: () async throws -> Void) async {
        if let selected = ProcessInfo.processInfo.environment["OTZ_BOOK_PAGE_CASE"], selected != name { return }
        failures = []; observations = []
        do { try await body() } catch { failures.append("unexpected fixture error: \(error)") }
        check(provider.pending.isEmpty, "all held provider continuations are drained")
        outcomes.append(Outcome(name: name, failures: failures, observations: observations))
    }
    static func changedInput(_ model: SearchViewModel, mutate: (SearchViewModel) -> Void) async throws {
        try await initial(model)
        let rows = model.results
        let count = provider.requests.count
        let generation = model.backendSearchGeneration
        mutate(model)
        model.loadNextBackendPage()
        await yieldPending()
        observations.append("requests before=\(count), after=\(provider.requests.count); last=\(provider.requests.last!.query), offset=\(provider.requests.last!.offset)")
        check(provider.requests.count == count, "changed input must not reuse the old continuation")
        check(model.backendSearchGeneration != generation, "changed input retires original generation")
        check(!model.hasMoreBackendResults && !model.isLoadingMoreBackendResults,
              "changed input exposes no reusable continuation or stale spinner")
        check(model.results == rows, "input editing retains all already displayed rows")
        await drainUnexpected(model)
        check(model.results == rows, "no mixed-query/book/options page can append after input changed")
        model.stopSearch()
    }
    static func main() async {
        await run("query edit after initial page refuses old offset") {
            try await changedInput(makeModel()) { $0.query = "שאילתה ב" }
        }
        await run("book identity edit refuses old offset") {
            try await changedInput(makeModel()) { $0.setSelectedBooks([2]) }
        }
        await run("search mode edit refuses old offset") {
            try await changedInput(makeModel()) { $0.searchMode = .near }
        }
        await run("near distance edit refuses old offset") {
            try await changedInput(makeModel(mode: .near)) { $0.nearDistance += 1 }
        }
        await run("provider options edit refuses old offset") {
            try await changedInput(makeModel()) { $0.backendSearchOptions.reverseSort.toggle() }
        }
        await run("held page cannot publish after query edit") {
            let model = makeModel(); try await initial(model)
            let rows = model.results
            model.loadNextBackendPage()
            try await wait("held page") { provider.requests.count == 2 }
            let old = model.loadMoreBackendWork.withLock { $0! }
            model.query = "שאילתה ב"
            provider.succeed(1, start: 100, next: 200); await old.value
            check(model.results == rows && !model.isLoadingMoreBackendResults,
                  "late original A page cannot append or retain a spinner under B input")
            check(!model.hasMoreBackendResults, "late page cannot resurrect old continuation")
            model.stopSearch()
        }
        await run("query ABA cannot restore retired page authority") {
            let model = makeModel(); try await initial(model)
            let rows = model.results; let query = model.query
            model.loadNextBackendPage()
            try await wait("ABA held page") { provider.requests.count == 2 }
            let old = model.loadMoreBackendWork.withLock { $0! }
            model.query = "שאילתה ב"; model.query = query
            provider.succeed(1, start: 100, next: 200); await old.value
            check(model.results == rows && !model.hasMoreBackendResults,
                  "returning to old text requires fresh submission, never revives old page")
            model.stopSearch()
        }
        await run("identical assignments preserve current request authority") {
            let model = makeModel(mode: .near); try await initial(model)
            let generation = model.backendSearchGeneration; let page = model.paginationState
            let query = model.query; let mode = model.searchMode; let distance = model.nearDistance
            let ids = model.selectedBookIds; let options = model.backendSearchOptions
            model.query = query; model.searchMode = mode; model.nearDistance = distance
            model.selectedBookIds = ids; model.backendSearchOptions = options
            check(model.backendSearchGeneration == generation && model.paginationState == page,
                  "same value assignment leaves original generation and cursor unchanged")
            model.loadNextBackendPage()
            try await wait("unchanged continuation") { provider.requests.count == 2 }
            let task = model.loadMoreBackendWork.withLock { $0! }
            check(provider.requests[1].query == query && provider.requests[1].offset == 100,
                  "unchanged request continues original query at original cursor")
            provider.succeed(1, start: 100, next: 200); await task.value
            check(model.results.count == 200 && model.paginationState.nextOffset == 200,
                  "unchanged page still appends exactly once")
            model.stopSearch()
        }
        await run("fresh submission owns new zero offset and ignores retired failure") {
            let model = makeModel(); try await initial(model)
            model.loadNextBackendPage(); try await wait("old page") { provider.requests.count == 2 }
            let old = model.loadMoreBackendWork.withLock { $0! }
            model.query = "שאילתה ב"
            let fresh = Task { await model.startSearch() }
            try await wait("fresh B initial") { provider.requests.count == 3 }
            check(provider.requests[2].query == "שאילתה ב" && provider.requests[2].offset == 0,
                  "fresh B search starts at zero")
            provider.fail(1); await old.value
            check(model.isSearching && model.backendPaginationErrorMessage == nil,
                  "retired error cannot release or overwrite a newer initial search")
            provider.succeed(2, count: 20, next: nil); await fresh.value
            check(model.results.count == 20 && model.results.allSatisfy { $0.attributedText == "שאילתה ב" },
                  "only fresh B source rows remain")
            model.stopSearch()
        }
        await run("original native scanner input behavior remains untouched") {
            let model = makeModel(); try await initial(model)
            coordinator.usesNativeMaktabahDataPath = true
            let generation = model.backendSearchGeneration; let page = model.paginationState
            model.query = "native edit"; model.searchMode = .near; model.nearDistance += 1
            model.setSelectedBooks([2]); model.backendSearchOptions.reverseSort.toggle()
            check(model.backendSearchGeneration == generation && model.paginationState == page,
                  "generic backend fix does not change original native scanner input lifecycle")
            coordinator.usesNativeMaktabahDataPath = false
            model.stopSearch()
        }
        await run("same backend resource cancellation releases current page owner") {
            let model = makeModel(); try await initial(model)
            let rows = model.results; let page = model.paginationState
            let generation = model.backendSearchGeneration
            provider.cooperative = true
            model.loadNextBackendPage(); try await wait("resource-held page") { provider.requests.count == 2 }
            let task = model.loadMoreBackendWork.withLock { $0! }
            try await coordinator.withExclusiveResourceUpdate(for: .otzaria) {
                provider.succeed(1, start: 100, next: 200)
                await task.value
                check(provider.observedChildCancellation, "original coordinator cancelled its real child task")
                check(model.backendSearchGeneration == generation, "view-model owner is still current")
                check(!model.isLoadingMoreBackendResults, "terminal provider cancellation releases loading")
                check(model.results == rows && model.paginationState == page,
                      "cancelled page preserves committed rows and continuation metadata")
            }
            model.stopSearch()
        }
        await run("failed fresh submission cannot reuse the prior search cursor") {
            let model = makeModel(); try await initial(model)
            let fresh = Task { await model.startSearch() }
            try await wait("fresh same-input initial") { provider.requests.count == 2 }
            check(provider.requests[1].offset == 0, "fresh submission requests first page")
            provider.fail(1); await fresh.value
            check(model.results.isEmpty, "original new submission has cleared old rows")
            check(!model.hasMoreBackendResults && model.paginationState.loadedCount == 0,
                  "failed fresh initial request cannot leave a prior generation continuation")
            let count = provider.requests.count
            model.loadNextBackendPage(); await yieldPending()
            check(provider.requests.count == count, "failure cannot skip to an old page without the first page")
            await drainUnexpected(model)
            model.stopSearch()
        }
        await run("fresh same-input submission retires an active page task") {
            let model = makeModel(); try await initial(model)
            model.loadNextBackendPage(); try await wait("held same-input old page") { provider.requests.count == 2 }
            let old = model.loadMoreBackendWork.withLock { $0! }
            let fresh = Task { await model.startSearch() }
            try await wait("same-input fresh start") { provider.requests.count == 3 }
            check(old.isCancelled, "new submission cancels the prior original page owner")
            provider.succeed(2); await fresh.value
            check(!model.isLoadingMoreBackendResults, "fresh initial completion cannot inherit an old page spinner")
            model.loadNextBackendPage(); await yieldPending()
            let current = model.loadMoreBackendWork.withLock { $0 }
            check(provider.requests.count == 4, "fresh source continuation is available without waiting for retired provider")
            provider.fail(1); await old.value
            if provider.requests.count == 4 {
                check(model.isLoadingMoreBackendResults, "late retired failure cannot release a newer page owner")
                provider.succeed(3, start: 100, next: 200); await current?.value
                check(model.results.count == 200 && !model.isLoadingMoreBackendResults,
                      "newer original page remains publishable and releases only its own loading")
            }
            model.stopSearch()
        }
        let report: [String: Any] = ["cases": outcomes.count,
            "passed": outcomes.filter(\.passed).count, "failed": outcomes.filter { !$0.passed }.count,
            "assertions": assertionCount, "results": outcomes.map { ["name": $0.name,
                "passed": $0.passed, "failures": $0.failures, "observations": $0.observations] as [String: Any] },
            "fullAppUI": "NOT_RUN", "nativeProviders": "BOUNDARY_PORTS"]
        let data = try! JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        exit(outcomes.allSatisfy(\.passed) ? 0 : 1)
    }
}
