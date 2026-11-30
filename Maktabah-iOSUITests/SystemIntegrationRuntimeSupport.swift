import CryptoKit
import Foundation
import XCTest

/// Inputs are derived from an admitted original installation, never from an
/// intent result or the rendered UI that the test is about to verify.
struct SystemIntegrationRuntimeInput: Decodable {
    struct Source: Decodable {
        let backend: String
        let workKey: String
        let title: String
        let reference: String
        let locator: String
        let searchQuery: String
        let text: String
        let sourceSHA256: String
        let projectedText: String
        let projectedSHA256: String
        let rawSourceSHA256: String
        let bookID: Int?
        let lineIndex: Int?
        let selectionPoint: Point?
    }
    struct Point: Decodable { let x: Double; let y: Double }
    struct BoundFile: Decodable {
        let path: String
        let sha256: String
    }
    struct Spotlight: Decodable {
        let bookQuery: String
        let bookLabel: String
        let bookOpenedLocator: String
        let previewText: String
        let categoryQuery: String
        let categoryLabel: String
        let categoryScopeIdentifier: String
        let categoryDescendantIdentifier: String
        let excludedRootIdentifiers: [String]
    }
    let version: Int
    let sourceRevision: String
    let simulatorUDID: String
    let hostURL: URL
    let sharedUserDataRoot: String
    let installationReport: BoundFile
    let provenance: BoundFile
    let source: Source
    let spotlight: Spotlight?

    static func load() throws -> Self {
        let environment = ProcessInfo.processInfo.environment
        let path = try XCTUnwrap(environment["SYSTEM_INTEGRATION_RUNTIME_INPUT"],
            "Supply the original-installation runtime input to the actual UI test runner.")
        let bytes = try Data(contentsOf: URL(fileURLWithPath: path))
        let input = try JSONDecoder().decode(Self.self, from: bytes)
        XCTAssertEqual(input.version, 1)
        XCTAssertEqual(input.sourceRevision.count, 40)
        XCTAssertNotNil(UUID(uuidString: input.simulatorUDID))
        XCTAssertTrue(["otzaria", "sefaria", "sefariaEmbedded"].contains(input.source.backend))
        XCTAssertEqual(input.hostURL.scheme, "http")
        XCTAssertEqual(input.hostURL.host, "127.0.0.1", "The foreign host fixture stays on loopback.")
        XCTAssertEqual(sha256(Data(input.source.text.utf8)), input.source.sourceSHA256)
        XCTAssertEqual(sha256(Data(input.source.projectedText.utf8)), input.source.projectedSHA256)
        for file in [input.installationReport, input.provenance] {
            XCTAssertEqual(sha256(try Data(contentsOf: URL(fileURLWithPath: file.path))), file.sha256,
                "An original installation/provenance input changed after preparation.")
        }
        // Never read a user's unrelated store or infer a UUID from an old install.
        let root = URL(fileURLWithPath: input.sharedUserDataRoot).resolvingSymlinksInPath().path
        XCTAssertTrue(root.contains("/CoreSimulator/Devices/\(input.simulatorUDID)/data/"))
        XCTAssertTrue(root.hasSuffix("/SystemUserData/v1"))
        return input
    }

    static func sha256(_ bytes: Data) -> String {
        SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
    }
}

struct SystemIntegrationSelectionWitness: Decodable {
    struct RawRange: Decodable { let location: Int; let length: Int }
    let version: Int
    let locator: String
    let rawRange: RawRange
    let mode: String
    let sourceSHA256: String
    let selectedTextSHA256: String
}

struct SystemIntegrationHostCase: Decodable {
    let version: Int
    let token: String
    let note: String
    let url: URL

    /// The original Share editor preserves both selected text and its source URL.
    var expectedSharedNote: String {
        [note.trimmingCharacters(in: .whitespacesAndNewlines), url.absoluteString]
            .filter { !$0.isEmpty }.joined(separator: "\n\n")
    }
}

class SystemIntegrationRuntimeBase: MaktabahUITestBase {
    @MainActor var safari: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.mobilesafari") }
    @MainActor var springboard: XCUIApplication { XCUIApplication(bundleIdentifier: "com.apple.springboard") }
    let namespace = "system-surfaces-" + UUID().uuidString

    @MainActor
    func prepareRuntime() throws -> SystemIntegrationRuntimeInput {
        let input = try SystemIntegrationRuntimeInput.load()
        let evidence = XCTAttachment(data: try Data(contentsOf: URL(fileURLWithPath:
            try XCTUnwrap(ProcessInfo.processInfo.environment["SYSTEM_INTEGRATION_RUNTIME_INPUT"]))),
            uniformTypeIdentifier: "public.json")
        evidence.name = "system-surface-admitted-input"; evidence.lifetime = .keepAlways; add(evidence)
        // Original bootstrap and canonical migration must run before a cold
        // extension consumes their publication. This is not a smoke scenario.
        launchWithTier(.production, backend: input.source.backend,
            extraArgs: ["-studyWorkspaceTestingNamespace", namespace], language: "en", locale: "en_US")
        XCTAssertTrue(app.otherElements["library-column"].waitForExistence(timeout: 60),
            "Require the original source-ready library after normal bootstrap.")
        _ = try SystemIntegrationOriginalStore(input: input).publishedDatabaseURL()
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
        captureSystemState("before-cold-system-invocation")
        return input
    }

    @MainActor
    func requireHostTerminated(_ stage: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(app.state, .notRunning, "Containing app opened at \(stage)", file: file, line: line)
    }

    @MainActor
    func captureSystemState(_ name: String) {
        let state = "APP STATE \(app?.state.rawValue ?? -1)\nAPP\n\(app?.debugDescription ?? "nil")"
            + "\nSAFARI\n\(safari.debugDescription)\nSPRINGBOARD\n\(springboard.debugDescription)"
        let tree = XCTAttachment(string: state); tree.name = name + "-hierarchy"
        tree.lifetime = .keepAlways; add(tree)
        let screen = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        screen.name = name + "-screen"; screen.lifetime = .keepAlways; add(screen)
    }

    @MainActor
    func waitUntil(_ message: String, timeout: TimeInterval = 20,
                   _ predicate: @escaping @MainActor () -> Bool) throws {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            MainActor.assumeIsolated { predicate() }
        }, object: nil)
        guard XCTWaiter.wait(for: [expectation], timeout: timeout) == .completed else {
            captureSystemState("failed-" + message)
            XCTFail(message)
            throw SystemIntegrationRuntimeFailure.condition(message)
        }
    }

    @MainActor
    func element(_ identifier: String, in application: XCUIApplication? = nil,
                 timeout: TimeInterval = 20) throws -> XCUIElement {
        let owner = application ?? safari
        let query = owner.descendants(matching: .any).matching(identifier: identifier)
        try waitUntil("Require one visible \(identifier)", timeout: timeout) {
            let visible = query.allElementsBoundByIndex.filter { $0.isHittable }
            return visible.count == 1
        }
        return try XCTUnwrap(query.allElementsBoundByIndex.first(where: { $0.isHittable }))
    }

    @MainActor
    func replaceText(_ element: XCUIElement, with text: String) {
        element.tap()
        element.typeKey("a", modifierFlags: .command)
        element.typeText(XCUIKeyboardKey.delete.rawValue)
        if !text.isEmpty { element.typeText(text) }
    }

    @MainActor
    func openForeignHost(_ input: SystemIntegrationRuntimeInput, oversized: Bool = false) async throws
        -> SystemIntegrationHostCase {
        let token = UUID().uuidString.lowercased()
        var request = URLComponents(url: input.hostURL.appendingPathComponent("case/\(token).json"),
                                    resolvingAgainstBaseURL: false)!
        request.queryItems = [.init(name: "kind", value: oversized ? "oversized" : "normal")]
        let (data, response) = try await URLSession.shared.data(from: try XCTUnwrap(request.url))
        XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200)
        let host = try JSONDecoder().decode(SystemIntegrationHostCase.self, from: data)
        XCTAssertEqual(host.version, 1); XCTAssertEqual(host.token, token)
        XCTAssertEqual(host.url.host, "127.0.0.1")
        XCTAssertTrue(host.note.contains(token))
        if oversized { XCTAssertGreaterThan(host.note.utf8.count, 65_536) }
        XCTAssertLessThan(host.note.utf8.count, 256 * 1_024)
        safari.open(host.url)
        XCTAssertTrue(safari.wait(for: .runningForeground, timeout: 15))
        let select = safari.buttons["Select note for sharing"]
        XCTAssertTrue(select.waitForExistence(timeout: 15))
        select.tap() // Real DOM selection in the foreign Safari page.
        requireHostTerminated("foreign host page")
        return host
    }

    enum ShareSurface { case action, save }

    @MainActor
    func openShareSurface(_ surface: ShareSurface) throws {
        let share = safari.buttons.matching(NSPredicate(format: "label == %@", "Share"))
        try waitUntil("Safari native Share button") {
            share.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        try XCTUnwrap(share.allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        let title = surface == .action ? "Find Source in Otzaria" : "Save in Otzaria"
        let target = safari.buttons.matching(NSPredicate(format: "label == %@", title))
        if !target.firstMatch.waitForExistence(timeout: 5), surface == .save {
            // Native More is the standard list of installed Share extensions.
            // Ambiguous controls fail with a hierarchy instead of a guessed tap.
            let more = safari.buttons.matching(NSPredicate(format: "label == %@", "More"))
            let visible = more.allElementsBoundByIndex.filter { $0.isHittable }
            XCTAssertEqual(visible.count, 1)
            try XCTUnwrap(visible.first).tap()
        }
        if surface == .action, !target.firstMatch.exists {
            // Action extensions appear below the Share icon strip.
            for _ in 0..<3 where !target.firstMatch.isHittable { safari.swipeUp() }
        }
        try waitUntil("Installed native extension \(title)") {
            target.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        try XCTUnwrap(target.allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        _ = try element("system-share-query", timeout: 40)
        if surface == .save {
            XCTAssertTrue(safari.descendants(matching: .any)["system-share-save-root"].exists)
        }
        requireHostTerminated("native extension opened")
        captureSystemState("native-\(surface)-opened")
    }

    @MainActor
    func openOriginalSource(_ input: SystemIntegrationRuntimeInput) throws -> XCUIElement {
        let picker = try element("system-share-backend")
        picker.tap()
        let name = ["otzaria": "Otzaria", "sefaria": "Sefaria (Legacy)", "sefariaEmbedded": "Sefaria"][input.source.backend]!
        let option = safari.buttons.matching(NSPredicate(format: "label == %@", name))
        try waitUntil("Exact source picker \(name)") {
            option.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        try XCTUnwrap(option.allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        replaceText(try element("system-share-query"), with: input.source.searchQuery)
        try element("system-share-submit").tap()
        let hits = safari.buttons.matching(NSPredicate(format:
            "identifier BEGINSWITH %@ AND label CONTAINS %@", "system-share-hit-", input.source.title))
        try waitUntil("Original engine result for exact source", timeout: 60) {
            hits.allElementsBoundByIndex.contains { $0.isHittable }
        }
        // The title is only a UI affordance. Identity and original bytes below
        // must agree before any write can occur.
        try XCTUnwrap(hits.allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        let source = try element("compact-library-text-" + input.source.locator, timeout: 60)
        let text = (source.value as? String) ?? source.label
        XCTAssertTrue(LibraryStudyTextRanges.sameBytes(
            LibraryStudyTextRanges.DirectionalProjection(text).text, input.source.projectedText),
            "The original renderer must contain this source segment; only its original bidi-control projection is allowed.")
        requireHostTerminated("original provider and renderer")
        return source
    }

    @MainActor
    func selectActualSource(_ source: XCUIElement, input: SystemIntegrationRuntimeInput,
                            requireRepeatedOccurrence: Bool) throws -> (SystemIntegrationSelectionWitness, String) {
        let point = input.source.selectionPoint ?? .init(x: 0.5, y: 0.5)
        XCTAssertTrue((0...1).contains(point.x) && (0...1).contains(point.y))
        source.coordinate(withNormalizedOffset: CGVector(dx: point.x, dy: point.y)).press(forDuration: 1.2)
        let choose = safari.buttons.matching(NSPredicate(format: "label == %@", "Use Selected Text"))
        // The exact translated label is source-bound in the SystemIntegration catalog.
        if !choose.firstMatch.waitForExistence(timeout: 3) {
            let next = safari.buttons.matching(NSPredicate(format: "label == %@", "More"))
            let visible = next.allElementsBoundByIndex.filter { $0.isHittable }
            if visible.count == 1 { visible[0].tap() }
        }
        try waitUntil("Original selection menu action") {
            choose.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        try XCTUnwrap(choose.allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        let badge = try element("system-share-selection-witness")
        let json = try XCTUnwrap(badge.value as? String)
        let witness = try JSONDecoder().decode(SystemIntegrationSelectionWitness.self, from: Data(json.utf8))
        XCTAssertEqual(witness.version, 1)
        XCTAssertEqual(witness.locator, input.source.locator)
        XCTAssertEqual(witness.sourceSHA256, input.source.sourceSHA256)
        XCTAssertTrue(["source", "translation", "both"].contains(witness.mode))
        let range = NSRange(location: witness.rawRange.location, length: witness.rawRange.length)
        let actual = input.source.text as NSString
        XCTAssertGreaterThan(range.length, 0)
        XCTAssertNotNil(Range(range, in: input.source.text))
        guard range.location >= 0, range.location <= actual.length,
              range.length <= actual.length - range.location else {
            throw SystemIntegrationRuntimeFailure.condition("Invalid original selection range")
        }
        let selected = actual.substring(with: range)
        XCTAssertEqual(SystemIntegrationRuntimeInput.sha256(Data(selected.utf8)), witness.selectedTextSHA256)
        if requireRepeatedOccurrence {
            let first = actual.range(of: selected, options: .literal)
            let nextStart = first.location + 1
            let next = actual.range(of: selected, options: .literal,
                range: NSRange(location: nextStart, length: actual.length - nextStart))
            XCTAssertNotEqual(next.location, NSNotFound, "This case requires an actually repeated selected string.")
            XCTAssertGreaterThan(range.location, first.location,
                "Select a later actual occurrence; first-match persistence must fail this test.")
            XCTAssertTrue(input.source.text.unicodeScalars.contains { (0x0590...0x08FF).contains($0.value) },
                "This case requires actual Hebrew/Arabic source text.")
        }
        let evidence = XCTAttachment(string: json); evidence.name = "actual-selection-witness"
        evidence.lifetime = .keepAlways; add(evidence)
        return (witness, selected)
    }

    @MainActor
    func verifyOriginalAppNote(_ row: SystemIntegrationOriginalStore.Note, input: SystemIntegrationRuntimeInput) throws {
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        let tab = app.tabBars.buttons["Annotations"]
        XCTAssertTrue(tab.waitForExistence(timeout: 20)); tab.tap()
        XCTAssertTrue(app.buttons["original-annotations-file-menu"].waitForExistence(timeout: 15))
        let fields = app.searchFields
        XCTAssertEqual(fields.count, 1)
        replaceText(fields.element(boundBy: 0), with: row.note)
        fields.element(boundBy: 0).typeText("\n")
        let cells = app.collectionViews.cells.containing(.staticText, identifier: row.note)
        try waitUntil("Original app displays exact durable note") {
            cells.count == 1 && cells.firstMatch.isHittable
        }
        // Ordinary row tap opens its reader. Use the original Edit Annotation
        // context action, whose transaction/editor owner is also used by Share.
        cells.firstMatch.press(forDuration: 1.0)
        let edit = app.buttons["Edit Annotation"]
        XCTAssertTrue(edit.waitForExistence(timeout: 10)); edit.tap()
        let note = try element("annotation-note-text", in: app)
        XCTAssertTrue(((note.value as? String) ?? "").utf8.elementsEqual(row.note.utf8))
        let tagField = app.textFields["tag1, tag2..."]
        XCTAssertTrue(tagField.waitForExistence(timeout: 10))
        let tagValue = tagField.value as? String ?? ""
        let actualTags = (tagValue == tagField.placeholderValue ? "" : tagValue).split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        XCTAssertEqual(Set(actualTags), Set(row.tags))
        try element("annotation-cancel-toolbar", in: app).tap()
        let store = SystemIntegrationOriginalStore(input: input)
        XCTAssertEqual(try store.note(exactText: row.note), row,
            "Original UI presentation must not rewrite the extension-created row.")
        captureSystemState("same-original-app-note-and-tags")
    }
}

enum SystemIntegrationRuntimeFailure: Error { case condition(String) }
