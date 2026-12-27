import XCTest
import UIKit
import CryptoKit
import SQLite3

/// Native acceptance, deliberately separate from portable planner/data checks.
///
/// Required runner inputs:
/// - Existing FAITHFUL_VIEWPORT_DIRECTORY and installed real miniTest10/embedded
///   data, as required by R27NativeUIBase. No smokeBypassBootstrap is used.
/// - STUDY_LAYOUT_ORACLE_PATH and STUDY_LAYOUT_ORACLE_SHA256: a sealed JSON file
///   containing independent source observations, never app-rendered output.
///   Schema matches StudyLayoutOracle below. Retain each evidence file beside it.
/// - Generate Otzaria observations by read-only SQL joins on the installed
///   link/sourceLine/targetLine records and independent text decompression.
///   For sefaria retain real original API text + links responses; for
///   sefariaEmbedded retain its real resident provider responses separately.
///   Preserve provider-authored anchor refs and exact canonical work identities.
///   Do not substitute a mock provider or relabel a sefaria response as embedded.
/// - Supply two separated real source anchors linked to the same commentary
///   group. `tocPath` contains actual original TOC row labels, or is empty for
///   the initial section. Excerpts are plain original source, not UI snapshots.
/// - Annotation cases also require first.sourceText/targetText, the exact full
///   canonical plain documents independently produced from those real provider
///   records, and sourcePlainText/targetPlainText for visible quotation checks.
///   Keep raw HTML/API evidence as well; raw markup is not the annotation scope.
///   Use the owned simulator's ordinary local annotation store with these two
///   selections initially unannotated. No account, database, or body is seeded.
/// - The three extended cases additionally require `extendedCoverage`: complete
///   original section order and genuine boundary, dense-link, second-group and
///   long-document observations. Optional navigation uses the ordinary catalog
///   and TOC if a real dense or long target lives in another section. Its source
///   order must also be independently retained. The unique selection phrase is
///   located in the original full document, never in a production graph/splitter.
///
/// Run StudyLayoutPadAcceptanceTests only on a wide iPad, and
/// StudyLayoutPhoneAcceptanceTests only on an iPhone. A missing provider,
/// dataset, source oracle, or native pane is an explicit failure, never a skip.
private struct StudyLayoutOracle: Decodable {
    struct Evidence: Decodable {
        let relativePath: String
        let sha256: String
        let bytes: Int
    }
    struct Anchor: Decodable {
        let sourceLocator: String
        let sourceExcerpt: String
        let targetLocator: String
        let targetExcerpt: String
        let sourceText: String?
        let targetText: String?
        let sourcePlainText: String?
        let targetPlainText: String?
    }
    struct SourceWitness: Decodable {
        let sourceLocator: String
        let sourceExcerpt: String
    }
    struct TargetWitness: Decodable {
        let targetLocator: String
        /// For the final dense target, retain its actual final text excerpt.
        let targetExcerpt: String
    }
    struct SectionAnchors: Decodable {
        let beginning: SourceWitness
        let middle: SourceWitness
        let end: SourceWitness
    }
    struct ExtendedNavigation: Decodable {
        let bookTitle: String
        let workKey: String
        let sectionLocator: String
        let tocPath: [String]
        let groupID: String
        let groupTitle: String
        let sectionSourceLocators: [String]
    }
    struct DenseCoverage: Decodable {
        let sourceLocator: String
        let sourceExcerpt: String
        let primaryTargets: [TargetWitness]
        let secondGroupTarget: TargetWitness
        let navigation: ExtendedNavigation?
    }
    struct LongCommentary: Decodable {
        enum Representation: String, Decodable { case wholeDocument, laterFragment }
        let sourceLocator: String
        let sourceExcerpt: String
        let targetLocator: String
        let targetText: String
        let targetPlainText: String
        let selectionQuote: String
        let tailExcerpt: String
        let textMode: String
        let representation: Representation
        let navigation: ExtendedNavigation?
    }
    struct ExtendedCoverage: Decodable {
        let sectionSourceLocators: [String]
        let sectionAnchors: SectionAnchors
        let secondGroupID: String
        let secondGroupTitle: String
        let dense: DenseCoverage
        let longCommentary: LongCommentary
    }
    struct Scenario: Decodable {
        let backend: String
        let bookTitle: String
        let workKey: String
        let sectionLocator: String
        let tocPath: [String]
        let groupID: String
        let groupTitle: String
        let first: Anchor
        let later: Anchor
        let secondBookTitle: String
        let secondWorkKey: String
        let evidence: [Evidence]
        let extendedCoverage: ExtendedCoverage?
    }
    let schemaVersion: Int
    let kind: String
    let cases: [Scenario]
}

private struct StudyLayoutWorkspace: Decodable {
    struct Locator: Decodable {
        struct Position: Decodable {
            let kind: String
            let integer: Int?
            let string: String?
        }
        let backend: String
        let workKey: String
        let position: Position
        var key: String {
            let suffix = position.kind == "legacyLine"
                ? "line:\(position.integer.map(String.init) ?? "missing")"
                : "ref:\(position.string ?? "missing")"
            return "\(backend)|\(workKey)|\(suffix)"
        }
    }
    struct Preferences: Decodable {
        let mode: String
        let selectedGroupIDs: [String]?
        let leftGroupID: String?
        let rightGroupID: String?
        let activeSourceLocator: Locator?
        let collapsedSourceIDs: [String]
        let syncEnabled: Bool
    }
    struct Session: Decodable {
        let id: UUID
        let bookId: Int
        let bookTitle: String
        let contentId: Int?
        let backendLocator: Locator?
        let studyLayout: Preferences?
    }
    struct Document: Decodable { let backend: String; let session: Session }
    struct Group: Decodable { let id: UUID; let activeTabID: UUID?; let tabs: [Document] }
    struct Scene: Decodable { let groupID: UUID; let activeTabIDsByGroup: [UUID: UUID]? }
    let groups: [Group]
    let scenes: [String: Scene]
    let lastActiveSceneID: String?
    var documents: [Document] { groups.flatMap(\.tabs) }
}

class StudyLayoutNativeBase: R27NativeUIBase {
    private struct Rejected: Error {}

    @MainActor
    private func demand(_ condition: Bool, _ message: String,
                        file: StaticString = #filePath, line: UInt = #line) throws {
        guard condition else { XCTFail(message, file: file, line: line); throw Rejected() }
    }

    @MainActor
    private func waitFor(_ description: String, timeout: TimeInterval = 40,
                         _ condition: @escaping @MainActor () -> Bool) throws {
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { condition() }
        }, object: nil)
        try demand(XCTWaiter.wait(for: [ready], timeout: timeout) == .completed, description)
    }

    private func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    @MainActor
    private func boundedFile(_ url: URL) throws -> Data {
        let url = url.standardizedFileURL
        let values = try url.resourceValues(forKeys: [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey])
        try demand(values.isRegularFile == true && values.isSymbolicLink == false
                   && url == url.resolvingSymlinksInPath().standardizedFileURL
                   && (values.fileSize ?? Int.max) <= 20_000_000,
                   "Require bounded original evidence with no symbolic-link substitution")
        let data = try Data(contentsOf: url)
        try demand(data.count <= 20_000_000, "Evidence grew beyond its source bound")
        return data
    }

    @MainActor
    fileprivate func scenario(_ backend: String) throws -> StudyLayoutOracle.Scenario {
        let environment = ProcessInfo.processInfo.environment
        let path = try XCTUnwrap(environment["STUDY_LAYOUT_ORACLE_PATH"],
                                "Runner must prepare independent actual-provider study source evidence")
        let url = URL(fileURLWithPath: path)
        let bytes = try boundedFile(url)
        try demand(digest(bytes) == environment["STUDY_LAYOUT_ORACLE_SHA256"], "Exact sealed study oracle hash")
        let source = try JSONDecoder().decode(StudyLayoutOracle.self, from: bytes)
        try demand(source.schemaVersion == 1 && source.kind == "ACTUAL_PROVIDER_SOURCE_NOT_UI",
                   "Source observations do not claim prior UI execution")
        try demand(source.cases.count == 3 && Set(source.cases.map(\.backend)) == Set(["otzaria", "sefaria", "sefariaEmbedded"]),
                   "All three independent provider identities are mandatory")
        let selected = try XCTUnwrap(source.cases.first { $0.backend == backend })
        let prefix = backend + "|" + selected.workKey + "|"
        try demand(selected.sectionLocator.hasPrefix(prefix) && !selected.bookTitle.isEmpty
                   && selected.groupID.hasPrefix(backend + "|")
                   && selected.groupID != backend + "|" + selected.workKey,
                   "Actual source and commentary identities must be distinct and backend-qualified")
        try demand(selected.first.sourceLocator != selected.later.sourceLocator
                   && selected.first.targetLocator != selected.later.targetLocator
                   && selected.secondWorkKey != selected.workKey && !selected.evidence.isEmpty,
                   "The source must contain distinct real synchronization and navigation controls")
        for anchor in [selected.first, selected.later] {
            try demand(anchor.sourceLocator.hasPrefix(prefix) && anchor.targetLocator.hasPrefix(selected.groupID + "|")
                       && normalized(anchor.sourceExcerpt).count >= 10 && normalized(anchor.targetExcerpt).count >= 10,
                       "Source/link excerpts must come from the independently observed real records")
        }
        for evidence in selected.evidence {
            try demand(!evidence.relativePath.contains("/") && !evidence.relativePath.contains("\\")
                       && !evidence.relativePath.contains("..") && evidence.bytes > 0,
                       "Evidence is retained beside this oracle")
            let data = try boundedFile(url.deletingLastPathComponent().appendingPathComponent(evidence.relativePath))
            try demand(data.count == evidence.bytes && digest(data) == evidence.sha256,
                       "Retained \(backend) source evidence must still match its exact bytes")
        }
        let attachment = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.json")
        attachment.name = "study-layout-actual-source-oracle"; attachment.lifetime = .keepAlways; add(attachment)
        return selected
    }

    private func normalized(_ value: String) -> String {
        let scalars = value.decomposedStringWithCanonicalMapping.unicodeScalars
            .filter { !CharacterSet.nonBaseCharacters.contains($0) }
        return String(String.UnicodeScalarView(scalars)).components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }.joined(separator: " ")
    }

    @MainActor
    private func visible(_ element: XCUIElement) -> Bool {
        element.exists && !element.frame.isEmpty && element.frame.intersects(app.windows.firstMatch.frame)
    }

    @MainActor
    private func control(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    @MainActor
    @discardableResult
    private func requireControl(_ id: String, timeout: TimeInterval = 40) throws -> XCUIElement {
        let element = control(id)
        try waitFor("One visible native control: " + id, timeout: timeout) { self.visible(element) }
        return element
    }

    @MainActor
    private func textElements(_ locator: String, in container: XCUIElement? = nil) -> [XCUIElement] {
        let base = "reader-study-text-" + locator
        let query = (container ?? app).textViews.matching(NSPredicate(
            format: "identifier == %@ OR identifier BEGINSWITH %@", base, base + "|fragment:"))
        return query.allElementsBoundByIndex
    }

    @MainActor
    private func textBody(_ locator: String, in container: XCUIElement? = nil) -> String {
        textElements(locator, in: container).compactMap { $0.value as? String }.joined(separator: " ")
    }

    @MainActor
    private func workspace() throws -> StudyLayoutWorkspace {
        try JSONDecoder().decode(StudyLayoutWorkspace.self, from: Data(contentsOf: workspaceSidecarURL()))
    }

    @MainActor
    private func activeDocument() throws -> StudyLayoutWorkspace.Document {
        let saved = try workspace()
        let scene = saved.lastActiveSceneID.flatMap { saved.scenes[$0] }
            ?? (saved.scenes.count == 1 ? saved.scenes.values.first : nil)
        let selectedScene = try XCTUnwrap(scene, "Use the actual current native scene's durable selection")
        let group = try XCTUnwrap(saved.groups.first { $0.id == selectedScene.groupID })
        let id = selectedScene.activeTabIDsByGroup?[group.id] ?? group.activeTabID
        return try XCTUnwrap(group.tabs.first { $0.session.id == id })
    }

    @MainActor
    private func openBook(title: String, work: String, backend: String) throws {
        let prefix = backend + "|" + work + "|"
        if app.staticTexts["reader-current-locator"].label.hasPrefix(prefix) { return }
        if isPad {
            tap(readerLibraryPaletteLauncher())
            let palette = try requireControl("reader-library-command-palette")
            let field = palette.textFields.firstMatch
            try demand(field.waitForExistence(timeout: 20) && field.isHittable, "Original library palette query")
            field.tap(); field.typeKey("a", modifierFlags: .command); field.typeText(title)
            try waitFor("Original palette received complete book query") { field.value as? String == title }
            let result = palette.scrollViews.buttons.matching(NSPredicate(format: "label == %@", title))
            try waitFor("Unique actual catalog book") { result.allElementsBoundByIndex.filter { self.visible($0) && $0.isHittable }.count == 1 }
            try XCTUnwrap(result.allElementsBoundByIndex.first { visible($0) && $0.isHittable }).tap()
        } else {
            let back = app.navigationBars.buttons["BackButton"]
            try demand(back.waitForExistence(timeout: 20) && back.isHittable, "Original compact reader Library action")
            back.tap()
            let field = app.searchFields.firstMatch
            try demand(field.waitForExistence(timeout: 20) && field.isHittable, "Original compact library search")
            field.tap(); field.typeKey("a", modifierFlags: .command); field.typeText(title)
            try waitFor("Original compact library received complete book query") { field.value as? String == title }
            let result = app.collectionViews.staticTexts.matching(NSPredicate(format: "label == %@", title))
            try waitFor("Unique actual compact catalog book") { result.allElementsBoundByIndex.filter { self.visible($0) && $0.isHittable }.count == 1 }
            try XCTUnwrap(result.allElementsBoundByIndex.first { visible($0) && $0.isHittable }).tap()
        }
        try waitFor("Original reader opened the actual requested provider/work", timeout: 90) {
            self.app.staticTexts["reader-current-locator"].label.hasPrefix(prefix)
        }
    }

    @MainActor
    private func chooseTOC(_ path: [String]) throws {
        guard !path.isEmpty else { return }
        try openOriginalMoreMenu()
        tap(try requireControl("reader-toc-toggle"))
        revealTableOfContentsPageIfPresent()
        let list = try requireControl("toc-content-list")
        for label in path {
            let matches = list.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label))
            var found: XCUIElement?
            for _ in 0..<45 {
                if let row = matches.allElementsBoundByIndex.first(where: { visible($0) && $0.isHittable }) { found = row; break }
                list.swipeUp(velocity: .slow)
            }
            tap(try XCTUnwrap(found, "Original TOC must contain independently named row: " + label))
        }
        hideOriginalSidebarIfPresented()
    }

    @MainActor
    private func hideOriginalSidebarIfPresented() {
        let sheetClose = app.buttons["toc-close"]
        if sheetClose.exists && sheetClose.isHittable { tap(sheetClose); return }
        let native = app.navigationBars.buttons.matching(NSPredicate(
            format: "label IN %@", ["Hide Sidebar", "הסתרת סרגל הצד"]))
        let visibleNative = native.allElementsBoundByIndex.filter { visible($0) && $0.isHittable }
        if visibleNative.count == 1 { tap(visibleNative[0]); return }
        let custom = app.buttons["reader-host-sidebar-toggle"]
        if custom.exists && custom.isHittable && visible(control("toc-content-list")) { tap(custom) }
    }

    @MainActor
    private func openOriginalMoreMenu() throws {
        // More belongs to the original bottom toolbar. Its compact overflow
        // is UIKit's BottomOverflowBarButtonItem, not the top navigation menu.
        let action = readerBottomChromeAction()
        tap(action)
        if action.identifier != "reader-more-menu" {
            tap(try requireControl("reader-more-menu"))
        }
    }

    @MainActor
    fileprivate func chooseMode(_ mode: String) throws {
        if mode == "book", app.textViews["reader-text"].exists { return }
        if mode != "book", control("reader-study-surface-" + mode).exists { return }
        try openOriginalMoreMenu()
        tap(try requireControl("reader-study-layout-menu"))
        let button = try requireControl("reader-study-layout-" + mode)
        try demand(button.isEnabled, "Actual native \(mode) mode must be available for this backend")
        tap(button)
        if mode == "book" {
            try waitFor("Original native TextKit reader returned") { self.app.textViews["reader-text"].exists }
        } else {
            try requireControl("reader-study-surface-" + mode)
            try requireControl("study-source-scroll", timeout: 90)
        }
    }

    @MainActor
    private func selectCommentary(_ scenario: StudyLayoutOracle.Scenario) throws {
        tap(try requireControl("study-commentary-selection"))
        let clear = app.buttons.matching(NSPredicate(format: "label IN %@", ["Clear Selection", "ניקוי הבחירה"])).firstMatch
        try demand(clear.waitForExistence(timeout: 40) && clear.isHittable, "Loaded real relationship groups")
        tap(clear)
        tap(try requireControl("study-commentary-selection"))
        tap(try requireControl("study-commentary-choice-" + scenario.groupID))
        try waitFor("Selected real provider commentary is durably scoped") {
            (try? self.activeDocument().session.studyLayout?.selectedGroupIDs) == [scenario.groupID]
        }
    }

    @MainActor
    private func seekSource(_ anchor: StudyLayoutOracle.Anchor, scenario: StudyLayoutOracle.Scenario) throws -> XCUIElement {
        let pane = try requireControl("study-source-scroll")
        for _ in 0..<35 {
            let matches = textElements(anchor.sourceLocator, in: pane)
            if let source = matches.first(where: { visible($0) && $0.isHittable }) {
                try demand(matches.count == 1, "One exact source paragraph, no duplicate rendered selection")
                try demand(normalized(source.value as? String ?? "").contains(normalized(anchor.sourceExcerpt)),
                           "Actual source text matches the independently retained provider record")
                return source
            }
            pane.swipeUp(velocity: .slow)
            try demand(app.staticTexts["reader-current-locator"].label == scenario.sectionLocator,
                       "Seeking a paragraph must not accidentally pull into another section")
        }
        XCTFail("Real source anchor did not become visible: " + anchor.sourceLocator)
        throw Rejected()
    }

    @MainActor
    private func focus(_ anchor: StudyLayoutOracle.Anchor, scenario: StudyLayoutOracle.Scenario) throws {
        let source = try seekSource(anchor, scenario: scenario)
        source.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.25)).tap()
        let inspector = try requireControl("torah-inspector-panel")
        let selected = inspector.descendants(matching: .any).matching(identifier: "torah-inspector-selected-segment").firstMatch
        try demand(selected.waitForExistence(timeout: 30), "Original Inspector owns the actual selected source")
        let observed = ([selected.label, selected.value as? String ?? ""]
            + selected.staticTexts.allElementsBoundByIndex.map(\.label)
            + selected.textViews.allElementsBoundByIndex.compactMap { $0.value as? String }).joined(separator: " ")
        try demand(normalized(observed).contains(normalized(anchor.sourceExcerpt)),
                   "Selection opens the current canonical source, not a stale neighboring block")
        tap(try requireControl("torah-inspector-close"))
        try waitFor("Original Inspector closed") { !self.control("torah-inspector-panel").exists }
        try waitFor("Native selection updates the actual durable source anchor") {
            (try? self.activeDocument().session.studyLayout?.activeSourceLocator?.key) == anchor.sourceLocator
        }
    }

    /// Uses actual source-row geometry to align a real native drag. The semantic
    /// oracle is the persisted locator; no test-only state mutation is involved.
    @MainActor
    private func scrollSource(_ anchor: StudyLayoutOracle.Anchor, scenario: StudyLayoutOracle.Scenario) throws {
        _ = try seekSource(anchor, scenario: scenario)
        let pane = try requireControl("study-source-scroll")
        let row = try requireControl("study-source-block-" + anchor.sourceLocator)
        for _ in 0..<8 {
            let distance = row.frame.minY - pane.frame.minY
            if abs(distance) <= 3 { break }
            let movement = min(pane.frame.height * 0.35, max(-pane.frame.height * 0.35, distance))
            let start = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.15, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -movement)),
                        withVelocity: .slow, thenHoldForDuration: 0.15)
        }
        try waitFor("Native source scrolling selects the actual independent semantic anchor") {
            (try? self.activeDocument().session.studyLayout?.activeSourceLocator?.key) == anchor.sourceLocator
        }
        try demand(app.staticTexts["reader-current-locator"].label == scenario.sectionLocator,
                   "An interior native drag must preserve the reading section")
    }

    @MainActor
    private func requireCommentary(_ anchor: StudyLayoutOracle.Anchor, pane: XCUIElement? = nil) throws {
        try waitFor("Hydrated actual commentary matches its independent provider identity and text", timeout: 90) {
            self.normalized(self.textBody(anchor.targetLocator, in: pane)).contains(self.normalized(anchor.targetExcerpt))
        }
        let fragments = textElements(anchor.targetLocator, in: pane)
        try demand(!fragments.isEmpty && Set(fragments.map(\.identifier)).count == fragments.count,
                   "Each actual commentary fragment has one unique canonical identity")
        try demand(!control("study-commentary-error").exists, "The expected real target must hydrate successfully")
    }

    @MainActor
    fileprivate func prepare(_ backend: String, landscape: Bool) throws -> StudyLayoutOracle.Scenario {
        let fixture = try scenario(backend)
        XCUIDevice.shared.orientation = landscape ? .landscapeLeft : .portrait
        launchReader(backend: backend)
        try demand(!app.launchArguments.contains("-smokeBypassBootstrap"), "Use normal real-provider bootstrap")
        try openBook(title: fixture.bookTitle, work: fixture.workKey, backend: backend)
        try chooseMode("book")
        if backend == "otzaria" {
            try openOriginalMoreMenu()
            tap(try requireControl("reader-display-unit-menu"))
            tap(try requireControl("reader-display-unit-chapter"))
        }
        assertReaderHasText()
        try chooseTOC(fixture.tocPath)
        hideOriginalSidebarIfPresented()
        try waitFor("Exact independently chosen original reading section", timeout: 90) {
            self.app.staticTexts["reader-current-locator"].label == fixture.sectionLocator
        }
        try demand(normalized(app.textViews["reader-text"].value as? String ?? "").contains(normalized(fixture.first.sourceExcerpt)),
                   "The unchanged original reader must show the same real source before testing new layouts")
        _ = try activeDocument()
        return fixture
    }

    @MainActor
    fileprivate func exerciseModes(_ backend: String) throws {
        try demand(isPad, "Required wide-iPad case must not silently skip")
        let fixture = try prepare(backend, landscape: true)
        let original = try activeDocument()
        let initialIDs = Set(try workspace().documents.map { $0.session.id })
        try chooseMode("integrated") // Includes actual native Otzaria menu availability.
        try selectCommentary(fixture)
        try focus(fixture.first, scenario: fixture)
        try requireCommentary(fixture.first)
        let collapse = try requireControl("study-source-collapse-" + fixture.first.sourceLocator)
        tap(collapse)
        try waitFor("Collapse hides only this source's linked text") { self.textElements(fixture.first.targetLocator).isEmpty }
        try demand(textElements(fixture.first.sourceLocator).count == 1, "Collapse preserves actual source text")
        tap(try requireControl("study-source-collapse-" + fixture.first.sourceLocator))
        try requireCommentary(fixture.first)
        capture("study-\(backend)-integrated-real-text")

        for mode in ["page", "parallel"] {
            try chooseMode(mode)
            let source = try requireControl("study-source-scroll")
            if mode == "page" {
                let left = try requireControl("study-pane-commentary-left")
                let right = try requireControl("study-pane-commentary-right")
                try demand(left.frame.midX < source.frame.minX && right.frame.midX > source.frame.maxX,
                           "Wide Hebrew page has distinct physical left/source/right panes")
                try requireCommentary(fixture.first, pane: try requireControl("study-commentary-scroll-right"))
            } else {
                let side = try requireControl("study-commentary-scroll-all")
                try demand(side.frame.maxX <= source.frame.minX + 1, "Parallel text and commentary occupy separate native panes")
                try requireCommentary(fixture.first, pane: side)
            }
            try demand(try activeDocument().session.id == original.session.id, "Mode changes reuse the actual document tab")
            try demand(Set(try workspace().documents.map { $0.session.id }) == initialIDs,
                       "Layout/selection never opens duplicate tabs")
            capture("study-\(backend)-" + mode)
        }
        try chooseMode("book")
        assertReaderHasText()
        try demand(app.staticTexts["reader-current-locator"].label == fixture.sectionLocator,
                   "Returning to the original book preserves section identity")
        try demand(try activeDocument().session.id == original.session.id, "Original renderer returns in the same document")
    }

    @MainActor
    fileprivate func exerciseSynchronizationAndRestore(_ backend: String) throws {
        try demand(isPad, "Synchronization is executed on a real wide iPad")
        let fixture = try prepare(backend, landscape: true)
        try chooseMode("page"); try selectCommentary(fixture); try focus(fixture.first, scenario: fixture)
        let pane = try requireControl("study-commentary-scroll-right")
        try requireCommentary(fixture.first, pane: pane)
        try scrollSource(fixture.later, scenario: fixture)
        let laterRow = try requireControl("study-commentary-row-right-" + fixture.later.sourceLocator)
        try waitFor("Automatic native source scrolling aligns the real related commentary row") {
            laterRow.frame.intersects(pane.frame) && laterRow.frame.minY >= pane.frame.minY - 4
                && laterRow.frame.minY <= pane.frame.minY + 40
        }
        try requireCommentary(fixture.later, pane: pane)
        // Return through a real source drag to prepare the independent detach
        // control. This does not open Inspector or reconstruct the page panes.
        let sourcePane = try requireControl("study-source-scroll")
        for _ in 0..<35 where !self.textElements(fixture.first.sourceLocator, in: sourcePane).contains(where: { self.visible($0) }) {
            sourcePane.swipeDown(velocity: .slow)
        }
        try scrollSource(fixture.first, scenario: fixture)
        try requireCommentary(fixture.first, pane: pane)
        // Genuine pane gesture, not a synthetic write to followsSource.
        pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            .press(forDuration: 0.08, thenDragTo: pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
        try requireControl("study-resume-sync-right")
        let before = textElements(fixture.first.targetLocator, in: pane).first?.frame
        try scrollSource(fixture.later, scenario: fixture)
        try demand(control("study-resume-sync-right").exists, "Source changes preserve manual commentary detachment")
        if let before, let after = textElements(fixture.first.targetLocator, in: pane).first?.frame {
            try demand(abs(before.minY - after.minY) < 8, "Detached commentary does not jump with source selection")
        }
        tap(try requireControl("study-resume-sync-right"))
        try waitFor("Explicit Resume restores semantic synchronization") { !self.control("study-resume-sync-right").exists }
        try requireCommentary(fixture.later, pane: pane)
        try waitFor("The later real commentary is visibly aligned after Resume") {
            self.textElements(fixture.later.targetLocator, in: pane).contains { self.visible($0) && $0.frame.intersects(pane.frame) }
        }
        capture("study-\(backend)-manual-detach-resume")

        try chooseMode("parallel")
        tap(try requireControl("study-pane-commentary-all"))
        let choice = app.buttons.matching(NSPredicate(format: "label == %@", fixture.groupTitle)).firstMatch
        try demand(choice.waitForExistence(timeout: 20) && choice.isHittable, "Real parallel commentary picker item")
        tap(choice)
        try waitFor("Parallel pane choice is persisted canonically") {
            (try? self.activeDocument().session.studyLayout?.leftGroupID) == fixture.groupID
        }
        let saved = try activeDocument()
        try demand(saved.session.studyLayout?.activeSourceLocator?.key == fixture.later.sourceLocator,
                   "Layout transition preserves semantic source position")
        try openBook(title: fixture.secondBookTitle, work: fixture.secondWorkKey, backend: backend)
        try waitFor("New work cannot show prior asynchronous linked text") {
            self.textElements(fixture.first.targetLocator).isEmpty && self.textElements(fixture.later.targetLocator).isEmpty
        }
        let originalTab = app.buttons["reader-document-tab-" + saved.session.id.uuidString]
        let strip = control("reader-document-tabs")
        for _ in 0..<6 where !originalTab.isHittable { strip.swipeRight() }
        try demand(originalTab.exists && originalTab.isHittable, "Return through the actual saved original document tab")
        tap(originalTab)
        try requireControl("reader-study-surface-parallel")
        try waitFor("Returning to the book restores exact source and pane choice") {
            guard let current = try? self.activeDocument() else { return false }
            return current.session.id == saved.session.id
                && current.session.studyLayout?.activeSourceLocator?.key == fixture.later.sourceLocator
                && current.session.studyLayout?.leftGroupID == fixture.groupID
        }
        try requireCommentary(fixture.later, pane: try requireControl("study-commentary-scroll-all"))
        try attachWorkspaceSnapshot("study-\(backend)-before-cold-restore")
        coldRelaunchRemovingScenario()
        try requireControl("reader-study-surface-parallel", timeout: 90)
        try waitFor("Cold restore uses the same real document, provider and semantic anchor") {
            guard let current = try? self.activeDocument() else { return false }
            return current.backend == backend && current.session.id == saved.session.id
                && current.session.studyLayout?.activeSourceLocator?.key == fixture.later.sourceLocator
                && current.session.studyLayout?.leftGroupID == fixture.groupID
                && current.session.studyLayout?.selectedGroupIDs == [fixture.groupID]
        }
        try requireCommentary(fixture.later, pane: try requireControl("study-commentary-scroll-all"))
        capture("study-\(backend)-cold-restored-semantic-position")
    }

    @MainActor
    fileprivate func exerciseSearchEventReturn() throws {
        try demand(isPad, "Search return uses the original wide native reader")
        let fixture = try prepare("sefaria", landscape: true)
        let originalToolbar = app.toolbars.containing(.button, identifier: "reader-more-menu").firstMatch
        let search = originalToolbar.buttons.matching(NSPredicate(format: "label IN %@", ["Search", "חיפוש"])).firstMatch
        try demand(search.waitForExistence(timeout: 20) && search.isHittable, "Original in-book Search action")
        tap(search)
        let field = app.searchFields.firstMatch
        try demand(field.waitForExistence(timeout: 20) && field.isHittable, "Original in-book Search field")
        let query = normalized(fixture.first.sourceExcerpt).split(separator: " ").prefix(5).joined(separator: " ")
        field.tap(); field.typeKey("a", modifierFlags: .command); field.typeText(query + "\n")
        let prefix = "search-result-preview-toggle-" + fixture.first.sourceLocator + "|"
        let result = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", prefix)).firstMatch
        try demand(result.waitForExistence(timeout: 90) && result.isHittable,
                   "Original real Sefaria search must return the independently chosen source")
        let resultID = String(result.identifier.dropFirst("search-result-preview-toggle-".count))
        tap(result)
        tap(try requireControl("search-result-open-" + resultID, timeout: 90))
        PhoneReaderMenu.open(in: app)
        try requireControl("reader.clear_search_highlight_button")
        PhoneReaderMenu.close(in: app)
        try demand(app.staticTexts["reader-current-locator"].label == fixture.sectionLocator,
                   "Search opens the ordinary original reading section")
        try chooseMode("integrated")
        try scrollSource(fixture.later, scenario: fixture)
        try waitFor("Actual manual study scroll clears the original search event") {
            !self.control("reader.clear_search_highlight_button").exists
        }
        try chooseMode("book")
        assertReaderHasText()
        try demand(!control("reader.clear_search_highlight_button").exists, "Book recreation must not replay a stale search")
        // Move the original TextKit viewport as well. Re-entering the same
        // section must consume that fresh position even when its study graph
        // is already cached; retaining the previous study anchor would fail.
        let nativeReader = app.textViews["reader-text"]
        nativeReader.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.78))
            .press(forDuration: 0.15,
                   thenDragTo: nativeReader.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.26)),
                   withVelocity: .slow, thenHoldForDuration: 0.15)
        try demand(app.staticTexts["reader-current-locator"].label == fixture.sectionLocator,
                   "Original interior scrolling preserves the same section for cache reentry")
        try chooseMode("integrated")
        try waitFor("Reentry consumes the actual native Book viewport rather than a cached old hit") {
            guard let current = try? self.activeDocument().session.studyLayout?.activeSourceLocator?.key else { return false }
            return current.hasPrefix(fixture.backend + "|" + fixture.workKey + "|")
                && current != fixture.first.sourceLocator && current != fixture.later.sourceLocator
        }
        capture("study-sefaria-search-manual-scroll-book-return")
    }

    @MainActor
    private func coldRelaunchRemovingScenario(extra: [String] = []) {
        var arguments = app.launchArguments
        for flag in ["-smokeScenario", "-UIPreferredContentSizeCategoryName"] {
            while let index = arguments.firstIndex(of: flag) {
                arguments.remove(at: index)
                if arguments.indices.contains(index) { arguments.remove(at: index) }
            }
        }
        app.terminate()
        app.launchArguments = arguments + extra
        app.launch()
        dismissAlertsIfNeeded()
    }

    private struct AnnotationRow: Equatable {
        let id: Int64
        /// Exact stored immutable columns, including both original UTF-16
        /// ranges, canonical locator, book/content IDs and scoped record ID.
        let fields: [String: String]
        let note: String
    }

    @MainActor
    private func withAnnotationDatabase<T>(_ operation: (OpaquePointer) throws -> T) throws -> T {
        let sidecar = try workspaceSidecarURL()
        let container = (0..<6).reduce(sidecar) { value, _ in value.deletingLastPathComponent() }
        try demand(container.deletingLastPathComponent().standardizedFileURL == workspaceContainerParent().standardizedFileURL
                   && container.resolvingSymlinksInPath().standardizedFileURL == container.standardizedFileURL,
                   "Observe only the existing UUID-bound installed application container")
        let metadata = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf:
            container.appendingPathComponent(".com.apple.mobile_container_manager.metadata.plist")), format: nil) as? [String: Any])
        try demand(metadata["MCMMetadataIdentifier"] as? String == "com.davidpovarsky.chavrusatext",
                   "The annotation observer must use the actual native application")
        let preferences = container.appendingPathComponent("Library/Preferences/com.davidpovarsky.chavrusatext.plist")
        if FileManager.default.fileExists(atPath: preferences.path) {
            let values = try XCTUnwrap(PropertyListSerialization.propertyList(from: Data(contentsOf: preferences), format: nil) as? [String: Any])
            try demand(values["annotations_FolderPath"] == nil && !(values["use_icloud_for_annotations"] as? Bool ?? false),
                       "These owned-simulator cases require the ordinary local store; do not replace a selected folder or cloud store")
        }
        let databaseURL = container.appendingPathComponent("Library/Application Support/Maktabah-Debug/Annotations.sqlite")
        try demand(databaseURL.resolvingSymlinksInPath().standardizedFileURL == databaseURL.standardizedFileURL,
                   "Read the original annotation database without a symlink substitution")
        var connection: OpaquePointer?
        let status = sqlite3_open_v2(databaseURL.path, &connection, SQLITE_OPEN_READONLY | SQLITE_OPEN_FULLMUTEX, nil)
        defer { if let connection { sqlite3_close(connection) } }
        try demand(status == SQLITE_OK, "Open the existing annotation database read-only")
        let database = try XCTUnwrap(connection)
        try demand(sqlite3_db_readonly(database, "main") == 1, "No acceptance helper may write the annotation store")
        return try operation(database)
    }

    @MainActor
    private func annotationStats() throws -> (count: Int64, maximumID: Int64) {
        try withAnnotationDatabase { database in
            var statement: OpaquePointer?
            defer { if let statement { sqlite3_finalize(statement) } }
            try demand(sqlite3_prepare_v2(database, "SELECT count(*), COALESCE(max(id), 0) FROM annotations", -1, &statement, nil) == SQLITE_OK,
                       "Read the ordinary annotation baseline")
            let query = try XCTUnwrap(statement)
            try demand(sqlite3_step(query) == SQLITE_ROW, "Actual annotation baseline exists")
            let result = (sqlite3_column_int64(query, 0), sqlite3_column_int64(query, 1))
            try demand(sqlite3_step(query) == SQLITE_DONE, "Exactly one annotation baseline")
            return result
        }
    }

    @MainActor
    private func annotationRows(after minimum: Int64, exactID: Int64? = nil) throws -> [AnnotationRow] {
        try withAnnotationDatabase { database in
            let names = ["bkId", "contentId", "startIndex", "length", "startIndexDiac", "lengthDiac",
                         "color", "type", "createdAt", "context", "part", "page", "ckRecordId", "backendLocator"]
            let columns = (["id", "COALESCE(note, '')"] + names).joined(separator: ", ")
            let predicate = exactID == nil ? "id > ? ORDER BY id LIMIT 33" : "id = ? LIMIT 2"
            var statement: OpaquePointer?
            defer { if let statement { sqlite3_finalize(statement) } }
            try demand(sqlite3_prepare_v2(database, "SELECT \(columns) FROM annotations WHERE \(predicate)", -1, &statement, nil) == SQLITE_OK,
                       "Read original annotation identities and UTF-16 ranges")
            let query = try XCTUnwrap(statement)
            try demand(sqlite3_bind_int64(query, 1, exactID ?? minimum) == SQLITE_OK, "Bind observed annotation identity")
            var rows: [AnnotationRow] = []
            while true {
                let step = sqlite3_step(query)
                if step == SQLITE_DONE { break }
                try demand(step == SQLITE_ROW, "Complete actual annotation observation")
                @MainActor func column(_ index: Int32) throws -> String {
                    try demand(sqlite3_column_type(query, index) != SQLITE_NULL && sqlite3_column_bytes(query, index) <= 2_200_000,
                               "New annotation columns must be present and bounded")
                    return String(cString: try XCTUnwrap(sqlite3_column_text(query, index)))
                }
                var fields: [String: String] = [:]
                for (index, name) in names.enumerated() { fields[name] = try column(Int32(index + 2)) }
                rows.append(AnnotationRow(id: sqlite3_column_int64(query, 0), fields: fields, note: try column(1)))
            }
            try demand(rows.count <= (exactID == nil ? 32 : 1), "Bounded, unambiguous annotation observation")
            return rows
        }
    }

    private func annotationQuotation(_ value: String) -> String {
        // Original TextKit may add directional controls; neither those nor the
        // user's mark display preference changes the selected source identity.
        let controls: Set<UInt32> = [0x061c, 0x200e, 0x200f, 0x202a, 0x202b, 0x202c, 0x202d, 0x202e, 0x2066, 0x2067, 0x2068, 0x2069]
        return normalized(String(String.UnicodeScalarView(value.unicodeScalars.filter { !controls.contains($0.value) })))
    }

    @MainActor
    private func originalAnnotationMenu(_ labels: [String]) throws -> XCUIElement {
        let predicate = NSPredicate(format: "label IN %@", labels)
        func candidates() -> [XCUIElement] {
            let items = app.menuItems.matching(predicate).allElementsBoundByIndex.filter { visible($0) && $0.isHittable }
            return items.isEmpty ? app.buttons.matching(predicate).allElementsBoundByIndex.filter { visible($0) && $0.isHittable } : items
        }
        try waitFor("One original native selection/menu action: " + labels.joined(separator: "/"), timeout: 20) { candidates().count == 1 }
        return try XCTUnwrap(candidates().first)
    }

    @MainActor
    private func studyParagraph(_ locator: String, plain: String) throws -> XCUIElement {
        try waitFor("One actual full study paragraph for annotation") {
            let matches = self.textElements(locator)
            return matches.count == 1 && self.visible(matches[0]) && matches[0].isHittable
        }
        let text = try XCTUnwrap(textElements(locator).first)
        try demand(annotationQuotation(text.value as? String ?? "") == annotationQuotation(plain),
                   "The native selection must cover the independently observed entire source paragraph")
        try demand(text.identifier.hasPrefix("reader-study-text-" + locator + "|fragment:0:"),
                   "Use the actual first complete document slice, with canonical fragment identity")
        return text
    }

    @MainActor
    private func saveOriginalQuickNote(_ note: String, row: AnnotationRow) throws -> AnnotationRow {
        let field = try requireControl("annotation-note-text")
        try demand(field.isHittable, "Original annotation note field is editable")
        field.tap(); field.typeKey("a", modifierFlags: .command); field.typeText(note)
        try waitFor("Actual original note editor received the complete text") { field.value as? String == note }
        let save = try requireControl("annotation-save-toolbar")
        try demand(save.isEnabled, "Plain original note Save must be enabled")
        tap(save)
        try waitFor("Original note sheet saved and closed") { !self.control("annotation-note-text").exists }
        return try requireAnnotation(row, note: note, stage: "quick-note-saved")
    }

    @MainActor
    private func requireAnnotation(_ before: AnnotationRow, note: String, stage: String) throws -> AnnotationRow {
        try waitFor("The same original annotation row contains the saved note") {
            (try? self.annotationRows(after: 0, exactID: before.id).first?.note) == note
        }
        let after = try XCTUnwrap(annotationRows(after: 0, exactID: before.id).first)
        try demand(after.id == before.id && after.fields == before.fields && after.note == note,
                   "Editing preserves canonical book, content, locator, scope and both original UTF-16 ranges")
        let bytes = try JSONSerialization.data(withJSONObject: [
            "stage": stage, "id": after.id, "fields": after.fields, "note": after.note,
            "sqlite_open_mode": "read-only", "qualification_mode": false
        ], options: [.sortedKeys])
        let attachment = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.json")
        attachment.name = "study-annotation-\(stage)-\(after.id)"; attachment.lifetime = .keepAlways; add(attachment)
        return after
    }

    @MainActor
    private func createStudyAnnotation(locator: String, plain: String, note: String) throws -> AnnotationRow {
        let baseline = try annotationStats()
        let text = try studyParagraph(locator, plain: plain)
        text.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1)
        tap(try originalAnnotationMenu(["Select All", "בחר הכל", "בחר הכול"]))
        tap(try originalAnnotationMenu(["Annotation", "הערה"]))
        tap(try originalAnnotationMenu(["Underline", "קו תחתון"]))
        try waitFor("One genuine study selection creates one original annotation") {
            (try? self.annotationRows(after: baseline.maximumID).count) == 1
        }
        let row = try XCTUnwrap(annotationRows(after: baseline.maximumID).first)
        let storedLocator = try JSONDecoder().decode(StudyLayoutWorkspace.Locator.self, from:
            Data(try XCTUnwrap(row.fields["backendLocator"]).utf8))
        try demand(storedLocator.key == locator && row.fields["type"] == "1" && row.note.isEmpty,
                   "Native Underline creates the selected provider's exact canonical annotation")
        try demand(annotationQuotation(row.fields["context"] ?? "") == annotationQuotation(plain)
                   && (Int(row.fields["length"] ?? "") ?? 0) > 0
                   && (Int(row.fields["lengthDiac"] ?? "") ?? 0) > 0
                   && (Int(row.fields["startIndex"] ?? "") ?? -1) >= 0
                   && (Int(row.fields["startIndexDiac"] ?? "") ?? -1) >= 0,
                   "Actual original selection stores the full independent quotation and valid UTF-16 ranges")
        try demand(try annotationStats().count == baseline.count + 1, "No duplicate annotation is inserted")
        // Reopen through the new renderer's own annotation callback, not a
        // test-created editor or a database mutation.
        let annotated = try studyParagraph(locator, plain: plain)
        annotated.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).press(forDuration: 1)
        tap(try originalAnnotationMenu(["Annotation", "הערה"]))
        tap(try originalAnnotationMenu(["Edit Note", "ערוך הערה"]))
        return try saveOriginalQuickNote(note, row: row)
    }

    @MainActor
    private func openOriginalAnnotations(row: AnnotationRow) throws {
        try openOriginalMoreMenu()
        tap(try originalAnnotationMenu(["Annotations", "הערות"]))
        let list = try requireControl("original-book-annotations-list")
        try waitFor("The original current-book annotation list has loaded") { list.value as? String == "loaded" }
        let search = app.searchFields.firstMatch
        try demand(search.exists && search.isHittable, "Use the original annotation list search")
        search.tap(); search.typeKey("a", modifierFlags: .command); search.typeText(row.note)
        _ = try requireControl("original-book-annotation-\(row.id)")
    }

    @MainActor
    private func editOriginalAnnotation(_ row: AnnotationRow) throws {
        let item = try requireControl("original-book-annotation-\(row.id)")
        try demand(item.isHittable, "The exact saved annotation is visible in its actual book")
        item.press(forDuration: 1)
        tap(try requireControl("original-book-annotation-edit-\(row.id)"))
        let note = try requireControl("annotation-note-text")
        try demand(note.value as? String == row.note, "Original editor opens this same saved annotation")
    }

    @MainActor
    private func closeOriginalAnnotations() throws {
        let bars = app.navigationBars.matching(NSPredicate(format: "identifier IN %@ OR label IN %@",
            ["Annotations", "הערות"], ["Annotations", "הערות"]))
        let closes = bars.buttons.matching(NSPredicate(format: "label IN %@", ["Close", "סגור", "סגירה"]))
        try waitFor("Original annotations Close is uniquely available") {
            closes.allElementsBoundByIndex.filter { self.visible($0) && $0.isHittable }.count == 1
        }
        tap(try XCTUnwrap(closes.allElementsBoundByIndex.first { visible($0) && $0.isHittable }))
        try waitFor("Original annotation list closed") { !self.control("original-book-annotations-list").exists }
    }

    @MainActor
    private func deleteOriginalAnnotation(_ row: AnnotationRow) throws {
        try editOriginalAnnotation(row)
        tap(try requireControl("annotation-delete"))
        try waitFor("Original annotation Delete removes only the selected stored row") {
            (try? self.annotationRows(after: 0, exactID: row.id).isEmpty) == true
                && !self.control("annotation-note-text").exists
                && !self.control("original-book-annotation-\(row.id)").exists
        }
        try demand(!control("original-book-annotation-\(row.id)").exists, "The deleted original row leaves its book list")
    }

    @MainActor
    private func verifyNativeAnnotationBody(_ row: AnnotationRow, uuid: UUID) throws {
        try withAnnotationDatabase { database in
            let sql = """
                SELECT h.revision, v.payload_digest, v.payload_base64
                FROM otzaria_annotation_exchange_heads AS h
                JOIN otzaria_annotation_exchange_versions AS v
                  ON v.namespace=h.namespace AND v.annotation_uuid=h.annotation_uuid AND v.revision=h.revision
                WHERE h.namespace='otzaria.local.annotation' AND lower(h.annotation_uuid)=lower(?)
                """
            var statement: OpaquePointer?
            defer { if let statement { sqlite3_finalize(statement) } }
            try demand(sqlite3_prepare_v2(database, sql, -1, &statement, nil) == SQLITE_OK, "Observe the original editor's real saved native body")
            let query = try XCTUnwrap(statement)
            let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
            try demand(sqlite3_bind_text(query, 1, uuid.uuidString, -1, transient) == SQLITE_OK
                       && sqlite3_step(query) == SQLITE_ROW && sqlite3_column_int64(query, 0) > 0,
                       "The original editor saves under this exact study annotation UUID")
            try demand(sqlite3_column_bytes(query, 2) <= 2_200_000, "Bounded actual native body observation")
            let sha = String(cString: try XCTUnwrap(sqlite3_column_text(query, 1)))
            let encoded = String(cString: try XCTUnwrap(sqlite3_column_text(query, 2)))
            try demand(sqlite3_step(query) == SQLITE_DONE, "One original native head for the scoped annotation")
            let bytes = try XCTUnwrap(Data(base64Encoded: encoded))
            try demand(bytes.base64EncodedString() == encoded && digest(bytes) == sha, "Original native envelope matches its stored digest")
            let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: bytes) as? [String: Any])
            let rich = try XCTUnwrap(payload["richBody"] as? [String: Any])
            let body = try XCTUnwrap(Data(base64Encoded: try XCTUnwrap(rich["bytesBase64"] as? String)))
            try demand(payload["schemaVersion"] as? Int == 1 && payload["namespace"] as? String == "otzaria.local.annotation"
                       && UUID(uuidString: payload["annotationUUID"] as? String ?? "") == uuid
                       && payload["deletionState"] as? String == "active" && payload["textPreview"] as? String == row.note
                       && rich["format"] as? String == "anytype.native-protobuf-archive" && rich["formatVersion"] as? Int == 1
                       && body.count > 16 && body.prefix(8) == Data([0x41, 0x54, 0x4f, 0x53, 0x4e, 0x41, 0x50, 0]),
                       "A real original native document, same canonical UUID and note, is durably committed")
            let attachment = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.json")
            attachment.name = "study-annotation-original-native-envelope-\(row.id)"; attachment.lifetime = .keepAlways; add(attachment)
        }
    }

    @MainActor
    private func editOriginalNativeBody(_ row: AnnotationRow, uuid: UUID, note: String) throws -> AnnotationRow {
        try editOriginalAnnotation(row)
        let entry = try requireControl("annotation-expanded-editor-open")
        try waitFor("Ordinary original native editor entry is available", timeout: 60) { entry.isEnabled }
        tap(entry)
        let host = try requireControl("annotation-expanded-editor-host", timeout: 120)
        let save = try requireControl("annotation-expanded-editor-save", timeout: 120)
        try waitFor("Original native editor has its actual saved note body", timeout: 120) {
            save.isEnabled && host.textViews.matching(NSPredicate(format: "value == %@", row.note)).count == 1
        }
        let body = host.textViews.matching(NSPredicate(format: "value == %@", row.note)).firstMatch
        try demand(body.isHittable && body.identifier != "annotation-note-text" && body.identifier != "reader-text",
                   "Edit the actual original native document body")
        body.tap(); body.typeKey("a", modifierFlags: .command); body.typeText(note)
        try waitFor("Original native UITextView contains the complete edited note") {
            host.textViews.matching(NSPredicate(format: "value == %@", note)).count == 1
        }
        tap(save)
        try waitFor("Original native save completed", timeout: 120) { !self.control("annotation-expanded-editor-save").exists }
        let saved = try requireAnnotation(row, note: note, stage: "original-native-body-saved")
        try verifyNativeAnnotationBody(saved, uuid: uuid)
        tap(try requireControl("annotation-expanded-editor-close"))
        try waitFor("Original native editor closed back to annotations") { !self.control("annotation-note-text").exists }
        return saved
    }

    @MainActor
    fileprivate func exerciseAnnotations(_ backend: String) throws {
        try demand(isPad, "Study annotation acceptance requires the actual wide iPad")
        let fixture = try prepare(backend, landscape: true)
        let anchor = fixture.first
        let sourceDocument = try XCTUnwrap(anchor.sourceText, "Independent full canonical source text is required")
        let targetDocument = try XCTUnwrap(anchor.targetText, "Independent full canonical commentary text is required")
        let sourcePlain = try XCTUnwrap(anchor.sourcePlainText, "Independent source quotation is required")
        let targetPlain = try XCTUnwrap(anchor.targetPlainText, "Independent commentary quotation is required")
        try demand(!sourceDocument.isEmpty && sourceDocument.utf16.count <= 1_200
                   && !targetDocument.isEmpty && targetDocument.utf16.count <= 1_200
                   && annotationQuotation(sourceDocument) == annotationQuotation(sourcePlain)
                   && annotationQuotation(targetDocument) == annotationQuotation(targetPlain),
                   "Choose independently sealed complete paragraphs for deterministic real Select All")
        let original = try activeDocument()
        let originalContent = try XCTUnwrap(original.session.contentId, "The real source reading unit must be durably identified")
        let baseline = try annotationStats()
        let token = "study-" + backend + "-" + UUID().uuidString
        try chooseMode("integrated"); try selectCommentary(fixture); try focus(anchor, scenario: fixture)
        try requireCommentary(anchor)
        var source = try createStudyAnnotation(locator: anchor.sourceLocator, plain: sourcePlain, note: token + " source")
        try demand(source.fields["bkId"] == String(original.session.bookId)
                   && source.fields["contentId"] == String(originalContent)
                   && UUID(uuidString: source.fields["ckRecordId"] ?? "") != nil,
                   "Source selection reuses the original current book, reading unit and annotation identity")
        var target = try createStudyAnnotation(locator: anchor.targetLocator, plain: targetPlain, note: token + " commentary")
        let scope = "study.segment.v1." + digest(Data(targetDocument.utf8)) + "."
        let record = try XCTUnwrap(target.fields["ckRecordId"])
        try demand(record.hasPrefix(scope), "Commentary annotation scope binds the exact independent canonical document bytes")
        let targetUUID = try XCTUnwrap(UUID(uuidString: String(record.dropFirst(scope.count))))
        try demand(source.id != target.id && source.fields["bkId"] != target.fields["bkId"]
                   && (try annotationStats().count) == baseline.count + 2,
                   "Source and commentary create exactly two distinct original records")
        coldRelaunchRemovingScenario()
        try requireControl("reader-study-surface-integrated", timeout: 90)
        try demand(try activeDocument().session.id == original.session.id, "Cold relaunch restores the original study document")
        source = try requireAnnotation(source, note: source.note, stage: "source-cold-persisted")
        target = try requireAnnotation(target, note: target.note, stage: "commentary-cold-persisted")

        try chooseMode("book"); assertReaderHasText()
        try openOriginalAnnotations(row: source); try editOriginalAnnotation(source)
        source = try saveOriginalQuickNote(token + " source edited", row: source)
        // Search on a stable prefix so changing a note never hides its row.
        let search = app.searchFields.firstMatch
        search.tap(); search.typeKey("a", modifierFlags: .command); search.typeText(token)
        try deleteOriginalAnnotation(source)
        try closeOriginalAnnotations()
        try chooseMode("integrated"); try focus(anchor, scenario: fixture); try requireCommentary(anchor)
        let linked = try requireControl("study-commentary-" + anchor.targetLocator)
        let references = linked.buttons.allElementsBoundByIndex.filter { visible($0) && $0.isHittable }
        try demand(references.count == 1, "One actual commentary reference opens its original reader")
        tap(try XCTUnwrap(references.first))
        try waitFor("Original commentary reference opens the correct real provider/work", timeout: 90) {
            self.app.staticTexts["reader-current-locator"].label.hasPrefix(fixture.groupID + "|")
        }
        try chooseMode("book"); assertReaderHasText()
        let targetTab = try activeDocument()
        try demand(targetTab.backend == backend && targetTab.session.id != original.session.id
                   && target.fields["bkId"] == String(targetTab.session.bookId)
                   && annotationQuotation(app.textViews["reader-text"].value as? String ?? "").contains(annotationQuotation(targetPlain)),
                   "The same commentary annotation belongs to the actual original target book and text")
        try openOriginalAnnotations(row: target); try editOriginalAnnotation(target)
        target = try saveOriginalQuickNote(token + " commentary edited", row: target)
        let targetSearch = app.searchFields.firstMatch
        targetSearch.tap(); targetSearch.typeKey("a", modifierFlags: .command); targetSearch.typeText(token)
        target = try editOriginalNativeBody(target, uuid: targetUUID, note: token + " original native body")
        try editOriginalAnnotation(target)
        try demand(!control("annotation-save-toolbar").isEnabled,
                   "Original rich body cannot be overwritten by the secondary plain preview")
        tap(try requireControl("annotation-cancel-toolbar"))
        try deleteOriginalAnnotation(target)
        try closeOriginalAnnotations()
        try demand(try annotationStats().count == baseline.count
                   && annotationRows(after: 0, exactID: source.id).isEmpty
                   && annotationRows(after: 0, exactID: target.id).isEmpty,
                   "Original deletion removes these two test-created annotations without retaining duplicate records")
        capture("study-\(backend)-source-commentary-original-annotations-completed")
    }

    @MainActor
    private func observedExtendedReaderTextModes(_ picker: XCUIElement) -> [String] {
        // Original ViewOptionsView titles; the current string catalog has no
        // translated override for these three keys. Prefer the native selected
        // value over descendants that might also describe unselected options.
        let labels = ["source": "Source", "translation": "Translation", "both": "Both"]
        for observations in [[picker.value as? String ?? ""], [picker.label], picker.staticTexts.allElementsBoundByIndex.map(\.label)] {
            let modes = labels.keys.filter { key in
                guard let title = labels[key] else { return false }
                return observations.contains { $0 == title || $0.components(separatedBy: ", ").contains(title) }
            }
            if !modes.isEmpty { return modes }
        }
        return labels.keys.filter { key in
            picker.descendants(matching: .any).matching(identifier: "reader-text-mode-" + key).firstMatch.exists
        }
    }

    @MainActor
    private func changeExtendedReaderTextMode(_ mode: String, remembering: (String) -> Void = { _ in }) throws {
        try demand(["source", "translation", "both"].contains(mode), "Only original supported reader text modes are requested")
        try openOriginalMoreMenu()
        tap(try requireControl("reader-text-options"))
        for _ in 0..<12 {
            if control("reader-text-mode").exists && control("reader-text-mode").isHittable { break }
            let popover = app.popovers.firstMatch
            try demand(popover.waitForExistence(timeout: 10), "The original View Options popover owns text mode selection")
            popover.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
                .press(forDuration: 0.15, thenDragTo: popover.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3)),
                       withVelocity: .slow, thenHoldForDuration: 0.15)
        }
        let picker = try requireControl("reader-text-mode")
        try demand(picker.isHittable, "The original text-mode picker is physically reachable")
        let observedModes = observedExtendedReaderTextModes(picker)
        try demand(observedModes.count == 1, "Observe the actual original selected mode before changing its persisted preference")
        let previous = try XCTUnwrap(observedModes.first)
        remembering(previous) // Register restoration before the native mutation.
        if previous != mode {
            tap(picker)
            tap(try requireControl("reader-text-mode-" + mode))
        }
        try waitFor("The original picker reports the requested text mode") {
            self.observedExtendedReaderTextModes(self.control("reader-text-mode")) == [mode]
        }
        tap(try requireControl("reader-options-close"))
        try waitFor("Original View Options closed after the real text-mode choice") {
            !self.control("reader-options-close").exists
        }
    }

    @MainActor
    private func restoreExtendedReaderTextMode(_ mode: String) throws {
        // Ordinary failure cleanup uses only the same original UI dismissal
        // actions. It never writes a preference or annotation database directly.
        for identifier in ["annotation-cancel-toolbar", "torah-inspector-close", "reader-options-close"] {
            let button = control(identifier)
            if visible(button) && button.isHittable { tap(button) }
        }
        if control("original-book-annotations-list").exists { try closeOriginalAnnotations() }
        try changeExtendedReaderTextMode(mode)
    }

    @MainActor
    private func extendedNavigation(_ navigation: StudyLayoutOracle.ExtendedNavigation?,
                                    fixture: StudyLayoutOracle.Scenario,
                                    originalOrder: [String]) throws -> StudyLayoutOracle.ExtendedNavigation {
        let destination = navigation ?? .init(bookTitle: fixture.bookTitle, workKey: fixture.workKey,
            sectionLocator: fixture.sectionLocator, tocPath: fixture.tocPath,
            groupID: fixture.groupID, groupTitle: fixture.groupTitle, sectionSourceLocators: originalOrder)
        let prefix = fixture.backend + "|" + destination.workKey + "|"
        try demand(!destination.bookTitle.isEmpty && !destination.groupTitle.isEmpty
                   && destination.sectionLocator.hasPrefix(prefix)
                   && destination.groupID.hasPrefix(fixture.backend + "|")
                   && destination.groupID != fixture.backend + "|" + destination.workKey
                   && !destination.sectionSourceLocators.isEmpty
                   && Set(destination.sectionSourceLocators).count == destination.sectionSourceLocators.count
                   && destination.sectionSourceLocators.allSatisfy { $0.hasPrefix(prefix) },
                   "Extended navigation retains a complete, distinct, independently ordered real provider section")
        if app.staticTexts["reader-current-locator"].label != destination.sectionLocator {
            try chooseMode("book")
            try openBook(title: destination.bookTitle, work: destination.workKey, backend: fixture.backend)
            try chooseMode("book")
            if fixture.backend == "otzaria" {
                try openOriginalMoreMenu()
                tap(try requireControl("reader-display-unit-menu"))
                tap(try requireControl("reader-display-unit-chapter"))
            }
            try chooseTOC(destination.tocPath)
            hideOriginalSidebarIfPresented()
            try waitFor("Original UI navigates to the independently retained extended reading section", timeout: 90) {
                self.app.staticTexts["reader-current-locator"].label == destination.sectionLocator
            }
            assertReaderHasText()
        }
        return destination
    }

    @MainActor
    private func selectExtendedGroups(_ groups: [String]) throws {
        tap(try requireControl("study-commentary-selection"))
        let clear = app.buttons.matching(NSPredicate(format: "label IN %@", ["Clear Selection", "ניקוי הבחירה"])).firstMatch
        try demand(clear.waitForExistence(timeout: 40) && clear.isHittable, "Original menu exposes the actual section relationship groups")
        tap(clear)
        for group in groups {
            tap(try requireControl("study-commentary-selection"))
            tap(try requireControl("study-commentary-choice-" + group))
        }
        try waitFor("All independently retained real groups are durably selected in order") {
            (try? self.activeDocument().session.studyLayout?.selectedGroupIDs) == groups
        }
    }

    @MainActor
    private func pickExtendedPane(_ side: String, group: String, title: String) throws {
        tap(try requireControl("study-pane-commentary-" + side))
        let choices = app.buttons.matching(NSPredicate(format: "label == %@", title))
        try waitFor("One real selected commentary is available in the original native pane picker") {
            choices.allElementsBoundByIndex.filter { self.visible($0) && $0.isHittable }.count == 1
        }
        tap(try XCTUnwrap(choices.allElementsBoundByIndex.first { visible($0) && $0.isHittable }))
        try waitFor("The native pane choice persists its provider-qualified identity") {
            guard let preferences = try? self.activeDocument().session.studyLayout else { return false }
            return side == "right" ? preferences.rightGroupID == group : preferences.leftGroupID == group
        }
    }

    /// The extended cases use the provider's complete independently ordered
    /// section identities to choose a real gesture direction. Repeated pulls at
    /// a guessed edge must never stand in for finding the requested paragraph.
    @MainActor
    private func focusExtendedSource(locator: String, excerpt: String, ordered: [String], section: String) throws {
        let destination = try XCTUnwrap(ordered.firstIndex(of: locator))
        let pane = try requireControl("study-source-scroll")
        try waitFor("The actual source viewport has materialized its original provider text", timeout: 90) {
            pane.textViews.allElementsBoundByIndex.contains { element in
                guard self.visible(element), element.frame.intersects(pane.frame),
                      element.identifier.hasPrefix("reader-study-text-") else { return false }
                let identity = String(element.identifier.dropFirst("reader-study-text-".count))
                    .components(separatedBy: "|fragment:")[0]
                return ordered.contains(identity)
            }
        }
        var found: XCUIElement?
        for _ in 0..<max(40, min(400, ordered.count * 2)) {
            let matches = textElements(locator, in: pane).filter {
                visible($0) && $0.isHittable && $0.frame.intersects(pane.frame)
                    && normalized($0.value as? String ?? "").contains(normalized(excerpt))
            }
            if !matches.isEmpty {
                try demand(matches.count == 1, "One visible independently identified source paragraph")
                found = matches[0]; break
            }
            let visiblePositions = pane.textViews.allElementsBoundByIndex.compactMap { element -> Int? in
                guard visible(element), element.frame.intersects(pane.frame),
                      element.identifier.hasPrefix("reader-study-text-") else { return nil }
                let identity = String(element.identifier.dropFirst("reader-study-text-".count))
                    .components(separatedBy: "|fragment:")[0]
                return ordered.firstIndex(of: identity)
            }
            let current = try XCTUnwrap(visiblePositions.min(), "Actual source viewport exposes a provider-qualified paragraph")
            let forward = destination >= current
            let start = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: forward ? 0.72 : 0.28))
            let end = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: forward ? 0.28 : 0.72))
            start.press(forDuration: 0.15, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
            try demand(app.staticTexts["reader-current-locator"].label == section,
                       "Boundary observation stays in the independently named original reading section")
        }
        let source = try XCTUnwrap(found, "Real section boundary or dense source must be reachable: " + locator)
        let shown = source.frame.intersection(pane.frame).intersection(app.windows.firstMatch.frame)
        try demand(!shown.isNull && shown.height > 8, "The actual source selection is inside its viewport")
        source.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
            .withOffset(CGVector(dx: shown.midX - source.frame.minX, dy: shown.midY - source.frame.minY)).tap()
        let inspector = try requireControl("torah-inspector-panel")
        let selected = inspector.descendants(matching: .any).matching(identifier: "torah-inspector-selected-segment").firstMatch
        try demand(selected.waitForExistence(timeout: 30), "Original Inspector receives the actual extended source selection")
        let observed = ([selected.label, selected.value as? String ?? ""]
            + selected.staticTexts.allElementsBoundByIndex.map(\.label)
            + selected.textViews.allElementsBoundByIndex.compactMap { $0.value as? String }).joined(separator: " ")
        try demand(normalized(observed).contains(normalized(excerpt)), "The original Inspector quotes the independent source")
        tap(try requireControl("torah-inspector-close"))
        try waitFor("Extended source selection persists its exact canonical anchor") {
            !self.control("torah-inspector-panel").exists
                && (try? self.activeDocument().session.studyLayout?.activeSourceLocator?.key) == locator
        }
    }

    @MainActor
    private func seekExtendedTarget(locator: String, excerpt: String, pane: XCUIElement,
                                    requireBottom: Bool = false, requireLaterFragment: Bool = false) throws -> XCUIElement {
        var searchForward = true, reversedAtBoundary = false
        var previousViewport: [String] = []
        var unchangedViewports = 0
        for _ in 0..<320 {
            // Only wait for targets in the materialized viewport. An offscreen
            // LazyVStack row may not have instantiated its hydration task yet.
            try waitFor("Visible original commentary hydration finishes before the next real gesture", timeout: 90) {
                pane.progressIndicators.allElementsBoundByIndex.allSatisfy {
                    !self.visible($0) || !$0.frame.intersects(pane.frame)
                }
            }
            try demand(!pane.descendants(matching: .any).matching(identifier: "study-commentary-error").firstMatch.exists,
                       "A genuine target loading error must not be mistaken for an unmaterialized lazy row")
            let candidates = textElements(locator, in: pane).filter {
                normalized($0.value as? String ?? "").contains(normalized(excerpt))
            }
            if candidates.isEmpty {
                let rows = pane.descendants(matching: .any).matching(NSPredicate(
                    format: "identifier BEGINSWITH %@", "study-commentary-row-")).allElementsBoundByIndex
                let viewport = rows.filter { visible($0) && $0.frame.intersects(pane.frame) }.map {
                    "\($0.identifier):\(Int($0.frame.minY.rounded())):\(Int($0.frame.maxY.rounded()))"
                }.sorted()
                unchangedViewports = !viewport.isEmpty && viewport == previousViewport ? unchangedViewports + 1 : 0
                previousViewport = viewport
                if unchangedViewports >= 2 {
                    try demand(!reversedAtBoundary,
                               "Both genuine commentary scroll boundaries were reached without the independent target")
                    searchForward = false; reversedAtBoundary = true
                    unchangedViewports = 0; previousViewport = []
                }
                let start = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: searchForward ? 0.72 : 0.28))
                let end = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: searchForward ? 0.28 : 0.72))
                start.press(forDuration: 0.15, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
                continue
            }
            try demand(candidates.count == 1, "The independent quotation identifies exactly one native target fragment")
            let target = try XCTUnwrap(candidates.first)
            if requireLaterFragment {
                try demand(try extendedFragmentRange(target, locator: locator).location > 0,
                           "Long-text selection must execute in a real later fragment")
            }
            let shown = target.frame.intersection(pane.frame).intersection(app.windows.firstMatch.frame)
            if !shown.isNull, shown.height > 8, target.isHittable,
               !requireBottom || (target.frame.maxY <= pane.frame.maxY - 2 && target.frame.maxY > pane.frame.minY + 8) {
                return target
            }
            let distance = requireBottom ? target.frame.maxY - (pane.frame.maxY - 12)
                : (target.frame.minY >= pane.frame.maxY ? target.frame.minY - (pane.frame.minY + 12)
                    : target.frame.maxY <= pane.frame.minY ? target.frame.maxY - (pane.frame.maxY - 12)
                    : target.frame.midY - pane.frame.midY)
            let movement = min(pane.frame.height * 0.4, max(-pane.frame.height * 0.4, distance))
            let start = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.15, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -movement)),
                        withVelocity: .slow, thenHoldForDuration: 0.15)
        }
        XCTFail("The real final target/fragment did not become physically visible: " + locator)
        throw Rejected()
    }

    @MainActor
    private func extendedFragmentRange(_ text: XCUIElement, locator: String) throws -> NSRange {
        let prefix = "reader-study-text-" + locator + "|fragment:"
        try demand(text.identifier.hasPrefix(prefix), "Use the native fragment's canonical provider-qualified identity")
        let parts = text.identifier.dropFirst(prefix.count).split(separator: ":", omittingEmptySubsequences: false)
        try demand(parts.count == 2, "Actual fragment identity has exact UTF-16 start and length")
        let start = try XCTUnwrap(Int(parts[0])), length = try XCTUnwrap(Int(parts[1]))
        try demand(start >= 0 && length > 0 && start <= Int.max - length, "Native fragment range is bounded")
        return NSRange(location: start, length: length)
    }

    @MainActor
    private func pressExtendedText(_ text: XCUIElement, in pane: XCUIElement) throws {
        let shown = text.frame.intersection(pane.frame).intersection(app.windows.firstMatch.frame)
        try demand(!shown.isNull && shown.height > 8 && shown.width > 8 && text.isHittable,
                   "Native selection uses the visible part of the real long paragraph")
        text.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
            .withOffset(CGVector(dx: shown.midX - text.frame.minX, dy: shown.midY - text.frame.minY)).press(forDuration: 1)
    }

    @MainActor
    private func createExtendedAnnotation(locator: String, document: String, quote: String,
                                          text: XCUIElement, pane: XCUIElement, note: String) throws -> AnnotationRow {
        let canonical = document as NSString
        let quoteRange = canonical.range(of: quote, options: .literal)
        try demand(quoteRange.location != NSNotFound && quoteRange.length >= 10,
                   "The selected phrase occurs in the independently retained canonical document")
        let remainder = NSRange(location: NSMaxRange(quoteRange), length: canonical.length - NSMaxRange(quoteRange))
        try demand(canonical.range(of: quote, options: .literal, range: remainder).location == NSNotFound,
                   "The original provider phrase is unique; no guessed occurrence offset")
        let fragment = try extendedFragmentRange(text, locator: locator)
        try demand(fragment.location > 0 && NSMaxRange(fragment) <= canonical.length
                   && NSIntersectionRange(fragment, quoteRange) == quoteRange,
                   "A genuine nonzero document fragment contains the independently located phrase")
        try demand(annotationQuotation(text.value as? String ?? "") == annotationQuotation(canonical.substring(with: fragment)),
                   "The actual later fragment has the exact canonical source bytes after native display normalization")
        let baseline = try annotationStats()
        try pressExtendedText(text, in: pane)
        tap(try originalAnnotationMenu(["Select All", "בחר הכל", "בחר הכול"]))
        tap(try originalAnnotationMenu(["Annotation", "הערה"]))
        tap(try originalAnnotationMenu(["Underline", "קו תחתון"]))
        try waitFor("One original annotation is created from the real later-fragment selection") {
            (try? self.annotationRows(after: baseline.maximumID).count) == 1
        }
        let row = try XCTUnwrap(annotationRows(after: baseline.maximumID).first)
        let storedLocator = try JSONDecoder().decode(StudyLayoutWorkspace.Locator.self,
            from: Data(try XCTUnwrap(row.fields["backendLocator"]).utf8))
        let start = try XCTUnwrap(Int(row.fields["startIndexDiac"] ?? ""))
        let length = try XCTUnwrap(Int(row.fields["lengthDiac"] ?? ""))
        try demand(start > 0 && length > 0 && start <= canonical.length && length <= canonical.length - start,
                   "Native persistence retains a valid nonzero full-document UTF-16 selection")
        let stored = NSRange(location: start, length: length)
        let scope = "study.segment.v1." + digest(Data(document.utf8)) + "."
        let record = try XCTUnwrap(row.fields["ckRecordId"])
        try demand(storedLocator.key == locator && row.fields["type"] == "1"
                   && (Int(row.fields["startIndex"] ?? "") ?? -1) > 0
                   && (Int(row.fields["length"] ?? "") ?? 0) > 0
                   && NSIntersectionRange(stored, fragment) == stored
                   && NSIntersectionRange(stored, quoteRange) == quoteRange
                   && annotationQuotation(row.fields["context"] ?? "") == annotationQuotation(canonical.substring(with: stored))
                   && record.hasPrefix(scope) && UUID(uuidString: String(record.dropFirst(scope.count))) != nil,
                   "Original annotation coordinates cover the independent later phrase and bind the entire canonical document digest")
        try demand(try annotationStats().count == baseline.count + 1, "The long selection creates no duplicate original note")
        let witness = try JSONSerialization.data(withJSONObject: [
            "target": locator, "canonicalDocumentSHA256": digest(Data(document.utf8)),
            "fragmentStartUTF16": fragment.location, "fragmentLengthUTF16": fragment.length,
            "quoteStartUTF16": quoteRange.location, "quoteLengthUTF16": quoteRange.length,
            "storedStartUTF16": stored.location, "storedLengthUTF16": stored.length,
            "sqlite_open_mode": "read-only", "qualification_mode": false
        ], options: [.sortedKeys])
        let attachment = XCTAttachment(data: witness, uniformTypeIdentifier: "public.json")
        attachment.name = "study-later-fragment-original-range-witness"; attachment.lifetime = .keepAlways; add(attachment)
        try pressExtendedText(text, in: pane)
        tap(try originalAnnotationMenu(["Annotation", "הערה"]))
        tap(try originalAnnotationMenu(["Edit Note", "ערוך הערה"]))
        return try saveOriginalQuickNote(note, row: row)
    }

    @MainActor
    private func createExtendedWholeDocumentAnnotation(locator: String, document: String, quote: String,
                                                       text: XCUIElement, pane: XCUIElement, note: String) throws -> AnnotationRow {
        let canonical = document as NSString
        try demand(canonical.length > 1_200 && document.rangeOfCharacter(from: .newlines) == nil,
                   "The Otzaria fixture is a genuine long single-paragraph canonical document")
        let quoteRange = canonical.range(of: quote, options: .literal)
        try demand(quoteRange.location != NSNotFound && quoteRange.length >= 10,
                   "The selected long document contains the independently retained original phrase")
        let remainder = NSRange(location: NSMaxRange(quoteRange), length: canonical.length - NSMaxRange(quoteRange))
        try demand(canonical.range(of: quote, options: .literal, range: remainder).location == NSNotFound,
                   "The genuine long-document phrase is unambiguous")
        let fragment = try extendedFragmentRange(text, locator: locator)
        try demand(fragment == NSRange(location: 0, length: canonical.length)
                   && annotationQuotation(text.value as? String ?? "") == annotationQuotation(document),
                   "Actual fragment zero contains the entire independent long document, without invented splits")
        let baseline = try annotationStats()
        try pressExtendedText(text, in: pane)
        tap(try originalAnnotationMenu(["Select All", "בחר הכל", "בחר הכול"]))
        tap(try originalAnnotationMenu(["Annotation", "הערה"]))
        tap(try originalAnnotationMenu(["Underline", "קו תחתון"]))
        try waitFor("The actual whole long-document selection creates one original annotation") {
            (try? self.annotationRows(after: baseline.maximumID).count) == 1
        }
        let row = try XCTUnwrap(annotationRows(after: baseline.maximumID).first)
        let storedLocator = try JSONDecoder().decode(StudyLayoutWorkspace.Locator.self,
            from: Data(try XCTUnwrap(row.fields["backendLocator"]).utf8))
        let scope = "study.segment.v1." + digest(Data(document.utf8)) + "."
        let record = try XCTUnwrap(row.fields["ckRecordId"])
        try demand(storedLocator.key == locator && row.fields["type"] == "1"
                   && Int(row.fields["startIndexDiac"] ?? "") == 0
                   && Int(row.fields["lengthDiac"] ?? "") == canonical.length
                   && Int(row.fields["startIndex"] ?? "") == 0
                   && (Int(row.fields["length"] ?? "") ?? 0) > 0
                   && annotationQuotation(row.fields["context"] ?? "") == annotationQuotation(document)
                   && record.hasPrefix(scope) && UUID(uuidString: String(record.dropFirst(scope.count))) != nil,
                   "Original persistence binds the complete long source document, full UTF-16 selection and canonical digest")
        try demand(try annotationStats().count == baseline.count + 1, "The original long-document selection is not duplicated")
        let witness = try JSONSerialization.data(withJSONObject: [
            "target": locator, "canonicalDocumentSHA256": digest(Data(document.utf8)),
            "textMode": "source", "representation": "wholeDocument",
            "fragmentStartUTF16": 0, "fragmentLengthUTF16": canonical.length,
            "storedStartUTF16": 0, "storedLengthUTF16": canonical.length,
            "laterFragmentCoverage": "NOT_EXERCISED_BY_THIS_ORIGINAL_SOURCE_SHAPE",
            "sqlite_open_mode": "read-only", "qualification_mode": false
        ], options: [.sortedKeys])
        let attachment = XCTAttachment(data: witness, uniformTypeIdentifier: "public.json")
        attachment.name = "study-whole-long-document-original-range-witness"; attachment.lifetime = .keepAlways; add(attachment)
        try pressExtendedText(text, in: pane)
        tap(try originalAnnotationMenu(["Annotation", "הערה"]))
        tap(try originalAnnotationMenu(["Edit Note", "ערוך הערה"]))
        return try saveOriginalQuickNote(note, row: row)
    }

    @MainActor
    private func openExtendedReference(locator: String, pane: XCUIElement) throws {
        let linked = pane.descendants(matching: .any).matching(identifier: "study-commentary-" + locator).firstMatch
        try demand(linked.exists, "The original reference belongs to the observed canonical target")
        let references = linked.buttons.allElementsBoundByIndex
        try demand(references.count == 1, "One actual reference in the target's first real paragraph")
        let reference = try XCTUnwrap(references.first)
        for _ in 0..<160 {
            if visible(reference), reference.isHittable, reference.frame.intersects(pane.frame) { tap(reference); return }
            let forward = reference.frame.minY >= pane.frame.maxY
            let start = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: forward ? 0.72 : 0.28))
            let end = pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: forward ? 0.28 : 0.72))
            start.press(forDuration: 0.15, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.15)
        }
        XCTFail("The original target reference is not reachable through its actual pane")
        throw Rejected()
    }

    @MainActor
    fileprivate func exerciseExtendedCoverage(_ backend: String) throws {
        try demand(isPad, "Extended source, two-pane and selection acceptance requires the actual wide iPad")
        let fixture = try prepare(backend, landscape: true)
        var originalTextModeToRestore: String?
        defer {
            if let mode = originalTextModeToRestore {
                do { try restoreExtendedReaderTextMode(mode) }
                catch { XCTFail("Could not restore the original reader text mode through its actual UI: \(error)") }
            }
        }
        let extended = try XCTUnwrap(fixture.extendedCoverage,
            "Retain genuine independent boundary/dense/long observations; missing data is not a skipped provider")
        let original = try extendedNavigation(nil, fixture: fixture, originalOrder: extended.sectionSourceLocators)
        let boundary = extended.sectionAnchors
        let order = original.sectionSourceLocators
        try demand(order.count >= 3 && boundary.beginning.sourceLocator == order.first
                   && boundary.middle.sourceLocator == order[order.count / 2]
                   && boundary.end.sourceLocator == order.last,
                   "Beginning, middle and end are positions in the complete independent provider order")
        try chooseMode("page")
        try selectExtendedGroups([original.groupID])
        for (name, anchor) in [("beginning", boundary.beginning), ("middle", boundary.middle), ("end", boundary.end)] {
            try demand(!normalized(anchor.sourceExcerpt).isEmpty, "Each real boundary has independently retained source text")
            try focusExtendedSource(locator: anchor.sourceLocator, excerpt: anchor.sourceExcerpt,
                                    ordered: order, section: original.sectionLocator)
            capture("study-\(backend)-actual-section-\(name)")
        }

        let dense = extended.dense
        let denseContext = try extendedNavigation(dense.navigation, fixture: fixture, originalOrder: order)
        let sourcePrefix = backend + "|" + denseContext.workKey + "|"
        try demand(dense.sourceLocator.hasPrefix(sourcePrefix)
                   && denseContext.sectionSourceLocators.contains(dense.sourceLocator)
                   && normalized(dense.sourceExcerpt).count >= 10
                   && dense.primaryTargets.count > 3
                   && Set(dense.primaryTargets.map(\.targetLocator)).count == dense.primaryTargets.count
                   && dense.primaryTargets.allSatisfy {
                       $0.targetLocator.hasPrefix(denseContext.groupID + "|") && normalized($0.targetExcerpt).count >= 10
                   }
                   && extended.secondGroupID.hasPrefix(backend + "|")
                   && extended.secondGroupID != denseContext.groupID
                   && extended.secondGroupID != backend + "|" + denseContext.workKey
                   && !extended.secondGroupTitle.isEmpty
                   && dense.secondGroupTarget.targetLocator.hasPrefix(extended.secondGroupID + "|")
                   && normalized(dense.secondGroupTarget.targetExcerpt).count >= 10,
                   "A dense real source has the complete original target order and two distinct actual relationship works")
        try chooseMode("page")
        try selectExtendedGroups([denseContext.groupID, extended.secondGroupID])
        try pickExtendedPane("right", group: denseContext.groupID, title: denseContext.groupTitle)
        try pickExtendedPane("left", group: extended.secondGroupID, title: extended.secondGroupTitle)
        try focusExtendedSource(locator: dense.sourceLocator, excerpt: dense.sourceExcerpt,
                                ordered: denseContext.sectionSourceLocators, section: denseContext.sectionLocator)
        let source = try requireControl("study-source-scroll")
        let left = try requireControl("study-commentary-scroll-left")
        let right = try requireControl("study-commentary-scroll-right")
        let primary = try XCTUnwrap(dense.primaryTargets.first)
        _ = try seekExtendedTarget(locator: primary.targetLocator, excerpt: primary.targetExcerpt, pane: right)
        _ = try seekExtendedTarget(locator: dense.secondGroupTarget.targetLocator,
                                   excerpt: dense.secondGroupTarget.targetExcerpt, pane: left)
        try demand(left.frame.maxX <= source.frame.minX && source.frame.maxX <= right.frame.minX,
                   "Two genuine selected works occupy opposite physical panes around the actual source")
        let documentBeforeDrag = try activeDocument()
        let sourceAnchor = try XCTUnwrap(documentBeforeDrag.session.studyLayout?.activeSourceLocator?.key)
        try demand(sourceAnchor == dense.sourceLocator, "Commentary inspection does not drive the source anchor")
        let leftWidth = left.frame.width, sourceWidth = source.frame.width
        let roomToGrow = (sourceWidth - 330) / 2
        let delta: CGFloat = roomToGrow > 12 ? min(40, roomToGrow / 2) : -min(40, leftWidth - 210)
        try demand(abs(delta) > 4, "This genuine wide-iPad viewport has room for an observable divider adjustment")
        let dividerX = (left.frame.maxX + source.frame.minX) / 2
        let dividerY = max(left.frame.minY, source.frame.minY) + min(left.frame.height, source.frame.height) / 2
        let origin = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        let divider = origin.withOffset(CGVector(dx: dividerX - app.frame.minX, dy: dividerY - app.frame.minY))
        divider.press(forDuration: 0.15, thenDragTo: divider.withOffset(CGVector(dx: delta, dy: 0)),
                      withVelocity: .slow, thenHoldForDuration: 0.15)
        try waitFor("A genuine divider gesture changes both side panes and retains a readable source") {
            abs(left.frame.width - leftWidth) > 2 && abs(source.frame.width - sourceWidth) > 2
                && source.frame.width >= 329 && left.frame.maxX <= source.frame.minX && source.frame.maxX <= right.frame.minX
        }
        try demand(try activeDocument().session.id == documentBeforeDrag.session.id
                   && activeDocument().session.studyLayout?.activeSourceLocator?.key == sourceAnchor
                   && app.staticTexts["reader-current-locator"].label == denseContext.sectionLocator,
                   "Actual width reflow preserves the original document, section and semantic source anchor")
        capture("study-\(backend)-two-real-panes-after-divider-drag")
        for target in dense.primaryTargets {
            _ = try seekExtendedTarget(locator: target.targetLocator, excerpt: target.targetExcerpt, pane: right)
        }
        let tail = try XCTUnwrap(dense.primaryTargets.last)
        let lastText = try seekExtendedTarget(locator: tail.targetLocator, excerpt: tail.targetExcerpt, pane: right, requireBottom: true)
        let targetFragments = textElements(tail.targetLocator, in: right)
        let tailRange = try extendedFragmentRange(lastText, locator: tail.targetLocator)
        try demand(try targetFragments.allSatisfy { try extendedFragmentRange($0, locator: tail.targetLocator).location <= tailRange.location },
                   "The visibly reachable tail belongs to the actual last fragment, not only the first excerpt of a long target")
        try demand(!control("study-commentary-error").exists
                   && (try activeDocument().session.studyLayout?.activeSourceLocator?.key) == sourceAnchor,
                   "Reaching the dense commentary tail does not change the original source or hide a failed target")
        capture("study-\(backend)-dense-final-target-visible-tail")

        let long = extended.longCommentary
        let longContext = try extendedNavigation(long.navigation, fixture: fixture, originalOrder: order)
        try demand(longContext.sectionSourceLocators.contains(long.sourceLocator)
                   && long.targetLocator.hasPrefix(longContext.groupID + "|")
                   && long.targetText.utf16.count > 1_200
                   && annotationQuotation(long.targetText) == annotationQuotation(long.targetPlainText)
                   && normalized(long.sourceExcerpt).count >= 10 && normalized(long.selectionQuote).count >= 10
                   && normalized(long.tailExcerpt).count >= 10 && long.targetText.hasSuffix(long.tailExcerpt),
                   "The long case retains a genuine complete canonical document, independent phrase and exact original tail")
        if backend == "otzaria" {
            try demand(long.textMode == "source" && long.representation == .wholeDocument
                       && long.targetText.rangeOfCharacter(from: .newlines) == nil,
                       "Otzaria's actual long single-paragraph source is explicitly whole-document coverage")
        } else {
            let parts = long.targetText.components(separatedBy: "\n")
            try demand((backend == "sefaria" || backend == "sefariaEmbedded")
                       && long.textMode == "both" && long.representation == .laterFragment
                       && parts.count >= 2 && (parts.first?.utf16.count ?? 0) > 1_200
                       && !parts.dropFirst().joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                       "Each Sefaria provider retains its own real same-segment bilingual document and later fragment")
            try chooseMode("book")
            try changeExtendedReaderTextMode(long.textMode) { originalTextModeToRestore = $0 }
        }
        try chooseMode("page")
        try selectExtendedGroups([longContext.groupID])
        try pickExtendedPane("right", group: longContext.groupID, title: longContext.groupTitle)
        if control("study-resume-sync-right").exists { tap(try requireControl("study-resume-sync-right")) }
        try focusExtendedSource(locator: long.sourceLocator, excerpt: long.sourceExcerpt,
                                ordered: longContext.sectionSourceLocators, section: longContext.sectionLocator)
        let longPane = try requireControl("study-commentary-scroll-right")
        let longTail = try seekExtendedTarget(locator: long.targetLocator, excerpt: long.tailExcerpt,
                                             pane: longPane, requireBottom: true)
        let longTailRange = try extendedFragmentRange(longTail, locator: long.targetLocator)
        try demand(NSMaxRange(longTailRange) == long.targetText.utf16.count,
                   "The physically visible long-target tail reaches the independently retained full document length")
        capture("study-\(backend)-\(long.representation.rawValue)-long-document-visible-tail")
        let longText: XCUIElement
        if long.representation == .wholeDocument {
            longText = longTail
        } else {
            longText = try seekExtendedTarget(locator: long.targetLocator, excerpt: long.selectionQuote,
                                              pane: longPane, requireLaterFragment: true)
        }
        let notesBefore = try annotationStats()
        let token = "study-long-" + backend + "-" + UUID().uuidString
        var note: AnnotationRow
        switch long.representation {
        case .wholeDocument:
            note = try createExtendedWholeDocumentAnnotation(locator: long.targetLocator, document: long.targetText,
                quote: long.selectionQuote, text: longText, pane: longPane, note: token)
        case .laterFragment:
            note = try createExtendedAnnotation(locator: long.targetLocator, document: long.targetText,
                quote: long.selectionQuote, text: longText, pane: longPane, note: token)
        }
        capture("study-\(backend)-\(long.representation.rawValue)-original-selection-saved")
        try openExtendedReference(locator: long.targetLocator, pane: longPane)
        try waitFor("The real reference opens the long commentary's original provider and work", timeout: 90) {
            self.app.staticTexts["reader-current-locator"].label.hasPrefix(longContext.groupID + "|")
        }
        try chooseMode("book"); assertReaderHasText()
        try demand(try activeDocument().backend == backend
                   && note.fields["bkId"] == String(activeDocument().session.bookId)
                   && annotationQuotation(app.textViews["reader-text"].value as? String ?? "").contains(annotationQuotation(long.selectionQuote)),
                   "The long-text annotation belongs to the actual unchanged original target reader")
        try openOriginalAnnotations(row: note)
        try editOriginalAnnotation(note)
        note = try saveOriginalQuickNote(token + " edited in original reader", row: note)
        let search = app.searchFields.firstMatch
        search.tap(); search.typeKey("a", modifierFlags: .command); search.typeText(token)
        try deleteOriginalAnnotation(note)
        try closeOriginalAnnotations()
        try demand(try annotationStats().count == notesBefore.count && annotationRows(after: 0, exactID: note.id).isEmpty,
                   "Original deletion removes only the long-text note created by this native case")
        if let mode = originalTextModeToRestore {
            try restoreExtendedReaderTextMode(mode)
            originalTextModeToRestore = nil
        }
        capture("study-\(backend)-extended-original-editor-roundtrip-completed")
    }

    @MainActor
    fileprivate func exerciseCompactAndAccessibility(_ backend: String) throws {
        try demand(!isPad, "Compact acceptance must execute on a real iPhone destination")
        let fixture = try prepare(backend, landscape: false)
        try chooseMode("integrated"); try selectCommentary(fixture); try focus(fixture.first, scenario: fixture)
        let original = try activeDocument()
        let firstHeight = try XCTUnwrap(textElements(fixture.first.sourceLocator).first).frame.height
        for mode in ["page", "parallel"] {
            try chooseMode(mode)
            try demand(!control("study-pane-commentary-right").exists && !control("study-pane-commentary-all").exists,
                       "Compact width falls back to readable integrated content")
            try requireCommentary(fixture.first, pane: try requireControl("study-source-scroll"))
            try demand(try activeDocument().session.id == original.session.id, "Compact adaptation does not replace the document")
        }
        let application = app!
        XCUIDevice.shared.orientation = .landscapeLeft
        try waitFor("Actual native phone rotates") { application.frame.width > application.frame.height }
        try demand(app.staticTexts["reader-current-locator"].label == fixture.sectionLocator,
                   "Rotation preserves provider and reading unit")
        XCUIDevice.shared.orientation = .portrait
        try waitFor("Actual native phone returns to portrait") { application.frame.height > application.frame.width }
        coldRelaunchRemovingScenario(extra: ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"])
        try requireControl("reader-study-surface-parallel", timeout: 90)
        let source = try requireControl("study-source-scroll")
        try demand(!control("study-pane-commentary-all").exists, "Accessibility content remains a single readable source flow")
        let largeText = try seekSource(fixture.first, scenario: fixture)
        try demand(largeText.frame.height > firstHeight * 1.15,
                   "Dynamic Type must visibly increase the actual native paragraph, not only set a launch argument")
        try demand(largeText.frame.width <= source.frame.width + 1, "Accessible text stays inside the real compact viewport")
        try requireCommentary(fixture.first, pane: source)
        try demand(try activeDocument().session.id == original.session.id, "Accessibility relaunch preserves the exact document")
        capture("study-\(backend)-phone-accessibility")
        try chooseMode("book")
        assertReaderHasText()
    }
}

final class StudyLayoutPadAcceptanceTests: StudyLayoutNativeBase {
    @MainActor func testOtzariaFourModesUseActualNativeReaderAndCommentary() throws { try exerciseModes("otzaria") }
    @MainActor func testSefariaFourModesUseActualNativeReaderAndCommentary() throws { try exerciseModes("sefaria") }
    @MainActor func testEmbeddedSefariaFourModesUseActualNativeReaderAndCommentary() throws { try exerciseModes("sefariaEmbedded") }
    @MainActor func testOtzariaPaneSyncBookSwitchAndColdRestore() throws { try exerciseSynchronizationAndRestore("otzaria") }
    @MainActor func testSefariaPaneSyncBookSwitchAndColdRestore() throws { try exerciseSynchronizationAndRestore("sefaria") }
    @MainActor func testEmbeddedSefariaPaneSyncBookSwitchAndColdRestore() throws { try exerciseSynchronizationAndRestore("sefariaEmbedded") }
    @MainActor func testSefariaSearchManualScrollAndBookReentryPreservePosition() throws { try exerciseSearchEventReturn() }
    @MainActor func testOtzariaSourceAndCommentaryAnnotationsUseOriginalEditor() throws { try exerciseAnnotations("otzaria") }
    @MainActor func testSefariaSourceAndCommentaryAnnotationsUseOriginalEditor() throws { try exerciseAnnotations("sefaria") }
    @MainActor func testEmbeddedSefariaSourceAndCommentaryAnnotationsUseOriginalEditor() throws { try exerciseAnnotations("sefariaEmbedded") }
    @MainActor func testOtzariaBoundariesDenseTailTwoPanesDividerAndLongTextAnnotation() throws { try exerciseExtendedCoverage("otzaria") }
    @MainActor func testSefariaBoundariesDenseTailTwoPanesDividerAndLaterFragmentAnnotation() throws { try exerciseExtendedCoverage("sefaria") }
    @MainActor func testEmbeddedSefariaBoundariesDenseTailTwoPanesDividerAndLaterFragmentAnnotation() throws { try exerciseExtendedCoverage("sefariaEmbedded") }
}

final class StudyLayoutPhoneAcceptanceTests: StudyLayoutNativeBase {
    @MainActor func testOtzariaCompactRotationAndDynamicType() throws { try exerciseCompactAndAccessibility("otzaria") }
    @MainActor func testSefariaCompactRotationAndDynamicType() throws { try exerciseCompactAndAccessibility("sefaria") }
    @MainActor func testEmbeddedSefariaCompactRotationAndDynamicType() throws { try exerciseCompactAndAccessibility("sefariaEmbedded") }
}

// The original sixteen cases above are retained byte-for-byte. These additions
// exercise real original routes and assistive services; no app model is seeded.
private struct StudyNativeTabWitness: Codable, Equatable {
    let id: String
    let backend: String
    let workKey: String
    let mode: String
    let selectedGroupIDs: [String]
    let leftGroupID: String
    let rightGroupID: String
    let activeSourceLocator: String
    let collapsedSourceIDs: [String]
    let syncEnabled: Bool
}

extension StudyLayoutNativeBase {
    @MainActor
    private func studyTabWitness(_ id: UUID) throws -> StudyNativeTabWitness {
        let document = try XCTUnwrap(try workspace().documents.first { $0.session.id == id })
        let preferences = try XCTUnwrap(document.session.studyLayout)
        let work = try XCTUnwrap(document.session.backendLocator?.workKey
            ?? (document.backend == "otzaria" ? "book:\(document.session.bookId)" : nil))
        return .init(id: id.uuidString, backend: document.backend, workKey: work,
            mode: preferences.mode, selectedGroupIDs: try XCTUnwrap(preferences.selectedGroupIDs),
            leftGroupID: preferences.leftGroupID ?? "", rightGroupID: preferences.rightGroupID ?? "",
            activeSourceLocator: try XCTUnwrap(preferences.activeSourceLocator?.key),
            collapsedSourceIDs: preferences.collapsedSourceIDs.sorted(), syncEnabled: preferences.syncEnabled)
    }

    private func studyJSON<T: Encodable>(_ value: T) throws -> Any {
        try JSONSerialization.jsonObject(with: JSONEncoder().encode(value))
    }

    private func attachStudyProof(_ name: String, _ value: [String: Any]) throws {
        let attachment = XCTAttachment(data: try JSONSerialization.data(withJSONObject: value, options: [.sortedKeys]),
                                       uniformTypeIdentifier: "public.json")
        attachment.name = name; attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor
    private func studyTargetPID() throws -> String {
        // Same actual process witness as NativeRoutingAcceptanceTests. Reading
        // the existing AX process header does not start or substitute a process.
        let first = app.debugDescription.split(separator: "\n").first.map(String.init) ?? ""
        let marker = try XCTUnwrap(first.range(of: "pid: "))
        let value = String(first[marker.upperBound...].prefix(while: { $0.isNumber }))
        try demand(!value.isEmpty, "Actual application PID must be observable")
        return value
    }

    @MainActor
    private func studyRouteLocator(_ key: String, fixture: StudyLayoutOracle.Scenario) throws -> [String: Any] {
        let parts = key.split(separator: "|", maxSplits: 2, omittingEmptySubsequences: false).map(String.init)
        try demand(parts.count == 3 && parts[0] == fixture.backend && parts[1] == fixture.workKey,
                   "The original URL must use this provider's independent canonical locator")
        let position: [String: Any]
        if fixture.backend == "otzaria" {
            try demand(parts[2].hasPrefix("line:"), "Original Otzaria book/line identity")
            let line = try XCTUnwrap(Int(parts[2].dropFirst("line:".count)))
            try demand(line >= 0, "Original source line is nonnegative")
            position = ["kind": "legacyLine", "value": line]
        } else {
            try demand(parts[2].hasPrefix("ref:"), "Original Sefaria canonical reference")
            let reference = String(parts[2].dropFirst("ref:".count))
            try demand(!reference.isEmpty, "Original canonical reference is not empty")
            position = ["kind": "canonicalRef", "value": reference]
        }
        return ["backend": fixture.backend, "workKey": fixture.workKey, "position": position]
    }

    @MainActor
    private func openStudyDuplicateThroughOriginalRoute(_ fixture: StudyLayoutOracle.Scenario,
                                                       originalID: UUID) throws -> [String: Any] {
        let section = try studyRouteLocator(fixture.sectionLocator, fixture: fixture)
        let focus = try studyRouteLocator(fixture.first.sourceLocator, fixture: fixture)
        let route: [String: Any] = ["version": 2, "destination": "native.reader", "backend": fixture.backend,
            "presentation": "newTab", "content": ["sectionLocator": section, "focusLocator": focus,
                                                   "presentationMode": "newTab"]]
        let bytes = try JSONSerialization.data(withJSONObject: route, options: [.sortedKeys])
        let encoded = bytes.base64EncodedString().replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: "=", with: "")
        let url = "maayanot-debug://action/v2/native.reader?route=" + encoded
        let environment = ProcessInfo.processInfo.environment
        let token = try XCTUnwrap(environment["R27_URL_TOKEN"], "Original owned URL delivery service is required")
        let udid = try XCTUnwrap(environment["R27_URL_UDID"])
        try demand(UUID(uuidString: udid) != nil && token.count == 32, "Actual owned URL service identity")
        let originalPID = try studyTargetPID()
        try demand(app.wait(for: .runningForeground, timeout: 15), "Warm original reader process")
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        try demand(springboard.alerts.count == 0, "No unrelated system dialog may be approved")
        let titles: Set<String> = ["Open in \u{201C}ChavrusaText\u{201D}?", "Open in \"ChavrusaText\"?"]
        addTeardownBlock {
            await MainActor.run {
                let system = XCUIApplication(bundleIdentifier: "com.apple.springboard")
                guard system.alerts.count == 1 else { return }
                let alert = system.alerts.firstMatch
                guard titles.contains(alert.label) || titles.contains(where: { alert.staticTexts[$0].exists }) else { return }
                let cancel = alert.buttons.matching(NSPredicate(format: "label == %@", "Cancel"))
                if cancel.count == 1 && cancel.firstMatch.isHittable { cancel.firstMatch.tap() }
            }
        }
        let sidecar = try workspaceSidecarURL().standardizedFileURL
        let parent = try workspaceContainerParent().standardizedFileURL
        try demand(sidecar.pathComponents.starts(with: parent.pathComponents), "Actual owned application container")
        let container = try XCTUnwrap(sidecar.pathComponents.dropFirst(parent.pathComponents.count).first)
        let nonce = UUID().uuidString
        let prefix = parent.appendingPathComponent(container).appendingPathComponent("Documents/r27-url-\(token)-\(nonce)")
        let request = URL(fileURLWithPath: prefix.path + ".request.json")
        let acknowledgment = URL(fileURLWithPath: prefix.path + ".ack.json")
        do {
            try JSONSerialization.data(withJSONObject: ["token": token, "nonce": nonce, "udid": udid, "url": url])
                .write(to: request, options: .atomic)
        } catch {
            // An NSError can contain the private IPC path. Retain only this
            // fixed failure; the original host service records sanitized data.
            try demand(false, "Could not write the owned original URL request")
        }
        try waitFor("Original system URL delivery acknowledgment", timeout: 20) {
            FileManager.default.fileExists(atPath: acknowledgment.path)
        }
        let raw: Data
        do { raw = try Data(contentsOf: acknowledgment) }
        catch { try demand(false, "Could not read original URL acknowledgment"); throw Rejected() }
        try demand(String(decoding: raw, as: UTF8.self).range(of: token, options: .caseInsensitive) == nil,
                   "Original transport evidence must contain no IPC credential")
        let result = try XCTUnwrap(try JSONSerialization.jsonObject(with: raw) as? [String: Any])
        try demand(Set(result.keys) == ["udid", "transport", "delivered", "nonce", "time"]
                   && result["udid"] as? String == udid && result["nonce"] as? String == nonce
                   && result["transport"] as? String == "simctl-system-openurl" && result["delivered"] as? Bool == true
                   && (result["time"] as? Double)?.isFinite == true,
                   "Only the exact successful original system transport is admissible")
        try attachStudyProof("study-same-book-original-url-transport", result)
        try waitFor("Original new-tab route or exact system confirmation", timeout: 30) {
            springboard.alerts.count > 0 || ((try? self.activeDocument().session.id).map { $0 != originalID } ?? false)
                || self.app.alerts["Unable to open link"].exists
        }
        if springboard.alerts.count > 0 {
            try demand(springboard.alerts.count == 1, "One unambiguous system Open-in confirmation")
            let alert = springboard.alerts.firstMatch
            try demand(titles.contains(alert.label) || titles.contains(where: { alert.staticTexts[$0].exists }),
                       "Only the original ChavrusaText Open-in prompt may be accepted")
            let buttons = alert.buttons.matching(NSPredicate(format: "label == %@", "Open"))
            try waitFor("Original system Open action") { buttons.count == 1 && buttons.firstMatch.isHittable }
            buttons.firstMatch.tap()
            try waitFor("Original system confirmation dismissed") { springboard.alerts.count == 0 }
        }
        try demand(app.wait(for: .runningForeground, timeout: 15), "Original app returned from real system URL")
        try demand(try studyTargetPID() == originalPID, "Same-book navigation must not restart the application")
        try demand(!app.alerts["Unable to open link"].exists, "Original route must genuinely admit this provider")
        return ["nonce": nonce, "beforePID": originalPID, "afterPID": try studyTargetPID()]
    }

    @MainActor
    private func selectStudyDocument(_ id: UUID) throws {
        let strip = try requireControl("reader-document-tabs")
        let target = control("reader-document-tab-" + id.uuidString)
        for attempt in 0..<10 {
            if target.exists && target.isHittable { break }
            if target.exists && target.frame.maxX <= strip.frame.minX { strip.swipeRight() }
            else if target.exists && target.frame.minX >= strip.frame.maxX { strip.swipeLeft() }
            else if !target.exists { if attempt < 5 { strip.swipeRight() } else { strip.swipeLeft() } }
            else { break } // A visible but occluded control must fail, never coordinate-fallback.
        }
        try demand(target.exists && target.isHittable, "Actual tab control for the exact document UUID")
        tap(target)
        try waitFor("Original native tab became active") { (try? self.activeDocument().session.id) == id }
    }

    @MainActor
    fileprivate func exerciseSameBookStudyIsolation(_ backend: String) throws {
        try demand(isPad, "Same-book isolation requires its declared wide iPad")
        let fixture = try prepare(backend, landscape: true)
        try chooseMode("page"); try selectCommentary(fixture)
        try pickExtendedPane("right", group: fixture.groupID, title: fixture.groupTitle)
        try focus(fixture.first, scenario: fixture)
        let originalID = try activeDocument().session.id
        let original = try studyTabWitness(originalID)
        try demand(original.backend == backend && original.workKey == fixture.workKey
                   && original.mode == "page" && original.activeSourceLocator == fixture.first.sourceLocator,
                   "First genuine Study tab has the independently selected source")
        let beforeIDs = Set(try workspace().documents.map { $0.session.id.uuidString })
        let pane = try requireControl("study-commentary-scroll-right")
        try requireCommentary(fixture.first, pane: pane)
        pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            .press(forDuration: 0.08, thenDragTo: pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
        try requireControl("study-resume-sync-right")
        let transport = try openStudyDuplicateThroughOriginalRoute(fixture, originalID: originalID)
        try waitFor("Original public route created exactly one distinct document for the SAME real work", timeout: 90) {
            guard let current = try? self.activeDocument(), let saved = try? self.workspace() else { return false }
            let ids = Set(saved.documents.map { $0.session.id.uuidString })
            return current.session.id != originalID && current.backend == backend
                && ids.count == beforeIDs.count + 1 && ids.isSuperset(of: beforeIDs)
                && self.app.staticTexts["reader-current-locator"].label == fixture.sectionLocator
        }
        let duplicateID = try activeDocument().session.id
        try demand(duplicateID != originalID, "Duplicate book requires a distinct original document owner")
        try chooseMode("page"); try selectCommentary(fixture)
        try pickExtendedPane("right", group: fixture.groupID, title: fixture.groupTitle)
        try focus(fixture.first, scenario: fixture)
        try requireCommentary(fixture.first, pane: try requireControl("study-commentary-scroll-right"))
        try demand(!control("study-resume-sync-right").exists,
                   "The first tab's detached right pane must not leak into the duplicate's same right pane")
        try chooseMode("parallel"); try selectCommentary(fixture); try focus(fixture.later, scenario: fixture)
        try requireCommentary(fixture.later, pane: try requireControl("study-commentary-scroll-all"))
        try demand(!control("study-resume-sync-all").exists,
                   "The first tab's manually detached pane must not leak into the duplicate tab")
        // An intentional empty selection is an existing supported UI state.
        // Keep it across alternating tabs and restart to distinguish same-work
        // tab preferences without requiring another synthetic commentary group.
        tap(try requireControl("study-commentary-selection"))
        let clear = app.buttons.matching(NSPredicate(format: "label IN %@", ["Clear Selection", "ניקוי הבחירה"])).firstMatch
        try demand(clear.waitForExistence(timeout: 20) && clear.isHittable, "Original Clear Selection action")
        tap(clear)
        try waitFor("Only the duplicate has an intentional empty commentary selection") {
            (try? self.activeDocument().session.studyLayout?.selectedGroupIDs) == []
        }
        let duplicate = try studyTabWitness(duplicateID)
        try demand(duplicate.backend == backend && duplicate.workKey == fixture.workKey && duplicate.mode == "parallel"
                   && duplicate.activeSourceLocator == fixture.later.sourceLocator && duplicate.selectedGroupIDs.isEmpty,
                   "Same book has a distinct second native Study state")
        let afterIDs = Set(try workspace().documents.map { $0.session.id.uuidString })
        try demand(afterIDs == beforeIDs.union([duplicateID.uuidString]), "Preserve all original document UUIDs")
        try demand(try studyTabWitness(originalID) == original, "Editing the duplicate cannot rewrite the first tab")
        try selectStudyDocument(originalID)
        try requireControl("reader-study-surface-page")
        try demand(try studyTabWitness(originalID) == original, "Real tab return restores the first mode/group/anchor")
        try requireCommentary(fixture.first, pane: try requireControl("study-commentary-scroll-right"))
        let detachAfterReturn = control("study-resume-sync-right").exists
        // Manual detach is local live pane state, not a serialized preference.
        // Record whether the original pane survived; never infer cold detach
        // restoration from the durable syncEnabled preference.
        if detachAfterReturn { tap(try requireControl("study-resume-sync-right")) }
        try selectStudyDocument(duplicateID)
        try requireControl("reader-study-surface-parallel")
        try demand(try studyTabWitness(duplicateID) == duplicate, "Alternating tabs retains the duplicate's empty selection")
        try demand(textElements(fixture.later.targetLocator).isEmpty, "The first tab's selected commentary cannot leak")
        try attachWorkspaceSnapshot("study-\(backend)-same-book-before-cold-restart")
        coldRelaunchRemovingScenario()
        try requireControl("reader-study-surface-parallel", timeout: 90)
        try waitFor("Cold restore retains both exact same-book document owners and their independent preferences") {
            (try? self.activeDocument().session.id) == duplicateID
                && (try? self.studyTabWitness(originalID)) == original
                && (try? self.studyTabWitness(duplicateID)) == duplicate
                && Set((try? self.workspace().documents.map { $0.session.id.uuidString }) ?? []) == afterIDs
        }
        try selectStudyDocument(originalID)
        try requireControl("reader-study-surface-page")
        try requireCommentary(fixture.first, pane: try requireControl("study-commentary-scroll-right"))
        let restoredOriginal = try studyTabWitness(originalID)
        try selectStudyDocument(duplicateID)
        try requireControl("reader-study-surface-parallel")
        let restoredDuplicate = try studyTabWitness(duplicateID)
        try demand(restoredOriginal == original && restoredDuplicate == duplicate,
                   "Both real tab returns after restart preserve independent Study ownership")
        try attachStudyProof("study-same-book-isolation-proof", ["schema": "otzaria.study-same-book-native/1",
            "backend": backend, "workKey": fixture.workKey, "sectionLocator": fixture.sectionLocator,
            "oracleSHA256": try XCTUnwrap(ProcessInfo.processInfo.environment["STUDY_LAYOUT_ORACLE_SHA256"]),
            "beforeDocumentIDs": beforeIDs.sorted(), "afterDocumentIDs": afterIDs.sorted(),
            "original": try studyJSON(original), "duplicate": try studyJSON(duplicate),
            "restoredOriginal": try studyJSON(restoredOriginal), "restoredDuplicate": try studyJSON(restoredDuplicate),
            "originalWasManuallyDetached": true, "duplicateInheritedDetachment": false,
            "originalDetachVisibleOnReturn": detachAfterReturn, "transport": transport])
        try attachWorkspaceSnapshot("study-\(backend)-same-book-cold-restored")
        capture("study-\(backend)-same-book-isolation")
    }

    private func studySpeechText(_ value: String) -> String {
        normalized(value).components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: " ").lowercased()
    }

    @MainActor
    private func studySpeechPhrase(_ value: String) throws -> String {
        let words = studySpeechText(value).split(separator: " ")
        var result: [Substring] = []
        for word in words {
            result.append(word)
            if result.count >= 3 && result.joined(separator: " ").count >= 10 { break }
        }
        let phrase = result.joined(separator: " ")
        try demand(phrase.count >= 10, "A meaningful spoken phrase must come from independent original content")
        return phrase
    }

    @available(iOS 27.0, *)
    @MainActor
    private func requireStudySpeech(_ name: String, expected: [String]) throws -> [String: Any] {
        app.activate()
        try demand(app.wait(for: .runningForeground, timeout: 15), "Original Study application is foreground before spoken traversal")
        let service = XCUIDevice.shared.voiceOverService
        if !service.isEnabled { try service.enable() }
        try demand(service.isEnabled, "VoiceOver must actually be running")
        var speech: [[String: String]] = []
        func includesEveryPhrase() -> Bool {
            expected.allSatisfy { phrase in
                speech.contains { studySpeechText($0["utterance"] ?? "").contains(studySpeechText(phrase)) }
            }
        }
        defer {
            // Keep the literal outputs even when speech/navigation or the
            // assertion fails. AX labels and accessibility audits are not speech.
            try? attachStudyProof("study-voiceover-stage-" + name,
                                  ["name": name, "expected": expected, "speech": speech])
        }
        // A real movement establishes VoiceOver focus and returns its literal
        // output. currentSpeech alone does not establish an initially focused
        // element, so it is not used as a readiness assumption.
        speech.append(["direction": "forward", "utterance": try service.moveForward().utterance])
        for forward in [true, false] {
            var previous: String?
            var repeats = 0
            for _ in 0..<160 {
                if includesEveryPhrase() && speech.count > 1 { break }
                let utterance = try (forward ? service.moveForward() : service.moveBackward()).utterance
                speech.append(["direction": forward ? "forward" : "backward", "utterance": utterance])
                repeats = previous == utterance ? repeats + 1 : 0
                previous = utterance
                if repeats >= 4 { break }
            }
            if includesEveryPhrase() { break }
        }
        try demand(includesEveryPhrase(), "Actual VoiceOver must speak every independently expected phrase in " + name)
        try service.disable() // Native touch operates only between spoken passes.
        return ["name": name, "expected": expected, "speech": speech]
    }

    @MainActor
    fileprivate func exerciseStudyVoiceOverAndKeyboardReturn(_ backend: String) throws {
        try demand(isPad, "Study spoken traversal requires the declared wide iPad")
        guard #available(iOS 27.0, *) else {
            try demand(false, "The required original iOS27 VoiceOver service is unavailable"); return
        }
        let service = XCUIDevice.shared.voiceOverService
        let wasEnabled = service.isEnabled
        addTeardownBlock {
            try await MainActor.run {
                let service = XCUIDevice.shared.voiceOverService
                if wasEnabled { if !service.isEnabled { XCTAssertNoThrow(try service.enable()) } }
                else { XCTAssertNoThrow(try service.disable()) }
            }
        }
        if service.isEnabled { try service.disable() }
        let fixture = try prepare(backend, landscape: true)
        let id = try activeDocument().session.id
        var stages: [[String: Any]] = []
        try openOriginalMoreMenu(); tap(try requireControl("reader-study-layout-menu"))
        stages.append(try requireStudySpeech("layout-menu", expected: ["ספר", "מפרשים מתחת לטקסט", "צורת הדף", "מקביל"]))
        tap(try requireControl("reader-study-layout-integrated"))
        try requireControl("reader-study-surface-integrated"); try selectCommentary(fixture)
        try focus(fixture.first, scenario: fixture); try requireCommentary(fixture.first)
        stages.append(try requireStudySpeech("integrated-content", expected: ["מפרשים", "הסתרת המפרשים",
            try studySpeechPhrase(fixture.first.sourceExcerpt), try studySpeechPhrase(fixture.first.targetExcerpt)]))
        tap(try requireControl("study-commentary-selection"))
        stages.append(try requireStudySpeech("commentary-menu", expected: [fixture.groupTitle, "ניקוי הבחירה"]))
        tap(try requireControl("study-commentary-choice-" + fixture.groupID))
        try selectCommentary(fixture)
        try chooseMode("page"); try pickExtendedPane("right", group: fixture.groupID, title: fixture.groupTitle)
        try focus(fixture.first, scenario: fixture)
        let pane = try requireControl("study-commentary-scroll-right")
        try requireCommentary(fixture.first, pane: pane)
        pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.65))
            .press(forDuration: 0.08, thenDragTo: pane.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35)))
        try requireControl("study-resume-sync-right")
        stages.append(try requireStudySpeech("page-controls", expected: ["רוחב אזור הפירוש", "חזרה לסנכרון עם המקור"]))
        try focus(fixture.first, scenario: fixture)
        tap(try requireControl("study-resume-sync-right"))
        try waitFor("The actual Resume control restores follow mode") { !self.control("study-resume-sync-right").exists }
        try requireCommentary(fixture.first, pane: try requireControl("study-commentary-scroll-right"))
        let before = try studyTabWitness(id)
        let pid = try studyTargetPID()
        tap(readerLibraryPaletteLauncher())
        let palette = try requireControl("reader-library-command-palette")
        let input = palette.textFields.firstMatch
        try demand(input.waitForExistence(timeout: 20) && input.isHittable, "Original palette over the real Study reader")
        input.tap(); input.typeKey("a", modifierFlags: .command); input.typeText(fixture.bookTitle)
        try waitFor("Original keyboard field contains the real book query") { input.value as? String == fixture.bookTitle }
        try sendNativeHID(.keyboardEscape)
        try waitFor("Actual hardware Escape dismisses the original overlay") { !palette.exists }
        try requireControl("reader-study-surface-page")
        try demand(try studyTargetPID() == pid, "Keyboard return preserves the actual application process")
        try waitFor("Keyboard return preserves the same Study document and recorded mode/group/anchor/collapse/sync fields") {
            (try? self.activeDocument().session.id) == id && (try? self.studyTabWitness(id)) == before
        }
        let after = try studyTabWitness(id)
        try requireCommentary(fixture.first, pane: try requireControl("study-commentary-scroll-right"))
        try attachStudyProof("study-native-voiceover-keyboard-proof", ["schema": "otzaria.study-voiceover-native/1",
            "backend": backend, "workKey": fixture.workKey,
            "oracleSHA256": try XCTUnwrap(ProcessInfo.processInfo.environment["STUDY_LAYOUT_ORACLE_SHA256"]),
            "stages": stages, "keyboardUsage": UIKeyboardHIDUsage.keyboardEscape.rawValue,
            "keyboardBefore": try studyJSON(before), "keyboardAfter": try studyJSON(after),
            "beforePID": pid, "afterPID": try studyTargetPID(), "resumeRemoved": true,
            "scope": "ACTUAL_STUDY_SPEECH_AND_ORIGINAL_HID_ESCAPE_RETURN_NOT_FULL_KEYBOARD_TRAVERSAL"])
        capture("study-\(backend)-actual-voiceover-keyboard-return")
    }
}

extension StudyLayoutPadAcceptanceTests {
    @MainActor func testOtzariaSameBookStudyTabsRemainIndependentAfterColdRestore() throws { try exerciseSameBookStudyIsolation("otzaria") }
    @MainActor func testSefariaSameBookStudyTabsRemainIndependentAfterColdRestore() throws { try exerciseSameBookStudyIsolation("sefaria") }
    @MainActor func testEmbeddedSefariaSameBookStudyTabsRemainIndependentAfterColdRestore() throws { try exerciseSameBookStudyIsolation("sefariaEmbedded") }
    @MainActor func testOtzariaActualStudyVoiceOverAndHardwareKeyboardReturn() throws { try exerciseStudyVoiceOverAndKeyboardReturn("otzaria") }
    @MainActor func testSefariaActualStudyVoiceOverAndHardwareKeyboardReturn() throws { try exerciseStudyVoiceOverAndKeyboardReturn("sefaria") }
    @MainActor func testEmbeddedSefariaActualStudyVoiceOverAndHardwareKeyboardReturn() throws { try exerciseStudyVoiceOverAndKeyboardReturn("sefariaEmbedded") }
}
