// New public-identity source controls. All rows, content and callbacks here are
// synthetic. Actual facade, live identity proof, Core resolver, mapper and shared
// window bodies execute unchanged; no original DB, native provider or Apple job.
import Foundation
import OtzariaActionCore

struct FixtureFailure: Error, CustomStringConvertible {
    let description: String
    init(_ value: String) { description = value }
}
func demand(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    if !condition() { throw FixtureFailure(message) }
}

final class FixtureSource: @unchecked Sendable {
    static let shared = FixtureSource()
    private let lock = NSLock()
    private var generation: UInt64 = 1
    private var revision: UInt64 = 1
    private var profile = "synthetic-profile"
    private var path = "/synthetic-boundary/seforim.db"
    func reset() { lock.withLock { generation = 1; revision = 1; profile = "synthetic-profile"; path = "/synthetic-boundary/seforim.db" } }
    var state: (UInt64, UInt64, String, String) { lock.withLock { (generation, revision, profile, path) } }
    func mutate(_ kind: String) {
        lock.withLock {
            switch kind {
            case "generation": generation += 1
            case "selection": revision += 1
            case "profile": profile += "-changed"
            case "path": path += "-changed"
            default: preconditionFailure("Unknown fixture mutation")
            }
        }
    }
}
struct BooksData: Sendable {
    let id: Int
    let backendLocator: TextLocator?
}
final class OtzariaMaktabahBridge: @unchecked Sendable {
    static let shared = OtzariaMaktabahBridge()
    private let lock = NSLock()
    private var rows: [BooksData] = []
    private var responses: [String: BooksData] = [:]
    private var omitted = Set<String>()
    private var lookupCount = 0
    private var bulkCount = 0
    private var arguments: [(String, Int)] = []
    private var lookupHook: (@Sendable (Int) throws -> Void)?
    private var bulkHook: (@Sendable () throws -> Void)?
    var databasePath: String? { FixtureSource.shared.state.3 }
    func generationSnapshot() -> UInt64 { FixtureSource.shared.state.0 }
    func reset(rows: [BooksData] = Fixtures.books()) {
        lock.withLock {
            self.rows = rows; responses = [:]; omitted = []
            lookupCount = 0; bulkCount = 0; arguments = []; lookupHook = nil; bulkHook = nil
            for row in rows {
                responses["book:\(row.id)"] = row
                if let key = row.backendLocator?.workKey { responses[key] = row }
            }
        }
    }
    func replaceBulk(_ value: [BooksData]) { lock.withLock { rows = value } }
    func replaceResponse(_ key: String, row: BooksData?) {
        lock.withLock {
            if let row { responses[key] = row; omitted.remove(key) }
            else { responses[key] = nil; omitted.insert(key) }
        }
    }
    func onLookup(_ hook: @escaping @Sendable (Int) throws -> Void) { lock.withLock { lookupHook = hook } }
    func onBulk(_ hook: @escaping @Sendable () throws -> Void) { lock.withLock { bulkHook = hook } }
    func resolveBook(stableKey: String, expectedBookId: Int) throws -> BooksData? {
        let captured = lock.withLock { () -> (Int, BooksData?, (@Sendable (Int) throws -> Void)?) in
            lookupCount += 1; arguments.append((stableKey, expectedBookId))
            return (lookupCount, omitted.contains(stableKey) ? nil : responses[stableKey], lookupHook)
        }
        try captured.2?(captured.0)
        return captured.1
    }
    func fetchAllBooks() throws -> [BooksData] {
        let captured = lock.withLock { () -> ([BooksData], (@Sendable () throws -> Void)?) in
            bulkCount += 1
            return (rows, bulkHook)
        }
        try captured.1?()
        return captured.0
    }
    var calls: [(String, Int)] { lock.withLock { arguments } }
    var bulkCalls: Int { lock.withLock { bulkCount } }
}
final class OtzariaDatabaseAccessController: Sendable {
    struct SelectionObservation: Sendable, Equatable { let url: URL?; let revision: UInt64 }
    static let shared = OtzariaDatabaseAccessController()
    func selectionObservation() -> SelectionObservation {
        let state = FixtureSource.shared.state
        return .init(url: URL(fileURLWithPath: state.3), revision: state.1)
    }
}
enum OtzariaDataProfileRegistry {
    static var activeProfileID: String { FixtureSource.shared.state.2 }
}

// Only unused platform declarations. A control must not accidentally execute
// these alternate HTML/Sefaria branches and mistake them for original behavior.
extension String {
    var otsariaPlainText: String { preconditionFailure("Unused HTML boundary") }
}
enum SefariaRef {
    static func canonicalInput(_ value: String) -> String { preconditionFailure("Unused Sefaria destination boundary") }
    static func sectionAncestors(of value: String) -> [String] { preconditionFailure("Unused Sefaria destination boundary") }
}
typealias OfflinePackage = ActionOfflinePackage
typealias OfflineUpdateSummary = ActionOfflinePackageUpdates
final class FixtureOfflineProvider: Sendable {
    func packages(forceRefresh: Bool) async throws -> [OfflinePackage] { throw ActionPortError.notSupported }
    func installedPackageIDs() async -> [String] { [] }
    func availableUpdates() async throws -> OfflineUpdateSummary { throw ActionPortError.notSupported }
}
final class FixtureOfflineWorkProvider: Sendable {
    func installedWorkKeys() async -> [String] { [] }
}

@MainActor final class BackendCoordinator {
    struct ResourceWitness: Equatable, Sendable {
        let databaseGeneration: UInt64
        let searchRevision: UInt64
        let profileID: String
        let databasePath: String?
        let searchFingerprint: String?
        let databaseSelectionRevision: UInt64
    }
    var activeBackendID: BackendID = .otzaria
    var generation: UInt64 = 1
    var capabilities: BackendCapabilities = [.catalog, .reading, .navigation, .search, .authors, .links, .versions]
    var sourceWorks = Fixtures.works()
    var catalogCalls = 0
    var sectionInputs: [TextLocator] = []
    var tocInputs: [LibraryWork] = []
    var searchInputs: [LibrarySearchRequest] = []
    var linkInputs: [TextLocator] = []
    var catalogHook: (() throws -> Void)?
    var sectionHook: (() throws -> Void)?
    var transformSection: ((LibraryTextSection) -> LibraryTextSection)?
    var related = [Fixtures.related()]
    var searchHitLocators = [Fixtures.locator(1, line: 1182)]
    var tocOverride: [LibraryTOCNode]?
    private var observed: ResourceWitness?
    func observeResourceWitness(_ value: ResourceWitness, for backend: BackendID) {
        if let observed, observed != value { generation += 1 }
        observed = value
    }
    func catalog(for backend: BackendID) async throws -> [LibraryCatalogNode] {
        catalogCalls += 1
        try catalogHook?()
        return sourceWorks.map { .init(id: $0.id, kind: .work, title: $0.title,
                                      heTitle: $0.heTitle, work: $0, children: []) }
    }
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        sectionInputs.append(locator)
        try sectionHook?()
        let result: LibraryTextSection
        if activeBackendID == .otzaria {
            let id = locator.workKey == Fixtures.key(2) || locator.workKey == "book:2" ? 2 : 1
            result = OtzariaInspectorDocumentMapper.section(from: Fixtures.unit(id),
                previousStartLineIndex: 1100, nextStartLineIndex: 1300)
        } else {
            let sectionLocator = TextLocator(backend: activeBackendID, workKey: "Genesis", position: .canonicalRef("Genesis 1"))
            let segment = LibraryTextSegment(locator: .init(backend: activeBackendID, workKey: "Genesis",
                position: .canonicalRef("Genesis 1:1")), heRef: "בראשית א:א", primaryText: "synthetic legacy source", translation: nil)
            result = .init(locator: sectionLocator, displayRef: "Genesis 1", heRef: nil, segments: [segment],
                           previous: nil, next: nil, versions: [], links: [], origin: .remote)
        }
        return transformSection?(result) ?? result
    }
    func normalize(_ value: String) async throws -> TextLocator {
        if activeBackendID == .otzaria { return try await OriginalOtzariaNormalizer().normalizedLocator(for: value) }
        return .init(backend: activeBackendID, workKey: "Genesis", position: .canonicalRef(value))
    }
    func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode] {
        tocInputs.append(work)
        return tocOverride ?? [
            .init(locator: .init(backend: work.locator.backend, workKey: work.locator.workKey, position: .legacyLine(1181)),
                  title: "פרק מקור", children: [
                    .init(locator: .init(backend: work.locator.backend, workKey: work.locator.workKey, position: .legacyLine(1182)),
                          title: "סעיף מקור", children: [])])]
    }
    func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem] {
        let nodes = try await tableOfContents(for: work)
        return nodes.map { .init(locator: $0.locator, title: $0.title, index: 0) }
    }
    func navigationStructures(for work: LibraryWork) async throws -> [LibraryNavigationStructure] {
        [.init(id: "default", title: "מקור", nodes: try await tableOfContents(for: work))]
    }
    func versions(for key: String) async throws -> [TextVersionMetadata] { [] }
    func search(_ request: LibrarySearchRequest) async throws -> LibrarySearchPage {
        searchInputs.append(request)
        let hits = searchHitLocators.map {
            LibrarySearchHit(locator: $0, displayRef: "מקור", heRef: "מקור", snippet: "synthetic search source", score: 0.75,
                             versionTitle: "original version", language: "he")
        }
        return .init(hits: hits, total: hits.count, nextOffset: nil,
                     sourceEvidence: .init(backend: activeBackendID, rawHitCount: hits.count, allRowsMapped: true, totalRelation: "eq"))
    }
    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] { linkInputs.append(locator); return related }
    func related(to locator: TextLocator) async throws -> [TextLocator] { related.map(\.locator) }
    func topics(for locator: TextLocator) async throws -> [LibraryRelatedTopic] { [] }
    func authors() async throws -> [LibraryAuthor] { [] }
    func offlineProvider() -> FixtureOfflineProvider? { nil }
    func offlineWorkProvider() -> FixtureOfflineWorkProvider? { nil }
}

enum Fixtures {
    static func key(_ id: Int) -> String { "synthetic-private/ספר-\(id).txt" }
    static func books(_ count: Int = 2) -> [BooksData] {
        (1...count).map { .init(id: $0, backendLocator: .init(backend: .otzaria, workKey: key($0), position: .legacyLine(0))) }
    }
    static func works(_ count: Int = 2) -> [LibraryWork] {
        (1...count).map { LibraryWork(locator: .init(backend: .otzaria, workKey: key($0), position: .legacyLine(0)),
            title: "מקור \($0)", heTitle: "ספר \($0)", categories: ["מקורות"], description: "synthetic source metadata") }
    }
    static func locator(_ id: Int = 1, line: Int = 1182, key: String? = nil, backend: BackendID = .otzaria) -> TextLocator {
        .init(backend: backend, workKey: key ?? "book:\(id)", position: .legacyLine(line))
    }
    static func ref(_ id: Int = 1, line: Int64 = 1182) -> ActionTextRef {
        .init(backend: .otzaria, workKey: "book:\(id)", position: .legacyLine(line))
    }
    static func unit(_ id: Int = 1) -> OtzariaReadingUnit {
        let lines = [1181, 1182, 1183]
        let anchors = lines.map { line in OtzariaLineAnchor(id: line, bookId: id, lineIndex: line, heRef: "מקור \(line)",
            text: "טקסט מקור סינתטי \(line) — <b>נשמר בדיוק</b>", range: NSRange(location: 0, length: 0)) }
        return .init(id: "synthetic-unit-\(id)", bookId: id, tocEntryId: 39, title: "פרק מקור", level: 1,
            startLineIndex: 1181, endLineIndex: 1183, sourceLineIndices: lines, lineAnchors: anchors,
            html: "unused", plainText: "unused", heRef: "מקור")
    }
    static func related() -> LibraryRelatedSource {
        .init(locator: locator(2, line: 1182), displayRef: "מפרש מקורי", heRef: "מפרש", category: "Commentary",
              type: "Commentary", collectiveTitle: "מפרש", heCollectiveTitle: "מפרש",
              primaryText: nil, translation: nil, versionTitle: nil, heVersionTitle: nil, license: nil)
    }
    @MainActor static func reset() -> BackendCoordinator {
        FixtureSource.shared.reset(); OtzariaMaktabahBridge.shared.reset()
        return BackendCoordinator()
    }
    @MainActor static func invocation(_ facade: ActionBackendCoordinatorFacade, expired: Bool = false) async throws -> ActionPortInvocation {
        .init(requestId: UUID(), snapshot: try await facade.snapshot(),
            deadlineUptimeNanoseconds: expired ? 0 : DispatchTime.now().uptimeNanoseconds + 30_000_000_000)
    }
    @MainActor static func rejects(_ operation: () async throws -> Void, error expected: ActionPortError? = nil) async throws {
        do { try await operation() }
        catch let error as ActionPortError {
            if let expected { try demand(error == expected, "wrong error \(error), expected \(expected)") }
            return
        } catch {
            if expected != nil { throw error }
            return
        }
        throw FixtureFailure("Rejected source was accepted")
    }
    static func replace(_ source: LibraryTextSection, locator: TextLocator? = nil,
                        segments: [LibraryTextSegment]? = nil, previous: TextLocator? = nil,
                        next: TextLocator? = nil) -> LibraryTextSection {
        .init(locator: locator ?? source.locator, displayRef: source.displayRef, heRef: source.heRef,
              segments: segments ?? source.segments, previous: previous ?? source.previous, next: next ?? source.next,
              versions: source.versions, links: source.links, origin: source.origin)
    }
}


struct ControlOutcome: Codable {
    let name: String
    let status: String
    let detail: String?
}
@MainActor struct ControlCase {
    let name: String
    let body: @MainActor () async throws -> Void
}
@MainActor @main struct PublicIdentityControls {
    static func main() async {
        var cases: [ControlCase] = []
        func add(_ name: String, _ body: @escaping @MainActor () async throws -> Void) {
            cases.append(.init(name: name, body: body))
        }
        add("real_Core_public_resolver_returns_numeric_identity") {
            let c = Fixtures.reset(), f = makeFixtureFacade(c)
            let invocation = try await Fixtures.invocation(f)
            let resolver = CatalogActionResolver(data: f, state: f)
            let work = try await resolver.resolveWork(.init(backend: .otzaria, query: "מקור 1"), invocation: invocation)
            try demand(work == .unique(.init(backend: .otzaria, workKey: "book:1")), "Core work identity is not public")
            let resolved = try await resolver.resolveReference(.init(backend: .otzaria, text: "1|1182"), invocation: invocation)
            try demand(resolved == .unique(Fixtures.ref()), "Core reference is not numeric")
            try demand(!c.sectionInputs.isEmpty && c.sectionInputs.allSatisfy { $0.workKey == Fixtures.key(1) }, "Original provider did not receive canonical key")
            let calls = OtzariaMaktabahBridge.shared.calls
            try demand(calls.contains { $0.0 == "book:1" } && calls.contains { $0.0 == Fixtures.key(1) }, "Original identity calls not executed")
            try demand(calls.allSatisfy { $0.1 == 0 }, "Caller-supplied positive ID fallback used")
        }
        add("real_Core_contextual_TOC_resolution_uses_public_locator") {
            let c = Fixtures.reset(), f = makeFixtureFacade(c)
            let invocation = try await Fixtures.invocation(f)
            let result = try await CatalogActionResolver(data: f, state: f).resolveReference(
                .init(backend: .otzaria, workRef: .init(backend: .otzaria, workKey: "book:1"), section: "סעיף מקור"),
                invocation: invocation)
            try demand(result == .unique(Fixtures.ref()), "Original TOC candidate did not survive public Core")
            try demand(c.tocInputs.allSatisfy { $0.locator.workKey == Fixtures.key(1) }, "TOC input leaked public key to canonical provider")
        }
        add("real_Core_missing_reference_preserves_notFound_value") {
            let c = Fixtures.reset(), f = makeFixtureFacade(c)
            let invocation = try await Fixtures.invocation(f)
            let result = try await CatalogActionResolver(data: f, state: f).resolveReference(
                .init(backend: .otzaria, text: "999|1182"), invocation: invocation)
            try demand(result == .notFound, "Missing source is not the original notFound value")
            try demand(OtzariaMaktabahBridge.shared.calls.contains { $0.0 == "book:999" }, "Missing original lookup was not exercised")
        }
        add("bulk_catalog_257_rows_has_constant_DB_call_cost_and_preserves_metadata") {
            let c = Fixtures.reset()
            c.sourceWorks = Fixtures.works(257)
            OtzariaMaktabahBridge.shared.reset(rows: Fixtures.books(257))
            let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
            let projected = try await f.publicCatalogWorks(Array(c.sourceWorks.reversed()), invocation: invocation)
            try demand(projected.count == 257 && projected.first?.locator.workKey == "book:257" &&
                       projected.last?.locator.workKey == "book:1", "Ordering/count changed")
            for (value, original) in zip(projected, c.sourceWorks.reversed()) {
                try demand(value.title == original.title && value.heTitle == original.heTitle &&
                           value.description == original.description && value.categories == original.categories &&
                           value.searchPath == original.searchPath && value.locator.position == original.locator.position,
                           "Catalog metadata changed")
            }
            try demand(OtzariaMaktabahBridge.shared.bulkCalls == 1 && OtzariaMaktabahBridge.shared.calls.isEmpty, "Catalog performs N+1 resolution")
            try demand(c.catalogCalls == 1, "Unexpected repeated source catalog")
        }
        add("empty_and_past_end_source_pages_require_no_catalog_or_identity_read") {
            let c = Fixtures.reset()
            c.sourceWorks = []
            c.catalogHook = { throw FixtureFailure("Empty page read catalog") }
            OtzariaMaktabahBridge.shared.onBulk { throw FixtureFailure("Empty page read DB") }
            let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
            for _ in 0..<2 {
                let result = try await f.publicCatalogWorks([], invocation: invocation)
                try demand(result.isEmpty, "Empty page changed")
            }
            try demand(c.catalogCalls == 0 && OtzariaMaktabahBridge.shared.bulkCalls == 0, "Empty path touched source")
        }
        add("selected_private_and_numeric_inputs_roundtrip_without_changing_lines") {
            let c = Fixtures.reset(), f = makeFixtureFacade(c)
            let invocation = try await Fixtures.invocation(f)
            for line in [0, 1182] {
                let privateLocator = Fixtures.locator(line: line, key: Fixtures.key(1))
                let fromPrivate = try await f.publicReference(for: privateLocator, invocation: invocation)
                let fromNumeric = try await f.publicReference(for: Fixtures.locator(line: line), invocation: invocation)
                try demand(fromPrivate == Fixtures.ref(line: Int64(line)) && fromPrivate == fromNumeric, "Public source conversion changed position")
                let restored = try await f.sourceLocator(for: fromPrivate, invocation: invocation)
                try demand(restored == privateLocator, "Public source input failed canonical owner join")
            }
            let root = try await f.sourceLocator(for: ActionWorkRef(backend: .otzaria, workKey: "book:1"), invocation: invocation)
            try demand(root == Fixtures.locator(line: 0, key: Fixtures.key(1)), "Work root overload changed position")
        }
        add("TOC_and_navigation_preserve_original_order_limit_and_private_provider_input") {
            let c = Fixtures.reset(), f = makeFixtureFacade(c)
            let invocation = try await Fixtures.invocation(f)
            let work = ActionWorkRef(backend: .otzaria, workKey: "book:1")
            let toc = try await f.tableOfContents(for: work, maximumEntries: 2, invocation: invocation)
            try demand(toc.map(\.locator) == [Fixtures.ref(line: 1181), Fixtures.ref()], "TOC public order changed")
            let limited = try await f.tableOfContents(for: work, maximumEntries: 1, invocation: invocation)
            try demand(limited == Array(toc.prefix(1)), "TOC limit changed")
            let structures = try await f.navigationStructures(for: work, invocation: invocation)
            try demand(structures.map(\.id) == ["default"], "Navigation structure changed")
            let roots = try await f.navigationItems(for: work, structureID: nil, maximumEntries: 2, invocation: invocation)
            let leaves = try await f.navigationItems(for: work, structureID: "default", maximumEntries: 2, invocation: invocation)
            try demand(roots.map(\.locator) == [Fixtures.ref(line: 1181)] && leaves.map(\.locator) == [Fixtures.ref()], "Navigation projection changed")
            try demand(c.tocInputs.allSatisfy { $0 == Fixtures.works()[0] }, "Provider input metadata changed")
        }
        add("actual_original_mapper_section_focus_uses_unchanged_strict_window") {
            let c = Fixtures.reset(), f = makeFixtureFacade(c)
            let invocation = try await Fixtures.invocation(f)
            let mid = try await f.section(at: Fixtures.ref(), maximumSegments: 1, invocation: invocation)
            try demand(mid.sectionLocator == Fixtures.ref(line: 1181) && mid.segments.map(\.locator) == [Fixtures.ref()] && mid.truncated,
                       "Focused bounded section changed")
            try demand(mid.segments[0].sourceText == Fixtures.unit().lineAnchors[1].text, "Exact original mapper source bytes changed")
            let full = try await f.section(at: Fixtures.ref(line: 1181), maximumSegments: 100, invocation: invocation)
            try demand(full.segments.map(\.locator) == [1181,1182,1183].map { Fixtures.ref(line: Int64($0)) } && !full.truncated,
                       "Complete original section changed")
            let raw = OtzariaInspectorDocumentMapper.section(from: Fixtures.unit(), previousStartLineIndex: 1100, nextStartLineIndex: 1300)
            try await Fixtures.rejects {
                _ = try LibraryTextSectionWindow.make(section: raw, focus: Fixtures.locator(key: Fixtures.key(1)), maximumSegments: 1)
            }
        }
        add("section_projection_preserves_translation_versions_links_navigation_and_origin") {
            let c = Fixtures.reset()
            var expected: LibraryTextSection?
            c.transformSection = { source in
                let segments = source.segments.map { segment -> LibraryTextSegment in
                    let line: Int
                    if case .legacyLine(let value) = segment.locator.position { line = value } else { line = -1 }
                    return LibraryTextSegment(locator: Fixtures.locator(line: line, key: Fixtures.key(1)),
                        heRef: segment.heRef, primaryText: segment.primaryText, translation: "exact synthetic translation")
                }
                let result = LibraryTextSection(locator: Fixtures.locator(line: 1181, key: Fixtures.key(1)),
                    displayRef: source.displayRef, heRef: source.heRef, segments: segments,
                    previous: Fixtures.locator(line: 1100, key: Fixtures.key(1)), next: Fixtures.locator(line: 1300, key: Fixtures.key(1)),
                    versions: source.versions, links: [.init(ref: "raw-link", heRef: "מקור", category: "Original", type: "Original", anchorRef: "anchor", sourceRef: "source")],
                    origin: .diskCache)
                expected = result
                return result
            }
            let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
            let section = try await f.originalSectionForControls(Fixtures.locator(), invocation: invocation)
            guard let expected else { throw FixtureFailure("Original provider boundary was not called") }
            try demand(section.displayRef == expected.displayRef && section.heRef == expected.heRef &&
                       section.versions == expected.versions && section.links == expected.links && section.origin == expected.origin, "Section metadata changed")
            try demand(section.previous == Fixtures.locator(line: 1100) && section.next == Fixtures.locator(line: 1300), "Adjacent positions changed")
            for (a,b) in zip(section.segments, expected.segments) {
                try demand(a.primaryText == b.primaryText && a.translation == b.translation && a.heRef == b.heRef &&
                           a.locator.position == b.locator.position && a.locator.workKey == "book:1", "Segment metadata/order changed")
            }
        }
        add("related_and_commentary_outputs_are_public_and_use_original_numeric_relationship_input") {
            let c = Fixtures.reset(), f = makeFixtureFacade(c)
            let invocation = try await Fixtures.invocation(f)
            // Original Otzaria sourceFeatures.versionProvider is false; keep
            // that distinct capability guard, then exercise supported sources.
            try await Fixtures.rejects({
                _ = try await f.relatedRefs(for: Fixtures.ref(), invocation: invocation)
            }, error: .notSupported)
            let related = try await f.relatedSources(for: Fixtures.ref(), invocation: invocation)
            let commentary = try await f.commentaryLinks(for: Fixtures.ref(), invocation: invocation)
            try demand(related.map(\.locator) == [Fixtures.ref(2)], "Relationship output identity changed")
            try demand(commentary.count == 1 && commentary[0].baseLocator == Fixtures.ref() &&
                       commentary[0].destination.sectionLocator == Fixtures.ref(2), "Original classifier/destination result changed")
            try demand(!c.linkInputs.isEmpty && c.linkInputs.allSatisfy { $0 == Fixtures.locator() }, "Relationship provider no longer receives original numeric locator")
        }
        add("search_scope_and_private_or_numeric_hits_preserve_public_contract") {
            let c = Fixtures.reset()
            c.searchHitLocators = [Fixtures.locator(line: 1181, key: Fixtures.key(1)), Fixtures.locator(line: 1182)]
            let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
            let page = try await f.search(.init(backend: .otzaria, text: "source", scopeWorkRefs: [.init(backend: .otzaria, workKey: "book:1")]), invocation: invocation)
            try demand(page.hits.map(\.locator) == [Fixtures.ref(line: 1181), Fixtures.ref()] && page.total == 2 &&
                       page.precision == .unknown && page.totalSemantics == .matchingSegments && page.nextOffset == nil, "Search metadata/projection changed")
            try demand(c.searchInputs.count == 1 && c.searchInputs[0].filters == ["book:1"] &&
                       c.searchInputs[0].scopeWorkKeys.isEmpty, "Original numeric scope filter changed")
        }
        add("actual_public_codec_still_rejects_private_source_path") {
            try OriginalPublicRouteGuard.validatePublicReferences(.init(sectionLocator: Fixtures.ref()))
            try await Fixtures.rejects {
                try OriginalPublicRouteGuard.validatePublicReferences(.init(sectionLocator:
                    .init(backend: .otzaria, workKey: Fixtures.key(1), position: .legacyLine(1182))))
            }
        }
        add("non_Otzaria_helpers_bypass_identity_DB_and_keep_original_prefix_guard") {
            let c = Fixtures.reset(); c.activeBackendID = .sefaria
            c.sourceWorks = [.init(locator: .init(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis")),
                                   title: "Genesis", heTitle: "בראשית", categories: [], description: nil)]
            OtzariaMaktabahBridge.shared.onBulk { throw FixtureFailure("Non-Otzaria touched DB") }
            let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
            let native = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:1"))
            let value = try await f.publicReference(for: native, invocation: invocation)
            let restored = try await f.sourceLocator(for: value, invocation: invocation)
            try demand(restored == native && OtzariaMaktabahBridge.shared.bulkCalls == 0 && OtzariaMaktabahBridge.shared.calls.isEmpty,
                       "Non-Otzaria identity path changed")
            try await Fixtures.rejects {
                _ = try await f.publicReference(for: .init(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Exodus 1")), invocation: invocation)
            }
        }
        for missing in ["canonical", "numeric"] {
            add("selected_\(missing)_roundtrip_absence_rejects") {
                let c = Fixtures.reset()
                OtzariaMaktabahBridge.shared.replaceResponse(missing == "canonical" ? Fixtures.key(1) : "book:1", row: nil)
                let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
                try await Fixtures.rejects {
                    _ = try await f.publicReference(for: Fixtures.locator(key: Fixtures.key(1)), invocation: invocation)
                }
                try demand(OtzariaMaktabahBridge.shared.calls.allSatisfy { $0.1 == 0 }, "Positive ID fallback")
            }
        }
        add("selected_numeric_input_must_match_actual_resolved_book_ID") {
            let c = Fixtures.reset()
            OtzariaMaktabahBridge.shared.replaceResponse("book:1", row: Fixtures.books()[1])
            let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
            try await Fixtures.rejects { _ = try await f.sourceLocator(for: Fixtures.ref(), invocation: invocation) }
        }
        for shape in ["duplicateID", "duplicateCanonical", "foreignBackend", "nonRoot", "zeroID", "missingSourceRow", "crossPublicPath"] {
            add("bulk_rejects_\(shape)") {
                let c = Fixtures.reset()
                var rows = Fixtures.books()
                switch shape {
                case "duplicateID": rows.append(.init(id: 1, backendLocator: .init(backend: .otzaria, workKey: "other", position: .legacyLine(0))))
                case "duplicateCanonical": rows.append(.init(id: 3, backendLocator: rows[0].backendLocator))
                case "foreignBackend": rows[0] = .init(id: 1, backendLocator: .init(backend: .sefaria, workKey: Fixtures.key(1), position: .legacyLine(0)))
                case "nonRoot": rows[0] = .init(id: 1, backendLocator: Fixtures.locator(line: 1182, key: Fixtures.key(1)))
                case "zeroID": rows[0] = .init(id: 0, backendLocator: rows[0].backendLocator)
                case "missingSourceRow": rows.removeFirst()
                case "crossPublicPath": rows[0] = .init(id: 1, backendLocator: .init(backend: .otzaria, workKey: "/book:2", position: .legacyLine(0)))
                default: throw FixtureFailure("Unknown inverse")
                }
                OtzariaMaktabahBridge.shared.replaceBulk(rows)
                let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
                try await Fixtures.rejects { _ = try await f.catalog(for: .otzaria, invocation: invocation) }
                try demand(OtzariaMaktabahBridge.shared.calls.isEmpty, "Bulk validation performed per-row resolves")
            }
        }
        for key in ["2", "book:002", " +2 ", "book:-1", "0"] {
            add("live_bulk_rejects_impossible_canonical_numeric_alias_\(key)") {
                let c = Fixtures.reset()
                let root = Fixtures.locator(line: 0, key: key)
                c.sourceWorks = [.init(locator: root, title: "source", heTitle: nil, categories: [], description: nil)]
                OtzariaMaktabahBridge.shared.reset(rows: [.init(id: 1, backendLocator: root)])
                let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
                try await Fixtures.rejects { _ = try await f.catalog(for: .otzaria, invocation: invocation) }
            }
        }
        add("facade_injected_bulk_rejects_impossible_canonical_numeric_alias") {
            let c = Fixtures.reset(), root = Fixtures.locator(line: 0, key: "book:002")
            c.sourceWorks = [.init(locator: root, title: "source", heTitle: nil, categories: [], description: nil)]
            let f = makeFixtureFacade(c, catalogLookup: { _ in [.init(bookID: 1, canonicalRoot: root)] })
            let invocation = try await Fixtures.invocation(f)
            try await Fixtures.rejects { _ = try await f.catalog(for: .otzaria, invocation: invocation) }
            try demand(OtzariaMaktabahBridge.shared.bulkCalls == 0, "Injected boundary control called live callback")
        }
        for key in ["/2", "92233720368547758080", "book:92233720368547758080", "book:001"] {
            add("bulk_preserves_original_private_or_same_ID_alias_\(key)") {
                let c = Fixtures.reset(), root = Fixtures.locator(line: 0, key: key)
                c.sourceWorks = [.init(locator: root, title: "source", heTitle: nil, categories: [], description: nil)]
                OtzariaMaktabahBridge.shared.reset(rows: [.init(id: 1, backendLocator: root)])
                let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
                let result = try await f.publicCatalogWorks(c.sourceWorks, invocation: invocation)
                try demand(result.count == 1 && result[0].locator.workKey == "book:1", "Original numeric parse was broadened")
            }
        }
        for position in ["section", "segment", "previous", "next", "foreignBackend", "negativeLine", "wrongPositionKind", "outsideWindow"] {
            add("returned_section_rejects_unproved_\(position)") {
                let c = Fixtures.reset()
                c.transformSection = { source in
                    switch position {
                    case "section": return Fixtures.replace(source, locator: Fixtures.locator(2, line: 1181))
                    case "previous": return Fixtures.replace(source, previous: Fixtures.locator(2, line: 1100))
                    case "next": return Fixtures.replace(source, next: Fixtures.locator(2, line: 1300))
                    default:
                        var segments = source.segments
                        let index = position == "outsideWindow" ? 2 : 1
                        let locator: TextLocator
                        switch position {
                        case "foreignBackend": locator = Fixtures.locator(1, backend: .sefaria)
                        case "negativeLine": locator = Fixtures.locator(line: -1)
                        case "wrongPositionKind": locator = .init(backend: .otzaria, workKey: "book:1", position: .canonicalRef("book:1"))
                        default: locator = Fixtures.locator(2)
                        }
                        segments[index] = .init(locator: locator, heRef: segments[index].heRef,
                                                primaryText: segments[index].primaryText, translation: segments[index].translation)
                        return Fixtures.replace(source, segments: segments)
                    }
                }
                let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
                try await Fixtures.rejects { _ = try await f.section(at: Fixtures.ref(), maximumSegments: 1, invocation: invocation) }
            }
        }
        for kind in ["generation", "selection", "profile", "path"] {
            add("bulk_source_\(kind)_change_rejects") {
                let c = Fixtures.reset()
                OtzariaMaktabahBridge.shared.onBulk { FixtureSource.shared.mutate(kind) }
                let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
                try await Fixtures.rejects({ _ = try await f.catalog(for: .otzaria, invocation: invocation) }, error: .staleState)
            }
            add("selected_source_\(kind)_change_overrides_missing_lookup") {
                let c = Fixtures.reset()
                OtzariaMaktabahBridge.shared.replaceResponse("book:999", row: nil)
                OtzariaMaktabahBridge.shared.onLookup { _ in FixtureSource.shared.mutate(kind) }
                let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
                try await Fixtures.rejects({
                    _ = try await f.referenceCandidates(.init(backend: .otzaria, text: "999|1182"), invocation: invocation)
                }, error: .staleState)
            }
        }
        add("bulk_source_change_overrides_callback_error") {
            let c = Fixtures.reset()
            OtzariaMaktabahBridge.shared.onBulk {
                FixtureSource.shared.mutate("selection")
                throw ActionPortError.notFound
            }
            let f = makeFixtureFacade(c), invocation = try await Fixtures.invocation(f)
            try await Fixtures.rejects({ _ = try await f.catalog(for: .otzaria, invocation: invocation) }, error: .staleState)
        }
        for phase in ["catalog", "section"] {
            add("provider_\(phase)_generation_change_rejects") {
                let c = Fixtures.reset(), f = makeFixtureFacade(c)
                let invocation = try await Fixtures.invocation(f)
                if phase == "catalog" { c.catalogHook = { c.generation += 1 } }
                else { c.sectionHook = { c.generation += 1 } }
                try await Fixtures.rejects({ _ = try await f.section(at: Fixtures.ref(), maximumSegments: 1, invocation: invocation) }, error: .staleState)
            }
        }
        add("public_input_revisions_private_keys_and_noncanonical_numeric_keys_reject") {
            let c = Fixtures.reset(), f = makeFixtureFacade(c)
            let invocation = try await Fixtures.invocation(f)
            let refs: [ActionTextRef] = [
                .init(backend: .otzaria, workKey: "book:1", position: .legacyLine(1182), catalogRevision: "unknown"),
                .init(backend: .otzaria, workKey: "book:1", position: .legacyLine(1182), dataRevision: "unknown"),
                .init(backend: .otzaria, workKey: Fixtures.key(1), position: .legacyLine(1182)),
                .init(backend: .otzaria, workKey: "book:01", position: .legacyLine(1182))]
            for ref in refs { try await Fixtures.rejects { _ = try await f.sourceLocator(for: ref, invocation: invocation) } }
        }
        add("public_catalog_supplied_record_requires_exact_original_membership") {
            let c = Fixtures.reset(), f = makeFixtureFacade(c)
            let invocation = try await Fixtures.invocation(f)
            let original = c.sourceWorks[0]
            let counterfeit = LibraryWork(locator: original.locator, title: "changed title", heTitle: original.heTitle,
                                          categories: original.categories, description: original.description)
            try await Fixtures.rejects { _ = try await f.publicCatalogWorks([counterfeit], invocation: invocation) }
        }
        add("deadline_and_cancelled_empty_page_still_fail_before_early_return") {
            let c = Fixtures.reset(), f = makeFixtureFacade(c)
            let expired = try await Fixtures.invocation(f, expired: true)
            try await Fixtures.rejects { _ = try await f.publicCatalogWorks([], invocation: expired) }
            let invocation = try await Fixtures.invocation(f)
            let task = Task { @MainActor in try await f.publicCatalogWorks([], invocation: invocation) }
            task.cancel()
            try await Fixtures.rejects { _ = try await task.value }
            try demand(c.catalogCalls == 0 && OtzariaMaktabahBridge.shared.bulkCalls == 0, "Rejected empty page read source")
        }
        let arguments = Array(CommandLine.arguments.dropFirst())
        var selected = cases
        if !arguments.isEmpty {
            guard arguments.count.isMultiple(of: 2),
                  stride(from: 0, to: arguments.count, by: 2).allSatisfy({ arguments[$0] == "--only" }) else {
                print("{\"error\":\"invalid arguments\"}"); exit(2)
            }
            let requested = stride(from: 1, to: arguments.count, by: 2).map { arguments[$0] }
            let requestedSet = Set(requested)
            guard requestedSet.count == requested.count,
                  requestedSet.isSubset(of: Set(cases.map(\.name))) else {
                print("{\"error\":\"unknown or duplicate control selection\"}"); exit(2)
            }
            selected = cases.filter { requestedSet.contains($0.name) }
        }
        guard !selected.isEmpty, Set(cases.map(\.name)).count == cases.count else {
            print("{\"error\":\"empty or duplicate control selection\"}"); exit(2)
        }
        var outcomes: [ControlOutcome] = []
        for item in selected {
            do { try await item.body(); outcomes.append(.init(name: item.name, status: "PASS", detail: nil)) }
            catch { outcomes.append(.init(name: item.name, status: "FAIL", detail: String(describing: error))) }
        }
        struct Report: Codable { let count: Int; let passed: Int; let failed: Int; let cases: [ControlOutcome] }
        let passed = outcomes.filter { $0.status == "PASS" }.count
        let report = Report(count: outcomes.count, passed: passed, failed: outcomes.count - passed, cases: outcomes)
        let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
        print(String(decoding: try! encoder.encode(report), as: UTF8.self))
        exit(report.failed == 0 ? 0 : 1)
    }
}
