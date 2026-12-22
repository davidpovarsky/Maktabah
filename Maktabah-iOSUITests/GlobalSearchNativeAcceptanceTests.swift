import XCTest
import CryptoKit
import SQLite3
import Darwin

/// Real application only. See qa-20261115/TEST_DESIGN.md for destination,
/// fixture, held-provider and independent operation-trace requirements.
/// UI feedback alone never establishes engine cancellation or no-request proof.
final class GlobalSearchNativeAcceptanceTests: FaithfulReaderUIBase {
    private enum SetupError: Error { case missing(String) }
    private var environment: [String: String] { ProcessInfo.processInfo.environment }

    override func tearDownWithError() throws {
        if let app {
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "global-search-final-native-hierarchy"
            tree.lifetime = .keepAlways
            add(tree)
            let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            screen.name = "global-search-final-native-screen"
            screen.lifetime = .keepAlways
            add(screen)
        }
        try super.tearDownWithError()
    }

    @MainActor
    private func element(_ id: String) -> XCUIElement {
        // Use the actual native roles for the large root/list queries. An
        // untyped descendant snapshot during bootstrap timed out before the
        // accessibility audit could even start on the original candidate.
        switch id {
        case "global-search-screen", "global-search-header": return app.otherElements[id].firstMatch
        case "global-search-history", "global-search-options-content": return app.collectionViews[id].firstMatch
        default: break
        }
        return app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor
    @discardableResult
    private func require(_ id: String, timeout: TimeInterval = 15) throws -> XCUIElement {
        let target = element(id)
        guard target.waitForExistence(timeout: timeout) else {
            XCTFail("Required actual UI element absent: \(id)")
            throw SetupError.missing(id)
        }
        return target
    }

    @MainActor
    private func eventually(_ reason: String, timeout: TimeInterval = 20,
                            _ condition: @escaping @MainActor () -> Bool) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { condition() }
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: timeout), .completed, reason)
    }

    @MainActor
    private func launchSearch(backend: String? = nil, language: String? = nil, readerUnitMode: String? = nil, recordNativePages: Bool = false, recordNativeFonts: Bool = false) throws {
        let backend = backend ?? environment["GLOBAL_SEARCH_TEST_BACKEND"] ?? "otzaria"
        let language = language ?? environment["GLOBAL_SEARCH_TEST_LANGUAGE"] ?? "he"
        XCTAssertTrue(["otzaria", "sefaria", "sefariaEmbedded"].contains(backend))
        XCTAssertTrue(["he", "en"].contains(language))
        // An explicit original reader preference is only used by the line-mode
        // search-to-reader case; it does not replace data, search or bootstrap.
        let readerArguments = readerUnitMode.map {
            ["-otzaria_reader_unit_mode", $0, "-ChavrusaTextFaithfulReaderUIEnabled", "YES"]
        } ?? []
        launchWithTier(.realUI, backend: backend,
                       extraArgs: ["-preferredBackend", backend, "-smokeBackend", backend,
                                   "-studyWorkspaceTestingNamespace", workspaceNamespace,
                                   "-lastSelectedTab", "0"] + readerArguments + (recordNativePages ? ["-GlobalSearchNativeTraceEnabled", "YES"] : [])
                           + (recordNativeFonts ? ["-GlobalSearchFontDiagnosticsEnabled", "YES"] : []),
                       language: language, locale: language == "he" ? "he_IL" : "en_US")
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        let tab = findTabButton(hebrew: "חיפוש", english: "Search")
        guard tab.waitForExistence(timeout: 60) else {
            XCTFail("Normal bootstrap did not expose the real Search tab")
            throw SetupError.missing("Search tab")
        }
        XCTAssertTrue(tab.isHittable)
        tab.tap()
        try require("global-search-screen", timeout: 40)
        try require("global-search-header")
        try require("global-search-history")
        _ = try queryField()
    }

    @MainActor
    private func queryField() throws -> XCUIElement {
        let field = try require("global-search-query")
        XCTAssertTrue(field.elementType == .searchField || field.elementType == .textField,
                      "The main input must be the native editable field")
        XCTAssertEqual(app.descendants(matching: .any).matching(identifier: "global-search-query").count, 1)
        XCTAssertEqual(element("global-search-header").descendants(matching: .any)
            .matching(identifier: "global-search-query").count, 1)
        return field
    }

    private func fixtureQuery(_ key: String = "GLOBAL_SEARCH_TEST_QUERY") throws -> String {
        let query = try XCTUnwrap(environment[key], "Runner must derive \(key) from the installed real source fixture")
        XCTAssertFalse(query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        return query
    }

    @MainActor
    private func chooseMode(_ mode: String) throws {
        try require("global-search-mode").tap()
        try require("global-search-mode-\(mode)").tap()
        eventually("Native mode menu must dismiss and return control to the header") {
            self.element("global-search-mode").isHittable && !self.element("global-search-mode-\(mode)").exists
        }
    }

    @MainActor
    private func openOptions() throws {
        try require("global-search-options").tap()
        try require("global-search-options-content")
        XCTAssertTrue(try require("global-search-options-done").isHittable)
    }

    @MainActor
    private func dismissOptions() throws {
        try require("global-search-options-done").tap()
        eventually("Options must actually dismiss; persistent header must become usable") {
            !self.element("global-search-options-content").exists && self.element("global-search-query").isHittable
        }
    }

    @MainActor
    private func revealOption(_ id: String) throws -> XCUIElement {
        for _ in 0..<8 {
            let control = element(id)
            if control.exists && control.isHittable { return control }
            try require("global-search-options-content").swipeUp()
        }
        XCTFail("Required advanced form control not reachable: \(id)")
        throw SetupError.missing(id)
    }

    @MainActor
    private func submit(_ query: String) throws {
        let field = try queryField()
        field.tap()
        field.typeText(query + "\n")
    }

    @MainActor
    private func firstOriginalRow() throws -> XCUIElement {
        let row = app.buttons.matching(NSPredicate(format:
            "identifier BEGINSWITH %@", "search-result-preview-toggle-")).firstMatch
        guard row.waitForExistence(timeout: 90) else {
            XCTFail("Real source query did not produce an original stable result row")
            throw SetupError.missing("original result row")
        }
        XCTAssertFalse(row.identifier.replacingOccurrences(of: "search-result-preview-toggle-", with: "").isEmpty)
        return row
    }

    @MainActor
    private func applyNoMatchFilter() throws -> String {
        let filter = try require("global-search-result-filter")
        let token = "qa-no-book-" + UUID().uuidString
        filter.tap()
        filter.typeText(token + "\n")
        try require("global-search-filter-empty")
        XCTAssertEqual(filter.value as? String, token)
        try require("global-search-results")
        return token
    }

    @MainActor
    private func loadMoreButton() -> XCUIElement {
        // Existing source label; no invented tree/row/paging identifier.
        app.buttons.matching(NSPredicate(format: "label == %@", "Load more results")).firstMatch
    }

    @MainActor
    private func unfilteredLoadedCount() throws -> Int {
        XCTAssertTrue(resultFilterIsEmpty(element("global-search-result-filter")),
                       "Read the loaded count after leaving the local projection")
        let label = try require("global-search-count").label
        let first = try XCTUnwrap(label.split(separator: " ").first)
        return try XCTUnwrap(Int(first), "Actual unfiltered summary must identify loaded results: \(label)")
    }

    @MainActor
    private func assertHeaderGeometry(rtl: Bool) throws {
        let query = try queryField()
        let options = try require("global-search-options")
        let books = try require("global-search-books")
        let mode = try require("global-search-mode")
        for target in [query, options, books, mode] {
            XCTAssertFalse(target.frame.isEmpty)
            XCTAssertTrue(target.frame.intersects(app.frame))
            XCTAssertTrue(target.isHittable)
        }
        XCTAssertGreaterThanOrEqual(books.frame.minY, query.frame.maxY - 1)
        XCTAssertGreaterThanOrEqual(mode.frame.minY, query.frame.maxY - 1)
        XCTAssertFalse(query.frame.intersects(options.frame))
        if rtl {
            XCTAssertLessThanOrEqual(options.frame.maxX, query.frame.minX + 1)
            XCTAssertGreaterThan(books.frame.midX, mode.frame.midX)
        } else {
            XCTAssertGreaterThanOrEqual(options.frame.minX, query.frame.maxX - 1)
            XCTAssertLessThan(books.frame.midX, mode.frame.midX)
        }
    }

    @MainActor
    func testHebrewHeaderUsesActualRTLGeometry() throws {
        try launchSearch(backend: "otzaria", language: "he")
        try assertHeaderGeometry(rtl: true)
    }

    @MainActor
    func testEnglishHeaderUsesActualLTRGeometry() throws {
        try launchSearch(backend: "otzaria", language: "en")
        try assertHeaderGeometry(rtl: false)
    }

    @MainActor
    func testTypingKeepsInlineHistoryAndSingleNativeFieldWithRealClear() throws {
        try launchSearch(backend: "otzaria")
        let query = try queryField()
        let marker = "qa-" + UUID().uuidString
        query.tap()
        query.typeText(marker)
        XCTAssertEqual(query.value as? String, marker)
        XCTAssertTrue(element("global-search-history").exists)
        XCTAssertFalse(element("global-search-loading").exists)
        let editableOwners = app.searchFields.allElementsBoundByIndex + app.textFields.allElementsBoundByIndex
        XCTAssertEqual(editableOwners.filter { $0.isHittable && ($0.value as? String) == marker }.count, 1)
        let clearButtons = query.buttons.allElementsBoundByIndex.filter(\.isHittable)
        XCTAssertEqual(clearButtons.count, 1, "Use the native field clear control, without a duplicate button")
        try XCTUnwrap(clearButtons.first).tap()
        eventually("Native clear must empty the main binding") {
            let value = query.value as? String
            return value == "" || value == query.placeholderValue
        }
        XCTAssertTrue(element("global-search-history").exists)
        XCTAssertFalse(element("global-search-results-header").exists)
    }

    @MainActor
    func testOtzariaDefaultAdvancedFormExposesRealConditionalControls() throws {
        try launchSearch(backend: "otzaria")
        XCTAssertEqual(try require("global-search-mode").value as? String, "מתקדם",
                       "Preserve the existing Advanced default before any menu action")
        try require("global-search-mode").tap()
        let advanced = try require("global-search-mode-advanced")
        let selectedTitle = advanced.label
        advanced.tap()
        XCTAssertFalse(selectedTitle.isEmpty)
        try openOptions()
        for id in ["positive-scope", "distance", "word-match", "negative-query"] {
            _ = try revealOption("global-search-" + id)
        }
        XCTAssertFalse(element("global-search-negative-scope").exists)
        let negative = try revealOption("global-search-negative-query")
        negative.tap()
        negative.typeText("שלילה\n")
        _ = try revealOption("global-search-negative-scope")
        _ = try revealOption("global-search-negative-distance")
        for id in ["spacing", "alternatives", "grouping"] {
            _ = try revealOption("global-search-" + id)
        }
        try dismissOptions()
        XCTAssertFalse(element("global-search-loading").exists)
        XCTAssertTrue(element("global-search-history").exists)
    }

    @MainActor
    func testExactAndFuzzyHideAdvancedOtzariaBindings() throws {
        try launchSearch(backend: "otzaria")
        for mode in ["exact", "fuzzy"] {
            try chooseMode(mode)
            try openOptions()
            for suffix in ["positive-scope", "negative-query", "negative-scope", "grouping", "sefaria-match", "zayit-match"] {
                XCTAssertFalse(element("global-search-" + suffix).exists)
            }
            try dismissOptions()
        }
    }

    @MainActor
    func testEmbeddedOffersExactOnlyAndNoIgnoredOptions() throws {
        try launchSearch(backend: "sefariaEmbedded")
        try require("global-search-mode").tap()
        try require("global-search-mode-exact")
        for mode in ["advanced", "fuzzy", "zayit"] {
            XCTAssertFalse(element("global-search-mode-" + mode).exists)
        }
        try require("global-search-mode-exact").tap()
        try openOptions()
        for suffix in ["sefaria-match", "sefaria-distance", "positive-scope", "distance", "grouping", "zayit-match"] {
            XCTAssertFalse(element("global-search-" + suffix).exists)
        }
        try dismissOptions()
    }

    @MainActor
    func testLegacyAdvancedUsesItsOwnSourceControls() throws {
        try launchSearch(backend: "sefaria")
        try openOptions()
        _ = try revealOption("global-search-sefaria-match")
        _ = try revealOption("global-search-sefaria-distance")
        XCTAssertFalse(element("global-search-positive-scope").exists)
        XCTAssertFalse(element("global-search-grouping").exists)
        try dismissOptions()
    }

    @MainActor
    func testOptionsDismissalReturnsToSameQueryWithoutSubmission() throws {
        try launchSearch(backend: "otzaria")
        let query = try queryField()
        query.tap()
        query.typeText("qa-preserved-" + UUID().uuidString)
        let before = query.value as? String
        try openOptions()
        try dismissOptions()
        XCTAssertEqual(try queryField().value as? String, before)
        XCTAssertTrue(element("global-search-history").exists)
        XCTAssertFalse(element("global-search-loading").exists)
    }

    @MainActor
    func testReturnProducesOriginalRowsWithPersistentHeader() throws {
        try launchSearch()
        let query = try fixtureQuery()
        try submit(query)
        _ = try firstOriginalRow()
        XCTAssertEqual(try queryField().value as? String, query)
        XCTAssertTrue(try require("global-search-query").isHittable)
        try require("global-search-results-header")
        XCTAssertFalse(try require("global-search-count").label.isEmpty)
        XCTAssertFalse(element("global-search-history").exists)
    }

    @MainActor
    func testModeEditRequiresExplicitRerun() throws {
        try launchSearch(backend: "otzaria")
        let query = try fixtureQuery()
        try submit(query)
        _ = try firstOriginalRow()
        try chooseMode("exact")
        try require("global-search-dirty")
        XCTAssertFalse(element("global-search-loading").exists)
        XCTAssertFalse(element("global-search-results").exists)
        XCTAssertEqual(try queryField().value as? String, query)
        try require("global-search-rerun").tap()
        _ = try firstOriginalRow()
        XCTAssertFalse(element("global-search-dirty").exists)
    }

    @MainActor
    func testLocalTitleFilterPreservesInputsAndRestoresOriginalIdentity() throws {
        try launchSearch()
        let query = try fixtureQuery()
        try submit(query)
        let originalID = try firstOriginalRow().identifier
        let mode = try require("global-search-mode").value as? String
        let books = try require("global-search-books").label
        _ = try applyNoMatchFilter()
        XCTAssertEqual(try queryField().value as? String, query)
        XCTAssertEqual(element("global-search-mode").value as? String, mode)
        XCTAssertEqual(element("global-search-books").label, books)
        XCTAssertFalse(element("global-search-dirty").exists)
        XCTAssertFalse(element("global-search-loading").exists)
        try require("global-search-result-filter").buttons.firstMatch.tap() // the field\'s own clear button
        XCTAssertTrue(app.buttons[originalID].waitForExistence(timeout: 20))
        XCTAssertFalse(element("global-search-filter-empty").exists)
        XCTAssertTrue(resultFilterIsEmpty(element("global-search-result-filter")))
    }

    @MainActor
    func testZeroMatchProjectionRetainsExplicitLoadMore() throws {
        try launchSearch()
        try submit(fixtureQuery("GLOBAL_SEARCH_PAGING_QUERY"))
        _ = try firstOriginalRow()
        _ = try applyNoMatchFilter()
        let more = loadMoreButton()
        XCTAssertTrue(more.waitForExistence(timeout: 30), "Fixture must retain another actual page")
        XCTAssertTrue(more.isHittable)
        let before = try require("global-search-count").label
        more.tap()
        eventually("Explicit paging must change actual loaded count or expose a real page error", timeout: 90) {
            self.element("global-search-count").label != before || self.element("global-search-page-error").exists
        }
        XCTAssertTrue(element("global-search-filter-empty").exists)
        XCTAssertFalse(element("global-search-dirty").exists)
    }

    @MainActor
    func testActualPageFailurePreservesRowsAndRetryAppends() throws {
        try launchSearch()
        try submit(fixtureQuery("GLOBAL_SEARCH_PAGE_FAILURE_QUERY"))
        let originalID = try firstOriginalRow().identifier
        // The authorized runner holds/fails the actual next provider request.
        // A source/model error assignment is expressly not this test's setup.
        _ = try applyNoMatchFilter()
        let more = loadMoreButton()
        XCTAssertTrue(more.waitForExistence(timeout: 30))
        more.tap()
        try require("global-search-page-error", timeout: 90)
        try require("global-search-result-filter").buttons.firstMatch.tap() // the field\'s own clear button
        XCTAssertTrue(app.buttons[originalID].waitForExistence(timeout: 15))
        let failedCount = try unfilteredLoadedCount()
        try require("global-search-page-retry").tap()
        eventually("Real retry must dismiss page error and append results", timeout: 90) {
            guard !self.element("global-search-page-error").exists,
                  let first = self.element("global-search-count").label.split(separator: " ").first,
                  let count = Int(first) else { return false }
            return count > failedCount
        }
        XCTAssertTrue(app.buttons[originalID].exists, "Page failure/retry must preserve the existing stable row")
    }

    @MainActor
    func testOriginalResultPreviewOpensExpectedNativeLocator() throws {
        let expected = try XCTUnwrap(environment["GLOBAL_SEARCH_EXPECTED_LOCATOR"],
                                    "Runner must independently derive the first canonical result locator")
        XCTAssertFalse(expected.isEmpty)
        try launchSearch()
        try submit(fixtureQuery())
        let row = try firstOriginalRow()
        let stableID = String(row.identifier.dropFirst("search-result-preview-toggle-".count))
        row.tap()
        try require("search-result-expanded-preview-" + stableID)
        XCTAssertFalse(app.textViews["reader-text"].exists, "The arrow only expands; it never opens the book")
        try require("search-result-open-" + stableID).tap()
        assertReaderHasText() // Existing real native TextKit/pixel/title oracle.
        XCTAssertEqual(try require("reader-current-locator").label, expected)
    }

    @MainActor
    func testOriginalResultTextOpensExpectedNativeLocatorAtOnce() throws {
        let expected = try XCTUnwrap(environment["GLOBAL_SEARCH_EXPECTED_LOCATOR"],
                                    "Runner must independently derive the first canonical result locator")
        try launchSearch()
        try submit(fixtureQuery())
        let stableID = String(try firstOriginalRow().identifier.dropFirst("search-result-preview-toggle-".count))
        try require("search-result-row-" + stableID).tap()
        XCTAssertFalse(element("search-result-expanded-preview-" + stableID).exists, "Tapping the text does not expand")
        assertReaderHasText()
        XCTAssertEqual(try require("reader-current-locator").label, expected)
    }

    @MainActor
    func testSubmittedCanonicalQueryReturnsInInlineHistoryAfterRelaunch() throws {
        let canonical = try fixtureQuery().trimmingCharacters(in: .whitespacesAndNewlines)
        try launchSearch()
        try submit("  " + canonical + "  ")
        _ = try firstOriginalRow()
        app.terminate()
        try launchSearch()
        let historyID = "global-search-history-" + canonical
        let row = try require(historyID)
        XCTAssertEqual(element("global-search-history").descendants(matching: .button)
            .matching(identifier: historyID).count, 1, "Canonical history must not duplicate the same query")
        row.tap()
        _ = try firstOriginalRow()
        XCTAssertEqual(try queryField().value as? String, canonical)
        // No global-history deletion or fabricated UserDefaults seed.
    }

    @MainActor
    func testHeldSearchCanBeCancelledWithQueryVisible() throws {
        try launchSearch()
        let query = try fixtureQuery("GLOBAL_SEARCH_HELD_QUERY")
        try submit(query)
        try require("global-search-loading", timeout: 30)
        XCTAssertEqual(try queryField().value as? String, query)
        XCTAssertTrue(try queryField().isHittable)
        try require("global-search-cancel").tap()
        try require("global-search-cancelled")
        XCTAssertFalse(element("global-search-loading").exists)
        XCTAssertEqual(try queryField().value as? String, query)
        // Full acceptance separately requires actual engine/task cancellation
        // and release/rejection of the held late response, not this UI state.
    }

    @MainActor
    func testHeaderAndHistoryNativeAccessibilityAudit() throws {
        try launchSearch(recordNativeFonts: true)
        let heading = try require("global-search-history-heading")
        XCTAssertEqual(heading.elementType, .staticText)
        XCTAssertEqual(heading.label, "חיפושים אחרונים")
        XCTAssertFalse(heading.frame.isEmpty)
        // The actual field/options bounds belong to the Search detail column.
        // A full-window heading frame would include unrelated sidebar pixels
        // during the native contrast audit and be wrong for VoiceOver as well.
        let controls = try queryField().frame.union(require("global-search-options").frame)
        XCTAssertGreaterThanOrEqual(heading.frame.minX, controls.minX - 1)
        XCTAssertLessThanOrEqual(heading.frame.maxX, controls.maxX + 1)
        try app.performAccessibilityAudit { issue in
            // Keep every system-reported failure. Attach its element while
            // the audit is active, before transient trait-change AX expires.
            let detail = XCTAttachment(string: issue.compactDescription + "\n" + issue.detailedDescription
                + "\nelement=" + (issue.element?.debugDescription ?? "unavailable"))
            detail.name = "actual-unfiltered-accessibility-issue"
            detail.lifetime = .keepAlways
            self.add(detail)
            return false
        }
    }

    // Separate future selection. These methods explicitly select Zayit through
    // the existing native UI; backend=otzaria alone still means Advanced above.
    // Recorded full-v32 totals/ranking are deliberately not UI expectations.
    private struct ZayitCanonicalMetadata: Decodable {
        let kind: String
        let profileID: String
        let profileVersion: Int
        let databaseSHA256: String
        let sourcePacketSHA256: String
        let books: [String: String]
        let rows: [[Int]]
    }

    private let zayitMetadataSHA256 = "c6ca39044f6a62728f8f7e40e86d4080c89dc8927ced5ae6d724079efb5f896b"

    private func canonicalZayitMetadata() throws -> ZayitCanonicalMetadata {
        let path = try XCTUnwrap(environment["GLOBAL_SEARCH_ZAYIT_CANONICAL_FIXTURE"],
                                "Runner must supply the byte-sealed independent canonical metadata file")
        guard path == "test-bundle:canonical-miniTest10-metadata.json" else {
            XCTFail("Future runner must deliver the sealed metadata as a UITest bundle resource")
            throw SetupError.missing("canonical metadata test-bundle delivery")
        }
        let testBundle = Bundle(for: GlobalSearchNativeAcceptanceTests.self)
        let url = try XCTUnwrap(testBundle.url(forResource: "canonical-miniTest10-metadata", withExtension: "json"),
                                "Metadata must be inside the installed test bundle, not a guessed host path")
        let bytes = try Data(contentsOf: url)
        let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        XCTAssertEqual(hash, zayitMetadataSHA256, "Do not accept a fabricated or normalized oracle file")
        guard hash == zayitMetadataSHA256 else { throw SetupError.missing("sealed canonical metadata hash") }
        let delivery = XCTAttachment(string: "Read by UITest process from installed test bundle\nBundle: \(testBundle.bundleIdentifier ?? "<unknown>")\nURL: \(url.absoluteString)\nActual bytes: \(bytes.count)\nActual SHA256: \(hash)\nMetadata delivery only; no app/index readiness established")
        delivery.name = "zayit-canonical-metadata-test-process-read"
        delivery.lifetime = .keepAlways
        add(delivery)
        let metadata = try JSONDecoder().decode(ZayitCanonicalMetadata.self, from: bytes)
        XCTAssertEqual(metadata.kind, "CANONICAL_MINITEST10_METADATA_NOT_ENGINE_RESULTS_OR_READINESS")
        XCTAssertEqual(metadata.profileID, "miniTest10")
        XCTAssertEqual(metadata.profileVersion, 6)
        XCTAssertEqual(metadata.databaseSHA256, "d3d9bfcc2320a987a0391ad23fa72abcf6fd1fa0f3cba95adc05096e05a9edef")
        XCTAssertEqual(metadata.sourcePacketSHA256, "702e89a066c27084f72c03ff826a1bf72328ef6ccf05f34aae70ef553cf13709")
        XCTAssertEqual(metadata.rows.count, 18879)
        XCTAssertEqual(metadata.books.count, 10)
        // This seals the independent oracle, not the installed app/index.
        // The manager must separately verify the actual installed profile pair.
        return metadata
    }

    @MainActor
    private func launchExplicitZayitFlexibleSearch(readerUnitMode: String? = nil, recordNativePages: Bool = false) throws {
        try launchSearch(backend: "otzaria", readerUnitMode: readerUnitMode, recordNativePages: recordNativePages)
        try chooseMode("zayit")
        XCTAssertEqual(try require("global-search-mode").value as? String, "זית")
        try openOptions()
        let picker = try revealOption("global-search-zayit-match")
        picker.tap()
        // Actual existing Picker option label; no added production selector.
        let flexibleLabel = "גמיש — מרחק 5 מילים"
        let flexible = app.buttons[flexibleLabel]
        XCTAssertTrue(flexible.waitForExistence(timeout: 15))
        flexible.tap()
        eventually("Native Zayit Picker must visibly select its existing flexible/near5 mode") {
            let selected = self.element("global-search-zayit-match")
            return selected.value as? String == flexibleLabel || selected.label.contains(flexibleLabel)
        }
        try dismissOptions()
        XCTAssertEqual(element("global-search-mode").value as? String, "זית")
        XCTAssertEqual(element("global-search-books").label, "כל הספרים",
                       "Require the actual all-books scope of the installed ten-book profile")
    }

    @MainActor
    private func requireCanonicalZayitRow(_ row: XCUIElement,
                                          metadata: ZayitCanonicalMetadata) throws -> [Int] {
        let prefix = "search-result-preview-toggle-zayit:miniTest10:"
        XCTAssertTrue(row.identifier.hasPrefix(prefix), "Actual native row must belong to Zayit and the required profile")
        let lineID = try XCTUnwrap(Int(row.identifier.dropFirst(prefix.count)))
        let canonical = try XCTUnwrap(metadata.rows.first { $0.first == lineID },
                                      "Observed engine line ID must exist in independently decoded canonical SQL")
        XCTAssertEqual(canonical.count, 3)
        XCTAssertNotNil(metadata.books[String(canonical[1])])
        XCTAssertGreaterThanOrEqual(canonical[2], 0)
        return canonical
    }

    @MainActor
    private func actualLoadedProjection() throws -> (matched: Int, loaded: Int) {
        let label = try require("global-search-count").label
        let numbers = label.split { !$0.isNumber }.compactMap { Int($0) }
        XCTAssertGreaterThanOrEqual(numbers.count, 2, "Require actual filtered-of-loaded presentation")
        guard numbers.count >= 2 else { throw SetupError.missing("filtered loaded count") }
        XCTAssertGreaterThanOrEqual(numbers[1], numbers[0])
        return (numbers[0], numbers[1])
    }

    @MainActor
    func testZayitExplicitFlexibleScopeProducesCanonicalMiniTestRow() throws {
        let metadata = try canonicalZayitMetadata()
        try launchExplicitZayitFlexibleSearch()
        try submit("בראשית") // Positive full-v32 candidate; installed mini index still a real prerequisite.
        let row = try firstOriginalRow()
        let canonical = try requireCanonicalZayitRow(row, metadata: metadata)
        XCTAssertEqual(try queryField().value as? String, "בראשית")
        XCTAssertEqual(element("global-search-mode").value as? String, "זית")
        XCTAssertFalse(element("global-search-header-sort").exists)
        let evidence = XCTAttachment(string: "Actual observed stable ID: \(row.identifier)\nIndependent SQL [lineID,bookID,lineIndex]: \(canonical)\nOracle SHA256: \(zayitMetadataSHA256)")
        evidence.name = "zayit-observed-row-independent-canonical-identity"
        evidence.lifetime = .keepAlways
        add(evidence)
    }

    private struct ZayitReaderLineOracle: Decodable {
        struct Row: Decodable {
            let id: Int
            let bookId: Int
            let lineIndex: Int
            let plainText: String
            let plainSHA256: String
        }
        let profileID: String
        let profileVersion: Int
        let databaseSHA256: String
        let rows: [Row]
    }

    @MainActor
    func testZayitCanonicalRowOpensOriginalReaderAtExactSourceLine() throws {
        try assertZayitReaderSourceLine(lineID: 1)
    }

    @MainActor
    func testZayitNonzeroSourceLineRetainsExactOriginalTextAndHighlight() throws {
        try assertZayitReaderSourceLine(lineID: 2634912)
    }

    @MainActor
    private func assertZayitReaderSourceLine(lineID: Int) throws {
        let metadata = try canonicalZayitMetadata()
        let bundle = Bundle(for: GlobalSearchNativeAcceptanceTests.self)
        let url = try XCTUnwrap(bundle.url(forResource: "canonical-miniTest10-reader-lines", withExtension: "json"))
        let bytes = try Data(contentsOf: url)
        let oracleHash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
        let expectedHash = "51632762100689aa2da6a6d360a6434d4fa4caf5e57971f4ad8e327ab6e173dc"
        XCTAssertEqual(oracleHash, expectedHash, "The exact SQL source-text oracle must be in the installed test bundle")
        guard oracleHash == expectedHash else { throw SetupError.missing("canonical Reader source hash") }
        let oracle = try JSONDecoder().decode(ZayitReaderLineOracle.self, from: bytes)
        XCTAssertEqual(oracle.profileID, metadata.profileID)
        XCTAssertEqual(oracle.profileVersion, metadata.profileVersion)
        XCTAssertEqual(oracle.databaseSHA256, metadata.databaseSHA256)
        let source = try XCTUnwrap(oracle.rows.first { $0.id == lineID })
        XCTAssertFalse(source.plainText.isEmpty)
        XCTAssertEqual(SHA256.hash(data: Data(source.plainText.utf8)).map { String(format: "%02x", $0) }.joined(),
                       source.plainSHA256)
        let delivery = XCTAttachment(string: "Actual installed oracle URL: \(url.absoluteString)\nBytes: \(bytes.count)\nSHA256: \(oracleHash)\nSource line ID: \(lineID)")
        delivery.name = "zayit-canonical-reader-source-test-process-read"
        delivery.lifetime = .keepAlways
        add(delivery)

        try launchExplicitZayitFlexibleSearch(readerUnitMode: "line")
        try submit("בראשית")
        _ = try firstOriginalRow() // Require a completed real engine result list.
        let stableID = "zayit:miniTest10:\(lineID)"
        let row = app.buttons["search-result-preview-toggle-" + stableID]
        for _ in 0..<8 {
            if row.exists && row.isHittable { break }
            try require("global-search-results").swipeUp()
        }
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        XCTAssertTrue(row.isHittable)
        let canonical = try requireCanonicalZayitRow(row, metadata: metadata)
        XCTAssertEqual(canonical, [source.id, source.bookId, source.lineIndex])
        let expected = "otzaria|book:\(canonical[1])|line:\(canonical[2])"
        let expectedTitle = try XCTUnwrap(metadata.books[String(canonical[1])])
        row.tap()
        try require("search-result-expanded-preview-" + stableID)
        let open = try require("search-result-open-" + stableID)
        for _ in 0..<6 {
            if open.isHittable { break }
            try require("global-search-results").swipeUp()
        }
        XCTAssertTrue(open.isHittable, "The original result Open control must be reachable")
        open.tap()
        let textView = app.textViews["reader-text"]
        XCTAssertTrue(textView.waitForExistence(timeout: 60))
        // The genuine line-zero source is a six-letter title. A generic
        // >30-character paragraph heuristic rejects correct source content.
        // Compare the full actual TextKit text with independently sealed SQL,
        // stripping only presentation bidi controls and outer whitespace.
        let directionControls: Set<UInt32> = [0x200E, 0x200F, 0x202A, 0x202B, 0x202C, 0x202D, 0x202E,
                                             0x2066, 0x2067, 0x2068, 0x2069]
        func canonicalText(_ value: String) -> String {
            value.unicodeScalars.filter { !directionControls.contains($0.value) }
                .map(String.init).joined().trimmingCharacters(in: .whitespacesAndNewlines)
        }
        eventually("The original TextKit view must contain the exact independently decoded source line", timeout: 30) {
            guard let actual = textView.value as? String else { return false }
            return canonicalText(actual) == source.plainText
        }
        if source.lineIndex > 0 { assertReaderHasText() }
        XCTAssertEqual(try require("reader-current-locator").label, expected)
        XCTAssertTrue(try require("reader-header-title").label.contains(expectedTitle))
        let rendered = try XCTUnwrap(getRenderedHighlightSnapshot(),
            "Require diagnostics from the actual original TextKit view")
        XCTAssertEqual(rendered.locator, expected)
        XCTAssertGreaterThan(rendered.searchHighlightCount, 0,
            "The search terms must be highlighted in the rendered original reader")
        let evidence = XCTAttachment(string: "Observed engine row: \(stableID)\nIndependent expected line-mode locator: \(expected)\nActual rendered locator: \(rendered.locator ?? "<missing>")\nMetadata SHA256: \(zayitMetadataSHA256)\nReader source SHA256: \(source.plainSHA256)")
        evidence.name = "zayit-real-search-to-reader-independent-source-line"
        evidence.lifetime = .keepAlways
        add(evidence)
    }

    @MainActor
    func testZayitLoadedTitleSubstringUsesActualMountedProjection() throws {
        let metadata = try canonicalZayitMetadata()
        try launchExplicitZayitFlexibleSearch()
        try submit("בראשית")
        let original = try firstOriginalRow()
        _ = try requireCanonicalZayitRow(original, metadata: metadata)
        let originalID = original.identifier
        eventually("Initial native request/paging must finish before measuring the local projection") {
            !self.element("global-search-loading").exists && !self.element("global-search-cancel").exists
        }
        let loadedBefore = try unfilteredLoadedCount()
        let booksBefore = try require("global-search-books").label
        let filter = try require("global-search-result-filter")
        filter.tap()
        filter.typeText("ברכות\n")
        let actual = try actualLoadedProjection()
        XCTAssertEqual(actual.loaded, loadedBefore)
        XCTAssertGreaterThan(actual.matched, 0, "Actual mounted page must supply a positive projection before accepting this case")
        let mounted = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@",
                                                       "search-result-preview-toggle-")).allElementsBoundByIndex.filter(\.isHittable)
        XCTAssertFalse(mounted.isEmpty)
        for row in mounted {
            let canonical = try requireCanonicalZayitRow(row, metadata: metadata)
            let title = try XCTUnwrap(metadata.books[String(canonical[1])])
            XCTAssertTrue(title.contains("ברכות"), "Substring includes both ברכות and משנה ברכות where actually loaded")
        }
        XCTAssertEqual(try queryField().value as? String, "בראשית")
        XCTAssertEqual(element("global-search-mode").value as? String, "זית")
        XCTAssertEqual(element("global-search-books").label, booksBefore)
        XCTAssertFalse(element("global-search-dirty").exists)
        XCTAssertFalse(element("global-search-loading").exists)
        // Never assert the retained full-index first50 count11 against this List.
        try require("global-search-result-filter").buttons.firstMatch.tap() // the field\'s own clear button
        for _ in 0..<8 {
            if app.buttons[originalID].exists { break }
            try require("global-search-results").swipeDown()
        }
        XCTAssertTrue(app.buttons[originalID].exists)
        XCTAssertEqual(try unfilteredLoadedCount(), loadedBefore)
    }

    @MainActor
    func testZayitZeroMatchProjectionRetainsRealExplicitPaging() throws {
        let metadata = try canonicalZayitMetadata()
        try launchExplicitZayitFlexibleSearch()
        try submit("אמר")
        _ = try requireCanonicalZayitRow(firstOriginalRow(), metadata: metadata)
        _ = try applyNoMatchFilter()
        let before = try actualLoadedProjection()
        XCTAssertEqual(before.matched, 0)
        let more = loadMoreButton()
        XCTAssertTrue(more.waitForExistence(timeout: 30), "Require actual installed-index hasMore after native prefetch")
        XCTAssertTrue(more.isHittable)
        more.tap()
        eventually("Actual Zayit explicit page must increase loaded count with no matching titles", timeout: 90) {
            let numbers = self.element("global-search-count").label.split { !$0.isNumber }.compactMap { Int($0) }
            return numbers.count >= 2 && numbers[0] == 0 && numbers[1] > before.loaded
        }
        XCTAssertEqual(try queryField().value as? String, "אמר")
        XCTAssertEqual(element("global-search-mode").value as? String, "זית")
        XCTAssertTrue(element("global-search-filter-empty").exists)
        XCTAssertFalse(element("global-search-page-error").exists)
        XCTAssertFalse(element("global-search-dirty").exists)
        // Provider request/cursor/cancellation traces remain separate prerequisites.
    }

    // Full native page evidence: the observer sees completed original provider
    // pages and the actual published UI model. It cannot provide or replace data.
    @MainActor
    func testZayitThreeNativePagesRetainCanonicalIdentityAndOriginalMetadata() throws {
        try assertNativePages(engine: "zayit", minimumPages: 3, minimumRows: 150)
    }

    @MainActor
    func testOtzariaNativePagesRetainCanonicalMetadataBeyondOneHundred() throws {
        try assertNativePages(engine: "otzaria", minimumPages: 2, minimumRows: 200)
    }

    private func nativeSearchObservationURL() throws -> URL {
        let sidecar = try workspaceSidecarURL().standardizedFileURL
        let parent = try workspaceContainerParent().standardizedFileURL
        XCTAssertTrue(sidecar.pathComponents.starts(with: parent.pathComponents))
        let container = try XCTUnwrap(sidecar.pathComponents.dropFirst(parent.pathComponents.count).first)
        return parent.appendingPathComponent(container)
            .appendingPathComponent("Documents/OtzariaLogs/search-native-" + workspaceNamespace + ".jsonl")
    }

    private func nativeSearchObservations(at url: URL) throws -> [[String: Any]] {
        let text = try String(contentsOf: url, encoding: .utf8)
        return try text.split(separator: "\n").map {
            try XCTUnwrap(JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any])
        }
    }

    private func canonicalObservationBytes(_ value: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
    }

    @MainActor
    private func assertNativePages(engine: String, minimumPages: Int, minimumRows: Int) throws {
        let metadata = try canonicalZayitMetadata() // Same independently sealed original DB.
        if engine == "zayit" {
            try launchExplicitZayitFlexibleSearch(readerUnitMode: "line", recordNativePages: true)
        } else {
            try launchSearch(backend: "otzaria", readerUnitMode: "line", recordNativePages: true)
        }
        try submit("אמר")
        let originalID = try firstOriginalRow().identifier
        _ = try applyNoMatchFilter() // Stops automatic prefetch through an actual user control.
        let url = try nativeSearchObservationURL()
        for _ in 0..<5 {
            let before = try actualLoadedProjection()
            XCTAssertEqual(before.matched, 0)
            let events = (try? nativeSearchObservations(at: url)) ?? []
            let pages = events.filter { $0["event"] as? String == "provider" && $0["engine"] as? String == engine }
            if pages.count >= minimumPages && before.loaded >= minimumRows { break }
            let more = loadMoreButton()
            XCTAssertTrue(more.waitForExistence(timeout: 30), "The original engine must offer another real page")
            XCTAssertTrue(more.isHittable)
            more.tap()
            eventually("A real next page must increase the native loaded count without an error", timeout: 90) {
                guard !self.element("global-search-page-error").exists,
                      let projection = try? self.actualLoadedProjection() else { return false }
                return projection.matched == 0 && projection.loaded > before.loaded
            }
        }
        eventually("The committed original UI model and actual loaded count must agree", timeout: 30) {
            guard !self.element("global-search-cancel").exists,
                  let projection = try? self.actualLoadedProjection(),
                  let events = try? self.nativeSearchObservations(at: url),
                  let last = events.last(where: { $0["event"] as? String == "published" && $0["engine"] as? String == engine }),
                  let items = last["items"] as? [[String: Any]] else { return false }
            return items.count == projection.loaded && items.count >= minimumRows
        }
        let events = try nativeSearchObservations(at: url)
        let selected = events.filter { $0["engine"] as? String == engine }
        XCTAssertFalse(selected.isEmpty)
        XCTAssertEqual(Set(selected.compactMap { $0["sessionID"] as? String }).count, 1)
        XCTAssertEqual(Set(selected.compactMap { ($0["searchGeneration"] as? NSNumber)?.intValue }).count, 1)
        for event in selected {
            XCTAssertEqual(event["namespace"] as? String, workspaceNamespace)
            XCTAssertEqual(event["profileID"] as? String, metadata.profileID)
            XCTAssertEqual((event["schemaVersion"] as? NSNumber)?.intValue, 1)
            XCTAssertEqual((event["submissionRevision"] as? NSNumber)?.intValue, 1,
                           "Explicit paging must not silently resubmit or substitute the query")
        }
        let pages = selected.filter { $0["event"] as? String == "provider" }
        XCTAssertGreaterThanOrEqual(pages.count, minimumPages)
        let expectedQueryHash = SHA256.hash(data: Data("אמר".utf8)).map { String(format: "%02x", $0) }.joined()
        let canonicalRows = Dictionary(uniqueKeysWithValues: metadata.rows.map { ($0[0], $0) })
        let canonicalPositions = Set(metadata.rows.map { "\($0[1]):\($0[2])" })
        var expectedOffset = 0
        var sourceByID: [String: [String: Any]] = [:]
        var sourceOrder: [String] = []
        var retainedItemByID: [String: [String: Any]] = [:]
        var laterPageIDs: [String] = []
        for (pageIndex, event) in pages.enumerated() {
            let request = try XCTUnwrap(event["request"] as? [String: Any])
            XCTAssertEqual(request["querySHA256"] as? String, expectedQueryHash)
            XCTAssertNil(request["query"], "The diagnostic must not export query text")
            XCTAssertEqual((request["offset"] as? NSNumber)?.intValue, expectedOffset)
            XCTAssertEqual((request["limit"] as? NSNumber)?.intValue, engine == "zayit" ? 50 : 100)
            let page = try XCTUnwrap(event["page"] as? [String: Any])
            let rows = try XCTUnwrap(page[engine == "zayit" ? "hits" : "results"] as? [[String: Any]])
            XCTAssertFalse(rows.isEmpty)
            XCTAssertLessThanOrEqual(rows.count, engine == "zayit" ? 50 : 100)
            for row in rows {
                let id: String
                let book: Int
                let line: Int
                let title: String
                if engine == "zayit" {
                    let lineID = try XCTUnwrap((row["line_id"] as? NSNumber)?.intValue)
                    let canonical = try XCTUnwrap(canonicalRows[lineID])
                    book = try XCTUnwrap((row["book_id"] as? NSNumber)?.intValue)
                    line = try XCTUnwrap((row["line_index"] as? NSNumber)?.intValue)
                    title = try XCTUnwrap(row["book_title"] as? String)
                    XCTAssertEqual([lineID, book, line], canonical)
                    id = "zayit:miniTest10:\(lineID)"
                } else {
                    let path = try XCTUnwrap(row["filePath"] as? String)
                    XCTAssertTrue(path.hasPrefix("otzaria-book:"))
                    book = try XCTUnwrap(Int(path.dropFirst("otzaria-book:".count)))
                    line = try XCTUnwrap((row["segment"] as? NSNumber)?.intValue)
                    let rawID = try XCTUnwrap((row["id"] as? NSNumber)?.uint64Value)
                    title = try XCTUnwrap(row["title"] as? String)
                    XCTAssertTrue(canonicalPositions.contains("\(book):\(line)"))
                    id = "otzaria:\(path):\(rawID):\(line)"
                }
                XCTAssertEqual(title, metadata.books[String(book)])
                if sourceByID[id] == nil {
                    sourceByID[id] = row
                    sourceOrder.append(id)
                    if pageIndex > 0 { laterPageIDs.append(id) }
                } else {
                    XCTAssertEqual(try canonicalObservationBytes(try XCTUnwrap(sourceByID[id])),
                                   try canonicalObservationBytes(row),
                                   "A repeated engine identity cannot change its original metadata")
                }
            }
            expectedOffset += rows.count
            XCTAssertEqual((event["nextOffset"] as? NSNumber)?.intValue, expectedOffset,
                           "Cursor must consume actual raw engine rows, including any duplicate identities")
            if engine == "zayit" {
                let accumulated = try XCTUnwrap(event["accumulatedSource"] as? [[String: Any]])
                XCTAssertEqual(accumulated.count, sourceOrder.count)
                for (id, retained) in zip(sourceOrder, accumulated) {
                    XCTAssertEqual(try canonicalObservationBytes(try XCTUnwrap(sourceByID[id])),
                                   try canonicalObservationBytes(retained),
                                   "Earlier pages must retain every original provider field")
                }
            } else {
                let retained = try XCTUnwrap(event["retainedRecords"] as? [[String: Any]])
                XCTAssertEqual(retained.count, sourceOrder.count)
                for (id, record) in zip(sourceOrder, retained) {
                    XCTAssertEqual(try canonicalObservationBytes(try XCTUnwrap(sourceByID[id])),
                                   try canonicalObservationBytes(try XCTUnwrap(record["metadata"])),
                                   "Metadata must remain paired with its original identity after every page")
                    let item = try XCTUnwrap(record["item"] as? [String: Any])
                    XCTAssertEqual(item["id"] as? String, id)
                    if let prior = retainedItemByID[id] {
                        XCTAssertEqual(try canonicalObservationBytes(item), try canonicalObservationBytes(prior))
                    }
                    retainedItemByID[id] = item
                }
            }
        }
        let published = try XCTUnwrap(selected.last { $0["event"] as? String == "published" })
        let items = try XCTUnwrap(published["items"] as? [[String: Any]])
        let ids = try items.map { try XCTUnwrap($0["id"] as? String) }
        XCTAssertEqual(ids, sourceOrder, "The original UI must publish the real accumulated provider order")
        XCTAssertEqual(Set(ids).count, ids.count, "No duplicate identity may appear in the real UI model")
        XCTAssertGreaterThanOrEqual(ids.count, minimumRows)
        for item in items {
            let id = try XCTUnwrap(item["id"] as? String)
            let raw = try XCTUnwrap(sourceByID[id])
            let book = try XCTUnwrap((item["bookID"] as? NSNumber)?.intValue)
            let line = try XCTUnwrap((item["lineIndex"] as? NSNumber)?.intValue)
            XCTAssertTrue(canonicalPositions.contains("\(book):\(line)"))
            XCTAssertEqual(item["bookTitle"] as? String, metadata.books[String(book)])
            XCTAssertEqual(item["locator"] as? String, "otzaria|book:\(book)|line:\(line)")
            XCTAssertEqual(item["reference"] as? String, raw["reference"] as? String ?? "")
            if engine == "zayit" {
                XCTAssertEqual(item["highlightTerms"] as? [String], raw["matched_terms"] as? [String])
                XCTAssertEqual((raw["book_id"] as? NSNumber)?.intValue, book)
                XCTAssertEqual((raw["line_index"] as? NSNumber)?.intValue, line)
            } else {
                XCTAssertEqual(try canonicalObservationBytes(item),
                               try canonicalObservationBytes(try XCTUnwrap(retainedItemByID[id])))
            }
        }
        let evidence = XCTAttachment(data: try Data(contentsOf: url), uniformTypeIdentifier: "public.plain-text")
        evidence.name = "actual-" + engine + "-provider-pages-and-native-published-results"
        evidence.lifetime = .keepAlways
        add(evidence)
        XCTAssertEqual(try queryField().value as? String, "אמר")
        XCTAssertFalse(element("global-search-page-error").exists)
        XCTAssertFalse(element("global-search-dirty").exists)
        try require("global-search-result-filter").buttons.firstMatch.tap() // the field\'s own clear button
        XCTAssertEqual(try unfilteredLoadedCount(), items.count)
        XCTAssertTrue(ids.contains(String(originalID.dropFirst("search-result-preview-toggle-".count))))

        // Open a genuine later-page result, using independently sealed SQL for
        // its expected book/line rather than trusting the UI's own title.
        let chosenID = try XCTUnwrap(laterPageIDs.first { id in
            guard let raw = sourceByID[id] else { return false }
            let snippet = raw[engine == "zayit" ? "snippet_html" : "text"] as? String ?? ""
            return snippet.count > 100
        })
        let chosen = try XCTUnwrap(items.first { $0["id"] as? String == chosenID })
        let book = try XCTUnwrap((chosen["bookID"] as? NSNumber)?.intValue)
        let line = try XCTUnwrap((chosen["lineIndex"] as? NSNumber)?.intValue)
        let row = app.buttons["search-result-preview-toggle-" + chosenID]
        for _ in 0..<24 {
            if row.exists && row.isHittable { break }
            try require("global-search-results").swipeUp()
        }
        XCTAssertTrue(row.exists)
        XCTAssertTrue(row.isHittable, "An actual later-page result must remain reachable")
        row.tap()
        try require("search-result-expanded-preview-" + chosenID)
        let open = try require("search-result-open-" + chosenID)
        for _ in 0..<6 {
            if open.isHittable { break }
            try require("global-search-results").swipeUp()
        }
        XCTAssertTrue(open.isHittable)
        open.tap()
        let expectedLocator = "otzaria|book:\(book)|line:\(line)"
        let targetRendered = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let locator = self.app.staticTexts["reader-current-locator"]
            return locator.exists && locator.label == expectedLocator
                && self.getRenderedHighlightSnapshot()?.locator == expectedLocator
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [targetRendered], timeout: 30), .completed,
                       "Opening a later page must finish rendering that exact source, not a retained reader")
        assertReaderHasText()
        XCTAssertEqual(try require("reader-current-locator").label, expectedLocator)
        XCTAssertTrue(try require("reader-header-title").label.contains(try XCTUnwrap(metadata.books[String(book)])))
        let rendered = try XCTUnwrap(getRenderedHighlightSnapshot())
        XCTAssertEqual(rendered.locator, expectedLocator)
        XCTAssertGreaterThan(rendered.searchHighlightCount, 0)
    }

}


// MARK: - Original Search Data status and repair on the owned miniature fixture

private enum SearchDataNativeFixtureError: Error { case rejected(String) }

private func requireSearchDataFixture(_ condition: Bool, _ reason: String) throws {
    guard condition else {
        XCTFail(reason)
        throw SearchDataNativeFixtureError.rejected(reason)
    }
}

private func searchDataFileBytes(_ url: URL, maximum: Int = 128 * 1024 * 1024) throws -> Data {
    let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
    try requireSearchDataFixture(values.isRegularFile == true && values.isSymbolicLink == false,
                                 "The owned fixture file must be regular and must not be a symbolic link")
    try requireSearchDataFixture((values.fileSize ?? maximum + 1) <= maximum, "Bound the miniature fixture read")
    return try Data(contentsOf: url)
}

private func searchDataDigest(_ data: Data) -> String {
    SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

// MARK: - Original engine metadata after an explicit fixture reinstallation

private struct SearchDataNativeEngineMetadata: Decodable {
    let format: String
    let schema_version: UInt32
    let engine_version: String
    let tantivy_version: String
    let created_at_unix_seconds: UInt64
}

private enum SearchDataNativeMetadataError: Error { case rejected(String) }

/// The original miniTest10 artifact contains seven Tantivy files, not this
/// sidecar. The unchanged Rust engine creates it when opening a fresh install.
/// Only that original creation second may change during an explicit reinstall;
/// every other byte and the complete nine-file inventory remain checked.
private func searchDataVerifyRegeneratedEngineMetadata(
    original: Data,
    repaired: Data,
    reinstallationStartedAt: Date,
    observedAt: Date
) throws {
    func require(_ valid: Bool, _ reason: String) throws {
        if !valid { throw SearchDataNativeMetadataError.rejected(reason) }
    }
    let keys: Set<String> = [
        "format", "schema_version", "engine_version", "tantivy_version", "created_at_unix_seconds"
    ]
    func decode(_ data: Data) throws -> (SearchDataNativeEngineMetadata, String) {
        guard let text = String(data: data, encoding: .utf8),
              let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw SearchDataNativeMetadataError.rejected("Original engine metadata must be a UTF-8 JSON object")
        }
        try require(Set(object.keys) == keys, "Retain exactly the original five metadata fields")
        for key in keys {
            try require(text.components(separatedBy: "\"" + key + "\"").count == 2,
                        "Each original metadata field must occur exactly once")
        }
        let value = try JSONDecoder().decode(SearchDataNativeEngineMetadata.self, from: data)
        try require(value.format == "otzaria-search-index" && value.schema_version == 4
            && value.engine_version == "0.1.0" && value.tantivy_version == "0.26.1"
            && value.created_at_unix_seconds > 0,
            "Require the original source-pinned miniTest10 v6 engine metadata")
        return (value, text)
    }
    let (before, beforeText) = try decode(original)
    let (after, afterText) = try decode(repaired)
    let start = reinstallationStartedAt.timeIntervalSince1970
    let end = observedAt.timeIntervalSince1970
    try require(start.isFinite && end.isFinite && start > 0 && end >= start
        && end < Double(UInt64.max), "Require an actual bounded observation interval")
    let lower = UInt64(start.rounded(.down))
    let upper = UInt64(end.rounded(.down))
    try require(after.created_at_unix_seconds >= before.created_at_unix_seconds
        && (lower...upper).contains(after.created_at_unix_seconds),
        "The original engine creation second must fall within this real reinstallation")
    let beforeField = "\"created_at_unix_seconds\": \(before.created_at_unix_seconds)"
    let afterField = "\"created_at_unix_seconds\": \(after.created_at_unix_seconds)"
    try require(beforeText.components(separatedBy: beforeField).count == 2
        && afterText.components(separatedBy: afterField).count == 2,
        "Require the original engine's exact metadata field serialization")
    try require(afterText.replacingOccurrences(of: afterField, with: beforeField).utf8.elementsEqual(beforeText.utf8),
                "Every metadata byte except the bounded creation second must remain identical")
}

// MARK: - Complete owned index payload inventory

private func searchDataIndexInventory(_ root: URL, includeSecondaryIdentity: Bool = false) throws -> [String: String] {
    try requireSearchDataFixture(root.standardizedFileURL.path == root.resolvingSymlinksInPath().path,
                                 "Do not follow a fixture path through symbolic links")
    let files = try XCTUnwrap(FileManager.default.enumerator(
        at: root, includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey, .fileSizeKey]))
    var result: [String: String] = [:]
    var bytes = 0
    for case let file as URL in files {
        let values = try file.resourceValues(forKeys: [.isRegularFileKey, .isDirectoryKey, .isSymbolicLinkKey])
        try requireSearchDataFixture(values.isSymbolicLink == false, "Index fixtures cannot contain symbolic links")
        if values.isDirectory == true { continue }
        try requireSearchDataFixture(values.isRegularFile == true, "Index fixtures must contain only regular files")
        let path = Array(file.standardizedFileURL.pathComponents.dropFirst(root.standardizedFileURL.pathComponents.count))
        try requireSearchDataFixture(file.standardizedFileURL.pathComponents.starts(with: root.standardizedFileURL.pathComponents)
            && !path.isEmpty && !path.contains(".."), "Every inventory item must remain inside the exact owned index")
        let relative = path.joined(separator: "/")
        let data = try searchDataFileBytes(file)
        bytes += data.count
        try requireSearchDataFixture(bytes <= 256 * 1024 * 1024 && result.count < 256,
                                     "Only the bounded miniTest10 index may be inventoried")
        // Tantivy owns these empty OS lock files. They are not index payload.
        if [".tantivy-meta.lock", ".tantivy-writer.lock"].contains(relative) {
            try requireSearchDataFixture(data.isEmpty, "Only empty original Tantivy lock files may be excluded")
            continue
        }
        if relative == "otzaria_search_identity.json" && !includeSecondaryIdentity { continue }
        result[relative] = searchDataDigest(data)
    }
    try requireSearchDataFixture(result["meta.json"] != nil && result["otzaria_prebuilt_installation.json"] != nil,
                                 "The original Tantivy index and trusted installation manifest must both exist")
    return result
}

private struct SearchDataNativeFixture {
    let appContainer: URL
    let root: URL
    let index: URL
    let database: URL
    let databaseManifest: URL
    let ownerMetadata: URL
    let ownerMetadataBytes: Data
    let databaseDigest: String
    let databaseManifestBytes: Data
    let indexPayload: [String: String]
    let engineMetadataBytes: Data
    let documentCount: Int

    func verifyOwner() throws {
        for directory in [root, index.deletingLastPathComponent(), database.deletingLastPathComponent(),
                          appContainer.appendingPathComponent("Documents", isDirectory: true)] {
            try requireSearchDataFixture(directory.standardizedFileURL.path == directory.resolvingSymlinksInPath().path,
                                         "Every fixture and backup parent must retain its canonical owned path")
        }
        try requireSearchDataFixture(try searchDataFileBytes(ownerMetadata, maximum: 65536) == ownerMetadataBytes,
                                     "The original owned Simulator container must be unchanged")
    }

    func verifyBooksAndOwner() throws {
        try verifyOwner()
        try requireSearchDataFixture(searchDataDigest(try searchDataFileBytes(database)) == databaseDigest,
                                     "Search repair must preserve the exact canonical miniature book database")
        try requireSearchDataFixture(try searchDataFileBytes(databaseManifest, maximum: 1024 * 1024) == databaseManifestBytes,
                                     "Search repair must preserve the original database installation manifest")
    }
}

@MainActor
private final class SearchDataNativeRestoration {
    let restore: @MainActor () throws -> Void
    init(_ restore: @escaping @MainActor () throws -> Void) { self.restore = restore }
    func run() throws { try restore() }
}

/// Actual status text, original controls, original engine and real miniature
/// artifact installation. No readiness override or replacement engine is used.
final class SearchDataNativeAcceptanceTests: R27NativeUIBase {
    override var readerTestTier: TestTier { .realUI }

    @MainActor
    private func launchSearchDataReader() throws {
        XCTAssertTrue(isPad, "This additional source-bound gate requires an iPad Simulator")
        XCUIDevice.shared.orientation = .landscapeLeft
        launchReader(backend: "otzaria")
        _ = try assertTarget(backend: "otzaria")
        try requireSearchDataFixture(app.launchEnvironment["OTZARIA_DATA_PROFILE"] == "miniTest10"
            && !app.launchArguments.contains("-smokeBypassBootstrap")
            && !app.launchArguments.contains("-OTZARIA_SHARED_ROOT_OVERRIDE")
            && app.launchEnvironment["OTZARIA_SHARED_ROOT_OVERRIDE"] == nil,
            "Only the normal miniature bootstrap with original storage ownership is allowed")
        for (key, value) in [("-OtzariaDataProfile", "miniTest10"),
                             ("-studyWorkspaceTestingNamespace", workspaceNamespace),
                             ("-preferredBackend", "otzaria")] {
            let matches = app.launchArguments.indices.filter { app.launchArguments[$0] == key }
            try requireSearchDataFixture(matches.count == 1, "Require one explicit original launch argument: \(key)")
            let index = try XCTUnwrap(matches.first)
            try requireSearchDataFixture(app.launchArguments.indices.contains(index + 1)
                && app.launchArguments[index + 1] == value, "Reject an unexpected fixture or namespace")
        }
    }

    @MainActor
    private func fixture() throws -> SearchDataNativeFixture {
        try requireSearchDataFixture(UUID(uuidString: workspaceNamespace) != nil, "Require this test's isolated UUID")
        let sidecar = try workspaceSidecarURL().standardizedFileURL
        let suffix = ["Library", "Application Support", "ChavrusaText", "StudyWorkspace", "UITests", workspaceNamespace + ".json"]
        try requireSearchDataFixture(Array(sidecar.pathComponents.suffix(suffix.count)) == suffix, "Require the exact owned sidecar")
        var container = sidecar
        for _ in suffix { container.deleteLastPathComponent() }
        let parent = try workspaceContainerParent().standardizedFileURL
        try requireSearchDataFixture(container.deletingLastPathComponent() == parent
            && UUID(uuidString: container.lastPathComponent) != nil, "Require the current original app installation")
        let simulatorData = parent.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let udid = try XCTUnwrap(ProcessInfo.processInfo.environment["SIMULATOR_UDID"])
        try requireSearchDataFixture(UUID(uuidString: udid) != nil
            && simulatorData.lastPathComponent == "data"
            && simulatorData.deletingLastPathComponent().lastPathComponent.lowercased() == udid.lowercased()
            && Array(parent.pathComponents.suffix(3)) == ["Containers", "Data", "Application"],
            "Never access data outside this owned disposable Simulator")
        func metadata(_ owner: URL) throws -> (URL, Data, String?) {
            let url = owner.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            let bytes = try searchDataFileBytes(url, maximum: 65536)
            let value = try XCTUnwrap(PropertyListSerialization.propertyList(from: bytes, format: nil) as? [String: Any])
            return (url, bytes, value["MCMMetadataIdentifier"] as? String)
        }
        let appOwner = try metadata(container)
        try requireSearchDataFixture(appOwner.2 == "com.davidpovarsky.chavrusatext", "The sidecar must belong to the original app")
        let groups = simulatorData.appendingPathComponent("Containers/Shared/AppGroup", isDirectory: true)
        let children = (try? FileManager.default.contentsOfDirectory(
            at: groups, includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])) ?? []
        try requireSearchDataFixture(children.count <= 256, "Bound App Group discovery to this Simulator")
        var owners: [(URL, URL, Data)] = []
        for child in children {
            let values = try child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard values.isDirectory == true, values.isSymbolicLink == false,
                  UUID(uuidString: child.lastPathComponent) != nil,
                  let value = try? metadata(child), value.2 == "group.com.davidpovarsky.itorah" else { continue }
            owners.append((child, value.0, value.1))
        }
        try requireSearchDataFixture(owners.count <= 1, "Ambiguous original App Group ownership is a failure")
        let owner = owners.first ?? (container.appendingPathComponent("Library/Application Support/Maktabah-Debug", isDirectory: true),
                                     appOwner.0, appOwner.1)
        let root = owner.0.standardizedFileURL
        try requireSearchDataFixture(root.pathComponents.starts(with: simulatorData.pathComponents)
            && root.path == root.resolvingSymlinksInPath().path, "Do not follow storage outside the exact Simulator")
        let profile = root.appendingPathComponent("Otzaria/Profiles/miniTest10", isDirectory: true)
        let database = profile.appendingPathComponent("database/seforim.db")
        let databaseManifest = profile.appendingPathComponent("database/seforim-installation.json")
        let databaseBytes = try searchDataFileBytes(database)
        let digest = searchDataDigest(databaseBytes)
        try requireSearchDataFixture(databaseBytes.count == 15470592
            && digest == "d3d9bfcc2320a987a0391ad23fa72abcf6fd1fa0f3cba95adc05096e05a9edef",
            "Only the existing source-pinned miniTest10 v6 database is eligible for fault injection")
        let databaseManifestBytes = try searchDataFileBytes(databaseManifest, maximum: 1024 * 1024)
        let databaseRecord = try XCTUnwrap(JSONSerialization.jsonObject(with: databaseManifestBytes) as? [String: Any])
        try requireSearchDataFixture(databaseRecord["profileID"] as? String == "miniTest10"
            && databaseRecord["profileVersion"] as? Int == 6, "The original database manifest must corroborate the profile")
        let index = profile.appendingPathComponent("otzariaSearch/managed-library", isDirectory: true)
        for extensionName in ["previous", "building", "installing"] {
            try requireSearchDataFixture(!FileManager.default.fileExists(atPath: index.appendingPathExtension(extensionName).path),
                                         "Do not mutate a fixture with an existing pending replacement")
        }
        let install = try XCTUnwrap(JSONSerialization.jsonObject(with: searchDataFileBytes(
            index.appendingPathComponent("otzaria_prebuilt_installation.json"), maximum: 1024 * 1024)) as? [String: Any])
        let source = try XCTUnwrap(install["sourceDatabase"] as? [String: Any])
        let lexical = try XCTUnwrap(install["lexicalArtifact"] as? [String: Any])
        let count = try XCTUnwrap(lexical["documentCount"] as? Int)
        try requireSearchDataFixture(install["profileID"] as? String == "miniTest10"
            && install["profileVersion"] as? Int == 6
            && source["databaseSHA256"] as? String == digest && count == 18879,
            "Require the genuine installed miniature artifact, never a manufactured index")
        let payload = try searchDataIndexInventory(index)
        let parts = try XCTUnwrap(lexical["parts"] as? [[String: Any]])
        let paths = try parts.map { try XCTUnwrap($0["destinationPath"] as? String) }
        try requireSearchDataFixture(lexical["fileCount"] as? Int == 7 && paths.count == 7
            && Set(paths).count == 7 && paths.contains("meta.json")
            && !paths.contains("otzaria_index_meta.json")
            && Set(payload.keys) == Set(paths).union([
                "otzaria_index_meta.json", "otzaria_prebuilt_installation.json"
            ]), "Require the exact original seven-file artifact and both retained metadata files")
        let engineMetadata = try searchDataFileBytes(
            index.appendingPathComponent("otzaria_index_meta.json"), maximum: 65536)
        try requireSearchDataFixture(searchDataDigest(engineMetadata) == payload["otzaria_index_meta.json"],
                                     "Capture the exact inventoried original engine metadata")
        let metadataAttachment = XCTAttachment(data: engineMetadata, uniformTypeIdentifier: "public.json")
        metadataAttachment.name = "search-data-original-engine-metadata"
        metadataAttachment.lifetime = .keepAlways
        add(metadataAttachment)
        let result = SearchDataNativeFixture(appContainer: container, root: root, index: index,
            database: database, databaseManifest: databaseManifest, ownerMetadata: owner.1,
            ownerMetadataBytes: owner.2, databaseDigest: digest, databaseManifestBytes: databaseManifestBytes,
            indexPayload: payload, engineMetadataBytes: engineMetadata, documentCount: count)
        try result.verifyBooksAndOwner()
        let proof: [String: Any] = ["simulatorUDID": udid, "namespace": workspaceNamespace,
            "storageRoot": root.path, "databaseSHA256": digest,
            "indexPayloadSHA256": result.indexPayload, "expectedDocuments": count,
            "scope": "owned miniature fixture identity; actual UI status and query are separate assertions"]
        let attachment = XCTAttachment(data: try JSONSerialization.data(withJSONObject: proof, options: [.sortedKeys]), uniformTypeIdentifier: "public.json")
        attachment.name = "search-data-original-fixture-ownership"
        attachment.lifetime = .keepAlways
        add(attachment)
        return result
    }

    @MainActor
    @discardableResult
    private func backupForMutation(_ value: SearchDataNativeFixture) throws -> Int {
        app.terminate()
        try requireSearchDataFixture(app.state == .notRunning, "Close every app engine before changing an owned fixture")
        try value.verifyBooksAndOwner()
        let original = try searchDataIndexInventory(value.index, includeSecondaryIdentity: true)
        let permissions = try XCTUnwrap((try FileManager.default.attributesOfItem(
            atPath: value.index.deletingLastPathComponent().path)[.posixPermissions]) as? NSNumber).intValue
        try requireSearchDataFixture(permissions & 0o222 != 0, "The original owned index parent must be writable")
        let backup = value.appContainer.appendingPathComponent("Documents/search-data-" + workspaceNamespace, isDirectory: true)
        try requireSearchDataFixture(!FileManager.default.fileExists(atPath: backup.path), "Never overwrite another backup")
        try FileManager.default.copyItem(at: value.index, to: backup)
        try requireSearchDataFixture(try searchDataIndexInventory(backup, includeSecondaryIdentity: true) == original,
                                     "The complete original index backup must be byte-verified before any mutation")
        let application = app!
        let restore = SearchDataNativeRestoration {
            application.terminate()
            try requireSearchDataFixture(application.state == .notRunning, "Stop the original app before fixture restoration")
            // Book-integrity failures must not prevent cleanup of this test's
            // index fault. Changed storage ownership still forbids any write.
            try value.verifyOwner()
            try FileManager.default.setAttributes([.posixPermissions: permissions],
                ofItemAtPath: value.index.deletingLastPathComponent().path)
            try requireSearchDataFixture(try searchDataIndexInventory(backup, includeSecondaryIdentity: true) == original,
                                         "Never restore an altered or unverified backup")
            for extensionName in ["previous", "building", "installing"] {
                let temporary = value.index.appendingPathExtension(extensionName)
                if FileManager.default.fileExists(atPath: temporary.path) {
                    // fixture() proved these exact sibling paths absent before
                    // the test. Never touch downloads or another profile.
                    let values = try temporary.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                    try requireSearchDataFixture(values.isDirectory == true && values.isSymbolicLink == false
                        && temporary.deletingLastPathComponent() == value.index.deletingLastPathComponent()
                        && temporary.standardizedFileURL.path == temporary.resolvingSymlinksInPath().path,
                        "Only this test's exact original staging/previous directories may be removed")
                    try FileManager.default.removeItem(at: temporary)
                }
            }
            if FileManager.default.fileExists(atPath: value.index.path) { try FileManager.default.removeItem(at: value.index) }
            try FileManager.default.moveItem(at: backup, to: value.index)
            try requireSearchDataFixture(try searchDataIndexInventory(value.index, includeSecondaryIdentity: true) == original,
                                         "Restore the exact original fixture bytes even after a test failure")
            let restoredMode = try XCTUnwrap((try FileManager.default.attributesOfItem(
                atPath: value.index.deletingLastPathComponent().path)[.posixPermissions]) as? NSNumber).intValue
            try requireSearchDataFixture(restoredMode == permissions, "Restore the exact original POSIX permissions")
            try value.verifyBooksAndOwner()
        }
        addTeardownBlock { try await restore.run() }
        return permissions
    }

    @MainActor
    private func openSearchData() throws {
        let tab = findTabButton(hebrew: "חיפוש", english: "Search")
        XCTAssertTrue(tab.exists || tab.waitForExistence(timeout: 30))
        tap(tab)
        let more = app.buttons["global-search-more"]
        XCTAssertTrue(more.exists || more.waitForExistence(timeout: 30))
        tap(more)
        tap(app.buttons["global-search-data"])
        XCTAssertTrue(app.staticTexts["search-data-otzaria-status"].waitForExistence(timeout: 30))
    }

    @MainActor
    private func status(_ predicate: NSPredicate, named name: String, timeout: TimeInterval = 60) {
        let target = app.staticTexts["search-data-otzaria-status"]
        let list = app.descendants(matching: .any)["search-data-screen"]
        for _ in 0..<6 {
            if target.exists && target.isHittable { break }
            XCTAssertTrue(list.exists)
            list.swipeDown()
        }
        XCTAssertTrue(target.exists && target.isHittable, "Observe the visible original status row")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: target)], timeout: timeout), .completed,
                       "The original Search Data status must reflect the actual engine and on-disk fixture")
        let attachment = XCTAttachment(string: target.label + "\n" + app.debugDescription)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        capture(name)
    }

    @MainActor
    private func ready(_ value: SearchDataNativeFixture, named name: String, timeout: TimeInterval = 60) {
        status(NSPredicate(format: "label == %@", "האינדקס מוכן (\(value.documentCount) מסמכים)"), named: name, timeout: timeout)
    }

    @MainActor
    private func dataAction(_ identifier: String, earlier: Bool = false) throws -> XCUIElement {
        let action = app.buttons[identifier]
        let list = app.descendants(matching: .any)["search-data-screen"]
        for _ in 0..<6 {
            if action.exists && action.isHittable { return action }
            XCTAssertTrue(list.exists)
            if earlier { list.swipeDown() } else { list.swipeUp() }
        }
        XCTFail("The original Search Data action must be reachable: \(identifier)")
        throw SearchDataNativeFixtureError.rejected(identifier)
    }

    @MainActor
    private func actualQueryAfterClosingData() throws {
        tap(try dataAction("search-data-close", earlier: true))
        let field = app.descendants(matching: .any)["global-search-query"]
        XCTAssertTrue(field.waitForExistence(timeout: 20))
        tap(field)
        if let value = field.value as? String, !value.isEmpty, value != field.placeholderValue {
            let clear = field.buttons.allElementsBoundByIndex.filter(\.isHittable)
            XCTAssertEqual(clear.count, 1)
            tap(try XCTUnwrap(clear.first))
        }
        field.typeText("בראשית ברא\n") // Existing canonical miniTest10 golden query.
        let row = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "search-result-preview-toggle-")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 90), "A ready label alone cannot establish real search results")
        XCTAssertTrue(row.isHittable)
        capture("search-data-original-query-results")
    }

    @MainActor
    private func verifyRecoveredAndCold(
        _ value: SearchDataNativeFixture,
        reinstallationStartedAt: Date? = nil
    ) throws {
        ready(value, named: "search-data-after-recovery", timeout: 180)
        try value.verifyBooksAndOwner()
        var expectedPayload = value.indexPayload
        if let reinstallationStartedAt {
            let repairedMetadata = try searchDataFileBytes(
                value.index.appendingPathComponent("otzaria_index_meta.json"), maximum: 65536)
            let observedAt = Date()
            let metadataAttachment = XCTAttachment(data: repairedMetadata, uniformTypeIdentifier: "public.json")
            metadataAttachment.name = "search-data-reinstalled-engine-metadata"
            metadataAttachment.lifetime = .keepAlways
            add(metadataAttachment)
            let proof: [String: Any] = [
                "reinstallationStartedAt": reinstallationStartedAt.timeIntervalSince1970,
                "observedAt": observedAt.timeIntervalSince1970,
                "originalSHA256": searchDataDigest(value.engineMetadataBytes),
                "repairedSHA256": searchDataDigest(repairedMetadata),
                "scope": "original engine-generated creation second; every other metadata byte and all nine files remain checked"
            ]
            let attachment = XCTAttachment(
                data: try JSONSerialization.data(withJSONObject: proof, options: [.sortedKeys]),
                uniformTypeIdentifier: "public.json")
            attachment.name = "search-data-reinstallation-metadata-interval"
            attachment.lifetime = .keepAlways
            add(attachment)
            try searchDataVerifyRegeneratedEngineMetadata(
                original: value.engineMetadataBytes, repaired: repairedMetadata,
                reinstallationStartedAt: reinstallationStartedAt, observedAt: observedAt)
            expectedPayload["otzaria_index_meta.json"] = searchDataDigest(repairedMetadata)
        }
        XCTAssertEqual(try searchDataIndexInventory(value.index), expectedPayload)
        try actualQueryAfterClosingData()
        app.terminate()
        try launchSearchDataReader()
        try openSearchData()
        ready(value, named: "search-data-after-repaired-cold-launch")
        try actualQueryAfterClosingData()
        try value.verifyBooksAndOwner()
        XCTAssertEqual(try searchDataIndexInventory(value.index), expectedPayload,
                       "Cold validation must preserve every repaired index and metadata byte")
    }

    @MainActor
    func testHealthySearchDataAndColdLaunchMatchInstalledDocumentCount() throws {
        try launchSearchDataReader()
        let value = try fixture()
        try openSearchData()
        ready(value, named: "search-data-healthy-original-status")
        try actualQueryAfterClosingData()
        app.terminate()
        try launchSearchDataReader()
        try openSearchData()
        ready(value, named: "search-data-healthy-cold-status")
        try actualQueryAfterClosingData()
        try value.verifyBooksAndOwner()
        XCTAssertEqual(try searchDataIndexInventory(value.index), value.indexPayload)
    }

    @MainActor
    func testMissingSecondaryIdentityRecoversOriginalIndexAndColdLaunch() throws {
        try launchSearchDataReader()
        let value = try fixture()
        try openSearchData()
        ready(value, named: "search-data-before-secondary-metadata-loss")
        try backupForMutation(value)
        let identity = value.index.appendingPathComponent("otzaria_search_identity.json")
        _ = try searchDataFileBytes(identity, maximum: 1024 * 1024)
        try FileManager.default.removeItem(at: identity)
        XCTAssertFalse(FileManager.default.fileExists(atPath: identity.path))
        try launchSearchDataReader()
        try openSearchData()
        ready(value, named: "search-data-trusted-secondary-metadata-recovered")
        let recovered = try searchDataFileBytes(identity, maximum: 1024 * 1024)
        XCTAssertNotNil(try JSONSerialization.jsonObject(with: recovered) as? [String: Any])
        try verifyRecoveredAndCold(value)
        XCTAssertEqual(try searchDataFileBytes(identity, maximum: 1024 * 1024), recovered,
                       "A second cold validation must retain the recovered canonical identity")
    }

    @MainActor
    func testCorruptIndexShowsRepairRequiredAndOriginalRepairSurvivesColdLaunch() throws {
        try launchSearchDataReader()
        let value = try fixture()
        try openSearchData()
        ready(value, named: "search-data-before-corrupt-owned-meta")
        try backupForMutation(value)
        let meta = value.index.appendingPathComponent("meta.json")
        _ = try searchDataFileBytes(meta)
        let corrupt = Data("owned miniTest10 Native negative fixture; deliberately invalid JSON\n".utf8)
        try corrupt.write(to: meta, options: .atomic)
        XCTAssertEqual(try searchDataFileBytes(meta), corrupt)
        try launchSearchDataReader()
        try openSearchData()
        status(NSPredicate(format: "label BEGINSWITH %@", "נדרש תיקון לאינדקס:"), named: "search-data-real-corruption-fails-closed")
        try value.verifyBooksAndOwner()
        let repair = try dataAction("search-data-repair-otzaria")
        let reinstallationStartedAt = Date()
        tap(repair)
        try verifyRecoveredAndCold(value, reinstallationStartedAt: reinstallationStartedAt)
    }

    @MainActor
    func testMissingIndexUsesOriginalRemoveAndInstallWithoutChangingBooks() throws {
        try launchSearchDataReader()
        let value = try fixture()
        try openSearchData()
        ready(value, named: "search-data-before-original-remove")
        try backupForMutation(value)
        try launchSearchDataReader()
        try openSearchData()
        ready(value, named: "search-data-original-remove-precondition")
        tap(try dataAction("search-data-remove-otzaria"))
        status(NSPredicate(format: "label == %@", "האינדקס עדיין לא נבנה"), named: "search-data-original-removal-is-not-ready")
        XCTAssertFalse(FileManager.default.fileExists(atPath: value.index.path))
        try value.verifyBooksAndOwner()
        let repair = try dataAction("search-data-repair-otzaria")
        let reinstallationStartedAt = Date()
        tap(repair)
        try verifyRecoveredAndCold(value, reinstallationStartedAt: reinstallationStartedAt)
    }

    @MainActor
    func testRepairFailureKeepsOriginalIndexAndExposesAWorkingRetry() throws {
        try launchSearchDataReader()
        let value = try fixture()
        try openSearchData()
        ready(value, named: "search-data-before-owned-install-write-denial")
        let permissions = try backupForMutation(value)
        let meta = value.index.appendingPathComponent("meta.json")
        try Data("owned miniTest10 repair failure fixture; deliberately invalid JSON\n".utf8)
            .write(to: meta, options: .atomic)
        try launchSearchDataReader()
        try openSearchData()
        status(NSPredicate(format: "label BEGINSWITH %@", "נדרש תיקון לאינדקס:"), named: "search-data-before-real-install-failure")
        let beforeFailure = try searchDataIndexInventory(value.index, includeSecondaryIdentity: true)
        let parent = value.index.deletingLastPathComponent()
        // Actual filesystem denial on this disposable miniature index parent.
        // The teardown registered before the mutation restores both permissions
        // and complete original bytes, including after assertion failure.
        try FileManager.default.setAttributes([.posixPermissions: permissions & ~0o222], ofItemAtPath: parent.path)
        try requireSearchDataFixture(!FileManager.default.isWritableFile(atPath: parent.path),
                                     "Require an actual OS write denial; never inject a fake failed status")
        tap(try dataAction("search-data-repair-otzaria"))
        status(NSPredicate(format: "label BEGINSWITH %@", "שגיאת אינדוקס:"), named: "search-data-real-install-failure-is-visible", timeout: 180)
        try value.verifyBooksAndOwner()
        XCTAssertEqual(try searchDataIndexInventory(value.index, includeSecondaryIdentity: true), beforeFailure,
                       "A failed replacement must preserve even the original damaged index for recovery")
        let retry = try dataAction("search-data-repair-otzaria")
        XCTAssertTrue(retry.isEnabled && retry.isHittable, "The original repair control must remain actionable after failure")
        try FileManager.default.setAttributes([.posixPermissions: permissions], ofItemAtPath: parent.path)
        try requireSearchDataFixture(FileManager.default.isWritableFile(atPath: parent.path), "Restore the real write precondition")
        let reinstallationStartedAt = Date()
        tap(retry)
        try verifyRecoveredAndCold(value, reinstallationStartedAt: reinstallationStartedAt)
    }

}


// MARK: - Published production v40 through the original application

/// These gates use the already installed, managed production v40 database.
/// Nothing is copied into the app or substituted for an engine. The runner must
/// keep this app installation between the install gate and the page gates.
final class PublishedProductionSearchDataTests: MaktabahUITestBase {
    private let traceNamespace = UUID().uuidString
    private let v40Digest = "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01"
    private let otzariaArtifact = "f8fea8efcac5fc06b272a061b44f0e0ee66d16ae12f1e864f9510e437e929139"
    private let zayitArtifact = "17cabb80e86ac8c2d1a3ce16a4e1457d4351709798f2b91a84120d4dd0c6c480"

    private struct Installation {
        let container: URL
        let root: URL
        let owner: URL
        let ownerBytes: Data
        let manifestBytes: Data
        var database: URL { root.appendingPathComponent("Otzaria/seforim.db") }
        var manifest: URL { root.appendingPathComponent("Otzaria/seforim-installation.json") }
        var otzariaManifest: URL {
            root.appendingPathComponent("Otzaria/TantivySearchIndex/managed-library/otzaria_prebuilt_installation.json")
        }
        var zayitManifest: URL { root.appendingPathComponent("Otzaria/Zayit/zayit-installation.json") }
    }

    private func bytes(_ url: URL, maximum: Int = 1024 * 1024) throws -> Data {
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try requireSearchDataFixture(info.isRegularFile == true && info.isSymbolicLink == false
            && url.standardizedFileURL.path == url.resolvingSymlinksInPath().path
            && (info.fileSize ?? maximum + 1) <= maximum, "Require a bounded, regular original file: \(url.lastPathComponent)")
        return try Data(contentsOf: url)
    }

    private func object(_ url: URL) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: bytes(url)) as? [String: Any])
    }

    private func databaseDigest(_ url: URL) throws -> String {
        let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try requireSearchDataFixture(info.isRegularFile == true && info.isSymbolicLink == false
            && info.fileSize == 4_355_063_808
            && url.standardizedFileURL.path == url.resolvingSymlinksInPath().path,
            "Only the exact installed production v40 database is eligible")
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var digest = SHA256()
        var count: Int64 = 0
        while let block = try handle.read(upToCount: 4 * 1024 * 1024), !block.isEmpty {
            digest.update(data: block)
            count += Int64(block.count)
            try requireSearchDataFixture(count <= 4_355_063_808, "The database cannot grow during observation")
        }
        XCTAssertEqual(count, 4_355_063_808)
        return digest.finalize().map { String(format: "%02x", $0) }.joined()
    }

    private func installation() throws -> Installation {
        let supplied = try XCTUnwrap(ProcessInfo.processInfo.environment["PRODUCTION_SEARCH_CONTAINER_PARENT"],
            "Runner must supply this owned Simulator's Containers/Data/Application directory")
        let parent = URL(fileURLWithPath: supplied, isDirectory: true).standardizedFileURL
        let simulatorData = parent.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let udid = try XCTUnwrap(ProcessInfo.processInfo.environment["SIMULATOR_UDID"])
        try requireSearchDataFixture(UUID(uuidString: udid) != nil
            && simulatorData.lastPathComponent == "data"
            && simulatorData.deletingLastPathComponent().lastPathComponent.lowercased() == udid.lowercased()
            && Array(parent.pathComponents.suffix(3)) == ["Containers", "Data", "Application"],
            "Never inspect another Simulator or an external corpus")
        func owners(_ parent: URL, identifier: String) throws -> [(URL, URL, Data)] {
            let children = (try? FileManager.default.contentsOfDirectory(at: parent,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])) ?? []
            try requireSearchDataFixture(children.count <= 256, "Bound original container discovery")
            return try children.compactMap { child in
                let info = try child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard info.isDirectory == true, info.isSymbolicLink == false,
                      UUID(uuidString: child.lastPathComponent) != nil else { return nil }
                let metadata = child.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
                guard let data = try? bytes(metadata, maximum: 65536),
                      let value = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                      value["MCMMetadataIdentifier"] as? String == identifier else { return nil }
                return (child, metadata, data)
            }
        }
        let apps = try owners(parent, identifier: "com.davidpovarsky.chavrusatext")
        try requireSearchDataFixture(apps.count == 1, "Require exactly one original app installation")
        let appOwner = try XCTUnwrap(apps.first)
        let groups = try owners(simulatorData.appendingPathComponent("Containers/Shared/AppGroup"),
                                identifier: "group.com.davidpovarsky.itorah")
        try requireSearchDataFixture(groups.count <= 1, "Ambiguous App Group ownership is a failure")
        let owner = groups.first ?? (appOwner.0.appendingPathComponent("Library/Application Support/Maktabah-Debug"),
                                     appOwner.1, appOwner.2)
        let root = owner.0.standardizedFileURL
        try requireSearchDataFixture(root.pathComponents.starts(with: simulatorData.pathComponents)
            && root.path == root.resolvingSymlinksInPath().path, "Storage must remain inside this exact installation")
        let manifest = root.appendingPathComponent("Otzaria/seforim-installation.json")
        let record = try object(manifest)
        XCTAssertEqual(record["profileID"] as? String ?? "production", "production")
        XCTAssertEqual(record["releaseTag"] as? String, "v40-20261123094345")
        XCTAssertEqual((record["releaseID"] as? NSNumber)?.int64Value, 455_390_662)
        XCTAssertEqual((record["databaseFileSize"] as? NSNumber)?.int64Value, 4_355_063_808)
        return Installation(container: appOwner.0, root: root, owner: owner.1,
                            ownerBytes: owner.2, manifestBytes: try bytes(manifest))
    }

    private func verifyUnchanged(_ value: Installation, hashDatabase: Bool = true) throws {
        XCTAssertEqual(try bytes(value.owner, maximum: 65536), value.ownerBytes, "Retain original storage ownership")
        XCTAssertEqual(try bytes(value.manifest), value.manifestBytes, "Index operations must preserve the installed v40 manifest")
        if hashDatabase { XCTAssertEqual(try databaseDigest(value.database), v40Digest) }
    }

    private func verifyPackages(_ value: Installation) throws {
        let otzaria = try object(value.otzariaManifest)
        let zayit = try object(value.zayitManifest)
        XCTAssertEqual(otzaria["artifactIdentity"] as? String, otzariaArtifact)
        XCTAssertEqual(zayit["artifactIdentity"] as? String, zayitArtifact)
        for manifest in [otzaria, zayit] {
            XCTAssertEqual(manifest["profileID"] as? String ?? "production", "production")
        }
        let source = try XCTUnwrap(otzaria["sourceDatabase"] as? [String: Any])
        XCTAssertEqual(source["releaseTag"] as? String, "v40-20261123094345")
        XCTAssertEqual(source["databaseSHA256"] as? String, v40Digest)
        XCTAssertEqual((source["bookCount"] as? NSNumber)?.intValue, 8259)
        XCTAssertEqual((source["documentCount"] as? NSNumber)?.intValue, 7_925_185)
        let lexical = try XCTUnwrap(otzaria["lexicalArtifact"] as? [String: Any])
        XCTAssertEqual((lexical["documentCount"] as? NSNumber)?.intValue, 7_925_185)
        XCTAssertEqual((lexical["parts"] as? [Any])?.count, 15)
        let required = try XCTUnwrap(zayit["requiredDatabase"] as? [String: Any])
        XCTAssertEqual(required["releaseTag"] as? String, "v40-20261123094345")
        XCTAssertEqual(required["canonicalSHA256"] as? String, v40Digest)
        let counts = try XCTUnwrap(zayit["counts"] as? [String: Any])
        XCTAssertEqual((counts["books"] as? NSNumber)?.intValue, 8259)
        XCTAssertEqual((counts["lines"] as? NSNumber)?.intValue, 7_920_224)
        XCTAssertEqual((counts["documents"] as? NSNumber)?.intValue, 7_930_286)
        XCTAssertEqual((zayit["parts"] as? [Any])?.count, 74)
        for (name, path) in [("otzaria", value.otzariaManifest), ("zayit", value.zayitManifest)] {
            let attachment = XCTAttachment(data: try bytes(path), uniformTypeIdentifier: "public.json")
            attachment.name = "published-v40-" + name + "-actual-installed-manifest"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
    }

    @MainActor
    private func control(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor
    @discardableResult
    private func required(_ id: String, timeout: TimeInterval = 30) throws -> XCUIElement {
        let value = control(id)
        try requireSearchDataFixture(value.waitForExistence(timeout: timeout), "Original UI control is absent: " + id)
        return value
    }

    @MainActor
    private func eventually(_ reason: String, timeout: TimeInterval = 90,
                            _ condition: @escaping @MainActor () -> Bool) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { condition() }
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: timeout), .completed, reason)
    }

    @MainActor
    private func capture(_ name: String) {
        let screenshot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screenshot.name = name
        screenshot.lifetime = .keepAlways
        add(screenshot)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + "-hierarchy"
        tree.lifetime = .keepAlways
        add(tree)
    }

    @MainActor
    private func launchProduction(unitMode: String? = "line") throws {
        for key in ["OTZARIA_SHARED_ROOT_OVERRIDE", "OTZARIA_PRODUCTION_DB_PATH"] {
            try requireSearchDataFixture(ProcessInfo.processInfo.environment[key] == nil,
                "Real managed installation acceptance forbids external storage override " + key)
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        let unitArguments = unitMode.map { ["-otzaria_reader_unit_mode", $0] } ?? []
        launchWithTier(.production, backend: "otzaria", extraArgs: [
            "-GlobalSearchNativeTraceEnabled", "YES", "-GlobalSearchNativeTraceNamespace", traceNamespace,
            "-lastSelectedTab", "0", "-ChavrusaTextFaithfulReaderUIEnabled", "YES"
        ] + unitArguments)
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        XCTAssertFalse(app.launchArguments.contains("-studyWorkspaceTestingNamespace"))
        XCTAssertEqual(app.launchEnvironment["OTZARIA_DATA_PROFILE"], "production")
        let tab = findTabButton(hebrew: "חיפוש", english: "Search")
        try requireSearchDataFixture(tab.waitForExistence(timeout: 120), "Normal production bootstrap must expose Search")
        tab.tap()
        try required("global-search-screen", timeout: 60)
        try required("global-search-query")
    }

    @MainActor
    private func openData() throws {
        try required("global-search-more").tap()
        try required("global-search-data").tap()
        try required("search-data-otzaria-status")
        try required("search-data-zayit-status")
    }

    @MainActor
    private func reachDataAction(_ id: String) throws -> XCUIElement {
        for _ in 0..<8 {
            let value = control(id)
            if value.exists && value.isHittable { return value }
            try required("search-data-screen").swipeUp()
        }
        throw SearchDataNativeFixtureError.rejected("Original action is not reachable: " + id)
    }

    @MainActor
    private func assertReady() {
        eventually("The original UI must recognize both actual installed v40 packages", timeout: 180) {
            self.app.staticTexts["search-data-otzaria-status"].label == "האינדקס מוכן (7925185 מסמכים)"
                && self.app.staticTexts["search-data-zayit-status"].label.hasPrefix("מוכן · ")
        }
    }

    @MainActor
    func testPublishedV40PackagesInstallThroughOriginalSearchDataAndColdReopen() throws {
        try launchProduction()
        let value = try installation()
        try verifyUnchanged(value)
        XCTAssertFalse(FileManager.default.fileExists(atPath: value.otzariaManifest.path),
                       "An existing index cannot be credited as a new UI installation")
        XCTAssertFalse(FileManager.default.fileExists(atPath: value.zayitManifest.path),
                       "An existing Zayit installation cannot be credited as a new UI installation")
        try openData()
        XCTAssertNotEqual(try required("search-data-otzaria-status").label, "האינדקס מוכן (7925185 מסמכים)")
        capture("published-v40-before-original-install")
        try reachDataAction("search-data-install-missing").tap()
        eventually("The original sequential installer must download, validate and activate both published packages",
                   timeout: 5400) {
            let message = self.app.staticTexts["search-data-install-message"]
            return message.exists && message.label == "כל הרכיבים שנבחרו מוכנים."
        }
        try verifyPackages(value)
        try verifyUnchanged(value)
        try required("search-data-screen").swipeDown()
        assertReady()
        capture("published-v40-original-install-ready")
        app.terminate()
        XCTAssertEqual(app.state, .notRunning)
        try launchProduction()
        let reopened = try installation()
        XCTAssertEqual(reopened.root, value.root)
        XCTAssertEqual(reopened.container, value.container)
        try verifyUnchanged(value, hashDatabase: false)
        try verifyPackages(reopened)
        try openData()
        assertReady()
        capture("published-v40-cold-reopen-ready")
    }

    private func events(_ value: Installation) throws -> [[String: Any]] {
        let url = value.container.appendingPathComponent("Documents/OtzariaLogs/search-native-" + traceNamespace + ".jsonl")
        let data = try bytes(url, maximum: 8 * 1024 * 1024)
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        return try text.split(separator: "\n").map {
            try XCTUnwrap(JSONSerialization.jsonObject(with: Data($0.utf8)) as? [String: Any])
        }
    }

    private func canonical(_ object: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: object, options: [.sortedKeys])
    }

    /// Reads the exact installed production database with SQLite's read-only flag.
    /// Only the test owns this connection; it cannot write or supply app results.
    private func sqlLine(database: OpaquePointer, book: Int, line: Int) throws -> [String: Any] {
        var statement: OpaquePointer?
        let query = "SELECT l.id, l.bookId, l.lineIndex, b.title, COALESCE(l.heRef, '') FROM line l JOIN book b ON b.id=l.bookId WHERE l.bookId=? AND l.lineIndex=?"
        XCTAssertEqual(sqlite3_prepare_v2(database, query, -1, &statement, nil), SQLITE_OK)
        let statementValue = try XCTUnwrap(statement)
        defer { sqlite3_finalize(statementValue) }
        XCTAssertEqual(sqlite3_bind_int64(statementValue, 1, Int64(book)), SQLITE_OK)
        XCTAssertEqual(sqlite3_bind_int64(statementValue, 2, Int64(line)), SQLITE_OK)
        XCTAssertEqual(sqlite3_step(statementValue), SQLITE_ROW, "Every result must address an actual SQL line")
        let title = try XCTUnwrap(sqlite3_column_text(statementValue, 3))
        let reference = try XCTUnwrap(sqlite3_column_text(statementValue, 4))
        let row: [String: Any] = [
            "lineID": sqlite3_column_int64(statementValue, 0),
            "bookID": sqlite3_column_int64(statementValue, 1),
            "lineIndex": sqlite3_column_int64(statementValue, 2),
            "bookTitle": String(cString: title), "reference": String(cString: reference)
        ]
        XCTAssertEqual(sqlite3_step(statementValue), SQLITE_DONE, "SQL position must be unambiguous")
        return row
    }

    @MainActor
    private func chooseEngine(_ engine: String) throws {
        try required("global-search-mode").tap()
        try required("global-search-mode-" + (engine == "zayit" ? "zayit" : "advanced")).tap()
        if engine == "zayit" {
            try required("global-search-options").tap()
            let picker = try required("global-search-zayit-match")
            for _ in 0..<6 {
                if picker.isHittable { break }
                try required("global-search-options-content").swipeUp()
            }
            picker.tap()
            let flexible = app.buttons["גמיש — מרחק 5 מילים"]
            XCTAssertTrue(flexible.waitForExistence(timeout: 20))
            flexible.tap()
            try required("global-search-options-done").tap()
        }
    }

    @MainActor
    private func loadedCount(filtered: Bool) throws -> Int {
        let label = try required("global-search-count").label
        let numbers = label.split { !$0.isNumber }.compactMap { Int($0) }
        if filtered {
            XCTAssertGreaterThanOrEqual(numbers.count, 2)
            XCTAssertEqual(numbers.first, 0)
            return try XCTUnwrap(numbers.dropFirst().first)
        }
        return try XCTUnwrap(numbers.first)
    }

    @MainActor
    private func assertPublishedPages(engine: String, pages: Int, pageSize: Int) throws {
        try launchProduction()
        let value = try installation()
        try verifyUnchanged(value)
        try verifyPackages(value)
        try chooseEngine(engine)
        let field = try required("global-search-query")
        field.tap()
        if let previous = field.value as? String, !previous.isEmpty && previous != field.placeholderValue {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: previous.count))
        }
        field.typeText("בראשית")
        eventually("Original native field must contain the whole submitted query") { field.value as? String == "בראשית" }
        field.typeText("\n")
        let first = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "search-result-preview-toggle-")).firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 180))
        XCTAssertEqual(try loadedCount(filtered: false), pageSize,
                       "The first visible count must represent the actual first page")
        capture("published-v40-" + engine + "-page-" + String(pageSize))
        let filter = try required("global-search-result-filter")
        let token = "no-production-book-" + UUID().uuidString
        filter.tap()
        filter.typeText(token + "\n")
        try required("global-search-filter-empty")
        XCTAssertEqual(try loadedCount(filtered: true), pageSize)
        for page in 2...pages {
            let more = app.buttons.matching(NSPredicate(format: "label == %@", "Load more results")).firstMatch
            XCTAssertTrue(more.waitForExistence(timeout: 30))
            XCTAssertTrue(more.isHittable)
            more.tap()
            eventually("Original native loaded count must advance to \(page * pageSize)", timeout: 180) {
                (try? self.loadedCount(filtered: true)) == page * pageSize
                    && !self.control("global-search-page-error").exists
                    && !self.control("global-search-cancel").exists
            }
            capture("published-v40-" + engine + "-page-" + String(page * pageSize))
        }
        eventually("Published original model must settle at the visible native count") {
            guard let event = try? self.events(value).last(where: {
                $0["event"] as? String == "published" && $0["engine"] as? String == engine
            }), let items = event["items"] as? [Any] else { return false }
            return items.count == pages * pageSize
        }
        let observed = try events(value).filter { $0["engine"] as? String == engine }
        XCTAssertEqual(Set(observed.compactMap { $0["sessionID"] as? String }).count, 1)
        XCTAssertEqual(Set(observed.compactMap { ($0["processID"] as? NSNumber)?.intValue }).count, 1)
        let provider = observed.filter { $0["event"] as? String == "provider" }
        XCTAssertEqual(provider.count, pages)
        var database: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(value.database.path, &database, SQLITE_OPEN_READONLY | SQLITE_OPEN_NOMUTEX, nil), SQLITE_OK)
        let db = try XCTUnwrap(database)
        defer { sqlite3_close(db) }
        var order: [String] = []
        var source: [String: [String: Any]] = [:]
        var sql: [String: [String: Any]] = [:]
        var retainedItems: [String: [String: Any]] = [:]
        for (index, event) in provider.enumerated() {
            XCTAssertEqual(event["namespace"] as? String, traceNamespace)
            XCTAssertEqual(event["profileID"] as? String, "production")
            XCTAssertEqual((event["submissionRevision"] as? NSNumber)?.intValue, 1)
            let request = try XCTUnwrap(event["request"] as? [String: Any])
            XCTAssertEqual(request["querySHA256"] as? String, searchDataDigest(Data("בראשית".utf8)))
            XCTAssertNil(request["query"])
            XCTAssertEqual((request["offset"] as? NSNumber)?.intValue, index * pageSize)
            XCTAssertEqual((request["limit"] as? NSNumber)?.intValue, pageSize)
            let page = try XCTUnwrap(event["page"] as? [String: Any])
            let rows = try XCTUnwrap(page[engine == "zayit" ? "hits" : "results"] as? [[String: Any]])
            XCTAssertEqual(rows.count, pageSize)
            for row in rows {
                let book: Int
                let line: Int
                let id: String
                if engine == "zayit" {
                    book = try XCTUnwrap((row["book_id"] as? NSNumber)?.intValue)
                    line = try XCTUnwrap((row["line_index"] as? NSNumber)?.intValue)
                    id = "zayit:production:\(try XCTUnwrap((row["line_id"] as? NSNumber)?.intValue))"
                } else {
                    let path = try XCTUnwrap(row["filePath"] as? String)
                    XCTAssertTrue(path.hasPrefix("otzaria-book:"))
                    book = try XCTUnwrap(Int(path.dropFirst("otzaria-book:".count)))
                    line = try XCTUnwrap((row["segment"] as? NSNumber)?.intValue)
                    id = "otzaria:\(path):\(try XCTUnwrap((row["id"] as? NSNumber)?.uint64Value)):\(line)"
                }
                let original = try sqlLine(database: db, book: book, line: line)
                XCTAssertEqual(row[engine == "zayit" ? "book_title" : "title"] as? String, original["bookTitle"] as? String)
                if engine == "zayit" {
                    XCTAssertEqual((row["line_id"] as? NSNumber)?.int64Value, (original["lineID"] as? NSNumber)?.int64Value)
                }
                XCTAssertEqual(row["reference"] as? String ?? "", original["reference"] as? String ?? "")
                XCTAssertNil(source[id], "The first real pages must retain unique original identities")
                order.append(id)
                source[id] = row
                sql[id] = original
            }
            XCTAssertEqual((event["nextOffset"] as? NSNumber)?.intValue, (index + 1) * pageSize)
            if engine == "zayit" {
                let accumulated = try XCTUnwrap(event["accumulatedSource"] as? [[String: Any]])
                XCTAssertEqual(accumulated.count, order.count)
                for (id, row) in zip(order, accumulated) {
                    XCTAssertEqual(try canonical(try XCTUnwrap(source[id])), try canonical(row))
                }
            } else {
                let records = try XCTUnwrap(event["retainedRecords"] as? [[String: Any]])
                XCTAssertEqual(records.count, order.count)
                for (id, record) in zip(order, records) {
                    XCTAssertEqual(try canonical(try XCTUnwrap(source[id])), try canonical(try XCTUnwrap(record["metadata"])))
                    let item = try XCTUnwrap(record["item"] as? [String: Any])
                    if let prior = retainedItems[id] { XCTAssertEqual(try canonical(item), try canonical(prior)) }
                    retainedItems[id] = item
                }
            }
        }
        let publication = try XCTUnwrap(observed.last { $0["event"] as? String == "published" })
        let items = try XCTUnwrap(publication["items"] as? [[String: Any]])
        XCTAssertEqual(items.compactMap { $0["id"] as? String }, order)
        XCTAssertEqual(Set(order).count, pages * pageSize)
        for item in items {
            let id = try XCTUnwrap(item["id"] as? String)
            let original = try XCTUnwrap(sql[id])
            let raw = try XCTUnwrap(source[id])
            let book = try XCTUnwrap((original["bookID"] as? NSNumber)?.intValue)
            let line = try XCTUnwrap((original["lineIndex"] as? NSNumber)?.intValue)
            XCTAssertEqual((item["bookID"] as? NSNumber)?.intValue, book)
            XCTAssertEqual((item["lineIndex"] as? NSNumber)?.intValue, line)
            XCTAssertEqual(item["bookTitle"] as? String, original["bookTitle"] as? String)
            XCTAssertEqual(item["reference"] as? String, raw["reference"] as? String ?? "")
            XCTAssertEqual(item["locator"] as? String, "otzaria|book:\(book)|line:\(line)")
            if engine == "zayit" {
                XCTAssertEqual(item["highlightTerms"] as? [String], raw["matched_terms"] as? [String])
            } else {
                XCTAssertEqual(try canonical(item), try canonical(try XCTUnwrap(retainedItems[id])))
            }
        }
        let evidence = XCTAttachment(data: try canonical(["events": observed, "independentSQL": sql]),
                                     uniformTypeIdentifier: "public.json")
        evidence.name = "published-v40-" + engine + "-original-pages-and-independent-sql"
        evidence.lifetime = .keepAlways
        add(evidence)
        XCTAssertEqual(field.value as? String, "בראשית")
        XCTAssertFalse(control("global-search-dirty").exists)
        XCTAssertFalse(control("global-search-page-error").exists)
        try required("global-search-result-filter").buttons.firstMatch.tap() // the field\'s own clear button
        XCTAssertEqual(try loadedCount(filtered: false), pages * pageSize)
        try verifyUnchanged(value, hashDatabase: false)
    }

    @MainActor
    func testPublishedV40ZayitPages50_100_150RetainSQLIdentity() throws {
        try assertPublishedPages(engine: "zayit", pages: 3, pageSize: 50)
    }

    @MainActor
    func testPublishedV40OtzariaPagesRetainCumulativeSQLMetadata() throws {
        try assertPublishedPages(engine: "otzaria", pages: 2, pageSize: 100)
    }
}


// Full text assertions use source-qualified hashes for each complete native Text.
// A provider receipt alone never counts as a visible full-context acceptance.
struct SearchContextExpectedSegment: Decodable {
    let locator: String
    let sourceSHA256: String
    let translationSHA256: String?
    let sourceUTF8Bytes: Int
    let translationUTF8Bytes: Int?
}

private struct SefariaContextSourceReceipt: Decodable {
    struct Section: Decodable {
        let versionTitle: String
        let language: String
        let reference: String
        let stableID: String
        let segments: [SearchContextExpectedSegment]
    }
    struct Page: Decodable {
        struct Row: Decodable {
            let offset: Int
            let ref: String
            let versionTitle: String
            let language: String
        }
        let offset: Int
        let rows: [Row]
    }
    let schema: Int
    let status: String
    let uiExecuted: Bool
    let query: String
    let filters: [String]
    let limit: Int
    let sortOrder: String
    let targetRef: String
    let pages: [Page]
    let sections: [Section]
}

func originalSearchOracleBytes(pathKey: String, digestKey: String) throws -> Data {
    let environment = ProcessInfo.processInfo.environment
    let supplied = try XCTUnwrap(environment[pathKey], "Runner must supply the qualified source oracle " + pathKey)
    let digest = try XCTUnwrap(environment[digestKey], "Runner must seal the exact oracle bytes")
    let url = URL(fileURLWithPath: supplied).standardizedFileURL
    let info = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
    try requireSearchDataFixture(info.isRegularFile == true && info.isSymbolicLink == false
        && url.path == url.resolvingSymlinksInPath().path
        && (info.fileSize ?? 2_000_001) <= 2_000_000 && digest.count == 64,
        "Only a bounded, regular, byte-sealed source oracle is eligible")
    let bytes = try Data(contentsOf: url)
    let actual = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    try requireSearchDataFixture(actual == digest, "Reject changed or different-source acceptance inputs")
    return bytes
}

@MainActor
struct OriginalSearchContextUI {
    let app: XCUIApplication
    let test: XCTestCase

    func control(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @discardableResult
    func require(_ id: String, timeout: TimeInterval = 30) throws -> XCUIElement {
        let value = control(id)
        try requireSearchDataFixture(value.waitForExistence(timeout: timeout), "Original control absent: " + id)
        return value
    }

    func wait(_ reason: String, timeout: TimeInterval = 60,
              _ condition: @escaping @MainActor () -> Bool) throws {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { condition() }
        }, object: nil)
        try requireSearchDataFixture(XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed, reason)
    }

    func capture(_ name: String) {
        let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screen.name = name; screen.lifetime = .keepAlways; test.add(screen)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + "-hierarchy"; tree.lifetime = .keepAlways; test.add(tree)
    }

    func dragVisible(_ element: XCUIElement, up: Bool) throws {
        let rect = element.frame.intersection(app.frame)
        try requireSearchDataFixture(rect.width > 40 && rect.height > 100, "The original scroll owner must have a visible viewport")
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let x = rect.midX - app.frame.minX
        let high = rect.minY + rect.height * 0.22 - app.frame.minY
        let low = rect.minY + rect.height * 0.78 - app.frame.minY
        let start = origin.withOffset(CGVector(dx: x, dy: up ? low : high))
        let end = origin.withOffset(CGVector(dx: x, dy: up ? high : low))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    func reach(_ id: String, maximumSwipes: Int = 50) throws -> XCUIElement {
        for _ in 0...maximumSwipes {
            let value = control(id)
            if value.exists && value.isHittable && value.frame.intersects(app.frame) { return value }
            try dragVisible(require("global-search-results"), up: true)
        }
        throw SearchDataNativeFixtureError.rejected("Original result not reachable: " + id)
    }

    func loadedCount(filtered: Bool = false) throws -> Int {
        let label = try require("global-search-count").label
        let values = label.split(whereSeparator: { !$0.isNumber }).compactMap { Int($0) }
        try requireSearchDataFixture(!values.isEmpty && (!filtered || values.count >= 2), "Read the original loaded counter: " + label)
        return filtered ? values[1] : values[0]
    }

    func suppressAutomaticPaging() throws {
        let filter = try require("global-search-result-filter")
        filter.tap(); filter.typeText("source-acceptance-no-book-" + UUID().uuidString + "\n")
        try require("global-search-filter-empty")
    }

    func closeResultFilter() throws { try require("global-search-result-filter").buttons.firstMatch.tap() // the field\'s own clear button }

    func expand(_ id: String) throws {
        let toggle = try reach("search-result-preview-toggle-" + id)
        if !Self.isExpanded(toggle) { toggle.tap() }
        try require("search-result-expanded-preview-" + id)
    }

    /// The arrow states its value in the app's language.
    static func isExpanded(_ toggle: XCUIElement) -> Bool {
        ["Expanded", "מורחב"].contains(toggle.value as? String ?? "")
    }

    /// Editions are chosen in the open part of a result.
    func expandRow(ofGroup locator: String) throws {
        let menu = control("search-result-versions-" + locator)
        if menu.exists { return }
        let toggle = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@",
                                                      "search-result-preview-toggle-" + locator + "|")).firstMatch
        for _ in 0..<40 where !(toggle.exists && toggle.isHittable) { try require("global-search-results").swipeUp() }
        try requireSearchDataFixture(toggle.exists && toggle.isHittable, "The result row must be reachable")
        if !Self.isExpanded(toggle) { toggle.tap() }
        try requireSearchDataFixture(menu.waitForExistence(timeout: 45), "An open result must offer its editions")
    }

    func originalPreviewScroll(_ id: String) throws -> XCUIElement {
        let scroll = app.scrollViews.matching(identifier: "search-result-expanded-preview-" + id).firstMatch
        try requireSearchDataFixture(scroll.waitForExistence(timeout: 45),
            "Full context must be the original native scroll view, not a synthetic witness")
        return scroll
    }

    func openCurrentPreview(_ id: String) throws {
        let scroll = try originalPreviewScroll(id)
        for _ in 0..<100 {
            let button = control("search-result-open-" + id)
            if button.exists && button.isHittable { button.tap(); return }
            try dragVisible(scroll, up: true)
        }
        throw SearchDataNativeFixtureError.rejected("Original Open action was not reachable")
    }

    func returnToOriginalSearch() throws {
        // The original TabView has no invented route ID. Scope to its native
        // tab bar, not Reader's separate in-book magnifying-glass button.
        let labels = NSPredicate(format: "label == %@ OR label == %@", "Search", "חיפוש")
        let back = app.navigationBars.buttons.matching(labels)
        if back.count == 1, back.firstMatch.isHittable {
            back.firstMatch.tap()
            if control("global-search-screen").waitForExistence(timeout: 5) { return }
        }
        var tabs = app.tabBars.buttons.matching(labels).allElementsBoundByIndex.filter(\.isHittable)
        if tabs.isEmpty {
            let reader = app.textViews["reader-text"].firstMatch
            try requireSearchDataFixture(reader.waitForExistence(timeout: 15), "Reveal the original Reader chrome")
            reader.tap()
            try wait("Original root Search tab must become visible") {
                self.app.tabBars.buttons.matching(labels).allElementsBoundByIndex.filter(\.isHittable).count == 1
            }
            tabs = app.tabBars.buttons.matching(labels).allElementsBoundByIndex.filter(\.isHittable)
        }
        try requireSearchDataFixture(tabs.count == 1 && tabs[0].frame.intersects(app.frame),
            "Require one visible original root Search tab")
        tabs[0].tap()
        try require("global-search-screen")
    }

    func setReaderTextMode(_ mode: String, fromPreview id: String) throws {
        try openCurrentPreview(id)
        try require("reader-more-menu", timeout: 60).tap()
        try require("reader-text-options").tap()
        for _ in 0..<8 {
            if control("reader-text-mode").exists && control("reader-text-mode").isHittable { break }
            let popover = app.popovers.firstMatch
            try requireSearchDataFixture(popover.waitForExistence(timeout: 10), "Original View Options popover must be present")
            try dragVisible(popover, up: true)
        }
        try require("reader-text-mode").tap()
        try require("reader-text-mode-" + mode).tap()
        try require("reader-options-close").tap()
        try returnToOriginalSearch()
        try require("search-result-expanded-preview-" + id)
    }

    func setReaderUnit(_ mode: String, fromPreview id: String) throws {
        try openCurrentPreview(id)
        try require("reader-more-menu", timeout: 60).tap()
        try require("reader-display-unit-menu").tap()
        try require("reader-display-unit-" + mode).tap()
        try returnToOriginalSearch()
        try require("search-result-expanded-preview-" + id)
    }

    func assertOriginalSearchResize(rtl: Bool, query: String, firstStableID: String) throws {
        let count = try loadedCount()
        let bookLabel = try require("global-search-books").label
        let modeLabel = try require("global-search-mode").label
        for orientation in [UIDeviceOrientation.portrait, .landscapeLeft] {
            XCUIDevice.shared.orientation = orientation
            try wait("The original app must actually change viewport orientation") {
                let frame = self.app.frame
                return orientation == .portrait ? frame.height > frame.width : frame.width > frame.height
            }
            try wait("All persistent header controls must remain usable after actual resize") {
                ["global-search-query", "global-search-options", "global-search-books", "global-search-mode"]
                    .allSatisfy { self.control($0).isHittable && self.control($0).frame.intersects(self.app.frame) }
            }
            let field = try require("global-search-query")
            let options = try require("global-search-options")
            let books = try require("global-search-books")
            let mode = try require("global-search-mode")
            XCTAssertEqual(field.value as? String, query)
            XCTAssertEqual(books.label, bookLabel)
            XCTAssertEqual(mode.label, modeLabel)
            XCTAssertEqual(try loadedCount(), count)
            XCTAssertFalse(field.frame.intersects(options.frame))
            XCTAssertGreaterThanOrEqual(books.frame.minY, field.frame.maxY - 1)
            if rtl {
                XCTAssertLessThanOrEqual(options.frame.maxX, field.frame.minX + 1)
                XCTAssertGreaterThan(books.frame.midX, mode.frame.midX)
            } else {
                XCTAssertGreaterThanOrEqual(options.frame.minX, field.frame.maxX - 1)
                XCTAssertLessThan(books.frame.midX, mode.frame.midX)
            }
            try require("search-result-preview-toggle-" + firstStableID)
            XCTAssertFalse(control("global-search-dirty").exists)
            XCTAssertFalse(control("global-search-error").exists)
            capture("original-search-resize-" + (rtl ? "he-" : "en-") + String(orientation.rawValue))
        }
    }

    func assertCompleteContext(id: String, segments: [SearchContextExpectedSegment], mode: String) throws {
        try requireSearchDataFixture(!segments.isEmpty && Set(segments.map(\.locator)).count == segments.count,
            "Independent source must identify every segment uniquely")
        let scroll = try originalPreviewScroll(id)
        let sourcePrefix = "search-preview-source-" + id + "-"
        let translationPrefix = "search-preview-translation-" + id + "-"
        var expected: [String: (String, Int)] = [:]
        for segment in segments {
            if mode == "source" || mode == "both" {
                expected[sourcePrefix + segment.locator] = (segment.sourceSHA256, segment.sourceUTF8Bytes)
            }
            if mode == "translation" || mode == "both" {
                let hash = try XCTUnwrap(segment.translationSHA256, "Bilingual acceptance requires a real translation slot")
                let count = try XCTUnwrap(segment.translationUTF8Bytes)
                expected[translationPrefix + segment.locator] = (hash, count)
            }
        }
        try wait("The original full body must finish loading", timeout: 90) {
            !self.control("search-preview-loading-" + id).exists
                && self.app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                    sourcePrefix, translationPrefix)).count > 0
        }
        let firstID = (mode == "translation" ? translationPrefix : sourcePrefix) + segments[0].locator
        for _ in 0..<(segments.count * 4 + 20) {
            let first = app.staticTexts[firstID].firstMatch
            if first.exists && first.frame.intersects(app.frame) && !first.frame.isEmpty { break }
            try dragVisible(scroll, up: false)
        }
        var seen: [String: String] = [:]
        for step in 0..<(segments.count * 5 + 20) {
            let elements = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH %@ OR identifier BEGINSWITH %@",
                                                               sourcePrefix, translationPrefix)).allElementsBoundByIndex
            try requireSearchDataFixture(Set(elements.map(\.identifier)).count == elements.count,
                "An original segment may not be duplicated in the expanded card")
            for element in elements {
                let wanted = try XCTUnwrap(expected[element.identifier],
                    "The selected language mode must not show an extra source/translation segment")
                let text = element.label
                let hash = SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
                XCTAssertEqual(hash, wanted.0, "Complete native Text must match independent source: " + element.identifier)
                XCTAssertEqual(text.utf8.count, wanted.1)
                if element.frame.intersects(app.frame) && !element.frame.isEmpty { seen[element.identifier] = hash }
            }
            XCTAssertFalse(control("search-preview-error-" + id).exists)
            if step == 0 { capture("full-context-" + mode + "-first") }
            let open = control("search-result-open-" + id)
            if seen.count == expected.count && open.exists && open.isHittable { break }
            try dragVisible(scroll, up: true)
        }
        XCTAssertEqual(Set(seen.keys), Set(expected.keys), "Every complete original source segment must become visible")
        capture("full-context-" + mode + "-last")
        let receipt = XCTAttachment(data: try JSONSerialization.data(withJSONObject: [
            "stableID": id, "mode": mode, "visibleSegmentHashes": seen,
            "expectedSegmentCount": expected.count
        ], options: [.sortedKeys]), uniformTypeIdentifier: "public.json")
        receipt.name = "actual-native-complete-context-" + mode
        receipt.lifetime = .keepAlways; test.add(receipt)
    }
}

final class SefariaFullSearchContextAcceptanceTests: MaktabahUITestBase {
    @MainActor private var ui: OriginalSearchContextUI { .init(app: app, test: self) }

    private func oracle() throws -> SefariaContextSourceReceipt {
        let bytes = try originalSearchOracleBytes(pathKey: "SEFARIA_SEARCH_CONTEXT_ORACLE",
                                                   digestKey: "SEFARIA_SEARCH_CONTEXT_ORACLE_SHA256")
        let source = try JSONDecoder().decode(SefariaContextSourceReceipt.self, from: bytes)
        XCTAssertEqual(source.schema, 1)
        XCTAssertEqual(source.status, "ACTUAL_SOURCE_ORACLE_ONLY_NOT_UI")
        XCTAssertFalse(source.uiExecuted)
        XCTAssertEqual(source.query, "soul")
        XCTAssertEqual(source.filters, ["Tanakh/Writings/Psalms"])
        XCTAssertEqual(source.limit, 100)
        XCTAssertEqual(source.sortOrder, "canonical")
        XCTAssertEqual(source.targetRef, "Psalms 35:17")
        XCTAssertEqual(source.pages.map(\.offset), [0, 100])
        let target = source.pages.flatMap(\.rows).filter { $0.ref == source.targetRef }
        XCTAssertEqual(target.map(\.offset), [98, 99, 100])
        XCTAssertEqual(target.map(\.versionTitle), source.sections.map(\.versionTitle))
        XCTAssertEqual(Set(source.sections.map { $0.segments.compactMap(\.translationSHA256).joined() }).count, 3,
                       "Three real editions must have distinguishable complete bodies")
        for section in source.sections {
            XCTAssertEqual(section.language, "en")
            XCTAssertEqual(section.segments.count, 28)
            XCTAssertEqual(section.stableID, "sefaria|Psalms|ref:Psalms 35:17|\(section.versionTitle)|en")
        }
        let attachment = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.json")
        attachment.name = "independent-sefaria-pages-and-complete-context-oracle"
        attachment.lifetime = .keepAlways; add(attachment)
        return source
    }

    @MainActor
    private func launchPsalms(_ source: SefariaContextSourceReceipt, language: String) throws {
        for key in ["OTZARIA_SHARED_ROOT_OVERRIDE", "OTZARIA_PRODUCTION_DB_PATH"] {
            XCTAssertNil(ProcessInfo.processInfo.environment[key], "Do not substitute application data")
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        launchWithTier(.production, backend: "sefaria",
            extraArgs: ["-lastSelectedTab", "0", "-ChavrusaTextFaithfulReaderUIEnabled", "YES"],
            language: language, locale: language == "he" ? "he_IL" : "en_US")
        XCTAssertFalse(app.launchArguments.contains("-smokeBypassBootstrap"))
        XCTAssertFalse(app.launchArguments.contains("-studyWorkspaceTestingNamespace"))
        let tab = findTabButton(hebrew: "חיפוש", english: "Search")
        try requireSearchDataFixture(tab.waitForExistence(timeout: 120), "Original Sefaria bootstrap must expose Search")
        tab.tap()
        try ui.require("global-search-screen", timeout: 60)
        try ui.require("global-search-mode").tap()
        try ui.require("global-search-mode-exact").tap()
        try ui.require("global-search-books").tap()
        if ui.control("global-search-book-clear").exists { ui.control("global-search-book-clear").tap() }
        let books = try ui.require("global-search-book-query", timeout: 60)
        books.tap()
        if let clear = books.buttons.allElementsBoundByIndex.first(where: \.isHittable) { clear.tap() }
        books.typeText(language == "he" ? "תהילים\n" : "Psalms\n")
        let psalms = try ui.require("search-book-sefaria|Psalms|ref:Psalms", timeout: 60)
        XCTAssertTrue(psalms.isHittable); psalms.tap()
        if ui.control("global-search-book-done").exists { ui.control("global-search-book-done").tap() }
        let query = try ui.require("global-search-query")
        query.tap()
        if let clear = query.buttons.allElementsBoundByIndex.first(where: \.isHittable) { clear.tap() }
        query.typeText(source.query + "\n")
        try ui.require("global-search-count", timeout: 120)
        try ui.require("global-search-header-sort").tap()
        try ui.require("global-search-sort-canonical").tap()
        try ui.require("global-search-rerun").tap()
        try ui.wait("The original canonical first page must contain exactly 100 results", timeout: 120) {
            (try? self.ui.loadedCount()) == 100
        }
        try ui.suppressAutomaticPaging()
        XCTAssertEqual(try ui.loadedCount(filtered: true), 100)
        try ui.closeResultFilter()
        let first = try XCTUnwrap(source.pages.first?.rows.first)
        let firstID = "sefaria|Psalms|ref:\(first.ref)|\(first.versionTitle)|\(first.language)"
        try ui.assertOriginalSearchResize(rtl: language == "he", query: source.query, firstStableID: firstID)
    }

    @MainActor
    private func appendSecondPage(_ source: SefariaContextSourceReceipt) throws {
        let group = "search-result-versions-sefaria|Psalms|ref:Psalms 35:17"
        try ui.expandRow(ofGroup: "sefaria|Psalms|ref:Psalms 35:17")
        let menu = try ui.reach(group)
        XCTAssertEqual(menu.value as? String, "2", "Only the first two real editions belong to page one")
        menu.tap()
        for section in source.sections.prefix(2) { try ui.require("search-result-version-" + section.stableID) }
        XCTAssertFalse(ui.control("search-result-version-" + source.sections[2].stableID).exists)
        try ui.require("search-result-version-" + source.sections[0].stableID).tap()
        ui.capture("same-source-two-editions-page-one")
        try ui.suppressAutomaticPaging()
        let load = app.buttons.matching(NSPredicate(format: "label == %@", "Load more results")).firstMatch
        try requireSearchDataFixture(load.waitForExistence(timeout: 20) && load.isHittable, "Original explicit paging action must remain reachable")
        load.tap()
        try ui.wait("The original second page must append cumulatively to 200") {
            (try? self.ui.loadedCount(filtered: true)) == 200
        }
        try ui.closeResultFilter()
        try ui.expandRow(ofGroup: "sefaria|Psalms|ref:Psalms 35:17")
        let updated = try ui.reach(group)
        XCTAssertEqual(updated.value as? String, "3")
        XCTAssertEqual(app.buttons.matching(identifier: group).count, 1,
            "The later-page edition must merge into one canonical source card")
        ui.capture("same-source-three-editions-across-original-pages")
    }

    @MainActor
    func testThreeActualSefariaEditionsAcrossTwoPagesKeepDistinctCompleteBodies() throws {
        let source = try oracle()
        try launchPsalms(source, language: "en")
        try appendSecondPage(source)
        let first = source.sections[0]
        try ui.expand(first.stableID)
        try ui.setReaderTextMode("translation", fromPreview: first.stableID)
        var activeID = first.stableID
        for section in source.sections {
            // Return to the result header before changing the original version menu.
            let scroll = try ui.originalPreviewScroll(activeID)
            for _ in 0..<80 {
                if ui.control("search-result-versions-sefaria|Psalms|ref:Psalms 35:17").isHittable { break }
                try ui.dragVisible(scroll, up: false)
            }
            try ui.require("search-result-versions-sefaria|Psalms|ref:Psalms 35:17").tap()
            try ui.require("search-result-version-" + section.stableID).tap()
            activeID = section.stableID
            try ui.require("search-result-expanded-preview-" + section.stableID)
            XCTAssertTrue(OriginalSearchContextUI.isExpanded(ui.control("search-result-preview-toggle-" + section.stableID)))
            try ui.assertCompleteContext(id: section.stableID, segments: section.segments, mode: "translation")
        }
        XCTAssertEqual(try ui.loadedCount(), 200)
    }

    @MainActor
    func testHebrewUIEnglishResultHonorsOriginalSourceTranslationAndBothControls() throws {
        let source = try oracle()
        try launchPsalms(source, language: "he")
        try appendSecondPage(source)
        let section = source.sections[0]
        try ui.expand(section.stableID)
        for mode in ["source", "translation", "both"] {
            try ui.setReaderTextMode(mode, fromPreview: section.stableID)
            try ui.assertCompleteContext(id: section.stableID, segments: section.segments, mode: mode)
        }
        XCTAssertEqual(try ui.require("global-search-query").value as? String, source.query)
        XCTAssertFalse(ui.control("global-search-dirty").exists)
    }

    override func tearDownWithError() throws {
        if let app {
            let tree = XCTAttachment(string: app.debugDescription)
            tree.name = "full-context-final-native-hierarchy"; tree.lifetime = .keepAlways; add(tree)
            let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
            screen.name = "full-context-final-native-screen"; screen.lifetime = .keepAlways; add(screen)
        }
        try super.tearDownWithError()
    }
}


private struct ProductionSearchPreviewSourceReceipt: Decodable {
    struct Target: Decodable {
        struct Anchor: Decodable {
            let lineID: Int64
            let bookID: Int
            let lineIndex: Int
            let heRef: String?
            let text: String
            let textSHA256: String
            let segmentID: String
            let previewPlainText: String
            let previewPlainTextSHA256: String
            let previewUTF16Length: Int
        }
        let bookID: Int
        let bookTitle: String
        let focusLineIndex: Int
        let unitID: String
        let unitMode: String
        let unitStartLineIndex: Int
        let unitEndLineIndex: Int
        let unitRowCount: Int
        let sourceUTF8: String
        let sourceSHA256: String
        let allOriginalAnchorsChecked: Int
        let focusLocator: String
        let anchors: [Anchor]
    }
    let schema: Int
    let status: String
    let corpusProfile: String
    let databaseSHA256: String
    let sourceServiceSHA256: String
    let presentationSourceSHA256: String
    let catalogCompileInputsSHA256: String
    let uiExecuted: Int
    let searchProviderExecuted: Bool
    let targets: [Target]
}

extension PublishedProductionSearchDataTests {
    @MainActor
    private func submitNafshiOriginalFirstPage() throws -> (Installation, [[String: Any]]) {
        try launchProduction(unitMode: nil) // The real UI must be able to persist mode changes.
        let value = try installation()
        try verifyUnchanged(value)
        try verifyPackages(value)
        let ui = OriginalSearchContextUI(app: app, test: self)
        try chooseEngine("otzaria")
        let field = try required("global-search-query")
        field.tap()
        if let clear = field.buttons.allElementsBoundByIndex.first(where: \.isHittable) { clear.tap() }
        field.typeText("נפשי\n")
        try ui.wait("The requested real production query must publish its first 100 results", timeout: 180) {
            (try? self.loadedCount(filtered: false)) == 100
        }
        try ui.suppressAutomaticPaging()
        XCTAssertEqual(try loadedCount(filtered: true), 100)
        try ui.closeResultFilter()
        let observed = try events(value)
        let queryHash = searchDataDigest(Data("נפשי".utf8))
        let providers = observed.filter {
            $0["engine"] as? String == "otzaria" && $0["event"] as? String == "provider"
                && ($0["request"] as? [String: Any])?["querySHA256"] as? String == queryHash
        }
        XCTAssertEqual(providers.count, 1, "Only the original first page of the requested query is eligible")
        let provider = try XCTUnwrap(providers.first)
        XCTAssertEqual(provider["namespace"] as? String, traceNamespace)
        XCTAssertEqual(provider["profileID"] as? String, "production")
        let request = try XCTUnwrap(provider["request"] as? [String: Any])
        XCTAssertEqual(request["querySHA256"] as? String, queryHash)
        XCTAssertNil(request["query"], "Preserve passive trace query privacy")
        XCTAssertEqual((request["offset"] as? NSNumber)?.intValue, 0)
        XCTAssertEqual((request["limit"] as? NSNumber)?.intValue, 100)
        let page = try XCTUnwrap(provider["page"] as? [String: Any])
        let rows = try XCTUnwrap(page["results"] as? [[String: Any]])
        let publication = try XCTUnwrap(observed.last {
            $0["engine"] as? String == "otzaria" && $0["event"] as? String == "published"
                && ($0["items"] as? [[String: Any]])?.count == 100
        })
        let items = try XCTUnwrap(publication["items"] as? [[String: Any]])
        XCTAssertEqual(rows.count, 100)
        XCTAssertEqual(items.count, 100)
        var handle: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(value.database.path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil), SQLITE_OK)
        let database = try XCTUnwrap(handle)
        defer { sqlite3_close(database) }
        XCTAssertEqual(sqlite3_db_readonly(database, "main"), 1)
        var sql: [[String: Any]] = []
        for (row, item) in zip(rows, items) {
            let path = try XCTUnwrap(row["filePath"] as? String)
            try requireSearchDataFixture(path.hasPrefix("otzaria-book:"), "Actual source must retain its qualified book identity")
            let book = try XCTUnwrap(Int(path.dropFirst("otzaria-book:".count)))
            let line = try XCTUnwrap((row["segment"] as? NSNumber)?.intValue)
            let id = "otzaria:\(path):\(try XCTUnwrap((row["id"] as? NSNumber)?.uint64Value)):\(line)"
            let actual = try sqlLine(database: database, book: book, line: line)
            XCTAssertEqual(item["id"] as? String, id)
            XCTAssertEqual((item["bookID"] as? NSNumber)?.intValue, book)
            XCTAssertEqual((item["lineIndex"] as? NSNumber)?.intValue, line)
            XCTAssertEqual(item["locator"] as? String, "otzaria|book:\(book)|line:\(line)")
            XCTAssertEqual(item["bookTitle"] as? String, actual["bookTitle"] as? String)
            XCTAssertEqual(row["title"] as? String, actual["bookTitle"] as? String)
            XCTAssertEqual(item["reference"] as? String, row["reference"] as? String ?? "")
            XCTAssertEqual(row["reference"] as? String ?? "", actual["reference"] as? String ?? "")
            sql.append(actual)
        }
        XCTAssertEqual(Set(items.compactMap { $0["id"] as? String }).count, 100)
        XCTAssertEqual(field.value as? String, "נפשי")
        let receipt = XCTAttachment(data: try canonical([
            "scope": "actual original UI query and provider page plus immutable SQL, not full-context acceptance",
            "provider": provider, "publication": publication, "independentSQL": sql
        ]), uniformTypeIdentifier: "public.json")
        receipt.name = "published-v40-nafshi-source-selection-for-independent-context-oracle"
        receipt.lifetime = .keepAlways; add(receipt)
        let firstID = try XCTUnwrap(items.first?["id"] as? String)
        try ui.assertOriginalSearchResize(rtl: true, query: "נפשי", firstStableID: firstID)
        let afterResizeProviders = try events(value).filter {
            $0["engine"] as? String == "otzaria" && $0["event"] as? String == "provider"
                && ($0["request"] as? [String: Any])?["querySHA256"] as? String == queryHash
        }
        XCTAssertEqual(afterResizeProviders.count, providers.count, "Viewport changes must not submit another source request")
        ui.capture("published-v40-nafshi-original-first-page")
        return (value, items)
    }

    @MainActor
    func testPublishedV40NafshiFirstPageForIndependentFullContextOracle() throws {
        let (value, _) = try submitNafshiOriginalFirstPage()
        try verifyUnchanged(value, hashDatabase: false)
    }

    @MainActor
    func testPublishedV40NafshiFullParagraphAndChapterMatchEveryOriginalSourceSegment() throws {
        let oracleBytes = try originalSearchOracleBytes(pathKey: "PRODUCTION_SEARCH_PREVIEW_ORACLE",
                                                        digestKey: "PRODUCTION_SEARCH_PREVIEW_ORACLE_SHA256")
        let oracle = try JSONDecoder().decode(ProductionSearchPreviewSourceReceipt.self, from: oracleBytes)
        XCTAssertEqual(oracle.schema, 1)
        XCTAssertEqual(oracle.status, "ORIGINAL_SOURCE_PREVIEW_CATALOG_ONLY_NOT_SEARCH_OR_UI")
        XCTAssertEqual(oracle.corpusProfile, "full-v40")
        XCTAssertEqual(oracle.databaseSHA256, v40Digest)
        XCTAssertEqual(oracle.uiExecuted, 0)
        XCTAssertFalse(oracle.searchProviderExecuted)
        let environment = ProcessInfo.processInfo.environment
        for (actual, key) in [
            (oracle.sourceServiceSHA256, "PRODUCTION_SEARCH_PREVIEW_SERVICE_SHA256"),
            (oracle.presentationSourceSHA256, "PRODUCTION_SEARCH_PREVIEW_PRESENTATION_SHA256"),
            (oracle.catalogCompileInputsSHA256, "PRODUCTION_SEARCH_PREVIEW_COMPILE_SHA256")
        ] {
            let expected = try XCTUnwrap(environment[key], "Bind the oracle to the independently retained actual source/compile closure")
            XCTAssertEqual(expected.count, 64); XCTAssertEqual(actual, expected)
        }
        let paragraph = try XCTUnwrap(oracle.targets.first { $0.unitMode == "paragraph" })
        let chapter = try XCTUnwrap(oracle.targets.first { $0.unitMode == "chapter" })
        XCTAssertEqual(oracle.targets.filter { $0.unitMode == "paragraph" }.count, 1)
        XCTAssertEqual(oracle.targets.filter { $0.unitMode == "chapter" }.count, 1)
        XCTAssertEqual(paragraph.bookID, chapter.bookID)
        XCTAssertEqual(paragraph.focusLineIndex, chapter.focusLineIndex)
        XCTAssertGreaterThan(chapter.unitRowCount, paragraph.unitRowCount,
            "Select an actual hit whose genuine paragraph and chapter have different complete bounds")
        let (value, items) = try submitNafshiOriginalFirstPage()
        let hit = try XCTUnwrap(items.first {
            ($0["bookID"] as? NSNumber)?.intValue == paragraph.bookID
                && ($0["lineIndex"] as? NSNumber)?.intValue == paragraph.focusLineIndex
        }, "The original submitted page must actually contain the source-qualified target")
        let id = try XCTUnwrap(hit["id"] as? String)
        XCTAssertEqual(hit["locator"] as? String, paragraph.focusLocator)
        let ui = OriginalSearchContextUI(app: app, test: self)
        try ui.expand(id)
        var handle: OpaquePointer?
        XCTAssertEqual(sqlite3_open_v2(value.database.path, &handle, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil), SQLITE_OK)
        let database = try XCTUnwrap(handle)
        defer { sqlite3_close(database) }
        for target in [paragraph, chapter] {
            XCTAssertEqual(target.focusLocator, "otzaria|book:\(target.bookID)|line:\(target.focusLineIndex)")
            XCTAssertEqual(target.unitRowCount, target.anchors.count)
            XCTAssertEqual(target.allOriginalAnchorsChecked, target.anchors.count)
            XCTAssertEqual(target.sourceSHA256,
                SHA256.hash(data: Data(target.sourceUTF8.utf8)).map { String(format: "%02x", $0) }.joined())
            XCTAssertEqual(Set(target.anchors.map(\.lineID)).count, target.anchors.count)
            var expected: [SearchContextExpectedSegment] = []
            for anchor in target.anchors {
                let row = try sqlLine(database: database, book: anchor.bookID, line: anchor.lineIndex)
                XCTAssertEqual((row["lineID"] as? NSNumber)?.int64Value, anchor.lineID)
                XCTAssertEqual(anchor.bookID, target.bookID)
                XCTAssertEqual(row["bookTitle"] as? String, target.bookTitle)
                XCTAssertEqual(row["reference"] as? String ?? "", anchor.heRef ?? "")
                XCTAssertEqual(anchor.segmentID, "otzaria|book:\(anchor.bookID)|line:\(anchor.lineIndex)")
                XCTAssertEqual(anchor.textSHA256,
                    SHA256.hash(data: Data(anchor.text.utf8)).map { String(format: "%02x", $0) }.joined())
                XCTAssertEqual(anchor.previewPlainTextSHA256,
                    SHA256.hash(data: Data(anchor.previewPlainText.utf8)).map { String(format: "%02x", $0) }.joined())
                XCTAssertEqual(anchor.previewUTF16Length, (anchor.previewPlainText as NSString).length)
                if !anchor.previewPlainText.isEmpty {
                    expected.append(.init(locator: anchor.segmentID, sourceSHA256: anchor.previewPlainTextSHA256,
                        translationSHA256: nil, sourceUTF8Bytes: anchor.previewPlainText.utf8.count,
                        translationUTF8Bytes: nil))
                }
            }
            try ui.setReaderUnit(target.unitMode, fromPreview: id)
            try ui.assertCompleteContext(id: id, segments: expected, mode: "source")
        }
        let receipt = XCTAttachment(data: oracleBytes, uniformTypeIdentifier: "public.json")
        receipt.name = "independent-v40-complete-paragraph-and-chapter-source"
        receipt.lifetime = .keepAlways; add(receipt)
        XCTAssertEqual(try required("global-search-query").value as? String, "נפשי")
        try verifyUnchanged(value, hashDatabase: false)
    }
}


// MARK: - R08: retained v40 indexes after the original Settings update to v41

/// This is a cold, post-update gate. The controller must separately validate the
/// Settings case and the active app-process log interval. A missing success-only
/// JSONL trace is never an accepted negative observation.
private struct ProductionSearchPostUpdateReceipt: Decodable {
    struct FileWitness: Decodable {
        let path: String
        let bytes: Int64
        let sha256: String
    }
    struct RawManifest: Decodable {
        let sourcePath: String
        let rawBase64: String
        let bytes: Int64
        let sha256: String
    }
    struct Database: Decodable {
        let path: String
        let bytes: Int64
        let sha256: String
    }
    struct IndexFile: Codable, Equatable {
        let relativePath: String
        let bytes: Int64
        let inode: Int64
        let mtimeNs: Int64
        let ctimeNs: Int64
    }
    struct Index: Decodable {
        let engine: String
        let storageRoot: String
        let artifactID: String
        let manifest: RawManifest
        let files: [IndexFile]
    }
    struct Snapshot: Decodable {
        let database: Database
        let installationManifest: RawManifest
        let indexes: [Index]
    }
    struct SettingsExecution: Decodable {
        let caseID: String
        let caseStatus: String
        let executedTests: Int
        let skippedTests: Int
        let caseResult: FileWitness
        let zeroSkipResult: FileWitness
        let xcresultPath: String
        let installedAttachment: FileWitness
        let officialTargetAttachment: FileWitness
    }
    struct OfficialTarget: Decodable {
        let releaseID: Int64
        let releaseTag: String
        let repository: String
    }
    struct TraceBaseline: Decodable {
        let namespace: String
        let relativePath: String
        let bytes: Int64
        let sha256: String
        let inode: Int64
        let mtimeNs: Int64
        let ctimeNs: Int64
        let processID: Int
        let caseID: String
        let caseStatus: String
        let xcresultPath: String
        let caseResult: FileWitness
        let sourceAttachment: FileWitness
        let sourceDatabaseManifestSHA256: String
    }
    let schemaVersion: Int
    let status: String
    let simulatorUDID: String
    let bundleID: String
    let checkoutSHA: String
    let dataContainerBefore: String
    let dataContainerAfter: String
    let originalInstallationResult: FileWitness
    let settingsExecution: SettingsExecution
    let before: Snapshot
    let after: Snapshot
    let officialTarget: OfficialTarget
    let traceBaseline: TraceBaseline
}

final class PublishedProductionSearchAfterBooksUpdateTests: MaktabahUITestBase {
    private typealias Receipt = ProductionSearchPostUpdateReceipt
    private let v40Digest = "8389709c1702753af6f0719ef1c98c09854450e48ebb05fe1f95486b26348b01"
    private let bundleID = "com.davidpovarsky.chavrusatext"
    private let otzariaArtifact = "f8fea8efcac5fc06b272a061b44f0e0ee66d16ae12f1e864f9510e437e929139"
    private let zayitArtifact = "17cabb80e86ac8c2d1a3ce16a4e1457d4351709798f2b91a84120d4dd0c6c480"
    @MainActor private var ui: OriginalSearchContextUI { .init(app: app, test: self) }

    private struct FileIdentity: Codable, Equatable {
        let device: Int64
        let inode: Int64
        let bytes: Int64
        let mtimeNs: Int64
        let ctimeNs: Int64
    }

    private func identity(_ url: URL) throws -> FileIdentity {
        try requireSearchDataFixture(url.isFileURL && url.path.hasPrefix("/")
            && url.standardizedFileURL.path == url.resolvingSymlinksInPath().path,
            "Observe only canonical original files, without symbolic-link substitution")
        var value = Darwin.stat()
        let result = url.path.withCString { Darwin.lstat($0, &value) }
        try requireSearchDataFixture(result == 0 && value.st_mode & mode_t(S_IFMT) == mode_t(S_IFREG),
            "Require a present regular file, including the existing positive trace")
        try requireSearchDataFixture(value.st_ino <= UInt64(Int64.max), "Bound the original inode representation")
        return FileIdentity(device: Int64(value.st_dev), inode: Int64(value.st_ino), bytes: value.st_size,
            mtimeNs: Int64(value.st_mtimespec.tv_sec) * 1_000_000_000 + Int64(value.st_mtimespec.tv_nsec),
            ctimeNs: Int64(value.st_ctimespec.tv_sec) * 1_000_000_000 + Int64(value.st_ctimespec.tv_nsec))
    }

    private func bytes(_ url: URL, maximum: Int = 8 * 1024 * 1024) throws -> Data {
        let before = try identity(url)
        try requireSearchDataFixture(before.bytes >= 0 && before.bytes <= maximum, "Bound acceptance metadata reads")
        let data = try Data(contentsOf: url)
        try requireSearchDataFixture(Int64(data.count) == before.bytes && before == identity(url),
            "Reject metadata changed during the read")
        return data
    }

    private func verified(_ witness: Receipt.FileWitness) throws -> Data {
        let data = try bytes(URL(fileURLWithPath: witness.path))
        try requireSearchDataFixture(Int64(data.count) == witness.bytes && searchDataDigest(data) == witness.sha256,
            "Require exact retained controller/XCTest evidence: " + URL(fileURLWithPath: witness.path).lastPathComponent)
        return data
    }

    private func raw(_ manifest: Receipt.RawManifest) throws -> Data {
        let data = try XCTUnwrap(Data(base64Encoded: manifest.rawBase64), "Require original manifest bytes")
        try requireSearchDataFixture(data.count <= 1024 * 1024 && Int64(data.count) == manifest.bytes
            && searchDataDigest(data) == manifest.sha256, "Manifest object equality cannot replace exact source bytes")
        return data
    }

    private func object(_ data: Data) throws -> [String: Any] {
        try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    private func canonical(_ value: Any) throws -> Data {
        try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys])
    }

    private func inventory(_ root: URL) throws -> [Receipt.IndexFile] {
        try requireSearchDataFixture(root.standardizedFileURL.path == root.resolvingSymlinksInPath().path,
            "The retained package must stay in the original storage root")
        let enumerator = try XCTUnwrap(FileManager.default.enumerator(at: root,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey], options: []))
        var rows: [Receipt.IndexFile] = []
        var visited = 0
        for case let file as URL in enumerator {
            visited += 1
            try requireSearchDataFixture(visited <= 2048 && rows.count <= 1024, "Bound the original package inventory")
            let info = try file.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            try requireSearchDataFixture(info.isSymbolicLink == false, "A retained package cannot hide a substituted symbolic link")
            if info.isDirectory == true { continue }
            try requireSearchDataFixture(file.pathComponents.starts(with: root.pathComponents), "Keep every package member inside its root")
            let relative = file.pathComponents.dropFirst(root.pathComponents.count).joined(separator: "/")
            let value = try identity(file)
            rows.append(.init(relativePath: relative, bytes: value.bytes, inode: value.inode,
                              mtimeNs: value.mtimeNs, ctimeNs: value.ctimeNs))
        }
        try requireSearchDataFixture(!rows.isEmpty && rows.count <= 1024, "An empty or partial package is not retained production data")
        return rows.sorted { $0.relativePath < $1.relativePath }
    }

    private func receipt() throws -> (Receipt, String) {
        let data = try originalSearchOracleBytes(pathKey: "PRODUCTION_SEARCH_POST_UPDATE_RECEIPT",
                                                digestKey: "PRODUCTION_SEARCH_POST_UPDATE_RECEIPT_SHA256")
        let value = try JSONDecoder().decode(Receipt.self, from: data)
        try requireSearchDataFixture(value.schemaVersion == 1 && value.status == "ORIGINAL_SETTINGS_UPDATE_VERIFIED"
            && value.bundleID == bundleID && value.checkoutSHA.count == 40,
            "Only the original controller's completed Settings update is eligible")
        try requireSearchDataFixture(value.settingsExecution.caseID == "Maktabah-iOSUITests/ManagedLibraryUpdateAcceptanceTests/testOrdinarySettingsUpdatePreservesProductionLibraryAndUserState"
            && value.settingsExecution.caseStatus == "Passed"
            && value.settingsExecution.executedTests == 1 && value.settingsExecution.skippedTests == 0,
            "Settings must have one actual passing test and no skip")
        _ = try verified(value.originalInstallationResult)
        _ = try verified(value.settingsExecution.caseResult)
        _ = try verified(value.settingsExecution.zeroSkipResult)
        let installed = try object(verified(value.settingsExecution.installedAttachment))
        let target = try object(verified(value.settingsExecution.officialTargetAttachment))
        let before = try object(raw(value.before.installationManifest))
        let after = try object(raw(value.after.installationManifest))
        try requireSearchDataFixture((before["profileID"] as? String ?? "production") == "production"
            && (after["profileID"] as? String ?? "production") == "production", "Do not substitute miniTest10 or another profile")
        try requireSearchDataFixture(before["releaseTag"] as? String == "v40-20261123094345"
            && (before["releaseID"] as? NSNumber)?.int64Value == 455_390_662
            && value.before.database.sha256 == v40Digest && value.before.database.bytes == 4_355_063_808,
            "Both retained packages must come from the previously admitted full v40 installation")
        try requireSearchDataFixture(value.officialTarget.repository == "Otzaria/SeforimLibrary"
            && value.officialTarget.releaseID == 459_809_828
            && value.officialTarget.releaseTag == "v41-20261126162443"
            && after["releaseTag"] as? String == value.officialTarget.releaseTag
            && (after["releaseID"] as? NSNumber)?.int64Value == value.officialTarget.releaseID
            && value.after.database.sha256.count == 64 && value.after.database.sha256 != v40Digest
            && value.after.database.bytes > 0
            && (after["databaseFileSize"] as? NSNumber)?.int64Value == value.after.database.bytes,
            "This separate gate requires the real v41 installed by Settings; a relabelled v40 is ineligible")
        try requireSearchDataFixture(installed["old_database_sha256"] as? String == value.before.database.sha256
            && installed["new_database_sha256"] as? String == value.after.database.sha256,
            "Bind the database hashes to the actual Settings XCTest attachment")
        XCTAssertEqual(try canonical(try XCTUnwrap(installed["installed_manifest"])), try canonical(after))
        try requireSearchDataFixture((target["release_id"] as? NSNumber)?.int64Value == value.officialTarget.releaseID
            && target["tag"] as? String == value.officialTarget.releaseTag, "Bind the actual official target attachment")
        return (value, searchDataDigest(data))
    }

    private func installation(_ receipt: Receipt) throws -> (container: URL, root: URL) {
        let environment = ProcessInfo.processInfo.environment
        let supplied = try XCTUnwrap(environment["PRODUCTION_SEARCH_CONTAINER_PARENT"])
        let parent = URL(fileURLWithPath: supplied, isDirectory: true).standardizedFileURL
        let simulatorData = parent.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let udid = try XCTUnwrap(environment["SIMULATOR_UDID"])
        try requireSearchDataFixture(UUID(uuidString: udid) != nil && udid.lowercased() == receipt.simulatorUDID.lowercased()
            && Array(parent.pathComponents.suffix(3)) == ["Containers", "Data", "Application"]
            && simulatorData.lastPathComponent == "data"
            && simulatorData.deletingLastPathComponent().lastPathComponent.lowercased() == udid.lowercased(),
            "Only this controller-owned Simulator may supply the updated installation")
        func owners(_ parent: URL, identifier: String) throws -> [URL] {
            let children = try FileManager.default.contentsOfDirectory(at: parent,
                includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            try requireSearchDataFixture(children.count <= 256, "Bound original container discovery")
            return try children.filter { child in
                let info = try child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
                guard info.isDirectory == true && info.isSymbolicLink == false
                    && UUID(uuidString: child.lastPathComponent) != nil else { return false }
                let metadata = child.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
                guard let data = try? bytes(metadata, maximum: 65536),
                      let object = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any] else { return false }
                return object["MCMMetadataIdentifier"] as? String == identifier
            }
        }
        let apps = try owners(parent, identifier: bundleID)
        try requireSearchDataFixture(apps.count == 1, "Require the sole original app owner")
        let appContainer = try XCTUnwrap(apps.first).standardizedFileURL
        try requireSearchDataFixture(appContainer.path == receipt.dataContainerAfter, "The controller must bind any actual container relocation before this gate")
        let groupParent = simulatorData.appendingPathComponent("Containers/Shared/AppGroup")
        let groups = FileManager.default.fileExists(atPath: groupParent.path)
            ? try owners(groupParent, identifier: "group.com.davidpovarsky.itorah") : []
        try requireSearchDataFixture(groups.count <= 1, "Ambiguous App Group ownership cannot pass")
        let root = (groups.first ?? appContainer.appendingPathComponent("Library/Application Support/Maktabah-Debug")).standardizedFileURL
        try requireSearchDataFixture(root.pathComponents.starts(with: simulatorData.pathComponents)
            && root.path == root.resolvingSymlinksInPath().path, "Keep normal managed storage ownership")
        try requireSearchDataFixture(receipt.after.installationManifest.sourcePath == root.appendingPathComponent("Otzaria/seforim-installation.json").path
            && receipt.after.database.path == root.appendingPathComponent("Otzaria/seforim.db").path,
            "Bind the actual managed database and receipt paths")
        return (appContainer, root)
    }

    private func verifyRetained(_ receipt: Receipt, root: URL) throws {
        XCTAssertEqual(try bytes(URL(fileURLWithPath: receipt.after.installationManifest.sourcePath), maximum: 1024 * 1024),
                       try raw(receipt.after.installationManifest))
        XCTAssertEqual(try identity(URL(fileURLWithPath: receipt.after.database.path)).bytes, receipt.after.database.bytes)
        try requireSearchDataFixture(Set(receipt.before.indexes.map(\.engine)) == ["otzaria", "zayit"]
            && Set(receipt.after.indexes.map(\.engine)) == ["otzaria", "zayit"]
            && receipt.before.indexes.count == 2 && receipt.after.indexes.count == 2, "Require both actual retained packages")
        for index in receipt.after.indexes {
            let original = try XCTUnwrap(receipt.before.indexes.first { $0.engine == index.engine })
            let artifact = index.engine == "otzaria" ? otzariaArtifact : zayitArtifact
            let suffix = index.engine == "otzaria" ? "Otzaria/TantivySearchIndex/managed-library" : "Otzaria/Zayit"
            let expectedRoot = root.appendingPathComponent(suffix, isDirectory: true)
            let manifestName = index.engine == "otzaria" ? "otzaria_prebuilt_installation.json" : "zayit-installation.json"
            try requireSearchDataFixture(index.storageRoot == expectedRoot.path
                && index.manifest.sourcePath == expectedRoot.appendingPathComponent(manifestName).path
                && index.artifactID == artifact && original.artifactID == artifact,
                "A replacement v41 package cannot count as retained v40")
            let metadata = try raw(index.manifest)
            XCTAssertEqual(metadata, try raw(original.manifest), "Settings must preserve each exact original v40 manifest")
            XCTAssertEqual(try bytes(URL(fileURLWithPath: index.manifest.sourcePath), maximum: 1024 * 1024), metadata)
            let manifest = try object(metadata)
            XCTAssertEqual(manifest["artifactIdentity"] as? String, artifact)
            let source = try XCTUnwrap(manifest[index.engine == "otzaria" ? "sourceDatabase" : "requiredDatabase"] as? [String: Any])
            XCTAssertEqual(source["releaseTag"] as? String, "v40-20261123094345")
            XCTAssertEqual(source[index.engine == "otzaria" ? "databaseSHA256" : "canonicalSHA256"] as? String, v40Digest)
            let beforeFiles = original.files.sorted { $0.relativePath < $1.relativePath }
            let afterFiles = index.files.sorted { $0.relativePath < $1.relativePath }
            try requireSearchDataFixture(Set(afterFiles.map(\.relativePath)).count == afterFiles.count
                && !afterFiles.isEmpty && afterFiles.count <= 1024, "Reject duplicate or unbounded retained inventories")
            XCTAssertEqual(afterFiles, beforeFiles, "The Settings update cannot remove or replace old package members")
            XCTAssertEqual(try inventory(expectedRoot), afterFiles, "Require the full actual retained inventory, not only its manifest")
        }
    }

    private func trace(_ receipt: Receipt, container: URL) throws -> (identity: FileIdentity, data: Data) {
        let source = receipt.traceBaseline
        try requireSearchDataFixture(UUID(uuidString: source.namespace) != nil
            && source.relativePath == "Documents/OtzariaLogs/search-native-" + source.namespace + ".jsonl"
            && source.caseStatus == "Passed" && source.processID > 0
            && source.sourceDatabaseManifestSHA256 == receipt.before.installationManifest.sha256,
            "Reuse only the observation namespace of an actual passed v40 page case")
        let expectedEngine: String
        switch source.caseID {
        case "Maktabah-iOSUITests/PublishedProductionSearchDataTests/testPublishedV40OtzariaPagesRetainCumulativeSQLMetadata": expectedEngine = "otzaria"
        case "Maktabah-iOSUITests/PublishedProductionSearchDataTests/testPublishedV40ZayitPages50_100_150RetainSQLIdentity": expectedEngine = "zayit"
        default: throw SearchDataNativeFixtureError.rejected("The trace prefix must come from an exact original v40 page selector")
        }
        _ = try verified(source.caseResult)
        let priorEvidence = try object(verified(source.sourceAttachment))
        let url = container.appendingPathComponent(source.relativePath)
        let data = try bytes(url)
        let observed = try identity(url)
        try requireSearchDataFixture(observed.bytes == source.bytes && observed.inode == source.inode
            && observed.mtimeNs == source.mtimeNs && observed.ctimeNs == source.ctimeNs
            && searchDataDigest(data) == source.sha256, "Bind the existing positive trace's exact identity, bytes and end offset")
        let text = try XCTUnwrap(String(data: data, encoding: .utf8))
        try requireSearchDataFixture(text.hasSuffix("\n"), "Do not admit a truncated original trace")
        let events = try text.split(separator: "\n").map { try object(Data($0.utf8)) }
        try requireSearchDataFixture(!events.isEmpty && events.count <= 4096
            && events.contains { $0["event"] as? String == "provider" }
            && events.contains { $0["event"] as? String == "published" }, "A missing or unexercised trace is never negative proof")
        for event in events {
            try requireSearchDataFixture(event["namespace"] as? String == source.namespace
                && (event["schemaVersion"] as? NSNumber)?.intValue == 1
                && event["profileID"] as? String == "production"
                && event["engine"] as? String == expectedEngine
                && (event["processID"] as? NSNumber)?.intValue == source.processID,
                "Every existing prefix event must retain the actual qualified v40 source identity")
        }
        XCTAssertEqual(try canonical(events), try canonical(try XCTUnwrap(priorEvidence["events"])),
                       "Bind the prefix to the actual page case attachment, not just broad event names")
        return (observed, data)
    }

    @MainActor
    private func launch(_ receipt: Receipt) throws {
        for key in ["OTZARIA_SHARED_ROOT_OVERRIDE", "OTZARIA_PRODUCTION_DB_PATH"] {
            try requireSearchDataFixture(ProcessInfo.processInfo.environment[key] == nil, "No external storage override is eligible")
        }
        XCUIDevice.shared.orientation = .landscapeLeft
        launchWithTier(.production, backend: "otzaria", extraArgs: [
            "-GlobalSearchNativeTraceEnabled", "YES", "-GlobalSearchNativeTraceNamespace", receipt.traceBaseline.namespace,
            "-lastSelectedTab", "0", "-ChavrusaTextFaithfulReaderUIEnabled", "YES"
        ])
        try requireSearchDataFixture(!app.launchArguments.contains("-smokeBypassBootstrap")
            && !app.launchArguments.contains("-studyWorkspaceTestingNamespace")
            && app.launchEnvironment["OTZARIA_DATA_PROFILE"] == "production", "Keep the original production workspace and provider")
        try ui.wait("Normal production bootstrap must expose the original root tabs", timeout: 120) { self.app.tabBars.firstMatch.exists }
        try ui.returnToOriginalSearch()
        try ui.require("global-search-query")
    }

    @MainActor
    private func reachDataControl(_ id: String) throws -> XCUIElement {
        for _ in 0..<8 {
            let value = ui.control(id)
            if value.exists && value.isHittable { return value }
            try ui.require("search-data-screen").swipeUp()
        }
        throw SearchDataNativeFixtureError.rejected("The original Search Data control is not reachable: " + id)
    }

    @MainActor
    private func rejectQuery(engine: String, receipt: Receipt, container: URL) throws -> [String: Any] {
        try ui.require("global-search-mode").tap()
        try ui.require("global-search-mode-" + (engine == "zayit" ? "zayit" : "exact")).tap()
        if engine == "zayit" {
            try ui.require("global-search-options").tap()
            for _ in 0..<6 {
                if ui.control("global-search-zayit-match").isHittable { break }
                try ui.require("global-search-options-content").swipeUp()
            }
            try ui.require("global-search-zayit-match").tap()
            let choice = app.buttons["גמיש — מרחק 5 מילים"]
            try requireSearchDataFixture(choice.waitForExistence(timeout: 15) && choice.isHittable, "Choose an original valid Zayit query option")
            choice.tap()
            try ui.require("global-search-options-done").tap()
        }
        let field = try ui.require("global-search-query")
        field.tap()
        if let old = field.value as? String, old != field.placeholderValue && !old.isEmpty {
            field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: old.count))
        }
        let query = "בראשית"
        field.typeText(query)
        try ui.wait("Require the exact original entered query") { field.value as? String == query }
        let before = try trace(receipt, container: container)
        let started = Date().timeIntervalSince1970
        field.typeText("\n")
        let submitted = Date().timeIntervalSince1970
        let mismatch = receipt.after.database.bytes == 4_355_063_808
            ? "the index was built for a different DB release" : "database size/identity mismatch"
        let expected = engine == "otzaria" ? "חבילת חיפוש Otzaria אינה תואמת לספרייה זו."
            : "The Zayit index failed validation: The Zayit index is incompatible: " + mismatch
        let error = try ui.require("global-search-error", timeout: 180)
        let text = error.descendants(matching: .staticText).matching(NSPredicate(format: "label == %@", expected)).firstMatch
        try ui.wait("The original error must disclose this actual library/index mismatch", timeout: 30) {
            text.exists && text.isHittable && !self.ui.control("global-search-loading").exists
        }
        let rejected = Date().timeIntervalSince1970
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "search-result-preview-toggle-"))
        let stale = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { rows.count > 0 || self.ui.control("global-search-count").exists
                || self.ui.control("global-search-page-error").exists
                || self.ui.control("global-search-loading").exists || !text.exists }
        }, object: nil)
        stale.isInverted = true
        XCTAssertEqual(XCTWaiter.wait(for: [stale], timeout: 3), .completed,
                       "The settled rejection must not be replaced by an old page")
        XCTAssertEqual(field.value as? String, query)
        XCTAssertFalse(ui.control("global-search-dirty").exists)
        XCTAssertFalse(ui.control("global-search-loading").exists)
        XCTAssertTrue(ui.control("global-search-retry").isHittable)
        XCTAssertEqual(rows.count, 0)
        let after = try trace(receipt, container: container)
        XCTAssertEqual(after.identity, before.identity)
        XCTAssertEqual(after.data, before.data, "No provider/published page may append after the bound original offset")
        ui.capture("r08-after-books-update-" + engine + "-original-rejection")
        return ["engine": engine, "querySHA256": searchDataDigest(Data(query.utf8)),
                "expectedLogScope": engine == "otzaria" ? "exact" : "zayit",
                "expectedSubmissionRevision": engine == "otzaria" ? 1 : 2,
                "startedAtUnix": started, "submittedAtUnix": submitted, "rejectedAtUnix": rejected,
                "finishedAtUnix": Date().timeIntervalSince1970, "visibleError": expected,
                "traceOffsetBefore": before.identity.bytes, "traceOffsetAfter": after.identity.bytes,
                "traceSHA256Before": searchDataDigest(before.data), "traceSHA256After": searchDataDigest(after.data)]
    }

    @MainActor
    func testOriginalBooksUpdateRetainsV40PackagesButRejectsTheirReadinessAndQueries() throws {
        let (receipt, digest) = try receipt()
        let launchStarted = Date().timeIntervalSince1970
        try launch(receipt)
        let installed = try installation(receipt)
        try verifyRetained(receipt, root: installed.root)
        let baseline = try trace(receipt, container: installed.container)
        try ui.require("global-search-more").tap()
        try ui.require("global-search-data").tap()
        let otzaria = try ui.require("search-data-otzaria-status")
        let zayit = try ui.require("search-data-zayit-status")
        let originalMismatch = "זהות האינדקס אינה תואמת למסד, למנוע או למשאבים הפעילים."
        let zayitMismatch = receipt.after.database.bytes == 4_355_063_808
            ? "the index was built for a different DB release" : "database size/identity mismatch"
        try ui.wait("Both original package statuses must reject the retained v40 source", timeout: 180) {
            otzaria.label == "נדרש תיקון לאינדקס: " + originalMismatch
                && (zayit.label == "אין עדיין חבילה תואמת לגרסת מסד זו"
                    || zayit.label == "נדרש תיקון · The Zayit index is incompatible: " + zayitMismatch)
        }
        XCTAssertEqual(try ui.require("search-data-books-status").label, "מוכן")
        let statusLabels = ["otzaria": otzaria.label, "zayit": zayit.label]
        ui.capture("r08-after-books-update-original-search-data-rejects-v40")
        try reachDataControl("search-data-close").tap()
        try ui.wait("Close original Search Data before using the original query field") { self.ui.control("global-search-query").isHittable }
        var attempts: [[String: Any]] = []
        for engine in ["otzaria", "zayit"] { attempts.append(try rejectQuery(engine: engine, receipt: receipt, container: installed.container)) }
        try verifyRetained(receipt, root: installed.root)
        let final = try trace(receipt, container: installed.container)
        XCTAssertEqual(final.identity, baseline.identity)
        XCTAssertEqual(final.data, baseline.data)
        let proof: [String: Any] = [
            "schemaVersion": 1, "scope": "cold post-Settings original UI; active host process-log verification additionally required",
            "settingsReceiptSHA256": digest, "simulatorUDID": receipt.simulatorUDID, "dataContainer": installed.container.path,
            "storageRoot": installed.root.path, "namespace": receipt.traceBaseline.namespace,
            "sourceProcessID": receipt.traceBaseline.processID, "sourceCaseID": receipt.traceBaseline.caseID,
            "sourceXcresult": receipt.traceBaseline.xcresultPath, "sourceAttachmentSHA256": receipt.traceBaseline.sourceAttachment.sha256,
            "tracePath": installed.container.appendingPathComponent(receipt.traceBaseline.relativePath).path,
            "traceIdentity": try object(JSONEncoder().encode(final.identity)), "traceSHA256": searchDataDigest(final.data),
            "beforeManifestSHA256": receipt.before.installationManifest.sha256,
            "afterManifestSHA256": receipt.after.installationManifest.sha256,
            "launchStartedAtUnix": launchStarted, "finishedAtUnix": Date().timeIntervalSince1970,
            "launchArguments": app.launchArguments, "launchEnvironment": app.launchEnvironment,
            "searchDataLabels": statusLabels, "attempts": attempts,
            "warmSameProcessUpdateVerified": false, "hostProcessLogGateRequired": true
        ]
        let evidence = XCTAttachment(data: try canonical(proof), uniformTypeIdentifier: "public.json")
        evidence.name = "production-search-after-books-update-original-ui-and-trace-boundary"
        evidence.lifetime = .keepAlways
        add(evidence)
    }
}

// Test-only original-control observation around the final ordinary Settings Retry.
// The Settings test owns the two calls and must not terminate/relaunch between them.
@MainActor
struct OriginalSearchDataUpdateReadiness {
    struct Observation {
        fileprivate let sequenceID: String
        fileprivate let processID: Int
        fileprivate let capturedAtUnix: TimeInterval
        fileprivate let hierarchySHA256: String
        fileprivate let statuses: [String: String]
    }

    let app: XCUIApplication
    let test: XCTestCase
    private var ui: OriginalSearchContextUI { OriginalSearchContextUI(app: app, test: test) }

    private func admitOriginalSettingsLaunch() throws {
        for (key, value) in [("-OtzariaDataProfile", "production"), ("-preferredBackend", "otzaria"),
                             ("-AppleLanguages", "(en)"), ("-AppleLocale", "en_US")] {
            let positions = app.launchArguments.indices.filter { app.launchArguments[$0] == key }
            try requireSearchDataFixture(positions.count == 1, "Require the original English production Settings launch")
            let index = try XCTUnwrap(positions.first)
            try requireSearchDataFixture(app.launchArguments.indices.contains(index + 1)
                && app.launchArguments[index + 1] == value, "Unexpected original Settings launch value: " + key)
        }
        try requireSearchDataFixture(app.launchEnvironment["OTZARIA_DATA_PROFILE"] == "production"
            && !app.launchArguments.contains("-smokeBypassBootstrap")
            && !app.launchArguments.contains("-studyWorkspaceTestingNamespace"), "Keep the actual ordinary production workspace")
        for key in ["OTZARIA_SHARED_ROOT_OVERRIDE", "OTZARIA_PRODUCTION_DB_PATH"] {
            try requireSearchDataFixture(app.launchEnvironment[key] == nil
                && app.launchEnvironment["SIMCTL_CHILD_" + key] == nil, "No alternate source is eligible for warm update readiness")
        }
    }

    private func observedProcess(_ name: String) throws -> (id: Int, hierarchySHA256: String) {
        try requireSearchDataFixture(app.state == .runningForeground, "Observe the original foreground application")
        let hierarchy = app.debugDescription
        // XCTest's public original application hierarchy reports its own pid.
        // Require that actual field; never substitute the UI-test runner PID.
        let expression = try NSRegularExpression(pattern: #"(?m)^\s*(?:Attributes:\s*)?(?:→\s*)?Application,[^\r\n]*?\bpid:\s*([0-9]+)\b"#)
        let range = NSRange(hierarchy.startIndex..<hierarchy.endIndex, in: hierarchy)
        let matches = expression.matches(in: hierarchy, range: range)
        let identities = Set(matches.compactMap { match -> Int? in
            guard let value = Range(match.range(at: 1), in: hierarchy) else { return nil }
            return Int(hierarchy[value])
        })
        try requireSearchDataFixture(!matches.isEmpty && identities.count == 1,
            "The original public XCTest hierarchy must identify exactly one application PID")
        let pid = try XCTUnwrap(identities.first)
        try requireSearchDataFixture(pid > 1 && pid != Int(ProcessInfo.processInfo.processIdentifier),
            "A UI-test runner PID is not the observed application")
        let attachment = XCTAttachment(string: hierarchy)
        attachment.name = name + "-actual-application-pid-hierarchy"
        attachment.lifetime = .keepAlways
        test.add(attachment)
        return (pid, searchDataDigest(Data(hierarchy.utf8)))
    }

    private func dismissOriginalSettingsIfPresent() throws {
        let done = ui.control("settings-done-button")
        let updates = app.navigationBars["Library Updates"]
        if updates.exists && !done.isHittable {
            let back = updates.buttons.matching(NSPredicate(format: "label == %@", "Settings"))
                .allElementsBoundByIndex.filter(\.isHittable)
            try requireSearchDataFixture(back.count == 1, "Return through the original Library Updates back action")
            back[0].tap()
        }
        if done.exists {
            try requireSearchDataFixture(done.isHittable, "The original Settings Done action must be usable")
            done.tap()
            try ui.wait("Original Settings must dismiss without relaunch") { !self.ui.control("settings-done-button").exists }
        }
        try requireSearchDataFixture(!updates.exists, "Dismiss the original update presentation before using root Search")
    }

    private func openOriginalSearchData() throws {
        try dismissOriginalSettingsIfPresent()
        try ui.returnToOriginalSearch()
        try ui.require("global-search-more").tap()
        try ui.require("global-search-data").tap()
        try ui.require("search-data-screen")
    }

    private func closeOriginalDataAndReturnToLibrary() throws {
        for _ in 0..<8 {
            if ui.control("search-data-close").isHittable { break }
            try ui.require("search-data-screen").swipeUp()
        }
        let close = try ui.require("search-data-close")
        try requireSearchDataFixture(close.isHittable, "Reach the original Search Data close control")
        close.tap()
        try ui.wait("Original Search Data must dismiss") { !self.ui.control("search-data-screen").exists }
        let tabs = app.tabBars.buttons.matching(NSPredicate(format: "label == %@", "Library"))
            .allElementsBoundByIndex.filter { $0.isHittable && $0.frame.intersects(app.frame) }
        try requireSearchDataFixture(tabs.count == 1, "Require one original root Library tab in the admitted English UI")
        tabs[0].tap()
        try ui.wait("Return to the existing original Library tab without opening a book") { tabs[0].isSelected }
    }

    private func record(_ observation: Observation, previous: Observation?, updatedDatabaseBytes: Int64?) throws {
        let stem = previous == nil ? "settings-update-warm-search-ready-before-final-retry"
            : "settings-update-warm-search-mismatch-after-final-retry"
        var value: [String: Any] = [
            "schemaVersion": 1, "sequenceID": observation.sequenceID,
            "processID": observation.processID, "capturedAtUnix": observation.capturedAtUnix,
            "applicationHierarchySHA256": observation.hierarchySHA256, "statuses": observation.statuses,
            "phase": previous == nil ? "ready-before-final-original-retry" : "mismatch-after-final-original-retry",
            "processIdentitySource": "actual public XCUIApplication.debugDescription Application pid field",
            "launchArguments": app.launchArguments,
            "scope": "same-process original Search Data readiness around the final Settings Retry; no query, download, repair, Reader navigation or localization acceptance"
        ]
        if let previous {
            value["previousProcessID"] = previous.processID
            value["previousCapturedAtUnix"] = previous.capturedAtUnix
            value["previousApplicationHierarchySHA256"] = previous.hierarchySHA256
        }
        if let updatedDatabaseBytes { value["actualUpdatedDatabaseBytes"] = updatedDatabaseBytes }
        let attachment = XCTAttachment(data: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
                                       uniformTypeIdentifier: "public.json")
        attachment.name = stem
        attachment.lifetime = .keepAlways
        test.add(attachment)
    }

    func captureReadyBeforeFinalRetry() throws -> Observation {
        try admitOriginalSettingsLaunch()
        let before = try observedProcess("settings-update-warm-before-navigation")
        try openOriginalSearchData()
        let books = try ui.require("search-data-books-status")
        let otzaria = try ui.require("search-data-otzaria-status")
        let zayit = try ui.require("search-data-zayit-status")
        // These runtime status strings are the exact original Source values,
        // including in en_US; this test does not claim their localization.
        try ui.wait("Both actual installed v40 packages must be Ready in this process before the final update", timeout: 180) {
            books.label == "מוכן" && otzaria.label == "האינדקס מוכן (7925185 מסמכים)"
                && zayit.label == "מוכן · v40-20261123094345"
        }
        let actual = try observedProcess("settings-update-warm-ready")
        try requireSearchDataFixture(actual.id == before.id, "Opening original Search Data must not relaunch the app")
        let observation = Observation(sequenceID: UUID().uuidString, processID: actual.id,
            capturedAtUnix: Date().timeIntervalSince1970, hierarchySHA256: actual.hierarchySHA256,
            statuses: ["books": books.label, "otzaria": otzaria.label, "zayit": zayit.label])
        ui.capture("settings-update-warm-original-search-data-ready")
        try closeOriginalDataAndReturnToLibrary()
        try requireSearchDataFixture(try observedProcess("settings-update-warm-ready-return").id == observation.processID,
            "The final original Retry must start in the process that observed both Ready packages")
        try record(observation, previous: nil, updatedDatabaseBytes: nil)
        return observation
    }

    func captureMismatchAfterFinalRetry(previous: Observation, updatedDatabaseBytes: Int64) throws -> Observation {
        try admitOriginalSettingsLaunch()
        try requireSearchDataFixture(updatedDatabaseBytes > 0, "Use the actual updated database file size")
        let before = try observedProcess("settings-update-warm-after-success-before-navigation")
        try requireSearchDataFixture(before.id == previous.processID,
            "A cold relaunch cannot satisfy same-process update readiness")
        try openOriginalSearchData()
        let books = try ui.require("search-data-books-status")
        let otzaria = try ui.require("search-data-otzaria-status")
        let zayit = try ui.require("search-data-zayit-status")
        let mismatch = updatedDatabaseBytes == 4_355_063_808
            ? "the index was built for a different DB release" : "database size/identity mismatch"
        let otzariaMismatch = "נדרש תיקון לאינדקס: זהות האינדקס אינה תואמת למסד, למנוע או למשאבים הפעילים."
        let zayitMismatches: Set<String> = ["אין עדיין חבילה תואמת לגרסת מסד זו",
                                           "נדרש תיקון · The Zayit index is incompatible: " + mismatch]
        try ui.wait("The same process must revoke both old v40 readiness states after actual Settings success", timeout: 180) {
            books.label == "מוכן" && otzaria.label == otzariaMismatch && zayitMismatches.contains(zayit.label)
        }
        let changed = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { books.label != "מוכן" || otzaria.label != otzariaMismatch
                || !zayitMismatches.contains(zayit.label) }
        }, object: nil)
        changed.isInverted = true
        try requireSearchDataFixture(XCTWaiter.wait(for: [changed], timeout: 3) == .completed,
            "The mismatch must remain settled instead of restoring stale Ready state")
        let actual = try observedProcess("settings-update-warm-mismatch")
        try requireSearchDataFixture(actual.id == previous.processID, "Only the original Ready process can satisfy the warm rejection")
        let observation = Observation(sequenceID: previous.sequenceID, processID: actual.id,
            capturedAtUnix: Date().timeIntervalSince1970, hierarchySHA256: actual.hierarchySHA256,
            statuses: ["books": books.label, "otzaria": otzaria.label, "zayit": zayit.label])
        try requireSearchDataFixture(observation.capturedAtUnix > previous.capturedAtUnix, "The mismatch must follow the actual Ready observation")
        ui.capture("settings-update-warm-original-search-data-mismatch")
        try closeOriginalDataAndReturnToLibrary()
        try requireSearchDataFixture(try observedProcess("settings-update-warm-mismatch-return").id == previous.processID,
            "Return to Library in the same original process before the separate cold final check")
        try record(observation, previous: previous, updatedDatabaseBytes: updatedDatabaseBytes)
        return observation
    }
}


// MARK: - Exact editions in the original native Reader (OTZ-PRO-02, 2026-12-01)
//
// Additive acceptance: the original preview cases above remain unchanged.
// Expected bodies come only from the independently sealed baseline Apple
// content pipeline and the three retained actual Sefaria responses.
private struct SefariaNativeReaderSourceOracle: Decodable {
    struct Body: Decodable { let sha256: String; let utf8Bytes: Int; let utf16Length: Int }
    struct Range: Decodable { let location: Int; let length: Int
        var native: NSRange { NSRange(location: location, length: length) }
    }
    struct File: Decodable { let path: String; let bytes: Int; let sha256: String }
    struct Mode: Decodable {
        let sourceBody: Body; let displayBody: Body
        let sourceFocusRange: Range; let displayFocusRange: Range
        let focusLocator: String; let isMultiLanguage: Bool
        let displayReferenceInHebrewUI: String
    }
    struct Section: Decodable {
        let versionTitle: String; let language: String; let stableID: String
        let sectionLocator: String; let segmentCount: Int
        let sourceVersionTitle: String; let sourceVersionLanguage: String
        let response: File; let responseReceipt: File; let requestURL: String
        let modes: [String: Mode]
    }
    let schema: Int; let status: String; let uiExecuted: Bool
    let sourceRevision: String; let originalSearchContextSHA256: String
    let inputManifestSHA256: String; let preferenceInvariantVariants: Int
    let sections: [Section]
}

private struct SefariaNativeReaderHighlights: Decodable {
    struct Item: Decodable { let location: Int; let length: Int; let provenance: String
        var range: NSRange { NSRange(location: location, length: length) }
    }
    let locator: String?; let renderGeneration: Int
    let segmentSelectionCount: Int; let highlights: [Item]
}

private struct SefariaNativeReaderWorkspace: Decodable {
    struct Locator: Decodable {
        struct Position: Decodable { let kind: String; let string: String? }
        let backend: String; let workKey: String; let position: Position
    }
    struct Version: Decodable { let title: String; let language: String }
    struct Session: Decodable {
        let id: UUID; let bookId: Int; let backendLocator: Locator?
        let locator: Locator?; let selectedTextVersion: Version?
    }
    struct Document: Decodable { let session: Session }
    struct Group: Decodable { let id: UUID; let activeTabID: UUID?; let tabs: [Document] }
    struct Scene: Decodable { let groupID: UUID; let activeTabIDsByGroup: [UUID: UUID]? }
    let groups: [Group]; let scenes: [String: Scene]; let lastActiveSceneID: String?
}

private struct SefariaNativeReaderActiveTab {
    let owner: URL; let metadataSHA256: String; let workspaceSHA256: String
    let groupID: UUID; let session: SefariaNativeReaderWorkspace.Session
}

extension SefariaFullSearchContextAcceptanceTests {
    private func nativeReaderHash(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }

    private func nativeReaderFile(_ url: URL, maximum: Int = 2_000_000) throws -> Data {
        let path = url.standardizedFileURL
        let info = try path.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try requireSearchDataFixture(info.isRegularFile == true && info.isSymbolicLink == false &&
            path.path == path.resolvingSymlinksInPath().path && (info.fileSize ?? maximum + 1) <= maximum,
            "Require a bounded original regular evidence file without symlink traversal")
        let bytes = try Data(contentsOf: path)
        try requireSearchDataFixture(bytes.count <= maximum, "Evidence grew beyond the admitted bound")
        return bytes
    }

    private func nativeReaderAttach(_ value: Any, _ name: String) throws {
        let item = XCTAttachment(data: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
                                 uniformTypeIdentifier: "public.json")
        item.name = name; item.lifetime = .keepAlways; add(item)
    }

    private func nativeReaderOracle(_ preview: SefariaContextSourceReceipt) throws -> SefariaNativeReaderSourceOracle {
        let environment = ProcessInfo.processInfo.environment
        for key in ["OTZARIA_SHARED_ROOT_OVERRIDE", "OTZARIA_PRODUCTION_DB_PATH", "SEFARIA_BASE_URL"] {
            try requireSearchDataFixture(environment[key] == nil, "No substituted application source: " + key)
        }
        _ = try XCTUnwrap(environment["SEFARIA_READER_CONTAINER_PARENT"], "Bind the actual owned Simulator container parent")
        _ = try XCTUnwrap(environment["SIMULATOR_UDID"], "Require XCTest\'s actual Simulator identity")
        let bytes = try originalSearchOracleBytes(pathKey: "SEFARIA_NATIVE_READER_ORACLE",
                                                   digestKey: "SEFARIA_NATIVE_READER_ORACLE_SHA256")
        let value = try JSONDecoder().decode(SefariaNativeReaderSourceOracle.self, from: bytes)
        try requireSearchDataFixture(nativeReaderHash(bytes) == "5a25694bb7806438d0a8f4d251e6b04867ef59aa6acd5020d5df91f477828093" &&
            value.schema == 1 &&
            value.status == "ORIGINAL_APPLE_READER_CONTENT_ORACLE_ONLY_NOT_UI" && !value.uiExecuted &&
            value.sourceRevision == "bd00d8d5812c2c59442c001811986c864efe9939" &&
            value.originalSearchContextSHA256 == "759e939ff99a27b58e3ddea7505855ff18ca8b80416bf1e12f3d24440cf66890" &&
            value.preferenceInvariantVariants == 6,
            "Require the independent original Apple body/range oracle, not candidate or prior UI output")
        try requireSearchDataFixture(value.sections.count == 3 &&
            value.sections.map(\.versionTitle) == preview.sections.map(\.versionTitle) &&
            value.sections.map(\.stableID) == preview.sections.map(\.stableID),
            "Exact native editions must correspond to the sealed two-page preview source")
        let parent = URL(fileURLWithPath: try XCTUnwrap(environment["SEFARIA_NATIVE_READER_ORACLE"]))
            .deletingLastPathComponent()
        let manifest = try nativeReaderFile(parent.appendingPathComponent("INPUTS.json"))
        try requireSearchDataFixture(nativeReaderHash(manifest) == value.inputManifestSHA256 &&
            value.inputManifestSHA256 == "a72e7aa7d9490c15984331bf4ef37c123c8f9521c353c5cb3bbe87dd700e1022",
            "The source oracle must bind to the exact independently staged original closure")
        for section in value.sections {
            try requireSearchDataFixture(section.language == "en" && section.segmentCount == 28 &&
                section.sectionLocator == "sefaria|Psalms|ref:Psalms 35" &&
                section.sourceVersionTitle == "Miqra according to the Masorah" &&
                section.sourceVersionLanguage == "he" &&
                Set(section.modes.keys) == Set(["source", "translation", "both"]),
                "Retain the complete original section, source version and all native text modes")
            for file in [section.response, section.responseReceipt] {
                try requireSearchDataFixture(!file.path.contains("/") && !file.path.contains(".."),
                    "Retained source evidence stays beside this oracle")
                let raw = try nativeReaderFile(parent.appendingPathComponent(file.path))
                try requireSearchDataFixture(raw.count == file.bytes && nativeReaderHash(raw) == file.sha256,
                    "Retained original response or acquisition receipt changed")
            }
            let rawReceipt = try nativeReaderFile(parent.appendingPathComponent(section.responseReceipt.path))
            let receipt = try XCTUnwrap(JSONSerialization.jsonObject(with: rawReceipt) as? [String: Any])
            try requireSearchDataFixture(receipt["status"] as? Int == 200 &&
                receipt["sha256"] as? String == section.response.sha256 &&
                receipt["versionTitle"] as? String == section.versionTitle &&
                receipt["language"] as? String == section.language &&
                receipt["url"] as? String == section.requestURL,
                "Require the actual successful exact-edition request and its original bytes")
            for (name, mode) in section.modes {
                try requireSearchDataFixture(mode.focusLocator == "sefaria|Psalms|ref:Psalms 35:17" &&
                    mode.displayBody.sha256.count == 64 && mode.displayBody.utf8Bytes > 500 &&
                    mode.displayFocusRange.location >= 0 && mode.displayFocusRange.length > 0 &&
                    NSMaxRange(mode.displayFocusRange.native) <= mode.displayBody.utf16Length &&
                    mode.displayReferenceInHebrewUI == (name == "translation" ? "Psalms 35" : "תהילים ל״ה"),
                    "Require complete original display text and exact independently mapped focus coordinates")
            }
        }
        try requireSearchDataFixture(Set(value.sections.compactMap { $0.modes["translation"]?.displayBody.sha256 }).count == 3,
            "The three complete native translation bodies must distinguish the actual editions")
        let item = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.json")
        item.name = "independent-original-reader-edition-body-range-oracle"; item.lifetime = .keepAlways; add(item)
        return value
    }

    private func nativeReaderActiveTab() throws -> SefariaNativeReaderActiveTab {
        let environment = ProcessInfo.processInfo.environment
        let parent = URL(fileURLWithPath: try XCTUnwrap(environment["SEFARIA_READER_CONTAINER_PARENT"]),
                         isDirectory: true).standardizedFileURL
        let root = parent.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let udid = try XCTUnwrap(environment["SIMULATOR_UDID"])
        try requireSearchDataFixture(UUID(uuidString: udid) != nil && root.lastPathComponent == "data" &&
            root.deletingLastPathComponent().lastPathComponent.lowercased() == udid.lowercased() &&
            Array(parent.pathComponents.suffix(3)) == ["Containers", "Data", "Application"] &&
            parent.path == parent.resolvingSymlinksInPath().path,
            "Read only the XCTest-owned Simulator's actual installed app container")
        let children = try FileManager.default.contentsOfDirectory(at: parent,
            includingPropertiesForKeys: [.isDirectoryKey, .isSymbolicLinkKey])
        try requireSearchDataFixture(children.count <= 256, "Bound original MCM owner discovery")
        var owners: [(URL, Data)] = []
        for child in children {
            let info = try child.resourceValues(forKeys: [.isDirectoryKey, .isSymbolicLinkKey])
            guard info.isDirectory == true, info.isSymbolicLink == false,
                  UUID(uuidString: child.lastPathComponent) != nil else { continue }
            let metadata = child.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")
            guard let data = try? nativeReaderFile(metadata, maximum: 65_536),
                  let record = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
                  record["MCMMetadataIdentifier"] as? String == "com.davidpovarsky.chavrusatext" else { continue }
            owners.append((child, data))
        }
        try requireSearchDataFixture(owners.count == 1, "Require one actual original application installation")
        let owner = try XCTUnwrap(owners.first)
        let data = try nativeReaderFile(owner.0.appendingPathComponent(
            "Library/Application Support/ChavrusaText/StudyWorkspace/workspace-v1.json"), maximum: 8 * 1024 * 1024)
        let state = try JSONDecoder().decode(SefariaNativeReaderWorkspace.self, from: data)
        guard let sceneID = state.lastActiveSceneID, let scene = state.scenes[sceneID],
              let group = state.groups.first(where: { $0.id == scene.groupID }),
              let id = scene.activeTabIDsByGroup?[group.id] ?? group.activeTabID,
              let session = group.tabs.first(where: { $0.session.id == id })?.session else {
            throw SearchDataNativeFixtureError.rejected("Ordinary asynchronous workspace checkpoint is not yet current")
        }
        return .init(owner: owner.0, metadataSHA256: nativeReaderHash(owner.1),
                     workspaceSHA256: nativeReaderHash(data), groupID: group.id, session: session)
    }

    @MainActor
    private func nativeReaderCheckpoint(_ section: SefariaNativeReaderSourceOracle.Section,
                                        stage: String) throws -> SefariaNativeReaderActiveTab {
        try ui.wait("The original workspace must persist this exact edition and focus", timeout: 60) {
            guard let tab = try? self.nativeReaderActiveTab() else { return false }
            return tab.session.backendLocator?.backend == "sefaria" &&
                tab.session.backendLocator?.workKey == "Psalms" &&
                tab.session.selectedTextVersion?.title == section.versionTitle &&
                tab.session.selectedTextVersion?.language == section.language &&
                tab.session.locator?.position.kind == "canonicalRef" &&
                tab.session.locator?.position.string == "Psalms 35:17"
        }
        let tab = try nativeReaderActiveTab()
        try nativeReaderAttach(["stage": stage, "owner": tab.owner.path,
            "metadataSHA256": tab.metadataSHA256, "workspaceSHA256": tab.workspaceSHA256,
            "groupID": tab.groupID.uuidString, "tabID": tab.session.id.uuidString,
            "bookID": tab.session.bookId, "edition": section.versionTitle,
            "scope": "Read-only observation of the original ordinary workspace; no state was seeded or edited"],
            "native-reader-workspace-" + stage)
        return tab
    }

    @MainActor
    private func nativeReaderHighlights() throws -> SefariaNativeReaderHighlights {
        let control = ui.control("reader-rendered-highlight-diagnostics")
        guard control.exists, let json = control.value as? String else {
            throw SearchDataNativeFixtureError.rejected("Original render diagnostics are not published yet")
        }
        return try JSONDecoder().decode(SefariaNativeReaderHighlights.self, from: Data(json.utf8))
    }

    private func nativeReaderFocusMatches(_ value: SefariaNativeReaderHighlights,
                                         expected: NSRange, selected: Bool) -> Bool {
        let selections = value.highlights.filter { $0.provenance == "selection" }
        if !selected { return value.segmentSelectionCount == 0 && selections.isEmpty }
        guard value.segmentSelectionCount > 0, !selections.isEmpty,
              selections.allSatisfy({ $0.length > 0 && $0.location >= expected.location &&
                  NSMaxRange($0.range) <= NSMaxRange(expected) }) else { return false }
        // Original ReaderSelectionBackground fills only uncolored portions.
        // Existing search/annotation colors may split the focused segment.
        // The union must still cover precisely the entire expected focus;
        // every selection-colored run is constrained inside it.
        let covered = value.highlights.map { NSIntersectionRange($0.range, expected) }
            .filter { $0.length > 0 }.sorted { $0.location < $1.location }
        var end = expected.location
        for range in covered {
            if range.location > end { return false }
            end = max(end, NSMaxRange(range))
        }
        return end == NSMaxRange(expected)
    }

    @MainActor
    private func assertOriginalNativeEdition(_ section: SefariaNativeReaderSourceOracle.Section,
                                            mode: String, focused: Bool, stage: String) throws {
        let expected = try XCTUnwrap(section.modes[mode])
        try ui.wait("The complete original native TextKit body and exact focus must match the independent source",
                    timeout: 120) {
            let text = self.app.textViews["reader-text"].firstMatch
            guard text.exists, !text.frame.isEmpty, text.frame.intersects(self.app.frame),
                  let body = text.value as? String,
                  body.utf8.count == expected.displayBody.utf8Bytes,
                  body.utf16.count == expected.displayBody.utf16Length,
                  self.nativeReaderHash(Data(body.utf8)) == expected.displayBody.sha256,
                  self.ui.control("reader-current-locator").label == section.sectionLocator,
                  let highlights = try? self.nativeReaderHighlights(),
                  highlights.locator == section.sectionLocator, highlights.renderGeneration > 0 else { return false }
            return self.nativeReaderFocusMatches(highlights, expected: expected.displayFocusRange.native, selected: focused)
        }
        let text = app.textViews["reader-text"].firstMatch
        let actual = try XCTUnwrap(text.value as? String)
        let highlights = try nativeReaderHighlights()
        XCTAssertEqual(nativeReaderHash(Data(actual.utf8)), expected.displayBody.sha256,
            "Compare all actual UITextView bytes, without trimming, bidi stripping, a sentinel or preview substitution")
        XCTAssertFalse(try ui.require("reader-header-title").label.isEmpty)
        XCTAssertEqual(app.state, .runningForeground)
        try nativeReaderAttach(["stage": stage, "edition": section.versionTitle, "mode": mode,
            "section": section.sectionLocator, "focus": expected.focusLocator, "focused": focused,
            "focusViewportPlacement": "NOT_PROVEN_BY_THIS_SELECTOR",
            "focusViewportGate": "OPEN: original focused-glyph viewport receipt or separate native UI acceptance required",
            "actualBodySHA256": nativeReaderHash(Data(actual.utf8)), "actualUTF8Bytes": actual.utf8.count,
            "actualUTF16Length": actual.utf16.count, "renderGeneration": highlights.renderGeneration,
            "selectionRuns": highlights.highlights.filter { $0.provenance == "selection" }.map {
                ["location": $0.location, "length": $0.length]
            }, "expectedDisplayFocus": ["location": expected.displayFocusRange.location, "length": expected.displayFocusRange.length]],
            "native-reader-complete-body-" + stage)
        ui.capture("native-reader-" + stage)
    }

    @MainActor
    private func chooseNativeReaderEdition(_ section: SefariaContextSourceReceipt.Section,
                                           after currentID: String) throws {
        let scroll = try ui.originalPreviewScroll(currentID)
        for _ in 0..<80 {
            let menu = ui.control("search-result-versions-sefaria|Psalms|ref:Psalms 35:17")
            if menu.exists && menu.isHittable { break }
            try ui.dragVisible(scroll, up: false)
        }
        let menu = try ui.require("search-result-versions-sefaria|Psalms|ref:Psalms 35:17")
        try requireSearchDataFixture(menu.isHittable, "Original edition menu must be visible")
        menu.tap()
        try ui.require("search-result-version-" + section.stableID).tap()
        try ui.require("search-result-expanded-preview-" + section.stableID)
        XCTAssertTrue(OriginalSearchContextUI.isExpanded(ui.control("search-result-preview-toggle-" + section.stableID)))
    }

    @MainActor
    private func changeNativeReaderMode(_ mode: String) throws {
        let direct = app.buttons.matching(identifier: "reader-more-menu")
        if direct.count == 1 && direct.firstMatch.isHittable { direct.firstMatch.tap() }
        else {
            let overflow = app.buttons.matching(NSPredicate(format: "identifier IN %@",
                ["TopOverflowBarButtonItem", "OverflowBarButtonItem", "BottomOverflowBarButtonItem"]))
                .allElementsBoundByIndex.filter(\.isHittable)
            try requireSearchDataFixture(overflow.count == 1, "Use the unique actual native toolbar overflow")
            overflow[0].tap()
            let more = app.buttons.matching(NSPredicate(format: "identifier == %@ OR label IN %@",
                "reader-more-menu", ["More", "עוד"]))
            try requireSearchDataFixture(more.count == 1 && more.firstMatch.isHittable, "Original More menu must be unique")
            more.firstMatch.tap()
        }
        try ui.require("reader-text-options").tap()
        for _ in 0..<8 {
            if ui.control("reader-text-mode").exists && ui.control("reader-text-mode").isHittable { break }
            try ui.dragVisible(ui.requirePopoverForNativeReader(), up: true)
        }
        try ui.require("reader-text-mode").tap()
        try ui.require("reader-text-mode-" + mode).tap()
        try ui.require("reader-options-close").tap()
    }

    @MainActor
    @objc func testThreeActualSefariaEditionsOpenDistinctNativeReaderBodiesAtExactFocus() throws {
        let preview = try oracle()
        let native = try nativeReaderOracle(preview)
        try launchPsalms(preview, language: "en")
        try appendSecondPage(preview)
        let first = preview.sections[0]
        try ui.expand(first.stableID)
        try ui.setReaderTextMode("translation", fromPreview: first.stableID)
        var activeID = first.stableID
        var originalTab: SefariaNativeReaderActiveTab?
        for (step, index) in [0, 1, 2, 0].enumerated() {
            let section = preview.sections[index]
            try chooseNativeReaderEdition(section, after: activeID)
            activeID = section.stableID
            try ui.openCurrentPreview(activeID)
            let stage = "edition-\(index)-step-\(step)"
            try assertOriginalNativeEdition(native.sections[index], mode: "translation", focused: true, stage: stage)
            let current = try nativeReaderCheckpoint(native.sections[index], stage: stage)
            if let originalTab {
                XCTAssertEqual(current.groupID, originalTab.groupID, "Switch editions through the same ordinary group")
                XCTAssertEqual(current.session.id, originalTab.session.id, "Reuse the same original Reader tab for this work")
                XCTAssertEqual(current.session.bookId, originalTab.session.bookId)
            } else { originalTab = current }
            try ui.returnToOriginalSearch()
        }
        XCTAssertEqual(try ui.loadedCount(), 200)
    }

    @MainActor
    @objc func testExactSefariaEditionSurvivesNativeTextModesAndColdSessionRestore() throws {
        let preview = try oracle()
        let native = try nativeReaderOracle(preview)
        try launchPsalms(preview, language: "he")
        try appendSecondPage(preview)
        let first = preview.sections[0], selected = preview.sections[2]
        try ui.expand(first.stableID)
        try chooseNativeReaderEdition(selected, after: first.stableID)
        try ui.setReaderTextMode("translation", fromPreview: selected.stableID)
        try ui.openCurrentPreview(selected.stableID)
        let section = native.sections[2]
        try assertOriginalNativeEdition(section, mode: "translation", focused: true, stage: "selected-before-modes")
        let initial = try nativeReaderCheckpoint(section, stage: "selected-before-modes")
        for mode in ["source", "both", "translation"] {
            try changeNativeReaderMode(mode)
            // The original mode action deliberately clears transient segment
            // selection; it must not carry the previous edition/mode's range.
            try assertOriginalNativeEdition(section, mode: mode, focused: false, stage: "mode-" + mode)
            let current = try nativeReaderCheckpoint(section, stage: "mode-" + mode)
            XCTAssertEqual(current.groupID, initial.groupID)
            XCTAssertEqual(current.session.id, initial.session.id)
        }
        XCUIDevice.shared.press(.home)
        app.activate()
        _ = try nativeReaderCheckpoint(section, stage: "before-cold-termination")
        app.terminate()
        // launchPsalms initially selects Search. Remove only that command-line
        // preference so this launch exercises the app's actual saved surface.
        var args = app.launchArguments
        if let index = args.firstIndex(of: "-lastSelectedTab") {
            try requireSearchDataFixture(index + 1 < args.count, "Original launch preference must include a value")
            args.removeSubrange(index...(index + 1))
        }
        app.launchArguments = args
        app.launch()
        try assertOriginalNativeEdition(section, mode: "translation", focused: true, stage: "cold-restored-edition")
        let restored = try nativeReaderCheckpoint(section, stage: "cold-restored-edition")
        XCTAssertEqual(restored.owner, initial.owner, "Cold launch must retain the actual installed app data")
        XCTAssertEqual(restored.groupID, initial.groupID)
        XCTAssertEqual(restored.session.id, initial.session.id)
        XCTAssertEqual(restored.session.bookId, initial.session.bookId)
    }
}

private extension OriginalSearchContextUI {
    func requirePopoverForNativeReader() throws -> XCUIElement {
        let popover = app.popovers.firstMatch
        try requireSearchDataFixture(popover.waitForExistence(timeout: 10), "Require the original native View Options popover")
        return popover
    }
}

/// The results' book filter is always shown; empty, it holds only its prompt.
@MainActor
func resultFilterIsEmpty(_ field: XCUIElement) -> Bool {
    let value = field.value as? String ?? ""
    return value.isEmpty || value == field.placeholderValue
}
