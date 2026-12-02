// Explicit portable boundaries: fixture provider/owner state and BooksData's
// cosmetic string helpers. Actual SQLite read/resolve methods, raw mapper,
// models, Window, presentation and complete NativeTests witness are injected
// verbatim from pinned source. No UIKit/NSItemProvider/Apple execution occurs.
import Glibc

/* ORIGINAL_COMPONENTS */

final class StringInterner: @unchecked Sendable {
    static let shared = StringInterner()
    func intern(_ value: String) -> String { value }
}
extension String {
    func normalizeArabic(_ ignored: Bool) -> String { self }
    func convertToArabicDigits() -> String { self }
}
enum ControlError: Error { case failed(String) }
func expect(_ value: @autoclosure () throws -> Bool, _ message: String) throws {
    guard try value() else { throw ControlError.failed(message) }
}
func dict(_ value: Any?) throws -> [String: Any] { try XCTUnwrap(value as? [String: Any]) }
func array(_ value: Any?) throws -> [[String: Any]] { try XCTUnwrap(value as? [[String: Any]]) }
func stableJSON(_ value: Any) throws -> Data {
    try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
}
func portableSHA256(_ value: Data) -> String {
    // CryptoKit is Apple-bound here; this test-only boundary computes genuine
    // SHA256 over unchanged bytes using the installed Linux implementation.
    let process = Process(), input = Pipe(), output = Pipe()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/sha256sum")
    process.standardInput = input; process.standardOutput = output
    try! process.run(); input.fileHandleForWriting.write(value)
    try! input.fileHandleForWriting.close()
    let bytes = output.fileHandleForReading.readDataToEndOfFile()
    process.waitUntilExit()
    precondition(process.terminationStatus == 0)
    return String(decoding: bytes, as: UTF8.self).split(separator: " ")[0].description
}
final class ObservedReadOnlyDatabase: SQLiteDatabase, @unchecked Sendable {
    var observed: [(String, [Any])] = []
    var afterRead: ((String) -> Void)?
    override func fetch<T>(query: String, parameters: [Any] = [],
                           mapping: (SQLiteRow) throws -> T) throws -> [T] {
        let value = try super.fetch(query: query, parameters: parameters, mapping: mapping)
        observed.append((query, parameters)); afterRead?(query)
        return value
    }
}
final class OtzariaMaktabahBridge: @unchecked Sendable {
    static let shared = OtzariaMaktabahBridge()
    let lock = NSRecursiveLock()
    var dbGeneration: UInt64 = 1
    var databasePath: String?
    var database: ObservedReadOnlyDatabase?
    func generationSnapshot() -> UInt64 { lock.withLock { dbGeneration } }
    func requireDatabase() throws -> SQLiteDatabase { try XCTUnwrap(database) }
    func installFixture(_ url: URL) throws {
        database = try ObservedReadOnlyDatabase(path: url.path,
            flags: SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, queryOnly: true)
        databasePath = url.path; dbGeneration += 1
        OtzariaDatabaseAccessController.shared.observation = .init(url: url, revision: dbGeneration)
    }
}
final class OtzariaDatabaseAccessController: @unchecked Sendable {
    struct SelectionObservation: Equatable, Sendable { let url: URL?; let revision: UInt64 }
    static let shared = OtzariaDatabaseAccessController()
    var observation = SelectionObservation(url: nil, revision: 0)
    func selectionObservation() -> SelectionObservation { observation }
}
enum OtzariaDataProfileRegistry {
    struct Profile { let id: String; let version: Int }
    nonisolated(unsafe) static var activeIdentity = Profile(id: "portable-original-db", version: 1)
}
@MainActor final class TextViewState {
    static let shared = TextViewState()
    var readerTextMode: LibraryReaderTextMode = .source
}
struct FixtureOriginalNormalizer {
    /* ORIGINAL_NORMALIZER */
}
@MainActor final class BackendCoordinator {
    var activeBackendID: BackendID = .otzaria
    var generation: UInt64 = 7
    var isTransitioning = false
    var roots: [LibraryCatalogNode] = []
    var toc: [LibraryTOCNode] = []
    var navigation: [LibraryNavigationItem] = []
    var relationships: [LibraryRelatedSource] = []
    var sections: [String: LibraryTextSection] = [:]
    var navigationCalls = 0
    var exportedCatalogSHA256: String?
    var sectionTransform: ((LibraryTextSection) -> LibraryTextSection)?
    var afterSection: (() -> Void)?
    var normalizedOverride: TextLocator?
    func tableOfContents(for work: LibraryWork) async throws -> [LibraryTOCNode] { toc }
    func navigationItems(for work: LibraryWork) async throws -> [LibraryNavigationItem] {
        navigationCalls += 1; return navigation
    }
    func section(at locator: TextLocator) async throws -> LibraryTextSection {
        let key: String
        if activeBackendID == .otzaria {
            let book = try XCTUnwrap(OtzariaMaktabahBridge.shared.resolveBook(
                stableKey: locator.workKey, expectedBookId: 0))
            key = "book:\(book.id)"
        } else { key = locator.workKey }
        let original = try XCTUnwrap(sections[key])
        let result = sectionTransform?(original) ?? original
        afterSection?()
        return result
    }
    func normalize(_ input: String) async throws -> TextLocator {
        if let normalizedOverride { return normalizedOverride }
        return try await FixtureOriginalNormalizer().normalizedLocator(for: input)
    }
    func links(for locator: TextLocator) async throws -> [LibraryRelatedSource] { relationships }
}
@MainActor struct Setup {
    var coordinator: BackendCoordinator
    var work: LibraryWork
    var source: LibraryTextSegment
}
func locator(_ book: Int, _ line: Int) -> TextLocator {
    .init(backend: .otzaria, workKey: "book:\(book)", position: .legacyLine(line))
}
func changed(_ section: LibraryTextSection, root: TextLocator? = nil,
             segments: [LibraryTextSegment]? = nil, previous: TextLocator?? = nil,
             next: TextLocator?? = nil) -> LibraryTextSection {
    .init(locator: root ?? section.locator, displayRef: section.displayRef, heRef: section.heRef,
          segments: segments ?? section.segments,
          previous: previous ?? section.previous, next: next ?? section.next,
          versions: section.versions, links: section.links, origin: section.origin)
}
@MainActor func makeSetup(_ directory: URL, database: String = "ordinary", start: Int = 0) throws -> Setup {
    let bridge = OtzariaMaktabahBridge.shared
    try bridge.installFixture(directory.appendingPathComponent(database + ".sqlite"))
    OtzariaDataProfileRegistry.activeIdentity = .init(id: "portable-original-db", version: 1)
    TextViewState.shared.readerTextMode = .source
    let coordinator = BackendCoordinator(), db = try bridge.requireDatabase()
    let works: [LibraryWork] = try (1...5).map { id in
        let row = try XCTUnwrap(bridge.fetchBook(byId: id))
        return .init(locator: try XCTUnwrap(row.backendLocator), title: row.book,
                     heTitle: nil, categories: ["מקור"], description: row.bithoqoh)
    }
    coordinator.roots = [.init(id: "original-fixture-category", kind: .category, title: "מקור",
        heTitle: nil, work: nil, children: works.map {
            .init(id: $0.id, kind: .work, title: $0.title, heTitle: nil, work: $0, children: [])
        })]
    for id in 1...5 {
        let selected = id == 3 && start != 0 ? [start, 9] : [0, 5]
        let rows = try db.fetch(query:
          "SELECT lineIndex,content FROM fixture_line WHERE bookId=? ORDER BY lineIndex", parameters: [id]) {
              (line: $0.int(at: 0), text: $0.string(at: 1) ?? "")
          }.filter { selected.contains($0.line) }
        let anchors = rows.map { OtzariaLineAnchor(id: $0.line, bookId: id, lineIndex: $0.line,
            heRef: "מקור \(id):\($0.line)", text: $0.text, range: NSRange(location: 0, length: $0.text.utf16.count)) }
        let unit = OtzariaReadingUnit(id: "original-fixture-unit-\(id)", bookId: id,
            tocEntryId: 10 + id, title: "יחידת מקור \(id)", level: 1,
            startLineIndex: selected[0], endLineIndex: selected[1], sourceLineIndices: selected,
            lineAnchors: anchors, html: "", plainText: rows.map(\.text).joined(separator: "\n"), heRef: "מקור")
        coordinator.sections["book:\(id)"] = OtzariaInspectorDocumentMapper.section(
            from: unit, previousStartLineIndex: nil, nextStartLineIndex: 20)
    }
    let work = works[0]
    coordinator.toc = try db.fetch(query:
      "SELECT lineIndex,title FROM fixture_toc WHERE bookId=? ORDER BY lineIndex", parameters: [1]) {
        LibraryTOCNode(locator: .init(backend: .otzaria, workKey: work.locator.workKey,
            position: .legacyLine($0.int(at: 0))), title: $0.string(at: 1) ?? "", children: [])
    }
    coordinator.navigation = coordinator.toc.enumerated().map {
        .init(locator: $0.element.locator, title: $0.element.title, index: $0.offset)
    }
    coordinator.relationships = try db.fetch(query:
      "SELECT targetBookId,lineIndex FROM fixture_link WHERE sourceBookId=? ORDER BY targetBookId",
      parameters: [1]) {
        LibraryRelatedSource(locator: locator($0.int(at: 0), $0.int(at: 1)), displayRef: "מפרש מקורי",
          heRef: nil, category: "Commentary", type: "commentary", collectiveTitle: nil,
          heCollectiveTitle: nil, primaryText: nil, translation: nil, versionTitle: nil,
          heVersionTitle: nil, license: nil)
    }
    return Setup(coordinator: coordinator, work: work,
        source: try XCTUnwrap(coordinator.sections["book:1"]?.segments.last))
}
@MainActor func genericSetup(_ directory: URL, backend: BackendID) throws -> Setup {
    _ = try makeSetup(directory)
    let coordinator = BackendCoordinator(); coordinator.activeBackendID = backend
    func ref(_ key: String, _ value: String) -> TextLocator {
        .init(backend: backend, workKey: key, position: .canonicalRef(value))
    }
    let work = LibraryWork(locator: ref("Genesis", "Genesis"), title: "Genesis", heTitle: "בראשית",
                           categories: ["Torah"], description: nil)
    let relatedWork = LibraryWork(locator: ref("Rashi on Genesis", "Rashi on Genesis"),
                                 title: "Rashi", heTitle: "רש״י", categories: ["Commentary"], description: nil)
    coordinator.roots = [work, relatedWork].map {
        .init(id: $0.id, kind: .work, title: $0.title, heTitle: $0.heTitle, work: $0, children: [])
    }
    let source = LibraryTextSegment(locator: ref("Genesis", "Genesis 1:1"), heRef: "בראשית א:א",
                                   primaryText: "<b>בראשית</b> ברא", translation: nil)
    coordinator.sections["Genesis"] = .init(locator: ref("Genesis", "Genesis 1"), displayRef: "Genesis1",
        heRef: "בראשית א", segments: [source], previous: nil, next: nil, versions: [], links: [], origin: .offline)
    let related = LibraryTextSegment(locator: ref("Rashi on Genesis", "Rashi on Genesis 1:1:1"),
        heRef: nil, primaryText: "מפרש מקורי", translation: nil)
    coordinator.sections["Rashi on Genesis"] = .init(locator: related.locator, displayRef: "Rashi",
        heRef: nil, segments: [related], previous: nil, next: nil, versions: [], links: [], origin: .offline)
    coordinator.toc = [.init(locator: work.locator, title: "Original root", children: [])]
    coordinator.navigation = [.init(locator: ref("Genesis", "Genesis 1"), title: "Original1", index: 0)]
    coordinator.normalizedOverride = backend == .sefariaEmbedded
        ? .init(backend: backend, workKey: "Genesis 1:1", position: .canonicalRef("Genesis 1:1"))
        : source.locator
    coordinator.relationships = [.init(locator: related.locator, displayRef: "Rashi", heRef: nil,
        category: "Commentary", type: "commentary", collectiveTitle: nil, heCollectiveTitle: nil,
        primaryText: nil, translation: nil, versionTitle: nil, heVersionTitle: nil, license: nil)]
    return .init(coordinator: coordinator, work: work, source: source)
}

/* ORIGINAL_WITNESS */

@main struct Controls {
    @MainActor static func main() async throws {
        let directory = URL(fileURLWithPath: CommandLine.arguments[1])
        let role = CommandLine.arguments[2]
        let caseFilter = CommandLine.arguments.count > 3 ? CommandLine.arguments[3] : nil
        var outcomes: [[String: Any]] = []
        func check(_ name: String, _ body: @MainActor () async throws -> Void) async {
            guard caseFilter == nil || caseFilter == name else { return }
            do { try await body(); outcomes.append(["name": name, "passed": true]) }
            catch { outcomes.append(["name": name, "passed": false, "error": String(describing: error)]) }
        }
        func reject(_ setup: Setup, contains message: String? = nil) async throws {
            do { _ = try await WitnessHarness().run(setup); throw ControlError.failed("unexpected successful witness") }
            catch let error as ControlError { throw error }
            catch {
                if let message { try expect(String(describing: error).contains(message),
                    "wrong failure boundary: \(error)") }
            }
        }
        func raw(_ value: [String: Any]) throws -> [String: Any] {
            let text = try XCTUnwrap(value["rawWitnessJSON"] as? String)
            return try dict(JSONSerialization.jsonObject(with: Data(text.utf8)))
        }
        await check("complete original SQLite public identity and raw private catalog") {
            let setup = try makeSetup(directory), result = try await WitnessHarness().run(setup)
            let actualBook = try XCTUnwrap(OtzariaMaktabahBridge.shared.fetchBook(byId: 1))
            let sample: [String: Any] = [
                "portableFixtureOnly": true, "nativeExecutions": 0,
                "source": ["backend": "otzaria", "workKey": "book:\(actualBook.id)",
                           "locator": setup.source.locator.persistenceKey, "bookID": actualBook.id, "lineIndex": 5],
                "originalWork": try JSONSerialization.jsonObject(with: JSONEncoder().encode(setup.work)),
                "originalSegment": try JSONSerialization.jsonObject(with: JSONEncoder().encode(setup.source)),
                "catalogSHA256": try XCTUnwrap(setup.coordinator.exportedCatalogSHA256),
                "readActions": result]
            let recordedCatalogSHA256 = try raw(result)["catalogSHA256"] as? String
            try expect(sample["catalogSHA256"] as? String == recordedCatalogSHA256,
                       "Portable wrapper must reuse the one actual catalog digest, matching original top-level export")
            try stableJSON(sample).write(to: directory.appendingPathComponent(role + "-portable-export.json"))
            let catalog = try dict(result["catalog"]), reference = try dict(result["reference"])
            try expect(catalog["workKey"] as? String == "book:1", "private path was published")
            try expect(try dict(reference["expected"])["locator"] as? String == "otzaria|book:1|line:5", "reference changed")
            let original = try raw(result), window = try array(original["catalogWindow"])
            let path = try dict(window[0]["locator"])["workKey"] as? String
            try expect(path == setup.work.locator.workKey, "raw private root was rewritten")
        }
        await check("strict original Window selects actual nonfirst segment and byte-preserving compact") {
            let setup = try makeSetup(directory), result = try await WitnessHarness().run(setup)
            let read = try dict(try dict(result["contents"])["read"]), compact = try dict(read["compact"])
            try expect(compact["locator"] as? String == setup.source.locator.persistenceKey, "wrong source focus")
            try expect(compact["rawSourceSHA256"] as? String == portableSHA256(Data(setup.source.primaryText.utf8)), "raw bytes changed")
            let expected = LibraryPresentationPolicy.text(source: setup.source.primaryText, translation: nil, mode: .source)
            try expect(compact["text"] as? String == expected, "original presentation changed")
            let original = try raw(result), section = try XCTUnwrap(setup.coordinator.sections["book:1"])
            let encoded = try JSONSerialization.jsonObject(with: JSONEncoder().encode(section))
            try expect(try stableJSON(original["contentsSection"]!) == stableJSON(encoded), "raw section bytes or metadata changed")
        }
        await check("actual Otzaria first unit preserves zero and never queries TOC navigation") {
            let setup = try makeSetup(directory), result = try await WitnessHarness().run(setup)
            let read = try dict(try dict(result["related"])["read"])
            try expect(read["resolvedLocator"] as? String == "otzaria|book:3|line:0", "zero was replaced")
            try expect(setup.coordinator.navigationCalls == 0, "Otzaria root queried navigation")
            let original = try raw(result)
            try expect(try array(original["relatedNavigation"]).isEmpty, "invented navigation")
        }
        await check("actual Otzaria first unit uses returned nonzero section root") {
            let setup = try makeSetup(directory, start: 7), result = try await WitnessHarness().run(setup)
            let read = try dict(try dict(result["related"])["read"])
            try expect(read["resolvedLocator"] as? String == "otzaria|book:3|line:7", "section root ignored")
            try expect(setup.coordinator.navigationCalls == 0, "Otzaria TOC substituted")
        }
        await check("six distinct cached proof rows retain actual canonical and numeric roundtrips") {
            let setup = try makeSetup(directory), result = try await WitnessHarness().run(setup), original = try raw(result)
            let proofs = try array(original["identityProofs"])
            try expect(proofs.count == 6, "wrong unique proof cardinality")
            let fields: Set<String> = ["suppliedWorkKey","expectedBookIdArgument","bookID","canonicalWorkKey",
                "canonicalRoot","roundTripBookID","roundTripRoot","publicWorkKey","publicRoot",
                "numericRoundTripBookID","numericRoundTripRoot"]
            for proof in proofs {
                try expect(Set(proof.keys) == fields, "proof shape changed")
                let id = try XCTUnwrap(proof["bookID"] as? Int)
                try expect(proof["publicWorkKey"] as? String == "book:\(id)", "public id guessed")
                try expect(proof["numericRoundTripBookID"] as? Int == id, "numeric roundtrip wrong")
                try expect(proof["canonicalRoot"] as? String == proof["numericRoundTripRoot"] as? String, "private returned root changed")
                try expect(proof["expectedBookIdArgument"] as? Int == 0, "positive expected-id fallback")
            }
            try expect(Set(proofs.compactMap { $0["suppliedWorkKey"] as? String }).count == 6, "duplicate cached proofs")
        }
        await check("genuine SQL rejects missing alias despite legacy positive-expected-id fallback") {
            var setup = try makeSetup(directory)
            let fallback = try OtzariaMaktabahBridge.shared.resolveBook(stableKey: "missing-alias", expectedBookId: 1)
            try expect(fallback?.id == 1, "fixture did not exercise original legacy fallback")
            setup.work = .init(locator: .init(backend: .otzaria, workKey: "missing-alias", position: .legacyLine(0)),
                title: setup.work.title, heTitle: nil, categories: [], description: nil)
            try await reject(setup)
        }
        await check("genuine SQL refuses numeric alias colliding with another actual filepath") {
            let setup = try makeSetup(directory, database: "numeric-ambiguous")
            try await reject(setup, contains: role == "candidate" ? "numeric public identity" : nil)
        }
        await check("genuine SQL refuses duplicate canonical path after slash normalization") {
            let setup = try makeSetup(directory, database: "canonical-ambiguous")
            let root = try XCTUnwrap(OtzariaMaktabahBridge.shared.resolveBook(stableKey: "book:1", expectedBookId: 0))
            try expect(root.id == 1, "numeric initial row missing")
            try expect(try OtzariaMaktabahBridge.shared.resolveBook(stableKey: root.backendLocator!.workKey, expectedBookId: 0) == nil,
                       "canonical path was not actually ambiguous")
            try await reject(setup)
        }
        await check("oversized original private source key is refused") {
            let setup = try makeSetup(directory, database: "oversized")
            try await reject(setup)
        }
        await check("original fixture database handles are genuinely read-only") {
            _ = try makeSetup(directory)
            do {
                try OtzariaMaktabahBridge.shared.requireDatabase().execute(query: "UPDATE book SET title='changed' WHERE id=1")
                throw ControlError.failed("read-only database accepted a write")
            } catch let error as ControlError { throw error } catch {}
        }
        for kind in ["sectionBook","segmentBook","previousBook","nextBook","foreignBackend","negativeSection",
                     "negativeSegment","negativePrevious","negativeNext","wrongPosition","duplicate","missingFocus"] {
            await check("refuse malformed raw source " + kind) {
                let setup = try makeSetup(directory)
                setup.coordinator.sectionTransform = { source in
                    switch kind {
                    case "sectionBook": return changed(source, root: locator(2,0))
                    case "previousBook": return changed(source, previous: .some(locator(2,0)))
                    case "nextBook": return changed(source, next: .some(locator(2,20)))
                    case "negativeSection": return changed(source, root: locator(1,-1))
                    case "negativePrevious": return changed(source, previous: .some(locator(1,-1)))
                    case "negativeNext": return changed(source, next: .some(locator(1,-1)))
                    case "duplicate": return changed(source, segments: source.segments + [source.segments.last!])
                    case "missingFocus": return changed(source, segments: [source.segments[0]])
                    default:
                        let original = source.segments.last!
                        let altered: TextLocator
                        switch kind {
                        case "foreignBackend": altered = .init(backend: .sefaria, workKey: "book:1", position: .legacyLine(5))
                        case "negativeSegment": altered = locator(1,-1)
                        case "wrongPosition": altered = .init(backend: .otzaria, workKey: "book:1", position: .canonicalRef("5"))
                        default: altered = locator(2,5)
                        }
                        return changed(source, segments: [source.segments[0],
                            .init(locator: altered, heRef: original.heRef, primaryText: original.primaryText, translation: nil)])
                    }
                }
                try await reject(setup)
            }
        }
        await check("fixture still requires two genuine distinct original catalog books") {
            let setup = try makeSetup(directory), first = setup.coordinator.roots[0].children[0]
            setup.coordinator.roots = [first]; try await reject(setup)
        }
        await check("fixture still rejects an empty actual TOC") {
            let setup = try makeSetup(directory); setup.coordinator.toc = []; try await reject(setup)
        }
        await check("fixture still rejects empty actual relationships") {
            let setup = try makeSetup(directory); setup.coordinator.relationships = []; try await reject(setup)
        }
        await check("initial selection URL must belong to the actual database owner") {
            let setup = try makeSetup(directory), access = OtzariaDatabaseAccessController.shared
            access.observation = .init(url: directory.appendingPathComponent("another.sqlite"), revision: access.observation.revision)
            try await reject(setup)
        }
        await check("changed original database generation during actual SQLite read refuses publication") {
            let setup = try makeSetup(directory), bridge = OtzariaMaktabahBridge.shared
            bridge.database!.afterRead = { query in
                if query.contains("NULLIF(TRIM") { bridge.database!.afterRead = nil; bridge.dbGeneration += 1 }
            }
            try await reject(setup)
        }
        await check("changed original profile after source read refuses publication") {
            let setup = try makeSetup(directory)
            setup.coordinator.afterSection = { OtzariaDataProfileRegistry.activeIdentity = .init(id: "replaced",version: 2) }
            try await reject(setup)
        }
        await check("changed original selection revision after source read refuses publication") {
            let setup = try makeSetup(directory)
            setup.coordinator.afterSection = {
                let access = OtzariaDatabaseAccessController.shared
                access.observation = .init(url: access.observation.url, revision: access.observation.revision + 1)
            }
            try await reject(setup)
        }
        await check("actual source display mode is observed and a translation mode is refused") {
            let setup = try makeSetup(directory); TextViewState.shared.readerTextMode = .translation
            try await reject(setup)
        }
        await check("already cancelled original witness performs no successful publication") {
            let setup = try makeSetup(directory)
            let task = Task { @MainActor in
                withUnsafeCurrentTask { $0?.cancel() }
                try await reject(setup)
            }
            try await task.value
        }
        for backend in [BackendID.sefaria, .sefariaEmbedded] {
            await check("unchanged " + backend.rawValue + " original navigation and source bytes") {
                let setup = try genericSetup(directory, backend: backend), result = try await WitnessHarness().run(setup)
                let reference = try dict(try dict(result["reference"])["expected"])
                try expect(reference["locator"] as? String == setup.source.locator.persistenceKey, "other engine identity changed")
                try expect(setup.coordinator.navigationCalls == 1, "other engine navigation not preserved")
                let original = try raw(result)
                if role == "candidate" { try expect(try array(original["contentsNavigation"]).count == 1, "actual navigation omitted") }
            }
        }
        let passed = outcomes.filter { $0["passed"] as? Bool == true }.count
        let result: [String: Any] = ["role":role, "passed":passed, "total":outcomes.count, "cases":outcomes]
        print("CONTROL_RESULT " + String(decoding: try stableJSON(result), as: UTF8.self))
        exit(passed == outcomes.count ? 0 : 1)
    }
}
