#!/usr/bin/env python3
"""Original Library filtering/pagination component regression.

Whole original Pagination/Filter extensions and 11 original dependencies are
compiled unchanged. The receiver retains verbatim original fields/observers,
availability dispatch, setBaseCategories and buildBookLookup; the original
SerialTaskQueue is used and drained. Catalog/filter metadata ports are explicit
memory fixtures. Five original LibraryDataManager filtering methods are retained
verbatim. UIKit preparation/callback bodies run in declared value-only shells.
No database, download, original native campaign, UIKit render or App claim.
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import platform
import plistlib
import subprocess
import sys
from pathlib import Path

PRODUCT = "Source/Features/Library/ViewModel/Extensions/PaginationLibrary.swift"
WHOLE = [
    PRODUCT,
    "Source/Features/Library/ViewModel/Extensions/FilterLibrary.swift",
    "Source/Features/Library/Models/CategoryData.swift",
    "Source/Features/Library/Models/BooksData.swift",
    "Source/LibraryBackend/LibraryBackendModels.swift",
    "Source/Core/AppCoordinator/AppMode.swift",
    "Source/Features/Library/Models/LibraryFilterMode.swift",
    "Source/Features/Library/Models/LibraryUpdate.swift",
    "Source/Core/TextProcessing/StringInterner.swift",
    "Source/Core/TextProcessing/String+Arabic.swift",
    "Source/ChavrusaText/SharedOriginal/TextProcessing/String+ArabicDigits.swift",
    "Source/Extensions/RandomAccessCollection+Insertion.swift",
    "Source/Core/SearchEngine/SerialTaskQueue.swift",
]
VM = "Source/Features/Library/ViewModel/LibraryViewModel.swift"
DM = "Source/Features/Library/Database/LibraryDataManager.swift"
CLEANING = "Source/Core/TextProcessing/String+TextCleaning.swift"
WRAPPER = "Source/Features/Library/iOS/LibraryViewControllerWrapper.swift"
CONTROLLER = "Source/Features/Library/iOS/iOSLibraryViewController.swift"
HIERARCHY = "Source/UI/iOS/Views/Common/iOSHierarchicalCollectionViewController.swift"
CATALOG = "Source/Features/Library/Models/Library.xcstrings"
REFERENCES = [VM, DM, CLEANING, WRAPPER, CONTROLLER, HIERARCHY,
              "Source/Features/Library/iOS/iOSLibraryView.swift", CATALOG]
BUNDLE_ID = "org.otz.completion.library.author-pagination.29cba681"


def expected_inventories():
    """Fixed, independently counted control identities; never infer from output."""
    product = []
    setup = [("runtime", "own-real-bundle"), ("runtime", "own-defaults-empty-before")]

    def add(group, names):
        product.extend((group, name) for name in names)

    def page(group, phase):
        add(group, [phase + "." + name for name in [
            "display-count", "ordered-original-ids", "original-total-getter",
            "original-more-getter", "wrapper-more-value", "wrapper-remaining-value"]])

    for availability in ["managed", "archive"]:
        for query in ["author", "book-title"]:
            group = "downloaded-" + query + "-" + availability
            setup.extend((group, name) for name in [
                "search-task-drained", "actual-archive-metadata-read", "selected-availability-route"])
            add(group, ["searched-cache-cleared-by-original", "original-filtered-author-count",
                        "original-hierarchy-retained", "original-hierarchy-books-retained"])
            page(group, "page-one")
            add(group, ["downloaded-book-ids-page-one"])
            page(group, "page-two")
            page(group, "last-page")
            add(group, ["exhausted-original-load-is-idempotent"])
            page(group, "query-cleared")
            page(group, "downloaded-disabled")
            add(group, ["actual-combine-reload-published", "actual-combine-search-expansion-published",
                        "no-new-publication-kind"])
    for group in ["exact-page", "no-downloaded-authors", "no-query-matches"]:
        page(group, "result")
        add(group, ["direct-original-hook-keeps-terminal-ids"])
    page("ordinary-author-search", "page-one")
    page("ordinary-author-search", "last-page")
    add("ordinary-category", ["all-original-filtered-roots-visible", "no-author-more-affordance",
                              "wrapper-no-author-more-affordance"])
    for group in ["retained-author-to-favorites", "retained-author-to-history"]:
        add(group, ["actual-original-flat-transition", "prior-author-filter-retained",
                    "original-flat-category-id", "original-flat-book-id",
                    "flat-downloaded-original-more-preserved", "flat-downloaded-wrapper-preserved",
                    "lookup-original-queue-completed", "flat-downloads-off-existing-getter-preserved",
                    "flat-downloads-off-book-retained"])
    for index in range(8):
        for mode in ["author", "category"]:
            add(f"truth-{index}-{mode}", ["all-original-flag-combinations", "unchanged-original-total-getter"])
    setup.extend([("runtime", "own-defaults-empty-after"), ("runtime", "unique-check-names")])
    assert len(product) == 242 and len(set(product)) == 242
    assert len(setup) == 16 and len(set(setup)) == 16
    return product, setup


EXPECTED_PRODUCT, EXPECTED_SETUP = expected_inventories()


def validate_cases(cases):
    errors = []
    for key, expected in [("checks", EXPECTED_PRODUCT), ("setup", EXPECTED_SETUP)]:
        rows = cases.get(key, [])
        actual = [(row.get("group"), row.get("name")) for row in rows]
        if actual != expected:
            errors.append(f"Incomplete or changed {key} inventory: {len(actual)} vs required {len(expected)}")
        if any(type(row.get("passed")) is not bool or row.get("passed") != (row.get("actual") == row.get("expected")) for row in rows):
            errors.append("Inconsistent raw " + key + " verdict")
    failures = sum(row.get("passed") is False for row in cases.get("checks", []))
    if cases.get("failed") != failures or cases.get("passed") != len(EXPECTED_PRODUCT) - failures:
        errors.append("Product counts do not match the complete fixed inventory")
    if cases.get("setup_errors") != [row for row in cases.get("setup", []) if not row.get("passed")]:
        errors.append("Setup error list does not match raw setup controls")
    return errors


def sha(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def lex(source: str, start: int):
    """Yield code characters/offsets, excluding comments and string contents."""
    i = start
    while i < len(source):
        if source.startswith("//", i):
            end = source.find("\n", i)
            i = len(source) if end < 0 else end
        elif source.startswith("/*", i):
            depth = 1
            i += 2
            while depth and i < len(source):
                if source.startswith("/*", i): depth += 1; i += 2
                elif source.startswith("*/", i): depth -= 1; i += 2
                else: i += 1
            if depth: raise ValueError("Unclosed source comment")
        elif source[i] == '"':
            i += 1
            while i < len(source):
                if source[i] == "\\": i += 2
                elif source[i] == '"': i += 1; break
                else: i += 1
        else:
            yield i, source[i]
            i += 1


def member(source: str, marker: str) -> tuple[str, int, int]:
    assert source.count(marker) == 1, (marker, source.count(marker))
    start = source.index(marker)
    paren = square = 0
    opening = None
    for i, ch in lex(source, start):
        if ch == "(": paren += 1
        elif ch == ")": paren -= 1
        elif ch == "[": square += 1
        elif ch == "]": square -= 1
        elif ch == "{" and paren == square == 0:
            opening = i
            break
    assert opening is not None, marker
    depth = 0
    for i, ch in lex(source, opening):
        if ch == "{": depth += 1
        elif ch == "}":
            depth -= 1
            if depth == 0: return source[start:i + 1], start, i + 1
    raise ValueError("Unclosed original member: " + marker)


PORTS = r'''import Foundation
import Synchronization

// Test-only metadata endpoints. These do not open a catalog/archive/database.
final class FixtureMetadata: Sendable {
    static let shared = FixtureMetadata()
    struct State: Sendable {
        var downloaded: Set<Int> = []
        var offlineManagement = true
        var archiveReads = 0
        var policyReads = 0
        var adapterReads = 0
    }
    private let state = Mutex(State())
    func configure(downloaded: Set<Int>, offline: Bool) {
        state.withLock { $0 = State(downloaded: downloaded, offlineManagement: offline) }
    }
    var offline: Bool { state.withLock { $0.offlineManagement } }
    func archiveContains(_ id: Int) -> Bool {
        state.withLock { $0.archiveReads += 1; return $0.downloaded.contains(id) }
    }
    func policyRead() { state.withLock { $0.policyReads += 1 } }
    func adapterRead() { state.withLock { $0.adapterReads += 1 } }
    var counts: [String: Int] { state.withLock { ["archive": $0.archiveReads, "policy": $0.policyReads, "adapter": $0.adapterReads] } }
}
enum OtzariaLibraryPolicy {
    static func isBookDownloaded(_ book: BooksData) -> Bool? {
        FixtureMetadata.shared.policyRead()
        return nil // Explicit fixture selects the original legacy archive fallback.
    }
}
enum OtzariaLibraryDataAdapter {
    static func filterIntegratedIfEnabled(base: [CategoryData]) -> [CategoryData]? {
        FixtureMetadata.shared.adapterRead()
        return nil // Original hierarchy filter below is executed, not replaced.
    }
}
final class BookArchiveIntegrator: Sendable {
    static let shared = BookArchiveIntegrator()
    func isBookIntegrated(_ book: BooksData) -> Bool { FixtureMetadata.shared.archiveContains(book.id) }
}
final class LibraryOfflineAvailabilityController: Sendable {
    static let shared = LibraryOfflineAvailabilityController()
    var supportsWorkOfflineManagement: Bool { FixtureMetadata.shared.offline }
    func isInstalled(workKey: String, backendID: BackendID) -> Bool {
        fatalError("Unused backend availability route; fixture uses original nil-locator books")
    }
}
final class HistoryViewModel: Sendable {
    static let shared = HistoryViewModel()
    struct State: Sendable { var favorites: [BooksData] = []; var history: [BooksData] = [] }
    private let state = Mutex(State())
    var favoriteBooks: [BooksData] { state.withLock { $0.favorites } }
    var historyBooks: [BooksData] { state.withLock { $0.history } }
    func fixtureConfigure(favorites: [BooksData], history: [BooksData]) {
        state.withLock { $0 = State(favorites: favorites, history: history) }
    }
}
'''

DRIVER = r'''import Foundation
import Combine

struct Check: Codable {
    let group: String
    let name: String
    let actual: String
    let expected: String
    let passed: Bool
}
@MainActor final class Recorder {
    var checks: [Check] = []
    var setup: [Check] = []
    func check<T: Equatable>(_ group: String, _ name: String, _ actual: T, _ expected: T) {
        checks.append(Check(group: group, name: name, actual: String(reflecting: actual), expected: String(reflecting: expected), passed: actual == expected))
    }
    func qualify<T: Equatable>(_ group: String, _ name: String, _ actual: T, _ expected: T) {
        setup.append(Check(group: group, name: name, actual: String(reflecting: actual), expected: String(reflecting: expected), passed: actual == expected))
    }
}

@MainActor func makeModel(installed: Int = 230, offline: Bool = true) -> LibraryViewModel {
    FixtureMetadata.shared.configure(downloaded: Set((1...max(installed, 1)).prefix(installed).map { $0 * 10 + 1 }), offline: offline)
    let roots = (1...260).map { i in
        let category = CategoryData(id: 1000 + i, name: "מחבר \(i)", level: 1, order: i)
        category.children = [
            BooksData(id: i * 10 + 1, book: "שיעור \(i)", archive: 1, muallif: i),
            BooksData(id: i * 10 + 2, book: "נוסף \(i)", archive: 1, muallif: i)
        ]
        return category
    }
    LibraryDataManager.shared.fixtureSetRoots(roots)
    HistoryViewModel.shared.fixtureConfigure(favorites: [], history: [])
    let model = LibraryViewModel()
    model._authorHierarchy = roots
    model._hasBuiltAuthorHierarchy = true
    model.baseCategories = roots
    model.viewMode = .author
    return model
}

@MainActor func drain(_ model: LibraryViewModel) async {
    // Await original scheduled search; then append only an observational no-op
    // barrier to the original SerialTaskQueue after its original lookup work.
    await model.searchTask?.value
    let barrier = model.lookupQueue.enqueue {}
    await barrier.value
}

@MainActor func probe(_ model: LibraryViewModel) -> iOSLibraryViewController {
    let controller = iOSLibraryViewController()
    controller.viewModel = model
    OriginalWrapperPreparation.refresh(controller, model: model)
    return controller
}

@MainActor func snapshot(_ r: Recorder, _ group: String, _ phase: String,
                         _ model: LibraryViewModel, count: Int, total: Int,
                         expectedIDs: [Int], more: Bool) {
    let ui = probe(model)
    r.check(group, phase + ".display-count", model.displayedCategories.count, count)
    r.check(group, phase + ".ordered-original-ids", model.displayedCategories.map(\.id), expectedIDs)
    r.check(group, phase + ".original-total-getter", model.totalAuthorCount, total)
    r.check(group, phase + ".original-more-getter", model.hasMoreAuthors, more)
    r.check(group, phase + ".wrapper-more-value", ui.showLoadMore, more)
    r.check(group, phase + ".wrapper-remaining-value", ui.loadMoreCount, total - count)
}

@MainActor func searchedPages(_ r: Recorder, query: String, offline: Bool) async {
    let group = "downloaded-" + (query == "מחבר" ? "author" : "book-title") + (offline ? "-managed" : "-archive")
    let model = makeModel(offline: offline)
    var publications: [String] = []
    let subscription = model.updateSubject.sink { event in
        switch event {
        case .reloadData: publications.append("reload")
        case .expandItem: publications.append("expand")
        default: publications.append("unexpected")
        }
    }
    model.showOnlyDownloaded = true
    model.performSearch(query)
    await drain(model)
    r.qualify(group, "search-task-drained", model.searchTask != nil, true)
    r.qualify(group, "actual-archive-metadata-read", FixtureMetadata.shared.counts["archive", default: 0] > 0, true)
    r.qualify(group, "selected-availability-route", FixtureMetadata.shared.counts[offline ? "policy" : "adapter", default: 0] > 0, true)
    r.check(group, "searched-cache-cleared-by-original", model._cachedDisplayedCategories.count, 0)
    r.check(group, "original-filtered-author-count", model._allFilteredAuthors.count, 230)
    r.check(group, "original-hierarchy-retained", model._authorHierarchy.map(\.id), Array(1001...1260))
    r.check(group, "original-hierarchy-books-retained", model._authorHierarchy.allSatisfy { $0.children.count == 2 }, true)
    snapshot(r, group, "page-one", model, count: 100, total: 230, expectedIDs: Array(1001...1100), more: true)
    r.check(group, "downloaded-book-ids-page-one", model.displayedCategories.flatMap(\.allBooks).map(\.id), (1...100).map { $0 * 10 + 1 })
    probe(model).didSelectLoadMore() // Exact original hook, directly invoked; no rendered UI claim.
    await drain(model)
    snapshot(r, group, "page-two", model, count: 200, total: 230, expectedIDs: Array(1001...1200), more: true)
    probe(model).didSelectLoadMore()
    await drain(model)
    snapshot(r, group, "last-page", model, count: 230, total: 230, expectedIDs: Array(1001...1230), more: false)
    probe(model).didSelectLoadMore()
    await drain(model)
    r.check(group, "exhausted-original-load-is-idempotent", model.displayedCategories.map(\.id), Array(1001...1230))
    model.performSearch("")
    await drain(model)
    snapshot(r, group, "query-cleared", model, count: 100, total: 230, expectedIDs: Array(1001...1100), more: true)
    model.showOnlyDownloaded = false
    await drain(model)
    snapshot(r, group, "downloaded-disabled", model, count: 100, total: 260, expectedIDs: Array(1001...1100), more: true)
    r.check(group, "actual-combine-reload-published", publications.contains("reload"), true)
    r.check(group, "actual-combine-search-expansion-published", publications.contains("expand"), true)
    r.check(group, "no-new-publication-kind", publications.contains("unexpected"), false)
    subscription.cancel()
}

@MainActor func boundaryPages(_ r: Recorder, installed: Int, query: String, label: String) async {
    let model = makeModel(installed: installed)
    model.showOnlyDownloaded = true
    model.performSearch(query)
    await drain(model)
    let expectedCount = query == "אין-כזה" ? 0 : installed
    let ids = expectedCount == 0 ? [] : Array(1001...(1000 + expectedCount))
    snapshot(r, label, "result", model, count: expectedCount, total: expectedCount, expectedIDs: ids, more: false)
    probe(model).didSelectLoadMore()
    await drain(model)
    r.check(label, "direct-original-hook-keeps-terminal-ids", model.displayedCategories.map(\.id), ids)
}

@MainActor func ordinaryPages(_ r: Recorder) async {
    let model = makeModel()
    model.performSearch("מחבר")
    await drain(model)
    snapshot(r, "ordinary-author-search", "page-one", model, count: 100, total: 260, expectedIDs: Array(1001...1100), more: true)
    probe(model).didSelectLoadMore()
    probe(model).didSelectLoadMore()
    await drain(model)
    snapshot(r, "ordinary-author-search", "last-page", model, count: 260, total: 260, expectedIDs: Array(1001...1260), more: false)
    model.viewMode = .category
    model.showOnlyDownloaded = true
    await drain(model)
    r.check("ordinary-category", "all-original-filtered-roots-visible", model.displayedCategories.map(\.id), Array(1001...1230))
    r.check("ordinary-category", "no-author-more-affordance", model.hasMoreAuthors, false)
    r.check("ordinary-category", "wrapper-no-author-more-affordance", probe(model).showLoadMore, false)
}

@MainActor func flatTransition(_ r: Recorder, history: Bool) async {
    let group = history ? "retained-author-to-history" : "retained-author-to-favorites"
    let model = makeModel()
    model.showOnlyDownloaded = true
    model.performSearch("מחבר")
    await drain(model)
    let favorite = BooksData(id: 9001, book: "מחבר שמור", archive: 2, muallif: 1)
    let recent = BooksData(id: 9002, book: "מחבר אחרון", archive: 2, muallif: 2)
    HistoryViewModel.shared.fixtureConfigure(favorites: [favorite], history: [recent])
    model.applyFilter(history ? .history : .favorites)
    await drain(model)
    model.showOnlyDownloaded = true
    await drain(model)
    r.check(group, "actual-original-flat-transition", model.isFlatMode, true)
    // Original applyFilter clears downloaded first: its didSet refreshes all
    // 260 matching authors before isFlatMode becomes true. That retained array
    // must not make the downloaded flat-mode getter expose another page.
    r.check(group, "prior-author-filter-retained", model._allFilteredAuthors.count, 260)
    r.check(group, "original-flat-category-id", model.displayedCategories.map(\.id), [history ? -2 : -1])
    r.check(group, "original-flat-book-id", model.displayedCategories.flatMap(\.allBooks).map(\.id), [history ? 9002 : 9001])
    r.check(group, "flat-downloaded-original-more-preserved", model.hasMoreAuthors, false)
    r.check(group, "flat-downloaded-wrapper-preserved", probe(model).showLoadMore, false)
    r.check(group, "lookup-original-queue-completed", model.bookLookup[history ? recent.book : favorite.book]?.book.id, history ? 9002 : 9001)
    model.showOnlyDownloaded = false
    await drain(model)
    // Preserve the existing getter contract here; this is not a claim that
    // the whole flat-mode UI is accepted or changed by this bounded correction.
    r.check(group, "flat-downloads-off-existing-getter-preserved", model.hasMoreAuthors, true)
    r.check(group, "flat-downloads-off-book-retained", model.displayedCategories.flatMap(\.allBooks).map(\.id), [history ? 9002 : 9001])
}

@MainActor func truthTable(_ r: Recorder) async {
    // Fixed independent total-source expectations, not read from source text.
    let table: [(downloaded: Bool, flat: Bool, empty: Bool, more: Bool, totalGetter: Int)] = [
        (false, false, false, true, 210),
        (false, false, true, true, 260),
        (false, true, false, true, 210),
        (false, true, true, true, 260),
        (true, false, false, true, 210),
        (true, false, true, false, 80),
        (true, true, false, false, 210),
        (true, true, true, false, 80)
    ]
    for (index, entry) in table.enumerated() {
        for author in [true, false] {
            let model = makeModel()
            model.viewMode = author ? .author : .category
            model.showOnlyDownloaded = entry.downloaded
            model.isFlatMode = entry.flat
            model.performSearch(entry.empty ? "" : "מחבר")
            await drain(model)
            // Explicit accessor contract fixture. The real pipeline is tested
            // separately above; no scheduled original work remains before seeding.
            model._cachedDisplayedCategories = Array(model._authorHierarchy.prefix(80))
            model._allFilteredAuthors = Array(model._authorHierarchy.prefix(210))
            model._displayedAuthorCount = 100
            model._displayedFilteredCount = 100
            let group = "truth-\(index)-" + (author ? "author" : "category")
            r.check(group, "all-original-flag-combinations", model.hasMoreAuthors, author && entry.more)
            r.check(group, "unchanged-original-total-getter", model.totalAuthorCount, entry.totalGetter)
        }
    }
}

@main @MainActor enum LibraryPaginationProof {
    static func main() async throws {
        let r = Recorder()
        let identifier = Bundle.main.bundleIdentifier ?? ""
        r.qualify("runtime", "own-real-bundle", identifier, "org.otz.completion.library.author-pagination.29cba681")
        r.qualify("runtime", "own-defaults-empty-before", UserDefaults.standard.persistentDomain(forName: identifier)?.isEmpty ?? true, true)
        for offline in [true, false] {
            await searchedPages(r, query: "מחבר", offline: offline)
            await searchedPages(r, query: "שיעור", offline: offline)
        }
        await boundaryPages(r, installed: 100, query: "מחבר", label: "exact-page")
        await boundaryPages(r, installed: 0, query: "מחבר", label: "no-downloaded-authors")
        await boundaryPages(r, installed: 230, query: "אין-כזה", label: "no-query-matches")
        await ordinaryPages(r)
        await flatTransition(r, history: false)
        await flatTransition(r, history: true)
        await truthTable(r)
        r.qualify("runtime", "own-defaults-empty-after", UserDefaults.standard.persistentDomain(forName: identifier)?.isEmpty ?? true, true)
        r.qualify("runtime", "unique-check-names", Set(r.checks.map { $0.group + "/" + $0.name }).count, r.checks.count)
        let failed = r.checks.filter { !$0.passed }.count
        let setupErrors = r.setup.filter { !$0.passed }
        let payload: [String: Any] = [
            "checks": try JSONSerialization.jsonObject(with: JSONEncoder().encode(r.checks)),
            "setup": try JSONSerialization.jsonObject(with: JSONEncoder().encode(r.setup)),
            "setup_errors": try JSONSerialization.jsonObject(with: JSONEncoder().encode(setupErrors)),
            "passed": r.checks.count - failed, "failed": failed,
            "bundle_identifier": identifier,
            "boundary": "Original filtering/pagination/model and Combine/SerialTaskQueue component; explicit memory metadata and UIKit value/callback receivers. No DB, download, UIKit rendering, App/native campaign or release acceptance."
        ]
        let data = try JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys])
        try data.write(to: URL(fileURLWithPath: CommandLine.arguments[1]), options: .atomic)
        print("PRODUCT \(r.checks.count - failed) PASS / \(failed) FAIL; SETUP \(r.setup.count - setupErrors.count) PASS / \(setupErrors.count) FAIL")
        exit(failed == 0 && setupErrors.isEmpty ? 0 : 1)
    }
}
'''


def prepare(repo: Path, out: Path):
    inputs = out / "inputs"
    generated = out / "generated"
    inputs.mkdir(parents=True)
    generated.mkdir()
    source = {}
    manifest = {"whole_sources": WHOLE, "source_inputs": {}, "extractions": [], "generated": {}}
    inventory = {"product_count": 242, "setup_count": 16,
                 "product": EXPECTED_PRODUCT, "setup": EXPECTED_SETUP}
    inventory_bytes = (json.dumps(inventory, indent=2) + "\n").encode()
    (out / "EXPECTED-INVENTORY.json").write_bytes(inventory_bytes)
    manifest["expected_inventory_sha256"] = sha(inventory_bytes)
    for path in WHOLE + REFERENCES:
        raw = (repo / path).read_bytes()
        target = inputs / path
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_bytes(raw)
        source[path] = raw.decode("utf-8")
        manifest["source_inputs"][path] = {"sha256": sha(raw), "bytes": len(raw), "git_blob": hashlib.sha1(b"blob " + str(len(raw)).encode() + b"\0" + raw).hexdigest()}
    runner = Path(__file__).read_bytes()
    (inputs / "LibraryAuthorPaginationControls.py").write_bytes(runner)
    manifest["runner_sha256"] = sha(runner)

    def take(path: str, marker: str):
        text, start, end = member(source[path], marker)
        manifest["extractions"].append({"path": path, "marker": marker, "start": start, "end": end, "sha256": sha(text.encode())})
        return text

    def line(path: str, prefix: str):
        candidates = [x for x in source[path].splitlines() if x.startswith(prefix)]
        assert len(candidates) == 1, (path, prefix, candidates)
        text = candidates[0]
        start = source[path].index(text)
        manifest["extractions"].append({"path": path, "marker": prefix, "start": start, "end": start + len(text), "sha256": sha(text.encode())})
        return text

    vm_lines = [
        "    let dataManager:", "    let historyManager:", "    var filterMode:", "    var isFlatMode:",
        "    var searchTask:", "    let updateSubject =", "    var updateTrigger:", "    var bookLookup:",
        "    let lookupQueue =", "    var _cachedDisplayedCategories:", "    var _authorHierarchy:",
        "    var _hasBuiltAuthorHierarchy =", "    let authorPageSize =", "    var _displayedAuthorCount:",
        "    var _allFilteredAuthors:", "    var _displayedFilteredCount:",
    ]
    vm_blocks = ["    var displayedCategories:", "    var showOnlyDownloaded:", "    var searchQuery:",
                 "    var viewMode:", "    var baseCategories:", "    func isBookDownloaded(",
                 "    func setBaseCategories(", "    func buildBookLookup("]
    vm = "import Foundation\nimport Combine\nimport Observation\n\n// Explicit receiver; omitted full App/backend lifecycle is not executed.\n@MainActor @Observable final class LibraryViewModel {\n"
    vm += "\n".join(line(VM, x) for x in vm_lines) + "\n"
    vm += "\n\n".join(take(VM, x) for x in vm_blocks) + "\n}\n"
    dm = "import Foundation\nimport Synchronization\n\n// Explicit read-only metadata receiver; original filtering methods below.\nfinal class LibraryDataManager: Sendable {\n    static let shared = LibraryDataManager()\n    private struct FixtureCatalogState: Sendable { var allRootCategories: [CategoryData] = [] }\n    private let state = Mutex(FixtureCatalogState())\n    func fixtureSetRoots(_ roots: [CategoryData]) { state.withLock { $0.allRootCategories = roots } }\n    func buildAuthorHierarchy() -> [CategoryData] { fatalError(\"Unused database author builder; original hierarchy is prefilled in this fixture\") }\n"
    dm += "\n\n".join(take(DM, x) for x in ["    var allRootCategories: [CategoryData] {", "    func filterContent(", "    func filterCategory(", "    func filterAuthorHierarchy(", "    private func applyHierarchyFilter(", "    func filterIntegrated("]) + "\n}\n"
    cleaning = "import Foundation\nextension String {\n" + take(CLEANING, "    func removingHarakat()") + "\n}\n"
    fragment = "\n".join([
        "        let showLoadMore = context.coordinator.viewModel.hasMoreAuthors",
        "        let loadMoreCount = context.coordinator.viewModel.totalAuthorCount - context.coordinator.viewModel.displayedCategories.count",
        "        uiViewController.showLoadMore = showLoadMore",
        "        uiViewController.loadMoreCount = loadMoreCount",
    ])
    assert source[WRAPPER].count(fragment) == 1
    start = source[WRAPPER].index(fragment)
    manifest["extractions"].append({"path": WRAPPER, "marker": "four original update value assignments", "start": start, "end": start + len(fragment), "sha256": sha(fragment.encode())})
    consumer = "import Foundation\n@MainActor class PaginationControllerBase { func didSelectLoadMore() { fatalError(\"Original override must be selected\") } }\n@MainActor final class iOSLibraryViewController: PaginationControllerBase {\n    var viewModel: LibraryViewModel?\n"
    consumer += line(HIERARCHY, "    var loadMoreCount:") + "\n" + line(HIERARCHY, "    var showLoadMore:") + "\n"
    consumer += take(CONTROLLER, "    override func didSelectLoadMore()") + "\n}\n"
    consumer += "@MainActor enum OriginalWrapperPreparation {\n    struct Coordinator { let viewModel: LibraryViewModel }\n    struct Context { let coordinator: Coordinator }\n    static func refresh(_ uiViewController: iOSLibraryViewController, model: LibraryViewModel) {\n        let context = Context(coordinator: Coordinator(viewModel: model))\n" + fragment + "\n    }\n}\n"

    compile_inputs = []
    for index, path in enumerate(WHOLE):
        target = generated / f"{index:02d}-{Path(path).name}"
        target.write_bytes((inputs / path).read_bytes())
        compile_inputs.append(str(target))
    derived = {"LibraryViewModelReceiver.swift": vm, "LibraryDataManagerReceiver.swift": dm,
               "OriginalRemovingHarakat.swift": cleaning, "OriginalConsumerPreparation.swift": consumer,
               "FixtureMetadataPorts.swift": PORTS, "Driver.swift": DRIVER}
    for name, text in derived.items():
        target = generated / name
        target.write_text(text)
        compile_inputs.append(str(target))
    manifest["generated"] = {p.name: sha(p.read_bytes()) for p in generated.glob("*.swift")}
    manifest["compile_inputs_before_symbols"] = compile_inputs
    manifest["boundary"] = __doc__
    (out / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")
    return manifest, compile_inputs


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--repo", required=True, type=Path)
    parser.add_argument("--out", required=True, type=Path)
    parser.add_argument("--prepare-only", action="store_true")
    parser.add_argument("--swiftc", default="/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc")
    args = parser.parse_args()
    if args.out.exists(): parser.error("Output must be a new immutable directory")
    if not args.prepare_only and platform.system() != "Darwin": parser.error("This component requires Apple Foundation/Combine/catalog tools")
    args.out.mkdir(parents=True)
    manifest, compiled = prepare(args.repo, args.out)
    if args.prepare_only:
        print(json.dumps({"status": "PREPARED_ONLY", "native_runs": 0, "behavior_checks": 0, "whole_sources": len(WHOLE), "inputs": str(args.out / "INPUTS.json")}))
        return 0

    steps = []
    def run(label: str, command: list[str], timeout: int = 60):
        try:
            result = subprocess.run(command, capture_output=True, text=True, timeout=timeout)
        except subprocess.TimeoutExpired as ex:
            for suffix, raw in [("stdout", ex.stdout), ("stderr", ex.stderr)]:
                (args.out / (label + "." + suffix)).write_bytes(raw if isinstance(raw, bytes) else (raw or "").encode())
            steps.append({"label": label, "command": command, "exit_code": None,
                          "timed_out": True, "timeout_seconds": timeout})
            raise
        (args.out / (label + ".stdout")).write_text(result.stdout)
        (args.out / (label + ".stderr")).write_text(result.stderr)
        steps.append({"label": label, "command": command, "exit_code": result.returncode})
        return result

    setup_errors = []
    runtime = None
    cases = {}
    compiler = Path(args.swiftc)
    result = {"boundary": __doc__, "steps": steps, "setup_errors": setup_errors}
    try:
        version = run("compiler-version", [str(compiler), "--version"], 15)
        sdk = run("sdk-path", ["xcrun", "--sdk", "macosx", "--show-sdk-path"], 15)
        if version.returncode or sdk.returncode: raise RuntimeError("Compiler/SDK discovery failed")
        symbols = args.out / "generated" / "symbols"
        symbols.mkdir()
        sym = run("catalog-symbols", ["xcrun", "xcstringstool", "generate-symbols", str(args.out / "inputs" / CATALOG), "--output-directory", str(symbols), "--language", "swift"], 30)
        if sym.returncode: raise RuntimeError("Original catalog symbol generation failed")
        symbol_files = sorted(symbols.glob("*.swift"))
        if not symbol_files: raise RuntimeError("No actual catalog symbols")
        compiled += [str(p) for p in symbol_files]
        manifest["catalog_symbols"] = {str(p.relative_to(args.out)): sha(p.read_bytes()) for p in symbol_files}
        app = args.out / "LibraryPaginationProbe.app" / "Contents"
        binary = app / "MacOS" / "LibraryPaginationProbe"
        binary.parent.mkdir(parents=True)
        resources = app / "Resources"
        resources.mkdir()
        (app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": BUNDLE_ID, "CFBundleExecutable": binary.name, "CFBundlePackageType": "APPL", "CFBundleDevelopmentRegion": "en", "CFBundleLocalizations": ["en", "he", "ar", "id"]}))
        res = run("catalog-resources", ["xcrun", "xcstringstool", "compile", str(args.out / "inputs" / CATALOG), "--output-directory", str(resources)], 30)
        if res.returncode: raise RuntimeError("Original catalog resource compile failed")
        command = [str(compiler), "-j", "1", "-swift-version", "6", "-strict-concurrency=complete", "-warnings-as-errors", "-sdk", sdk.stdout.strip(), "-target", "arm64-apple-macos15.0", "-module-cache-path", str(args.out / "module-cache"), "-parse-as-library", *compiled, "-o", str(binary)]
        build = run("compile", command, 150)
        manifest["compile_inputs"] = {str(Path(p).relative_to(args.out)): sha(Path(p).read_bytes()) for p in compiled}
        manifest["compiler"] = {"path": str(compiler), "sha256": sha(compiler.read_bytes()), "version": version.stdout, "sdk": sdk.stdout.strip()}
        manifest["bundle_resources"] = {str(p.relative_to(app)): sha(p.read_bytes()) for p in app.rglob("*") if p.is_file() and p != binary}
        if build.returncode: raise RuntimeError("Original component compilation failed; no behavior verdict")
        runtime = run("runtime", [str(binary), str(args.out / "CASES.json"), "-AppleLanguages", "(en)", "-AppleLocale", "en_US"], 120)
        if (args.out / "CASES.json").exists():
            cases = json.loads((args.out / "CASES.json").read_text())
            setup_errors.extend(validate_cases(cases))
        else: setup_errors.append("Runtime produced no CASES.json")
    except Exception as ex:
        setup_errors.append(type(ex).__name__ + ": " + str(ex))
    result.update({"passed": cases.get("passed", 0), "failed": cases.get("failed", 0), "case_count": len(cases.get("checks", [])), "case_setup_errors": cases.get("setup_errors", []), "runtime_exit_code": None if runtime is None else runtime.returncode})
    (args.out / "INPUTS.json").write_text(json.dumps(manifest, indent=2) + "\n")
    (args.out / "RESULT.json").write_text(json.dumps(result, indent=2) + "\n")
    print(json.dumps(result))
    return 0 if not setup_errors and not result["case_setup_errors"] and result["case_count"] == 242 and len(cases.get("setup", [])) == 16 and result["failed"] == 0 and runtime is not None and runtime.returncode == 0 and all(x["exit_code"] == 0 for x in steps) else 1


if __name__ == "__main__":
    raise SystemExit(main())
