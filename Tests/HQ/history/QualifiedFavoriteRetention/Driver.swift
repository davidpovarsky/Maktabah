import Foundation
import Dispatch
import Darwin

struct SavedState: Codable {
    var schemaVersion = 1
    var locatorsByLegacyKey: [String: TextLocator] = [:]
    var favorites: [String: TextLocator] = [:]
    var history: [QualifiedLocatorStore.HistoryEntry] = []
    var nativeFavoriteRequests: [String: String]?
}
struct Check: Codable { let name: String; let passed: Bool; let detail: String }
struct CaseResult: Codable { let name: String; var checks: [Check] = [] }
struct WaitObservation: Codable {
    let completed: Bool
    let elapsedNanoseconds: UInt64
    let iterations: Int
    let requestedRevision: UInt64
    let observedRevision: UInt64?
    let publicationCurrent: Bool
}
struct Evidence: Codable {
    let cases: [CaseResult]
    let pass: Int
    let fail: Int
    let assertions: Int
    let failedAssertions: Int
    let receiverToggleCalls: Int
    let waits: [WaitObservation]
    let setupError: String?
    let scope: String
}

@main @MainActor struct QualifiedFavoritesControls {
    static var cases: [CaseResult] = []
    static var toggleCalls = 0
    static var waits: [WaitObservation] = []
    static var fileURL: URL!
    static let old = Date(timeIntervalSince1970: 1_000)
    static var store: QualifiedLocatorStore { .shared }
    static func locator(_ key: String, backend: BackendID = .sefaria) -> TextLocator {
        .init(backend: backend, workKey: key, position: .canonicalRef(key + " 1:1"))
    }
    static let a = locator("work-A")
    static let b = locator("work-B")
    static let e = locator("work-E")
    static let n = locator("work-New")
    static let f = locator("work-F")
    static let otherA = locator("work-A", backend: .sefariaEmbedded)

    static func begin(_ name: String) { cases.append(.init(name: name)) }
    static func check(_ name: String, _ passed: Bool, _ detail: String = "") {
        cases[cases.count - 1].checks.append(.init(name: name, passed: passed, detail: detail))
    }
    static func row(_ locator: TextLocator, favorite: Bool = false) -> QualifiedLocatorStore.HistoryEntry {
        .init(locator: locator, title: "Existing " + locator.workKey, lastOpened: old, isFavorite: favorite)
    }
    static func seed(_ value: SavedState) throws {
        let lease = try MaktabahUserDataFileLease(url: fileURL.appendingPathExtension("lock"), exclusive: true)
        defer { withExtendedLifetime(lease) {} }
        try MaktabahUserDataAtomicFile.write(value, to: fileURL)
    }
    static func diskState() throws -> SavedState {
        try JSONDecoder().decode(SavedState.self, from: Data(contentsOf: fileURL))
    }
    static func initial500() -> SavedState {
        var state = SavedState()
        state.history = [row(e, favorite: true)]
            + (1...498).map { row(locator("history-" + String($0))) }
            + [row(a, favorite: true)]
        state.favorites = [a.persistenceKey: a, b.persistenceKey: b, e.persistenceKey: e]
        state.locatorsByLegacyKey = ["original-alias": a]
        return state
    }
    static func awaitPublication(_ model: HistoryViewModel, minimumRevision: UInt64) async -> Bool {
        let started = DispatchTime.now().uptimeNanoseconds
        let deadline = started + 1_000_000_000
        var iterations = 0
        while DispatchTime.now().uptimeNanoseconds <= deadline {
            if (model.fixtureRevision() ?? 0) >= minimumRevision,
               model.qualifiedPublication?.isCurrent(in: model) == true {
                waits.append(.init(completed: true,
                    elapsedNanoseconds: DispatchTime.now().uptimeNanoseconds - started,
                    iterations: iterations, requestedRevision: minimumRevision,
                    observedRevision: model.fixtureRevision(), publicationCurrent: true))
                return true
            }
            iterations += 1
            await Task.yield()
        }
        waits.append(.init(completed: false,
            elapsedNanoseconds: DispatchTime.now().uptimeNanoseconds - started,
            iterations: iterations, requestedRevision: minimumRevision,
            observedRevision: model.fixtureRevision(),
            publicationCurrent: model.qualifiedPublication?.isCurrent(in: model) == true))
        return false
    }

    static func publish(_ model: HistoryViewModel) async throws {
        model.loadBooksData()
        guard let revision = model.fixtureRevision(),
              await awaitPublication(model, minimumRevision: revision) else {
            throw FixtureFailure.publicationDidNotComplete
        }
    }
    enum FixtureFailure: Error { case publicationDidNotComplete, missingPublication, existingDefaultStore }

    static func controls() async throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        fileURL = directory.appendingPathComponent("qualified-locators-v1.json")
        try seed(SavedState())
        let defaultFile = FileManager.default.urls(for: .applicationSupportDirectory,
            in: .userDomainMask).first!.appendingPathComponent("Maktabah/qualified-locators-v1.json")
        guard !FileManager.default.fileExists(atPath: defaultFile.path) else {
            throw FixtureFailure.existingDefaultStore
        }
        // Redirect the existing singleton to an already prepared private file.
        // mayMigrate=false prohibits copying or changing its default location.
        try store.activateSharedStorage(at: fileURL, mayMigrate: false)

        for (loc, id) in [(a, 101), (b, 102), (e, 103), (n, 104), (f, 105), (otherA, 201)] {
            FixtureIdentityInputs.shared.provide(loc, id: id, title: "Catalog " + loc.workKey)
            LibraryDataManager.shared.available[id] = BooksData(id: id, title: "Catalog " + loc.workKey,
                                                               backendLocator: loc)
        }

        begin("evicted-and-preexisting-favorites-survive-500-history")
        let seeded = initial500()
        try seed(seeded)
        try await store.record(n, title: "New visit")
        let entries = await store.entries()
        let expectedHistory = [n.persistenceKey] + seeded.history.prefix(499).map(\.id)
        check("history-bounded-at-500", entries.count == 500, "actual=\(entries.count)")
        check("history-order-and-retained-metadata", entries.map(\.id) == expectedHistory
              && Array(entries.dropFirst()) == Array(seeded.history.prefix(499)))
        check("favorite-A-actually-evicted", !entries.contains { $0.id == a.persistenceKey })
        let model = HistoryViewModel()
        try await publish(model)
        let expectedFavorites = [e.persistenceKey, a.persistenceKey, b.persistenceKey]
        check("original-consumer-shows-all-three-favorites",
              model.favoriteBooks.compactMap { $0.backendLocator?.persistenceKey } == expectedFavorites,
              "actual=\(model.favoriteBooks.compactMap { $0.backendLocator?.persistenceKey })")
        check("original-publication-correlates-recovered-cards",
              model.qualifiedPublication?.favorites.map(\.recordID) == expectedFavorites
              && model.qualifiedPublication?.isCurrent(in: model) == true)
        let savedAfterRead = try diskState()
        check("read-does-not-invent-history-metadata",
              savedAfterRead.history == entries && savedAfterRead.schemaVersion == 1
              && savedAfterRead.locatorsByLegacyKey == seeded.locatorsByLegacyKey
              && savedAfterRead.favorites == seeded.favorites)

        begin("original-toggle-removes-evicted-favorite")
        let beforeRevision = model.fixtureRevision() ?? 0
        model.toggleFavorite(BooksData(id: 101, title: "Catalog work-A", backendLocator: a))
        toggleCalls += 1
        guard await awaitPublication(model, minimumRevision: beforeRevision + 1) else {
            throw FixtureFailure.publicationDidNotComplete
        }
        let toggled = try diskState()
        check("favorite-removed-from-authoritative-file", toggled.favorites[a.persistenceKey] == nil)
        check("favorite-removed-from-original-consumer", !model.favoriteBooks.contains { $0.backendLocator == a })
        check("toggle-does-not-reinsert-evicted-history", toggled.history == entries)
        try await store.setFavorite(false, locator: b, title: "Catalog work-B")
        try await publish(model)
        check("explicit-unfavorite-also-removes-orphan", try diskState().favorites[b.persistenceKey] == nil
              && !model.favoriteBooks.contains { $0.backendLocator == b })

        begin("new-favorite-preserves-history-bound-and-order")
        try seed(seeded)
        try await store.setFavorite(true, locator: f, title: "Catalog work-F")
        let favoriteEntries = await store.entries()
        check("favorite-insert-bounded-at-500", favoriteEntries.count == 500, "actual=\(favoriteEntries.count)")
        check("favorite-insert-retains-original-order",
              favoriteEntries.map(\.id) == [f.persistenceKey] + seeded.history.prefix(499).map(\.id))
        check("evicted-favorite-remains-persisted", try diskState().favorites[a.persistenceKey] == a)
        try await publish(model)
        check("new-and-evicted-favorites-both-visible",
              model.favoriteBooks.compactMap { $0.backendLocator?.persistenceKey }
                == [f.persistenceKey, e.persistenceKey, a.persistenceKey, b.persistenceKey])

        begin("source-qualified-favorites-and-observation")
        var twoSources = SavedState()
        twoSources.history = [row(a, favorite: true), row(otherA, favorite: true)]
        twoSources.favorites = [a.persistenceKey:a, otherA.persistenceKey:otherA]
        try seed(twoSources)
        try await publish(model)
        check("only-active-source-visible", model.favoriteBooks.compactMap(\.backendLocator) == [a])
        let publication = await store.entriesWithObservation()
        guard let observed = publication.observation, let cards = model.qualifiedPublication else {
            throw FixtureFailure.missingPublication
        }
        check("fresh-observation-and-cards-current", observed.isCurrent && cards.isCurrent(in: model))
        var operations = 0
        let before: Int? = cards.withCurrent(in: model) { operations += 1; return 7 }
        check("original-withCurrent-authorizes-current-cards", before == 7 && operations == 1)
        try await store.setFavorite(false, locator: a, title: "Catalog work-A")
        let after: Int? = cards.withCurrent(in: model) { operations += 1; return 9 }
        check("mutation-invalidates-observation-and-old-cards",
              !observed.isCurrent && !cards.isCurrent(in: model) && after == nil && operations == 1)
        check("other-source-favorite-retained", try diskState().favorites[otherA.persistenceKey] == otherA)

        begin("original-cold-catalog-resolution-is-preserved")
        var cold = SavedState()
        cold.history = [row(a, favorite: true)]
        cold.favorites = [a.persistenceKey: a]
        try seed(cold)
        LibraryDataManager.shared.available = [:]
        try await publish(model)
        let direct = MaktabahBackendAdapter.resolveBook(for: a, in: LibraryDataManager.shared)
        check("original-resolver-retains-cold-fallback",
              direct?.id == 101 && direct?.book == "Catalog work-A" && direct?.backendLocator == a)
        check("consumer-preserves-same-cold-result",
              model.favoriteBooks.count == 1 && model.favoriteBooks.first?.id == direct?.id
              && model.favoriteBooks.first?.book == direct?.book
              && model.favoriteBooks.first?.backendLocator == direct?.backendLocator)
        let missing = locator("unprovided-identity")
        check("unprovided-fixture-identity-remains-unresolved",
              MaktabahBackendAdapter.resolveBook(for: missing, in: LibraryDataManager.shared) == nil)
        check("cold-read-does-not-change-saved-favorites", try diskState().favorites == cold.favorites)

        begin("32-concurrent-original-toggle-calls-keep-even-parity")
        try seed(SavedState())
        try await publish(model)
        let revision = model.fixtureRevision() ?? 0
        let book = BooksData(id: 101, title: "Catalog work-A", backendLocator: a)
        // Original public receiver launches32 independent Tasks. No artificial
        // scheduler hook or sleeps are inserted into the production operations.
        for _ in 0..<32 { model.toggleFavorite(book); toggleCalls += 1 }
        guard await awaitPublication(model, minimumRevision: revision + 32) else {
            throw FixtureFailure.publicationDidNotComplete
        }
        let concurrent = try diskState()
        check("all32-original-toggle-completions-observed", model.fixtureRevision() == revision + 32)
        check("even-toggle-count-preserves-not-favorite", concurrent.favorites[a.persistenceKey] == nil)
        check("original-consumer-agrees-after-concurrency", model.favoriteBooks.isEmpty)
        check("current-publication-after-concurrency", model.qualifiedPublication?.isCurrent(in: model) == true)
    }

    static func main() async {
        var setupError: String?
        do { try await controls() } catch { setupError = String(describing:error) }
        let assertions = cases.reduce(0) { $0 + $1.checks.count }
        let failed = cases.reduce(0) { $0 + $1.checks.filter { !$0.passed }.count }
        let passedCases = cases.filter { !$0.checks.isEmpty && $0.checks.allSatisfy(\.passed) }.count
        let result = Evidence(cases:cases, pass:passedCases, fail:cases.count-passedCases,
            assertions:assertions, failedAssertions:failed, receiverToggleCalls:toggleCalls, waits:waits,
            setupError:setupError,
            scope:"Original complete Store/Models/FileLease/BooksData/ReadingEntry/string files; verbatim original History members, entire HistoryQualifiedPublication and resolveBook inside explicit MainActor test receiver. Actual private JSON/flock/atomic writes. Catalog/context/identity ports are fixture inputs. No app init, Native UI, source-deletion detection, SQLite, CloudKit, real catalog or deployment acceptance.")
        let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        do { FileHandle.standardOutput.write(try encoder.encode(result)); print("") }
        catch { FileHandle.standardError.write(Data("evidence encoding failed\n".utf8)); exit(2) }
        exit(failed == 0 && setupError == nil && cases.count == 6 ? 0 : 1)
    }
}
