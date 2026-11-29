import XCTest
import UIKit
import CryptoKit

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
        try requireControl("reader.clear_search_highlight_button")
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
}

final class StudyLayoutPhoneAcceptanceTests: StudyLayoutNativeBase {
    @MainActor func testOtzariaCompactRotationAndDynamicType() throws { try exerciseCompactAndAccessibility("otzaria") }
    @MainActor func testSefariaCompactRotationAndDynamicType() throws { try exerciseCompactAndAccessibility("sefaria") }
    @MainActor func testEmbeddedSefariaCompactRotationAndDynamicType() throws { try exerciseCompactAndAccessibility("sefariaEmbedded") }
}
