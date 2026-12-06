#!/usr/bin/env python3
"""Execute original openResult and source-configuration methods on the real Swift task runtime.

Library reads, source activation and navigation are explicit in-memory boundaries.
The original result, locator, version, mode and resolver code is compiled as-is.
This does not qualify a database, engine, native Reader or application UI.
"""
import argparse
import hashlib
import json
import pathlib
import re
import subprocess
import sys
import time

CONTROLLER = "Source/ZayitSearch/UnifiedSearchSessionController.swift"
PRESENTATION = "Source/ChavrusaText/Search/UI/GlobalSearchSessionPresentation.swift"
SOURCES = [
    "Source/Features/Search/Models/SearchResultItem.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/LibraryBackend/LibraryBackendProtocols.swift",
    "Source/Core/SearchEngine/SearchMode.swift",
    "Source/ZayitSearch/UnifiedSearchScope.swift",
    "Source/Otzaria/Search/OtzariaSearchMode.swift",
    "Source/Otzaria/Search/OtzariaSearchModels.swift",
    "Source/Otzaria/Compatibility/OtzariaSearchResultResolver.swift",
    "Source/ChavrusaText/Navigation/ReaderDestinationResolver.swift",
]
REFS = "Source/Sefaria/Domain/SefariaModels.swift"

HARNESS = r'''import Foundation

// Storage, source activation and navigation are explicit in-memory boundaries.
// The production methods, request configuration, result/locator/version DTOs,
// search modes and resolver are inserted/compiled unchanged by the driver.
protocol CopyableResult {
    var bookTitle: String { get }
    var page: Int { get }
    var part: Int { get }
    var attributedText: NSAttributedString { get }
}
extension NSAttributedString {
    func archivedData() throws -> Data { Data(string.utf8) }
    static func unarchiveSecure(from data: Data) -> NSAttributedString? {
        String(data: data, encoding: .utf8).map(NSAttributedString.init(string:))
    }
}
extension String { func convertToArabicDigits() -> String { self } }
@MainActor enum HistoryBoundary { static var enabled = true }
extension UserDefaults {
    @MainActor var recordSearchHistory: Bool { HistoryBoundary.enabled }
}
@MainActor final class BackendCoordinator {
    static let shared = BackendCoordinator()
    var activeBackendID: BackendID = .otzaria
    var generation: UInt64 = 10
    var activeCapabilities: BackendCapabilities = [.search]
    var usesNativeMaktabahDataPath: Bool { activeBackendID == .otzaria }
}
@MainActor enum OtzariaDataProfileRegistry {
    static var activeProfileID = "original-profile-fixture"
}
struct BooksData: Sendable, Equatable { let id: Int }
final class LibraryDataManager: @unchecked Sendable {
    static let shared = LibraryDataManager()
    var responses: [[BooksData]] = []
    var requested: [[Int]] = []
    var onLookup: (@MainActor (Int) -> Void)?
    func getBook(_ ids: [Int]) -> [BooksData] {
        requested.append(ids)
        let answer = responses.isEmpty ? [] : responses.removeFirst()
        if let onLookup { MainActor.assumeIsolated { onLookup(requested.count) } }
        return answer
    }
}
@MainActor enum MaktabahBackendAdapter {
    static func resolveBook(for locator: TextLocator, in library: LibraryDataManager) -> BooksData? {
        library.getBook([701]).first
    }
}
@MainActor final class LegacyIdentityRegistry {
    static let shared = LegacyIdentityRegistry()
    var received: [TextLocator] = []
    var shouldFail = false
    func id(for locator: TextLocator) throws -> Int {
        received.append(locator)
        if shouldFail { throw CocoaError(.coderInvalidValue) }
        return -1701
    }
}
struct NavigationCall: Equatable {
    let bookID: Int
    let contentID: Int
    let query: String
    let mode: SearchMode
    let distance: Int
    let recordHistory: Bool
    let terms: [String]?
    let version: LibraryTextVersionIntent
}
@MainActor final class NavigationRecorder {
    var calls: [NavigationCall] = []
    var zayitIDs: [String] = []
}
@MainActor final class iOSNavigationManager {
    let recorder: NavigationRecorder
    init(_ recorder: NavigationRecorder) { self.recorder = recorder }
    func openBook(_ book: BooksData, initialContentId: Int, searchText: String,
                  searchMode: SearchMode, nearDistance: Int, recordHistory: Bool,
                  highlightTerms: [String]?, textVersionIntent: LibraryTextVersionIntent) {
        recorder.calls.append(.init(bookID: book.id, contentID: initialContentId,
            query: searchText, mode: searchMode, distance: nearDistance,
            recordHistory: recordHistory, terms: highlightTerms, version: textVersionIntent))
    }
}
struct ZayitHitBoundary { let id: String }
@MainActor enum ZayitSearchReaderNavigationAdapter {
    static func open(_ hit: ZayitHitBoundary, using manager: iOSNavigationManager) {
        manager.recorder.zayitIDs.append(hit.id)
    }
}
struct MatchBoundary { var rawValue = "flexible" }
struct ZayitModelBoundary { var matchMode = MatchBoundary() }
struct ZayitSessionBoundary { var model = ZayitModelBoundary() }

@MainActor final class UnifiedSearchSessionController {
    var query = "בראשית"
    var scope: UnifiedSearchScope = .advanced
    var selectedBookIds: Set<Int> = []
    var hasSubmitted = true
    var submittedConfiguration: [String]?
    var configurationInvalidated = false
    var wasCancelled = false
    var searchGeneration = 20
    var errorMessage: String?
    var resultKitabFilter = ""
    var zayitHits: [String: ZayitHitBoundary] = [:]
    var zayitSession = ZayitSessionBoundary()
    var otzariaOrder: OtzariaSearchOrder = .catalogue
    var otzariaNegativeQuery = ""
    var otzariaScope: OtzariaSearchScope = .wordDistance
    var otzariaNegativeScope: OtzariaSearchScope = .wordDistance
    var otzariaWordMatchMode: OtzariaWordMatchMode = .all
    var otzariaWordMatchCount = 1
    var otzariaGrouping: OtzariaResultGrouping?
    var otzariaDistance = 7
    var otzariaNegativeDistance = 0
    var otzariaMatchNikud = false
    var otzariaMatchTaamim = false
    var otzariaEnablesPrefixes = false
    var otzariaEnablesSuffixes = false
    var otzariaEnablesSpellingVariants = false
    var otzariaEnablesAramaic = false
    var otzariaIgnoresQuotes = false
    var otzariaCustomSpacingText = ""
    var otzariaAlternativeWordsText = ""
    var sefariaMatchMode: LibrarySearchMatchMode = .exact
    var sefariaWordDistance = 0
    var sefariaSortOrder: LibrarySearchSortOrder = .relevance
    var sefariaReverseSort = false

__ORIGINAL_DECLARATIONS__
}

@MainActor final class WeakNavigation {
    weak var value: iOSNavigationManager?
}

@main @MainActor enum OpenResultLifecycleControls {
    static var results: [[String: Any]] = []

    static func item(table: String = "otzaria:701", archive: String = "Otzaria",
                     locator: TextLocator? = nil, hitID: String? = nil) -> SearchResultItem {
        .init(archive: archive, tableName: table, bookId: 93, bookTitle: "Original book",
              page: 42, part: 1, backendLocator: locator, highlightTerms: ["בְּרֵאשִׁית"],
              versionTitle: "Original edition", resultLanguage: "he", backendHitID: hitID)
    }

    static func checkCase(_ name: String, item selected: SearchResultItem = item(),
                          setup: (UnifiedSearchSessionController) -> Void = { _ in },
                          afterSelection: (UnifiedSearchSessionController) -> Void = { _ in },
                          expected: [NavigationCall] = [],
                          expectedLookups: [[Int]],
                          expectedZayit: [String] = [], expectError: Bool = false) async {
        let source = BackendCoordinator.shared
        source.activeBackendID = .otzaria; source.generation = 10
        OtzariaDataProfileRegistry.activeProfileID = "original-profile-fixture"
        HistoryBoundary.enabled = true
        let library = LibraryDataManager.shared
        library.responses = [[], [.init(id: 701)]]
        library.requested = []; library.onLookup = nil
        let registry = LegacyIdentityRegistry.shared
        registry.received = []; registry.shouldFail = false
        let session = UnifiedSearchSessionController()
        setup(session)
        session.submittedConfiguration = session.requestConfiguration
        let recorder = NavigationRecorder()
        let weakManager = WeakNavigation()
        do {
            let manager = iOSNavigationManager(recorder)
            weakManager.value = manager
            session.openResult(selected, using: manager)
            // No suspension: the inherited MainActor Task cannot start until
            // these mutations have completed. This fixes the race ordering.
            afterSelection(session)
        }
        let deadline = ContinuousClock.now + .seconds(3)
        while weakManager.value != nil, ContinuousClock.now < deadline {
            await Task.yield()
        }
        // The only remaining owner of this manager was the original Task.
        // Its release proves completion, including a guard that does no I/O.
        let completed = weakManager.value == nil
        let passed = completed && recorder.calls == expected
            && library.requested == expectedLookups
            && recorder.zayitIDs == expectedZayit
            && (session.errorMessage != nil) == expectError
        results.append([
            "name": name, "passed": passed, "originalTaskCompleted": completed,
            "actualNavigationCalls": recorder.calls.count, "expectedNavigationCalls": expected.count,
            "actualQueries": recorder.calls.map(\.query),
            "actualLookups": library.requested, "expectedLookups": expectedLookups,
            "actualZayitIDs": recorder.zayitIDs, "actualError": session.errorMessage ?? ""
        ])
    }

    static func expected(query: String = "בראשית", content: Int = 42,
                         mode: SearchMode = .near, distance: Int = 7,
                         version: LibraryTextVersionIntent = .providerDefault) -> NavigationCall {
        .init(bookID: 701, contentID: content, query: query, mode: mode, distance: distance,
              recordHistory: true, terms: ["בְּרֵאשִׁית"], version: version)
    }

    static func main() async throws {
        await checkCase("current_otzaria_fallback_preserves_selection",
                        expected: [expected()], expectedLookups: [[701], [701]])
        await checkCase("current_legacy_table_preserves_original_content_id", item: item(table: "b701", archive: "7"),
                        expected: [expected(content: 93)], expectedLookups: [[701], [701]])
        await checkCase("current_numeric_table_preserves_original_content_id", item: item(table: "701", archive: "7"),
                        expected: [expected(content: 93)], expectedLookups: [[701], [701]])
        await checkCase("unparseable_table_keeps_original_no_navigation", item: item(table: "missing"),
                        expectedLookups: [])
        await checkCase("missing_book_keeps_original_no_navigation",
                        setup: { _ in LibraryDataManager.shared.responses = [[], []] },
                        expectedLookups: [[701], [701]])

        await checkCase("cancelled_at_selection_is_rejected",
                        setup: { $0.wasCancelled = true }, expectedLookups: [])
        await checkCase("dirty_at_selection_is_rejected",
                        setup: { $0.configurationInvalidated = true }, expectedLookups: [])

        await checkCase("new_generation_rejects_queued_selection_before_lookup",
                        afterSelection: { $0.searchGeneration += 1 }, expectedLookups: [[701]])
        await checkCase("reset_rejects_queued_selection_even_without_submitted_configuration",
                        afterSelection: {
                            $0.searchGeneration += 1; $0.hasSubmitted = false
                            $0.submittedConfiguration = nil
                        }, expectedLookups: [[701]])
        await checkCase("changed_query_rejects_queued_selection_before_view_observation",
                        afterSelection: { $0.query = "אברהם" }, expectedLookups: [[701]])
        await checkCase("changed_books_reject_queued_selection",
                        afterSelection: { $0.selectedBookIds = [701] }, expectedLookups: [[701]])
        await checkCase("changed_mode_rejects_queued_selection",
                        afterSelection: { $0.scope = .fuzzy }, expectedLookups: [[701]])
        await checkCase("changed_advanced_option_rejects_queued_selection",
                        afterSelection: { $0.otzariaDistance = 19 }, expectedLookups: [[701]])
        await checkCase("changed_backend_rejects_queued_selection",
                        afterSelection: { _ in BackendCoordinator.shared.activeBackendID = .sefaria },
                        expectedLookups: [[701]])
        await checkCase("changed_backend_generation_rejects_queued_selection",
                        afterSelection: { _ in BackendCoordinator.shared.generation += 1 },
                        expectedLookups: [[701]])
        await checkCase("changed_profile_rejects_queued_selection",
                        afterSelection: { _ in OtzariaDataProfileRegistry.activeProfileID = "replacement-profile" },
                        expectedLookups: [[701]])
        await checkCase("cancelled_while_queued_is_rejected",
                        afterSelection: { $0.wasCancelled = true }, expectedLookups: [[701]])
        await checkCase("invalidated_then_restored_inputs_do_not_revive_selection",
                        afterSelection: { $0.configurationInvalidated = true }, expectedLookups: [[701]])

        await checkCase("equivalent_trimmed_query_keeps_exact_selected_query",
                        setup: { $0.query = "בראשית " }, afterSelection: { $0.query = "בראשית" },
                        expected: [expected(query: "בראשית ")], expectedLookups: [[701], [701]])
        await checkCase("loaded_result_filter_does_not_invalidate_navigation",
                        afterSelection: { $0.resultKitabFilter = "Original" },
                        expected: [expected()], expectedLookups: [[701], [701]])
        await checkCase("profile_change_during_lookup_is_rechecked_before_navigation",
                        setup: { _ in LibraryDataManager.shared.onLookup = { call in
                            if call == 2 { OtzariaDataProfileRegistry.activeProfileID = "replaced-during-lookup" }
                        } }, expectedLookups: [[701], [701]])
        await checkCase("backend_change_during_lookup_is_rechecked_before_navigation",
                        setup: { _ in LibraryDataManager.shared.onLookup = { call in
                            if call == 2 { BackendCoordinator.shared.generation += 1 }
                        } }, expectedLookups: [[701], [701]])

        await checkCase("immediate_resolved_result_keeps_original_navigation",
                        setup: { _ in LibraryDataManager.shared.responses = [[.init(id: 701)]] },
                        expected: [expected()], expectedLookups: [[701]])
        let locator = TextLocator(backend: .sefaria, workKey: "Genesis", position: .canonicalRef("Genesis 1:2"))
        await checkCase("immediate_locator_and_edition_keep_original_registry_route",
                        item: item(locator: locator),
                        setup: { _ in
                            BackendCoordinator.shared.activeBackendID = .sefaria
                            LibraryDataManager.shared.responses = [[.init(id: 701)]]
                        },
                        expected: [expected(content: -1701, distance: 10,
                                            version: .exact(.init(title: "Original edition", language: "he")))],
                        expectedLookups: [[701]])
        await checkCase("immediate_registry_error_keeps_original_error_route",
                        item: item(locator: locator),
                        setup: { _ in
                            LibraryDataManager.shared.responses = [[.init(id: 701)]]
                            LegacyIdentityRegistry.shared.shouldFail = true
                        }, expectedLookups: [[701]], expectError: true)
        await checkCase("zayit_current_hit_keeps_original_adapter",
                        item: item(archive: "Zayit", hitID: "current"),
                        setup: { $0.scope = .zayit; $0.zayitHits["current"] = .init(id: "source-hit") },
                        expectedLookups: [], expectedZayit: ["source-hit"])
        await checkCase("zayit_stale_hit_keeps_original_rejection",
                        item: item(archive: "Zayit", hitID: "stale"),
                        setup: { $0.scope = .zayit }, expectedLookups: [], expectError: true)

        let passed = results.filter { $0["passed"] as? Bool == true }.count
        let report: [String: Any] = [
            "scope": "original global-search navigation lifecycle with explicit in-memory library/navigation boundaries",
            "checks": results, "passed": passed, "total": results.count,
            "actualSwiftTaskScheduling": true, "nativeReaderDatabaseEngineOrUIExecuted": false
        ]
        let bytes = try JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        print(String(decoding: bytes, as: UTF8.self))
        exit(passed == results.count ? 0 : 1)
    }
}
'''

def digest(data):
    return hashlib.sha256(data).hexdigest()

def declaration(source, signature):
    matches = list(re.finditer(r"(?ms)^    " + re.escape(signature) + r" \{.*?^    \}", source))
    if len(matches) != 1:
        raise ValueError("Expected one complete original declaration: " + signature)
    match = matches[0]
    return match.group(), source[:match.start()].count("\n") + 1

def run(args):
    repo = args.repository.resolve()
    out = args.output.resolve()
    out.mkdir(parents=True, exist_ok=False)
    stage = out / "sources"
    stage.mkdir()
    git = ["git", "-C", str(repo)]
    head = subprocess.check_output(git + ["rev-parse", args.baseline_ref], text=True).strip()
    def original(path):
        return subprocess.check_output(git + ["show", head + ":" + path])
    controller = (repo / CONTROLLER).read_bytes() if args.variant == "candidate" else original(CONTROLLER)
    presentation = original(PRESENTATION)
    manifest = {
        "baseline": head, "variant": args.variant, "scope": __doc__,
        "controllerSHA256": digest(controller), "presentationSHA256": digest(presentation),
        "declarations": [], "inputs": [],
    }
    declarations = []
    for role, source, signatures in [
        ("controller", controller, [
            "func openResult(_ item: SearchResultItem, using manager: iOSNavigationManager)",
            "func resolveBook(from item: SearchResultItem) -> BooksData?",
            "var isSefaria: Bool",
            "var searchModeForReader: SearchMode",
            "var nearDistanceForReader: Int",
        ]),
        ("presentation", presentation, [
            "var supportsSefariaOptions: Bool", "var requestConfiguration: [String]", "var resultsAreDirty: Bool",
        ]),
    ]:
        for signature in signatures:
            text, line = declaration(source.decode("utf-8"), signature)
            declarations.append(text)
            manifest["declarations"].append({
                "role": role, "signature": signature, "line": line,
                "sha256": digest(text.encode()), "verbatim": True,
            })
    for path in SOURCES + [REFS]:
        data = original(path)
        source_data = data
        name = pathlib.Path(path).name
        if path == REFS:
            marker = b"enum SefariaRef {"
            if data.count(marker) != 1:
                raise ValueError("Original SefariaRef declaration is not unique")
            data = b"import Foundation\n" + data[data.index(marker):]
            name = "OriginalSefariaRef.swift"
        (stage / name).write_bytes(data)
        manifest["inputs"].append({
            "path": path, "sourceSHA256": digest(source_data), "compiledSHA256": digest(data),
            "sourceBytes": len(source_data), "compiledCompleteFile": path != REFS,
        })
    harness = HARNESS.replace("__ORIGINAL_DECLARATIONS__", "\n\n".join(declarations))
    (stage / "OpenResultLifecycleControls.swift").write_text(harness, encoding="utf-8")
    manifest["harnessSHA256"] = digest(HARNESS.encode())
    manifest["compiledHarnessSHA256"] = digest(harness.encode())
    manifest["driverSHA256"] = digest(pathlib.Path(__file__).read_bytes())
    (out / "INPUTS.json").write_text(json.dumps(manifest, ensure_ascii=False, indent=2) + "\n")
    started = time.monotonic()
    version = subprocess.run([str(args.swiftc), "--version"], capture_output=True, text=True, timeout=10)
    (out / "swift-version.txt").write_text(version.stdout + version.stderr)
    args.module_cache.mkdir(parents=True, exist_ok=True)
    command = [
        str(args.swiftc), "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors",
        "-parse-as-library", "-module-cache-path", str(args.module_cache.resolve()),
    ] + [str(p) for p in sorted(stage.glob("*.swift"))] + ["-o", str(out / "controls")]
    (out / "COMMAND.json").write_text(json.dumps(command, indent=2) + "\n")
    result = {
        "variant": args.variant, "baseline": head, "controllerSHA256": digest(controller),
        "toolchain": version.stdout.strip(), "scope": __doc__,
    }
    compiled = subprocess.run(command, capture_output=True, timeout=150)
    (out / "compile.stdout").write_bytes(compiled.stdout)
    (out / "compile.stderr").write_bytes(compiled.stderr)
    result["compileExit"] = compiled.returncode
    exit_code = compiled.returncode
    if compiled.returncode == 0:
        executed = subprocess.run([str(out / "controls")], capture_output=True, timeout=30)
        (out / "run.stdout").write_bytes(executed.stdout)
        (out / "run.stderr").write_bytes(executed.stderr)
        actual = json.loads(executed.stdout)
        result.update(runtime=actual, runExit=executed.returncode, binarySHA256=digest((out / "controls").read_bytes()))
        exit_code = executed.returncode
    result["elapsedSeconds"] = time.monotonic() - started
    result["exitCode"] = exit_code
    (out / "RESULT.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n")
    print(json.dumps({
        "variant": args.variant, "compileExit": result["compileExit"], "runExit": result.get("runExit"),
        "passed": result.get("runtime", {}).get("passed"), "total": result.get("runtime", {}).get("total"),
        "elapsedSeconds": result["elapsedSeconds"],
    }))
    return exit_code

if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--repository", required=True, type=pathlib.Path)
    parser.add_argument("--variant", choices=["baseline", "candidate"], required=True)
    parser.add_argument("--baseline-ref", default="3c948a5e35c9f4f1f3567a36093dc487b6c9a18b")
    parser.add_argument("--output", required=True, type=pathlib.Path)
    parser.add_argument("--module-cache", required=True, type=pathlib.Path)
    parser.add_argument("--swiftc", required=True, type=pathlib.Path)
    sys.exit(run(parser.parse_args()))
