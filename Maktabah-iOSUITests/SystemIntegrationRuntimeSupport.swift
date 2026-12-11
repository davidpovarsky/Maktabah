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
        let searchHitIdentifier: String
        let text: String
        let sourceSHA256: String
        let projectedText: String
        let projectedSHA256: String
        let rawSourceSHA256: String
        let bookID: Int?
        let lineIndex: Int?
        let selectionPoint: Point?
    }
    struct ReadActions: Decodable, Equatable {
        struct Identity: Decodable, Equatable { let backend: String; let workKey: String; let locator: String }
        struct Compact: Decodable, Equatable {
            let locator: String
            let mode: String
            let rawSourceSHA256: String
            let text: String
            let sourceSHA256: String
            let projectedText: String
            let projectedSHA256: String
        }
        struct Text: Decodable, Equatable {
            let locator: String
            let resolvedLocator: String
            let text: String
            let sourceSHA256: String
            let compact: Compact?
        }
        struct Catalog: Decodable, Equatable {
            let offset: Int
            let limit: Int
            let totalWorkCount: Int
            let workKey: String
            let entries: [Identity]
        }
        struct Contents: Decodable, Equatable { let limit: Int; let entries: [Identity]; let read: Text }
        struct Reference: Decodable, Equatable {
            let input: String
            let normalizedLocator: String
            let expected: Identity
        }
        struct Related: Decodable, Equatable {
            let limit: Int
            let sourceLocator: String
            let originalProviderInput: String
            let entries: [Identity]
            let read: Text
        }
        let version: Int
        let catalog: Catalog
        let contents: Contents
        let reference: Reference
        let related: Related
        let rawWitnessJSON: String
        let rawWitnessSHA256: String
    }
    struct Point: Decodable { let x: Double; let y: Double }
    struct BoundFile: Decodable {
        let path: String
        let sha256: String
    }
    struct Language: Decodable {
        let identifier: String
        let locale: String
        let direction: String
        let labels: [String: String]
        let systemLabels: [String: String]
        let compiledCatalogs: [BoundFile]
    }
    struct Spotlight: Decodable {
        let bookQuery: String
        let bookLabel: String
        let sourceLabel: String
        let bookOpenedLocator: String
        let previewText: String
        let categoryQuery: String
        let categoryLabel: String
        let categorySourcePath: [String]
        let categoryScopeIdentifier: String
        let categoryDescendantIdentifier: String
        let excludedRootIdentifiers: [String]
    }
    let version: Int
    let phase: String
    let sourceRevision: String
    let simulatorUDID: String
    let hostURL: URL
    let sharedUserDataRoot: String
    let installationReport: BoundFile
    let provenance: BoundFile
    let language: Language
    let source: Source
    let spotlight: Spotlight?
    let hanlin: SystemIntegrationHanlinInput?
    let readActions: ReadActions?

    static func load() throws -> Self {
        let environment = ProcessInfo.processInfo.environment
        let path = try XCTUnwrap(environment["SYSTEM_INTEGRATION_RUNTIME_INPUT"],
            "Supply the original-installation runtime input to the actual UI test runner.")
        let bytes = try Data(contentsOf: URL(fileURLWithPath: path))
        let input = try JSONDecoder().decode(Self.self, from: bytes)
        XCTAssertEqual(input.version, 2)
        XCTAssertTrue(["R2", "R3", "R4", "R5", "R6"].contains(input.phase))
        XCTAssertEqual(input.sourceRevision.count, 40)
        XCTAssertNotNil(UUID(uuidString: input.simulatorUDID))
        XCTAssertTrue(["otzaria", "sefaria", "sefariaEmbedded"].contains(input.source.backend))
        XCTAssertEqual(input.hostURL.scheme, "http")
        XCTAssertEqual(input.hostURL.host, "127.0.0.1", "The foreign host fixture stays on loopback.")
        XCTAssertEqual(sha256(Data(input.source.text.utf8)), input.source.sourceSHA256)
        XCTAssertEqual(sha256(Data(input.source.projectedText.utf8)), input.source.projectedSHA256)
        XCTAssertEqual(input.language.identifier, "he")
        XCTAssertEqual(input.language.locale, "he_IL")
        XCTAssertEqual(input.language.direction, "rightToLeft")
        for file in [input.installationReport, input.provenance] + input.language.compiledCatalogs {
            XCTAssertEqual(sha256(try Data(contentsOf: URL(fileURLWithPath: file.path))), file.sha256,
                "An original installation/provenance input changed after preparation.")
        }
        if let actions = input.readActions {
            XCTAssertEqual(actions.version, 1)
            XCTAssertEqual(actions.catalog.limit, 2)
            XCTAssertEqual(actions.catalog.entries.count, 2)
            XCTAssertGreaterThanOrEqual(actions.catalog.offset, 0)
            XCTAssertEqual(actions.catalog.workKey, input.source.workKey)
            XCTAssertEqual(actions.reference.expected.locator, input.source.locator)
            XCTAssertEqual(actions.related.sourceLocator, actions.reference.expected.locator)
            XCTAssertFalse(actions.contents.entries.isEmpty)
            XCTAssertFalse(actions.related.entries.isEmpty)
            XCTAssertEqual(actions.contents.read.locator, actions.contents.entries.first?.locator)
            XCTAssertEqual(actions.related.read.locator, actions.related.entries.first?.locator)
            for text in [actions.contents.read, actions.related.read] {
                XCTAssertFalse(text.text.isEmpty)
                XCTAssertEqual(sha256(Data(text.text.utf8)), text.sourceSHA256)
                if let compact = text.compact {
                    XCTAssertEqual(compact.mode, "source")
                    XCTAssertFalse(compact.locator.isEmpty)
                    XCTAssertFalse(compact.text.isEmpty)
                    XCTAssertEqual(sha256(Data(compact.text.utf8)), compact.sourceSHA256)
                    XCTAssertEqual(sha256(Data(compact.projectedText.utf8)), compact.projectedSHA256)
                }
            }
            XCTAssertEqual(sha256(Data(actions.rawWitnessJSON.utf8)), actions.rawWitnessSHA256)
            if actions.contents.read.compact != nil || actions.related.read.compact != nil {
                struct OriginalSections: Decodable {
                    let contentsSection: LibraryTextSection
                    let relatedSection: LibraryTextSection
                }
                let sections = try JSONDecoder().decode(OriginalSections.self, from: Data(actions.rawWitnessJSON.utf8))
                for (read, section) in [(actions.contents.read, sections.contentsSection),
                                        (actions.related.read, sections.relatedSection)] {
                    guard let compact = read.compact else { continue }
                    let matches = section.segments.filter { $0.locator.persistenceKey == compact.locator }
                    XCTAssertEqual(matches.count, 1, "Compact identity must name one actual original segment.")
                    let original = try XCTUnwrap(matches.first)
                    XCTAssertEqual(sha256(Data(original.sourceText.utf8)), compact.rawSourceSHA256)
                }
            }
            struct Original: Decodable { let readActions: ReadActions? }
            let original = try JSONDecoder().decode(Original.self,
                from: Data(contentsOf: URL(fileURLWithPath: input.provenance.path)))
            XCTAssertEqual(actions, original.readActions,
                           "The runtime must consume the exact independent original read-action witnesses")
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
    let namespace = UUID().uuidString
    private(set) var runtimeInput: SystemIntegrationRuntimeInput?

    @MainActor
    func prepareRuntime(productionWorkspace: Bool = false,
        beforeHostTermination: (@MainActor (SystemIntegrationRuntimeInput) throws -> Void)? = nil)
        throws -> SystemIntegrationRuntimeInput {
        let input = try SystemIntegrationRuntimeInput.load()
        runtimeInput = input
        // Each selector owns its foreign test page. Terminate a prior failed
        // extension host through the public app lifecycle before a fresh case.
        if safari.state != .notRunning { safari.terminate() }
        let evidence = XCTAttachment(data: try Data(contentsOf: URL(fileURLWithPath:
            try XCTUnwrap(ProcessInfo.processInfo.environment["SYSTEM_INTEGRATION_RUNTIME_INPUT"]))),
            uniformTypeIdentifier: "public.json")
        evidence.name = "system-surface-admitted-input"; evidence.lifetime = .keepAlways; add(evidence)
        // Original bootstrap and canonical migration must run before a cold
        // extension consumes their publication. This is not a smoke scenario.
        launchWithTier(.production, backend: input.source.backend,
            extraArgs: (productionWorkspace ? [] : ["-studyWorkspaceTestingNamespace", namespace])
                + ["-libraryReaderTextMode.v1", "source"],
            language: input.language.identifier, locale: input.language.locale)
        XCTAssertTrue(app.otherElements["library-column"].waitForExistence(timeout: 60),
            "Require the original source-ready library after normal bootstrap.")
        _ = try SystemIntegrationOriginalStore(input: input).publishedDatabaseURL()
        try beforeHostTermination?(input)
        app.terminate()
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10))
        captureSystemState("before-cold-system-invocation")
        return input
    }

    func label(_ key: String, system: Bool = false) throws -> String {
        let input = try XCTUnwrap(runtimeInput)
        let value = try XCTUnwrap((system ? input.language.systemLabels : input.language.labels)[key],
                                 "Missing source-bound language contract: \(key)")
        guard !value.isEmpty else { throw SystemIntegrationRuntimeFailure.condition("Empty localized label") }
        return value
    }

    @MainActor
    func requireHostTerminated(_ stage: String, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertEqual(app.state, .notRunning, "Containing app opened at \(stage)", file: file, line: line)
    }

    @MainActor
    func captureSystemState(_ name: String) {
        let appState = app?.state.rawValue.description ?? "-1"
        let state = "APP STATE \(appState)\nAPP\n\(app?.debugDescription ?? "nil")"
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
        let select = safari.buttons[try label("foreignSelect")]
        XCTAssertTrue(select.waitForExistence(timeout: 15))
        select.tap() // Real DOM selection in the foreign Safari page.
        requireHostTerminated("foreign host page")
        return host
    }

    enum ShareSurface { case action, read, save }

    @MainActor
    func openShareSurface(_ surface: ShareSurface) throws {
        let share = safari.buttons.matching(NSPredicate(format: "label == %@", try label("share", system: true)))
        try waitUntil("Safari native Share button") {
            share.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        try XCTUnwrap(share.allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        let titleKey: String
        switch surface {
        case .action: titleKey = "actionTitle"
        case .save: titleKey = "saveTitle"
        case .read:
            let labels = try XCTUnwrap(runtimeInput).language.labels
            let admitted = ["readTitle", "saveTitle"].filter { labels[$0] != nil }
            guard admitted.count == 1, let key = admitted.first else {
                throw SystemIntegrationRuntimeFailure.condition("Require one actual admitted Share principal.")
            }
            titleKey = key
        }
        let title = try label(titleKey)
        let target = safari.buttons.matching(NSPredicate(format: "label == %@", title))
        if !target.firstMatch.waitForExistence(timeout: 5), surface != .action {
            // Native More is the standard list of installed Share extensions.
            // Ambiguous controls fail with a hierarchy instead of a guessed tap.
            let more = safari.buttons.matching(NSPredicate(format: "label == %@", try label("more", system: true)))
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
        let root = titleKey == "saveTitle" ? "system-share-save-root" : "system-share-root"
        XCTAssertTrue(safari.descendants(matching: .any)[root].exists)
        if titleKey != "saveTitle" {
            XCTAssertFalse(safari.descendants(matching: .any)["system-share-save-root"].exists)
        }
        requireHostTerminated("native extension opened")
        try assertHebrewSurface()
        captureSystemState("native-\(surface)-opened")
    }

    @MainActor
    private func assertHebrewSurface() throws {
        let query = try element("system-share-query"), submit = try element("system-share-submit")
        XCTAssertEqual(query.placeholderValue, try label("query"))
        XCTAssertEqual(submit.label, try label("search"))
        XCTAssertEqual(try element("system-share-cancel").label, try label("cancel"))
        // Observe actual native layout; launch arguments alone are not RTL proof.
        XCTAssertGreaterThan(query.frame.midX, submit.frame.midX,
                             "The original Hebrew search row must really lay out right to left.")
        let evidence: [String: Any] = ["language": "he", "locale": "he_IL",
            "queryPlaceholder": query.placeholderValue ?? "", "submitLabel": submit.label,
            "queryMidX": query.frame.midX, "submitMidX": submit.frame.midX,
            "scope": "Observed original extension labels and native RTL geometry"]
        let attachment = XCTAttachment(data: try JSONSerialization.data(withJSONObject: evidence, options: [.sortedKeys]),
                                       uniformTypeIdentifier: "public.json")
        attachment.name = "actual-hebrew-system-surface"; attachment.lifetime = .keepAlways; add(attachment)
    }

    @MainActor
    func openOriginalSource(_ input: SystemIntegrationRuntimeInput) throws -> XCUIElement {
        let picker = try element("system-share-backend")
        picker.tap()
        let name = try XCTUnwrap(BackendID(rawValue: input.source.backend)).displayName
        let option = safari.buttons.matching(NSPredicate(format: "label == %@", name))
        try waitUntil("Exact source picker \(name)") {
            option.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        try XCTUnwrap(option.allElementsBoundByIndex.first(where: { $0.isHittable })).tap()
        replaceText(try element("system-share-query"), with: input.source.searchQuery)
        try element("system-share-submit").tap()
        let hits = safari.buttons.matching(identifier: "system-share-hit-" + input.source.searchHitIdentifier)
        try waitUntil("Original engine result for exact source", timeout: 60) {
            hits.allElementsBoundByIndex.filter { $0.isHittable }.count == 1
        }
        let hit = try XCTUnwrap(hits.allElementsBoundByIndex.first(where: { $0.isHittable }))
        XCTAssertTrue(hit.label.contains(input.source.title))
        // Exact original hit identity chooses the UI row. The source-qualified
        // locator and original bytes below must also agree before any write.
        hit.tap()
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
        var points: [SystemIntegrationRuntimeInput.Point] = []
        if let observed = input.source.selectionPoint { points.append(observed) }
        // Each coordinate is relative to the actual source accessibility frame.
        // No coordinate implies a range: only the original passive witness can
        // prove which occurrence UIKit really selected. Later RTL lines first.
        for y in [0.80, 0.60, 0.40, 0.20] {
            for x in [0.25, 0.45, 0.65, 0.85] { points.append(.init(x: x, y: y)) }
        }
        let choose = safari.buttons.matching(NSPredicate(format: "label == %@", try label("useSelection")))
        let next = safari.buttons.matching(NSPredicate(format: "label == %@", try label("more", system: true)))
        var attempts: [[String: Any]] = []
        defer {
            if let bytes = try? JSONSerialization.data(withJSONObject: attempts, options: [.sortedKeys]) {
                let evidence = XCTAttachment(data: bytes, uniformTypeIdentifier: "public.json")
                evidence.name = "actual-native-selection-attempts"; evidence.lifetime = .keepAlways; add(evidence)
            }
        }
        func awaitUniqueAction() -> XCUIElement? {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                MainActor.assumeIsolated { choose.allElementsBoundByIndex.filter { $0.isHittable }.count == 1 }
            }, object: nil)
            guard XCTWaiter.wait(for: [ready], timeout: 2) == .completed else { return nil }
            return choose.allElementsBoundByIndex.first(where: { $0.isHittable })
        }
        for point in points {
            XCTAssertTrue((0...1).contains(point.x) && (0...1).contains(point.y))
            source.coordinate(withNormalizedOffset: CGVector(dx: point.x, dy: point.y)).press(forDuration: 1.0)
            var action = awaitUniqueAction()
            if action == nil {
                let visible = next.allElementsBoundByIndex.filter { $0.isHittable }
                if visible.count == 1 { visible[0].tap(); action = awaitUniqueAction() }
            }
            guard let action else {
                attempts.append(["x": point.x, "y": point.y, "selectionActionVisible": false])
                safari.typeKey(.escape, modifierFlags: [])
                continue
            }
            action.tap()
            let (witness, selected, json) = try actualSelectionWitness(input)
            let actual = input.source.text as NSString
            let first = actual.range(of: selected, options: .literal)
            let isLater = first.location != NSNotFound && witness.rawRange.location > first.location
            attempts.append(["x": point.x, "y": point.y, "selectionActionVisible": true,
                "location": witness.rawRange.location, "length": witness.rawRange.length,
                "isLaterExactOccurrence": isLater, "witness": json])
            if !requireRepeatedOccurrence || isLater {
                if requireRepeatedOccurrence {
                    XCTAssertTrue(input.source.text.unicodeScalars.contains { (0x0590...0x08FF).contains($0.value) },
                        "This case requires actual Hebrew/Arabic source text.")
                }
                let evidence = XCTAttachment(string: json); evidence.name = "actual-selection-witness"
                evidence.lifetime = .keepAlways; add(evidence)
                return (witness, selected)
            }
            let clear = safari.buttons.matching(NSPredicate(format: "label == %@", try label("clearSelection")))
            let visible = clear.allElementsBoundByIndex.filter { $0.isHittable }
            XCTAssertEqual(visible.count, 1); try XCTUnwrap(visible.first).tap()
        }
        captureSystemState("failed-real-later-occurrence-selection")
        throw SystemIntegrationRuntimeFailure.condition("No later repeated occurrence was actually selected through the original native menu")
    }

    @MainActor
    private func actualSelectionWitness(_ input: SystemIntegrationRuntimeInput) throws
        -> (SystemIntegrationSelectionWitness, String, String) {
        let badge = try element("system-share-selection-witness")
        let json = try XCTUnwrap(badge.value as? String)
        let witness = try JSONDecoder().decode(SystemIntegrationSelectionWitness.self, from: Data(json.utf8))
        XCTAssertEqual(witness.version, 1)
        XCTAssertEqual(witness.locator, input.source.locator)
        XCTAssertEqual(witness.sourceSHA256, input.source.sourceSHA256)
        XCTAssertEqual(witness.mode, "source", "The fixture publishes the original source-mode preference.")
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
        return (witness, selected, json)
    }

    @MainActor
    func verifyOriginalAppNote(_ row: SystemIntegrationOriginalStore.Note, input: SystemIntegrationRuntimeInput) throws {
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 15))
        let tab = app.tabBars.buttons[try label("annotationsTab")]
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
        let edit = app.buttons[try label("editAnnotation")]
        XCTAssertTrue(edit.waitForExistence(timeout: 10)); edit.tap()
        let note = try element("annotation-note-text", in: app)
        XCTAssertTrue(((note.value as? String) ?? "").utf8.elementsEqual(row.note.utf8))
        let tagField = app.textFields[try label("tagPlaceholder")]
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
