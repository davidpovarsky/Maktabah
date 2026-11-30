import Foundation

private enum Failure: Error { case assertion(String), injected }

private func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw Failure.assertion(message) }
}

private actor RecordingIndex: SpotlightIndexSink {
    var items: [String: SpotlightLibraryItem] = [:]
    var batches: [Int] = []
    var deletes: [[String]] = []
    var calls = 0
    var failAt: Int?
    var active = 0
    var maximumActive = 0

    func fail(on call: Int?) { failAt = call }
    func snapshot() -> ([String: SpotlightLibraryItem], [Int], [[String]], Int) { (items, batches, deletes, maximumActive) }

    func upsert(_ batch: [SpotlightLibraryItem]) async throws {
        active += 1; maximumActive = max(maximumActive, active)
        defer { active -= 1 }
        calls += 1
        try await Task.sleep(for: .milliseconds(1))
        if failAt == calls { throw Failure.injected }
        batches.append(batch.count)
        for item in batch { items[item.id] = item }
    }

    func delete(_ identifiers: [String]) async throws {
        active += 1; maximumActive = max(maximumActive, active)
        defer { active -= 1 }
        try await Task.sleep(for: .milliseconds(1))
        deletes.append(identifiers)
        for id in identifiers { items[id] = nil }
    }
}

@main
struct SpotlightProjectionAcceptance {
    static func work(_ key: String, backend: BackendID = .otzaria, title: String? = nil) -> LibraryCatalogNode {
        let locator = TextLocator(backend: backend, workKey: key,
            position: backend == .otzaria ? .legacyLine(0) : .canonicalRef(key))
        let work = LibraryWork(locator: locator, title: title ?? key, heTitle: "ספר \(key)",
            categories: ["Canonical"], description: "<p>Original summary</p>")
        return .init(id: "work-\(key)", kind: .work, title: work.title, heTitle: work.heTitle, work: work, children: [])
    }

    static func category(_ id: String, title: String? = nil, children: [LibraryCatalogNode]) -> LibraryCatalogNode {
        .init(id: id, kind: .category, title: title ?? id, heTitle: "קטגוריה \(id)", work: nil, children: children)
    }

    static func main() async throws {
        var passed: [String] = []
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("spotlight-acceptance-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let repeated = work("one")
        let tree = [category("a", children: [repeated]), category("b", children: [repeated, work("two")])]
        let initial = try SpotlightCatalogProjection.make(backend: .otzaria, roots: tree, localeIdentifier: "he")
        try require(initial.items.filter { $0.identity.kind == .work }.count == 2, "Repeated work was indexed twice")
        let one = try unwrap(initial.items.first { $0.identity.workKey == "one" })
        try require(one.categoryTitles.count == 2, "Category aliases were lost")
        try require(one.title == "ספר one" && one.alternateTitle == "one", "Original title policy was not used")
        try require(one.summary == "Original summary", "Original reader text cleanup was not used")
        passed.append("deduplicate-work-preserve-paths-and-language")

        let english = try SpotlightCatalogProjection.make(backend: .otzaria, roots: tree, localeIdentifier: "en")
        try require(Set(initial.items.map(\.id)) == Set(english.items.map(\.id)), "Localization changed identity")
        let moved = TextLocator(backend: .otzaria, workKey: "one", position: .legacyLine(84))
        try require(SpotlightLibraryIdentity.work(moved).searchableIdentifier == one.id, "Position changed work identity")
        passed.append("identity-survives-locale-and-reader-position")

        let sourceItems = try BackendID.allCases.map { backend in
            let snapshot = try SpotlightCatalogProjection.make(backend: backend,
                roots: [work("same", backend: backend, title: "Same")], localeIdentifier: "he")
            return try unwrap(snapshot.items.first)
        }
        try require(Set(sourceItems.map(\.title)).count == 1, "Source labels rewrote original book titles")
        try require(Set(sourceItems.map(\.sourceQualifiedTitle)).count == 3, "Native result titles hide their original source")
        for item in sourceItems {
            try require(item.sourceName == item.identity.backend.displayName
                && item.sourceQualifiedTitle.hasSuffix(" · " + item.identity.backend.displayName),
                "Hebrew source metadata does not use original BackendID names")
            try require(item.keywords.contains(item.identity.backend.displayName)
                && item.keywords.contains(item.identity.backend.englishDisplayName)
                && item.keywords.contains(item.identity.backend.rawValue), "Source discovery keywords were lost")
        }
        try require(english.items.allSatisfy { $0.sourceName == BackendID.otzaria.englishDisplayName },
                    "English source metadata does not use the original language policy")
        passed.append("same-title-results-expose-original-localized-source")

        var oldPayload = try unwrap(JSONSerialization.jsonObject(with: one.encoded()) as? [String: Any])
        oldPayload.removeValue(forKey: "sourceName")
        oldPayload["keywords"] = one.keywords.filter {
            ![BackendID.otzaria.displayName, BackendID.otzaria.englishDisplayName, BackendID.otzaria.rawValue].contains($0)
        }
        let old = try JSONDecoder().decode(SpotlightLibraryItem.self,
            from: JSONSerialization.data(withJSONObject: oldPayload, options: [.sortedKeys]))
        try require(old.sourceName == nil && old.id == one.id && old.locator == one.locator,
                    "Old derived preview rows must decode with unchanged identity")
        let oldFingerprint = try old.fingerprint(), newFingerprint = try one.fingerprint()
        try require(oldFingerprint != newFingerprint, "Source labels did not invalidate old indexed metadata")
        let migrationStore = try SpotlightProjectionStore(url: root.appendingPathComponent("metadata-update.sqlite"))
        try await migrationStore.stage([old]); try await migrationStore.acknowledge([old])
        let migrationSink = RecordingIndex()
        let migrationIndexer = SpotlightCatalogIndexer(sink: migrationSink, store: migrationStore, batchSize: 2)
        let metadataUpdate = try await migrationIndexer.reconcile(.init(backend: .otzaria, items: [one]))
        try require(metadataUpdate.indexed == 1 && metadataUpdate.deleted == 0,
                    "Previously indexed metadata was not updated under the same item ID")
        passed.append("old-preview-cache-decodes-and-reindexes-source-label")

        for item in initial.items {
            try require(SpotlightLibraryIdentity(searchableIdentifier: item.id) == item.identity, "Identity failed round trip")
        }
        try require(SpotlightLibraryIdentity(searchableIdentifier: "maktabah.library.v1.invalid$") == nil, "Invalid base64 accepted")
        try require(SpotlightLibraryIdentity(searchableIdentifier: "other.library.one") == nil, "Foreign identity accepted")
        let delimiters = TextLocator(backend: .sefaria, workKey: "A|B/אב+? 😀", position: .canonicalRef("A|B/אב+? 😀"))
        let unusual = SpotlightLibraryIdentity.work(delimiters)
        try require(SpotlightLibraryIdentity(searchableIdentifier: unusual.searchableIdentifier) == unusual, "Unicode/delimiter identity failed")
        passed.append("strict-identifiers-and-unicode")

        let nested = [category("a", children: [category("shared", children: [])]),
                      category("b", children: [category("shared", children: [])])]
        let branches = try SpotlightCatalogProjection.make(backend: .otzaria, roots: nested)
        try require(branches.items.count == 4 && Set(branches.items.map(\.id)).count == 4, "Same category ID across parents collided")
        passed.append("category-full-path-identity")

        let other = try SpotlightCatalogProjection.make(backend: .sefaria, roots: [work("one", backend: .sefaria)])
        try require(other.items.first?.id != one.id, "Sources collided")
        do {
            _ = try SpotlightCatalogProjection.make(backend: .otzaria, roots: [work("one", backend: .sefaria)])
            throw Failure.assertion("Mixed-source snapshot accepted")
        } catch SpotlightLibraryError.inconsistentSource { }
        passed.append("backend-isolation")

        do {
            _ = try SpotlightCatalogProjection.make(backend: .otzaria, roots: tree, maximumNodes: 2)
            throw Failure.assertion("Incomplete snapshot was accepted")
        } catch SpotlightLibraryError.catalogLimitExceeded { }
        do {
            _ = try SpotlightCatalogProjection.make(backend: .otzaria, roots: nested, maximumDepth: 1)
            throw Failure.assertion("Depth limit did not fail closed")
        } catch SpotlightLibraryError.catalogLimitExceeded { }
        passed.append("incomplete-snapshots-cannot-authorize-removal")

        let many = try SpotlightCatalogProjection.make(backend: .otzaria,
            roots: [category("many", children: (0..<60).map { work("n\($0)") })])
        let group = try unwrap(many.items.first { $0.identity.kind == .category })
        try require(group.children.count == 24 && group.childCount == 60, "Category preview budget lost total")
        try require(many.items.count == 61, "Preview cap incorrectly truncated indexing")
        passed.append("preview-is-bounded-with-complete-index")

        let store = try SpotlightProjectionStore(url: root.appendingPathComponent("catalog.sqlite"))
        let sink = RecordingIndex()
        let indexer = SpotlightCatalogIndexer(sink: sink, store: store, batchSize: 2)
        let first = try await indexer.reconcile(initial)
        try require(first.indexed == 4 && first.deleted == 0, "Initial batch count incorrect")
        let recorded = await sink.snapshot()
        try require(recorded.1 == [2, 2], "Batch limit exceeded")
        let reader = try SpotlightProjectionStore(url: root.appendingPathComponent("catalog.sqlite"), readOnly: true)
        let preview = try await reader.item(identifier: one.id)
        try require(preview == one, "Cold separate-connection preview lookup failed")
        passed.append("bounded-index-and-cold-readonly-preview-cache")

        let unchanged = try await indexer.reconcile(initial)
        try require(unchanged.indexed == 0 && unchanged.unchanged == 4, "Unchanged catalog rewritten")
        let localized = try await indexer.reconcile(english)
        try require(localized.indexed == 4 && localized.deleted == 0, "Localized metadata did not update same identities")
        passed.append("incremental-noop-and-metadata-refresh")

        _ = try await indexer.reconcile(other)
        let reduced = try SpotlightCatalogProjection.make(backend: .otzaria, roots: [work("one")], localeIdentifier: "en")
        let removal = try await indexer.reconcile(reduced)
        try require(removal.deleted == 3, "Deleted catalog entries stayed indexed")
        let removedPreview = try await reader.item(identifier: group.id)
        let originalCategory = try await reader.item(identifier: initial.items.first { $0.identity.kind == .category }!.id)
        try require(removedPreview == nil && originalCategory == nil, "Removed item remained in preview cache")
        let finalItems = await sink.snapshot().0
        try require(finalItems.count == 2 && finalItems[other.items[0].id] != nil, "Removal crossed backend boundary")
        passed.append("deletion-reconciles-and-preserves-other-sources")

        let forced = try await indexer.reconcile(reduced, force: true)
        try require(forced.indexed == 1, "System reindex request ignored durable unchanged marker")
        passed.append("system-purge-force-reindex")

        try await indexer.invalidateAcknowledgements(backend: .otzaria)
        let purged = try await store.indexedFingerprints(backend: .otzaria)
        try require(purged.values.allSatisfy(\.isEmpty), "System purge was not durably recorded")
        let recovered = try await indexer.reconcile(reduced)
        try require(recovered.indexed == 1, "Ordinary refresh skipped pending system reindex after offline source")
        let otherMarkers = try await store.indexedFingerprints(backend: .sefaria)
        try require(otherMarkers.values.allSatisfy { !$0.isEmpty }, "Purge cleared another backend checkpoint")
        passed.append("system-reindex-survives-unavailable-source")

        let retryStore = try SpotlightProjectionStore(url: root.appendingPathComponent("retry.sqlite"))
        let retrySink = RecordingIndex()
        await retrySink.fail(on: 2)
        let retryIndexer = SpotlightCatalogIndexer(sink: retrySink, store: retryStore, batchSize: 2)
        do { _ = try await retryIndexer.reconcile(initial); throw Failure.assertion("Injected indexing failure was swallowed") }
        catch Failure.injected { }
        let before = try await retryStore.indexedFingerprints(backend: .otzaria)
        try require(before.values.filter { !$0.isEmpty }.count == 2, "Failed batch was acknowledged")
        await retrySink.fail(on: nil)
        let resumed = try await retryIndexer.reconcile(initial)
        try require(resumed.indexed == 2 && resumed.unchanged == 2, "Retry lost completed checkpoint or skipped pending batch")
        passed.append("failed-batch-resume-is-idempotent")

        async let concurrentOne = retryIndexer.reconcile(english, force: true)
        async let concurrentTwo = retryIndexer.reconcile(other, force: true)
        _ = try await (concurrentOne, concurrentTwo)
        let concurrency = await retrySink.snapshot().3
        try require(concurrency == 1, "Reentrant actor overlapped OS mutation batches")
        passed.append("concurrent-submissions-serialize-os-writes")

        let encoded = try JSONSerialization.data(withJSONObject: ["passed": passed, "count": passed.count,
            "scope": "Actual source models, projector, SQLite cache and reconciliation; recording OS sink. No system UI claim."], options: [.sortedKeys])
        print(String(decoding: encoded, as: UTF8.self))
    }

    private static func unwrap<T>(_ value: T?) throws -> T {
        guard let value else { throw Failure.assertion("Missing fixture") }
        return value
    }
}
