import Foundation
import Observation
import Combine

private enum CheckError: Error { case assertion(String), expectedFailure }
private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw CheckError.assertion(message) }
}
private func rejects(_ body: () throws -> Void) throws {
    do { try body() } catch is SpotlightLibraryError { return }
    throw CheckError.expectedFailure
}

@MainActor @Observable private final class OriginalPublicationFixture {
    var loaded = false
    var visible = false
    var generation = 0
    @ObservationIgnored var checks = 0
    @ObservationIgnored var completed = false
}

@MainActor private final class OriginalCombinePublicationFixture: ObservableObject {
    @Published var transitioning = true
    var checks = 0
}

@main
struct SpotlightRoutingIdentityAcceptance {
    static func category(_ id: String, title: String = "Same localized title", _ children: [LibraryCatalogNode] = []) -> LibraryCatalogNode {
        .init(id: id, kind: .category, title: title, heTitle: "כותרת זהה", work: nil, children: children)
    }
    static func book(_ key: String, backend: BackendID = .otzaria, position: TextPosition = .legacyLine(0)) -> LibraryCatalogNode {
        let value = LibraryWork(locator: .init(backend: backend, workKey: key, position: position),
            title: "Same localized title", heTitle: "כותרת זהה", categories: [], description: nil)
        return .init(id: value.id, kind: .work, title: value.title, heTitle: value.heTitle, work: value, children: [])
    }
    @MainActor static func main() async throws {
        var passed: [String] = []
        let generic = LibraryCatalogCategoryIdentity.genericLocator(nodeID: "תורה|A/B:? 😀", backend: .sefariaEmbedded)
        try require(generic.workKey == "category:תורה|A/B:? 😀" && generic.position == .legacyLine(0), "Original generic category encoding changed")
        try require(LibraryCatalogCategoryIdentity.nodeID(nativeCategoryID: -50, backend: .sefariaEmbedded,
            registeredLocator: generic) == "תורה|A/B:? 😀", "Registered generic source identity was lost")
        try require(LibraryCatalogCategoryIdentity.nodeID(nativeCategoryID: -50, backend: .sefaria,
            registeredLocator: generic) == nil, "Another backend's numeric ID was accepted")
        try require(LibraryCatalogCategoryIdentity.nodeID(nativeCategoryID: -50, backend: .sefaria,
            registeredLocator: nil) == nil, "A missing original registry record was guessed")
        try require(LibraryCatalogCategoryIdentity.otzariaNodeID(81) == "otzaria-category|81", "Original Otzaria category encoding changed")
        try require(LibraryCatalogCategoryIdentity.nodeID(nativeCategoryID: 81, backend: .otzaria,
            registeredLocator: generic) == "otzaria-category|81", "Native Otzaria identity used a generic registry alias")
        passed.append("same-original-source-encodings-and-backend-qualified-registry")

        for locator in [TextLocator(backend: .sefaria, workKey: "category:", position: .legacyLine(0)),
                        .init(backend: .sefaria, workKey: "category:one", position: .legacyLine(1)),
                        .init(backend: .sefaria, workKey: "one", position: .legacyLine(0))] {
            try require(LibraryCatalogCategoryIdentity.nodeID(nativeCategoryID: -1, backend: .sefaria,
                registeredLocator: locator) == nil, "Malformed category registry locator accepted")
        }
        passed.append("reject-malformed-or-noncategory-registry-records")

        let path = ["parent|one", "leaf/same"]
        let identity = SpotlightLibraryIdentity.category(backend: .otzaria, path: path)
        let original = [category("parent|one", [category("leaf/same")]),
                        category("parent|two", [category("leaf/same")])]
        guard case .category(let resolved) = try SpotlightCatalogDestination.resolve(identity, in: original) else {
            throw CheckError.assertion("Category turned into another kind")
        }
        try require(LibraryCatalogCategoryIdentity.samePath(resolved, path), "Wrong occurrence of repeated category opened")
        let renamed = [category("parent|one", title: "New language", [category("leaf/same", title: "Renamed")])]
        guard case .category = try SpotlightCatalogDestination.resolve(identity, in: renamed) else { throw CheckError.expectedFailure }
        try rejects { _ = try SpotlightCatalogDestination.resolve(.category(backend: .otzaria, path: ["Same localized title"]), in: original) }
        try rejects { _ = try SpotlightCatalogDestination.resolve(.category(backend: .otzaria, path: ["leaf/same"]), in: original) }
        passed.append("full-category-path-survives-label-change-and-never-matches-title")

        try rejects { _ = try SpotlightCatalogDestination.resolve(identity, in: []) }
        try rejects { _ = try SpotlightCatalogDestination.resolve(identity,
            in: [category("parent|one", [category("leaf/same"), category("leaf/same")])]) }
        let wrongKind = LibraryCatalogNode(id: "leaf/same", kind: .work, title: "Same localized title",
            heTitle: nil, work: book("leaf/same").work, children: [])
        try rejects { _ = try SpotlightCatalogDestination.resolve(identity,
            in: [category("parent|one", [wrongKind])]) }
        try rejects { _ = try SpotlightCatalogDestination.resolve(identity, in: [category("parent|two", [category("leaf/same")])]) }
        passed.append("deleted-moved-ambiguous-or-wrong-kind-category-refuses-root-fallback")

        let composed = "\u{00E9}", decomposed = "e\u{0301}"
        try require(composed == decomposed, "Fixture must exercise Swift normalized String equality")
        try require(!LibraryCatalogCategoryIdentity.samePath([composed], [decomposed]), "Path identity normalized source bytes")
        try rejects { _ = try SpotlightCatalogDestination.resolve(.category(backend: .sefaria, path: [composed]),
            in: [category(decomposed)]) }
        passed.append("exact-source-bytes-not-normalized-string-or-title-equality")

        let work = book("book:7"), duplicate = [category("a", [work]), category("b", [work])]
        guard case .work(let found) = try SpotlightCatalogDestination.resolve(.work(work.work!.locator), in: duplicate) else { throw CheckError.expectedFailure }
        try require(found.locator == work.work!.locator, "Repeated work got a category identity")
        try rejects { _ = try SpotlightCatalogDestination.resolve(.work(work.work!.locator),
            in: [category("a", [work, book("book:7", position: .legacyLine(9))])]) }
        try rejects { _ = try SpotlightCatalogDestination.resolve(.work(work.work!.locator),
            in: [book("book:7", backend: .sefaria)]) }
        try rejects { _ = try SpotlightCatalogDestination.resolve(.work(work.work!.locator), in: [book("book:8")]) }
        passed.append("work-deduplication-with-exact-source-and-conflicting-root-refusal")

        let encoded = identity.searchableIdentifier
        try require(SpotlightLibraryIdentity(searchableIdentifier: encoded)?.searchableIdentifier == encoded,
                    "System identity failed canonical decode")
        try require(SpotlightLibraryIdentity(searchableIdentifier: encoded + "=") == nil, "Noncanonical system activity accepted")
        try require(SpotlightLibraryIdentity(searchableIdentifier: "foreign.item") == nil, "Foreign activity identity accepted")
        try rejects { _ = try SpotlightCatalogDestination.resolve(identity, in: original, maximumNodes: 1) }
        try rejects { _ = try SpotlightCatalogDestination.resolve(identity, in: original, maximumDepth: 1) }
        passed.append("bounded-canonical-activity-and-catalog-inputs")

        let cancelled = Task {
            withUnsafeCurrentTask { $0?.cancel() }
            do { _ = try SpotlightCatalogDestination.resolve(identity, in: original); return false }
            catch is CancellationError { return true }
            catch { return false }
        }
        let stopped = await cancelled.value
        try require(stopped, "Cancelled activity still resolved a destination")
        passed.append("cancelled-request-stops-live-catalog-resolution")

        let publication = OriginalPublicationFixture()
        let wait = Task { @MainActor in
            try await SpotlightNativeObservationWaiter.wait {
                publication.checks += 1
                return publication.loaded && publication.visible
            }
            publication.completed = true
        }
        while publication.checks == 0 { await Task.yield() }
        publication.loaded = true
        await Task.yield()
        try require(!publication.completed, "Model readiness was substituted for actual visibility")
        publication.visible = true
        try await wait.value
        try require(publication.completed, "Original publication did not resume the waiter")
        passed.append("observation-waits-for-both-actual-publications")

        let stale = OriginalPublicationFixture()
        let staleWait = Task { @MainActor in
            try await SpotlightNativeObservationWaiter.wait {
                stale.checks += 1
                if stale.generation != 0 { throw CheckError.expectedFailure }
                return stale.loaded
            }
        }
        while stale.checks == 0 { await Task.yield() }
        stale.generation = 1
        do { try await staleWait.value; throw CheckError.assertion("Changed source was accepted") }
        catch CheckError.expectedFailure { }
        let earlyCancel = Task { @MainActor in try await SpotlightNativeObservationWaiter.wait { false } }
        earlyCancel.cancel()
        do { try await earlyCancel.value; throw CheckError.assertion("Early cancellation did not resume") }
        catch is CancellationError { }
        let late = OriginalPublicationFixture()
        let lateCancel = Task { @MainActor in
            try await SpotlightNativeObservationWaiter.wait { late.checks += 1; return late.visible }
        }
        while late.checks == 0 { await Task.yield() }
        lateCancel.cancel()
        do { try await lateCancel.value; throw CheckError.assertion("Waiting cancellation did not resume") }
        catch is CancellationError { }
        passed.append("observation-source-change-and-early-or-pending-cancellation")

        let backend = OriginalCombinePublicationFixture()
        let backendWait = Task { @MainActor in
            try await SpotlightNativeObservationWaiter.wait(changes: backend.objectWillChange.eraseToAnyPublisher()) {
                backend.checks += 1
                return !backend.transitioning
            }
        }
        while backend.checks == 0 { await Task.yield() }
        backend.transitioning = false
        try await backendWait.value
        try require(backend.checks > 1, "Original ObservableObject publication was not observed")
        passed.append("original-combine-transition-publication-resumes-after-will-set")
        for name in passed { print("PASS \(name)") }
        print("PASS \(passed.count) actual-source Spotlight routing identity groups; native UI not exercised")
    }
}
