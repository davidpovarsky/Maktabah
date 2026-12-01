// Focused source controls only. All book/catalog/provider values below are
// explicitly synthetic. These are not corpus, AppIntents, SQLite or native proof.
// Actual facade methods, identity mapper, normalizer, models and Core guards are
// compiled by run_controls.py. Only the declared external owner boundaries vary.
import Foundation
import OtzariaActionCore

struct FixtureFailure: Error, CustomStringConvertible {
    let description: String
    init(_ value: String) { description = value }
}
func require(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw FixtureFailure(message) }
}
struct BooksData: Sendable {
    let id: Int
    let backendLocator: TextLocator?
}
final class OtzariaMaktabahBridge: @unchecked Sendable {
    static let shared = OtzariaMaktabahBridge()
    private let lock = NSLock()
    private var books: [String: BooksData] = [:]
    private var requests: [(String, Int)] = []
    private var generation: UInt64 = 1
    private var mutateAt: Int?
    private var cancelAt: Int?
    let databasePath: String? = "/synthetic-original-owner/seforim.db"
    func reset(canonical: Bool = true) {
        lock.withLock {
            generation = 1; requests = []; mutateAt = nil; cancelAt = nil
            let a = BooksData(id: 1, backendLocator: .init(backend: .otzaria,
                workKey: canonical ? Fixtures.sourceKey : "book:1", position: .legacyLine(0)))
            let b = BooksData(id: 2, backendLocator: .init(backend: .otzaria,
                workKey: canonical ? Fixtures.targetKey : "book:2", position: .legacyLine(0)))
            books = ["book:1": a, "book:2": b]
            books[a.backendLocator!.workKey] = a
            books[b.backendLocator!.workKey] = b
        }
    }
    func set(_ key: String, _ value: BooksData?) {
        lock.withLock { books[key] = value }
    }
    func changeGeneration(onLookup count: Int) { lock.withLock { mutateAt = count } }
    func cancelCurrentLookup(onLookup count: Int) { lock.withLock { cancelAt = count } }
    func generationSnapshot() -> UInt64 { lock.withLock { generation } }
    func resolveBook(stableKey: String, expectedBookId: Int) throws -> BooksData? {
        lock.withLock {
            requests.append((stableKey, expectedBookId))
            let value = books[stableKey]
            if mutateAt == requests.count { generation += 1 }
            if cancelAt == requests.count { withUnsafeCurrentTask { $0?.cancel() } }
            return value
        }
    }
    var calls: [(String, Int)] { lock.withLock { requests } }
}
final class OtzariaDatabaseAccessController: Sendable {
    struct SelectionObservation: Equatable, Sendable { let url: URL?; let revision: UInt64 }
    static let shared = OtzariaDatabaseAccessController()
    func selectionObservation() -> SelectionObservation {
        .init(url: URL(fileURLWithPath: "/synthetic-original-owner/seforim.db"), revision: 1)
    }
}
enum OtzariaDataProfileRegistry { static let activeProfileID = "synthetic-source-control" }

// Reader destination and classification are explicit declarations, not subjects
// of these controls. Their original behavior is not claimed by this executable.
enum ReaderDestinationResolver {
    static func resolve(locator: TextLocator) -> LibraryReaderDestination {
        .init(sectionLocator: locator, focusLocator: nil)
    }
}
enum OtzariaRelationshipClassifier {
    enum Kind { case commentary, other }
    struct Classification { let relationshipKind: Kind }
    static func classify(category: String, type: String) -> Classification {
        .init(relationshipKind: category == "Commentary" ? .commentary : .other)
    }
}
@MainActor final class BackendCoordinator {
    var backend: BackendID = .otzaria
    var generation: UInt64 = 1
    var keys = [Fixtures.sourceKey, Fixtures.targetKey]
    var originalLinks: [LibraryRelatedSource] = [Fixtures.link()]
    var linkInputs: [TextLocator] = []
    var changeGenerationAfterCatalog = false
    func catalog(for backend: BackendID) async throws -> [LibraryCatalogNode] {
        let values = keys.map { key -> LibraryCatalogNode in
            let position: TextPosition = backend == .otzaria ? .legacyLine(0) : .canonicalRef(key)
            let locator = TextLocator(backend: backend, workKey: key, position: position)
            let work = LibraryWork(locator: locator, title: key, heTitle: nil, categories: [], description: nil)
            return .init(id: locator.persistenceKey, kind: .work, title: key, heTitle: nil, work: work, children: [])
        }
        return values
    }
    func normalize(_ value: String) async throws -> TextLocator {
        if backend == .otzaria { return try await OriginalOtzariaNormalizer().normalizedLocator(for: value) }
        return .init(backend: backend, workKey: "Genesis", position: .canonicalRef(value))
    }
    func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode] {
        [.init(locator: .init(backend: backend, workKey: work.locator.workKey,
            position: .legacyLine(1182)), title: "פרק מקורי", children: [])]
    }
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        .init(locator: locator, displayRef: locator.persistenceKey, heRef: nil,
            segments: [.init(locator: locator, heRef: nil, primaryText: "synthetic source control", translation: nil)],
            previous: nil, next: nil, versions: [], links: [], origin: .offline)
    }
    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] {
        linkInputs.append(locator)
        if backend == .otzaria {
            guard locator.workKey == "book:1", locator.position == .legacyLine(1182) else {
                throw LibraryBackendError.invalidLocator
            }
        }
        return originalLinks
    }
}
enum Fixtures {
    static let sourceKey = "fixture/מקור.txt"
    static let targetKey = "fixture/מפרש.txt"
    static func link(key: String = "book:2", line: Int = 31, backend: BackendID = .otzaria) -> LibraryRelatedSource {
        .init(locator: .init(backend: backend, workKey: key,
                position: backend == .otzaria ? .legacyLine(line) : .canonicalRef(key + " 1:1")),
            displayRef: "Original provider title", heRef: "מפרש", category: "Commentary",
            type: "Commentary", collectiveTitle: "Original commentator", heCollectiveTitle: nil,
            primaryText: nil, translation: nil, versionTitle: nil, heVersionTitle: nil, license: nil)
    }
    @MainActor static func invocation(_ coordinator: BackendCoordinator) -> ActionPortInvocation {
        .init(requestId: UUID(), snapshot: .init(
            backend: ActionAppIdentityBridge.actionBackend(coordinator.backend),
            generation: coordinator.generation, rpcEpoch: nil),
            deadlineUptimeNanoseconds: DispatchTime.now().uptimeNanoseconds + 20_000_000_000)
    }
    static func reference(_ key: String = sourceKey, line: Int64 = 1182) -> ActionTextRef {
        .init(backend: .otzaria, workKey: key, position: .legacyLine(line))
    }
    @MainActor static func unique(_ facade: ActionBackendCoordinatorFacade,
                                  _ coordinator: BackendCoordinator,
                                  text: String? = "1|1182", work: String? = nil,
                                  section: String? = nil) async throws -> ActionTextRef {
        let result = try await facade.referenceCandidates(.init(backend: .otzaria, text: text,
            workRef: work.map { .init(backend: .otzaria, workKey: $0) }, section: section),
            invocation: invocation(coordinator))
        guard case .unique(let value) = result else { throw FixtureFailure("original reference did not resolve uniquely: \(result)") }
        return value
    }
    @MainActor static func rejects(_ operation: @MainActor () async throws -> Void) async throws {
        do { try await operation() } catch { return }
        throw FixtureFailure("invalid original identity was accepted")
    }
}
@main struct Controls {
    @MainActor static func main() async {
        let tests: [(String, @MainActor () async throws -> Void)] = [
            ("numeric_reference_maps_to_original_catalog_path", {
                let c = BackendCoordinator(); let f = ActionBackendCoordinatorFacade(c)
                let result = try await Fixtures.unique(f, c)
                try require(result == Fixtures.reference(), "original canonical work/line was not preserved")
                let calls = OtzariaMaktabahBridge.shared.calls
                try require(calls.map(\.0) == ["book:1", Fixtures.sourceKey], "missing independent original-key round-trip")
                try require(calls.allSatisfy { $0.1 == 0 }, "positive expected-ID fallback used")
            }),
            ("work_scoped_numeric_reference_uses_original_id", {
                let c = BackendCoordinator(); let f = ActionBackendCoordinatorFacade(c)
                let result = try await Fixtures.unique(f, c, text: nil, work: Fixtures.sourceKey, section: "1182")
                try require(result == Fixtures.reference(), "stable work-scoped reference did not retain original line")
            }),
            ("named_toc_stable_work_preserves_original_source_entry", {
                let c = BackendCoordinator(); let f = ActionBackendCoordinatorFacade(c)
                let result = try await Fixtures.unique(f, c, text: nil, work: Fixtures.sourceKey, section: "פרק מקורי")
                try require(result == Fixtures.reference(), "original TOC identity was lost")
            }),
            ("related_uses_original_numeric_input_and_canonical_target", {
                let c = BackendCoordinator(); let f = ActionBackendCoordinatorFacade(c)
                let result = try await f.relatedSources(for: Fixtures.reference(), invocation: Fixtures.invocation(c))
                try require(c.linkInputs == [.init(backend: .otzaria, workKey: "book:1", position: .legacyLine(1182))],
                            "original relationships provider did not receive its actual numeric identity")
                try require(result.count == 1 && result[0].locator == Fixtures.reference(Fixtures.targetKey, line: 31),
                            "original related target key/line changed")
                try require(result[0].displayRef == "Original provider title", "original metadata changed")
            }),
            ("commentary_uses_same_original_identity_join", {
                let c = BackendCoordinator(); let f = ActionBackendCoordinatorFacade(c)
                let result = try await f.commentaryLinks(for: Fixtures.reference(), invocation: Fixtures.invocation(c))
                try require(c.linkInputs.first?.workKey == "book:1", "commentary input was not owner-resolved")
                try require(result.count == 1 &&
                    result[0].destination.sectionLocator == Fixtures.reference(Fixtures.targetKey, line: 31),
                    "commentary target was not the current original catalog identity")
                try require(result[0].baseLocator == Fixtures.reference(), "original base identity changed")
            }),
            ("missing_original_numeric_source_returns_not_found_value", {
                OtzariaMaktabahBridge.shared.set("book:1", nil)
                let c = BackendCoordinator(); let f = ActionBackendCoordinatorFacade(c)
                let value = try await f.referenceCandidates(.init(backend: .otzaria, text: "1|1182"),
                    invocation: Fixtures.invocation(c))
                guard case .notFound = value else { throw FixtureFailure("missing source bypassed original resolver absence semantics") }
            }),
            ("missing_contextual_original_source_returns_not_found_value", {
                OtzariaMaktabahBridge.shared.set(Fixtures.sourceKey, nil)
                let c = BackendCoordinator(); let f = ActionBackendCoordinatorFacade(c)
                let value = try await f.referenceCandidates(.init(backend: .otzaria,
                    workRef: .init(backend: .otzaria, workKey: Fixtures.sourceKey), section: "1182"),
                    invocation: Fixtures.invocation(c))
                guard case .notFound = value else { throw FixtureFailure("missing contextual source did not preserve absence") }
            }),
            ("missing_original_source_cannot_hide_changed_database", {
                OtzariaMaktabahBridge.shared.set("book:1", nil)
                OtzariaMaktabahBridge.shared.changeGeneration(onLookup: 1)
                let c = BackendCoordinator(); let f = ActionBackendCoordinatorFacade(c)
                do {
                    _ = try await f.referenceCandidates(.init(backend: .otzaria, text: "1|1182"),
                        invocation: Fixtures.invocation(c))
                } catch ActionPortError.staleState { return }
                throw FixtureFailure("missing source masked an actual database generation change")
            }),
            ("missing_original_source_cannot_hide_cancelled_lookup", {
                OtzariaMaktabahBridge.shared.set("book:1", nil)
                OtzariaMaktabahBridge.shared.cancelCurrentLookup(onLookup: 1)
                let c = BackendCoordinator(); let f = ActionBackendCoordinatorFacade(c)
                do {
                    _ = try await f.referenceCandidates(.init(backend: .otzaria, text: "1|1182"),
                        invocation: Fixtures.invocation(c))
                } catch is CancellationError { return }
                throw FixtureFailure("missing source masked cancellation")
            }),
            ("canonical_round_trip_to_different_book_fails", {
                OtzariaMaktabahBridge.shared.set(Fixtures.sourceKey,
                    BooksData(id: 99, backendLocator: .init(backend: .otzaria, workKey: Fixtures.sourceKey, position: .legacyLine(0))))
                let c = BackendCoordinator(); let f = ActionBackendCoordinatorFacade(c)
                try await Fixtures.rejects { _ = try await Fixtures.unique(f, c) }
            }),
            ("lookup_source_revision_change_fails", {
                OtzariaMaktabahBridge.shared.changeGeneration(onLookup: 2)
                let c = BackendCoordinator(); let f = ActionBackendCoordinatorFacade(c)
                do { _ = try await Fixtures.unique(f, c) }
                catch ActionPortError.staleState { return }
                throw FixtureFailure("changed original DB generation was not rejected as stale")
            }),
            ("original_target_outside_catalog_fails", {
                let c = BackendCoordinator(); c.keys = [Fixtures.sourceKey]
                let f = ActionBackendCoordinatorFacade(c)
                try await Fixtures.rejects {
                    _ = try await f.relatedSources(for: Fixtures.reference(), invocation: Fixtures.invocation(c))
                }
            }),
            ("repeated_target_keeps_lines_without_repeated_book_queries", {
                let c = BackendCoordinator(); c.originalLinks = [Fixtures.link(line: 31), Fixtures.link(line: 32)]
                let f = ActionBackendCoordinatorFacade(c)
                let result = try await f.relatedSources(for: Fixtures.reference(), invocation: Fixtures.invocation(c))
                try require(result.map(\.locator) == [Fixtures.reference(Fixtures.targetKey, line: 31),
                    Fixtures.reference(Fixtures.targetKey, line: 32)], "target occurrence identities changed")
                let calls = OtzariaMaktabahBridge.shared.calls
                try require(calls.filter { $0.0 == "book:2" }.count == 1 &&
                    calls.filter { $0.0 == Fixtures.targetKey }.count == 1, "repeated target restarted original lookup")
            }),
            ("original_numeric_catalog_fallback_still_resolves", {
                OtzariaMaktabahBridge.shared.reset(canonical: false)
                let c = BackendCoordinator(); c.keys = ["book:1", "book:2"]
                let f = ActionBackendCoordinatorFacade(c)
                let result = try await Fixtures.unique(f, c)
                try require(result == Fixtures.reference("book:1"), "genuine no-path original fallback changed")
            }),
            ("non_otzaria_reference_and_related_do_not_lookup_otzaria", {
                let c = BackendCoordinator(); c.backend = .sefaria; c.keys = ["Genesis", "Rashi on Genesis"]
                c.originalLinks = [Fixtures.link(key: "Rashi on Genesis", backend: .sefaria)]
                let f = ActionBackendCoordinatorFacade(c)
                let invocation = Fixtures.invocation(c)
                let resolved = try await f.referenceCandidates(.init(backend: .sefaria, text: "Genesis 1:1"),
                    invocation: invocation)
                guard case .unique(let source) = resolved else { throw FixtureFailure("other backend reference changed") }
                let related = try await f.relatedSources(for: source, invocation: invocation)
                try require(related.count == 1 && related[0].locator.workKey == "Rashi on Genesis",
                            "other backend target changed")
                try require(OtzariaMaktabahBridge.shared.calls.isEmpty, "foreign backend used Otzaria lookup")
            })
        ]
        var rows: [[String: String]] = []
        for (name, operation) in tests {
            OtzariaMaktabahBridge.shared.reset()
            do { try await operation(); rows.append(["name": name, "status": "PASS"]) }
            catch { rows.append(["name": name, "status": "FAIL", "error": String(describing: error)]) }
        }
        let failed = rows.filter { $0["status"] == "FAIL" }.count
        let result: [String: Any] = ["scope": "synthetic source controls; no original DB/provider/native execution",
            "count": rows.count, "passed": rows.count - failed, "failed": failed, "tests": rows]
        let data = try! JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: data, as: UTF8.self))
        if failed > 0 { exit(1) }
    }
}
